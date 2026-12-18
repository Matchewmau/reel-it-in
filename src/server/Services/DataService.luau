--!strict
-- Player data persistence.
--
--   * One DataStore key per player holding { data = Profile, lock = SessionLock }.
--   * Session locking through UpdateAsync (Util/ProfileSessions): the lock carries a
--     per-session token, a profile live on another server is never loaded here, a rejoin
--     to this server waits for the previous session's release, and a save never re-takes
--     a lock that was released or taken over (audit P0-1).
--   * A failed load NEVER falls back to default data on a live server (the player
--     is kicked instead), so a DataStore outage can't wipe progress. A save that fails
--     to reconcile is not written back either: its lock is released and the player kicked.
--   * Leaving: the releasing callbacks run (they may change the profile), the profile is
--     saved and released, and only then do the released callbacks run (leaderboard flush).
--     BindToClose waits for every save and release in flight, then for those callbacks.
--   * In Studio without DataStore access, profiles are in-memory only ("mock").
--
-- Other services mutate the Profile table directly on the server and call
-- MarkDirty(player) to push a fresh snapshot to the owning client.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)
local PondConfig = require(Shared.Config.PondConfig)
local DailyRewards = require(Shared.Config.DailyRewards) -- Phase 2.6
local Prestige = require(Shared.Config.Prestige) -- Phase 3.1
local Audio = require(Shared.Config.Audio) -- settings slider defaults
local Mutations = require(Shared.Config.Mutations) -- stacking: old saves gain `mutations`
local ServerGuards = require(Shared.Config.ServerGuards)
local Titles = require(Shared.Config.Titles) -- renamed milestone ids keep their title
local Biomes = require(Shared.Config.Biomes) -- secretPity keys

local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local ProfileSessions = require(script.Parent.Parent.Util.ProfileSessions)

type Profile = Types.Profile
type MutationId = Types.MutationId
type PlayerSettings = Types.PlayerSettings
type Biome = Types.Biome

type Session = {
	core: ProfileSessions.Session, -- lock token, released flag, last successful save
	profile: Profile,
	dirty: boolean,
}

local STORE_NAME = "PlayerData_v1"
local PROFILE_VERSION = 1
local LOCK_TIMEOUT = 15 * 60 -- a lock older than this is considered abandoned
local AUTOSAVE_INTERVAL = 90
local LOAD_ATTEMPTS = 4
local SAVE_ATTEMPTS = 3
local LOCKED_RETRY_WAIT = 6 -- seconds before re-reading a profile another server still holds
-- A rejoin to this server waits at most this long for the previous session's release
-- (callbacks + a save with two retries is ~10 s at worst); past it the load treats the
-- old session's lock as foreign, retries, and kicks rather than load stale data.
local USER_WAIT_TIMEOUT = 30
local USER_POLL_INTERVAL = 0.1
-- BindToClose budget: Roblox gives the callbacks 30 s in all.
local SHUTDOWN_BUDGET = 27
local SYNC_INTERVAL = 0.25
local MAX_PURCHASE_HISTORY = 100
-- Retention build (2026-12-19) reconcile bounds: string ids longer than this are corrupt.
local MAX_PROMPT_RESULT_LENGTH = 32 -- profile.prompts.favoriteResult
local MAX_RULE_ID_LENGTH = 32 -- profile.challenge.ruleId
local STUDIO_SAVES_ATTRIBUTE = "StudioSavesEnabled" -- opt-in switch for saving during Studio playtests
-- Mixed-version guard (2026-12-19): a copy of slotsUnlocked written with every save. An old build
-- (3-to-8 ladder) clamps slotsUnlocked to PondConfig.LegacyMaxGoldSlots but keeps unknown keys,
-- so this copy survives a visit to an old server (reconcile restores it). Not in Types.Profile on
-- purpose: only DataService reads or writes it.
local SLOTS_MIRROR_KEY = "slotsUnlockedV2"

-- Fish Index milestone ids renamed with the roster growth (Config/IndexRewards). A claim
-- of the old id counts as a claim of the new one, so its permanent Luck stays and it can
-- never be claimed twice (audit SEC-14).
local RENAMED_MILESTONES: { [string]: string } = {
	Discover9 = "DiscoverHalf",
	CompleteAll12 = "CompleteAll",
}

local DataService = {}

local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local loadedCallbacks: { (Player, Profile) -> () } = {}
local releasingCallbacks: { (Player, Profile) -> () } = {}
local releasedCallbacks: { (Player, Profile) -> () } = {}
local snapshotExtensions: { (Player, { [string]: any }) -> () } = {}
local releasedJobs = 0 -- released callbacks still running (BindToClose waits for them last)

local store: DataStore? = nil
local forceMock = false
local core: ProfileSessions.Core

local NUMERIC_SETTING_KEYS: { [string]: boolean } = {
	masterVolume = true,
	sfxVolume = true,
	ambienceVolume = true,
}

