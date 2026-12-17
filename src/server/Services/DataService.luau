--!strict
-- Player data persistence.
--
--   * One DataStore key per player holding { data = Profile, lock = SessionLock }.
--   * Session locking through UpdateAsync: a profile that is live on another
--     server is never loaded here, so two servers can't overwrite each other.
--   * A failed load NEVER falls back to default data on a live server (the player
--     is kicked instead), so a DataStore outage can't wipe progress.
--   * In Studio without DataStore access, profiles are in-memory only ("mock").
--
-- Other services mutate the Profile table directly on the server and call
-- MarkDirty(player) to push a fresh snapshot to the owning client.

local DataStoreService = game:GetService("DataStoreService")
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

local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type Profile = Types.Profile
type MutationId = Types.MutationId
type PlayerSettings = Types.PlayerSettings

type SessionLock = { jobId: string, time: number }
type Envelope = { data: Profile?, lock: SessionLock? }
type Session = {
	profile: Profile,
	mock: boolean,
	dirty: boolean,
	lastSave: number,
}

local STORE_NAME = "PlayerData_v1"
local PROFILE_VERSION = 1
local LOCK_TIMEOUT = 15 * 60 -- a lock older than this is considered abandoned
local AUTOSAVE_INTERVAL = 90
local LOAD_ATTEMPTS = 4
local SAVE_ATTEMPTS = 3
local SYNC_INTERVAL = 0.25
local MAX_PURCHASE_HISTORY = 100
local STUDIO_SAVES_ATTRIBUTE = "StudioSavesEnabled" -- opt-in switch for saving during Studio playtests

local DataService = {}

local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local releasing: { [Player]: boolean } = {}
local loadedCallbacks: { (Player, Profile) -> () } = {}
local releasingCallbacks: { (Player, Profile) -> () } = {}
local snapshotExtensions: { (Player, { [string]: any }) -> () } = {}

local store: DataStore? = nil
local forceMock = false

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
		creatures = {},
		pond = {},
		nextUid = 1,
		rods = { [Rods.Starter] = { stars = 1, shards = 0 } },
		equippedRod = Rods.Starter,
		baits = table.clone(Baits.Starter),
		equippedBait = Baits.DefaultEquipped,
		pity = { rod = 0, bait = 0 },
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
		referral = { referredBy = 0, inviteeRewarded = false, inviterRewards = 0, credited = {} },
		notify = { promptedAt = 0 },
		-- Phase 3.1: Tide Reset prestige (PrestigeService)
		prestige = Prestige.Default(),
		-- Phase 3.3 (MonetizationService)
		cosmetics = { rodSkin = "" },
		club = { lastBaitDay = 0 },
		lastOffline = { gold = 0, at = 0, doubled = false },
		merchant = { rotationId = 0, bought = 0 },
		crate = { rotationId = 0, opened = 0 },
	}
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
	for slotKey, uid in profile.pond do
		if not profile.creatures[uid] then
			profile.pond[slotKey] = nil
		end
	end
end

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function lockIsForeign(lock: SessionLock?): boolean
	return lock ~= nil and lock.jobId ~= game.JobId and os.time() - lock.time < LOCK_TIMEOUT
end

-- Returns (profile, isMock). nil profile = could not load safely.
local function loadProfile(player: Player): (Profile?, boolean)
	local dataStore = store
	if forceMock or not dataStore then
		return defaultProfile(), true
	end

	local key = keyFor(player)
	for attempt = 1, LOAD_ATTEMPTS do
		local locked = false
		local loaded: Profile? = nil

		local function transform(old: Envelope?): Envelope?
			local envelope: Envelope = old or {}
			if lockIsForeign(envelope.lock) then
				locked = true
				return nil -- cancel the write
			end
			locked = false
			envelope.lock = { jobId = game.JobId, time = os.time() }
			envelope.data = envelope.data or defaultProfile()
			loaded = envelope.data
			return envelope
		end
		local ok, err = pcall(function()
			-- Cast: the API types the transform as returning (value, userIds, metadata).
			dataStore:UpdateAsync(key, transform :: any)
		end)

		if ok and loaded then
			return loaded, false
		end
		if not ok then
			warn(`[DataService] Load attempt {attempt} failed for {player.Name}: {err}`)
		end
		if not player:IsDescendantOf(Players) then
			return nil, false
		end
		-- A foreign lock usually means the previous server is still saving.
		task.wait(if locked then 6 else 2 ^ attempt)
	end

	if RunService:IsStudio() then
		warn("[DataService] DataStore unavailable in Studio - using an in-memory profile (nothing will be saved).")
		return defaultProfile(), true
	end
	return nil, false
