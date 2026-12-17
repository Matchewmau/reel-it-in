-- Phase 3.1 "Tide Reset" prestige: config checks + a multi-run simulation of the real
-- Config/Prestige.luau against the real Gold ladder.
--
-- Called from economy.luau (`lune run tools/sim/economy.luau`), so the standard command
-- list runs it. Can also be run on its own for a longer report:
--   lune run tools/sim/prestige.luau --standalone [--players N (40)] [--resets R (5)] [--wait M (30)] [--seed S (1)]
--
-- The player model is longhorizon.luau's (a cast every 22 s, 85% reel success, 30%
-- Perfect, real weather + day/night, permanent Index Luck, best fish slotted and the
-- rest sold; Gold buys the next slot, then rod pulls, then fusion). On top of that:
--   * the player resets --wait minutes after owning slot 8 (the requirement), every run
--   * a reset wipes Gold, slots (back to 3) and every creature; rods, stars, pity,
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
-- Like longhorizon, it leaves out quests, dailies, Index Gold, bait and offline pay.
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local PondConfig = requireNode(shared.Config.PondConfig)
local Weather = requireNode(shared.Config.Weather)
local IndexRewards = requireNode(shared.Config.IndexRewards)
local MutationIndex = requireNode(shared.Config.MutationIndex)
local ReelMastery = requireNode(shared.Config.ReelMastery)
local Prestige = requireNode(shared.Config.Prestige)
local GameEvents = requireNode(Loader.Server.Util.GameEvents)