local BOOLEAN_SETTING_KEYS: { [string]: boolean } = {
	sfxEnabled = true,
	ambienceEnabled = true,
	reducedMotion = true,
	floatingGold = true,
	waypointBeam = true,
	rareBanners = true,
	lowVfx = true,
}

local function defaultSettings(): PlayerSettings
	return {
		masterVolume = Audio.DefaultVolumes.master,
		sfxVolume = Audio.DefaultVolumes.sfx,
		ambienceVolume = Audio.DefaultVolumes.musicAmbience,
		sfxEnabled = true,
		ambienceEnabled = true,
		reducedMotion = false,
		floatingGold = true,
		waypointBeam = true,
		rareBanners = true,
		lowVfx = false,
	}
end

local function defaultProfile(): Profile
	return {
		version = PROFILE_VERSION,
		gold = 0,
		slotsUnlocked = PondConfig.FreeSlots,
		slotLadder = PondConfig.SlotLadderVersion,
		creatures = {},
		pond = {},
		nextUid = 1,
		rods = { [Rods.Starter] = { stars = 1, shards = 0 } },
		equippedRod = Rods.Starter,
		baits = table.clone(Baits.Starter),
		equippedBait = Baits.DefaultEquipped,
		pity = { rod = 0, rodLegendary = 0, rodMythic = 0, bait = 0, robuxRod = 0 },
		rodPullsBought = 0,
		stats = { catches = 0, heaviestKg = 0, goldEarned = 0, mythicsCaught = 0 },
		discovered = {},
		lastBlessAt = 0,
		lastSeen = 0,
		purchases = {},
		quests = { day = 0, daily = {}, step = 1, counts = {} },
		daily = { streak = 0, lastClaimAt = 0 },
		indexStats = {},
		claimedIndexRewards = {},
		seen = {},
		titles = { owned = {}, equipped = "" },
		settings = defaultSettings(),
		-- Phase 2.4/2.5: referral (ReferralService) and notification opt-in (NotificationService)
		referral = {
			referredBy = 0,
			inviteeRewarded = false,
			inviterRewards = 0,
			credited = {},
			inviterCredited = false,
		},
		notify = { promptedAt = 0 },
		-- Phase 3.1: Tide Reset prestige (PrestigeService)
		prestige = Prestige.Default(),
		-- Phase 3.3 (MonetizationService)
		cosmetics = { rodSkin = "" },
		club = { lastBaitDay = 0 },
		lastOffline = { gold = 0, at = 0, doubled = false },
		merchant = { rotationId = 0, bought = 0 },
		crate = { rotationId = 0, opened = 0 },
		-- Retention build (2026-12-19): neutral until each feature group fills its service
		prompts = { favoriteAskedAt = 0, favoriteResult = "", shareCount = 0 }, -- F1 (Group A)
		logbook = { season = 0, stamps = 0, pagesClaimed = 0, week = 0, weekly = {} }, -- F3 (Group C)
		expeditions = {}, -- F5 (Group C): chainId -> { step, progress }
		secretPity = {}, -- F5 (Group C): Biome -> validated casts since the last Secret bite
		challenge = { ruleId = "", startedAt = 0 }, -- F6 (Group C)
	}
end

-- A whole number >= 0 from saved data; anything else (NaN, inf, wrong type) becomes 0.
local function savedCount(value: any): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.max(0, math.floor(value))
end

-- Retention build (2026-12-19): repairs prompts, logbook, expeditions, secretPity and challenge
-- field by field. Unknown keys and malformed entries are dropped, never trusted.
local function reconcileRetention(target: any)
	local prompts: any = target.prompts
	if type(prompts) ~= "table" then
		prompts = {}
		target.prompts = prompts
	end
	prompts.favoriteAskedAt = savedCount(prompts.favoriteAskedAt)
	if type(prompts.favoriteResult) ~= "string" or #prompts.favoriteResult > MAX_PROMPT_RESULT_LENGTH then
		prompts.favoriteResult = ""
	end
	prompts.shareCount = savedCount(prompts.shareCount)

	local logbook: any = target.logbook
	if type(logbook) ~= "table" then
		logbook = {}
		target.logbook = logbook
	end
	logbook.season = savedCount(logbook.season)
	logbook.stamps = savedCount(logbook.stamps)
	logbook.pagesClaimed = savedCount(logbook.pagesClaimed)
	logbook.week = savedCount(logbook.week)
	local weekly: { Types.QuestProgress } = {}
	if type(logbook.weekly) == "table" then
		for _, entry: any in logbook.weekly do
			if type(entry) == "table" and type(entry.id) == "string" then
				table.insert(weekly, {
					id = entry.id,
					progress = savedCount(entry.progress),
					goal = math.max(1, savedCount(entry.goal)),
					baseline = savedCount(entry.baseline),
					done = entry.done == true,
				})
			end
		end
	end
	logbook.weekly = weekly

	local expeditions: { [string]: Types.ExpeditionProgress } = {}
	if type(target.expeditions) == "table" then
		for chainId, entry: any in target.expeditions do
			if type(chainId) == "string" and type(entry) == "table" then
				expeditions[chainId] = {
					step = math.max(1, savedCount(entry.step)),
					progress = savedCount(entry.progress),
				}
			end
		end
	end
	target.expeditions = expeditions

	local pity: { [Biome]: number } = {}
	if type(target.secretPity) == "table" then
		for key, value in target.secretPity do
			local biome: Biome? = Biomes.FromValue(key)
			if biome then
				pity[biome] = savedCount(value)
			end
		end
	end
	target.secretPity = pity

	local challenge: any = target.challenge
	if type(challenge) ~= "table" then
		challenge = {}
		target.challenge = challenge
	end
	if type(challenge.ruleId) ~= "string" or #challenge.ruleId > MAX_RULE_ID_LENGTH then
		challenge.ruleId = ""
	end
	challenge.startedAt = if challenge.ruleId == "" then 0 else savedCount(challenge.startedAt)