end

local function saveProfile(player: Player, release: boolean): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	session.profile.lastSeen = os.time()
	session.lastSave = os.clock()

	local dataStore = store
	if session.mock or not dataStore then
		return true
	end

	local key = keyFor(player)
	local profile = session.profile
	for attempt = 1, SAVE_ATTEMPTS do
		local stolen = false
		local function transform(old: Envelope?): Envelope?
			local envelope: Envelope = old or {}
			if lockIsForeign(envelope.lock) then
				stolen = true
				return nil
			end
			envelope.data = profile
			envelope.lock = if release then nil else { jobId = game.JobId, time = os.time() }
			return envelope
		end
		local ok, err = pcall(function()
			dataStore:UpdateAsync(key, transform :: any)
		end)

		if ok and not stolen then
			return true
		end
		if stolen then
			-- Another server owns this profile now; writing would clobber it.
			warn(`[DataService] Session lock for {player.Name} was taken by another server - save skipped.`)
			return false
		end
		warn(`[DataService] Save attempt {attempt} failed for {player.Name}: {err}`)
		if attempt < SAVE_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false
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
	local profile, mock = loadProfile(player)
	loading[player] = nil

	if not player:IsDescendantOf(Players) then
		-- Left while loading. Release the lock we may have taken.
		if profile and not mock then
			sessions[player] = { profile = profile, mock = false, dirty = false, lastSave = os.clock() }
			saveProfile(player, true)
			sessions[player] = nil
		end
		return
	end
	if not profile then
		player:Kick("We couldn't load your save data safely. Your progress is untouched - please rejoin in a moment.")
		return
	end

	reconcile(profile)
	sessions[player] = { profile = profile, mock = mock, dirty = true, lastSave = os.clock() }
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

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session or releasing[player] then
		return
	end
	releasing[player] = true
	for _, callback in releasingCallbacks do
		local ok, err = pcall(function()
			callback(player, session.profile)
		end)
		if not ok then
			warn(`[DataService] ProfileReleasing callback failed: {err}`)
		end
	end
	saveProfile(player, true)
	sessions[player] = nil
	releasing[player] = nil
end

-- Public API ----------------------------------------------------------------------

function DataService.Get(player: Player): Profile?
	local session = sessions[player]
	return if session then session.profile else nil
end

function DataService.OnProfileLoaded(callback: (Player, Profile) -> ())
	table.insert(loadedCallbacks, callback)
end

-- Called just before a profile is saved and released (player leaving).
function DataService.OnProfileReleasing(callback: (Player, Profile) -> ())
	table.insert(releasingCallbacks, callback)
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
	if not session or amount <= 0 then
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

function DataService.HasPurchase(player: Player, purchaseId: string): boolean
	local profile = DataService.Get(player)
	return profile ~= nil and table.find(profile.purchases, purchaseId) ~= nil
end

-- Immediate save (used after Robux purchases). Returns success.
function DataService.SaveNow(player: Player): boolean
	return saveProfile(player, false)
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

	Net.Handle("GetState", function(player: Player): { [string]: any }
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
				if os.clock() - session.lastSave >= AUTOSAVE_INTERVAL then
					task.spawn(saveProfile, player, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in sessions do
			pending += 1
			task.spawn(function()
				onPlayerRemoving(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
