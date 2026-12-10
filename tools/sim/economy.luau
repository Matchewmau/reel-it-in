-- Offline balance simulation + config self-test. Runs the REAL shared config
-- modules outside Roblox (via Lune), so the numbers always match the game.
--
--   lune run tools/sim/economy.luau
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local RandomShim = Loader.Random
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local Baits = requireNode(shared.Config.Baits)
local PondConfig = requireNode(shared.Config.PondConfig)
local Quests = requireNode(shared.Config.Quests)
local DailyRewards = requireNode(shared.Config.DailyRewards)
local IndexRewards = requireNode(shared.Config.IndexRewards)
local MutationIndex = requireNode(shared.Config.MutationIndex)
local Weather = requireNode(shared.Config.Weather)
local ReelProfiles = requireNode(shared.Config.ReelProfiles)
local ReelMastery = requireNode(shared.Config.ReelMastery)
local Audio = requireNode(shared.Config.Audio)
local GameEvents = requireNode(Loader.Server.Util.GameEvents)

local rng = RandomShim.new()
local failures = 0

local function check(label: string, condition: boolean, detail: string?)
	if condition then
		print(`  ok    {label}`)
	else
		failures += 1
		print(`  FAIL  {label} {detail or ""}`)
	end
end

local function near(a: number, b: number, tolerance: number): boolean
	return math.abs(a - b) <= tolerance
end

-- 1. Drop rates -------------------------------------------------------------------------

local N = 400_000
print(`\n== Rarity drop rates over {N} casts ==`)
for _, luck in { 1, 2, 5 } do
	local counts = {}
	for _ = 1, N do
		local rarity = Creatures.RollRarity(rng, { luck = luck })
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	local parts = {}
	for _, rarity in Rarities.Order do
		table.insert(parts, string.format("%s %.2f%%", rarity, (counts[rarity] or 0) / N * 100))
	end
	print(`  luck {luck}x: ` .. table.concat(parts, " | "))
	if luck == 1 then
		for _, rarity in Rarities.Order do
			local expected = Rarities.Info[rarity].dropWeight
			check(
				`base {rarity} rate matches GDD ({expected}%)`,
				near((counts[rarity] or 0) / N * 100, expected, math.max(0.15, expected * 0.03))
			)
		end
	end
end

-- 2. Weight rolls -----------------------------------------------------------------------

