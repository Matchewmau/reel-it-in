-- Phase 3.1 "Tide Reset" prestige: config checks + a multi-run simulation of the real
-- Config/Prestige.luau against the real Gold ladder.
--
-- Called from economy.luau (`lune run tools/sim/economy.luau`), so the standard command
-- list runs it. Can also be run on its own for a longer report:
--   lune run tools/sim/prestige.luau --standalone [--players N (40)] [--resets R (5)] [--wait M (30)] [--seed S (1)]
--                                                 [--noretention]
--
-- The player model is longhorizon.luau's (a cast every 22 s, 85% reel success, 30%
-- Perfect, real weather + day/night, permanent Index Luck, best fish slotted and the
-- rest sold; Gold buys the next slot, then rod pulls, then fusion). On top of that:
--   * the player resets --wait minutes after owning the requirement slot (Prestige.Requirement:
--     slot 10 since 2026-12-19, was slot 8 = every Gold slot), every run
--   * a reset wipes Gold, slots (back to the 4 free ones) and every creature; rods, stars, pity,
--     Gold pulls bought, discovered species and the Mutation Index carry over, as in
--     PrestigeService
--   * Pearls go into Rising Tide, Appraiser's Favour and the Tidekeeper's Exchange items
--     that speed a run up (Seed Purse, Deep Foundations), cheapest first
--     once their Tide shelf is open: the purchases this model can see (offline pay, the
--     reel zone, the Auto-Appraiser, the finish and the Geode Satchel are not modelled),
--     so the speed-up here is the most Pearls can buy for active play
--   * a reset starts with Seed Purse Gold (not counted as earned) and keeps Deep
--     Foundations slots, as PrestigeService does; Keepsake Tank fish are trophies that
--     earn nothing, so they are left out (first pass kept them earning: runs 4-6 fell to
--     24-36 min)
--   * a control row runs the same resets with the Pearls never spent, to show how much
--     of the speed-up comes from kept rods and Index Luck rather than from Pearls
--   * F6 Challenge Tides (retention build, Group C): players are played to Tide 3
--     (Prestige.ChallengeTides.UnlockTide), then the same saved state plays one more run
--     normally and once under each rule (model.luau --challenge); the challenge run's slot-8
--     time over the normal run's must sit in Prestige.ChallengeTides.TargetRunRatio
-- Like longhorizon, it leaves out quests, dailies, Index Gold, bait and offline pay.
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local Model = require("./model")
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Rods = requireNode(shared.Config.Rods)
local PondConfig = requireNode(shared.Config.PondConfig)
local Prestige = requireNode(shared.Config.Prestige)
local GameEvents = requireNode(Loader.Server.Util.GameEvents)