end

-- Fills in fields added since the profile was last saved. Only top-level keys
-- (plus the fixed-shape pity/stats/daily/settings tables) are reconciled: dynamic maps
-- such as `baits` must not have starter values re-added once a player has used them up.
local function reconcile(profile: Profile)
	local template = defaultProfile() :: any
	local target = profile :: any
	-- Saves from before Gold pull pricing scaled (Phase 1.4) have no `rodPullsBought`:
	-- seed it from the lifetime RodPull count so earlier pulls still raise the price.
	-- (That count includes the odd free pull; erring a little high is the safe side.)
	if type(target.rodPullsBought) ~= "number" or target.rodPullsBought ~= target.rodPullsBought then
		local counts = if type(target.quests) == "table" then target.quests.counts else nil
		local lifetime = if type(counts) == "table" then counts.RodPull else nil
		target.rodPullsBought = if type(lifetime) == "number" and lifetime == lifetime then lifetime else 0
	end
	target.rodPullsBought = math.max(0, math.floor(target.rodPullsBought))
	-- Phase 2.6: the login ladder no longer wraps at Day 7 or resets after a missed
	-- day; `daily.streak` now counts ladder days claimed. Version-1 saves keep the day
	-- they reached (0-7), even if the old 48h rule would have reset it.
	if type(target.daily) == "table" and target.daily.ladderVersion ~= DailyRewards.LadderVersion then
		target.daily.streak = DailyRewards.MigrateStreak(target.daily.streak)
		target.daily.ladderVersion = DailyRewards.LadderVersion
	end
	-- Phase 3.1: saves from before Tide Reset have no `prestige`. Their whole lifetime Gold
	-- was earned before any reset, so it all counts toward the first one. Runs before the
	-- template loop below, which would otherwise drop in a blank default.
	do
		local stats: any = target.stats
		local earned = if type(stats) == "table" and type(stats.goldEarned) == "number" then stats.goldEarned else 0
		target.prestige = Prestige.Sanitize(target.prestige, earned)
	end
	-- 2026-12-19 slot ladder (PondConfig.SlotLadderVersion): a save without `slotLadder` counts its
	-- slots on the 3-free / 8-Gold ladder. It keeps every Gold slot it bought and gets the new free
	-- 4th slot too (old 3 -> 4, 8 -> 9): nobody loses a slot or the Gold paid for one. Runs before
	-- the template loop, which would otherwise stamp the current ladder on an old save.
	if target.slotLadder ~= PondConfig.SlotLadderVersion then
		target.slotsUnlocked = PondConfig.MigrateLegacySlots(target.slotsUnlocked)
		target.slotLadder = PondConfig.SlotLadderVersion
	else
		-- Already on this ladder. Exactly the old cap with a larger saved copy means an old server
		-- loaded this save and clamped it (it cannot buy past its cap, and its Tide Reset drops the
		-- count below the cap): give the slots back. Without this, a player who hops to an old
		-- server during a rollout loses every slot past 8 for good.
		local mirror = target[SLOTS_MIRROR_KEY]
		if
			type(mirror) == "number"
			and mirror == mirror
			and target.slotsUnlocked == PondConfig.LegacyMaxGoldSlots
			and mirror > PondConfig.LegacyMaxGoldSlots
		then
			target.slotsUnlocked = math.min(math.floor(mirror), PondConfig.MaxGoldSlots)
		end
	end
	-- 2026-12-19 three-tier rod pity (Rods.PityTiers): saves have only the Epic+ counter (`rod`). Pulls
	-- since the last Epic+ is a lower bound on pulls since the last Legendary+ and the last Mythic,
	-- so both new counters start there: never ahead of the player's real history, never behind
	-- what the save can prove.
	if type(target.pity) == "table" then
		local pity: any = target.pity
		local epic = if type(pity.rod) == "number" and pity.rod == pity.rod
			then math.max(0, math.floor(pity.rod))
			else 0
		if pity.rodLegendary == nil then
			pity.rodLegendary = epic
		end
		if pity.rodMythic == nil then
			pity.rodMythic = epic
		end
	end
	for key, value in template do
		if target[key] == nil then
			target[key] = value
		end
	end
	for _, fixedKey in { "pity", "stats", "daily", "settings", "cosmetics", "club", "lastOffline" } do
		if type(target[fixedKey]) ~= "table" then
			target[fixedKey] = template[fixedKey]
		else
			for key, value in template[fixedKey] do
				if target[fixedKey][key] == nil then
					target[fixedKey][key] = value
				end
			end
		end
	end
	if type(profile.indexStats) ~= "table" then
		profile.indexStats = {}
	end
	if type(profile.claimedIndexRewards) ~= "table" then
		profile.claimedIndexRewards = {}
	end
	if type(profile.seen) ~= "table" then
		profile.seen = {}
	end
	do
		local titles: any = target.titles
		if type(titles) ~= "table" then
			titles = {}
			target.titles = titles
		end
		if type(titles.owned) ~= "table" then
			titles.owned = {}
		end
		if type(titles.equipped) ~= "string" then
			titles.equipped = ""
		end
	end
	-- Renamed Fish Index milestones: carry the old claim over to the new id (and the title
	-- that claim grants), then drop the old key.
	do
		local claimed: { [string]: any } = profile.claimedIndexRewards :: any
		for oldId, newId in RENAMED_MILESTONES do
			if claimed[oldId] == true then
				claimed[newId] = true
				local title = Titles.ForMilestone(newId)
				if title then
					profile.titles.owned[title.id] = true
				end
			end
			claimed[oldId] = nil
		end
	end
	-- Phase 2.4/2.5: repair the referral / notify tables field by field (the top-level
	-- loop above only adds them when missing entirely).
	do
		local referral: any = target.referral
		if type(referral) ~= "table" then
			referral = {}
			target.referral = referral
		end
		if type(referral.referredBy) ~= "number" or referral.referredBy ~= referral.referredBy then
			referral.referredBy = 0
		end
		if type(referral.inviteeRewarded) ~= "boolean" then
			referral.inviteeRewarded = false
		end
		if type(referral.inviterRewards) ~= "number" or referral.inviterRewards ~= referral.inviterRewards then
			referral.inviterRewards = 0
		end
		if type(referral.credited) ~= "table" then
			referral.credited = {}
		end
		-- Saves from before the credit had its own flag credited the inviter (or tried to)
		-- at the moment the invitee was paid.
		if type(referral.inviterCredited) ~= "boolean" then
			referral.inviterCredited = referral.inviteeRewarded == true
		end
		local notify: any = target.notify
		if type(notify) ~= "table" then
			notify = {}
			target.notify = notify
		end
		if type(notify.promptedAt) ~= "number" or notify.promptedAt ~= notify.promptedAt then
			notify.promptedAt = 0
		end
	end
	-- Bait Merchant purchase record (chase-bait stock cap): repair field by field.
	do
		local merchant: any = target.merchant
		if type(merchant) ~= "table" then
			merchant = {}
			target.merchant = merchant
		end
		if type(merchant.rotationId) ~= "number" or merchant.rotationId ~= merchant.rotationId then
			merchant.rotationId = 0
		end
		if type(merchant.bought) ~= "number" or merchant.bought ~= merchant.bought then
			merchant.bought = 0
		end
		merchant.rotationId = math.max(0, math.floor(merchant.rotationId))
		merchant.bought = math.max(0, math.floor(merchant.bought))
	end
	-- Bait Crate stock record (2026-12-18): repair field by field.
	do
		local crate: any = target.crate
		if type(crate) ~= "table" then
			crate = {}
			target.crate = crate
		end
		if type(crate.rotationId) ~= "number" or crate.rotationId ~= crate.rotationId then
			crate.rotationId = 0
		end
		if type(crate.opened) ~= "number" or crate.opened ~= crate.opened then
			crate.opened = 0
		end
		crate.rotationId = math.max(0, math.floor(crate.rotationId))
		crate.opened = math.max(0, math.floor(crate.opened))
		local pity: any = target.pity
		if type(pity.bait) ~= "number" or pity.bait ~= pity.bait then
			pity.bait = 0
		end
		pity.bait = math.max(0, math.floor(pity.bait))
		-- Robux shrine pulls got their own pity counter (audit P0-4). Older saves start it at
		-- 0; their shared counter stays in `rod`, which is the Gold pulls' pity.
		if type(pity.rod) ~= "number" or pity.rod ~= pity.rod then
			pity.rod = 0
		end
		if type(pity.robuxRod) ~= "number" or pity.robuxRod ~= pity.robuxRod then
			pity.robuxRod = 0
		end
		pity.robuxRod = math.max(0, math.floor(pity.robuxRod))
		-- Gold pity counters (Rods.PityTiers): whole numbers under each tier's threshold.
		for _, tier in Rods.PityTiers do
			local field = if tier.key == "epic"
				then "rod"
				elseif tier.key == "legendary" then "rodLegendary"
				else "rodMythic"
			local value = pity[field]
			if type(value) ~= "number" or value ~= value then
				value = 0
			end
			pity[field] = math.clamp(math.floor(value), 0, tier.threshold - 1)
		end
	end
	-- Phase 3.3: repair the monetization tables field by field.
	do
		local cosmetics: any = target.cosmetics
		if type(cosmetics.rodSkin) ~= "string" or #cosmetics.rodSkin > 32 then
			cosmetics.rodSkin = ""
		end
		local club: any = target.club
		if type(club.lastBaitDay) ~= "number" or club.lastBaitDay ~= club.lastBaitDay then
			club.lastBaitDay = 0
		end
		local lastOffline: any = target.lastOffline
		if type(lastOffline.gold) ~= "number" or lastOffline.gold ~= lastOffline.gold then
			lastOffline.gold = 0
		end
		if type(lastOffline.at) ~= "number" or lastOffline.at ~= lastOffline.at then
			lastOffline.at = 0
		end
		if type(lastOffline.doubled) ~= "boolean" then
			lastOffline.doubled = false
		end
	end
	reconcileRetention(target)
	-- Migrations go here: if profile.version < 2 then ... end
	profile.version = PROFILE_VERSION

	-- Sanitize player settings fields in case of corrupted or legacy data.
	local fallbackSettings: { [string]: any } = defaultSettings() :: any
	local currentSettings: { [string]: any } = profile.settings :: any
	for key in NUMERIC_SETTING_KEYS do
		if type(currentSettings[key]) ~= "number" or currentSettings[key] ~= currentSettings[key] then
			currentSettings[key] = fallbackSettings[key]
		else
			currentSettings[key] = math.clamp(currentSettings[key], 0, 1)
		end
	end
	for key in BOOLEAN_SETTING_KEYS do
		if type(currentSettings[key]) ~= "boolean" then
			currentSettings[key] = fallbackSettings[key]
		end
	end
	-- The Reel Assist setting was removed on 2026-12-15; drop it from older saves.
	currentSettings.reelAssist = nil

	-- Seed Fish Index stats from existing discovered species and owned creatures
	-- so players upgrading from older saves retain their bestiary history.
	for speciesId, isDiscovered in profile.discovered do
		if isDiscovered == true and type(profile.indexStats[speciesId]) ~= "table" then
			profile.indexStats[speciesId] = {
				count = 1,
				bestWeight = 0,
				mutations = {},
			}
		end
	end
	local ownedCounts: { [string]: number } = {}
	for _, creature in profile.creatures do
		local rawCreature: any = creature
		if rawCreature.locked ~= true then
			rawCreature.locked = nil
		end
		-- Mutation stacking (2026-12-18): saves from before it have only `mutation`. Write the
		-- full list (`mutations`, rarest first) and keep `mutation` as its primary. Nothing is
		-- lost: a valid `mutation` missing from the list is merged in, unknown ids are dropped.
		do
			local merged: { MutationId } = {}
			if type(rawCreature.mutations) == "table" then
				for _, value in rawCreature.mutations do
					local id = Mutations.FromValue(value)
					if id then
						table.insert(merged, id)
					end
				end
			end
			local single = Mutations.FromValue(rawCreature.mutation)
			if single then
				table.insert(merged, single)
			end
			local normalized = Mutations.Normalize(merged)
			rawCreature.mutations = normalized
			rawCreature.mutation = Mutations.Primary(normalized)
		end
		local speciesId = creature.speciesId
		profile.discovered[speciesId] = true
		ownedCounts[speciesId] = (ownedCounts[speciesId] or 0) + 1
		local rawStat: any = profile.indexStats[speciesId]
		if type(rawStat) ~= "table" then
			rawStat = {
				count = 0,
				bestWeight = 0,
				mutations = {},
			}
			profile.indexStats[speciesId] = rawStat
		end
		if type(rawStat.count) ~= "number" then
			rawStat.count = 0
		end
		if type(rawStat.bestWeight) ~= "number" then
			rawStat.bestWeight = 0
		end
		if type(rawStat.mutations) ~= "table" then
			rawStat.mutations = {}
		end
		if creature.weight > rawStat.bestWeight then
			rawStat.bestWeight = creature.weight
		end
		local owned = Mutations.ListOf(creature)
		if #owned == 0 then
			rawStat.mutations.Normal = true
		end
		for _, id in owned do
			rawStat.mutations[id] = true
		end
	end
	for speciesId, ownedCount in ownedCounts do
		local stat = profile.indexStats[speciesId]
		if stat and stat.count < ownedCount then
			stat.count = ownedCount
		end
	end

	-- Phase 2.1: Mutation Index Colossal marks. Saves from before it have no
	-- `indexStats[*].colossal`; seed it from the Colossals the player still owns (sold
	-- ones were never recorded, so they come back on the next Colossal catch).
	for _, rawStat: any in profile.indexStats do
		if type(rawStat) == "table" and rawStat.colossal ~= true then
			rawStat.colossal = nil
		end
	end
	for _, creature in profile.creatures do
		local stat = profile.indexStats[creature.speciesId]
		if creature.colossal == true and stat then
			stat.colossal = true
		end
	end

	-- Repair anything that would break gameplay.
	if not profile.rods[Rods.Starter] then
		profile.rods[Rods.Starter] = { stars = 1, shards = 0 }
	end
	if not profile.rods[profile.equippedRod] then
		profile.equippedRod = Rods.Starter
	end
	-- "" is a deliberate bare hook (Equip("Bait", "")); only unknown ids reset.
	if profile.equippedBait ~= "" and not Baits.Get(profile.equippedBait) then
		profile.equippedBait = Baits.DefaultEquipped
	end
	profile.slotsUnlocked = math.clamp(profile.slotsUnlocked, PondConfig.FreeSlots, PondConfig.MaxGoldSlots)
	target[SLOTS_MIRROR_KEY] = profile.slotsUnlocked
	for slotKey, uid in profile.pond do
		if not profile.creatures[uid] then
			profile.pond[slotKey] = nil
		end
	end