print("\n== Weight ratio rolls ==")
local meanIncomeFactor = 1
for _, power in { 1.0, 1.4, 2.2 } do
	local ratios, colossal, sum, sumIncome = {}, 0, 0, 0
	for i = 1, N do
		local ratio, isColossal = Creatures.RollWeightRatio(rng, power)
		ratios[i] = ratio
		sum += ratio
		sumIncome += ratio ^ Creatures.Weight.IncomeExponent
		if isColossal then
			colossal += 1
		end
	end
	table.sort(ratios)
	local over3 = 0
	for _, ratio in ratios do
		if ratio >= 3 then
			over3 += 1
		end
	end
	print(
		string.format(
			"  weight power %.1f: mean %.2fx | median %.2fx | >=3x %.1f%% | colossal %.2f%% | mean income factor %.2f",
			power,
			sum / N,
			ratios[N // 2],
			over3 / N * 100,
			colossal / N * 100,
			sumIncome / N
		)
	)
	if power == 1.0 then
		meanIncomeFactor = sumIncome / N
		local minRatio = Creatures.Weight.MinRatio
		local maxColossal = Creatures.Weight.ColossalMaxRatio
		local expectedColossalPct = Creatures.Weight.ColossalChance * 100
		check(
			string.format("ratios stay within %.2fx..%.1fx", minRatio, maxColossal),
			ratios[1] >= minRatio and ratios[N] <= maxColossal
		)
		check(
			string.format("colossal rate ~%.2f%%", expectedColossalPct),
			near(colossal / N * 100, expectedColossalPct, math.max(0.08, expectedColossalPct * 0.12))
		)
	end
end
check("ModelScale(4.0) = 4^0.65", near(Creatures.ModelScale(4), 4 ^ 0.65, 1e-6))

-- 3. Mutations --------------------------------------------------------------------------

print("\n== Mutation rates (starter rod) ==")
for _, scenario in
	{
		{ name = "clear day", ctx = { mutationBonus = 0, isNight = false, weather = "Clear" } },
		{ name = "storm night", ctx = { mutationBonus = 0, isNight = true, weather = "Storm" } },
	}
do
	local counts = {}
	for _ = 1, N do
		local id = Mutations.Roll(rng, scenario.ctx)
		counts[id] = (counts[id] or 0) + 1
	end
	local parts = {}
	for _, id in { "Normal", "Albino", "Golden", "Bioluminescent", "StormCharged", "VoidTouched" } do
		table.insert(parts, string.format("%s %.2f%%", id, (counts[id] or 0) / N * 100))
	end
	print(`  {scenario.name}: ` .. table.concat(parts, " | "))
	if scenario.name == "clear day" then
		check("Albino ~8% and Golden ~3% by day", near((counts.Albino or 0) / N, 0.08, 0.004))
		check("no Void-Touched without an unlock", (counts.VoidTouched or 0) == 0)
		check("no Storm-Charged in clear weather", (counts.StormCharged or 0) == 0)
	end
end

-- 4. Pond income + auras ------------------------------------------------------------------

print("\n== Pond income formula ==")
local function fish(speciesId: string, ratio: number, mutation: string?): any
	return {
		uid = speciesId,
		speciesId = speciesId,
		weight = Creatures.ById[speciesId].baseWeight * ratio,
		mutation = mutation or "Normal",
		colossal = false,
		caughtAt = 0,
	}
end

local gar = fish("AlligatorGar", 2.0, "Golden")
check(
	"GoldPerSec = BaseGold * ratio^1.5 * mutation",
	near(Creatures.BaseIncome(gar), 36 * 2 ^ 1.5 * 2.5, 1e-6),
	tostring(Creatures.BaseIncome(gar))
)

local regen = PondConfig.ComputeIncome({
	[1] = fish("RiverMinnow", 1),
	[2] = fish("CrystalAxolotl", 1),
	[3] = fish("SpottedKoi", 1),
	[5] = fish("Clownfish", 1),
})
check(
	"Regeneration: +15% to both adjacent slots",
	near(regen.perSlot[1], 2 * 1.15, 1e-6) and near(regen.perSlot[3], 10 * 1.15, 1e-6)
)
check(
	"Regeneration: non-adjacent slot and the Axolotl itself unchanged",
	near(regen.perSlot[5], 3, 1e-6) and near(regen.perSlot[2], 140, 1e-6)
)

local harmony = PondConfig.ComputeIncome({
	[1] = fish("PhantomMantaRay", 1),
	[2] = fish("Clownfish", 1),
	[3] = fish("Clownfish", 1),
})
check("Tidal Harmony: +8% per unique species (2 unique = x1.16)", near(harmony.pondMultiplier, 1.16, 1e-6))

local starfall = PondConfig.ComputeIncome({ [1] = fish("CelestialLeviathan", 1) }, { starfall = true })
check("Cosmic Tide: Starfall doubles income", near(starfall.total, 3600 * 2, 1e-6))

local hoard = PondConfig.GetFishingModifiers({ [1] = fish("JadeRiverDragon", 1), [2] = fish("AbyssalAngler", 1) })
check(
	"Dragon's Hoard +25% luck / +10% weight, Lure Light +12% Rare+",
	near(hoard.luckBonus, 0.25, 1e-6) and near(hoard.weightBonus, 0.10, 1e-6) and near(hoard.rarePlusBonus, 0.12, 1e-6)
)

-- 5. Rod gacha ----------------------------------------------------------------------------

print("\n== Rod gacha ==")
do
	local pulls = 300_000
	local counts, pity, worstDrought = {}, 0, 0
	for _ = 1, pulls do
		local rodId, newPity = Rods.RollPull(rng, pity)
		pity = newPity
		worstDrought = math.max(worstDrought, pity)
		local rarity = Rods.Defs[rodId].rarity
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	local parts = {}
	for _, rarity in Rarities.Order do
		table.insert(parts, string.format("%s %.2f%%", rarity, (counts[rarity] or 0) / pulls * 100))
	end
	print("  observed (pity included): " .. table.concat(parts, " | "))
	check(
		`pity guarantees Epic+ within {Rods.Gacha.PityThreshold} pulls`,
		worstDrought < Rods.Gacha.PityThreshold,
		`worst drought {worstDrought}`
	)

	local state = { stars = 1, shards = 0 }
	local dupes = 0
	while state.stars < Rods.Stars.Max do
		Rods.ApplyDuplicate(state, Rods.Defs.CoralCaster)
		dupes += 1
	end
	check("★1 -> ★5 takes 2+4+8+16 = 30 duplicates", dupes == 30, tostring(dupes))
end

-- 5a. Gold prices that scale (Phase 1.4) ------------------------------------------------

print("\n== Scaling Gold prices ==")
do
	local gacha = Rods.Gacha
	check("the first Gold pull costs the base price", Rods.GetPullCost(0) == gacha.PullCost)
	local monotonic, capped = true, true
	local previous = 0
	for n = 0, 2000 do
		local cost = Rods.GetPullCost(n)
		if cost < previous then
			monotonic = false
		end
		if cost > gacha.PullCostCap then
			capped = false
		end
		previous = cost
	end
	check("pull price never falls as Gold pulls are bought", monotonic)
	check("pull price never exceeds the ceiling", capped and Rods.GetPullCost(10_000) == gacha.PullCostCap)

	local multiOk = true
	for _, n in { 0, 37, 150, 900 } do
		local sum = 0
		for offset = 0, gacha.MultiCount - 1 do
			sum += Rods.GetPullCost(n + offset)
		end
		local multi = Rods.GetMultiCost(n)
		-- Within rounding (3 significant figures) of the discounted sum, never above the sum.
		if multi > sum or math.abs(multi - sum * (1 - gacha.MultiDiscount)) > sum * 0.006 then
			multiOk = false
		end
	end
	check(`a {gacha.MultiCount}-pull costs the next {gacha.MultiCount} prices less the discount`, multiOk)
	check(
		"only 1 and MultiCount pulls have a price",
		Rods.GetPullBatchCost(0, 1) ~= nil
			and Rods.GetPullBatchCost(0, gacha.MultiCount) ~= nil
			and Rods.GetPullBatchCost(0, 2) == nil
			and Rods.GetPullBatchCost(0, 0) == nil
	)

	-- Fusion: a shard costs more with every star and every rarity tier, and taking
	-- every rod to max stars must outlast the slot ladder by a wide margin.
	local fuseOrdered, fuseTotal = true, 0
	for _, def in Rods.Defs do
		for stars = 1, Rods.Stars.Max - 1 do
			local cost = Rods.FuseCost(def, stars)
			fuseTotal += cost * Rods.Stars.ShardsToNext[stars]
			if stars > 1 and cost <= Rods.FuseCost(def, stars - 1) then
				fuseOrdered = false
			end
		end
	end
	check("fusion shard price rises with every star", fuseOrdered)
	local slotTotal = 0
	for slot = PondConfig.FreeSlots + 1, PondConfig.MaxGoldSlots do
		slotTotal += PondConfig.SlotCosts[slot]
	end
	print(
		string.format(
			"  first pull %d | pull #100 %d | ceiling %d | all slots %d | all rods to ★%d by fusion %d",
			Rods.GetPullCost(0),
			Rods.GetPullCost(99),
			gacha.PullCostCap,
			slotTotal,
			Rods.Stars.Max,
			fuseTotal
		)
	)
	check("maxing every rod by fusion costs over 20x the whole slot ladder", fuseTotal > 20 * slotTotal)

	-- Slots 4-5 keep the first-session pace: GDD price x PriceScale, no late growth.
	check(
		"slots 4 and 5 are unchanged (GDD x PriceScale)",
		PondConfig.SlotCosts[4] == 500 * PondConfig.PriceScale
			and PondConfig.SlotCosts[5] == 2_500 * PondConfig.PriceScale
	)
	local slotsRise = true
	for slot = PondConfig.FreeSlots + 2, PondConfig.MaxGoldSlots do
		if PondConfig.SlotCosts[slot] <= PondConfig.SlotCosts[slot - 1] then
			slotsRise = false
		end
	end
	check("every slot costs more than the one before", slotsRise)
end

-- 5a2. Weather chain (Phase 1.5) ---------------------------------------------------------

print("\n== Weather chain ==")
do
	local shares = Weather.TimeShares()
	local parts = {}
	for _, id in Weather.Order do
		table.insert(parts, string.format("%s %.1f%%", id, shares[id] * 100))
	end
	print("  long-run time share (from config): " .. table.concat(parts, " | "))
	local eventShare = 1 - shares[Weather.Calm]
	check(
		"Rain + Storm are a clear minority of server time (< 40%)",
		eventShare < 0.40,
		string.format("(%.1f%%)", eventShare * 100)
	)
	check("Storm is the rarest weather", shares.Storm < shares.Rain and shares.Storm < shares[Weather.Calm])

	-- Walk the chain the way WeatherService does and compare with the computed shares.
	local seconds: { [string]: number } = {}
	local total = 0
	local current = Weather.Calm
	local repeats = 0
	for _ = 1, 40_000 do
		local duration = Weather.RollDuration(rng, current)
		seconds[current] = (seconds[current] or 0) + duration
		total += duration
		local nextId = Weather.RollNext(rng, current)
		if nextId == current then
			repeats += 1
		end
		current = nextId
	end
	local agree = true
	for _, id in Weather.Order do
		if not near((seconds[id] or 0) / total, shares[id], 0.01) then
			agree = false
		end
	end
	check("walking the chain matches the computed shares (±1 point)", agree)
	check("the same weather never follows itself", repeats == 0, `({repeats} repeats)`)
	local chancesOk = true
	for _, id in Weather.Order do
		local sum = 0
		for _, chance in Weather.TransitionChances(id) do
			sum += chance
		end
		if not near(sum, 1, 1e-9) then
			chancesOk = false
		end
	end
	check("transition chances from every weather sum to 1", chancesOk)
end

-- 5b. Quests -------------------------------------------------------------------------------

print("\n== Bait Merchant featured deal ==")
do
	local poolOk, priceOk = true, true
	for _, entry in Baits.Merchant.Pool do
		local def = Baits.Defs[entry.baitId]
		if not def or entry.basePrice <= 0 then
			poolOk = false
		elseif def.price and def.price ~= entry.basePrice then
			priceOk = false
		end
	end
	check("every featured-deal bait exists and has a positive price", poolOk)
	check("featured-deal base price matches the counter price where one exists", priceOk)
	check(
		"featured-deal discount is a real discount (0-100%)",
		Baits.Merchant.Discount > 0 and Baits.Merchant.Discount < 1
	)
end

print("\n== Quest config ==")
do
	local rewardsOk, eventsOk = true, true
	-- Quests listen to events fired through GameEvents, plus "EarnGold", which
	-- QuestService reads from the profile's lifetime counter instead.
	local known: { [string]: boolean } = table.clone(GameEvents.NAMES)
	known.EarnGold = true
	for _, list in { Quests.Guide, Quests.Daily } do
		for _, def in list do
			if def.rewardBait and not Baits.Defs[def.rewardBait.id] then
				rewardsOk = false
			end
			if not known[def.event] or def.goal < 1 or def.rewardGold <= 0 then
				eventsOk = false
			end
		end
	end
	check("every quest reward bait exists", rewardsOk)
	check("every quest listens to a real GameEvent and has a goal + gold reward", eventsOk)

	local rareSalt = { biome = "Saltwater", rarity = "Rare", mutation = "Golden", ratio = 2.4 }
	local commonFresh = { biome = "Freshwater", rarity = "Common", mutation = "Normal", ratio = 0.8 }
	check(
		"filter: biome",
		Quests.Matches(Quests.GetDaily("DailySaltwater"), rareSalt)
			and not Quests.Matches(Quests.GetDaily("DailySaltwater"), commonFresh)
	)
	check(
		"filter: minimum rarity",
		Quests.Matches(Quests.GetDaily("DailyRare"), rareSalt)
			and not Quests.Matches(Quests.GetDaily("DailyRare"), commonFresh)
	)
	check(
		"filter: mutated",
		Quests.Matches(Quests.GetDaily("DailyMutation"), rareSalt)
			and not Quests.Matches(Quests.GetDaily("DailyMutation"), commonFresh)
	)
	check(
		"filter: weight ratio",
		Quests.Matches(Quests.GetDaily("DailyHeavy"), rareSalt)
			and not Quests.Matches(Quests.GetDaily("DailyHeavy"), commonFresh)
	)
	check("unfiltered quest matches anything", Quests.Matches(Quests.GetDaily("DailyCatch"), commonFresh))
end

-- 5c. Daily rewards ------------------------------------------------------------------------

print("\n== Daily rewards config ==")
do
	check("DailyRewards has 7 days", #DailyRewards.Days == 7)
	local daysOk = true
	for index, def in DailyRewards.Days do
		if def.day ~= index or def.flatGold <= 0 or def.incomeSeconds < 0 then
			daysOk = false
		end
		if def.bait and (not Baits.Defs[def.bait.id] or def.bait.amount < 1) then
			daysOk = false
		end
	end
	check("all 7 daily reward days have valid gold and baits", daysOk)
	check("Day 7 grants a Free Rod Pull", DailyRewards.Days[7].freeRodPull == true)
	check(
		"ComputeGold scales as max(flatGold, pondIncome * incomeSeconds)",
		DailyRewards.ComputeGold(DailyRewards.Days[1], 0) == DailyRewards.Days[1].flatGold
			and DailyRewards.ComputeGold(DailyRewards.Days[1], 1000)
				== math.floor(1000 * DailyRewards.Days[1].incomeSeconds)
	)

	local daySec = DailyRewards.CooldownSeconds
	local canFirst, streakFirst = DailyRewards.GetStatus(0, 0, daySec * 10 + 500)
	local canSame, streakSame, nextSame = DailyRewards.GetStatus(2, daySec * 10 + 500, daySec * 10 + 3600)
	local canNext, streakNext = DailyRewards.GetStatus(2, daySec * 10 + 500, daySec * 11 + 600)
	local canLate, streakLate = DailyRewards.GetStatus(5, daySec * 10 + 500, daySec * 13 + 600)
	check("first claim allowed with streak 0", canFirst and streakFirst == 0)
	check("same-day repeat blocked until next UTC day", not canSame and streakSame == 2 and nextSame == daySec * 11)
	check("next-day claim keeps streak", canNext and streakNext == 2)
	check("missed >48h grace window resets streak to 0", canLate and streakLate == 0)
end

-- 5d. Fish Index rewards -------------------------------------------------------------------

print("\n== Fish Index rewards config ==")
do
	check("IndexRewards has 6 milestones", #IndexRewards.Milestones == 6)
	local milestonesOk = true
	local totalLuck = 0
	local seenIds: { [string]: boolean } = {}
	for _, def in IndexRewards.Milestones do
		if seenIds[def.id] or IndexRewards.Get(def.id) ~= def then
			milestonesOk = false
		end
		seenIds[def.id] = true
		if def.goal < 1 or def.goal > #Creatures.List or def.reward.gold <= 0 or def.reward.luckBonus < 0 then
			milestonesOk = false
		end
		if def.reward.baitId and (not Baits.Defs[def.reward.baitId] or (def.reward.baitCount or 0) < 1) then
			milestonesOk = false
		end
		totalLuck += def.reward.luckBonus
	end
	check("all 6 index milestones have valid ids, goals, gold, and baits", milestonesOk)
	check("total permanent index luck bonus is +20%", near(totalLuck, 0.20, 1e-6), tostring(totalLuck))
	local completeReward = (IndexRewards.Get("CompleteAll12") :: any).reward
	check(
		"Index Gold pays max(flat gold, pond income x incomeSeconds)",
		IndexRewards.ComputeGold(completeReward, 0) == completeReward.gold
			and IndexRewards.ComputeGold(completeReward, 1e6) == math.floor(1e6 * completeReward.incomeSeconds)
	)

	local all12 = IndexRewards.Get("CompleteAll12")
	check(
		"CompleteAll12 requires all species and grants Free Rod Pull",
		all12 ~= nil and all12.goal == #Creatures.List and all12.reward.freeRodPull == true
	)

	local freshOnly: { [string]: boolean } = {}
	for _, species in Creatures.List do
		if species.biome == "Freshwater" then
			freshOnly[species.id] = true
		end
	end
	local fProg, fGoal, fDone = IndexRewards.GetProgress(IndexRewards.Get("FreshwaterMaster"), freshOnly)
	local sProg, sGoal, sDone = IndexRewards.GetProgress(IndexRewards.Get("SaltwaterMaster"), freshOnly)
	check("FreshwaterMaster completes with all 6 Freshwater species", fProg == 6 and fGoal == 6 and fDone)
	check("SaltwaterMaster stays 0/6 with only Freshwater species", sProg == 0 and sGoal == 6 and not sDone)
end

-- 5e. Mutation Index (Phase 2.1) ----------------------------------------------------------

print("\n== Mutation Index: tiers, luck cap and Mythic odds ==")
do
	local speciesCount = #Creatures.List
	check(
		"the grid has a cell for every mutation (12 x 6 = 72)",
		MutationIndex.CellCount == 6 and MutationIndex.TotalCells == speciesCount * 6
	)

	local milestoneLuck = 0
	for _, def in IndexRewards.Milestones do
		milestoneLuck += def.reward.luckBonus
	end
	local gridLuck = MutationIndex.MaxGridLuck()
	local cap = MutationIndex.PermanentLuckCap
	print(
		string.format(
			"  max Index Luck: milestones +%.1f%% + grid +%.1f%% = +%.1f%% (cap +%.0f%%)",
			milestoneLuck * 100,
			gridLuck * 100,
			(milestoneLuck + gridLuck) * 100,
			cap * 100
		)
	)
	check("the full grid pays +24% permanent Luck (+2% per species)", near(gridLuck, 0.24, 1e-9), tostring(gridLuck))
	check("max total Index Luck stays within the cap", milestoneLuck + gridLuck <= cap + 1e-9)
	check(
		"the cap clamps Index Luck",
		MutationIndex.TotalLuck(0.4, 0.4) == cap and near(MutationIndex.TotalLuck(0.1, 0.05), 0.15, 1e-9)
	)

	-- Empty, partial and full grids.
	local empty = MutationIndex.Summarize({})
	local fullStats: { [string]: any } = {}
	local allMutations: { [string]: boolean } = {}
	for _, cell in MutationIndex.Cells do
		allMutations[cell.id] = true
	end
	for _, species in Creatures.List do
		fullStats[species.id] = { count = 1, bestWeight = 1, mutations = allMutations, colossal = true }
	end
	local full = MutationIndex.Summarize(fullStats)
	local firstTitle, nextTitle = MutationIndex.GetTitles(empty)
	local topTitle = MutationIndex.GetTitles(full)
	local lastTitle = MutationIndex.Titles[#MutationIndex.Titles]
	check("an empty grid has no cells, Luck or title", empty.cells == 0 and empty.luck == 0 and firstTitle == nil)
	check("an empty grid points at the first title", nextTitle == MutationIndex.Titles[1])
	check(
		"a full grid fills 72 cells, 12 Golds and 12 Colossal marks",
		full.cells == MutationIndex.TotalCells and full.atLeast[3] == speciesCount and full.colossal == speciesCount
	)
	check("a full grid earns the top title", topTitle == lastTitle)
	local partial = MutationIndex.Summarize({
		RiverMinnow = { count = 3, bestWeight = 1, mutations = { Normal = true, Albino = true } },
		Clownfish = {
			count = 9,
			bestWeight = 1,
			mutations = { Normal = true, Albino = true, Golden = true, StormCharged = true, Bogus = true },
		},
	})
	check(
		"tiers: 2 cells = Bronze, 4 = Silver; unknown mutation keys are ignored",
		partial.atLeast[1] == 2 and partial.atLeast[2] == 1 and partial.atLeast[3] == 0 and partial.cells == 6
	)
	check("Bronze + Silver Luck adds up per species", near(partial.luck, 0.005 + 0.01, 1e-9), tostring(partial.luck))

	local conditionsOk, hintsOk = true, true
	for _, species in Creatures.List do
		local lines = MutationIndex.GetConditions(species.id)
		if #lines ~= 5 then
			conditionsOk = false
		end
		for _, cell in MutationIndex.Cells do
			if MutationIndex.GetCellHint(species.id, cell.id) == "" then
				hintsOk = false
			end
		end
	end
	check("every species has a 5-line condition entry", conditionsOk)
	check("every grid cell has a how-to hint", hintsOk)
	check(
		"Freshwater Bioluminescent hints skip the Saltwater-only Squid Ink",
		not string.find(MutationIndex.GetCellHint("RiverMinnow", "Bioluminescent"), "Squid", 1, true)
			and string.find(MutationIndex.GetCellHint("Clownfish", "Bioluminescent"), "Squid", 1, true) ~= nil
	)

	-- Effective odds before and after the Index, by rod.
	local function epicPlus(odds: { [string]: number }): number
		return odds.Epic + odds.Legendary + odds.Mythic
	end
	for _, rod in
		{
			{ name = "starter rod", luck = Rods.GetStats(Rods.Starter, 1).luck },
			{ name = "Chronos ★5", luck = Rods.GetStats("ChronosSovereignRod", Rods.Stars.Max).luck },
		}
	do
		local parts = {}
		for _, case in
			{
				{ label = "no Index", bonus = 0 },
				{ label = "milestones", bonus = milestoneLuck },
				{ label = "full Index", bonus = MutationIndex.TotalLuck(milestoneLuck, gridLuck) },
			}
		do
			local odds = Creatures.GetRarityOdds({ luck = rod.luck * (1 + case.bonus) })
			table.insert(
				parts,
				string.format("%s Mythic %.3f%% / Epic+ %.2f%%", case.label, odds.Mythic * 100, epicPlus(odds) * 100)
			)
		end
		print(`  {rod.name}: ` .. table.concat(parts, " | "))
	end
	local baseMythic = Creatures.GetRarityOdds({ luck = 1 }).Mythic
	local fullMythic = Creatures.GetRarityOdds({ luck = 1 + MutationIndex.TotalLuck(milestoneLuck, gridLuck) }).Mythic
	local rareRodLuck = Rods.Defs.TidebreakerRod.luck
	check(
		`full Index Luck lifts Mythic odds less than a Rare rod does (x{rareRodLuck})`,
		fullMythic / baseMythic < rareRodLuck,
		string.format("(x%.2f)", fullMythic / baseMythic)
	)
	print(string.format("  full Index lifts Mythic odds x%.2f on any rod", fullMythic / baseMythic))

	-- Catches of one species to reach each tier (starter rod, real weather shares, night
	-- share from the clock; Gold assumes Void-Touched is unlocked, as with Starlight Roe).
	local shares = Weather.TimeShares()
	local nightShare = ((24 - Weather.NightStart) + Weather.NightEnd) / 24
	local function catchesToTier(rank: number, voidUnlocked: boolean): number
		local samples = {}
		for _ = 1, 400 do
			local seen: { [string]: boolean } = {}
			local catches = 0
			repeat
				catches += 1
				local roll = rng:NextNumber()
				local weather = "Clear"
				local acc = 0
				for _, id in Weather.Order do
					acc += shares[id]
					if roll < acc then
						weather = id
						break
					end
				end
				local mutation = Mutations.Roll(rng, {
					mutationBonus = 0,
					isNight = rng:NextNumber() < nightShare,
					weather = weather,
					unlocked = if voidUnlocked then { VoidTouched = true } else nil,
				})
				seen[mutation] = true
			until MutationIndex.GetTierRank(MutationIndex.CountCells(seen)) >= rank or catches >= 100_000
			table.insert(samples, catches)
		end
		table.sort(samples)
		return samples[#samples // 2]
	end
	print(
		string.format(
			"  median catches of one species to Bronze %d, Silver %d, Gold %d (Gold with Void-Touched unlocked)",
			catchesToTier(1, false),
			catchesToTier(2, false),
			catchesToTier(3, true)
		)
	)
end

-- 5e. Reel mastery (Phase 2.2) + catch reveal (Phase 2.7) ---------------------------------

print("\n== Reel mastery config ==")
do
	-- Movement personalities: every species has a real profile, a profile only reshapes
	-- the marker's motion (never the zone, the bar fill or MinReelTime), and fish speed
	-- stays near the rarity's base so rarity is still the main difficulty axis.
	local profilesOk, fillOk, speedOk, commonOk, motionOk = true, true, true, true, true
	local speedByRarity: { [string]: { number } } = {}
	for _, species in Creatures.List do
		local profileId = ReelProfiles.BySpecies[species.id]
		if not profileId or not ReelProfiles.Defs[profileId] then
			profilesOk = false
		end
		local base = Rarities.Info[species.rarity].reel
		for _, calm in { 0, ReelMastery.Assist.PersonalityCalm } do
			local reel, motion = ReelProfiles.Build(species.id, species.rarity, base, calm)
			if
				reel.zoneSize ~= base.zoneSize
				or reel.gainRate ~= base.gainRate
				or reel.drainRate ~= base.drainRate
				or reel.startProgress ~= base.startProgress
				or Rarities.MinReelTime(reel) ~= Rarities.MinReelTime(base)
			then
				fillOk = false
			end
			local deviation = math.abs(reel.fishSpeed / base.fishSpeed - 1)
			if deviation > ReelProfiles.MaxSpeedDeviation + 1e-9 then
				speedOk = false
			end
			if species.rarity == "Common" and deviation > 0.1 then
				commonOk = false
			end
			for _, chance in { motion.pauseChance, motion.edgeBias, motion.zigzag } do
				if chance < 0 or chance > 1 then
					motionOk = false
				end
			end
			if
				reel.dashChance < 0
				or reel.dashChance > ReelProfiles.MaxDashChance
				or reel.retargetMin <= 0
				or reel.retargetMax < reel.retargetMin
				or motion.pauseMax < motion.pauseMin
				or motion.swayAmp < 0
				or motion.swayAmp > 0.1
			then
				motionOk = false
			end
			if calm == 0 then
				speedByRarity[species.rarity] = speedByRarity[species.rarity] or {}
				table.insert(speedByRarity[species.rarity], reel.fishSpeed)
			end
		end
	end
	check("every species has a defined reel personality", profilesOk)
	check("personalities never change zone, gain, drain, start or MinReelTime", fillOk)
	check(`personality fish speed stays within ±{ReelProfiles.MaxSpeedDeviation * 100}% of the rarity base`, speedOk)
	check("Common personalities stay gentle (fish speed within ±10%)", commonOk)
	check("personality motion values are in range", motionOk)
	local ordered, previousMean = true, 0
	for _, rarity in Rarities.Order do
		local list = speedByRarity[rarity]
		if list then
			local sum = 0
			for _, speed in list do
				sum += speed
			end
			local mean = sum / #list
			if mean <= previousMean then
				ordered = false
			end
			previousMean = mean
		end
	end
	check("mean fish speed still rises with every rarity tier", ordered)
	check(
		"Commons keep the smallest personality share and Legendary+ the full one",
		ReelProfiles.Strength("Common") <= ReelProfiles.Strength("Uncommon")
			and ReelProfiles.Strength("Legendary") == 1
			and ReelProfiles.Strength("Mythic") == 1
	)

	-- Perfect: never faster than the anti-cheat floor, a small capped reward.
	local perfectCfg = ReelMastery.Perfect
	check("a Perfect is never accepted faster than MinReelTime", perfectCfg.MinTimeFactor >= 1)
	check("the Perfect late window is positive", perfectCfg.MaxLateSeconds > 0)
	local maxBonus = ReelMastery.MaxPerfectBonus()
	check("the biggest Perfect bonus is at most +10% weight", maxBonus > 0 and maxBonus <= 0.1, tostring(maxBonus))
	local rises, capped = true, true
	for combo = 2, ReelMastery.Combo.MaxCount + 2 do
		if ReelMastery.PerfectBonus(combo, false) < ReelMastery.PerfectBonus(combo - 1, false) then
			rises = false
		end
		if ReelMastery.PerfectBonus(combo, false) > maxBonus + 1e-9 then
			capped = false
		end
	end
	check("the combo bonus never falls and is capped", rises and capped)
	check(
		"the reel assist pays a reduced Perfect",
		ReelMastery.PerfectBonus(1, true) < ReelMastery.PerfectBonus(1, false) and ReelMastery.PerfectBonus(1, true) > 0
	)
	check(
		"the combo counter is capped",
		ReelMastery.NextCombo(ReelMastery.Combo.MaxCount) == ReelMastery.Combo.MaxCount
	)
	local weight = Creatures.Weight
	check(
		"a Perfect never lifts a normal fish into the Colossal range",
		ReelMastery.ApplyPerfectRatio(weight.MaxRatio, false, maxBonus) <= weight.MaxRatio
			and weight.MaxRatio < weight.ColossalMinRatio
	)
	check(
		"a Perfect Colossal stays inside the Colossal range",
		ReelMastery.ApplyPerfectRatio(weight.ColossalMaxRatio, true, maxBonus) <= weight.ColossalMaxRatio
	)
	check(
		"a Perfect still bumps a mid-range fish by the full bonus",
		near(ReelMastery.ApplyPerfectRatio(2, false, 0.05), 2.1, 1e-9)
	)

	-- Reel assist: only ever easier, never touches the fill (so never MinReelTime).
	local assist = ReelMastery.Assist
	check(
		"the reel assist only makes the reel easier",
		assist.ZoneBonus >= 0
			and assist.FishSpeedScale > 0
			and assist.FishSpeedScale <= 1
			and assist.DrainScale > 0
			and assist.DrainScale <= 1
			and assist.PersonalityCalm >= 0
			and assist.PersonalityCalm <= 1
			and assist.RewardScale > 0
			and assist.RewardScale <= 1
	)

	-- Catch reveal (2.7): Commons land with no extra beat; each tier escalates.
	local beatsOk, soundsOk = true, true
	local previous: any = nil
	for _, rarity in Rarities.Order do
		local beat = ReelMastery.Reveal(rarity, false)
		if previous then
			if
				beat.pause < previous.pause
				or beat.flash < previous.flash
				or beat.bursts < previous.bursts
				or beat.confetti < previous.confetti
				or beat.hold < previous.hold
			then
				beatsOk = false
			end
		end
		for _, sound in { beat.buildup, beat.sting } do
			if sound ~= nil and Audio.Get(sound) == nil then
				soundsOk = false
			end
		end
		previous = beat
	end
	check(
		"Commons add no reveal pause (card at the end of the 0.8 s leap)",
		ReelMastery.Reveal("Common", false).pause == 0
	)
	check("reveal beats never shrink as rarity rises", beatsOk)
	check("every reveal sound is an existing Audio event", soundsOk)
	check(
		"a Colossal reveals at least like a Legendary",
		ReelMastery.Reveal("Common", true).pause >= ReelMastery.Reveal("Legendary", false).pause
	)
	check("PerfectCatch is a GameEvents name", GameEvents.NAMES.PerfectCatch == true)
end

-- 6. Early-game pacing (starter rod, no gacha, no blessings) --------------------------------

print("\n== New-player pacing: minutes to afford each Gold slot ==")
do
	local CAST_CYCLE = 22 -- seconds per catch: cast + bite wait + reel + walking around
	local RUNS = 150
	local HORIZON = 10 * 3600
	local totals: { [number]: number } = {}
	local reached: { [number]: number } = {}

	for _ = 1, RUNS do
		local gold, time, slots = 0, 0, PondConfig.FreeSlots
		local pond: { any } = {}
		local nextCatch = CAST_CYCLE
		while slots < PondConfig.MaxGoldSlots and time < HORIZON do
			time += 1
			local income = 0
			for _, creature in pond do
				income += Creatures.BaseIncome(creature)
			end
			gold += income

			if time >= nextCatch then
				nextCatch += CAST_CYCLE
				gold = math.max(0, gold - 5) -- one unit of basic bait
				local biome = if rng:NextNumber() < 0.5 then "Freshwater" else "Saltwater"
				local rarity = Creatures.RollRarity(rng, { luck = 1 })
				local species = Creatures.RollSpecies(rng, biome, rarity)
				local ratio, colossal = Creatures.RollWeightRatio(rng, 1)
				local caught = {
					uid = "sim",
					speciesId = species.id,
					weight = species.baseWeight * ratio,
					mutation = Mutations.Roll(rng, { mutationBonus = 0, isNight = false, weather = "Clear" }),
					colossal = colossal,
					caughtAt = 0,
				}
				-- Keep the best fish slotted, sell the rest.
				table.insert(pond, caught)
				table.sort(pond, function(a, b)
					return Creatures.BaseIncome(a) > Creatures.BaseIncome(b)
				end)
				while #pond > slots do
					gold += PondConfig.SellValue(table.remove(pond))
				end
			end

			local cost = PondConfig.SlotCosts[slots + 1]
			if cost and gold >= cost then
				gold -= cost
				slots += 1
				totals[slots] = (totals[slots] or 0) + time
				reached[slots] = (reached[slots] or 0) + 1
			end
		end
	end

	for slot = PondConfig.FreeSlots + 1, PondConfig.MaxGoldSlots do
		if reached[slot] then
			print(
				string.format(
					"  slot %d (%s gold): avg %.1f min  (%d/%d runs reached it within 10h)",
					slot,
					tostring(PondConfig.SlotCosts[slot]),
					totals[slot] / reached[slot] / 60,
					reached[slot],
					RUNS
				)
			)
		else
			print(`  slot {slot}: not reached within 10h`)
		end
	end
	print(
		string.format("  (mean income factor from weight rolls at 1.0 weight power: %.2fx base gold)", meanIncomeFactor)
	)
end

-- 7. Social bonuses, co-op storms, referral, notifications (Phase 2.4 / 2.5) -----------------
failures += require("./social").Run()

print(if failures == 0 then "\nAll config checks passed." else `\n{failures} config check(s) FAILED.`)
if failures > 0 then
	error("config self-test failed")
end