-- Targets (Phase 3.1 of reports/Reel It In improvement plan.md, plus this file's judgement):
local TARGETS = {
	FirstResetMinHours = 2, -- the reset is behind the requirement wall (slot 10, ~2.5-3 h guided; was slot 8)
	-- Run 2 reaches slot 8 "clearly" faster than run 1 (plan), but not trivially.
	-- 2026-12-18 audit (P1-5): judged on the guided player (tools/sim/model.luau). The old target
	-- text said "under 0.5" while the code accepted 0.85 and measured ~0.61. With the guide, first-
	-- catch Gold and Index milestones paid only once (in run 1), kept rods alone barely speed run 2
	-- (no-Pearl ratio 0.80-0.97), so Pearls carry the speed-up. Measured (40 players, seeds 1-3):
	-- 0.67-0.84. At one session a day the slot-8 purchase often lands on a new day's offline pay
	-- and login reward, so run times bunch at whole play hours and the ratio moves in steps.
	-- Target: run 2 at 0.45-0.85 of run 1 (at least 15% faster, at most about twice as fast).
	-- The "under 0.5" in CLAUDE.md's Prestige row was the old model's number, not a target.
	Run2RatioMax = 0.85, -- unchanged
	Run2RatioMin = 0.45, -- was 0.35
	-- Later runs keep getting faster, but stay at least this long (a run should still be
	-- a play session or two, not a click-through).
	RunMinMinutes = 30,
	-- F6: players in the Challenge Tide trial (each plays to Tide 3, then one run per rule).
	ChallengePlayers = 16,
	ChallengeRunCapSeconds = 30 * 3600, -- a challenge run that never reaches slot 8 stops here
}

local RUN_CAP_SECONDS = 12 * 3600 -- a run that never reaches the requirement slot stops here
-- The slot the reset clock runs from (the requirement). "slot 8" in the names below is the old
-- ladder's requirement; the field still says slot8 for the report's history.
local REQUIRED_SLOT = Prestige.Requirement.GoldSlots
-- --noretention (standalone): play without the retention build's long loops (model.luau).
local retentionOn = true

local function median(values: { number }): number
	local sorted = table.clone(values)
	table.sort(sorted)
	if #sorted == 0 then
		return 0
	end
	local mid = (#sorted + 1) / 2
	local lo, hi = sorted[math.floor(mid)], sorted[math.ceil(mid)]
	return (lo + hi) / 2
end

local function formatTime(seconds: number): string
	if seconds == math.huge then
		return "never"
	end
	if seconds >= 3600 then
		return string.format("%.2f h", seconds / 3600)
	end
	return string.format("%.1f min", seconds / 60)
end

local function formatNumber(n: number): string
	if n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fk", n / 1e3)
	end
	return string.format("%.0f", n)
end

type RunStats = {
	slot8: number, -- seconds from the run's start (math.huge = not within the cap)
	resetAt: number, -- seconds from the run's start
	lifetime: number, -- Gold earned during the run
	pearls: number, -- Pearls the reset paid
	incomeMult: number, -- Rising Tide multiplier during the run
	bestRod: string, -- luckiest rod owned when the run started
}

local function bestRodId(owned: { [string]: { stars: number, shards: number } }): string
	local bestId, bestLuck = Rods.Starter, -1
	for id, state in owned do
		local luck = Rods.GetStats(id, state.stars).luck
		if luck > bestLuck then
			bestId, bestLuck = id, luck
		end
	end
	return bestId
end

-- One simulated player doing `resets` runs of the shared model (tools/sim/model.luau, guided
-- archetype unless `archetype` says otherwise). spendPearls = false is the control.
local function simulatePlayer(
	rng: any,
	resets: number,
	waitSeconds: number,
	spendPearls: boolean,
	archetype: string
): ({ RunStats }, any)
	local settings = Model.DefaultSettings()
	settings.archetype = archetype
	settings.retention = retentionOn
	-- Carried over between runs (PrestigeService keeps these): rods, stars, pity, pulls bought,
	-- discovered species, both Indexes and claimed milestones, baits, the guide, the login
	-- ladder, the calendar and the server's weather.
	local carry = Model.NewCarry(rng, settings)
	local prestige = carry.prestige
	local stats: { RunStats } = {}

	local function buyUpgrades()
		if not spendPearls then
			return
		end
		-- Keepsakes are trophies (no income), so they are not a speed purchase here.
		local speedKinds = { SeedPurse = true, Foundations = true }
		while true do
			local pickId, pickCost, pickShop = nil, math.huge, false
			for _, id in { "RisingTide", "AppraisersFavour" } do
				local def = Prestige.GetUpgrade(id)
				local cost = def and Prestige.UpgradeCost(def, Prestige.GetUpgradeLevel(prestige, id))
				if cost and cost < pickCost then
					pickId, pickCost, pickShop = id, cost, false
				end
			end
			for _, def in Prestige.Shop do
				if speedKinds[def.kind] and prestige.level >= def.tideLevel then
					local cost = Prestige.ShopCost(def, Prestige.GetShopLevel(prestige, def.id))
					if cost and cost < pickCost then
						pickId, pickCost, pickShop = def.id, cost, true
					end
				end
			end
			if not pickId or pickCost > prestige.currency then
				return
			end
			prestige.currency -= pickCost
			if pickShop then
				prestige.shop[pickId] = (prestige.shop[pickId] or 0) + 1
			else
				prestige.upgrades[pickId] = (prestige.upgrades[pickId] or 0) + 1
			end
		end
	end

	for _ = 1, resets + 1 do
		local runStats: RunStats = {
			slot8 = math.huge,
			resetAt = RUN_CAP_SECONDS,
			lifetime = 0,
			pearls = 0,
			incomeMult = Prestige.GetMultiplier(prestige, "PondIncome"),
			bestRod = bestRodId(carry.owned),
		}
		-- Seed Purse Gold, kept slots and the run's earned Gold are handled inside Model.Run.
		local result = Model.Run(rng, settings, carry, { horizon = RUN_CAP_SECONDS, stopAfterSlot8 = waitSeconds })
		runStats.slot8 = result.slots[REQUIRED_SLOT] or math.huge
		runStats.resetAt = result.endTime

		-- The reset, as PrestigeService does it.
		runStats.lifetime = prestige.lifetimeSinceReset
		runStats.pearls = Prestige.PearlsFor(prestige.lifetimeSinceReset)
		prestige.currency += runStats.pearls
		prestige.totalCurrencyEarned += runStats.pearls
		prestige.level += 1
		prestige.lifetimeSinceReset = 0
		buyUpgrades()
		table.insert(stats, runStats)
	end
	return stats, carry
end

-- A deep copy of a model Carry, so one saved state can play several futures.
local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

local function run(options: { players: number, resets: number, wait: number, archetype: string? }?): number
	local archetype = if options and options.archetype then options.archetype else "guided"
	local players = if options then options.players else 40
	local resets = if options then options.resets else 5
	local waitSeconds = (if options then options.wait else 30) * 60
	local rng = Loader.Random.new()
	local failures = 0
	local function check(label: string, condition: boolean, detail: string?)
		if condition then
			print(`  ok    {label}`)
		else
			failures += 1
			print(`  FAIL  {label} {detail or ""}`)
		end
	end

	-- 1. Config checks ------------------------------------------------------------------------
	print("\n== Tide Reset (Phase 3.1): config checks ==")
	local blank = Prestige.Default()
	local neutral = true
	for _, key in { "PondIncome", "SellPrice", "OfflineRate", "OfflineCap", "ReelZone" } do
		if Prestige.GetMultiplier(blank, key) ~= 1 or Prestige.GetMultiplier(nil, key) ~= 1 then
			neutral = false
		end
	end
	check("a profile with no upgrades has every multiplier at 1 (run 1 is unchanged)", neutral)
	check(
		"Tide income multiplier off = ComputeIncome unchanged",
		(function()
			local pond = {
				{
					uid = "a",
					speciesId = Creatures.List[1].id,
					weight = 10,
					mutation = "Normal",
					colossal = false,
					caughtAt = 0,
				},
			}
			return PondConfig.ComputeIncome(pond).total
				== PondConfig.ComputeIncome(pond, { incomeMultiplier = 1 }).total
		end)()
	)
	check(
		"reward is a root curve (exponent 1/3 to 1/2)",
		Prestige.Reward.Exponent >= 1 / 3 and Prestige.Reward.Exponent <= 0.5
	)
	local quadruple = Prestige.PearlsFor(4e9) / math.max(1, Prestige.PearlsFor(1e9))
	check(
		"doubling the Pearls takes 4-8x the Gold",
		quadruple >= 1.25 and quadruple <= 2.05,
		`(x4 Gold -> x{string.format("%.2f", quadruple)} Pearls)`
	)
	local inverseOk = true
	for pearls = 1, 200 do
		if Prestige.PearlsFor(Prestige.GoldForPearls(pearls)) ~= pearls then
			inverseOk = false
		end
	end
	check("GoldForPearls is the exact inverse of PearlsFor", inverseOk)
	check("no Gold, no Pearls", Prestige.PearlsFor(0) == 0 and Prestige.PearlsFor(-5) == 0)
	check(
		"the requirement is slot 10, past the migrated old slot 8 (9) and short of the last Gold slot",
		(Prestige.MeetsRequirement(REQUIRED_SLOT))
			and not (Prestige.MeetsRequirement(REQUIRED_SLOT - 1))
			and REQUIRED_SLOT > PondConfig.LegacyFreeSlots + PondConfig.FreeSlots + 1
			and REQUIRED_SLOT < PondConfig.MaxGoldSlots
	)
	check(
		"Thermal opens at Tide 1; Freshwater, Saltwater and Hub are always open",
		not Prestige.IsBiomeUnlocked(0, "Thermal")
			and Prestige.IsBiomeUnlocked(1, "Thermal")
			and Prestige.IsBiomeUnlocked(0, "Freshwater")
			and Prestige.IsBiomeUnlocked(0, "Saltwater")
			and Prestige.IsBiomeUnlocked(0, "Hub")
	)
	local maxed = { upgrades = {} :: { [string]: number } }
	local idsUnique, costsGrow = true, true
	local seen: { [string]: boolean } = {}
	for _, def in Prestige.Upgrades do
		if seen[def.id] then
			idsUnique = false
		end
		seen[def.id] = true
		maxed.upgrades[def.id] = def.maxLevel
		for level = 1, def.maxLevel - 1 do
			local cost, previous = Prestige.UpgradeCost(def, level), Prestige.UpgradeCost(def, level - 1)
			if not cost or not previous or cost < previous then
				costsGrow = false
			end
		end
		if Prestige.UpgradeCost(def, def.maxLevel) ~= nil then
			costsGrow = false
		end
	end
	check("upgrade ids are unique; costs never fall and stop at max level", idsUnique and costsGrow)
	local offlineRate = PondConfig.Offline.Rate * Prestige.GetMultiplier(maxed, "OfflineRate")
	check(
		"maxed offline pay stays at most half of active income (idling never beats playing)",
		offlineRate <= 0.5,
		`({offlineRate * 100}%)`
	)
	check(
		"maxed offline time stays at most 4.5 h",
		PondConfig.Offline.MaxSeconds * Prestige.GetMultiplier(maxed, "OfflineCap") <= 4.5 * 3600
	)
	local zone = Prestige.GetMultiplier(maxed, "ReelZone") - 1
	check(
		"maxed Steady Hands adds at most +20% zone (still clamped to Rarities.MaxZoneSize)",
		zone <= 0.2 + 1e-9 and Rarities.MaxZoneSize <= 0.72
	)
	local migrated = Prestige.Sanitize(nil, 123_456)
	local repaired = Prestige.Sanitize(
		{ level = -3, currency = 0 / 0, upgrades = { RisingTide = 999, Bogus = 4 }, lifetimeSinceReset = math.huge },
		0
	)
	check(
		"migration: an old save starts at Tide 0 with its lifetime Gold counted",
		migrated.level == 0 and migrated.currency == 0 and migrated.lifetimeSinceReset == 123_456
	)
	check(
		"migration: bad values are repaired, unknown upgrades dropped, levels clamped",
		repaired.level == 0
			and repaired.currency == 0
			and repaired.lifetimeSinceReset == 0
			and repaired.upgrades.Bogus == nil
			and repaired.upgrades.RisingTide == (Prestige.GetUpgrade("RisingTide") :: any).maxLevel
	)
	check(
		"TideReset and PrestigeUpgrade are GameEvents names",
		GameEvents.NAMES.TideReset == true and GameEvents.NAMES.PrestigeUpgrade == true
	)

	-- Tidekeeper's Exchange (Prestige.Shop).
	do
		local Baits = requireNode(shared.Config.Baits)
		local Monetization = requireNode(shared.Config.Monetization)
		local allowedKinds = {
			Keepsake = true,
			SeedPurse = true,
			Foundations = true,
			AutoAppraiser = true,
			Finish = true,
			Exchange = true,
		}
		local idsOk, kindsOk, costsOk, shelvesOk, refsOk = true, true, true, true, true
		local seen, kindSeen = {}, {}
		for _, def in Prestige.Shop do
			if seen[def.id] or Prestige.GetUpgrade(def.id) then
				idsOk = false
			end
			seen[def.id] = true
			-- One item per kind (Prestige.ShopValue reads the first of a kind).
			if not allowedKinds[def.kind] or kindSeen[def.kind] then
				kindsOk = false
			end
			kindSeen[def.kind] = true
			local last = 0
			for _, cost in def.costs do
				if cost < 1 or cost < last or cost ~= math.floor(cost) then
					costsOk = false
				end
				last = cost
			end
			if def.tideLevel < 1 then
				shelvesOk = false
			end
			for baitId in def.baits or {} do
				if not Baits.Get(baitId) then
					refsOk = false
				end
			end
			if def.rodSkin and not Monetization.GetRodSkin(def.rodSkin) then
				refsOk = false
			end
		end
		check("Exchange ids are unique and not upgrade ids", idsOk)
		check("Exchange items are only keep / head-start / automation / cosmetic / bait kinds, one each", kindsOk)
		check("Exchange costs are whole Pearls and never fall", costsOk)
		check("every Exchange shelf needs at least Tide 1 (Pearls only exist after a reset)", shelvesOk)
		check("Exchange baits and rod finish exist", refsOk)
		-- Pearl items never sold for Robux: no Robux item grants an Exchange finish.
		local robuxFinish = false
		for _, item in Monetization.Items do
			for _, def in Prestige.Shop do
				if def.rodSkin and item.grants.rodSkin == def.rodSkin then
					robuxFinish = true
				end
			end
		end
		check("no Robux item grants the Pearl-earned rod finish", not robuxFinish)
		-- Auto-Appraiser never reaches Rare.
		local appraiserTier = 0
		for _, def in Prestige.Shop do
			if def.kind == "AutoAppraiser" then
				for _, value in def.values do
					appraiserTier = math.max(appraiserTier, value)
				end
			end
		end
		check(
			"the Auto-Appraiser sells at most Uncommons",
			appraiserTier < Rarities.Info.Rare.order,
			tostring(appraiserTier)
		)
		check(
			-- Deep Foundations keeps up to slot 7 (2026-12-19); slots 8-10 are the wall.
			"kept slots never reach the requirement (a run still buys the last two before it)",
			PondConfig.FreeSlots + Prestige.KeptSlots({ shop = { DeepFoundations = 99 } })
				< Prestige.Requirement.GoldSlots - 1
		)
		-- Keepsake pick: best income first, deterministic on ties.
		local creatures = {
			a = {
				uid = "a",
				speciesId = Creatures.List[1].id,
				weight = 1,
				mutation = "Normal",
				colossal = false,
				caughtAt = 5,
			},
			b = {
				uid = "b",
				speciesId = Creatures.List[1].id,
				weight = 1,
				mutation = "Normal",
				colossal = false,
				caughtAt = 3,
			},
			c = {
				uid = "c",
				speciesId = Creatures.List[#Creatures.List].id,
				weight = 400,
				mutation = "Normal",
				colossal = false,
				caughtAt = 9,
			},
		}
		local kept = Prestige.PickKeepsakes(creatures :: any, 2)
		check(
			"Keepsake Tank keeps the best income first, oldest catch on a tie",
			#kept == 2 and kept[1].uid == "c" and kept[2].uid == "b"
		)
		-- Saves: old prestige tables gain an empty shop; bad shop data is repaired.
		local repaired = Prestige.Sanitize({
			level = 1,
			currency = 3,
			lifetimeSinceReset = 0,
			upgrades = {},
			shop = { KeepsakeTank = 99, Nope = 2, GeodeSatchel = 7.6 },
			toggles = { AutoAppraiser = false, SeedPurse = false },
		}, 0)
		check(
			"migration: Exchange levels clamp, unknown items drop, toggles only on toggle items",
			repaired.shop.KeepsakeTank == 3
				and repaired.shop.Nope == nil
				and repaired.shop.GeodeSatchel == 7
				and repaired.toggles.AutoAppraiser == false
				and repaired.toggles.SeedPurse == nil
		)
		local fresh = Prestige.Sanitize({ level = 0, currency = 0, lifetimeSinceReset = 0, upgrades = {} }, 0)
		check(
			"migration: a save from before the Exchange gets an empty shop",
			next(fresh.shop) == nil and next(fresh.toggles) == nil
		)
	end

	-- 2. Multi-run simulation ---------------------------------------------------------------------
	print(
		string.format(
			"\n== Tide Reset simulation (%s player): %d players x %d resets, reset %d min after owning slot %d ==",
			archetype,
			players,
			resets,
			waitSeconds / 60,
			REQUIRED_SLOT
		)
	)
	local spent: { { RunStats } } = {}
	local control: { { RunStats } } = {}
	for _ = 1, players do
		table.insert(spent, (simulatePlayer(rng, resets, waitSeconds, true, archetype)))
		table.insert(control, (simulatePlayer(rng, resets, waitSeconds, false, archetype)))
	end

	local function column(set: { { RunStats } }, index: number, pick: (RunStats) -> number): number
		local values = {}
		for _, runs in set do
			table.insert(values, pick(runs[index]))
		end
		return median(values)
	end

	local run1Slot8 = column(spent, 1, function(r)
		return r.slot8
	end)
	print(
		`  run   slot {REQUIRED_SLOT} at  ratio   no-Pearl ratio   reset at   Gold earned   Pearls   Rising Tide   best rod at start`
	)
	local medians: { { slot8: number, ratio: number, pearls: number } } = {}
	for index = 1, resets + 1 do
		local slot8 = column(spent, index, function(r)
			return r.slot8
		end)
		local controlSlot8 = column(control, index, function(r)
			return r.slot8
		end)
		local pearls = column(spent, index, function(r)
			return r.pearls
		end)
		local rodCounts: { [string]: number } = {}
		for _, runs in spent do
			rodCounts[runs[index].bestRod] = (rodCounts[runs[index].bestRod] or 0) + 1
		end
		local topRod, topCount = "", 0
		for id, count in rodCounts do
			if count > topCount then
				topRod, topCount = id, count
			end
		end
		local ratio = slot8 / run1Slot8
		table.insert(medians, { slot8 = slot8, ratio = ratio, pearls = pearls })
		print(
			string.format(
				"  %3d   %9s   %5.2f   %14.2f   %8s   %11s   %6d   %10.2fx   %s (%d/%d)",
				index,
				formatTime(slot8),
				ratio,
				controlSlot8 / column(control, 1, function(r)
					return r.slot8
				end),
				formatTime(column(spent, index, function(r)
					return r.resetAt
				end)),
				formatNumber(column(spent, index, function(r)
					return r.lifetime
				end)),
				pearls,
				column(spent, index, function(r)
					return r.incomeMult
				end),
				Rods.Defs[topRod].name,
				topCount,
				players
			)
		)
	end

	print(`\n  First reset available (median slot {REQUIRED_SLOT} on run 1): {formatTime(run1Slot8)}`)
	check(
		`the first reset comes after the slot-{REQUIRED_SLOT} wall (>= {TARGETS.FirstResetMinHours} h)`,
		run1Slot8 >= TARGETS.FirstResetMinHours * 3600,
		`({formatTime(run1Slot8)})`
	)
	local ratio2 = medians[2].ratio
	check(
		`run 2 reaches slot {REQUIRED_SLOT} clearly faster but not trivially ({TARGETS.Run2RatioMin}-{TARGETS.Run2RatioMax} of run 1)`,
		ratio2 >= TARGETS.Run2RatioMin and ratio2 <= TARGETS.Run2RatioMax,
		`({string.format("%.2f", ratio2)})`
	)
	local pearlsGrow, stillPlayed = true, true
	for index = 2, #medians do
		if medians[index].pearls < medians[index - 1].pearls * 0.9 then
			pearlsGrow = false
		end
		if medians[index].slot8 < TARGETS.RunMinMinutes * 60 then
			stillPlayed = false
		end
	end
	check("Pearls per reset do not shrink run over run", pearlsGrow)
	check(`every run still takes at least {TARGETS.RunMinMinutes} min to reach slot {REQUIRED_SLOT}`, stillPlayed)

	-- 3. F6 Challenge Tides ---------------------------------------------------------------------
	local config = Prestige.ChallengeTides
	local trialRules = { "BareHook", "StarterRod", "OneWaterFreshwater", "OneWaterSaltwater" }
	print(
		string.format(
			"\n== Challenge Tides (F6): %d players played to Tide %d, then one normal run and one run per rule ==",
			TARGETS.ChallengePlayers,
			config.UnlockTide
		)
	)
	local normalTimes: { number } = {}
	local ruleTimes: { [string]: { number } } = {}
	local ruleRatios: { [string]: { number } } = {}
	for _, ruleId in trialRules do
		ruleTimes[ruleId], ruleRatios[ruleId] = {}, {}
	end
	for _ = 1, TARGETS.ChallengePlayers do
		-- UnlockTide resets = UnlockTide runs; the state after them is a fresh Tide-3 run.
		local _, saved = simulatePlayer(rng, config.UnlockTide - 1, waitSeconds, true, archetype)
		assert(saved.prestige.level == config.UnlockTide, "challenge trial: wrong Tide level")
		local normalSettings = Model.DefaultSettings()
		normalSettings.archetype = archetype
		local normal = Model.Run(
			rng,
			normalSettings,
			deepCopy(saved),
			{ horizon = TARGETS.ChallengeRunCapSeconds, stopAfterSlot8 = 0 }
		)
		local normalSlot8 = normal.slots[REQUIRED_SLOT] or math.huge
		table.insert(normalTimes, normalSlot8)
		for _, ruleId in trialRules do
			local settings = Model.DefaultSettings()
			settings.archetype = archetype
			settings.challenge = ruleId
			local result = Model.Run(
				rng,
				settings,
				deepCopy(saved),
				{ horizon = TARGETS.ChallengeRunCapSeconds, stopAfterSlot8 = 0 }
			)
			local slot8 = result.slots[REQUIRED_SLOT] or math.huge
			table.insert(ruleTimes[ruleId], slot8)
			table.insert(ruleRatios[ruleId], slot8 / normalSlot8)
		end
	end
	print(`  normal Tide-{config.UnlockTide} run: slot {REQUIRED_SLOT} at {formatTime(median(normalTimes))} (median)`)
	local band = config.TargetRunRatio
	for _, ruleId in trialRules do
		local ratio = median(ruleRatios[ruleId])
		local rule = Prestige.GetChallenge(ruleId)
		print(
			string.format(
				"  %-28s req. slot at %9s   ratio %.2f (median of per-player ratios)",
				if rule then rule.name else ruleId,
				formatTime(median(ruleTimes[ruleId])),
				ratio
			)
		)
		check(
			`{ruleId}: a challenge run takes {band.min}-{band.max}x the normal run`,
			ratio >= band.min and ratio <= band.max,
			`({string.format("%.2f", ratio)})`
		)
	end
	return failures
end

-- Run directly: `lune run tools/sim/prestige.luau --standalone [options]` (without the flag the
-- file only returns Run, for economy.luau).
local process = require("@lune/process")
local isMain = false
for _, arg in process.args do
	if arg == "--standalone" then
		isMain = true
	end
end
if isMain then
	local options: any = { players = 40, resets = 5, wait = 30, seed = 1, archetype = "guided" }
	local args = process.args
	local index = 1
	while index <= #args do
		local name = string.match(args[index], "^%-%-(%a+)$")
		if name == "baseline" or name == "payer" then
			options.archetype = name
		elseif name == "noretention" then
			retentionOn = false
		elseif name and name ~= "standalone" and options[name] ~= nil then
			options[name] = assert(tonumber(args[index + 1]), `--{name} needs a number`)
			index += 1
		end
		index += 1
	end
	math.randomseed(options.seed)
	local failures = run(options)
	print(if failures == 0 then "\nAll prestige checks passed." else `\n{failures} prestige check(s) FAILED.`)
	if failures > 0 then
		process.exit(1)
	end
end

return { Run = run }