end

-- The purchase ids in `data`, as a set: ProfileSessions keeps this from the exact data each
-- successful save wrote, so a receipt is acknowledged only once its id is on disk (P0-2).
local function capturePurchases(data: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(data) == "table" and type(data.purchases) == "table" then
		for _, id in data.purchases do
			if type(id) == "string" then
				set[id] = true
			end
		end
	end
	return set
end

-- Writes the slot count into the mixed-version mirror (SLOTS_MIRROR_KEY) before a save.
local function stampSlotsMirror(profile: Profile)
	local raw: any = profile
	raw[SLOTS_MIRROR_KEY] = profile.slotsUnlocked
end

local function saveSession(player: Player, session: Session, release: boolean): boolean
	if session.core.released and not release then
		return false
	end
	session.profile.lastSeen = os.time()
	stampSlotsMirror(session.profile)
	local ok = core.Save(session.core, release)
	if not ok and not session.core.mock then
		warn(`[DataService] Save for {player.Name} did not complete.`)
	end
	return ok
end

local function buildSnapshot(player: Player, profile: Profile): { [string]: any }
	local snapshot: { [string]: any } = {
		gold = profile.gold,
		slotsUnlocked = profile.slotsUnlocked,
		creatures = profile.creatures,
		pond = profile.pond,
		rods = profile.rods,
		equippedRod = profile.equippedRod,
		baits = profile.baits,
		equippedBait = profile.equippedBait,
		pity = profile.pity,
		crate = profile.crate,
		rodPullsBought = profile.rodPullsBought,
		stats = profile.stats,
		discovered = profile.discovered,
		settings = profile.settings,
		-- Retention build (2026-12-19). `challenge` goes out as snapshot.prestige.challenge
		-- (PrestigeService); LogbookService replaces this state-only logbook view.
		prompts = profile.prompts,
		logbook = {
			season = profile.logbook.season,
			week = profile.logbook.week,
			stamps = profile.logbook.stamps,
			pagesClaimed = profile.logbook.pagesClaimed,
			weekly = {},
		},
		expeditions = profile.expeditions,
		secretPity = profile.secretPity,
	}
	for _, extend in snapshotExtensions do
		extend(player, snapshot)
	end
	return snapshot
end

local function onPlayerAdded(player: Player)
	if sessions[player] or loading[player] then
		return
	end
	loading[player] = true
	local function isPresent(): boolean
		return player:IsDescendantOf(Players)
	end
	local result, loaded = core.Load(player.UserId, isPresent)
	if result == "Failed" and RunService:IsStudio() and isPresent() then
		warn("[DataService] DataStore unavailable in Studio - using an in-memory profile (nothing will be saved).")
		result, loaded = "Loaded", core.OpenMock(player.UserId)
	end
	loading[player] = nil

	if result == "Left" then
		return -- left while loading; the core already gave the lock back
	end
	if result ~= "Loaded" or not loaded then
		player:Kick("We couldn't load your save data safely. Your progress is untouched - please rejoin in a moment.")
		return
	end

	local profile: Profile = loaded.data
	-- A malformed save must not leave the player in game with no profile while the lock
	-- sits for 15 minutes, and the half-repaired copy must never be written back (SEC-5).
	local reconciled, reconcileError = pcall(function()
		reconcile(profile)
	end)
	if not reconciled then
		warn(`[DataService] Save data for {player.Name} could not be read: {reconcileError}`)
		core.Abandon(loaded)
		player:Kick("We couldn't read your save data safely. Your progress is untouched - please rejoin in a moment.")
		return
	end

	local session: Session = { core = loaded, profile = profile, dirty = true }
	sessions[player] = session
	player:SetAttribute("Gold", math.floor(profile.gold))
	player:SetAttribute("BaitId", if (profile.baits[profile.equippedBait] or 0) > 0 then profile.equippedBait else "")

	for _, callback in loadedCallbacks do
		local ok, err = pcall(function()
			callback(player, profile)
		end)
		if not ok then
			warn(`[DataService] ProfileLoaded callback failed: {err}`)
		end
	end
	player:SetAttribute("DataLoaded", true)
end

local function runReleasedCallbacks(player: Player, profile: Profile)
	for _, callback in releasedCallbacks do
		releasedJobs += 1
		task.spawn(function()
			local ok, err = pcall(function()
				callback(player, profile)
			end)
			if not ok then
				warn(`[DataService] ProfileReleased callback failed: {err}`)
			end
			releasedJobs -= 1
		end)
	end
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session or session.core.released then
		return
	end
	-- Releasing callbacks first (they may still change the profile, e.g. the pond's last
	-- income report), then the save that releases the lock, and only then the work that
	-- may yield for long (the leaderboard flush), so it never delays the profile save (SEC-4).
	core.Release(session.core, function()
		session.profile.lastSeen = os.time()
		for _, callback in releasingCallbacks do
			local ok, err = pcall(function()
				callback(player, session.profile)
			end)
			if not ok then
				warn(`[DataService] ProfileReleasing callback failed: {err}`)
			end
		end
		stampSlotsMirror(session.profile) -- after the callbacks, which may still change the profile
	end)
	if sessions[player] == session then
		sessions[player] = nil
	end
	runReleasedCallbacks(player, session.profile)
end

-- Public API ----------------------------------------------------------------------

function DataService.Get(player: Player): Profile?
	local session = sessions[player]
	return if session then session.profile else nil
end

function DataService.OnProfileLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedCallbacks, callback)
end

