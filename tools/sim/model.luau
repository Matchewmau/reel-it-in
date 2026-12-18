-- Shared player model for the pacing sims (longhorizon.luau, prestige.luau).
-- Runs the REAL shared config modules outside Roblox (via Lune, through loader.luau).
--
-- Three archetypes (2026-12-18 audit, P1-1: "the sims model a player who never uses bait,
-- never takes the welcome pull early and never pays"):
--
--   baseline  the model every pacing number before the audit came from, kept unchanged so old
--             runs can be compared: Gold only from pond income, sales and duplicate refunds; no
--             bait unless the chase-bait flags give it free; the free welcome pull taken when the
--             ladder reaches pulls (after slot 8 in slots-first mode); no rod Colossal bonus.
--   guided    plays the way the game teaches it (the default and what --strict judges):
--               * the 7-step guide in order (Config/Quests Guide, lifetime counts as QuestService),
--                 each step paid max(flat, income x seconds) plus its bait; step 6 is the free
--                 welcome pull at minute ~3-4 (Rods.IsWelcomePull), step 7 slot 4
--               * one play session a calendar day (--daily hours): on each new day the login
--                 ladder (Config/DailyRewards), three random daily quests (Config/Quests Daily,
--                 progress from the same events and filters QuestService uses), the Merchant's
--                 deal when the DailyMerchant quest asks for it, and offline pay for the 24 h
--                 away (PondConfig.Offline, at 1x live Gold, with the Still Waters upgrade)
--               * first-catch Gold (IndexRewards.FirstCatchGold) and every Fish Index milestone
--                 claimed the moment it completes: Gold, every bait it grants, Luck, the free pull
--               * bait on every cast: chase bait first (Roe, Phoenix, Amethyst), then the water's
--                 Rare counter bait, bought at its real price (Config/Baits) whenever a bundle
--                 costs at most --baitseconds of pond income, then Uncommon, then Common bait
--                 (the starter 25 each, rebought at 50 per 10). Common bait is refunded on a lost
--                 fish (Rarities.RefundsLostFishBait)
--               * the Bait Crate at its real price and stock (Baits.Crate: 500k, 15 a 15-min
--                 rotation, pity), opened while the rotation's crates cost at most --crateshare
--                 of the rotation's pond income
--               * the server's roll: Creatures.ComposeRollContext (rod x (1 + pond aura + Index
--                 Luck) x bait Luck), pond fishing auras (Dragon's Hoard, Lure Light), the rod's
--                 Colossal bonus, bait weight / mutation tier perks through Mutations.CombineBonus,
--                 MergeAffinity and MergeUnlocks, and Cosmic Tide's Starfall as its time average
--               * retention build, Group C (2026-12-19; --noretention turns all three off):
--                 the Angler's Logbook (Config/Logbook: +100 stamps a finished daily, the week's
--                 five goals from Logbook.WeeklyGoals on the play calendar, +300 each, pages paid
--                 as LogbookService: Gold max(flat, income x 45 s), bait, Amethyst on 10/20/30;
--                 solo, so a "with a friend" goal never completes), the River and Abyss
--                 Expeditions (Config/Expeditions, the same StepMatches / CellsIn, Gold max(flat,
--                 income x s), step bait, the final Phoenix Ember) and the Secret Compass
--                 (Creatures.SecretPity through Expeditions.PityStatus and ComposeRollContext's
--                 secretPityReady: the counter moves on every cast in a finished water, a landed
--                 Secret resets it, a lost one keeps it; --nopity turns only the Compass off)
--               * --challenge <ruleId>: a Challenge Tide rule for the run (Prestige.ChallengeTides:
--                 BareHook = bare hook and no crates, StarterRod = fish with the Driftwood Rod,
--                 OneWaterFreshwater / OneWaterSaltwater = one water and its own Common bait, no crates)
--   payer     guided plus both Robux pond passes (+4 slots from minute 0, Config/Monetization):
--             the slots earn Gold, but (P1-3) their income is not "earned": it stays off the Gold
--             Earned board and out of the Tide Pearl payout, as PondService pays it
--
-- Still left out of every archetype (each is listed so a reader knows the model's edge):
-- friends / party / ride-along Luck and Gold, neighbour Blessings, live events (every
-- multiplier 1x), referral rewards, the rewarded offline ad, Static Surge, reel difficulty by
-- rarity (one flat --reel success), the backpack cap and auto-lock (the best fish stay in the
-- pond and the rest are sold), the Ember Grotto (Thermal) after a Tide Reset, the Angler's Club.
--
-- Extending the model (a new Gold, bait or reward source):
--   * Gold: call addGold(amount, "<source>") inside Model.Run (pass `false` as the third argument
--     when the server pays it with countsAsEarned = false). The source name shows up in
--     longhorizon.luau's "Gold by source" line; spend through spend(amount, "<sink>").
--   * Bait: addBait(baitId, count). pickBait() uses chase bait first, then the water's counter
--     bait, so a new bait only needs a place in its `order` list if it should be used differently.
--   * Something that follows play: fire(eventName, amount, context) mirrors GameEvents, so guide
--     steps and daily quests whose `event` matches progress on their own. Add new per-day work to
--     startDay(), per-catch work to cast(), and per-second work to the main loop.
--   * State that survives a Tide Reset goes in Carry (NewCarry); per-run state stays local to Run.
--   * Gate new behaviour on `guided` (or a new Settings flag with a default in DefaultSettings),
--     so --baseline keeps reproducing the pre-audit numbers.
-- Read Config values through requireNode so the sim runs the real tables.
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local Baits = requireNode(shared.Config.Baits)
local PondConfig = requireNode(shared.Config.PondConfig)
local Weather = requireNode(shared.Config.Weather)
local IndexRewards = requireNode(shared.Config.IndexRewards)
local MutationIndex = requireNode(shared.Config.MutationIndex)
local Seasons = requireNode(shared.Config.Seasons)
local ReelMastery = requireNode(shared.Config.ReelMastery)
local Quests = requireNode(shared.Config.Quests)
local DailyRewards = requireNode(shared.Config.DailyRewards)
local Prestige = requireNode(shared.Config.Prestige)
local Monetization = requireNode(shared.Config.Monetization)
local Logbook = requireNode(shared.Config.Logbook)
local Expeditions = requireNode(shared.Config.Expeditions)
local Weighted = requireNode(shared.Util.Weighted)

local Model = {}

Model.Archetypes = { "baseline", "guided", "payer" }

-- Run 1 fishes the two starting waters only: the Ember Grotto (Thermal) opens after a Tide Reset.
Model.Biomes = { "Freshwater", "Saltwater" }

-- Rod roster, ordered by rarity.
local rodIds: { string } = {}
for id in Rods.Defs do
	table.insert(rodIds, id)
end
table.sort(rodIds, function(a, b)
	return Rarities.Info[Rods.Defs[a].rarity].order < Rarities.Info[Rods.Defs[b].rarity].order
end)
Model.RodIds = rodIds

-- "All species" is the Basin Bestiary (CompleteAll): Secrets have their own milestone.
local speciesCount, secretCount = 0, 0
for _, species in Creatures.List do
	if table.find(Model.Biomes, species.biome) then
		if Rarities.CountsForCompletion(species.rarity) then
			speciesCount += 1
		else
			secretCount += 1
		end
	end
end
Model.SpeciesCount = speciesCount
Model.SecretCount = secretCount

-- Both Robux pond passes (Pond Expansion I + Master Aquarium), from the real catalog.
local PASS_SLOTS = 0
for _, item in Monetization.Items do
	if item.kind == "GamePass" and item.grants.pondSlots then
		PASS_SLOTS += item.grants.pondSlots
	end
end
Model.PassSlots = PASS_SLOTS

-- Rare counter bait per water and the water's Uncommon and Common bait (Config/Baits).
local WATER_BAIT: { [string]: { rare: string, uncommon: string, common: string } } = {}
for _, biome in Model.Biomes do
	local entry = {}
	for _, id in Baits.DisplayOrder do
		local def = Baits.Defs[id]
		if def.biome == biome and def.price then
			if def.rarity == "Rare" and not entry.rare and def.rarityMultipliers then
				entry.rare = id -- the water's rarity bait (Glowing Firefly) ...
			elseif def.rarity == "Rare" and not entry.rare then
				entry.rare = id -- ... or its only Rare bait (Squid Ink Capsule)
			elseif def.rarity == "Uncommon" then
				entry.uncommon = id
			elseif def.rarity == "Common" then
				entry.common = id
			end
		end
	end
	assert(entry.rare and entry.uncommon and entry.common, `model: missing counter bait for {biome}`)
	WATER_BAIT[biome] = entry
end
local CHASE_BAITS = { "StarlightRoe", "PhoenixEmber", "AmethystLure" }
Model.ChaseBaits = CHASE_BAITS

-- Settings ----------------------------------------------------------------------------------

export type Settings = {
	archetype: string,
	reel: number, -- share of bites landed
	cycle: number, -- seconds per cast
	perfect: number, -- share of landed catches that are Perfect
	daily: number, -- hours of play per calendar day (one session a day)
	cheapest: boolean,
	clear: boolean,
	noindex: boolean,
	norotate: boolean,
	uniform: boolean,
	chaseRate: { [string]: number }, -- free chase bait per hour of play (baseline sweeps)
	chaseLump: { [string]: number }, -- free chase bait granted at rewardAt minutes
	rewardAt: number,
	baitSeconds: number, -- guided: buy a Rare bundle when it costs <= this many s of income
	crateShare: number, -- guided: share of a rotation's pond income spent on crates (0 = none)
	offline: boolean, -- guided: offline pay on each new day
	retention: boolean, -- guided: Logbook, Expeditions and the Secret Compass (Group C)
	pity: boolean, -- guided + retention: the Secret Compass (Creatures.SecretPity)
	challenge: string?, -- a Prestige.ChallengeTides rule id for every run (nil = none)
	-- guided (2026-12-19, 14-slot pond): once the next Gold slot costs more than splitMinutes of
	-- pond income, this share of every Gold income goes to rod pulls while the rest saves for the
	-- slot (0 = the old slots-first buyer: no paid pull before the last Gold slot)
	pullShare: number,
	splitMinutes: number,
}

function Model.DefaultSettings(): Settings
	return {
		archetype = "guided",
		reel = 0.85,
		cycle = 22,
		perfect = 0.3,
		daily = 1,
		cheapest = false,
		clear = false,
		noindex = false,
		norotate = false,
		uniform = false,
		chaseRate = { StarlightRoe = 0, PhoenixEmber = 0, AmethystLure = 0 },
		chaseLump = { StarlightRoe = 0, PhoenixEmber = 0, AmethystLure = 0 },
		rewardAt = 4,
		-- A bundle at <= 60 s of income: the "costs about a minute" line the pacing targets use
		-- (Rare bait from ~minute 4, 40k per 5 against ~700 Gold/s).
		baitSeconds = 60,
		-- 10% of income on crates: a player who opens some, not all, of the 15 while saving for
		-- slots (all 15 from ~85k Gold/s, about hour 1.5-2).
		crateShare = 0.10,
		offline = true,
		retention = true,
		pity = true,
		challenge = nil,
		-- Half to the Shrine, half to the pond, once the next slot is more than 30 min of income
		-- away: the NEXT GOAL card always shows the slot (GoalTracker), but at 35M a pull is minutes
		-- of income from hour ~1, so a slots-only player (pullShare 0) is not a real one: with 14
		-- Gold slots they would make no paid pull for 10+ hours. A judgement call, not live data;
		-- longhorizon.luau reports --pullshare 0 / 0.25 / 0.75 and --cheapest beside it.
		pullShare = 0.5,
		splitMinutes = 30,
	}
end

-- Carried state (kept through a Tide Reset, as PrestigeService does) ---------------------------

export type Carry = {
	owned: { [string]: { stars: number, shards: number } },
	pity: any, -- Rods.RodPity: Gold pulls' Epic / Legendary / Mythic counters
	pullsBought: number,
	discovered: { [string]: boolean },
	discoveredCount: number,
	secretsFound: number,
	indexStats: { [string]: any },
	claimed: { [string]: boolean },
	milestoneLuck: number,
	indexLuck: number,
	baits: { [string]: number },
	cratePity: number,
	guideStep: number,
	counts: { [string]: number },
	ladderDays: number,
	prestige: any, -- Prestige.Default() state
	weather: string,
	weatherEnds: number,
	clock: number,
	playTime: number, -- seconds of play so far (all runs)
	calendarStart: number,
	day: number, -- calendar days started
	dailies: { any },
	merchantBought: { [number]: boolean },
	-- Retention build (Group C): saved like the profile's logbook / expeditions / secretPity.
	logbook: { season: number, week: number, stamps: number, pagesClaimed: number, weekly: { any } },
	expeditions: { [string]: { step: number, progress: number } },
	secretPity: { [string]: number },
}

function Model.NewCarry(rng: any, settings: Settings): Carry
	local longestCycle = 1
	for _, rotation in Seasons.List do
		longestCycle = math.max(longestCycle, rotation.periodSeconds)
	end
	local baits: { [string]: number } = {}
	if settings.archetype ~= "baseline" then
		for id, count in Baits.Starter do
			baits[id] = count
		end
	end
	return {
		owned = { [Rods.Starter] = { stars = 1, shards = 0 } },
		pity = Rods.NewPity(),
		pullsBought = 0,
		discovered = {},
		discoveredCount = 0,
		secretsFound = 0,
		indexStats = {},
		claimed = {},
		milestoneLuck = 0,
		indexLuck = 0,
		baits = baits,
		cratePity = 0,
		guideStep = 1,
		counts = {},
		ladderDays = 0,
		prestige = Prestige.Default(),
		weather = Weather.Calm,
		weatherEnds = if settings.clear then math.huge else Weather.OpeningCalmSeconds,
		clock = Weather.StartClockTime,
		playTime = 0,
		-- Seasonal species: play time maps onto the UTC calendar at --daily hours a day, from a
		-- random point of the longest rotation cycle.
		calendarStart = Seasons.Anchor + rng:NextNumber() * longestCycle,
		day = 0,
		dailies = {},
		merchantBought = {},
		logbook = { season = 0, week = 0, stamps = 0, pagesClaimed = 0, weekly = {} },
		expeditions = {},
		secretPity = {},
	}
end

-- One run ------------------------------------------------------------------------------------

export type RunResult = {
	slots: { [number]: number }, -- slot -> second of the run it was bought
	rods: { [string]: number }, -- rod id -> second it was first owned
	allSpecies: number?,
	firstSecret: number?,
	allSecrets: number?,
	ladderDone: number?,
	welcomePullAt: number?,
	guideDoneAt: number?,
	income: { [number]: number }, -- checkpoint -> Gold/s
	indexLuck: { [number]: number },
	cells: { [number]: number },
	cheapestItem: { [number]: number? }, -- checkpoint -> seconds of income (nil = nothing left)
	pullSeconds: { [number]: number? }, -- checkpoint -> one Gold pull in seconds of income
	pulls: number,
	mythicPulls: number?, -- pulls made (this run) when the Mythic rod landed
	casts: number,
	catches: number,
	perfects: number,
	weatherSeconds: { [string]: number },
	baitsUsed: { [string]: number },
	goldBy: { [string]: number }, -- Gold by source
	spentBy: { [string]: number }, -- Gold by sink
	earned: number, -- counts as earned (board, Pearls)
	unearned: number, -- paid but not earned (pass-slot income, Seed Purse)
	crates: number,
	endTime: number, -- run length in seconds
	-- Retention build (Group C)
	expeditionDone: { [string]: number }, -- chain id -> second of the run it finished
	pityFired: number, -- casts that were the Secret Compass's guaranteed one
	pitySecrets: number, -- Secrets landed from a guaranteed cast
	logbookPages: number, -- pages paid this run (bonus pages included)
	logbookSeasons: { [number]: number }, -- season -> pages claimed when it ended (or so far)
	weeklyDone: number,
	weeklyRolled: number,
}

export type Limits = {
	horizon: number, -- run length cap (seconds)
	checkpoints: { number }?,
	stopAfterSlot8: number?, -- end the run this many seconds after `stopSlot` is bought
	stopSlot: number?, -- the slot that starts that clock (default the Tide Reset requirement)
	-- Tide Reset state for this run (prestige.luau): Rising Tide etc. read carry.prestige.
}

local function newResult(): RunResult
	return {
		slots = {},
		rods = {},
		income = {},
		indexLuck = {},
		cells = {},
		cheapestItem = {},
		pullSeconds = {},
		pulls = 0,
		casts = 0,
		catches = 0,
		perfects = 0,
		weatherSeconds = {},
		baitsUsed = {},
		goldBy = {},
		spentBy = {},
		earned = 0,
		unearned = 0,
		crates = 0,
		endTime = 0,
		expeditionDone = {},
		pityFired = 0,
		pitySecrets = 0,
		logbookPages = 0,
		logbookSeasons = {},
		weeklyDone = 0,
		weeklyRolled = 0,
	}
end

function Model.Run(rng: any, settings: Settings, carry: Carry, limits: Limits): RunResult
	local result = newResult()
	local guided = settings.archetype ~= "baseline"
	local retention = guided and settings.retention
	local challenge = if settings.challenge then Prestige.GetChallenge(settings.challenge) else nil
	assert(settings.challenge == nil or challenge ~= nil, `model: unknown challenge {settings.challenge}`)
	local passSlots = if settings.archetype == "payer" then PASS_SLOTS else 0
	local prestige = carry.prestige
	local incomeMult = Prestige.GetMultiplier(prestige, "PondIncome")
	local checkpoints = limits.checkpoints or {}
	local checkpoint = 1
	for id in carry.owned do
		result.rods[id] = 0
	end

	-- Run state. Seed Purse Gold is not earned (no Pearls back); kept slots as PrestigeService.
	local gold = Prestige.StartingGold(prestige)
	result.unearned += gold
	local slots = PondConfig.FreeSlots + Prestige.KeptSlots(prestige)
	local pond: { any } = {}
	local income, earnedIncome = 0, 0 -- pond Gold/s, and the part that counts as earned
	local fishing = { luckBonus = 0, weightBonus = 0, rarePlusBonus = 0 }
	local combo = 0
	local bestRod = Rods.Starter
	local crateRotation, cratesOpened = -1, 0
	local stockChase: { [string]: number } = { StarlightRoe = 0, PhoenixEmber = 0, AmethystLure = 0 }
	local now = 0 -- second of the run
	-- Split buying (settings.pullShare): Gold set aside for rod pulls while saving for a far slot.
	local pullBank = 0
	local splitting = false

	local fireEarn: (number) -> () = function(_amount: number) end
	local function addGold(amount: number, source: string, earned: boolean?)
		if amount <= 0 then
			return
		end
		gold += amount
		if splitting then
			pullBank += amount * settings.pullShare
		end
		result.goldBy[source] = (result.goldBy[source] or 0) + amount
		if earned == false then
			result.unearned += amount
		else
			result.earned += amount
			prestige.lifetimeSinceReset += amount
			if guided and source ~= "quests" then
				fireEarn(amount)
			end
		end
	end
	local function spend(amount: number, sink: string)
		gold -= amount
		pullBank = math.min(pullBank, math.max(0, gold))
		result.spentBy[sink] = (result.spentBy[sink] or 0) + amount
	end
	local function addBait(id: string, amount: number)
		carry.baits[id] = (carry.baits[id] or 0) + amount
	end

	local function refreshBestRod()
		if challenge and challenge.forbids == "Rod" then
			bestRod = challenge.allowRod or Rods.Starter -- the only rod the cast accepts
			return
		end
		local bestLuck = -1
		for id, state in carry.owned do
			local luck = Rods.GetStats(id, state.stars).luck
			if luck > bestLuck then
				bestLuck, bestRod = luck, id
			end
		end
	end
	refreshBestRod()

	local function allRodsOwned(): boolean
		for _, id in rodIds do
			if not carry.owned[id] then
				return false
			end
		end
		return true
	end

	local function cheapestFusion(): (string?, number)
		local bestId, bestCost = nil, math.huge
		for id, state in carry.owned do
			if state.stars < Rods.Stars.Max then
				local cost = Rods.FuseCost(Rods.Defs[id], state.stars)
				if cost < bestCost then
					bestId, bestCost = id, cost
				end
			end
		end
		return bestId, bestCost
	end

	-- Next ladder item (slot, pull, fusion) and its price; nil = ladder done.
	local function nextPurchase(): (string?, number)
		local slotCost = PondConfig.SlotCosts[slots + 1]
		local pulling = not allRodsOwned()
		local pullCost = if pulling then Rods.GetPullCost(carry.pullsBought) else math.huge
		if guided and pulling and carry.pullsBought == 0 then
			-- The welcome pull is the guide's (its finale since F2), not a ladder purchase.
			pullCost = Rods.Gacha.PullCost
		end
		if slotCost and (not settings.cheapest or slotCost <= pullCost) then
			return "slot", slotCost
		end
		if pulling then
			return "pull", pullCost
		end
		local fuseId, fuseCost = cheapestFusion()
		if fuseId then
			return "fuse", fuseCost
		end
		return nil, 0
	end

	local function pullOnce(time: number, minRarity: any)
		result.pulls += 1
		local rodId, newPity = Rods.RollPull(rng, carry.pity, nil, minRarity)
		if Rods.Defs[rodId].rarity == "Mythic" then
			result.mythicPulls = result.mythicPulls or result.pulls
		end
		carry.pity = newPity
		local state = carry.owned[rodId]
		if state then
			local duplicate = Rods.ApplyDuplicate(state, Rods.Defs[rodId])
			addGold(duplicate.refundGold, "refund")
		else
			carry.owned[rodId] = { stars = 1, shards = 0 }
			result.rods[rodId] = time
		end
	end

	-- Pond income: the best `slots` non-trophy fish (and `passSlots` more) are slotted; the rest
	-- are sold. Earned income = the Gold slots' share (PondService.EarnedIncome's rule: the
	-- `slotsUnlocked` best-earning slots count, pass slots don't).
	local function recomputeIncome()
		local breakdown = PondConfig.ComputeIncome(pond, { incomeMultiplier = incomeMult })
		local total = breakdown.total
		local starfall = 1
		if guided and breakdown.activeAuras.CosmicTide then
			-- Starfall: x2 for 30 s every 300 s, as its time average.
			local aura = PondConfig.Auras.CosmicTide
			starfall = 1 + (aura.starfallMultiplier - 1) * aura.starfallDuration / aura.starfallInterval
		end
		income = total * starfall
		if passSlots > 0 then
			local values = {}
			for _, value in breakdown.perSlot do
				table.insert(values, value)
			end
			table.sort(values, function(a, b)
				return a > b
			end)
			local earned = 0
			for index = 1, math.min(slots, #values) do
				earned += values[index]
			end
			earnedIncome = earned * starfall
		else
			earnedIncome = income
		end
		if guided then
			fishing = PondConfig.GetFishingModifiers(pond)
		end
	end

	-- Quest bookkeeping (QuestService) -------------------------------------------------------
	local function grantQuest(def: any)
		local gold = math.max(def.rewardGold, math.floor(income * (def.rewardIncomeSeconds or 0)))
		addGold(gold, "quests")
		if def.rewardBait then
			addBait(def.rewardBait.id, def.rewardBait.amount)
		end
	end
	-- Angler's Logbook (LogbookService) -----------------------------------------------------
	local function calendarNow(): number
		return carry.calendarStart + carry.playTime * 24 / settings.daily
	end
	local function logbookCurrent()
		local book = carry.logbook
		local week = Logbook.WeekOf(calendarNow())
		local season = Logbook.SeasonOfWeek(week)
		if book.season ~= season then
			if book.season > 0 then
				result.logbookSeasons[book.season] = book.pagesClaimed
			end
			book.season, book.stamps, book.pagesClaimed = season, 0, 0
		end
		if book.week ~= week then
			book.week = week
			book.weekly = {}
			for _, def in Logbook.WeeklyGoals(week) do
				table.insert(book.weekly, { def = def, progress = 0, done = false })
				result.weeklyRolled += 1
			end
		end
	end
	local function addStamps(stamps: number)
		local book = carry.logbook
		book.stamps += stamps
		while book.pagesClaimed < Logbook.PagesFor(book.stamps) do
			book.pagesClaimed += 1
			result.logbookPages += 1
			result.logbookSeasons[book.season] = book.pagesClaimed
			local reward = Logbook.PageReward(book.pagesClaimed, book.season)
			if reward.gold then
				addGold(Logbook.PageGoldAt(income), "logbook")
			end
			for _, bait in { reward.bait, reward.chaseBait } do
				if bait then
					addBait(bait.id, bait.amount)
				end
			end
		end
	end
	local function logbookEvent(name: string, amount: number, context: { [string]: any })
		logbookCurrent()
		local env = {
			weather = carry.weather,
			night = not settings.clear and Weather.IsNight(carry.clock),
			withFriend = false, -- the model plays alone
		}
		for _, entry in carry.logbook.weekly do
			if not entry.done and entry.def.event == name and Logbook.Matches(entry.def, context, env) then
				entry.progress = math.min(entry.def.goal, entry.progress + amount)
				if entry.progress >= entry.def.goal then
					entry.done = true
					result.weeklyDone += 1
					addStamps(Logbook.StampsPerWeekly)
				end
			end
		end
	end

	-- Expeditions (ExpeditionService): River and Abyss (the model fishes the two starting waters).
	local function expeditionEntry(chain: any): { step: number, progress: number }
		local entry = carry.expeditions[chain.id]
		if not entry then
			entry = { step = 1, progress = 0 }
			carry.expeditions[chain.id] = entry
		end
		return entry
	end
	local function settleExpedition(chain: any)
		while true do
			local entry = expeditionEntry(chain)
			local step = chain.steps[entry.step]
			if not step then
				return
			end
			if step.kind == "MutationCells" then
				entry.progress = Expeditions.CellsIn(carry.indexStats, chain.biome)
			end
			if entry.progress < step.goal then
				return
			end
			entry.step += 1
			entry.progress = 0
			addGold(Expeditions.StepGold(step, income), "expedition")
			if step.bait then
				addBait(step.bait.id, step.bait.amount)
			end
			if entry.step > Expeditions.StepCount then
				addBait(chain.finalBait.id, chain.finalBait.amount)
				carry.secretPity[chain.biome] = 0
				result.expeditionDone[chain.id] = now
			end
		end
	end
	local function expeditionCatch(context: { [string]: any })
		local chain = Expeditions.ForBiome(context.biome)
		if not chain or not table.find(Model.Biomes, chain.biome) then
			return
		end
		local entry = expeditionEntry(chain)
		local step = chain.steps[entry.step]
		if step and step.kind == "Catch" then
			local env = { weather = carry.weather, night = not settings.clear and Weather.IsNight(carry.clock) }
			if Expeditions.StepMatches(chain, step, context, env) then
				entry.progress = math.min(step.goal, entry.progress + 1)
			end
		end
		settleExpedition(chain)
	end

	local function fire(name: string, amount: number, context: { [string]: any }?, absolute: boolean?)
		if not guided then
			return
		end
		if absolute then
			carry.counts[name] = math.max(carry.counts[name] or 0, amount)
		else
			carry.counts[name] = (carry.counts[name] or 0) + amount
		end
		while true do
			local step = Quests.Guide[carry.guideStep]
			if not step or (carry.counts[step.event] or 0) < step.goal then
				break
			end
			carry.guideStep += 1
			grantQuest(step)
			if carry.guideStep > #Quests.Guide then
				result.guideDoneAt = result.guideDoneAt or now
			end
		end
		for _, entry in carry.dailies do
			local def = entry.def
			if not entry.done and def.event == name and Quests.Matches(def, context or {}) then
				entry.progress = math.min(entry.goal, entry.progress + amount)
				if entry.progress >= entry.goal then
					entry.done = true
					grantQuest(def)
					if retention then
						logbookCurrent()
						addStamps(Logbook.StampsPerDaily)
					end
				end
			end
		end
		if retention and (name == "Catch" or name == "PerfectCatch") then
			logbookEvent(name, amount, context or {})
			if name == "Catch" then
				expeditionCatch(context or {})
			end
		end
	end

	-- EarnGold dailies read lifetime earned Gold (QuestService.tickEarnGold).
	fireEarn = function(amount: number)
		fire("EarnGold", amount)
	end

	-- Fish Index milestones: claimed the moment they complete (IndexService.ClaimIndexReward).
	local function claimMilestones(time: number)
		for _, def in IndexRewards.Milestones do
			if not carry.claimed[def.id] then
				local _, _, done = IndexRewards.GetProgress(def, carry.discovered)
				if done then
					carry.claimed[def.id] = true
					carry.milestoneLuck += def.reward.luckBonus
					if guided then
						addGold(IndexRewards.ComputeGold(def.reward, income), "index")
						for _, grant in IndexRewards.BaitGrants(def.reward) do
							addBait(grant.baitId, grant.count)
						end
						if def.reward.freeRodPull and not allRodsOwned() then
							pullOnce(time, nil)
							refreshBestRod()
						end
					end
				end
			end
		end
	end

	-- A new calendar day (guided): offline pay, login ladder, three dailies, the Merchant deal.
	local function startDay(time: number)
		carry.day += 1
		if retention then
			logbookCurrent()
		end
		if carry.day > 1 and settings.offline and PondConfig.Offline.Enabled then
			-- One session a day: away for the rest of the day. 1x live Gold (P1-4).
			local away = 86_400 - settings.daily * 3600
			if away >= PondConfig.Offline.MinSeconds then
				local cap = PondConfig.Offline.MaxSeconds * Prestige.GetMultiplier(prestige, "OfflineCap")
				local rate = PondConfig.Offline.Rate * Prestige.GetMultiplier(prestige, "OfflineRate")
				local seconds = math.min(away, cap) * rate
				addGold(math.floor(earnedIncome * seconds), "offline")
				addGold(math.floor((income - earnedIncome) * seconds), "offline", false)
			end
		end
		carry.ladderDays += 1
		local reward = DailyRewards.GetReward(carry.ladderDays)
		addGold(DailyRewards.ComputeGold(reward, income), "ladder")
		for _, grant in reward.baits do
			addBait(grant.id, grant.amount)
		end
		-- Three dailies, drawn as QuestService.rollDaily does.
		local pool = table.clone(Quests.Daily)
		carry.dailies = {}
		for _ = 1, Quests.DailyCount do
			local def = table.remove(pool, rng:NextInteger(1, #pool))
			local goal = def.goal
			if def.goalIncomeSeconds then
				goal = math.max(goal, math.floor(income * def.goalIncomeSeconds))
			end
			table.insert(carry.dailies, { def = def, goal = goal, progress = 0, done = false })
		end
		-- The Merchant's deal, bought when a daily asks for it (a 15-min rotation of the UTC day).
		for _, entry in carry.dailies do
			if entry.def.event == "MerchantBuy" then
				local rotation = math.floor((carry.calendarStart + carry.playTime * 24 / settings.daily) / 900)
				local deal = Baits.GetMerchantDeal(rotation, false)
				if gold >= deal.salePrice then
					spend(deal.salePrice, "merchant")
					addBait(deal.baitId, Baits.Defs[deal.baitId].bundle)
					fire("MerchantBuy", 1)
				end
			end
		end
		local _ = time
	end

	-- Bait for one cast in `biome`: returns the def (nil = bare hook).
	local function pickBait(biome: string): any
		if challenge and challenge.forbids == "Bait" then
			return nil -- Bare Hook: every cast is a bare hook
		end
		if not guided then
			for _, baitId in CHASE_BAITS do
				if stockChase[baitId] >= 1 then
					stockChase[baitId] -= 1
					result.baitsUsed[baitId] = (result.baitsUsed[baitId] or 0) + 1
					return Baits.Defs[baitId]
				end
			end
			return nil
		end
		local water = WATER_BAIT[biome]
		local order = { CHASE_BAITS[1], CHASE_BAITS[2], CHASE_BAITS[3], water.rare, water.uncommon, water.common }
		if challenge and challenge.waterBaitOnly then
			-- One Water: that water's own bait, up to the rule's rarity (Prestige.ChallengeAllows).
			order = {}
			for _, baitId in { water.rare, water.uncommon, water.common } do
				if Prestige.ChallengeAllows(challenge, "Bait", baitId) then
					table.insert(order, baitId)
				end
			end
		end
		for _, baitId in order do
			local def = Baits.Defs[baitId]
			if (carry.baits[baitId] or 0) < 1 and def.price then
				-- Counter bait: Rare when a bundle is cheap against income, Common always.
				local cheap = if def.rarity == "Rare"
					then def.price <= settings.baitSeconds * income
					else def.rarity == "Common"
				if cheap and gold >= def.price then
					spend(def.price, "bait")
					addBait(baitId, def.bundle)
				end
			end
			if (carry.baits[baitId] or 0) >= 1 then
				carry.baits[baitId] -= 1
				result.baitsUsed[baitId] = (result.baitsUsed[baitId] or 0) + 1
				return def
			end
		end
		return nil
	end

	local function openCrates(time: number)
		local rotation = math.floor(carry.playTime / Baits.Merchant.RotationSeconds)
		if rotation ~= crateRotation then
			crateRotation, cratesOpened = rotation, 0
		end
		local cost = Baits.Crate.Cost
		local budget = settings.crateShare * income * Baits.Merchant.RotationSeconds
		while cratesOpened < Baits.Crate.StockPerRotation and (cratesOpened + 1) * cost <= budget and gold >= cost do
			spend(cost, "crates")
			cratesOpened += 1
			result.crates += 1
			local entry, newPity = Baits.RollCrate(rng, carry.cratePity)
			carry.cratePity = newPity
			addBait(entry.baitId, entry.amount)
		end
		local _ = time
	end

	local function rollSpecies(biome: any, rarity: any): any
		local index = if settings.uniform then nil else carry.discovered
		local speciesNow = carry.calendarStart + carry.playTime * 24 / settings.daily
		if settings.norotate then
			for order = Rarities.Info[rarity].order, 1, -1 do
				local pool = Creatures.GetPool(biome, Rarities.Order[order])
				if #pool > 0 then
					if index == nil then
						return pool[rng:NextInteger(1, #pool)]
					end
					return pool[Weighted.PickIndex(rng, Creatures.SpeciesWeights(pool, index))]
				end
			end
		end
		return Creatures.RollSpecies(rng, biome, rarity, speciesNow, index)
	end

	local function cast(time: number)
		result.casts += 1
		-- Guided picks bait for the water first; baseline keeps the old draw order.
		local biome = if guided then Model.Biomes[if rng:NextNumber() < 0.5 then 1 else 2] else nil
		if challenge and challenge.forbids == "Biome" then
			biome = challenge.water -- One Water: every cast in the rule's water
		end
		local bait = pickBait(biome or "Freshwater")
		-- The Secret Compass, as ExpeditionService: read before the cast's roll, counted after.
		local pityReady = false
		if retention and settings.pity and biome then
			local status = Expeditions.PityStatus(carry.expeditions, carry.secretPity, biome)
			pityReady = status.ready
			if status.owned then
				carry.secretPity[biome] = math.min(status.threshold, status.casts + 1)
			end
			if pityReady then
				result.pityFired += 1
			end
		end
		local landed = rng:NextNumber() < settings.reel
		if not landed then
			combo = 0
			if guided and bait and Rarities.RefundsLostFishBait(bait.rarity) then
				-- The bait is spent on the bite; Common bait comes back after a lost fish.
				addBait(bait.id, 1)
			end
			return
		end
		result.catches += 1
		biome = biome or Model.Biomes[if rng:NextNumber() < 0.5 then 1 else 2]
		local stats = Rods.GetStats(bestRod, carry.owned[bestRod].stars)
		local rodDef = Rods.Defs[bestRod]
		local weatherDef = Weather.Get(carry.weather)
		local context
		if guided then
			context = Creatures.ComposeRollContext({
				rodLuck = stats.luck,
				pondLuckBonus = fishing.luckBonus,
				indexLuckBonus = carry.indexLuck,
				baitLuck = if bait then bait.luck else Baits.NoBaitLuck,
				rarityMultipliers = if bait then bait.rarityMultipliers else nil,
				minRarity = if bait then bait.minRarity else nil,
				floorTilt = if bait then bait.floorTilt else nil,
				socialLuck = 1,
				liveLuck = 1,
				pondRarePlusBonus = fishing.rarePlusBonus,
				weatherRarePlusBonus = weatherDef.rarePlusBonus,
				secretPityReady = pityReady,
			})
		else
			context = {
				luck = stats.luck * (1 + carry.indexLuck),
				rarePlusBonus = weatherDef.rarePlusBonus,
				rarityMultipliers = if bait then bait.rarityMultipliers else nil,
				minRarity = if bait then bait.minRarity else nil,
				floorTilt = if bait then bait.floorTilt else nil,
			}
		end
		local rarity = Creatures.RollRarity(rng, context)
		if rarity == "Secret" and carry.secretPity[biome] then
			carry.secretPity[biome] = 0 -- a landed Secret resets the Compass
			if pityReady then
				result.pitySecrets += 1
			end
		end
		local species = rollSpecies(biome, rarity)
		local baitWeight = if bait and bait.weightPowerMult then bait.weightPowerMult else 1
		local ratio, colossal = Creatures.RollWeightRatio(
			rng,
			stats.weight * (1 + (if guided then fishing.weightBonus else 0)) * baitWeight,
			if bait then bait.minWeightRatio else nil,
			if guided then 1 + stats.colossalBonus else nil
		)
		local perfect = rng:NextNumber() < settings.perfect
		if perfect then
			combo = ReelMastery.NextCombo(combo)
			result.perfects += 1
			ratio = ReelMastery.ApplyPerfectRatio(ratio, colossal, ReelMastery.PerfectBonus(combo))
		else
			combo = 0
		end
		-- The server's merge (FishingService): Mutations.CombineBonus, MergeAffinity, MergeUnlocks.
		local mutations = Mutations.RollAll(rng, {
			mutationBonus = Mutations.CombineBonus(
				stats.mutationBonus,
				if bait and bait.mutationBonus then bait.mutationBonus else 0,
				1
			),
			isNight = not settings.clear and Weather.IsNight(carry.clock),
			weather = carry.weather,
			affinity = Mutations.MergeAffinity(rodDef.mutationAffinity, if bait then bait.mutationAffinity else nil),
			unlocked = Mutations.MergeUnlocks(rodDef.unlocksMutations, if bait then bait.unlocksMutations else nil),
		})
		local caught = {
			uid = "sim",
			speciesId = species.id,
			weight = species.baseWeight * ratio,
			mutation = Mutations.Primary(mutations),
			mutations = mutations,
			colossal = colossal,
			caughtAt = 0,
		}
		if not carry.discovered[species.id] then
			carry.discovered[species.id] = true
			if guided then
				addGold(IndexRewards.FirstCatchGold(species.rarity, income), "firstCatch")
			end
			if Rarities.CountsForCompletion(species.rarity) then
				carry.discoveredCount += 1
				if carry.discoveredCount == speciesCount then
					result.allSpecies = time
				end
			else
				carry.secretsFound += 1
				result.firstSecret = result.firstSecret or time
				if carry.secretsFound == secretCount then
					result.allSecrets = time
				end
			end
		end
		local stat = carry.indexStats[species.id]
		if not stat then
			stat = { count = 0, bestWeight = 0, mutations = {} }
			carry.indexStats[species.id] = stat
		end
		if #mutations == 0 then
			stat.mutations.Normal = true
		end
		for _, id in mutations do
			stat.mutations[id] = true
		end
		if colossal then
			stat.colossal = true
		end
		fire("Catch", 1, {
			biome = biome,
			rarity = species.rarity,
			mutation = caught.mutation,
			ratio = ratio,
			speciesId = species.id,
		})
		if perfect then
			fire("PerfectCatch", 1, { speciesId = species.id, rarity = species.rarity })
		end
		if biome == "Saltwater" then
			-- FishingService fires SaltwaterCatch after a validated Saltwater catch (guide step 6
			-- "Catch a fish in the Abyss" since F2).
			fire("SaltwaterCatch", 1)
		end
		claimMilestones(time)
		if not settings.noindex then
			carry.indexLuck =
				MutationIndex.TotalLuck(carry.milestoneLuck, MutationIndex.Summarize(carry.indexStats).luck)
		end
		table.insert(pond, caught)
		table.sort(pond, function(a, b)
			return Creatures.BaseIncome(a) > Creatures.BaseIncome(b)
		end)
		while #pond > slots + passSlots do
			addGold(Prestige.SellValue(prestige, table.remove(pond)), "sell")
			fire("Sell", 1)
		end
		recomputeIncome()
		fire("PondSlotted", #pond, nil, true)
	end

	local horizon = limits.horizon
	local nextCast = settings.cycle
	local dayLength = settings.daily * 3600
	local slot8At: number? = nil -- when limits.stopSlot was bought (prestige.luau's reset clock)
	local stopSlot = limits.stopSlot or Prestige.Requirement.GoldSlots
	for time = 1, horizon do
		now = time
		carry.playTime += 1
		if guided and (carry.day == 0 or carry.playTime >= carry.day * dayLength) then
			startDay(time)
		end
		addGold(earnedIncome, "pond")
		if income > earnedIncome then
			addGold(income - earnedIncome, "pond", false)
		end
		-- Free chase bait from the sweep flags. Baseline: its only chase bait. Guided: extra supply
		-- on top of the crate and rewards (economy.luau's SUPPLY_CEILING comes from this sweep).
		for _, baitId in CHASE_BAITS do
			stockChase[baitId] += settings.chaseRate[baitId] / 3600
		end
		if time == math.floor(settings.rewardAt * 60) then
			for _, baitId in CHASE_BAITS do
				stockChase[baitId] += settings.chaseLump[baitId]
			end
		end
		if guided then
			for _, baitId in CHASE_BAITS do
				if stockChase[baitId] >= 1 then
					local whole = math.floor(stockChase[baitId])
					stockChase[baitId] -= whole
					addBait(baitId, whole)
				end
			end
		end
		result.weatherSeconds[carry.weather] = (result.weatherSeconds[carry.weather] or 0) + 1
		if carry.playTime >= carry.weatherEnds then
			carry.weather = Weather.RollNext(rng, carry.weather)
			carry.weatherEnds = carry.playTime + Weather.RollDuration(rng, carry.weather)
		end
		carry.clock = (carry.clock + 24 / Weather.DayLengthSeconds) % 24

		if time >= nextCast then
			nextCast += settings.cycle
			cast(time)
		end

		-- The free welcome pull at the Shrine (Rods.IsWelcomePull): a guide step that asks for a
		-- RodPull (the pre-F2 step 6), or the finale once the guide is done (F2: ExpandPond's
		-- rewardWelcomePull; the client opens the pull card then).
		local guideStepDef = Quests.Guide[carry.guideStep]
		local lastStep = Quests.Guide[#Quests.Guide]
		local finale = carry.guideStep > #Quests.Guide and lastStep ~= nil and lastStep.rewardWelcomePull == true
		if guided and ((guideStepDef and guideStepDef.event == "RodPull") or (finale and carry.pullsBought == 0)) then
			if Rods.IsWelcomePull(carry.pullsBought, 1) then
				carry.pullsBought += 1
				pullOnce(time, Rods.WelcomeMinRarity())
				result.welcomePullAt = time
				refreshBestRod()
			end
			fire("RodPull", 1)
		end

		-- Split buying: while the next Gold slot is far (more than splitMinutes of income) and a
		-- rod is still missing, pullShare of every Gold income is set aside for the Shrine.
		local function buyPulls(budget: number)
			while not allRodsOwned() do
				local welcome = Rods.IsWelcomePull(carry.pullsBought, 1)
				local single = Rods.GetPullCost(carry.pullsBought)
				local multiCost = Rods.GetMultiCost(carry.pullsBought)
				local count = if not welcome
						and budget >= multiCost
						and gold >= multiCost
					then Rods.Gacha.MultiCount
					else 1
				local cost = if count == 1 then single else multiCost
				if budget < cost or gold < cost then
					return budget
				end
				spend(cost, "pulls")
				budget -= cost
				carry.pullsBought += count
				for index = 1, count do
					pullOnce(time, if welcome and index == 1 then Rods.WelcomeMinRarity() else nil)
				end
				fire("RodPull", count)
				refreshBestRod()
			end
			return budget
		end
		if guided and settings.pullShare > 0 then
			local nextSlotCost = PondConfig.SlotCosts[slots + 1]
			splitting = nextSlotCost ~= nil
				and not allRodsOwned()
				and carry.pullsBought > 0
				and nextSlotCost > settings.splitMinutes * 60 * income
			if not splitting then
				pullBank = 0
			elseif pullBank > 0 then
				pullBank = math.max(0, buyPulls(math.min(pullBank, gold)))
			end
		end

		-- Spend greedily on the next ladder item (the pull bank is not the slot's money).
		while true do
			local kind, cost = nextPurchase()
			if not kind or gold - (if kind == "slot" then pullBank else 0) < cost then
				break
			end
			if kind == "slot" then
				spend(cost, "slots")
				slots += 1
				result.slots[slots] = time
				if slots == stopSlot then
					slot8At = time
				end
				fire("BuySlot", 1)
				recomputeIncome()
			elseif kind == "pull" then
				pullBank = 0
				buyPulls(gold)
			else
				spend(cost, "fusion")
				local fuseId = cheapestFusion()
				assert(fuseId, "fusion purchase with nothing to fuse")
				Rods.ApplyDuplicate(carry.owned[fuseId], Rods.Defs[fuseId])
				refreshBestRod()
			end
		end
		local cratesUseful = not (challenge and (challenge.forbids == "Bait" or challenge.waterBaitOnly))
		if guided and settings.crateShare > 0 and time % 30 == 0 and cratesUseful then
			openCrates(time)
		end
		if not result.ladderDone and nextPurchase() == nil then
			result.ladderDone = time
		end

		local mark = checkpoints[checkpoint]
		if mark and time == mark then
			result.income[mark] = income
			result.indexLuck[mark] = carry.indexLuck
			result.cells[mark] = MutationIndex.Summarize(carry.indexStats).cells
			local kind, cost = nextPurchase()
			if kind == "pull" then
				-- Pulls are flat-priced tickets: price the decision as the expected Gold to the next NEW
				-- rod (pull price / chance a pull is a rod not yet owned).
				local newChance = 0
				for _, entry in Rods.GetPullOdds(carry.pity) do
					if not carry.owned[entry.rodId] then
						newChance += entry.pct / 100
					end
				end
				cost = if newChance > 0 then cost / newChance else math.huge
			end
			result.cheapestItem[mark] = if kind and income > 0 then cost / income else nil
			result.pullSeconds[mark] = if income > 0 then Rods.Gacha.PullCost / income else nil
			checkpoint += 1
		end

		if slot8At and limits.stopAfterSlot8 and time >= slot8At + limits.stopAfterSlot8 then
			result.endTime = time
			return result
		end
	end
	result.endTime = horizon
	return result
end

return Model