-- Targets (Phase 3.1 of reports/Reel It In improvement plan.md, plus this file's judgement):
local TARGETS = {
	FirstResetMinHours = 2, -- the reset is behind the slot-8 wall (longhorizon: >= 2 h)
	-- Run 2 reaches slot 8 "clearly" faster than run 1 (plan), but not trivially: a run
	-- that takes under about a third of the first would make slots 4-8 a formality. Kept
	-- rods and Index Luck alone give ~0.52 (the no-Pearl column), so Pearls can only add
	-- a little on top; 0.35 leaves room for seed noise at 40 players (economy.luau).
	Run2RatioMax = 0.85,
	Run2RatioMin = 0.35,
	-- Later runs keep getting faster, but stay at least this long (a run should still be
	-- a play session or two, not a click-through).
	RunMinMinutes = 30,
}

local RUN_CAP_SECONDS = 12 * 3600 -- a run that never reaches slot 8 stops here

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

-- Rod roster ordered by rarity.
local rodIds: { string } = {}
for id in Rods.Defs do
	table.insert(rodIds, id)
end
table.sort(rodIds, function(a, b)
	return Rarities.Info[Rods.Defs[a].rarity].order < Rarities.Info[Rods.Defs[b].rarity].order
end)

type RunStats = {
	slot8: number, -- seconds from the run's start (math.huge = not within the cap)
	resetAt: number, -- seconds from the run's start
	lifetime: number, -- Gold earned during the run
	pearls: number, -- Pearls the reset paid
	incomeMult: number, -- Rising Tide multiplier during the run
	bestRod: string, -- luckiest rod owned when the run started
}

-- One simulated player doing `resets` runs. spendPearls = false is the control.
local function simulatePlayer(rng: any, resets: number, waitSeconds: number, spendPearls: boolean): { RunStats }
	-- Carried over between runs (PrestigeService keeps these).
	local owned: { [string]: { stars: number, shards: number } } = { [Rods.Starter] = { stars = 1, shards = 0 } }
	local pity, pullsBought = 0, 0
	local discovered, discoveredCount = {}, 0
	local indexStats: { [string]: any } = {}
	local indexLuck = 0
	local prestige = Prestige.Default()
	-- Server weather and clock keep running across resets (it is the same server day).
	local weather = Weather.Calm
	local weatherEnds = Weather.OpeningCalmSeconds
	local clock = Weather.StartClockTime
	local clockStep = 24 / Weather.DayLengthSeconds
	local globalTime = 0
	local stats: { RunStats } = {}

	local function bestRodId(): string
		local bestId, bestLuck = Rods.Starter, -1
		for id, state in owned do
			local luck = Rods.GetStats(id, state.stars).luck
			if luck > bestLuck then
				bestId, bestLuck = id, luck
			end
		end
		return bestId
	end

	local function allRodsOwned(): boolean
		for _, id in rodIds do
			if not owned[id] then
				return false
			end
		end
		return true
	end

	local function cheapestFusion(): (string?, number)
		local bestId, bestCost = nil, math.huge
		for id, state in owned do
			if state.stars < Rods.Stars.Max then
				local cost = Rods.FuseCost(Rods.Defs[id], state.stars)
				if cost < bestCost then
					bestId, bestCost = id, cost
				end
			end
		end
		return bestId, bestCost
	end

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
		-- Seed Purse Gold is not earned (no Pearls back); kept slots and keepsakes as the server.
		local gold, slots = Prestige.StartingGold(prestige), PondConfig.FreeSlots + Prestige.KeptSlots(prestige)
		local pond: { any } = {}
		local income = 0
		local combo = 0
		local bestRod = bestRodId()
		local incomeMult = Prestige.GetMultiplier(prestige, "PondIncome")
		local run: RunStats = {
			slot8 = math.huge,
			resetAt = RUN_CAP_SECONDS,
			lifetime = 0,
			pearls = 0,
			incomeMult = incomeMult,
			bestRod = bestRod,
		}
		local function earn(amount: number)
			gold += amount
			prestige.lifetimeSinceReset += amount
		end

		local nextCast = 22
		for time = 1, RUN_CAP_SECONDS do
			globalTime += 1
			earn(income)
			if globalTime >= weatherEnds then
				weather = Weather.RollNext(rng, weather)
				weatherEnds = globalTime + Weather.RollDuration(rng, weather)
			end
			clock = (clock + clockStep) % 24

			if time >= nextCast then
				nextCast += 22
				if rng:NextNumber() >= 0.85 then
					combo = 0
				else
					local rodStats = Rods.GetStats(bestRod, owned[bestRod].stars)
					local rodDef = Rods.Defs[bestRod]
					local weatherDef = Weather.Get(weather)
					local biome = if rng:NextNumber() < 0.5 then "Freshwater" else "Saltwater"
					local rarity = Creatures.RollRarity(
						rng,
						{ luck = rodStats.luck * (1 + indexLuck), rarePlusBonus = weatherDef.rarePlusBonus }
					)
					-- The server's pick: uncaught species weigh Creatures.Discovery.UndiscoveredWeight.
					local species = Creatures.RollSpecies(rng, biome, rarity, nil, discovered)
					local ratio, colossal = Creatures.RollWeightRatio(rng, rodStats.weight)
					if rng:NextNumber() < 0.3 then
						combo = ReelMastery.NextCombo(combo)
						ratio = ReelMastery.ApplyPerfectRatio(ratio, colossal, ReelMastery.PerfectBonus(combo))
					else
						combo = 0
					end
					-- Stacking (2026-12-18): the server's RollAll, valued by CombinedMultiplier.
					local mutations = Mutations.RollAll(rng, {
						mutationBonus = rodStats.mutationBonus,
						isNight = Weather.IsNight(clock),
						weather = weather,
						affinity = rodDef.mutationAffinity,
						unlocked = rodDef.unlocksMutations,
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
					if not discovered[species.id] then
						discovered[species.id] = true
						discoveredCount += 1
					end
					local stat = indexStats[species.id]
					if not stat then
						stat = { count = 0, bestWeight = 0, mutations = {} }
						indexStats[species.id] = stat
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
					local fromMilestones = 0
					for _, def in IndexRewards.Milestones do
						local _, _, done = IndexRewards.GetProgress(def, discovered)
						if done then
							fromMilestones += def.reward.luckBonus
						end
					end
					indexLuck = MutationIndex.TotalLuck(fromMilestones, MutationIndex.Summarize(indexStats).luck)

					table.insert(pond, caught)
					table.sort(pond, function(a, b)
						return Creatures.BaseIncome(a) > Creatures.BaseIncome(b)
					end)
					while #pond > slots do
						earn(Prestige.SellValue(prestige, table.remove(pond)))
					end
					income = PondConfig.ComputeIncome(pond, { incomeMultiplier = incomeMult }).total
				end
			end

			-- Spend Gold: next slot, then pulls, then fusion (longhorizon's slots-first player).
			while true do
				local slotCost = PondConfig.SlotCosts[slots + 1]
				if slotCost then
					if gold < slotCost then
						break
					end
					gold -= slotCost
					slots += 1
					if slots == PondConfig.MaxGoldSlots then
						run.slot8 = time
					end
				elseif not allRodsOwned() then
					local single = Rods.GetPullCost(pullsBought)
					if gold < single then
						break
					end
					local multi = Rods.GetMultiCost(pullsBought)
					local count = if gold >= multi then Rods.Gacha.MultiCount else 1
					gold -= if count == 1 then single else multi
					pullsBought += count
					for _ = 1, count do
						local rodId, newPity = Rods.RollPull(rng, pity)
						pity = newPity
						local state = owned[rodId]
						if state then
							earn(Rods.ApplyDuplicate(state, Rods.Defs[rodId]).refundGold)
						else
							owned[rodId] = { stars = 1, shards = 0 }
						end
					end
					bestRod = bestRodId()
				else
					local fuseId, fuseCost = cheapestFusion()
					if not fuseId or gold < fuseCost then
						break
					end
					gold -= fuseCost
					Rods.ApplyDuplicate(owned[fuseId], Rods.Defs[fuseId])
					bestRod = bestRodId()
				end
			end

			if run.slot8 ~= math.huge and time >= run.slot8 + waitSeconds then
				run.resetAt = time
				break
			end
		end

		-- The reset, as PrestigeService does it.
		run.lifetime = prestige.lifetimeSinceReset
		run.pearls = Prestige.PearlsFor(prestige.lifetimeSinceReset)
		prestige.currency += run.pearls
		prestige.totalCurrencyEarned += run.pearls
		prestige.level += 1
		prestige.lifetimeSinceReset = 0
		buyUpgrades()
		table.insert(stats, run)
	end
	return stats
end

local function run(options: { players: number, resets: number, wait: number }?): number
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
		"the requirement is every Gold slot",
		(Prestige.MeetsRequirement(PondConfig.MaxGoldSlots))
			and not (Prestige.MeetsRequirement(PondConfig.MaxGoldSlots - 1))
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
			"kept slots never reach the requirement (a run still buys the expensive slots)",
			PondConfig.FreeSlots + Prestige.KeptSlots({ shop = { DeepFoundations = 99 } })
				< Prestige.Requirement.GoldSlots - 2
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
			"\n== Tide Reset simulation: %d players x %d resets, reset %d min after owning slot 8 ==",
			players,
			resets,
			waitSeconds / 60
		)
	)
	local spent: { { RunStats } } = {}
	local control: { { RunStats } } = {}
	for _ = 1, players do
		table.insert(spent, simulatePlayer(rng, resets, waitSeconds, true))
		table.insert(control, simulatePlayer(rng, resets, waitSeconds, false))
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
		"  run   slot 8 at   ratio   no-Pearl ratio   reset at   Gold earned   Pearls   Rising Tide   best rod at start"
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

	print(`\n  First reset available (median slot 8 on run 1): {formatTime(run1Slot8)}`)
	check(
		`the first reset comes after the slot-8 wall (>= {TARGETS.FirstResetMinHours} h)`,
		run1Slot8 >= TARGETS.FirstResetMinHours * 3600,
		`({formatTime(run1Slot8)})`
	)
	local ratio2 = medians[2].ratio
	check(
		`run 2 reaches slot 8 clearly faster but not trivially ({TARGETS.Run2RatioMin}-{TARGETS.Run2RatioMax} of run 1)`,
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
	check(`every run still takes at least {TARGETS.RunMinMinutes} min to reach slot 8`, stillPlayed)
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
	local options = { players = 40, resets = 5, wait = 30, seed = 1 }
	local args = process.args
	local index = 1
	while index <= #args do
		local name = string.match(args[index], "^%-%-(%a+)$")
		if name and name ~= "standalone" and options[name] ~= nil then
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