-- Called just before a profile is saved and released (player leaving). Runs before the
-- release save, so it may still change the profile; it must not yield for long.
function DataService.OnProfileReleasing(callback: (Player, Profile) -> ())
	table.insert(releasingCallbacks, callback)
end

-- Called (spawned) after the release save finished, successfully or not. For work that may
-- yield and must not delay the profile save (LeaderboardService's OrderedDataStore flush).
-- The profile is read-only by then: changes are never saved.
function DataService.OnProfileReleased(callback: (Player, Profile) -> ())
	table.insert(releasedCallbacks, callback)
end

-- Lets another service add derived fields to the client snapshot.
function DataService.RegisterSnapshotExtension(extend: (Player, { [string]: any }) -> ())
	table.insert(snapshotExtensions, extend)
end

-- Queue a StateSync to the owning client (coalesced, at most ~4 per second).
function DataService.MarkDirty(player: Player)
	local session = sessions[player]
	if session then
		session.dirty = true
	end
end

-- `countsAsEarned` (default true): false for Gold that was not earned by playing (live admin
-- grants), which then stays off the Gold Earned board and out of the Tide Pearl payout.
function DataService.AddGold(player: Player, amount: number, countsAsEarned: boolean?)
	local session = sessions[player]
	-- NaN, +inf and non-positive amounts are refused (one bad caller must not poison a save).
	if not session or amount ~= amount or amount <= 0 or amount == math.huge then
		return
	end
	local profile = session.profile
	profile.gold += amount
	if countsAsEarned ~= false then
		profile.stats.goldEarned += amount
		profile.prestige.lifetimeSinceReset += amount -- Phase 3.1: prices the next Tide Reset
	end
	-- Gold replicates as an attribute so the HUD ticks without a full StateSync.
	player:SetAttribute("Gold", math.floor(profile.gold))
end

function DataService.TrySpendGold(player: Player, amount: number): boolean
	local session = sessions[player]
	if not session or amount < 0 or amount ~= amount then
		return false
	end
	local profile = session.profile
	if profile.gold < amount then
		return false
	end
	profile.gold -= amount
	player:SetAttribute("Gold", math.floor(profile.gold))
	session.dirty = true
	return true
end

-- Records a Robux purchase id. Returns false if it was already granted.
function DataService.RecordPurchase(player: Player, purchaseId: string): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	if table.find(profile.purchases, purchaseId) then
		return false
	end
	table.insert(profile.purchases, purchaseId)
	while #profile.purchases > MAX_PURCHASE_HISTORY do
		table.remove(profile.purchases, 1)
	end
	return true
end

-- True when the id is recorded in this session's profile (granted), saved or not.
function DataService.HasPurchase(player: Player, purchaseId: string): boolean
	local profile = DataService.Get(player)
	return profile ~= nil and table.find(profile.purchases, purchaseId) ~= nil
end

-- True only when the id is in the data the last successful save wrote (or in the data this
-- session loaded): the only state a receipt may be acknowledged from (audit P0-2).
function DataService.IsPurchaseSaved(player: Player, purchaseId: string): boolean
	local session = sessions[player]
	local saved: any = if session then session.core.saved else nil
	return type(saved) == "table" and saved[purchaseId] == true
end

-- Immediate save (Robux purchases, Tide Reset, referral payouts). Returns success; always
-- false once the player's release has begun (the release save is the last write).
function DataService.SaveNow(player: Player): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	return saveSession(player, session, false)
end

-- Phase 2.4/2.5: true when profiles really persist (not Studio's in-memory mode), so
-- services with their own DataStores (referral pending rewards, notification log)
-- follow the same "Studio tests never touch real data" rule. Valid after Init.
function DataService.IsPersistent(): boolean
	return store ~= nil and not forceMock
end

function DataService.Init()
	-- Studio playtests use throwaway in-memory profiles unless saving is switched on
	-- for the place, so test catches and DevService grants never land in real data.
	local studioSaves = Workspace:GetAttribute(STUDIO_SAVES_ATTRIBUTE) == true
	forceMock = RunService:IsStudio() and (game.GameId == 0 or not studioSaves)
	if forceMock then
		warn(
			`[DataService] Studio session - using in-memory profiles (nothing will be saved). Set Workspace attribute "{STUDIO_SAVES_ATTRIBUTE}" = true to test real saving.`
		)
	else
		local ok, result = pcall(function(): DataStore
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		if ok then
			store = result
		else
			warn(`[DataService] Could not open DataStore: {result}`)
			forceMock = RunService:IsStudio()
		end
	end

	core = ProfileSessions.new({
		store = if forceMock or not store then nil else store :: any, -- DataStore satisfies StoreLike
		jobId = game.JobId,
		newToken = function(): string
			return HttpService:GenerateGUID(false)
		end,
		now = os.time,
		clock = os.clock,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		warn = function(message: string)
			warn(message)
		end,
		defaultData = defaultProfile,
		capture = capturePurchases,
		lockTimeout = LOCK_TIMEOUT,
		loadAttempts = LOAD_ATTEMPTS,
		saveAttempts = SAVE_ATTEMPTS,
		loadRetryWait = function(attempt: number, locked: boolean): number
			return if locked then LOCKED_RETRY_WAIT else 2 ^ attempt
		end,
		saveRetryWait = function(attempt: number): number
			return 2 ^ attempt
		end,
		userWaitTimeout = USER_WAIT_TIMEOUT,
		userPollInterval = USER_POLL_INTERVAL,
	})

	Net.Handle("GetState", function(player: Player): { [string]: any }
		if not RateLimiter.Check(player, "GetState", ServerGuards.RateLimits.GetState) then
			return { ok = false, error = "Slow down!" }
		end
		local profile = DataService.Get(player)
		if not profile then
			return { ok = false, error = "Still loading your data..." }
		end
		return { ok = true, state = buildSnapshot(player, profile) }
	end)

	Net.Handle("SaveSettings", function(player: Player, patch: any): { [string]: any }
		if not RateLimiter.Check(player, "SaveSettings", 0.2) then
			return { ok = false, error = "Slow down!" }
		end
		local profile = DataService.Get(player)
		if not profile then
			return { ok = false, error = "Still loading your data..." }
		end
		if type(patch) ~= "table" then
			return { ok = false, error = "Invalid settings." }
		end

		local updates: { [string]: any } = {}
		local keyCount = 0
		for key, value in patch do
			keyCount += 1
			if keyCount > 16 or type(key) ~= "string" then
				return { ok = false, error = "Invalid settings." }
			end
			if NUMERIC_SETTING_KEYS[key] then
				if type(value) ~= "number" or value ~= value or value < 0 or value > 1 then
					return { ok = false, error = `{key} must be between 0 and 1.` }
				end
				updates[key] = value
			elseif BOOLEAN_SETTING_KEYS[key] then
				if type(value) ~= "boolean" then
					return { ok = false, error = `Invalid value for {key}.` }
				end
				updates[key] = value
			else
				return { ok = false, error = `Unknown setting "{key}".` }
			end
		end

		local current: { [string]: any } = profile.settings :: any
		for key, value in updates do
			current[key] = value
		end
		DataService.MarkDirty(player)
		return { ok = true, settings = table.clone(profile.settings) }
	end)
end

function DataService.Start()
	Players.PlayerAdded:Connect(function(player: Player)
		onPlayerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		onPlayerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Coalesced state sync.
	local stateSync = Net.Event("StateSync")
	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)
			for player, session in sessions do
				if session.dirty then
					session.dirty = false
					stateSync:FireClient(player, buildSnapshot(player, session.profile))
				end
			end
		end
	end)

	-- Autosave, staggered so players don't all hit the DataStore budget together.
	task.spawn(function()
		while true do
			task.wait(10)
			for player, session in sessions do
				if not session.core.released and os.clock() - session.core.lastSave >= AUTOSAVE_INTERVAL then
					task.spawn(saveSession, player, session, false)
				end
			end
		end
	end)

	-- Shutdown: release every session still open, then wait for EVERY save, release and load
	-- in flight (including releases PlayerRemoving started before this ran, SEC-3), and only
	-- then, with whatever budget is left, for the released callbacks (leaderboard flushes).
	game:BindToClose(function()
		local open: { Player } = {}
		for player in sessions do
			table.insert(open, player)
		end
		for _, player in open do
			task.spawn(onPlayerRemoving, player)
		end
		local deadline = os.clock() + SHUTDOWN_BUDGET
		while (core.AnyBusy() or next(loading) ~= nil) and os.clock() < deadline do
			task.wait(0.1)
		end
		while releasedJobs > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
