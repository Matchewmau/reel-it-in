--!strict
-- Phase 3.1 "Tide Reset" prestige: the reset itself and the Tide Pearl upgrade shop.
-- Tunables and formulas live in Config/Prestige.luau; this service only validates and
-- applies them.
--
-- What a reset does (one profile mutation, no yields in between):
--   * resets  Gold, Gold pond slots (back to PondConfig.FreeSlots), every creature in the
--             pond and the backpack, and the lifetime-Gold counter that priced the reset
--   * keeps   rods (stars, shards), rod pity and Gold pulls bought, baits, the Fish Index
--             and Mutation Index (discoveries, records, milestones, permanent Luck),
--             lifetime stats and leaderboards, quests, the login ladder, settings, Robux
--             purchases and pass slots, referral and notification state
--   * pays    Prestige.PearlsFor(lifetime Gold since the last reset) Tide Pearls and
--             raises the Tide level by one (Tide 1 opens the Ember Grotto)
-- Why rods are kept: they are the gacha collection (odds, pity and a Gold price that
-- grows with pulls bought), and the Mythic rod is the ~8-10 h chase. Wiping them every
-- ~2-3 h run would put the Mythic out of reach for anyone who resets and turn every
-- Gold pull into a rental. Baits are small consumables, mostly earned from quests and
-- the login ladder; wiping them would only punish players for saving them.
-- tools/sim/prestige.luau simulates exactly this split.
--
-- The Tidekeeper's Exchange (Prestige.Shop) changes the reset itself:
--   * Keepsake Tank keeps the N fish with the highest pond income as locked trophies in the
--     backpack (no income, no sale, no pond slot: they keep the collection, not the run)
--   * Deep Foundations keeps Gold pond slots 5-7 (the requirement, Prestige.Requirement, is slot 10)
--   * Seed Purse starts the run with Gold that does not count as earned (no Pearls back)
--
-- Requests (Net.luau): TideReset(confirm, expectedLevel), BuyTideUpgrade(upgradeId),
-- BuyTideShopItem(itemId), SetTideToggle(itemId, enabled).
-- Events (GameEvents): TideReset (amount = Pearls), PrestigeUpgrade (cost in Pearls; Exchange
-- purchases too, with `shop = true`).
-- Replicates: Player attribute `TideLevel`; `snapshot.prestige` (Types.PrestigeView).
--
-- F6 Challenge Tides (retention build, Group C; rules in Prestige.ChallengeTides). From Tide 3 a
-- run can be played under one rule (no bait, the starter rod only, or one water):
--   * ChooseChallengeTide(ruleId): at the very start of a run (Prestige.IsFreshRun) the rule
--     starts now; later in a run it is armed and starts at the next Tide Reset, so a rule always
--     covers a whole run. One rule at a time; refused while a line is out.
--   * AbandonChallengeTide(): drops an active or armed rule. No penalty: nothing earned is lost.
--   * ChallengeAllows (registered with FishingService.SetChallengeGate) refuses the forbidden
--     bait / rod / water at every cast and rod equip (reason "ChallengeRule").
--   * A Tide Reset under an active rule completes it: Pearls as normal plus the rule's title
--     (IndexService.GrantTitle) and pond trim (owned with the title). No extra Pearls, Gold,
--     Luck or odds. An armed rule becomes active at that reset.
-- Events: ChallengeTideStart { ruleId }, ChallengeTideComplete { ruleId, level }.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local Titles = require(Shared.Config.Titles)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local FishingService = require(script.Parent.FishingService)
local MonetizationService = require(script.Parent.MonetizationService)
local IndexService = require(script.Parent.IndexService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile
type ChallengeKind = Types.ChallengeKind

local UPGRADE_RATE_SECONDS = 0.25
local TOGGLE_RATE_SECONDS = 0.25
-- Passive income raises lifetime Gold every second without a StateSync; this often the
-- service checks whether the Pearls a reset would pay changed, and only then syncs.
local PENDING_CHECK_SECONDS = 5
-- F6: seconds between ChooseChallengeTide / AbandonChallengeTide requests per player.
local CHALLENGE_RATE_SECONDS = 1
-- Longest rule id accepted from a client (Prestige asserts every id fits; DataService's limit).
local MAX_RULE_ID_LENGTH = 32

local PrestigeService = {}

local lastPending: { [Player]: number } = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

local function syncAttribute(player: Player, profile: Profile)
	player:SetAttribute("TideLevel", profile.prestige.level)
end

-- Builds the client view (Types.PrestigeView).
local function buildView(profile: Profile): Types.PrestigeView
	local prestige = profile.prestige
	local pending = Prestige.PearlsFor(prestige.lifetimeSinceReset)
	local met, requirement = Prestige.MeetsRequirement(profile.slotsUnlocked)
	return {
		level = prestige.level,
		currency = prestige.currency,
		lifetimeSinceReset = math.floor(prestige.lifetimeSinceReset),
		upgrades = table.clone(prestige.upgrades),
		shop = table.clone(prestige.shop),
		toggles = table.clone(prestige.toggles),
		totalCurrencyEarned = prestige.totalCurrencyEarned,
		pending = pending,
		canReset = met and pending > 0,
		requirement = requirement,
		nextPearlAt = math.ceil(Prestige.GoldForPearls(pending + 1)),
		challenge = table.clone(profile.challenge), -- F6
	}
end

local function countCreatures(profile: Profile): number
	local count = 0
	for _ in profile.creatures do
		count += 1
	end
	return count
end

-- F6: what a rule does the moment it starts. Starter Rod puts the allowed rod in hand (the cast
-- would refuse any other); the other rules only refuse at the next cast.
local function applyChallengeStart(player: Player, profile: Profile, rule: Prestige.ChallengeRuleDef)
	profile.challenge.startedAt = os.time()
	if rule.allowRod and profile.rods[rule.allowRod] then
		profile.equippedRod = rule.allowRod
		player:SetAttribute("RodId", rule.allowRod)
	end
	GameEvents.Fire(player, "ChallengeTideStart", 1, { ruleId = rule.id })
end

-- F6: a Tide Reset finished the run. Pays an active rule (title + trim) and starts an armed one.
-- Returns the line for the reset toast ("" = nothing to say).
local function settleChallengeOnReset(player: Player, profile: Profile): string
	local challenge = profile.challenge
	local active = Prestige.ActiveChallenge(challenge)
	if active then
		local title = Titles.Get(active.titleId)
		local isNew = title ~= nil and IndexService.GrantTitle(player, active.titleId)
		challenge.ruleId = ""
		challenge.startedAt = 0
		GameEvents.Fire(player, "ChallengeTideComplete", 1, { ruleId = active.id, level = profile.prestige.level })
		if title and isNew then
			return ` Challenge Tide complete: "{title.name}" title and the {active.trimName}!`
		end
		return ` Challenge Tide "{active.name}" complete again!`
	end
	if Prestige.ChallengePending(challenge) then
		local rule = Prestige.GetChallenge(challenge.ruleId)
		if rule then
			applyChallengeStart(player, profile, rule)
			return ` Challenge Tide "{rule.name}" starts now.`
		end
		challenge.ruleId = ""
	end
	return ""
end

local function handleReset(player: Player, confirm: any, expectedLevel: any): { [string]: any }
	if not RateLimiter.Check(player, "TideReset", Prestige.ResetCooldownSeconds) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	-- The client sends the Tide level it showed in its confirm step, so a stale panel or a
	-- repeated request can never reset twice.
	-- A Tide level is a whole number >= 0: NaN, inf, fractions and negatives are bad input,
	-- not a stale panel, so they get "Invalid request." rather than "Your Tide level changed".
	if
		confirm ~= true
		or type(expectedLevel) ~= "number"
		or expectedLevel ~= expectedLevel
		or expectedLevel < 0
		or expectedLevel ~= math.floor(expectedLevel)
		or expectedLevel == math.huge
	then
		return fail("Invalid request.")
	end
	local prestige = profile.prestige
	if expectedLevel ~= prestige.level then
		return fail("Your Tide level changed. Check the Tide page and try again.")
	end
	local met, requirement = Prestige.MeetsRequirement(profile.slotsUnlocked)
	if not met then
		return fail(`{requirement} to do a Tide Reset.`)
	end
	local pearls = Prestige.PearlsFor(prestige.lifetimeSinceReset)
	if pearls < 1 then
		return fail("Earn some more Gold first.")
	end
	if FishingService.IsFishing(player) or player:GetAttribute("FishingState") ~= "Idle" then
		return fail("Reel in your line first.")
	end
	if player:GetAttribute("HeldUid") ~= nil then
		return fail("Put away the fish you're holding first.")
	end

	-- The reset: one synchronous block, nothing here yields.
	local lifetimeGold = math.floor(prestige.lifetimeSinceReset)
	local goldWiped = math.floor(profile.gold)
	local creaturesWiped = countCreatures(profile)
	local slotsBefore = profile.slotsUnlocked
	local kept = Prestige.PickKeepsakes(profile.creatures, Prestige.KeptFish(prestige))
	local keptCount = #kept
	-- Seed Purse Gold is set directly, not through DataService.AddGold: it was not earned,
	-- so it must not count toward the next reset's Pearls or the Gold Earned board.
	profile.gold = Prestige.StartingGold(prestige)
	profile.slotsUnlocked = PondConfig.FreeSlots + Prestige.KeptSlots(prestige)
	-- Keepsakes stay in the backpack as locked trophies: they earn nothing and can't be
	-- placed or sold, so a run still starts from zero income (Types.CreatureInstance).
	profile.creatures = {}
	profile.pond = {}
	for _, creature in kept do
		creature.keepsake = true
		creature.locked = true
		profile.creatures[creature.uid] = creature
	end
	prestige.level += 1
	prestige.currency += pearls
	prestige.totalCurrencyEarned += pearls
	prestige.lifetimeSinceReset = 0
	prestige.lastResetAt = os.time()
	-- F6: an active Challenge Tide is complete; an armed one starts with the new run.
	local challengeText = settleChallengeOnReset(player, profile)

	-- Replication and side effects, after the state is consistent.
	player:SetAttribute("Gold", math.floor(profile.gold))
	syncAttribute(player, profile)
	PondService.Recompute(player)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "TideReset", pearls, {
		level = prestige.level,
		lifetimeGold = lifetimeGold,
		goldWiped = goldWiped,
		creaturesWiped = creaturesWiped - keptCount,
		creaturesKept = keptCount,
		startingGold = profile.gold,
		slotsBefore = slotsBefore,
	})
	-- A reset is the biggest single change a save can see: write it now rather than at the
	-- next autosave (the request is rate-limited and needs a full slot ladder in between).
	task.spawn(DataService.SaveNow, player)

	local unlocked: { string } = {}
	for biome, level in Prestige.BiomeUnlocks do
		if level == prestige.level then
			table.insert(unlocked, biome)
		end
	end
	table.sort(unlocked)
	local unlockText = if #unlocked > 0 then ` New water unlocked: {table.concat(unlocked, ", ")}!` else ""
	Net.Event("Notify"):FireClient(
		player,
		`The tide turns! Tide level {prestige.level}: +{pearls} {Prestige.CurrencyName}.{unlockText}{challengeText}`,
		"good"
	)
	return { ok = true, pearls = pearls, level = prestige.level, currency = prestige.currency }
end

local function handleBuyUpgrade(player: Player, upgradeId: any): { [string]: any }
	if not RateLimiter.Check(player, "BuyTideUpgrade", UPGRADE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(upgradeId) ~= "string" then
		return fail("Invalid request.")
	end
	local def = Prestige.GetUpgrade(upgradeId)
	if not def then
		return fail("Unknown upgrade.")
	end
	local prestige = profile.prestige
	local level = prestige.upgrades[def.id] or 0
	local cost = Prestige.UpgradeCost(def, level)
	if not cost then
		return fail(`{def.name} is already at max level.`)
	end
	if prestige.currency < cost then
		return fail(`You need {Format.Number(cost)} {Prestige.CurrencyName}.`)
	end

	prestige.currency -= cost
	prestige.upgrades[def.id] = level + 1
	-- Income multipliers show up in GoldPerSec right away.
	PondService.Recompute(player)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "PrestigeUpgrade", 1, { upgradeId = def.id, level = level + 1, cost = cost })
	return { ok = true, upgradeId = def.id, level = level + 1, currency = prestige.currency }
end

local function handleBuyShopItem(player: Player, itemId: any): { [string]: any }
	if not RateLimiter.Check(player, "BuyTideShopItem", UPGRADE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(itemId) ~= "string" then
		return fail("Invalid request.")
	end
	local def = Prestige.GetShopItem(itemId)
	if not def then
		return fail("Unknown item.")
	end
	local prestige = profile.prestige
	if prestige.level < def.tideLevel then
		return fail(`{def.name} opens at Tide level {def.tideLevel}.`)
	end
	local level = prestige.shop[def.id] or 0
	local cost = Prestige.ShopCost(def, level)
	if not cost then
		return fail(`You already own every level of {def.name}.`)
	end
	if prestige.currency < cost then
		return fail(`You need {Format.Number(cost)} {Prestige.CurrencyName}.`)
	end

	prestige.currency -= cost
	prestige.shop[def.id] = level + 1
	if def.baits then
		for baitId, amount in def.baits do
			profile.baits[baitId] = (profile.baits[baitId] or 0) + amount
		end
	end
	if def.rodSkin then
		-- Wear it straight away; the Tide page can take it off again.
		profile.cosmetics.rodSkin = def.rodSkin
		MonetizationService.RefreshCosmetics(player)
	end
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "PrestigeUpgrade", 1, { upgradeId = def.id, level = level + 1, cost = cost, shop = true })
	return { ok = true, itemId = def.id, level = level + 1, currency = prestige.currency }
end

local function handleSetToggle(player: Player, itemId: any, enabled: any): { [string]: any }
	if not RateLimiter.Check(player, "SetTideToggle", TOGGLE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(itemId) ~= "string" or type(enabled) ~= "boolean" then
		return fail("Invalid request.")
	end
	local def = Prestige.GetShopItem(itemId)
	if not def or def.toggle ~= true then
		return fail("That can't be switched.")
	end
	if (profile.prestige.shop[def.id] or 0) <= 0 then
		return fail(`You don't own {def.name} yet.`)
	end
	profile.prestige.toggles[def.id] = enabled
	DataService.MarkDirty(player)
	return { ok = true, itemId = def.id, enabled = enabled }
end

-- F6 Challenge Tides ---------------------------------------------------------------------

-- Whether the player's Challenge Tide rule allows `id` of `kind` ("Bait" = a bait id about to be
-- spent, "Rod" = a rod id, "Biome" = a water). Returns (allowed, message for a refusal).
-- FishingService calls it at every cast and rod equip (registered in Init: SetChallengeGate).
-- Only an active rule refuses anything; an armed one waits for the next reset.
function PrestigeService.ChallengeAllows(player: Player, kind: ChallengeKind, id: string): (boolean, string?)
	local profile = DataService.Get(player)
	if not profile then
		return true, nil
	end
	return Prestige.ChallengeAllows(Prestige.ActiveChallenge(profile.challenge), kind, id)
end

-- ChooseChallengeTide(ruleId: string) -> { ok, challenge, started }
local function handleChooseChallenge(player: Player, ruleId: any): { [string]: any }
	if not RateLimiter.Check(player, "ChooseChallengeTide", CHALLENGE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(ruleId) ~= "string" or #ruleId == 0 or #ruleId > MAX_RULE_ID_LENGTH then
		return fail("Invalid request.")
	end
	local rule = Prestige.GetChallenge(ruleId)
	if not rule then
		return fail("Unknown Challenge Tide.")
	end
	local prestige = profile.prestige
	local unlockTide = Prestige.ChallengeTides.UnlockTide
	if prestige.level < unlockTide then
		return fail(`Challenge Tides open at Tide level {unlockTide}.`)
	end
	if rule.water and not Prestige.IsBiomeUnlocked(prestige.level, rule.water) then
		return fail("That water isn't open to you yet.")
	end
	if profile.challenge.ruleId ~= "" then
		return fail("Drop your current Challenge Tide first.")
	end
	if FishingService.IsFishing(player) or player:GetAttribute("FishingState") ~= "Idle" then
		return fail("Reel in your line first.")
	end

	profile.challenge.ruleId = rule.id
	profile.challenge.startedAt = 0
	local started = Prestige.IsFreshRun(prestige, profile.slotsUnlocked, prestige.lifetimeSinceReset)
	if started then
		applyChallengeStart(player, profile, rule)
	end
	DataService.MarkDirty(player)
	Net.Event("Notify"):FireClient(
		player,
		if started
			then `Challenge Tide "{rule.name}" is on for this run. Buy every Gold slot and reset to earn its title.`
			else `Challenge Tide "{rule.name}" starts at your next Tide Reset.`,
		"good"
	)
	return { ok = true, challenge = table.clone(profile.challenge), started = started }
end

-- AbandonChallengeTide() -> { ok }. Always allowed: the run, its Gold and its fish are untouched.
local function handleAbandonChallenge(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "AbandonChallengeTide", CHALLENGE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	local rule = Prestige.GetChallenge(profile.challenge.ruleId)
	if profile.challenge.ruleId == "" then
		return fail("No Challenge Tide to drop.")
	end
	profile.challenge.ruleId = ""
	profile.challenge.startedAt = 0
	DataService.MarkDirty(player)
	Net.Event("Notify"):FireClient(
		player,
		`Challenge Tide{if rule then ` "{rule.name}"` else ""} dropped. Play on as normal: nothing was lost.`,
		"info"
	)
	return { ok = true, challenge = table.clone(profile.challenge) }
end

-- DevService (Studio only): set the Tide level and/or grant Pearls for QA.
function PrestigeService.DevSet(player: Player, level: number?, pearls: number?): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	if level then
		profile.prestige.level = math.max(0, math.floor(level))
	end
	if pearls then
		profile.prestige.currency += math.max(0, math.floor(pearls))
	end
	syncAttribute(player, profile)
	DataService.MarkDirty(player)
	return true
end

function PrestigeService.Init()
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		syncAttribute(player, profile)
	end)
	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if profile then
			local view = buildView(profile)
			lastPending[player] = view.pending
			snapshot.prestige = view
		end
	end)
	Net.Handle("TideReset", handleReset)
	Net.Handle("BuyTideUpgrade", handleBuyUpgrade)
	Net.Handle("BuyTideShopItem", handleBuyShopItem)
	Net.Handle("SetTideToggle", handleSetToggle)
	Net.Handle("ChooseChallengeTide", handleChooseChallenge)
	Net.Handle("AbandonChallengeTide", handleAbandonChallenge)
	FishingService.SetChallengeGate(PrestigeService.ChallengeAllows)
end

function PrestigeService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastPending[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(PENDING_CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				local profile = DataService.Get(player)
				if profile and Prestige.PearlsFor(profile.prestige.lifetimeSinceReset) ~= lastPending[player] then
					DataService.MarkDirty(player)
				end
			end
		end
	end)
end

return PrestigeService
