-- Offline balance simulation + config self-test. Runs the REAL shared config
-- modules outside Roblox (via Lune), so the numbers always match the game.
--
--   lune run tools/sim/economy.luau
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local serde = require("@lune/serde")
local RandomShim = Loader.Random
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Seasons = requireNode(shared.Config.Seasons) -- fixed sim calendar: Seasons.Anchor + run time
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local Baits = requireNode(shared.Config.Baits)
local PondConfig = requireNode(shared.Config.PondConfig)
local Quests = requireNode(shared.Config.Quests)
local DailyRewards = requireNode(shared.Config.DailyRewards)
local IndexRewards = requireNode(shared.Config.IndexRewards)
local MutationIndex = requireNode(shared.Config.MutationIndex)
local Weather = requireNode(shared.Config.Weather)
local Biomes = requireNode(shared.Config.Biomes)
local ReelProfiles = requireNode(shared.Config.ReelProfiles)
local ReelMastery = requireNode(shared.Config.ReelMastery)
local Audio = requireNode(shared.Config.Audio)
local LiveEvents = requireNode(shared.Config.LiveEvents)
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
-- Colossal size jump (report "Colossals need a size jump"): x ColossalScaleBoost from the
-- Colossal range up, judged from the ratio when no flag is passed; never below it.
do
	local boost = Creatures.Weight.ColossalScaleBoost
	check(
		string.format("Colossal 7x draws at %.2f (7^0.65 x %.2f)", Creatures.ModelScale(7), boost),
		near(Creatures.ModelScale(7), 7 ^ 0.65 * boost, 1e-6) and near(Creatures.ModelScale(7), 4.78, 0.01)
	)
	check(
		string.format("Colossal 12x draws at %.2f", Creatures.ModelScale(12)),
		near(Creatures.ModelScale(12), 6.79, 0.01)
	)
	check(
		"the 6x non-Colossal cap draws unboosted (3.20), and an explicit flag wins",
		near(Creatures.ModelScale(6), 6 ^ 0.65, 1e-6)
			and near(Creatures.ModelScale(6, true), 6 ^ 0.65 * boost, 1e-6)
			and near(Creatures.ModelScale(7, false), 7 ^ 0.65, 1e-6)
	)
	check("ModelScale never shrinks a Colossal below the 6x cap", Creatures.ModelScale(7) > Creatures.ModelScale(6))
end

-- 3. Mutations --------------------------------------------------------------------------

-- Stacking (2026-12-18): RollAll rolls every mutation independently; CombinedMultiplier
-- values the set (best colour variant outside, the rest add m - 1 inside one bracket).
print("\n== Mutation stacking: CombinedMultiplier ==")
do
	local allOk = true
	for _, id in Mutations.RollOrder do
		if not near(Mutations.CombinedMultiplier({ id }), Mutations.GetMultiplier(id), 1e-9) then
			allOk = false
		end
	end
	check("one mutation alone pays exactly its own multiplier", allOk)
	check("no mutation = x1", Mutations.CombinedMultiplier({}) == 1)
	check(
		"Golden + Void-Touched = 2.5 x 10 = 25",
		near(Mutations.CombinedMultiplier({ "Golden", "VoidTouched" }), 25, 1e-9),
		tostring(Mutations.CombinedMultiplier({ "Golden", "VoidTouched" }))
	)
	check(
		"Golden + Albino = 3.75 (the higher variant multiplies, the other joins the bracket)",
		near(Mutations.CombinedMultiplier({ "Albino", "Golden" }), 3.75, 1e-9)
	)
	local full = Mutations.CombinedMultiplier(Mutations.RollOrder)
	check("all five = 2.5 x 18.5 = 46.25 (pure product would be 900)", near(full, 46.25, 1e-9), tostring(full))
	-- The documented ceiling: no subset of today's mutations is worth more than all five.
	local maxSubset = 0
	local order = Mutations.RollOrder
	for mask = 1, 2 ^ #order - 1 do
		local list = {}
		for bit = 1, #order do
			if (mask // 2 ^ (bit - 1)) % 2 == 1 then
				table.insert(list, order[bit])
			end
		end
		maxSubset = math.max(maxSubset, Mutations.CombinedMultiplier(list))
	end
	check("no stack beats the all-five ceiling of x46.25", near(maxSubset, 46.25, 1e-9), tostring(maxSubset))
	check(
		"duplicates, Normal and order don't change the value",
		near(Mutations.CombinedMultiplier({ "VoidTouched", "Golden", "Golden", "Normal" }), 25, 1e-9)
	)
	local legacy =
		{ uid = "x", speciesId = "AlligatorGar", weight = 30, mutation = "Golden", colossal = false, caughtAt = 0 }
	local stacked = table.clone(legacy)
	stacked.mutations = { "Golden" }
	check(
		"a save from before stacking (no `mutations`) earns what it did",
		near(Creatures.BaseIncome(legacy), Creatures.BaseIncome(stacked), 1e-9)
			and near(Creatures.BaseIncome(legacy), 36 * Rarities.Get("Rare").incomeScale * 2.5, 1e-9)
	)
	check(
		'ParseList refuses a typo and reads "Golden+VoidTouched"',
		Mutations.ParseList("Golden+Voidtouched") == nil
			and #(Mutations.ParseList("Golden+VoidTouched") or {}) == 2
			and Mutations.ParseList("VoidTouched+Golden")[1] == "VoidTouched"
	)
	check(
		"HeldMutations attribute round-trips rarest first",
		Mutations.ToAttribute({ "Albino", "VoidTouched" }) == "VoidTouched,Albino"
			and #Mutations.FromAttribute("VoidTouched,Albino,Bogus") == 2
	)
end

print("\n== Mutation rates (starter rod, RollAll) ==")
for _, scenario in
	{
		{ name = "clear day", ctx = { mutationBonus = 0, isNight = false, weather = "Clear" } },
		{ name = "storm night", ctx = { mutationBonus = 0, isNight = true, weather = "Storm" } },
		{
			name = "storm night, Void unlocked, +60% x +50% (Chronos + Mythic bait)",
			ctx = {
				mutationBonus = Mutations.CombineBonus(0.6, 0.5, 1),
				isNight = true,
				weather = "Storm",
				unlocked = { VoidTouched = true },
			},
		},
	}
do
	local counts = {}
	local stackSizes = {}
	for _ = 1, N do
		local list = Mutations.RollAll(rng, scenario.ctx)
		for _, id in list do
			counts[id] = (counts[id] or 0) + 1
		end
		stackSizes[#list] = (stackSizes[#list] or 0) + 1
	end
	local parts = {}
	local freqOk = true
	local worst = ""
	for _, id in Mutations.RollOrder do
		local freq = (counts[id] or 0) / N
		local p = Mutations.GetChance(id, scenario.ctx)
		-- Independent rolls: each mutation's frequency is its own GetChance (5 sigma + slack).
		local tolerance = 5 * math.sqrt(p * (1 - p) / N) + 1e-4
		if not near(freq, p, tolerance) then
			freqOk = false
			worst ..= string.format(" %s %.4f vs %.4f", id, freq, p)
		end
		table.insert(parts, string.format("%s %.2f%%", id, freq * 100))
	end
	print(`  {scenario.name}: ` .. table.concat(parts, " | "))
	print(
		string.format(
			"    stack sizes: 0 = %.2f%% | 1 = %.2f%% | 2 = %.3f%% | 3+ = %.4f%%",
			(stackSizes[0] or 0) / N * 100,
			(stackSizes[1] or 0) / N * 100,
			(stackSizes[2] or 0) / N * 100,
			((stackSizes[3] or 0) + (stackSizes[4] or 0) + (stackSizes[5] or 0)) / N * 100
		)
	)
	check(`{scenario.name}: every mutation's frequency equals GetChance`, freqOk, worst)
	if scenario.name == "clear day" then
		check("Albino ~8% and Golden ~3% by day", near((counts.Albino or 0) / N, 0.08, 0.004))
		check("no Void-Touched without an unlock", (counts.VoidTouched or 0) == 0)
		check("no Storm-Charged in clear weather", (counts.StormCharged or 0) == 0)
	end
end

-- Expected income multiplier per catch (starter rod, by day): stacking vs the old single roll
-- (first success rarest first, i.e. Mutations.Roll's old behaviour = Primary of RollAll).
-- Weighted by the real weather time shares; a Storm stacks Storm-Charged on top of its 2.5x
-- colour-mutation odds, so it moves most. Bound: the time-weighted lift stays under 5% (the
-- report's estimate for a clear day is +0.3%), so stacking is a tail feature, not a raise.
print("\n== Expected mutation income multiplier per catch (starter rod, day) ==")
do
	local shares = Weather.TimeShares()
	local weightedStacked, weightedSingle = 0, 0
	for _, weather in { "Clear", "Rain", "Storm" } do
		local ctx = { mutationBonus = 0, isNight = false, weather = weather }
		local stackedSum, singleSum = 0, 0
		for _ = 1, N do
			local list = Mutations.RollAll(rng, ctx)
			stackedSum += Mutations.CombinedMultiplier(list)
			singleSum += Mutations.GetMultiplier(Mutations.Primary(list))
		end
		local stacked, single = stackedSum / N, singleSum / N
		weightedStacked += stacked * (shares[weather] or 0)
		weightedSingle += single * (shares[weather] or 0)
		print(
			string.format(
				"  %-5s stacked x%.4f | single (pre-stacking) x%.4f | change %+.2f%%",
				weather,
				stacked,
				single,
				(stacked / single - 1) * 100
			)
		)
		check(`{weather}: stacking never lowers the average catch`, stacked >= single)
	end
	print(
		string.format(
			"  time-weighted: stacked x%.4f | single x%.4f | change %+.2f%%",
			weightedStacked,
			weightedSingle,
			(weightedStacked / weightedSingle - 1) * 100
		)
	)
	check(
		"time-weighted stacking lift under 5%",
		weightedStacked / weightedSingle < 1.05,
		string.format("(x%.4f)", weightedStacked / weightedSingle)
	)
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
	"GoldPerSec = BaseGold * tier incomeScale * ratio^1.5 * mutation",
	near(Creatures.BaseIncome(gar), 36 * Rarities.Get("Rare").incomeScale * 2 ^ 1.5 * 2.5, 1e-6),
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
	near(regen.perSlot[5], 3, 1e-6) and near(regen.perSlot[2], 140 * Rarities.Get("Epic").incomeScale, 1e-6)
)

local harmony = PondConfig.ComputeIncome({
	[1] = fish("PhantomMantaRay", 1),
	[2] = fish("Clownfish", 1),
	[3] = fish("Clownfish", 1),
})
check("Tidal Harmony: +8% per unique species (2 unique = x1.16)", near(harmony.pondMultiplier, 1.16, 1e-6))

local starfall = PondConfig.ComputeIncome({ [1] = fish("CelestialLeviathan", 1) }, { starfall = true })
check("Cosmic Tide: Starfall doubles income", near(starfall.total, 3600 * Rarities.Get("Mythic").incomeScale * 2, 1e-6))

-- Tier income scale (Rarities incomeScale, 2026-12-19): every tier still out-earns the whole tier
-- below it at the same weight, Common and Uncommon are untouched, and no scale rises with rarity.
do
	local lo: { [string]: number }, hi: { [string]: number } = {}, {}
	for _, species in Creatures.List do
		local pay = species.baseGold * Rarities.Get(species.rarity).incomeScale
		lo[species.rarity] = math.min(lo[species.rarity] or math.huge, pay)
		hi[species.rarity] = math.max(hi[species.rarity] or 0, pay)
	end
	local ordered, falling = true, true
	for index = 2, #Rarities.Order do
		local below, tier = Rarities.Order[index - 1], Rarities.Order[index]
		if lo[tier] and hi[below] and lo[tier] <= hi[below] then
			ordered = false
		end
		if Rarities.Get(tier).incomeScale > Rarities.Get(below).incomeScale then
			falling = false
		end
	end
	check("every tier's cheapest fish out-earns the tier below's best (after incomeScale)", ordered)
	check(
		"incomeScale never rises with rarity, and Common / Uncommon keep their pay",
		falling and Rarities.Get("Common").incomeScale == 1 and Rarities.Get("Uncommon").incomeScale == 1
	)
end

local hoard = PondConfig.GetFishingModifiers({ [1] = fish("JadeRiverDragon", 1), [2] = fish("AbyssalAngler", 1) })
check(
	"Dragon's Hoard +25% luck / +10% weight, Lure Light +12% Rare+",
	near(hoard.luckBonus, 0.25, 1e-6) and near(hoard.weightBonus, 0.10, 1e-6) and near(hoard.rarePlusBonus, 0.12, 1e-6)
)

-- 5. Rod gacha ----------------------------------------------------------------------------

print("\n== Rod gacha ==")
do
	-- Owner decision 2026-12-19: Epic+ by pull 50, Legendary+ by 100, Mythic by 200 (Rods.PityTiers).
	local pulls = 600_000
	local counts, pity = {}, Rods.NewPity()
	local drought = { epic = 0, legendary = 0, mythic = 0 }
	local worst = { epic = 0, legendary = 0, mythic = 0 }
	local mythicWaits: { number } = {}
	for _ = 1, pulls do
		local rodId, newPity = Rods.RollPull(rng, pity)
		pity = newPity
		local rarity = Rods.Defs[rodId].rarity
		counts[rarity] = (counts[rarity] or 0) + 1
		for _, tier in Rods.PityTiers do
			drought[tier.key] += 1
			if Rarities.IsAtLeast(rarity, tier.rarity) then
				worst[tier.key] = math.max(worst[tier.key], drought[tier.key])
				if tier.key == "mythic" then
					table.insert(mythicWaits, drought.mythic)
				end
				drought[tier.key] = 0
			end
		end
	end
	local parts = {}
	for _, rarity in Rarities.Order do
		table.insert(parts, string.format("%s %.2f%%", rarity, (counts[rarity] or 0) / pulls * 100))
	end
	print("  observed (pity included): " .. table.concat(parts, " | "))
	for _, tier in Rods.PityTiers do
		check(
			`pity guarantees {tier.rarity}{if tier.rarity == "Mythic" then "" else "+"} by pull {tier.threshold}`,
			worst[tier.key] <= tier.threshold,
			`longest wait {worst[tier.key]}`
		)
	end
	table.sort(mythicWaits)
	local atPity = 0
	for _, wait in mythicWaits do
		if wait == 200 then
			atPity += 1
		end
	end
	print(
		string.format(
			"  pulls to the Mythic rod: median %d, p25 %d, %.0f%% on the pity pull; worst case %s Gold",
			mythicWaits[math.max(1, #mythicWaits // 2)],
			mythicWaits[math.max(1, #mythicWaits // 4)],
			atPity / #mythicWaits * 100,
			tostring(Rods.PityTiers[1].threshold * Rods.Gacha.PullCost)
		)
	)
	-- Due on the same pull: the highest tier wins (pull 200 is a Mythic even with Epic due too).
	local both = { epic = Rods.PityTiers[3].threshold - 1, legendary = 50, mythic = Rods.PityTiers[1].threshold - 1 }
	local onlyMythic = true
	for _ = 1, 2000 do
		local rodId, after = Rods.RollPull(rng, both)
		onlyMythic = onlyMythic and Rods.Defs[rodId].rarity == "Mythic" and after.epic == 0 and after.legendary == 0
	end
	check("when several guarantees are due, the highest wins and resets the lower counters", onlyMythic)
	-- A Robux table (Epic counter only) never grows the Gold counters and uses Gacha.PityThreshold.
	local robux = { epic = Rods.Gacha.PityThreshold - 1 }
	local robuxOk = true
	for _ = 1, 2000 do
		local rodId, after = Rods.RollPull(rng, robux)
		robuxOk = robuxOk
			and Rarities.IsAtLeast(Rods.Defs[rodId].rarity, "Epic")
			and after.legendary == nil
			and after.mythic == nil
	end
	check("Robux pity (one Epic+ counter) stays separate and fires at Gacha.PityThreshold", robuxOk)

	local state = { stars = 1, shards = 0 }
	local dupes = 0
	while state.stars < Rods.Stars.Max do
		Rods.ApplyDuplicate(state, Rods.Defs.CoralCaster)
		dupes += 1
	end
	check("★1 -> ★5 takes 2+4+8+16 = 30 duplicates", dupes == 30, tostring(dupes))
end

-- 5a. Gold prices: flat rod pulls with a free welcome pull (2026-12-18) ------------------------

print("\n== Rod pull prices (flat) ==")
do
	local gacha = Rods.Gacha
	check(
		"a player's first single Gold pull is the free welcome pull, and only that one",
		Rods.GetPullCost(0) == 0
			and Rods.IsWelcomePull(0, 1)
			and not Rods.IsWelcomePull(0, gacha.MultiCount)
			and not Rods.IsWelcomePull(1, 1)
	)
	local flat = true
	for n = 1, 2000 do
		flat = flat and Rods.GetPullCost(n) == gacha.PullCost
	end
	check("every later Gold pull costs the same flat price, however many were bought", flat)
	local multiOk = true
	local expectedMulti = gacha.PullCost * gacha.MultiCount * (1 - gacha.MultiDiscount)
	for _, n in { 0, 1, 37, 150, 900 } do
		multiOk = multiOk and Rods.GetMultiCost(n) == Rods.GetMultiCost(0)
	end
	check(
		`a {gacha.MultiCount}-pull is always {gacha.MultiCount} flat prices less the discount`,
		multiOk and math.abs(Rods.GetMultiCost(0) - expectedMulti) <= expectedMulti * 0.006
	)
	check(
		"only 1 and MultiCount pulls have a price",
		Rods.GetPullBatchCost(0, 1) ~= nil
			and Rods.GetPullBatchCost(0, gacha.MultiCount) ~= nil
			and Rods.GetPullBatchCost(0, 2) == nil
			and Rods.GetPullBatchCost(0, 0) == nil
	)
	-- The welcome pull is a new rod: never below WelcomeMinRarity, the disclosure says so too.
	local minRarity = Rods.WelcomeMinRarity()
	local below = 0
	for _ = 1, 20_000 do
		local rodId = Rods.RollPull(rng, Rods.NewPity(), false, minRarity)
		if not Rarities.IsAtLeast(Rods.Defs[rodId].rarity, minRarity) then
			below += 1
		end
	end
	local welcomeOdds, welcomeOk = 0, true
	for _, entry in Rods.GetPullOdds(Rods.NewPity(), false, minRarity) do
		welcomeOdds += entry.pct
		welcomeOk = welcomeOk and Rarities.IsAtLeast(entry.rarity, minRarity)
	end
	check(
		`the welcome pull is always {minRarity} or better (20k rolls) and its odds say so`,
		below == 0 and welcomeOk and near(welcomeOdds, 100, 1e-9),
		tostring(below)
	)
	check("the rod shrine is expensive: one pull costs more than pond slot 5", gacha.PullCost > PondConfig.SlotCosts[5])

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
			"  pull %d (welcome pull free) | 10-pull %d | all slots %d | all rods to ★%d by fusion %d",
			gacha.PullCost,
			Rods.GetMultiCost(1),
			slotTotal,
			Rods.Stars.Max,
			fuseTotal
		)
	)
	-- 2026-12-19: was "over 20x the whole slot ladder" (the 3-to-8 ladder cost ~2.3B). The 14-slot
	-- ladder is itself a 12-20 h goal, so fusion now has to outlast it, not dwarf it.
	check("maxing every rod by fusion costs over 2x the whole slot ladder", fuseTotal > 2 * slotTotal)

	-- The first Gold slot keeps the old first slot's price, so the guide's last step lands early.
	check(
		"the first Gold slot costs 150k (the 3-to-8 ladder's slot 4)",
		PondConfig.SlotCosts[PondConfig.FreeSlots + 1] == 150_000
	)
	check(
		"4 free slots, Gold slots to 14, passes to 18 (owner 2026-12-19)",
		PondConfig.FreeSlots == 4 and PondConfig.MaxGoldSlots == 14 and PondConfig.MaxSlots == 18
	)
	check("the rod pull is a flat 35M (owner 2026-12-19)", Rods.Gacha.PullCost == 35_000_000)
	-- Save migration (DataService): old-ladder saves keep every bought slot plus the new free one.
	local migrateOk = PondConfig.MigrateLegacySlots(3) == 4
		and PondConfig.MigrateLegacySlots(4) == 5
		and PondConfig.MigrateLegacySlots(8) == 9
		and PondConfig.MigrateLegacySlots(nil) == PondConfig.FreeSlots
		and PondConfig.MigrateLegacySlots(0 / 0) == PondConfig.FreeSlots
		and PondConfig.MigrateLegacySlots(-5) == PondConfig.FreeSlots
		and PondConfig.MigrateLegacySlots(99) == PondConfig.MaxGoldSlots
	check("old saves migrate 3 -> 4, 4 -> 5, 8 -> 9 (no slot lost); bad values fall back to the free slots", migrateOk)
	-- The saved pity shape round-trips (DataService seeds old saves' rodLegendary / rodMythic from
	-- their Epic+ counter `rod` before this is read).
	local seeded = Rods.PityFromSave({ rod = 37, rodLegendary = 60, rodMythic = 150 })
	local written = { rod = 0, rodLegendary = 0, rodMythic = 0 }
	Rods.WritePity(written, seeded)
	check(
		"PityFromSave / WritePity round-trip the three Gold pity counters",
		seeded.epic == 37
			and seeded.legendary == 60
			and seeded.mythic == 150
			and written.rod == 37
			and written.rodLegendary == 60
			and written.rodMythic == 150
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

-- 5a3. Weather events + live-ops calendar (Phase 2.3) --------------------------------------

print("\n== Live events: config parsing ==")
do
	local sat = 1_797_688_800 -- 2026-12-19 14:00 UTC, a Saturday
	check("ISO time parses (Z)", LiveEvents.ParseTime("2026-12-19T14:00:00Z") == sat)
	check("ISO time parses (no seconds)", LiveEvents.ParseTime("2026-12-19T14:00Z") == sat)
	check("ISO time parses (+01:00 offset)", LiveEvents.ParseTime("2026-12-19T15:00:00+01:00") == sat)
	check("unix seconds pass through", LiveEvents.ParseTime(sat) == sat)
	check(
		"bad times are rejected",
		LiveEvents.ParseTime("2026-02-30T00:00Z") == nil
			and LiveEvents.ParseTime("next saturday") == nil
			and LiveEvents.ParseTime("2026-12-19T25:00Z") == nil
			and LiveEvents.ParseTime(0 / 0) == nil
			and LiveEvents.ParseTime(1e12) == nil
			and LiveEvents.ParseTime({}) == nil
	)
	check("weekday of 2026-12-19 is Saturday", LiveEvents.Weekday(sat) == 6)

	local example = serde.decode("json", LiveEvents.ExampleCalendarJson)
	local events, problems = LiveEvents.ParseCalendar(example)
	check(
		"example calendar parses cleanly",
		#events == 2 and #problems == 0,
		`({#events} events, {#problems} problems)`
	)
	check(
		"example calendar fields survive",
		events[1].weather == "Storm"
			and events[1].featuredSpecies == "AbyssalAngler"
			and events[1].multipliers.luck == 1.5
			and events[2].multipliers.gold == 2
			and events[2].featuredBait == "StarlightRoe"
	)

	local junk, junkProblems = LiveEvents.ParseCalendar({
		"not an object",
		{ name = "No dates" },
		{ start = "2026-12-20T00:00Z", ["end"] = "2026-12-20T00:01Z" }, -- too short
		{ start = "2026-12-20T00:00Z", ["end"] = "2026-12-21T00:00Z", weather = "Snow" },
		{
			id = "big",
			name = string.rep("A very long event name ", 5),
			start = "2026-12-20T00:00Z",
			["end"] = "2027-03-01T00:00Z",
			luck = 99,
			gold = -4,
			mutation = 0 / 0,
			featuredSpecies = "NotAFish",
		},
	})
	local big = junk[1]
	check("malformed entries are skipped with a reason", #junk == 1 and #junkProblems == 4)
	check(
		"event values are clamped",
		big ~= nil
			and big.multipliers.luck == LiveEvents.EventMax
			and big.multipliers.gold == 1
			and big.multipliers.mutation == 1
			and big.endsAt - big.startsAt == LiveEvents.MaxEventSeconds
			and utf8.len(big.name) == LiveEvents.MaxNameLength
			and big.featuredSpecies == nil
	)
	local notTable = LiveEvents.ParseCalendar("oops")
	local okError = pcall(LiveEvents.ParseCalendar, { { start = {}, ["end"] = true } })
	check("a non-table calendar or garbage entries never error", #notTable == 0 and okError)

	local schedule, scheduleProblems =
		LiveEvents.ParseSchedule({ weekday = 9, hourUtc = -3, boostWeather = "Fog", boostMinutes = 999 })
	check(
		"update schedule is clamped",
		schedule.weekday == 6
			and schedule.hourUtc == 0
			and schedule.boostMinutes == 180
			and schedule.boostWeather == "Storm"
			and #scheduleProblems == 1
	)
	local default = LiveEvents.ParseSchedule(nil)
	-- Off by default (audit 2026-12-18): a countdown to "the next update" is honest only in a week
	-- that ships one. Turned on in Configs, it is Saturday 14:00 UTC with a Storm hour.
	check(
		"default update slot is off, and Saturday 14:00 UTC with a Storm hour when turned on",
		not default.enabled and default.weekday == 6 and default.hourUtc == 14 and default.boostWeather == "Storm"
	)
end

print("\n== Live events: resolution ==")
do
	local thu = LiveEvents.ParseTime("2026-12-17T09:30:00Z") :: number
	local sat = LiveEvents.ParseTime("2026-12-19T14:00:00Z") :: number
	-- The default slot is off; these tests turn it on, as in a week that ships an update.
	local schedule = table.clone(LiveEvents.DefaultSchedule)
	schedule.enabled = true
	check("next update from Thursday is Saturday 14:00", LiveEvents.NextUpdateAt(schedule, thu) == sat)
	check(
		"at the update instant the next slot is a week later",
		LiveEvents.NextUpdateAt(schedule, sat) == sat + 7 * 86_400
	)
	local eve = LiveEvents.Resolve({}, schedule, sat - 1800)
	check(
		"the hour before an update is the Update Eve boost",
		eve.active ~= nil
			and eve.active.source == "UpdateBoost"
			and eve.active.endsAt == sat
			and eve.nextUpdateAt == sat
	)
	local quiet = LiveEvents.Resolve({}, schedule, thu)
	check(
		"no event outside the window; next event is the eve",
		quiet.active == nil and quiet.next ~= nil and quiet.next.startsAt == sat - 3600
	)
	local disabled = table.clone(schedule)
	disabled.enabled = false
	local off = LiveEvents.Resolve({}, disabled, sat - 1800)
	check("a disabled slot shows no countdown and no boost", off.nextUpdateAt == nil and off.active == nil)

	local calendar = LiveEvents.ParseCalendar({
		{ id = "a", start = thu - 3600, ["end"] = thu + 7200, gold = 2, luck = 1.2 },
		{ id = "b", start = thu - 60, ["end"] = thu + 600, luck = 1.5 },
	})
	local both = LiveEvents.Resolve(calendar, schedule, thu)
	check(
		"overlapping events take the best of each stat (no stacking)",
		both.multipliers.gold == 2 and both.multipliers.luck == 1.5 and both.activeCount == 2
	)
	check("the HUD names the event that ends first", both.active ~= nil and both.active.id == "b")
	local effective = LiveEvents.Effective(
		{ luck = 10, gold = 0.1, mutation = 1 },
		{ luck = 3, gold = 1, mutation = 2 }
	)
	check(
		"effective multipliers are clamped",
		effective.luck == LiveEvents.EffectiveMax
			and effective.gold == LiveEvents.EffectiveMin
			and effective.mutation == LiveEvents.MutationEffectiveMax
	)

	-- P1-2 (audit 2026-12-18): the live mutation multiplier has its own ceiling. Mutations stack, so
	-- the multiplier acts almost exponentially; measured on the strongest cast the game allows
	-- (Chronos Sovereign Rod at max stars + Starlight Roe on a Storm night) and on a plain cast
	-- (starter rod, Earthworm, clear day). Bounds: at the ceiling the average catch multiplier is at
	-- most MUTATION_EVENT_BOUND x its 1x value, 3+ stacks stay a small share of plain casts and under
	-- STRONG_STACK3_MAX of the strongest casts. At the old 5x ceiling the strongest cast went
	-- x7.27 -> x39 with 3+ stacks on most catches; at 1.5x it measured x7.27 -> x11.6 (3+ stacks
	-- 11% -> 31%), the plain cast x1.087 -> x1.131.
	do
		local MUTATION_EVENT_BOUND = 1.75 -- an event lifts the average catch by at most 75% (5x: +436%)
		local PLAIN_STACK3_MAX = 0.01 -- 3+ stacks on a plain cast during a capped event
		local STRONG_STACK3_MAX = 0.40 -- 3+ stacks on the strongest cast during a capped event
		local SAMPLES = 60_000
		local chronos = Rods.Defs.ChronosSovereignRod
		local roe = Baits.Defs.StarlightRoe
		local worm = Baits.Defs.Earthworm
		local starter = Rods.Defs[Rods.Starter]
		local function measure(rod: any, stars: number, bait: any, weather: string, night: boolean, live: number)
			local stats = Rods.GetStats(rod.id, stars)
			local ctx = {
				mutationBonus = Mutations.CombineBonus(stats.mutationBonus, bait.mutationBonus or 0, live),
				isNight = night,
				weather = weather,
				affinity = Mutations.MergeAffinity(rod.mutationAffinity, bait.mutationAffinity),
				unlocked = Mutations.MergeUnlocks(rod.unlocksMutations, bait.unlocksMutations),
			}
			local total, stack3 = 0, 0
			for _ = 1, SAMPLES do
				local list = Mutations.RollAll(rng, ctx :: any)
				total += Mutations.CombinedMultiplier(list)
				if #list >= 3 then
					stack3 += 1
				end
			end
			return total / SAMPLES, stack3 / SAMPLES
		end
		local cap = LiveEvents.MutationEffectiveMax
		local strong1, strongStack1 = measure(chronos, Rods.Stars.Max, roe, "Storm", true, 1)
		local strongCap, strongStackCap = measure(chronos, Rods.Stars.Max, roe, "Storm", true, cap)
		local strongOld = measure(chronos, Rods.Stars.Max, roe, "Storm", true, LiveEvents.EffectiveMax)
		local plain1, plainStack1 = measure(starter, 1, worm, "Clear", false, 1)
		local plainCap, plainStackCap = measure(starter, 1, worm, "Clear", false, cap)
		print(
			string.format(
				"  live mutation: strongest cast x%.2f at 1x, x%.2f at the %.1fx ceiling (x%.2f at %gx), 3+ stacks %.1f%% -> %.1f%%",
				strong1,
				strongCap,
				cap,
				strongOld,
				LiveEvents.EffectiveMax,
				strongStack1 * 100,
				strongStackCap * 100
			)
		)
		print(
			string.format(
				"  live mutation: plain cast x%.3f at 1x, x%.3f at the ceiling, 3+ stacks %.2f%% -> %.2f%%",
				plain1,
				plainCap,
				plainStack1 * 100,
				plainStackCap * 100
			)
		)
		check("the live mutation ceiling is under the Luck / Gold ceiling", cap < LiveEvents.EffectiveMax and cap >= 1)
		check(
			`a capped mutation event lifts the strongest cast's average catch by at most x{MUTATION_EVENT_BOUND}`,
			strongCap <= strong1 * MUTATION_EVENT_BOUND,
			string.format("(x%.2f vs x%.2f)", strongCap, strong1)
		)
		check(
			`a capped mutation event lifts a plain cast's average catch by at most x{MUTATION_EVENT_BOUND}`,
			plainCap <= plain1 * MUTATION_EVENT_BOUND
		)
		check(
			`3+ stacks stay under {STRONG_STACK3_MAX * 100}% of the strongest casts during a capped event`,
			strongStackCap < STRONG_STACK3_MAX,
			string.format("(%.1f%%)", strongStackCap * 100)
		)
		check(
			`3+ stacks stay under {PLAIN_STACK3_MAX * 100}% of plain casts during a capped event`,
			plainStackCap < PLAIN_STACK3_MAX,
			string.format("(%.2f%%)", plainStackCap * 100)
		)
	end

	local stormy = LiveEvents.ParseCalendar({
		{ id = "s", start = sat - 7200, ["end"] = sat - 1800, weather = "Rain" },
	})
	local segments = LiveEvents.WeatherSegments(stormy, schedule, thu)
	local overlap = false
	for index = 2, #segments do
		if segments[index].startsAt < segments[index - 1].endsAt then
			overlap = true
		end
	end
	check(
		"weather segments never overlap; the calendar beats the update eve",
		not overlap and #segments >= 1 and segments[1].source == "LiveEvent" and segments[1].weather == "Rain"
	)
	check(
		"Describe() reads well",
		LiveEvents.Describe({ luck = 1.5, gold = 2, mutation = 1 }) == "2x Gold · 1.5x Luck"
	)
end

print("\n== Weather events: scheduler ==")
do
	local t0 = 1_000_000
	local function segment(key: string, weather: string, startsAt: number, endsAt: number): any
		return {
			key = key,
			weather = weather,
			startsAt = startsAt,
			endsAt = endsAt,
			source = "LiveEvent",
			priority = Weather.PriorityFor("LiveEvent"),
		}
	end

	local state = Weather.NewScheduler(rng, t0, Weather.Calm, 600)
	check("invalid weather is refused", not Weather.StartEvent(state, rng, t0, "Snow", 60, "Summon"))
	check(
		"invalid durations are refused",
		not Weather.StartEvent(state, rng, t0, "Storm", 0, "Summon")
			and not Weather.StartEvent(state, rng, t0, "Storm", 0 / 0, "Summon")
	)

	-- A live event 100 s away cuts a 180 s summon short, and the forecast says so.
	Weather.SetSegments(state, rng, t0, { segment("live", "Rain", t0 + 100, t0 + 3700) })
	check(
		"a summon before a live event is accepted but ends when it starts",
		Weather.StartEvent(state, rng, t0, "Storm", 180, "Summon")
			and state.endsAt == t0 + 100
			and state.upcoming == "Rain"
	)
	Weather.Step(state, rng, t0 + 100)
	check("the live event starts on time", state.current == "Rain" and state.source == "LiveEvent")
	check("a summon cannot cut a live event short", not Weather.StartEvent(state, rng, t0 + 200, "Storm", 60, "Summon"))
	check("Dev always wins", Weather.StartEvent(state, rng, t0 + 300, "Clear", 60, "Dev"))
	check("the live event is forecast to resume after Dev", state.upcoming == "Rain" and state.endsAt == t0 + 360)
	Weather.Step(state, rng, t0 + 360)
	check(
		"...and resumes until its end",
		state.current == "Rain" and state.endsAt == t0 + 3700 and state.source == "LiveEvent"
	)
	check(
		"summons stay blocked after the Dev command",
		not Weather.StartEvent(state, rng, t0 + 400, "Storm", 60, "Summon")
	)
	Weather.SetSegments(state, rng, t0 + 500, {})
	Weather.Step(state, rng, t0 + 500)
	check(
		"removing the event from the calendar ends it",
		state.source == nil and state.priority == Weather.ChainPriority
	)
	check("a summon on the plain chain is accepted", Weather.StartEvent(state, rng, t0 + 600, "Storm", 120, "Summon"))
	check("a summon can replace a summon", Weather.StartEvent(state, rng, t0 + 610, "Rain", 120, "Summon"))

	-- 28 days of the default schedule (on) + the example calendar, with a summon
	-- attempt every 10-30 min. The forecast must always come true unless a summon
	-- interrupts, live windows must always show their weather, and summons must never
	-- start inside one.
	local start = LiveEvents.ParseTime("2026-12-11T00:00:00Z") :: number
	local calendar = LiveEvents.ParseCalendar(serde.decode("json", LiveEvents.ExampleCalendarJson))
	-- The default schedule turned on (every week ships an update): the busiest case.
	local schedule = table.clone(LiveEvents.DefaultSchedule)
	schedule.enabled = true
	local walk = Weather.NewScheduler(rng, start, Weather.Calm, Weather.OpeningCalmSeconds)
	Weather.SetSegments(walk, rng, start, LiveEvents.WeatherSegments(calendar, schedule, start))
	local t = start
	local stop = start + 28 * 86_400
	local nextSummon = t + rng:NextNumber(600, 1800)
	local seconds: { [string]: number } = {}
	local misses, transitions, summons, summonsInLive, liveMismatch, refused = 0, 0, 0, 0, 0, 0
	while t < stop do
		local nextT = math.min(walk.endsAt, nextSummon, stop)
		for _, seg in walk.segments do
			if seg.startsAt > t then
				nextT = math.min(nextT, seg.startsAt)
				break
			end
		end
		seconds[walk.current] = (seconds[walk.current] or 0) + (nextT - t)
		t = nextT
		Weather.SetSegments(walk, rng, t, LiveEvents.WeatherSegments(calendar, schedule, t))
		local expected = walk.upcoming
		if Weather.Step(walk, rng, t) then
			transitions += 1
			if walk.current ~= expected then
				misses += 1
			end
		end
		local live = nil
		for _, seg in walk.segments do
			if seg.startsAt <= t and t < seg.endsAt then
				live = seg
			end
		end
		if live and walk.current ~= live.weather then
			liveMismatch += 1
		end
		if t >= nextSummon then
			nextSummon = t + rng:NextNumber(600, 1800)
			if Weather.StartEvent(walk, rng, t, "Storm", 180, "Summon") then
				summons += 1
				if live then
					summonsInLive += 1
				end
			elseif not live then
				refused += 1
			end
		end
	end
	local total = stop - start
	local parts = {}
	for _, id in Weather.Order do
		table.insert(parts, string.format("%s %.1f%%", id, (seconds[id] or 0) / total * 100))
	end
	print(`  28 days, default slot + example calendar + summons: {table.concat(parts, " | ")}`)
	print(`  {transitions} scheduled transitions, {summons} summons started`)
	check("every forecast came true (WeatherNext is truthful)", misses == 0, `({misses} misses)`)
	check("live windows always show their weather", liveMismatch == 0, `({liveMismatch})`)
	check("no summon ever started inside a live window", summonsInLive == 0)
	check("summons outside live windows are never refused", refused == 0, `({refused})`)

	-- Base chain + the weekly Storm hour (no calendar, no summons): events stay a minority.
	local base = Weather.TimeShares()
	local boostShare = LiveEvents.DefaultSchedule.boostMinutes * 60 / (7 * 86_400)
	local stormWithBoost = base.Storm * (1 - boostShare) + boostShare
	print(
		string.format(
			"  weekly Storm hour: Storm %.1f%% -> %.1f%% of server time",
			base.Storm * 100,
			stormWithBoost * 100
		)
	)
	check("with the weekly Storm hour, Rain + Storm stay < 40%", 1 - base[Weather.Calm] * (1 - boostShare) < 0.40)
end

-- 5b. Quests -------------------------------------------------------------------------------

print("\n== Bait Merchant random deal ==")
do
	-- 4 weeks of rotations: every deal is a counter bait of Common, Uncommon or Rare at its counter
	-- price less the discount, never the same bait twice in a row, deterministic, and a player
	-- without the Ember Grotto never gets a Thermal bait.
	local ROTATIONS = 4 * 7 * 24 * 4
	local start = 1_900_000 -- any rotation number: the roll is a function of it alone
	local tierCount: { [string]: number } = {}
	local seenBait: { [string]: boolean } = {}
	local shapeOk, repeatOk, stableOk, lockedOk, capOk = true, true, true, true, true
	local previous: string? = nil
	for rotation = start, start + ROTATIONS - 1 do
		local deal = Baits.GetMerchantDeal(rotation, true)
		local def = Baits.Defs[deal.baitId]
		shapeOk = shapeOk
			and def ~= nil
			and def.price ~= nil
			and not Rarities.IsAtLeast(def.rarity, "Epic")
			and deal.basePrice == def.price
			and deal.salePrice == Baits.MerchantSalePrice(def.price)
			and deal.salePrice < deal.basePrice
		capOk = capOk and deal.maxBundles == Baits.Merchant.MaxBundles[def.rarity] and deal.maxBundles >= 1
		repeatOk = repeatOk and deal.baitId ~= previous
		previous = deal.baitId
		stableOk = stableOk and Baits.GetMerchantDeal(rotation, true).baitId == deal.baitId
		local locked = Baits.GetMerchantDeal(rotation, false)
		local lockedDef = Baits.Defs[locked.baitId]
		lockedOk = lockedOk and lockedDef.biome ~= "Thermal" and lockedDef.rarity == def.rarity
		if def.biome ~= "Thermal" then
			lockedOk = lockedOk and locked.baitId == deal.baitId
		end
		tierCount[def.rarity] = (tierCount[def.rarity] or 0) + 1
		seenBait[deal.baitId] = true
	end
	check("every deal is a Common, Uncommon or Rare counter bait at its counter price less the discount", shapeOk)
	check("each deal's stock cap is its tier's", capOk)
	check("the Merchant never features the same bait two rotations in a row", repeatOk)
	check("the deal is the same every time it is asked for (every server agrees)", stableOk)
	check("a player without the Ember Grotto gets the same tier from a water they can fish", lockedOk)
	local everyBait = true
	for _, id in Baits.DisplayOrder do
		local def = Baits.Defs[id]
		if def.price and not Rarities.IsAtLeast(def.rarity, "Epic") then
			everyBait = everyBait and seenBait[id] == true
		end
	end
	check("every Common, Uncommon and Rare counter bait comes up in 4 weeks", everyBait)
	local weightTotal = 0
	for _, tier in Baits.MerchantTiers do
		weightTotal += Baits.Merchant.TierWeights[tier]
	end
	local shareOk = true
	local parts = {}
	for _, tier in Baits.MerchantTiers do
		local share = (tierCount[tier] or 0) / ROTATIONS
		local expected = Baits.Merchant.TierWeights[tier] / weightTotal
		shareOk = shareOk and math.abs(share - expected) < 0.03
		table.insert(parts, string.format("%s %.1f%%", tier, share * 100))
	end
	print("  tier share over 4 weeks: " .. table.concat(parts, " | "))
	check("the deal's tier follows Merchant.TierWeights (within 3 pp over 4 weeks)", shareOk)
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

-- 5c. Daily login ladder (Phase 2.6) ------------------------------------------------------

print("\n== Daily login ladder ==")
do
	check("DailyRewards.Week has 7 days", #DailyRewards.Week == 7)
	local daysOk, noPull = true, true
	for index, def in DailyRewards.Week do
		if def.day ~= index or def.flatGold <= 0 or def.incomeSeconds < 0 then
			daysOk = false
		end
		for _, bait in def.baits or {} do
			if not Baits.Defs[bait.id] or bait.amount < 1 then
				daysOk = false
			end
		end
		if (def :: any).freeRodPull then
			noPull = false
		end
	end
	check("all 7 ladder days have valid gold and baits", daysOk)
	check("no ladder day grants a Free Rod Pull (Day 7 is a bait chest now)", noPull)
	local day7 = DailyRewards.GetReward(7)
	local premium = 0
	for _, bait in day7.baits do
		local def = Baits.Defs[bait.id]
		if def and def.rarity ~= "Common" then
			premium += bait.amount
		end
	end
	check("Day 7 grants premium bait", premium >= 5, `({premium} premium bait)`)

	-- Within a week Gold never drops from one day to the next, and every week pays at
	-- least the week before (then levels off at MaxWeekScale).
	local monotonic = true
	for day = 2, 70 do
		local a, b = DailyRewards.GetReward(day - 1), DailyRewards.GetReward(day)
		if b.weekDay > 1 and (b.incomeSeconds < a.incomeSeconds or b.flatGold < a.flatGold) then
			monotonic = false
		end
		local lastWeek = if day > 7 then DailyRewards.GetReward(day - 7) else nil
		if lastWeek and (b.incomeSeconds < lastWeek.incomeSeconds or b.flatGold < lastWeek.flatGold) then
			monotonic = false
		end
	end
	check("Gold rises within each week and week over week", monotonic)
	check(
		"week scale grows gently and caps",
		near(DailyRewards.WeekScale(2), 1 + DailyRewards.WeekGrowth, 1e-9)
			and DailyRewards.WeekScale(100) == DailyRewards.MaxWeekScale
			and DailyRewards.MaxWeekScale <= 1.5
	)
	check(
		"ComputeGold = max(flat floor, pond income x income seconds)",
		DailyRewards.ComputeGold(DailyRewards.GetReward(1), 0) == DailyRewards.GetReward(1).flatGold
			and DailyRewards.ComputeGold(DailyRewards.GetReward(1), 1000)
				== math.floor(1000 * DailyRewards.GetReward(1).incomeSeconds)
	)

	-- The streak pauses instead of resetting.
	local daySec = DailyRewards.CooldownSeconds
	local canFirst, daysFirst = DailyRewards.GetStatus(0, 0, daySec * 10 + 500)
	local canSame, daysSame, nextSame = DailyRewards.GetStatus(2, daySec * 10 + 500, daySec * 10 + 3600)
	local canNext, daysNext = DailyRewards.GetStatus(2, daySec * 10 + 500, daySec * 11 + 600)
	local canLate, daysLate = DailyRewards.GetStatus(5, daySec * 10 + 500, daySec * 13 + 600)
	local canYear, daysYear = DailyRewards.GetStatus(19, daySec * 10 + 500, daySec * 400)
	check("first claim allowed at ladder day 0", canFirst and daysFirst == 0)
	check("same-day repeat blocked until the next UTC day", not canSame and daysSame == 2 and nextSame == daySec * 11)
	check("next-day claim continues the ladder", canNext and daysNext == 2)
	check("a missed day pauses the ladder (no reset)", canLate and daysLate == 5)
	check("a year away still resumes where the player left off", canYear and daysYear == 19)
	check("day 8 is week 2, day 1", DailyRewards.GetReward(8).week == 2 and DailyRewards.GetReward(8).weekDay == 1)
	check(
		"v1 saves keep their streak position (0-7) on migration",
		DailyRewards.MigrateStreak(5) == 5
			and DailyRewards.MigrateStreak(7) == 7
			and DailyRewards.MigrateStreak(12) == 7
			and DailyRewards.MigrateStreak(0 / 0) == 0
			and DailyRewards.MigrateStreak(nil) == 0
	)

	-- Share of income. Target: 28 consecutive claims pay 5-12% of the pond income a
	-- player earns in 28 daily sessions of 25 min (GameAnalytics 2025 median session
	-- ~17-35 min). Below 5% nobody notices the ladder; above ~12% logging in starts to
	-- rival playing, which is the "having to" pattern the plan rules out. Pond income
	-- only, so with catches and sales on top the true share is lower still.
	local SESSION_SECONDS = 25 * 60
	local ladderSeconds = 0
	for day = 1, 28 do
		ladderSeconds += DailyRewards.GetReward(day).incomeSeconds
	end
	local share = ladderSeconds / (28 * SESSION_SECONDS)
	print(
		string.format(
			"  28 claims = %.0f s of pond income vs %d s played: %.1f%% (weeks 1-4 scale %.2f-%.2f)",
			ladderSeconds,
			28 * SESSION_SECONDS,
			share * 100,
			DailyRewards.WeekScale(1),
			DailyRewards.WeekScale(4)
		)
	)
	check("28-day ladder Gold is 5-12% of session pond income", share >= 0.05 and share <= 0.12)
	local weekOneFlat = 0
	for day = 1, 7 do
		weekOneFlat += DailyRewards.GetReward(day).flatGold
	end
	local firstSlot = PondConfig.SlotCosts[PondConfig.FreeSlots + 1]
	check(
		"a whole week of flat floors stays below the first Gold slot",
		weekOneFlat < firstSlot,
		`({weekOneFlat} vs {firstSlot})`
	)
	-- Someone who logs in every third day climbs at a third of the pace but never
	-- falls back: after 84 days they are on ladder day 28.
	local days, last = 0, 0
	for t = 1, 84 do
		local now = t * daySec + 100
		local canClaim, claimed = DailyRewards.GetStatus(days, last, now)
		if t % 3 == 0 and canClaim then
			days = claimed + 1
			last = now
		end
	end
	check("an every-third-day player reaches ladder day 28 in 84 days", days == 28, `(day {days})`)
end

-- 5d. Fish Index rewards -------------------------------------------------------------------

print("\n== Fish Index rewards config ==")
do
	check("IndexRewards has 9 milestones (7 run-1 + Grotto Keeper + Secret Keeper)", #IndexRewards.Milestones == 9)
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
	check("all index milestones have valid ids, goals, gold, and baits", milestonesOk)
	check("total permanent index luck bonus is +25%", near(totalLuck, 0.25, 1e-6), tostring(totalLuck))
	local completeReward = (IndexRewards.Get("CompleteAll") :: any).reward
	check(
		"Index Gold pays max(flat gold, pond income x incomeSeconds)",
		IndexRewards.ComputeGold(completeReward, 0) == completeReward.gold
			and IndexRewards.ComputeGold(completeReward, 1e6) == math.floor(1e6 * completeReward.incomeSeconds)
	)

	-- The Basin Bestiary counts the two starting waters, so a run-1 player can finish it
	-- (the Ember Grotto opens after a Tide Reset and have their own milestone). Secret
	-- species (about 1 in 5,000 casts) count toward none of the roster goals: they have
	-- their own milestone, Secret Keeper (2026-12-18).
	local all12 = IndexRewards.Get("CompleteAll")
	local startingSpecies, thermalSpecies, startingSecrets = 0, 0, 0
	local everySecret: { [string]: boolean } = {}
	local everyNonSecret: { [string]: boolean } = {}
	for _, species in Creatures.List do
		local secret = not Rarities.CountsForCompletion(species.rarity)
		if secret then
			everySecret[species.id] = true
			if species.biome ~= "Thermal" then
				startingSecrets += 1
			end
		else
			everyNonSecret[species.id] = true
			if species.biome == "Thermal" then
				thermalSpecies += 1
			else
				startingSpecies += 1
			end
		end
	end
	check(
		"CompleteAll requires every Freshwater and Saltwater species and grants Free Rod Pull",
		all12 ~= nil
			and all12.goal == startingSpecies
			and IndexRewards.CountSpecies(all12) == startingSpecies
			and all12.reward.freeRodPull == true
	)
	local thermal = IndexRewards.Get("ThermalMaster")
	check(
		"ThermalMaster requires every Thermal species (Secret aside)",
		thermal ~= nil and thermalSpecies == 6 and thermal.goal == thermalSpecies,
		`({thermalSpecies} Thermal species)`
	)
	-- Secret Keeper: both starting-water Secrets, nothing else; Secrets never complete the rest.
	local secretKeeper = IndexRewards.Get("SecretKeeper")
	local secretsDone, nonSecretProgress, allButSecrets, onlySecretsProgress = false, 1, false, 1
	if secretKeeper and all12 then
		secretsDone = select(3, IndexRewards.GetProgress(secretKeeper, everySecret))
		nonSecretProgress = IndexRewards.GetProgress(secretKeeper, everyNonSecret)
		allButSecrets = select(3, IndexRewards.GetProgress(all12, everyNonSecret))
		onlySecretsProgress = IndexRewards.GetProgress(all12, everySecret)
	end
	check(
		"Secret Keeper needs both starting-water Secrets and pays no Luck",
		secretKeeper ~= nil
			and startingSecrets == 2
			and secretKeeper.goal == startingSecrets
			and secretKeeper.reward.luckBonus == 0
			and secretsDone
			and nonSecretProgress == 0,
		`({startingSecrets} starting Secrets)`
	)
	check(
		"Secrets are out of every roster goal: CompleteAll completes without them and ignores them",
		allButSecrets == true and onlySecretsProgress == 0
	)

	-- Goals follow the roster (plan 3.2): nothing in IndexRewards names a species count.
	local freshOnly: { [string]: boolean } = {}
	local freshCount, saltCount = 0, 0
	for _, species in Creatures.List do
		-- A Freshwater Secret is in the map too: it must not count toward the water Master.
		if species.biome == "Freshwater" then
			freshOnly[species.id] = true
		end
		if Rarities.CountsForCompletion(species.rarity) then
			if species.biome == "Freshwater" then
				freshCount += 1
			elseif species.biome == "Saltwater" then
				saltCount += 1
			end
		end
	end
	local fProg, fGoal, fDone = IndexRewards.GetProgress(IndexRewards.Get("FreshwaterMaster"), freshOnly)
	local sProg, sGoal, sDone = IndexRewards.GetProgress(IndexRewards.Get("SaltwaterMaster"), freshOnly)
	check(
		`FreshwaterMaster completes with all {freshCount} Freshwater species`,
		fProg == freshCount and fGoal == freshCount and fDone
	)
	check(
		`SaltwaterMaster stays 0/{saltCount} with only Freshwater species`,
		sProg == 0 and sGoal == saltCount and not sDone
	)
	local half, most = IndexRewards.Get("DiscoverHalf"), IndexRewards.Get("DiscoverMost")
	-- Run-1 milestones count the two starting waters; Thermal opens after a Tide Reset.
	local startingCount = freshCount + saltCount
	check(
		"discovery goals climb 3 < 6 < half < most < all of the starting waters",
		half ~= nil
			and most ~= nil
			and half.goal == math.floor(startingCount / 2 + 0.5)
			and 6 < half.goal
			and half.goal < most.goal
			and most.goal < startingCount,
		if half and most then `({half.goal} / {most.goal} / {startingCount})` else "missing"
	)
end

-- 5d1. Index titles and the capstone (2026-12-18) ------------------------------------------

print("\n== Index titles and capstone rewards ==")
do
	-- Titles.luau asserts at load that every milestone and Mutation Index rule names exactly one
	-- title; requiring it here runs those checks under the sim.
	local Titles = requireNode(shared.Config.Titles)
	-- Claimed titles only: Logbook / Expedition / Challenge titles are granted by their services
	-- (retention build, Group C; checked in 7c / 7e / 7f).
	local claimable = 0
	for _, def in Titles.List do
		if not Titles.IsGranted(def) then
			claimable += 1
		end
	end
	check(
		"every milestone and Mutation Index title has one wearable title",
		claimable == #IndexRewards.Milestones + #MutationIndex.Titles,
		`({claimable} claimable titles)`
	)
	local capstoneTop = true
	for _, def in Titles.List do
		if def.tier > 7 or (def.id ~= "BestiaryMaster" and def.id ~= "LivingLegend" and def.tier >= 7) then
			capstoneTop = false
		end
	end
	check("only the two completion titles reach the Prismatic tier", capstoneTop)
	local completeAll = IndexRewards.Get("CompleteAll")
	local roe = 0
	if completeAll then
		for _, grant in IndexRewards.BaitGrants(completeAll.reward) do
			if grant.baitId == "StarlightRoe" then
				roe += grant.count
			end
		end
	end
	check("completing the Bestiary pays Mythic bait (Starlight Roe)", roe >= 5, `{roe} Roe`)
	-- Chase-bait supply ceiling: all milestone Roe together stay under about a day of full-stock
	-- Bait Crate play (~0.31 Roe an hour), so the Index never replaces the crate as the Roe faucet.
	-- (The label used to say "Merchant": the Merchant stopped selling chase bait on 2026-12-18.)
	local allRoe = 0
	for _, def in IndexRewards.Milestones do
		for _, grant in IndexRewards.BaitGrants(def.reward) do
			if grant.baitId == "StarlightRoe" then
				allRoe += grant.count
			end
		end
	end
	check("all Index Roe <= 8 (one-off, about a day of full-stock Bait Crate supply)", allRoe <= 8, `{allRoe} Roe`)
	check(
		"the Secret Keeper title sits below the Prismatic capstones (tier 6)",
		Titles.ForMilestone("SecretKeeper") ~= nil and (Titles.ForMilestone("SecretKeeper") :: any).tier == 6
	)
	-- First-catch bonus over the starting roster (the two Secrets included) stays under the
	-- capstone's Gold time.
	local firstCatchSeconds = 0
	for _, species in Creatures.List do
		if species.biome ~= "Thermal" then
			local def = IndexRewards.FirstCatch[species.rarity]
			firstCatchSeconds += if def then def.incomeSeconds else 0
		end
	end
	check(
		"first-catch bonuses over the starting waters < the capstone's income time",
		completeAll ~= nil and firstCatchSeconds < completeAll.reward.incomeSeconds,
		`({firstCatchSeconds} s vs {if completeAll then completeAll.reward.incomeSeconds else 0} s)`
	)
	local firstCatchOrdered = true
	for index = 2, #Rarities.Order do
		local lower = IndexRewards.FirstCatch[Rarities.Order[index - 1]]
		local upper = IndexRewards.FirstCatch[Rarities.Order[index]]
		if not (lower and upper and upper.gold > lower.gold and upper.incomeSeconds > lower.incomeSeconds) then
			firstCatchOrdered = false
		end
	end
	check("every tier, Secret included, has a first-catch bonus that rises with rarity", firstCatchOrdered)
	check(
		"first-catch bonus pays the floor at zero income and scales with income",
		IndexRewards.FirstCatchGold("Mythic", 0) == IndexRewards.FirstCatch.Mythic.gold
			and IndexRewards.FirstCatchGold("Mythic", 10_000)
				== 10_000 * IndexRewards.FirstCatch.Mythic.incomeSeconds
	)
end

-- 5d2. Seasonal species (plan 3.2) --------------------------------------------------------

print("\n== Seasonal rotation ==")
do
	local DAY = 86_400
	local rotations = Seasons.List
	check("at least one seasonal species is configured", #rotations > 0)
	local rotationsOk, residentOk = true, true
	for _, rotation in rotations do
		local species = Creatures.Get(rotation.speciesId)
		if not species or not Rarities.IsAtLeast(species.rarity, "Rare") then
			rotationsOk = false
		elseif #Creatures.GetPool(species.biome, species.rarity) < 2 then
			residentOk = false
		end
	end
	check("seasonal species exist and are Rare or better", rotationsOk)
	check("every seasonal species shares its tier with a resident species", residentOk)

	-- Walk 8 weeks hour by hour: the schedule must agree with the roll, every species
	-- must be back within Seasons.MaxOffSeconds, and one seasonal is always in.
	local longestOff: { [string]: number } = {}
	local offSince: { [string]: number? } = {}
	local alwaysOne, rollsAgree, statusTrue = true, true, true
	local start = Seasons.Anchor - 3 * DAY
	for step = 0, 8 * 7 * 24 do
		local now = start + step * 3600
		local inCount = 0
		for _, rotation in rotations do
			local id = rotation.speciesId
			local inSeason = Seasons.IsInSeason(id, now)
			local status = Seasons.GetStatus(id, now) :: any
			-- The published change time is exactly when the state flips.
			if
				status.inSeason ~= inSeason
				or Seasons.IsInSeason(id, status.changesAt - 1) ~= inSeason
				or Seasons.IsInSeason(id, status.changesAt) == inSeason
			then
				statusTrue = false
			end
			if inSeason then
				inCount += 1
				local since = offSince[id]
				if since then
					longestOff[id] = math.max(longestOff[id] or 0, now - since)
					offSince[id] = nil
				end
			elseif offSince[id] == nil then
				offSince[id] = now
			end
			local species = Creatures.Get(id) :: any
			local available = Creatures.GetAvailablePool(species.biome, species.rarity, now)
			local listed = false
			for _, other in available do
				if other.id == id then
					listed = true
				end
			end
			if listed ~= inSeason or #available == 0 then
				rollsAgree = false
			end
		end
		if inCount == 0 then
			alwaysOne = false
		end
	end
	local worstOff = 0
	for _, seconds in longestOff do
		worstOff = math.max(worstOff, seconds)
	end
	check("the published countdown matches the moment each species flips", statusTrue)
	check("the roll pool includes a seasonal species exactly when it is in season", rollsAgree)
	check("one seasonal species is in the water at every hour of 8 weeks", alwaysOne)
	check(
		"no seasonal species is out longer than Seasons.MaxOffSeconds",
		worstOff > 0 and worstOff <= Seasons.MaxOffSeconds,
		string.format("(%.1f days)", worstOff / DAY)
	)

	-- RollSpecies never returns an out-of-season species.
	local leaked = 0
	for _, rotation in rotations do
		local species = Creatures.Get(rotation.speciesId) :: any
		local offTime = (Seasons.GetStatus(rotation.speciesId, Seasons.Anchor) :: any).changesAt
		if Seasons.IsInSeason(rotation.speciesId, Seasons.Anchor) == false then
			offTime = Seasons.Anchor
		end
		for _ = 1, 2_000 do
			if Creatures.RollSpecies(rng, species.biome, species.rarity, offTime).id == rotation.speciesId then
				leaked += 1
			end
		end
	end
	check("out-of-season species are never rolled", leaked == 0, tostring(leaked))
	for _, rotation in rotations do
		print(
			string.format(
				"  %-18s %s: %d days in, every %d days; at the anchor: %s",
				rotation.speciesId,
				rotation.season,
				rotation.inSeasonSeconds // DAY,
				rotation.periodSeconds // DAY,
				Seasons.Describe(rotation.speciesId, Seasons.Anchor)
			)
		)
	end
end

-- 5e. Mutation Index (Phase 2.1) ----------------------------------------------------------

print("\n== Mutation Index: tiers, luck cap and Mythic odds ==")
do
	local speciesCount = #Creatures.List
	check(
		`the grid has a cell for every mutation ({speciesCount} x 6 = {speciesCount * 6})`,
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
	check(
		`the full grid pays +24% permanent Luck at any roster size (+{string.format(
			"%.2f",
			MutationIndex.SpeciesLuck * 100
		)}% per species)`,
		near(gridLuck, 0.24, 1e-9) and near(MutationIndex.GridLuck, 0.24, 1e-9),
		tostring(gridLuck)
	)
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
	-- Secrets fill cells and Colossal marks but have no Luck row and no tier-title credit.
	local gridSpecies = MutationIndex.GridSpeciesCount
	check(
		`a full grid fills {MutationIndex.TotalCells} cells, {gridSpecies} Golds (Secrets aside) and {speciesCount} Colossal marks`,
		full.cells == MutationIndex.TotalCells and full.atLeast[3] == gridSpecies and full.colossal == speciesCount
	)
	local secretsOnly: { [string]: any } = {}
	local secretRows = 0
	for _, species in Creatures.List do
		if not Rarities.CountsForCompletion(species.rarity) then
			secretsOnly[species.id] = fullStats[species.id]
			secretRows += 1
		end
	end
	local secretGrid = MutationIndex.Summarize(secretsOnly)
	check(
		`Secret rows earn no grid Luck and no tier-title credit ({secretRows} Secrets)`,
		secretRows > 0
			and secretGrid.luck == 0
			and secretGrid.atLeast[1] == 0
			and gridSpecies == speciesCount - secretRows
			and near(full.luck, MutationIndex.GridLuck, 1e-9)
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
	local bronzeLuck = MutationIndex.LuckForRank(1)
	local silverLuck = MutationIndex.LuckForRank(2)
	check(
		"Bronze + Silver Luck adds up per species",
		near(partial.luck, bronzeLuck + silverLuck, 1e-9)
			and near(silverLuck, MutationIndex.SpeciesLuck / 2, 1e-12)
			and near(MutationIndex.LuckForRank(3), MutationIndex.SpeciesLuck, 1e-12),
		tostring(partial.luck)
	)

	local conditionsOk, hintsOk = true, true
	for _, species in Creatures.List do
		-- Seasonal species get a sixth line (their published schedule) first.
		local lines = MutationIndex.GetConditions(species.id, Seasons.Anchor)
		local expected = if Seasons.IsRotating(species.id) then 6 else 5
		if #lines ~= expected or (expected == 6 and lines[1].label ~= "Season") then
			conditionsOk = false
		end
		for _, cell in MutationIndex.Cells do
			if MutationIndex.GetCellHint(species.id, cell.id) == "" then
				hintsOk = false
			end
		end
	end
	check("every species has a 5-line condition entry (6 with its season)", conditionsOk)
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
				-- Stacking: every mutation on a catch fills its own cell (as IndexService does).
				local mutations = Mutations.RollAll(rng, {
					mutationBonus = 0,
					isNight = rng:NextNumber() < nightShare,
					weather = weather,
					unlocked = if voidUnlocked then { VoidTouched = true } else nil,
				})
				if #mutations == 0 then
					seen.Normal = true
				end
				for _, id in mutations do
					seen[id] = true
				end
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
		local reel, motion = ReelProfiles.Build(species.id, species.rarity, base)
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
		speedByRarity[species.rarity] = speedByRarity[species.rarity] or {}
		table.insert(speedByRarity[species.rarity], reel.fishSpeed)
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
		if ReelMastery.PerfectBonus(combo) < ReelMastery.PerfectBonus(combo - 1) then
			rises = false
		end
		if ReelMastery.PerfectBonus(combo) > maxBonus + 1e-9 then
			capped = false
		end
	end
	check("the combo bonus never falls and is capped", rises and capped)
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
	check("the Perfect stamp sound is an existing Audio event", Audio.Get(ReelMastery.PerfectStamp.Sound) ~= nil)
end

-- 5c. Audio config contracts (reports/Audio direction and sourcing.md) ---------------------
-- Names the controller looks up by string must exist, layers stay one level deep, every
-- weather mood has music, and the playlist gap and duck are in sane ranges.
print("\n== Audio config ==")
do
	local layersOk = true
	local idsOk = true
	for name, def in Audio.Events do
		if def.layer ~= nil then
			local layerDef = Audio.Get(def.layer)
			if layerDef == nil or layerDef.layer ~= nil or def.layer == name then
				layersOk = false
			end
		end
		local ids = { def.soundId }
		for _, id in def.variants or {} do
			table.insert(ids, id)
		end
		for _, id in ids do
			if string.match(id, "^rbxassetid://%d+$") == nil then
				idsOk = false
			end
		end
	end
	check("every sound layer exists and has no layer of its own", layersOk)
	check("every sound id and variant is an rbxassetid", idsOk)

	local bedsOk = Audio.Get(Audio.TimeOfDayBeds.day) ~= nil and Audio.Get(Audio.TimeOfDayBeds.night) ~= nil
	for _, eventName in Audio.ZoneBeds do
		local def = Audio.Get(eventName)
		if def == nil or def.looped ~= true then
			bedsOk = false
		end
	end
	check("every day/night and zone bed is an existing looped event", bedsOk)

	local moodsOk = true
	for _, mood in Audio.Music.weatherMoods do
		local def = Audio.Music.moods[mood]
		if def == nil or #def.tracks == 0 then
			moodsOk = false
		end
	end
	for _, mood: Audio.MusicMood in { "Calm", "Night" } do
		if #Audio.GetMusicMood(mood).tracks == 0 then
			moodsOk = false
		end
	end
	check("every weather and time-of-day mood has at least one track", moodsOk)
	check("Calm rotates at least 3 tracks", #Audio.GetMusicMood("Calm").tracks >= 3)
	check(
		"playlist gap is 0-90 s and gapMin <= gapMax",
		Audio.Music.gapMin >= 0 and Audio.Music.gapMin <= Audio.Music.gapMax and Audio.Music.gapMax <= 90
	)
	check("music duck level is in (0, 1)", Audio.Music.duck.level > 0 and Audio.Music.duck.level < 1)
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
				-- Run 1: the Ember Grotto (Thermal) opens after a Tide Reset, so never here.
				local biome = if rng:NextNumber() < 0.5 then "Freshwater" else "Saltwater"
				local rarity = Creatures.RollRarity(rng, { luck = 1 })
				local species = Creatures.RollSpecies(rng, biome, rarity, Seasons.Anchor + time)
				local ratio, colossal = Creatures.RollWeightRatio(rng, 1)
				local mutations = Mutations.RollAll(rng, { mutationBonus = 0, isNight = false, weather = "Clear" })
				local caught = {
					uid = "sim",
					speciesId = species.id,
					weight = species.baseWeight * ratio,
					mutation = Mutations.Primary(mutations),
					mutations = mutations,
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

-- 6b. Monetization policy (Phase 3.3) --------------------------------------------------------

print("\n== Monetization: catalog policy and odds disclosure ==")
do
	local Monetization = requireNode(shared.Config.Monetization)

	-- Nothing sold for Robux may grant Gold, Luck, rarity or mutation odds.
	for _, item in Monetization.Items do
		local reason = Monetization.AuditItem(item)
		check(`{item.key}: grants only allowed things`, reason == nil, reason)
		-- 0 = not created in Creator Hub yet; otherwise a real (positive, whole) asset id.
		check(
			`{item.key}: id {item.id} is 0 or a Creator Hub id`,
			item.id == 0 or (item.id > 0 and item.id == math.floor(item.id))
		)
		check(
			`{item.key}: subscription id is "" or EXP-...`,
			item.subscriptionId == ""
				or (item.kind == "Subscription" and string.sub(item.subscriptionId, 1, 4) == "EXP-")
		)
		if not item.isRandom and not item.adOnly then
			local g = item.grants
			check(
				`{item.key}: deterministic, no Gold / Luck / odds`,
				g.rodPulls == nil and g.guaranteeEpic == nil and g.offlineDouble == nil
			)
			check(`{item.key}: has a positive fallback price`, item.fallbackRobux > 0)
		end
		if item.kind == "Subscription" then
			check(`{item.key}: subscription price >= 49 Robux`, item.fallbackRobux >= 49)
		end
		if item.adOnly then
			check(
				`{item.key}: ad reward is a non-random developer product`,
				item.kind == "Product" and not item.isRandom
			)
		end
	end
	-- Rod finishes carry no stats: the skin table has only cosmetic fields.
	local cosmeticFields = {
		id = true,
		name = true,
		color = true,
		material = true,
		accent = true,
		clubOnly = true,
		description = true,
	}
	for skinId, skin in Monetization.RodSkins do
		local extra = nil
		for field in skin do
			if not cosmeticFields[field] then
				extra = field
			end
		end
		check(`rod finish {skinId}: cosmetic fields only`, extra == nil, extra)
	end

	-- Rod-finish effects (Config/FinishFx, reports/Robux rod finish effects.md): every effect
	-- belongs to a finish, every Robux finish has one, the tier follows the price, the earned
	-- Pearlescent stays below every paid finish, and the loops stay inside the phone budget and
	-- the photosensitivity rules (no saturated red, nothing faster than 1 Hz).
	local FinishFx = requireNode(shared.Config.FinishFx)
	for skinId in FinishFx.Defs do
		check(`finish effects {skinId}: belongs to a rod finish`, Monetization.RodSkins[skinId] ~= nil)
	end
	local passTiers: { { robux: number, tier: number, id: string } } = {}
	for _, item in Monetization.Items do
		local skinId = item.grants.rodSkin
		if skinId then
			local def = FinishFx.Get(skinId)
			check(`finish effects {skinId}: defined for the Robux finish`, def ~= nil and def.tier >= 1)
			if def and item.kind == "GamePass" then
				table.insert(passTiers, { robux = item.fallbackRobux, tier = def.tier, id = skinId })
			end
		end
	end
	table.sort(passTiers, function(a, b)
		return a.robux < b.robux
	end)
	local ladderOk = #passTiers >= 2
	for index = 2, #passTiers do
		ladderOk = ladderOk and passTiers[index].tier > passTiers[index - 1].tier
	end
	check("finish passes: each price step adds a tier (99 < 149 < 199)", ladderOk)
	local pearl = FinishFx.Get("Pearlescent")
	check(
		"Pearlescent (earned) stays below every paid finish: tier 0, no player effect, no light",
		pearl ~= nil
			and pearl.tier == 0
			and pearl.ground == nil
			and pearl.body == nil
			and pearl.crown == nil
			and pearl.curtains == nil
			and pearl.light == nil
	)
	for skinId, def in FinishFx.Defs do
		local rate = FinishFx.ParticleRate(def)
		check(
			`finish effects {skinId}: {rate} particles/s per player (<= {FinishFx.MaxRatePerPlayer})`,
			rate <= FinishFx.MaxRatePerPlayer
		)
		local worstRed, fastest = 0, 0
		local function colorsOf(list: { Color3 }?)
			for _, color in list or {} do
				local total = color.R + color.G + color.B
				if total > 0 then
					worstRed = math.max(worstRed, color.R / total)
				end
			end
		end
		for _, emitter in { def.rodShaft, def.rodTip, def.ground, def.body } do
			if emitter then
				colorsOf(emitter.colors)
				check(`finish effects {skinId}: emitter rate under the 100/s mobile cap`, emitter.rate <= 100)
			end
		end
		colorsOf(if def.ribbon then def.ribbon.colors else nil)
		colorsOf(if def.curtains then def.curtains.colors else nil)
		if def.crown then
			fastest = math.max(fastest, def.crown.bobHz, def.crown.spinSpeed / (2 * math.pi))
		end
		if def.light then
			fastest = math.max(fastest, def.light.pulseHz)
		end
		check(
			string.format("finish effects %s: no saturated red (worst R share %.2f < 0.8)", skinId, worstRed),
			worstRed < 0.8
		)
		check(string.format("finish effects %s: loops at <= 1 Hz (%.2f)", skinId, fastest), fastest <= 1)
	end
	-- Club daily bait: everyday Common bait with no luck, rarity or mutation effect.
	for baitId, amount in Monetization.Club.DailyBait do
		local def = Baits.Get(baitId)
		check(`Club bait {baitId} exists`, def ~= nil)
		if def then
			check(
				`Club bait {baitId} is a starter Common bait (no luck/odds effect)`,
				def.rarity == "Common" and Baits.Starter[baitId] ~= nil,
				`rarity {def.rarity}`
			)
		end
		check(`Club bait {baitId}: small daily amount`, amount > 0 and amount <= 20, tostring(amount))
	end
	check("paid random items ship disabled (SellRandomItems = false)", Monetization.SellRandomItems == false)

	-- Odds disclosure: every outcome listed, chances sum to 100%, and they match the roll.
	local function sum(list: { any }): number
		local total = 0
		for _, entry in list do
			total += entry.pct
		end
		return total
	end
	local pityCases = {
		{ "none", Rods.NewPity(), false },
		{ "20 pulls", { epic = 20, legendary = 20, mythic = 20 }, false },
		{ "Epic due", Rods.PityDueAt("Epic"), false },
		{ "Legendary due", Rods.PityDueAt("Legendary"), false },
		{ "Mythic due", Rods.PityDueAt("Mythic"), false },
		{ "guaranteed", Rods.NewPity(), true },
		{ "Robux", { epic = Rods.Gacha.PityThreshold - 1 }, false },
	}
	for _, case in pityCases do
		local odds = Rods.GetPullOdds(case[2], case[3])
		local floorOk = true
		local due = Rods.DuePity(case[2])
		for _, entry in odds do
			floorOk = floorOk and (due == nil or Rarities.IsAtLeast(entry.rarity, due))
		end
		check(
			`shrine odds sum to 100% and respect the due floor ({case[1]})`,
			near(sum(odds), 100, 1e-9) and floorOk,
			tostring(sum(odds))
		)
	end
	check("crate odds sum to 100%", near(sum(Baits.GetCrateOdds()), 100, 1e-9), tostring(sum(Baits.GetCrateOdds())))
	local allRods = 0
	for _ in Rods.Defs do
		allRods += 1
	end
	check(
		"shrine odds list every rod",
		#Rods.GetPullOdds(Rods.NewPity(), false) == allRods,
		tostring(#Rods.GetPullOdds(Rods.NewPity(), false))
	)

	-- Monte Carlo: the disclosed per-rod odds match RollPull (unforced, at pity 0).
	local pulls = 400_000
	local counts: { [string]: number } = {}
	for _ = 1, pulls do
		local rodId = Rods.RollPull(rng, Rods.NewPity())
		counts[rodId] = (counts[rodId] or 0) + 1
	end
	local worst = 0
	for _, entry in Rods.GetPullOdds(Rods.NewPity(), false) do
		local observed = (counts[entry.rodId] or 0) / pulls * 100
		worst = math.max(worst, math.abs(observed - entry.pct))
	end
	check("disclosed shrine odds match RollPull (max error < 0.25 pp)", worst < 0.25, string.format("%.3f", worst))

	-- Consolidated rates (pity included): the disclosed figure is a lower bound ("at least"), since
	-- a lower tier's pity pull can also land a higher tier; it must stay within 25% of a long run.
	local pity = Rods.NewPity()
	local hits: { [string]: number } = {}
	local runs = 600_000
	for _ = 1, runs do
		local rodId, newPity = Rods.RollPull(rng, pity)
		pity = newPity
		for _, tier in Rods.PityTiers do
			if Rarities.IsAtLeast(Rods.Defs[rodId].rarity, tier.rarity) then
				hits[tier.rarity] = (hits[tier.rarity] or 0) + 1
			end
		end
	end
	for _, tier in Rods.PityTiers do
		local observedRate = (hits[tier.rarity] or 0) / runs
		local disclosed = Rods.ConsolidatedRate(tier.rarity)
		print(
			string.format(
				"  %s+ per pull: %.3f%% before pity, disclosed at least %.3f%% (observed %.3f%%)",
				tier.rarity,
				Rods.ChanceAtLeast(tier.rarity) * 100,
				disclosed * 100,
				observedRate * 100
			)
		)
		check(
			`disclosed long-run {tier.rarity}+ rate is a true lower bound within 25%`,
			observedRate >= disclosed * 0.98 and observedRate <= disclosed * 1.25,
			string.format("%.5f vs %.5f", observedRate, disclosed)
		)
	end
end

-- 6b. Catch odds disclosure (HUD plan step 4) -----------------------------------------------
-- GetCatchOdds and Cast both build their context with FishingService.BuildRollContext, which
-- resolves the server state into Creatures.RollFactors and composes them here. These
-- contexts are built the same way, from the same configs, and the disclosed figures must
-- equal Creatures.GetRarityOdds (what RollRarity draws from) and sum to 100.
print("\n== Catch odds disclosure (GetCatchOdds) ==")
do
	local EPSILON = 1e-9
	local cases = {
		{
			name = "starter rod + Earthworm, Clear, Freshwater",
			rodId = Rods.Starter,
			stars = 1,
			baitId = "Earthworm" :: string?,
			weather = "Clear",
			biome = "Freshwater",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
		{
			name = "Tidebreaker ★3 + Glowing Firefly, Storm, aura + Index + friends + 2x event",
			rodId = "TidebreakerRod",
			stars = 3,
			baitId = "GlowingFirefly" :: string?,
			weather = "Storm",
			biome = "Freshwater",
			pond = { luck = 0.15, rarePlus = 0.1 },
			index = 0.12,
			social = 1.15,
			live = 2,
		},
		{
			name = "Chronos ★5 + Starlight Roe, Storm, Saltwater",
			rodId = "ChronosSovereignRod",
			stars = Rods.Stars.Max,
			baitId = "StarlightRoe" :: string?,
			weather = "Storm",
			biome = "Saltwater",
			pond = { luck = 0, rarePlus = 0 },
			index = 0.5,
			social = 1,
			live = 1,
		},
		{
			name = "starter rod + Mineral Geode, Rain, Thermal",
			rodId = Rods.Starter,
			stars = 1,
			baitId = "MineralGeode" :: string?,
			weather = "Rain",
			biome = "Thermal",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
		{
			name = "bare hook, Clear, Thermal",
			rodId = Rods.Starter,
			stars = 1,
			baitId = nil :: string?,
			weather = "Clear",
			biome = "Thermal",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
		-- The chase baits work in every water, so each water is covered once.
		{
			name = "starter rod + Phoenix Ember, Clear, Freshwater",
			rodId = Rods.Starter,
			stars = 1,
			baitId = "PhoenixEmber" :: string?,
			weather = "Clear",
			biome = "Freshwater",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
		{
			name = "Chronos ★5 + Phoenix Ember, Storm, aura + Index + friends + 5x event, Thermal",
			rodId = "ChronosSovereignRod",
			stars = Rods.Stars.Max,
			baitId = "PhoenixEmber" :: string?,
			weather = "Storm",
			biome = "Thermal",
			pond = { luck = 0.15, rarePlus = 0.1 },
			index = 0.5,
			social = 1.495,
			live = 5,
		},
		{
			name = "Tidebreaker ★3 + Amethyst Lure, Rain, Saltwater",
			rodId = "TidebreakerRod",
			stars = 3,
			baitId = "AmethystLure" :: string?,
			weather = "Rain",
			biome = "Saltwater",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
		{
			name = "starter rod + Starlight Roe, Clear, Thermal",
			rodId = Rods.Starter,
			stars = 1,
			baitId = "StarlightRoe" :: string?,
			weather = "Clear",
			biome = "Thermal",
			pond = { luck = 0, rarePlus = 0 },
			index = 0,
			social = 1,
			live = 1,
		},
	}
	for _, case in cases do
		local bait = if case.baitId then Baits.Get(case.baitId) else nil
		local rodStats = Rods.GetStats(case.rodId, case.stars)
		local weatherBonus = Weather.Get(case.weather).rarePlusBonus
		local factors = {
			rodLuck = rodStats.luck,
			pondLuckBonus = case.pond.luck,
			indexLuckBonus = case.index,
			baitLuck = if bait then bait.luck else Baits.NoBaitLuck,
			rarityMultipliers = if bait then bait.rarityMultipliers else nil,
			minRarity = if bait then bait.minRarity else nil,
			floorTilt = if bait then bait.floorTilt else nil,
			socialLuck = case.social,
			liveLuck = case.live,
			pondRarePlusBonus = case.pond.rarePlus,
			weatherRarePlusBonus = weatherBonus,
		}
		local ctx = Creatures.ComposeRollContext(factors)
		-- The cast's pre-extraction inline formula, so the refactor is provably identical.
		local inlineLuck = rodStats.luck
			* (1 + case.pond.luck + case.index)
			* (if bait then bait.luck else Baits.NoBaitLuck)
			* case.social
			* case.live
		local identical = ctx.luck == inlineLuck
			and ctx.rarePlusBonus == case.pond.rarePlus + weatherBonus
			and ctx.rarityMultipliers == (if bait then bait.rarityMultipliers else nil)

		local report = Creatures.GetCatchOddsReport(ctx, case.biome, Seasons.Anchor)
		local truth = Creatures.GetRarityOdds(ctx)
		local base = Creatures.GetRarityOdds({ luck = 1 })
		local equal, sum, baseSum, speciesOk = true, 0, 0, true
		local parts = {}
		for _, rarity in Rarities.Order do
			equal = equal
				and report.odds[rarity] == truth[rarity] * 100
				and report.baseOdds[rarity] == base[rarity] * 100
			sum += report.odds[rarity]
			baseSum += report.baseOdds[rarity]
			local entries = report.species[rarity]
			speciesOk = speciesOk and #entries > 0
			local tierSum = 0
			for _, entry in entries do
				local species = if entry.id then Creatures.Get(entry.id) else nil
				speciesOk = speciesOk
					and entry.known
					and species ~= nil
					and species.biome == case.biome
					and species.rarity == rarity
					and Seasons.IsInSeason(species.id, Seasons.Anchor)
				tierSum += entry.pct
			end
			-- No player Index: the uniform split, summing to the tier's odds.
			speciesOk = speciesOk and near(tierSum, report.odds[rarity], EPSILON)
			table.insert(parts, string.format("%s %.4f%%", rarity, report.odds[rarity]))
		end
		print(`  {case.name}: ` .. table.concat(parts, " | "))
		check(`{case.name}: context matches the cast's inline formula`, identical)
		check(`{case.name}: odds and base odds equal Creatures.GetRarityOdds`, equal)
		check(
			`{case.name}: odds and base odds sum to 100`,
			near(sum, 100, EPSILON) and near(baseSum, 100, EPSILON),
			string.format("(%.12f / %.12f)", sum, baseSum)
		)
		check(`{case.name}: every tier lists its in-season {case.biome} species`, speciesOk)
	end

	-- The roll itself draws from the disclosed table (Monte Carlo on the boosted case).
	local stormCase = cases[2]
	local stormBait = Baits.Get(stormCase.baitId :: string)
	local stormCtx = Creatures.ComposeRollContext({
		rodLuck = Rods.GetStats(stormCase.rodId, stormCase.stars).luck,
		pondLuckBonus = stormCase.pond.luck,
		indexLuckBonus = stormCase.index,
		baitLuck = stormBait.luck,
		rarityMultipliers = stormBait.rarityMultipliers,
		socialLuck = stormCase.social,
		liveLuck = stormCase.live,
		pondRarePlusBonus = stormCase.pond.rarePlus,
		weatherRarePlusBonus = Weather.Get(stormCase.weather).rarePlusBonus,
	})
	local disclosed = Creatures.GetCatchOddsReport(stormCtx, stormCase.biome, Seasons.Anchor).odds
	local counts: { [string]: number } = {}
	local rolls = 300_000
	-- Fixed seed: RandomShim draws from math.random, which Lune seeds per run, so this
	-- ~3-sigma tolerance failed about one run in a few hundred by chance (0.252 on
	-- 2026-12-17 with nothing in the odds changed). Seeded, it tests the table, not luck.
	math.randomseed(20261217)
	for _ = 1, rolls do
		local rarity = Creatures.RollRarity(rng, stormCtx)
		counts[rarity] = (counts[rarity] or 0) + 1
	end
	local worst = 0
	for _, rarity in Rarities.Order do
		worst = math.max(worst, math.abs((counts[rarity] or 0) / rolls * 100 - disclosed[rarity]))
	end
	check("disclosed catch odds match RollRarity (max error < 0.25 pp)", worst < 0.25, string.format("%.3f", worst))

	-- Discovery weighting (Creatures.Discovery): within a tier, a species the player has not
	-- caught counts UndiscoveredWeight times one already caught; tier odds are untouched. The
	-- sheet must disclose exactly the split RollSpecies uses and keep uncaught names hidden.
	do
		local weight = Creatures.Discovery.UndiscoveredWeight
		local biome = "Saltwater"
		local mythics = Creatures.GetAvailablePool(biome, "Mythic", Seasons.Anchor)
		local discovered: { [string]: boolean } = { [mythics[1].id] = true }
		local report = Creatures.GetCatchOddsReport(stormCtx, biome, Seasons.Anchor, discovered)
		local splitOk, hiddenOk = true, true
		for _, rarity in Rarities.Order do
			local pool = Creatures.GetAvailablePool(biome, rarity, Seasons.Anchor)
			local total = 0
			for _, def in pool do
				total += if discovered[def.id] then 1 else weight
			end
			local sum = 0
			for index, entry in report.species[rarity] do
				local def = pool[index]
				local expected = report.odds[rarity] * (if discovered[def.id] then 1 else weight) / total
				splitOk = splitOk and near(entry.pct, expected, EPSILON)
				hiddenOk = hiddenOk
					and entry.known == (discovered[def.id] == true)
					and (entry.id == nil) == not entry.known
				sum += entry.pct
			end
			splitOk = splitOk and near(sum, report.odds[rarity], EPSILON)
		end
		check(
			`discovery: uncaught species weigh x{weight} in the disclosed split, tiers still sum to their odds`,
			splitOk
		)
		check("discovery: the odds sheet names only caught species", hiddenOk)
		-- The pick draws from that split (Monte Carlo on the Mythic tier, seeded).
		math.randomseed(20261218)
		local picks, draws = 0, 200_000
		for _ = 1, draws do
			if Creatures.RollSpecies(rng, biome, "Mythic", Seasons.Anchor, discovered).id == mythics[1].id then
				picks += 1
			end
		end
		local caughtShare = 1 / (1 + weight * (#mythics - 1))
		check(
			"discovery: RollSpecies picks a caught Mythic at its disclosed share (max error < 0.5 pp)",
			math.abs(picks / draws - caughtShare) < 0.005,
			string.format("%.4f vs %.4f", picks / draws, caughtShare)
		)
		-- A full Index (or no Index at all) is the plain uniform pick.
		local all: { [string]: boolean } = {}
		for _, def in mythics do
			all[def.id] = true
		end
		local uniform = true
		for _, entry in Creatures.GetCatchOddsReport(stormCtx, biome, Seasons.Anchor, all).species.Mythic do
			uniform = uniform and near(entry.pct, report.odds.Mythic / #mythics, EPSILON)
		end
		check("discovery: a completed tier is an equal split again", uniform)
	end

	-- No tier is ever empty across a full season cycle, so RollSpecies never steps a tier
	-- down and the tier odds are the catch odds in every water.
	local emptyAt: string? = nil
	for hour = 0, 14 * 24, 6 do
		local now = Seasons.Anchor + hour * 3600
		for _, biome in Biomes.Order do
			for _, rarity in Rarities.Order do
				if #Creatures.GetAvailablePool(biome, rarity, now) == 0 then
					emptyAt = emptyAt or `{biome} {rarity} at +{hour} h`
				end
			end
		end
	end
	check("every water has an in-season species at every tier for 14 days", emptyAt == nil, emptyAt)

	-- D2: item prose states multipliers, never "odds" (percentages live only in the pop-up).
	local proseWithOdds: string? = nil
	for id, def in Baits.Defs do
		if string.find(string.lower(def.description), "odds", 1, true) then
			proseWithOdds = proseWithOdds or id
		end
	end
	for id, def in Rods.Defs do
		if string.find(string.lower(def.description), "odds", 1, true) then
			proseWithOdds = proseWithOdds or id
		end
	end
	check('bait and rod descriptions never say "odds" (D2)', proseWithOdds == nil, proseWithOdds)
end

-- 6c. Chase baits: Amethyst Lure, Phoenix Ember, Starlight Roe --------------------------------
-- A rarity floor zeroes the tiers below it (Creatures.GetRarityWeights); a capped luck tilt puts
-- the rod back in the roll; their supply is the Bait Crate and rewards only.
-- reports/Epic and Legend bait design.md has the measurements these checks encode.
print("\n== Chase baits (rarity floor, tilt, supply) ==")
do
	local Monetization = requireNode(shared.Config.Monetization)
	local EPSILON = 1e-9
	-- Per-player ceilings, units per hour of crate supply. Re-swept on 2026-12-18 (audit P1-1) with
	-- the guided player, who already opens the crate at its real price and stock: extra free supply
	-- on top (`longhorizon.luau --amethyst N / --phoenix N / --roe N`, 80 runs, seed 1) kept slot 8
	-- >= 2 h and the Mythic rod >= 8 h at +20 Amethyst, +4 Phoenix or +1 Roe an hour each alone
	-- (slot 8 2.00-2.16 h: thin). The ceiling is the full-stock crate rate (7.8 / 1.25 / 0.31) plus
	-- half of that tested extra. Was 20 / 4 / 1, swept on the old no-bait player.
	local SUPPLY_CEILING: { [string]: number } = { AmethystLure = 18, PhoenixEmber = 3.25, StarlightRoe = 0.8 }
	local chase = { "AmethystLure", "PhoenixEmber", "StarlightRoe" }
	local LUCKS = { 1, 1.2, 1.5, 2, 3, 4, 5, 20, 86.3 }

	local function odds(baitId: string, luck: number, tilted: boolean?): { [string]: number }
		local def = Baits.Defs[baitId]
		return Creatures.GetRarityOdds({
			luck = luck * def.luck,
			rarityMultipliers = def.rarityMultipliers,
			minRarity = def.minRarity,
			floorTilt = if tilted == false then nil else def.floorTilt,
		})
	end

	-- Registry
	local registryOk = true
	for _, id in Baits.DisplayOrder do
		registryOk = registryOk and Baits.Defs[id] ~= nil
	end
	local count = 0
	for _ in Baits.Defs do
		count += 1
	end
	check(
		"every Baits.DisplayOrder id is defined, and every def is listed",
		registryOk and count == #Baits.DisplayOrder
	)
	local fieldsOk = true
	for _, def in Baits.Defs do
		fieldsOk = fieldsOk and (def.floorTilt == nil or def.minRarity ~= nil)
		fieldsOk = fieldsOk and (def.weightPowerMult == nil or def.weightPowerMult >= 1)
		fieldsOk = fieldsOk and (def.floorTilt == nil or def.floorTilt >= 0)
	end
	check("floorTilt needs a minRarity; weightPowerMult is at least 1", fieldsOk)

	-- The two bait rules (2026-12-18): tier perks never fall as rarity rises and every bait carries
	-- at least its tier's; Rare-or-better bait has its floor one tier below its own rarity.
	local perksRise, perksApplied, floorRule = true, true, true
	-- Baits stop at Mythic (no Secret bait), so the ladder walks the tiers that have perks.
	local baitTiers = Rarities.Get("Mythic").order
	for index = 2, baitTiers do
		local lower = Baits.TierPerks[Rarities.Order[index - 1]]
		local upper = Baits.TierPerks[Rarities.Order[index]]
		perksRise = perksRise
			and upper.mutationBonus > lower.mutationBonus
			and upper.weightPowerMult > lower.weightPowerMult
			and upper.fishSlow > lower.fishSlow
	end
	for _, def in Baits.Defs do
		local perk = Baits.TierPerks[def.rarity]
		perksApplied = perksApplied
			and (def.mutationBonus or 0) >= perk.mutationBonus
			and (def.weightPowerMult or 1) >= perk.weightPowerMult
			and (def.fishSlow or 0) >= perk.fishSlow
		local order = Rarities.Get(def.rarity).order
		if order >= Rarities.Get("Rare").order then
			floorRule = floorRule and def.minRarity == Rarities.Order[order - 1] and (def.floorTilt or 0) > 0
		else
			floorRule = floorRule and def.minRarity == nil
		end
	end
	check("every tier perk (mutation, weight, slower fish) grows with bait rarity", perksRise)
	check("every bait carries at least its tier's perks", perksApplied)
	check("floor rule: Rare+ bait never hooks more than one tier below its rarity (and tilts)", floorRule)
	check(
		"fish slow-down stays a help, not a free catch (Mythic tier at most 25%)",
		Baits.TierPerks.Mythic.fishSlow <= 0.25
	)
	local amethystLow = odds("AmethystLure", 1)
	check(
		"Amethyst Lure can no longer hook a Common or Uncommon (owner report)",
		amethystLow.Common == 0 and amethystLow.Uncommon == 0
	)

	-- All three work in every water, are never sold at the counter or in the crate, and are
	-- never the Club's daily bait.
	local shapeOk, crateOk = true, true
	for _, id in chase do
		local def = Baits.Defs[id]
		shapeOk = shapeOk and def.biome == nil and def.price == nil and Baits.IsChaseBait(def)
		local inCrate = false
		for _, entry in Baits.Crate.Entries do
			inCrate = inCrate or entry.baitId == id
		end
		crateOk = crateOk and not inCrate -- false as soon as one chase bait is in the crate
		shapeOk = shapeOk and Monetization.Club.DailyBait[id] == nil
		for _, biome in Biomes.Order do
			shapeOk = shapeOk and Baits.IsCompatible(id, biome)
		end
	end
	check("chase baits work in every water, have no counter price and are not Club baits", shapeOk)
	check("the chase baits are in the Bait Crate (their supply since 2026-12-18)", not crateOk)
	local crateThermalFree = true
	for _, entry in Baits.Crate.Entries do
		crateThermalFree = crateThermalFree and Baits.Defs[entry.baitId].biome ~= "Thermal"
	end
	check("the Bait Crate holds no Thermal bait (the Ember Grotto opens at Tide 1)", crateThermalFree)
	check(
		"no chase bait is refunded after a lost fish (the bite reveals the rarity)",
		not Rarities.RefundsLostFishBait(Baits.Defs.AmethystLure.rarity)
			and not Rarities.RefundsLostFishBait(Baits.Defs.PhoenixEmber.rarity)
			and not Rarities.RefundsLostFishBait(Baits.Defs.StarlightRoe.rarity)
	)

	-- Floors: tiers below the floor are exactly 0, the rest are positive and sum to 1.
	local floorOk, sumOk = true, true
	for _, id in chase do
		local def = Baits.Defs[id]
		if def.minRarity then
			local floorOrder = Rarities.Get(def.minRarity).order
			for _, luck in LUCKS do
				local o = odds(id, luck)
				local sum = 0
				for _, rarity in Rarities.Order do
					local order = Rarities.Get(rarity).order
					floorOk = floorOk
						and ((order < floorOrder and o[rarity] == 0) or (order >= floorOrder and o[rarity] > 0))
					sum += o[rarity]
				end
				sumOk = sumOk and near(sum, 1, EPSILON)
			end
		end
	end
	check("a floor bait gives tiers below its floor exactly 0 and the rest > 0", floorOk)
	check("floor bait odds sum to 1 at every luck", sumOk)

	-- The roll itself never draws below the floor (Monte Carlo on the most boosted stack).
	local belowFloor = 0
	local floored = {}
	for _, id in Baits.DisplayOrder do
		if Baits.Defs[id].minRarity then
			table.insert(floored, id)
		end
	end
	for _, id in floored do
		local def = Baits.Defs[id]
		local ctx = Creatures.ComposeRollContext({
			rodLuck = Rods.GetStats("ChronosSovereignRod", Rods.Stars.Max).luck,
			pondLuckBonus = 0.15,
			indexLuckBonus = 0.5,
			baitLuck = def.luck,
			rarityMultipliers = def.rarityMultipliers,
			minRarity = def.minRarity,
			floorTilt = def.floorTilt,
			socialLuck = 1.495,
			liveLuck = 5,
			pondRarePlusBonus = 0.1,
			weatherRarePlusBonus = Weather.Get("Storm").rarePlusBonus,
		})
		for _ = 1, 100_000 do
			local rarity = Creatures.RollRarity(rng, ctx)
			if Rarities.Get(rarity).order < Rarities.Get(def.minRarity).order then
				belowFloor += 1
			end
		end
	end
	check(
		`RollRarity never draws a tier below a bait's floor ({#floored} floor baits x 100k rolls)`,
		belowFloor == 0,
		tostring(belowFloor)
	)

	-- Tilt: without it the rod cancels out of a floor entirely (the reason it exists); with it
	-- the top tiers grow with luck, never by more than TiltCap between adjacent tiers, and the
	-- split stops moving once the cap is reached.
	local cancels, grows, capped, flatAboveCap = true, true, true, true
	for _, id in { "PhoenixEmber", "StarlightRoe" } do
		local def = Baits.Defs[id]
		local floorOrder = Rarities.Get(def.minRarity).order
		local flat = odds(id, 1, false)
		local previousTop = -1
		local capTop = nil
		for _, luck in LUCKS do
			local bare = odds(id, luck, false)
			for _, rarity in Rarities.Order do
				cancels = cancels and near(bare[rarity], flat[rarity], 1e-9)
			end
			local tilted = odds(id, luck)
			local top = tilted.Mythic
			grows = grows and top >= previousTop - EPSILON
			previousTop = top
			-- adjacent upper tiers: the ratio vs the untilted ratio is within [1, TiltCap]
			for index = floorOrder, #Rarities.Order - 1 do
				local lower, upper = Rarities.Order[index], Rarities.Order[index + 1]
				local ratio = (tilted[upper] / tilted[lower]) / (bare[upper] / bare[lower])
				capped = capped and ratio >= 1 - EPSILON and ratio <= Creatures.Floor.TiltCap + EPSILON
			end
			if luck >= Creatures.Floor.TiltCap ^ (1 / def.floorTilt) then
				capTop = capTop or top
				flatAboveCap = flatAboveCap and near(top, capTop, EPSILON)
			end
		end
	end
	check("without the tilt a floor bait's odds are identical on every rod (why the tilt exists)", cancels)
	check("with the tilt the top tier's share never falls as luck rises", grows)
	check("the tilt lifts adjacent upper tiers by between x1 and Floor.TiltCap", capped)
	check("past the tilt cap (luck 4 for a 0.5 tilt) the split stops moving", flatAboveCap)

	-- The ladder: none of the three is strictly better than another. Amethyst tops Rare, Phoenix
	-- tops Epic, Roe tops Legendary and Mythic, at every luck.
	local ladderOk = true
	for _, luck in LUCKS do
		local amethyst, phoenix, roe =
			odds("AmethystLure", luck), odds("PhoenixEmber", luck), odds("StarlightRoe", luck)
		ladderOk = ladderOk
			and amethyst.Rare > phoenix.Rare
			and amethyst.Rare > roe.Rare
			-- Past Luck 20 (a stacked live event at best) Amethyst's Rare share is so small that its
			-- untilted Epic share passes Phoenix's; Phoenix still tops Legendary + Mythic there.
			and (luck > 20 or phoenix.Epic > amethyst.Epic)
			and phoenix.Legendary + phoenix.Mythic > amethyst.Legendary + amethyst.Mythic
			and phoenix.Epic > roe.Epic
			and roe.Legendary > phoenix.Legendary
			and roe.Legendary > amethyst.Legendary
			and roe.Mythic > phoenix.Mythic
			and phoenix.Mythic > amethyst.Mythic
	end
	check("Amethyst tops Rare, Phoenix tops Epic (to Luck 20) and Legendary+, Roe tops Legendary and Mythic", ladderOk)
	local amethyst1 = odds("AmethystLure", 1)
	check(
		"Amethyst Lure (starter rod): high Rare / Epic / Legendary-and-higher chance",
		amethyst1.Rare > 0.3 and amethyst1.Rare + amethyst1.Epic + amethyst1.Legendary + amethyst1.Mythic > 0.55
	)
	local roe1 = odds("StarlightRoe", 1)
	check(
		"Roe: Legendary floor, and a Mythic share well above Glowing Firefly's on the starter rod",
		roe1.Mythic > 0.1 and roe1.Legendary > roe1.Mythic
	)

	-- Supply: the Bait Crate's stock. Crates per hour per player x the consolidated Epic+ rate (pity
	-- included) x each chase bait's share of the chase weights (the pity crate keeps the same shares).
	local cratesPerHour = Baits.Crate.StockPerRotation * 3600 / Baits.Merchant.RotationSeconds
	local chaseWeight = 0
	for _, entry in Baits.Crate.Entries do
		if Baits.IsChaseBait(Baits.Defs[entry.baitId]) then
			chaseWeight += entry.weight
		end
	end
	local unitsPerHour: { [string]: number } = {}
	for _, entry in Baits.Crate.Entries do
		if Baits.IsChaseBait(Baits.Defs[entry.baitId]) then
			unitsPerHour[entry.baitId] = (unitsPerHour[entry.baitId] or 0)
				+ cratesPerHour * Baits.ConsolidatedCrateChaseRate() * entry.weight / chaseWeight * entry.amount
		end
	end
	local supplyOk = true
	local parts = {}
	for _, id in chase do
		local perHour = unitsPerHour[id] or 0
		supplyOk = supplyOk and perHour > 0 and perHour <= SUPPLY_CEILING[id]
		table.insert(parts, string.format("%s %.2f/h", id, perHour))
	end
	check("Bait Crate supply per player stays under the sweep's ceilings", supplyOk, table.concat(parts, ", "))
	check(
		"the Bait Crate has a per-rotation stock and a pity",
		Baits.Crate.StockPerRotation >= 1
			and Baits.Crate.PityThreshold >= 2
			and Baits.Crate.MultiCount <= Baits.Crate.StockPerRotation
	)

	-- Crate pity: the disclosure matches the roll, and the long-run rate matches the formula.
	local crateWorst, crateFloorOk = 0, true
	for _, entry in Baits.GetCrateOdds(Baits.Crate.PityThreshold - 1) do
		crateFloorOk = crateFloorOk and Baits.IsChaseBait(Baits.Defs[entry.baitId])
	end
	local counts: { [string]: number } = {}
	local CRATES = 300_000
	for _ = 1, CRATES do
		local entry = Baits.RollCrate(rng, 0)
		counts[entry.baitId] = (counts[entry.baitId] or 0) + 1
	end
	for _, entry in Baits.GetCrateOdds(0) do
		crateWorst = math.max(crateWorst, math.abs((counts[entry.baitId] or 0) / CRATES * 100 - entry.pct))
	end
	local cratePity, chaseHits = 0, 0
	for _ = 1, CRATES do
		local entry, newPity = Baits.RollCrate(rng, cratePity)
		cratePity = newPity
		if Baits.IsChaseBait(Baits.Defs[entry.baitId]) then
			chaseHits += 1
		end
	end
	print(
		string.format(
			"  crate chase bait: %.2f%% before pity, consolidated %.2f%% (observed %.2f%%)",
			Baits.CrateChaseChance() * 100,
			Baits.ConsolidatedCrateChaseRate() * 100,
			chaseHits / CRATES * 100
		)
	)
	check("the pity crate holds only Epic-or-better bait", crateFloorOk)
	check(
		"disclosed crate odds match RollCrate (max error < 0.25 pp)",
		crateWorst < 0.25,
		string.format("%.3f", crateWorst)
	)
	check(
		"consolidated crate chase rate matches simulation",
		near(chaseHits / CRATES, Baits.ConsolidatedCrateChaseRate(), 0.003)
	)
	local rewardsOk = true
	for _, list in { Quests.Guide, Quests.Daily } do
		for _, def in list do
			if def.rewardBait then
				local floor = Baits.Defs[def.rewardBait.id].minRarity
				rewardsOk = rewardsOk and (floor == nil or not Rarities.IsAtLeast(floor, "Epic"))
			end
		end
	end
	check(
		"no quest hands out an Epic-floor bait or better (a Roe at minute 4 pulled slot 6 from 19 to 11 min)",
		rewardsOk
	)
end

-- 6d. Every bait's weight and mutation effects ------------------------------------------------
-- Rarity is covered above. This runs each bait through the same functions the cast calls
-- (Creatures.RollWeightRatio with weightPowerMult / minWeightRatio, and Mutations.GetChance with
-- the rod x bait merge from Mutations.MergeAffinity / MergeUnlocks) and checks the effect is there
-- exactly where the config says, and nowhere else.
print("\n== Bait effects on weight and mutations (every bait) ==")
do
	local starterDef = Rods.Defs[Rods.Starter]
	local starter = Rods.GetStats(Rods.Starter, 1)
	local ROLLS = 200_000
	local SEED = 20261212

	-- Same random stream for every call, so a bait that only raises the weight power or the floor
	-- can never come out lighter than the bare hook by luck of the draw.
	local function weightStats(power: number, minRatio: number?): (number, number)
		math.randomseed(SEED)
		local sum, low = 0, math.huge
		for _ = 1, ROLLS do
			local ratio = Creatures.RollWeightRatio(rng, power, minRatio)
			sum += ratio
			low = math.min(low, ratio)
		end
		return sum / ROLLS, low
	end

	local function mutationChance(id: string, rodDef: any, bait: any, weather: string, night: boolean): number
		local ctx: Mutations.RollContext = {
			-- The cast's own merge: rod x bait tier bonus (Mutations.CombineBonus), no live event.
			mutationBonus = Mutations.CombineBonus(
				(Rods.GetStats(rodDef.id, 1)).mutationBonus,
				if bait then bait.mutationBonus or 0 else 0,
				1
			),
			isNight = night,
			weather = weather :: any,
			affinity = Mutations.MergeAffinity(rodDef.mutationAffinity, if bait then bait.mutationAffinity else nil),
			unlocked = Mutations.MergeUnlocks(rodDef.unlocksMutations, if bait then bait.unlocksMutations else nil),
		}
		return Mutations.GetChance(id :: any, ctx)
	end

	local bareMean, bareLow = weightStats(starter.weight, nil)
	print(string.format("  bare hook on the starter rod: mean %.2fx, lightest %.2fx", bareMean, bareLow))

	local weightOk, floorOk, noEffectOk, mutationOk, unlockOk, untouchedOk = true, true, true, true, true, true
	for _, baitId in Baits.DisplayOrder do
		local def = Baits.Defs[baitId]
		local power = starter.weight * (def.weightPowerMult or 1)
		local mean, low = weightStats(power, def.minWeightRatio)
		local hasWeight = (def.weightPowerMult or 1) > 1 or def.minWeightRatio ~= nil
		if hasWeight then
			weightOk = weightOk and mean > bareMean + 0.01
			floorOk = floorOk and low >= (def.minWeightRatio or Creatures.Weight.MinRatio) - 1e-9
		else
			noEffectOk = noEffectOk and mean == bareMean and low == bareLow
		end

		local shifts: { string } = {}
		for _, id in Mutations.RollOrder do
			local bare = mutationChance(id, starterDef, nil, "Clear", false)
			-- Night, so the Night-only mutation is open without an unlock and the comparison is fair.
			local bareNight = mutationChance(id, starterDef, nil, "Clear", true)
			local with = mutationChance(id, starterDef, def, "Clear", false)
			local withNight = mutationChance(id, starterDef, def, "Clear", true)
			local factor = if def.mutationAffinity then def.mutationAffinity[id] else nil
			local unlock = if def.unlocksMutations then def.unlocksMutations[id] == true else false
			if factor or unlock then
				if unlock then
					unlockOk = unlockOk and with > bare
				end
				if factor then
					-- Open chance under the bait's own unlocks, multiplied by exactly the affinity.
					local open = with / factor
					local expected = Mutations.Defs[id].baseChance
						* Weather.Get("Clear").mutationMultiplier
						* (1 + starter.mutationBonus)
						* (1 + (def.mutationBonus or 0))
					mutationOk = mutationOk and with > 0 and near(open, expected, 1e-12)
				end
				table.insert(shifts, string.format("%s %.2f%% -> %.2f%%", id, bare * 100, with * 100))
			else
				-- Only the tier's relative bonus moves a mutation the bait does not list.
				local tierFactor = 1 + (def.mutationBonus or 0)
				untouchedOk = untouchedOk
					and near(with, math.min(bare * tierFactor, Mutations.MaxChance), 1e-12)
					and near(withNight, math.min(bareNight * tierFactor, Mutations.MaxChance), 1e-12)
			end
		end

		print(
			string.format(
				"  %-16s %-10s weight: mean %.2fx lightest %.2fx%s | mutations: %s",
				def.name,
				def.biome or "any water",
				mean,
				low,
				if hasWeight then string.format(" (bare %.2fx)", bareMean) else "",
				(if #shifts > 0 then table.concat(shifts, ", ") .. ", " else "")
					.. (if (def.mutationBonus or 0) > 0 then `all x{1 + def.mutationBonus}` else "none")
			)
		)
	end
	check("a bait with a weight power or a minimum rolls heavier than the bare hook", weightOk)
	check("a minimum weight is never undercut", floorOk)
	check("a Common bait (no weight perk) rolls exactly like the bare hook", noEffectOk)
	check("a bait's mutation boost is exactly its affinity x the open chance", mutationOk)
	check("a bait that unlocks a mutation opens it where the rod alone cannot", unlockOk)
	check("a bait moves a mutation it does not list only by its tier's relative bonus", untouchedOk)

	-- Rod and bait stack: multiplied affinities, OR-ed unlocks, and the rod's +% Mutation.
	local roe = Baits.Defs.StarlightRoe
	local geode = Baits.Defs.MineralGeode
	local chronos = Rods.Defs.ChronosSovereignRod
	local harpoon = Rods.Defs.GildedHarpoon
	local voidAlone = mutationChance("VoidTouched", chronos, nil, "Clear", false)
	local voidRoeStarter = mutationChance("VoidTouched", starterDef, roe, "Clear", false)
	local voidRoeChronos = mutationChance("VoidTouched", chronos, roe, "Clear", false)
	local voidRoeStorm = mutationChance("VoidTouched", chronos, roe, "Storm", false)
	print(
		string.format(
			"  Void-Touched: Chronos alone %.2f%% | Roe on the starter rod %.2f%% | Roe on Chronos %.2f%% | Roe on Chronos in a Storm %.2f%%",
			voidAlone * 100,
			voidRoeStarter * 100,
			voidRoeChronos * 100,
			voidRoeStorm * 100
		)
	)
	local roeTier = 1 + (roe.mutationBonus or 0)
	check(
		"Starlight Roe doubles Void-Touched on Chronos (x2, plus its Mythic tier bonus)",
		near(voidRoeChronos, voidAlone * 2 * roeTier, 1e-12)
	)
	check(
		"Void-Touched with Roe: starter 0.5% x2 x tier; Chronos adds its x3 and +60% Mutation",
		near(voidRoeStarter, 0.005 * 2 * roeTier, 1e-12)
			and near(voidRoeChronos, 0.005 * 2 * 3 * (1 + chronos.mutationBonus) * roeTier, 1e-12)
	)
	check("a Storm lifts Roe's Void-Touched chance", voidRoeStorm > voidRoeChronos)
	local goldenRod = mutationChance("Golden", harpoon, nil, "Clear", false)
	local goldenRodGeode = mutationChance("Golden", harpoon, geode, "Clear", false)
	check(
		"rod x bait affinity multiplies (Gilded Harpoon x3 with Mineral Geode x2 = x6 Golden, plus tier)",
		near(goldenRodGeode, goldenRod * 2 * (1 + (geode.mutationBonus or 0)), 1e-12)
			and near(goldenRod, 0.03 * 3 * (1 + harpoon.mutationBonus), 1e-12)
	)

	-- Roe's "higher quality base": heavier on the starter rod, and still heavier on every better rod.
	local roeMean = weightStats(starter.weight * (roe.weightPowerMult or 1), roe.minWeightRatio)
	local chronosStats = Rods.GetStats("ChronosSovereignRod", 1)
	local roeChronosMean = weightStats(chronosStats.weight * (roe.weightPowerMult or 1), roe.minWeightRatio)
	local chronosMean = weightStats(chronosStats.weight, nil)
	check("Roe lifts the starter rod's mean weight by at least 0.4x", roeMean >= bareMean + 0.4)
	check("Roe still rewards a better rod's Weight stat", roeChronosMean > roeMean and roeChronosMean > chronosMean)
	math.randomseed(os.clock() * 1e6) -- the sections below expect a fresh stream
end

-- 7. Social bonuses, co-op storms, referral, notifications (Phase 2.4 / 2.5) -----------------
failures += require("./social").Run()

-- 8. Tide Reset prestige (Phase 3.1) --------------------------------------------------------
failures += require("./prestige").Run()

-- 7. Retention build (research_notes "Reel It In retention build plan", 2026-12-19) ----------
-- Step 0: the shared contracts every feature group builds on. Each group fills only its own
-- section below (7a F1 and 7d F4: Group A; 7b F2: Group B; 7c F3, 7e F5, 7f F6: Group C).
do
	print("\n== 7. Retention build: Step 0 contracts ==")
	for _, name in
		{
			"SaltwaterCatch",
			"SocialAction",
			"ShoalStart",
			"ShoalCatch",
			"ShoalHaul",
			"WeeklyGoal",
			"LogbookPage",
			"ExpeditionStep",
			"SecretPity",
			"ChallengeTideStart",
			"ChallengeTideComplete",
		}
	do
		check(`{name} is a GameEvents name`, GameEvents.NAMES[name] == true)
	end
	local Social = requireNode(shared.Config.Social)
	local actions = Social.Actions
	check("Social.Actions has a rate limit of at least 0.5 s", actions.RateLimitSeconds >= 0.5)
	for _, kind in { "InvitePrompt", "InviteClosed", "FavoriteAsk", "FavoriteResult", "ShareResult" } do
		local results = actions.Kinds[kind]
		check(`Social.Actions accepts {kind}`, results ~= nil and next(results) ~= nil)
	end
	check(
		"FavoriteAsk can answer Yes (FavoriteResult is accepted only after it)",
		actions.Kinds.FavoriteAsk.Yes == true
	)
end

-- 7a. F1 social hooks (Group A) ----------------------------------------------------------------
do
	print("\n== 7a. F1 social hooks ==")
	local Social = requireNode(shared.Config.Social)
	local invite, favorite, share = Social.Invite, Social.Favorite, Social.Share
	-- Launch routes: invites and shared captures carry rii1:visit:<inviterId>.
	local visit = Social.BuildVisitLaunchData(123)
	check("launchData: visit route round-trips the inviter's UserId", Social.ParseVisitUserId(visit) == 123)
	check(
		"launchData: the visit route is not a Travel destination (ParseLaunchData ignores it)",
		Social.ParseLaunchData(visit) == nil
	)
	check(
		"launchData: malformed visit data is ignored",
		Social.ParseVisitUserId("rii1:visit:") == nil
			and Social.ParseVisitUserId("rii1:visit:12a") == nil
			and Social.ParseVisitUserId("rii1:visit:-5") == nil
			and Social.ParseVisitUserId("rii1:visit:0") == nil
			and Social.ParseVisitUserId("other:visit:123") == nil
			and Social.ParseVisitUserId(123) == nil
			and Social.ParseVisitUserId(nil) == nil
	)
	check(
		"launchData over 200 bytes is ignored (Roblox's limit)",
		Social.ParseVisitUserId("rii1:visit:" .. string.rep("1", 200)) == nil
			and Social.ParseLaunchData("rii1:" .. string.rep("x", 200)) == nil
	)
	check(
		"a visit route for the largest UserIds stays far under 200 bytes",
		#Social.BuildVisitLaunchData(9_999_999_999_999) <= 64
	)
	-- Prompts: tap-to-open, asked once, never early, never rewarded.
	check("the invite message promises no reward", not string.find(string.lower(invite.PromptMessage), "reward"))
	check(
		"context cards wait out the bounce window (>= 5 min) and the 1-3 min first-play checks",
		invite.ContextMinSessionSeconds >= 5 * 60
	)
	check(
		"context cards: at most one per 20 min and three a session",
		invite.ContextCooldownSeconds >= 20 * 60 and invite.MaxContextCardsPerSession <= 3
	)
	-- The worst case session: the first card at the bounce window, then one per cooldown.
	local hourCards = math.min(
		invite.MaxContextCardsPerSession,
		1 + math.floor((3600 - invite.ContextMinSessionSeconds) / invite.ContextCooldownSeconds)
	)
	check(string.format("an hour of play shows at most %d context cards", hourCards), hourCards <= 3)
	check(
		"the favorite card comes after the guide and 10 min of play, once per account",
		favorite.Trigger == "GuideComplete" and favorite.MinPlaySeconds >= 10 * 60 and favorite.AskOncePerAccount
	)
	check(
		"cards dismiss themselves (no card waits forever)",
		invite.ContextCardSeconds > 0 and favorite.CardSeconds > 0
	)
	check(
		"SHARE starts at Mythic (Secret included) and is capped per session",
		Social.GetShareMinRarity() == "Mythic"
			and share.OnSecret
			and share.MaxPerSession >= 1
			and share.MaxPerSession <= 10
	)
	check(
		"FriendRecord: bounded fan-out and lookups, sending still behind SendEnabled",
		Social.FriendRecord.MaxFriendsNotifiedPerCatch <= 5
			and Social.FriendRecord.MinBeatKg > 0
			and Social.FriendRecord.CooldownSeconds >= 60
			and Social.Notifications.Messages.FriendRecord ~= nil
	)
	local actionKinds = Social.Actions.Kinds
	check("the SocialAction remote never accepts the server-only InviteJoin kind", actionKinds.InviteJoin == nil)
	-- Nothing in the F1 config pays anything.
	local paysNothing = true
	for _, block in { invite, favorite, share, Social.FriendRecord } do
		for key in block :: { [string]: any } do
			local lower = string.lower(key)
			if string.find(lower, "gold") or string.find(lower, "reward") or string.find(lower, "bait") then
				paysNothing = false
				print(`  F1 config field {key} looks like a reward`)
			end
		end
	end
	check("no invite, favorite, share or friend-record reward exists (plan section 3)", paysNothing)
end

-- 7b. F2 first session and HUD (Group B) -------------------------------------------------------
-- The guide teaches bait-for-the-water before the Abyss refuses a cast and ends on the welcome
-- rod pull; the dock grows with server state; one vocabulary; the welcome-back threshold.
do
	print("\n== 7b. F2 first session and HUD ==")
	local Onboarding = requireNode(shared.Config.Onboarding)
	local Glossary = requireNode(shared.Config.Glossary)

	-- Guide: same seven slots and Gold as before F2, FirstWish -> FirstAbyss, pull last.
	local expectedIds = { "FirstCatch", "FirstPlace", "CatchFive", "FillPond", "FirstSale", "FirstAbyss", "ExpandPond" }
	local ids: { string } = {}
	local guideGold = 0
	for _, def in Quests.Guide do
		table.insert(ids, def.id)
		guideGold += def.rewardGold
	end
	check(
		"guide ids are the F2 chain (FirstWish -> FirstAbyss)",
		table.concat(ids, ",") == table.concat(expectedIds, ","),
		table.concat(ids, ",")
	)
	check("every guide step pays Gold", guideGold > 0, tostring(guideGold))
	for index, def in Quests.Guide do
		if def.rewardWelcomePull then
			check(`only the last guide step hands out the welcome pull ({def.id})`, index == #Quests.Guide)
		end
	end
	check("the last guide step hands out the welcome pull", Quests.Guide[#Quests.Guide].rewardWelcomePull == true)
	local abyssIndex = Onboarding.GuideIndexOf("FirstAbyss") or 0
	local abyss = Quests.Guide[abyssIndex]
	check(
		"FirstAbyss counts a SaltwaterCatch (a GameEvents name)",
		abyss ~= nil and abyss.event == "SaltwaterCatch" and GameEvents.NAMES.SaltwaterCatch == true
	)
	local saltBaitBefore = false
	for index = 1, abyssIndex - 1 do
		local bait = Quests.Guide[index].rewardBait
		local baitDef = if bait then Baits.Get(bait.id) else nil
		if baitDef and baitDef.biome == "Saltwater" then
			saltBaitBefore = true
		end
	end
	check("a guide step before FirstAbyss pays Saltwater bait (no refused first Abyss cast)", saltBaitBefore)
	check(
		"the welcome pull is free and Uncommon or better (Rods.IsWelcomePull)",
		Rods.IsWelcomePull(0, 1) and not Rods.IsWelcomePull(1, 1) and not Rods.IsWelcomePull(0, 10)
	)

	-- Progressive dock: a fresh player sees two tiles, a late one all seven, and each rule opens
	-- at its own threshold.
	local function snapshot(fields: { [string]: any }): any
		local base: { [string]: any } = {
			quests = { { id = "FirstCatch", kind = "Guide", done = false } },
			stats = { catches = 0 },
			discovered = {},
			rods = { StarterRod = { stars = 1 } },
			slotsUnlocked = PondConfig.FreeSlots,
			pond = {},
			pity = { rod = 0, bait = 0 },
			rodPullsBought = 0,
		}
		for key, value in fields do
			base[key] = value
		end
		return base
	end
	local function dock(snap: any): string
		local shown: { string } = {}
		for _, tab in { "Backpack", "Rods", "Baits", "Pond", "Index", "Shop", "Tide" } do
			if Onboarding.DockUnlocked(tab, snap) then
				table.insert(shown, tab)
			end
		end
		return table.concat(shown, ",")
	end
	check("a fresh player's dock is Backpack + Baits", dock(snapshot({})) == "Backpack,Baits", dock(snapshot({})))
	check("no snapshot yet: only the always tiles", dock(nil) == "Backpack,Baits", dock(nil))
	check(
		"the first catch adds My Pond",
		dock(snapshot({ stats = { catches = 1 } })) == "Backpack,Baits,Pond",
		dock(snapshot({ stats = { catches = 1 } }))
	)
	check(
		"Shop opens on the Sell step, not before",
		not Onboarding.DockUnlocked(
				"Shop",
				snapshot({ quests = { { id = "FillPond", kind = "Guide", done = false } } })
			)
			and Onboarding.DockUnlocked(
				"Shop",
				snapshot({ quests = { { id = "FirstSale", kind = "Guide", done = false } } })
			)
	)
	check(
		"Index opens at 3 species, Rods at 2 rods",
		not Onboarding.DockUnlocked("Index", snapshot({ discovered = { A = true, B = true } }))
			and Onboarding.DockUnlocked("Index", snapshot({ discovered = { A = true, B = true, C = true } }))
			and Onboarding.DockUnlocked("Rods", snapshot({ rods = { A = {}, B = {} } }))
	)
	local tideSlots = PondConfig.FreeSlots + Onboarding.DockUnlocks.Tide.boughtSlots
	check(
		`Tide opens at slot {tideSlots} (3 bought) or at Tide 1`,
		not Onboarding.DockUnlocked("Tide", snapshot({ slotsUnlocked = tideSlots - 1 }))
			and Onboarding.DockUnlocked("Tide", snapshot({ slotsUnlocked = tideSlots }))
			and Onboarding.DockUnlocked("Tide", snapshot({ prestige = { level = 1, currency = 0 } }))
	)
	check(
		"something already used never hides (a pulled rod shows the Shop mid-guide)",
		Onboarding.DockUnlocked("Shop", snapshot({ rodPullsBought = 1 }))
			and Onboarding.DockUnlocked("Pond", snapshot({ pond = { ["1"] = "uid" } }))
	)
	local late = snapshot({
		quests = {},
		stats = { catches = 200 },
		discovered = { A = true, B = true, C = true, D = true },
		rods = { A = {}, B = {}, C = {} },
		slotsUnlocked = tideSlots,
	})
	check(
		"a player past the guide with 3 bought slots sees every tile",
		dock(late) == "Backpack,Rods,Baits,Pond,Index,Shop,Tide",
		dock(late)
	)
	check(
		"GuideFinished reads an empty guide as done",
		Onboarding.GuideFinished(late) and not Onboarding.GuideFinished(snapshot({}))
	)

	-- One vocabulary: no player-facing name says gacha, creature or teleport.
	local offenders: { string } = {}
	local texts = Glossary.All()
	for _, def in Quests.Guide do
		table.insert(texts, def.title)
	end
	for _, text in texts do
		local lower = string.lower(text)
		for _, word in Glossary.Forbidden do
			if string.find(lower, word, 1, true) then
				table.insert(offenders, `{text} ({word})`)
			end
		end
	end
	check(
		`Glossary and guide titles avoid {table.concat(Glossary.Forbidden, " / ")} ({#texts} strings)`,
		#offenders == 0,
		table.concat(offenders, "; ")
	)

	-- Welcome back after 4 h (plan F2); never on a first session.
	check("welcome-back card waits for 4 h away", Onboarding.WelcomeBack.MinAwaySeconds == 4 * 3600)
	check("welcome-back card is off on a first session", Onboarding.WelcomeBack.FirstSessionOff == true)
	check("Presence wait gives up within 5 minutes", Onboarding.Presence.WaitTimeoutSeconds <= 300)
end

-- 7c. F3 Angler's Logbook (Group C) ------------------------------------------------------------
do
	print("\n== 7c. F3 Angler's Logbook ==")
	local Logbook = requireNode(shared.Config.Logbook)
	local Titles = requireNode(shared.Config.Titles)

	-- Calendar: weeks start on the update beat (Saturday 14:00 UTC), a season is 4 of them.
	local anchor = os.date("!*t", Logbook.WeekAnchor) :: any
	check(
		"Logbook weeks start Saturday 14:00 UTC (the update beat)",
		anchor.wday == 7 and anchor.hour == 14 and anchor.min == 0
	)
	check(
		"week 1 starts at the anchor and ends a week later; a season is 4 weeks",
		Logbook.WeekOf(Logbook.WeekAnchor) == 1
			and Logbook.WeekOf(Logbook.WeekAnchor - 1) == 0
			and Logbook.WeekEndsAt(1) == Logbook.WeekAnchor + Logbook.WeekSeconds
			and Logbook.SeasonOfWeek(4) == 1
			and Logbook.SeasonOfWeek(5) == 2
			and Logbook.SeasonEndsAt(1) == Logbook.WeekEndsAt(4)
	)

	-- Pacing: "about 3 play days a week finishes the track". An active day = the 3 dailies plus
	-- one weekly goal. Between 2 and 3 such days a week over the season (not trivial, not a chore).
	local dayStamps = Quests.DailyCount * Logbook.StampsPerDaily + Logbook.StampsPerWeekly
	local trackStamps = Logbook.Pages * Logbook.StampsPerPage
	local activeDays = trackStamps / dayStamps
	local maxStamps = 7 * Logbook.WeeksPerSeason * Quests.DailyCount * Logbook.StampsPerDaily
		+ Logbook.WeeksPerSeason * Logbook.WeeklyCount * Logbook.StampsPerWeekly
	print(
		string.format(
			"  track %d stamps = %.1f active days (%d dailies + 1 weekly a day); %d stamps possible a season",
			trackStamps,
			activeDays,
			Quests.DailyCount,
			maxStamps
		)
	)
	check(
		"the 30-page track takes 2-3 active days a week over the season",
		activeDays >= 2 * Logbook.WeeksPerSeason and activeDays <= 3 * Logbook.WeeksPerSeason
	)

	-- Weekly roll: deterministic (same board on every server), WeeklyCount distinct goals, never a
	-- goal whose feature is off (Shoals until F4 ships), and every enabled goal shows up.
	local rollOk, seen = true, {}
	for week = 1, 520 do
		local a, b = Logbook.WeeklyGoals(week), Logbook.WeeklyGoals(week)
		local ids = {}
		rollOk = rollOk and #a == Logbook.WeeklyCount
		for index, def in a do
			rollOk = rollOk and b[index] == def and not ids[def.id]
			rollOk = rollOk and (def.requires == nil or (Logbook.Enabled :: any)[def.requires] == true)
			ids[def.id] = true
			seen[def.id] = true
		end
	end
	local allSeen = true
	for _, def in Logbook.WeeklyPool do
		if def.requires == nil or (Logbook.Enabled :: any)[def.requires] == true then
			allSeen = allSeen and seen[def.id] == true
		end
		allSeen = allSeen and GameEvents.NAMES[def.event] == true
	end
	check("weekly goals: deterministic, 5 distinct, gated features left out (10 years of weeks)", rollOk)
	check("every enabled weekly goal is rolled sometime and listens to a GameEvents name", allSeen)

	-- Rewards: Gold, Common-Rare bait, Amethyst on 3 pages, cosmetics and a title. No Luck, odds
	-- or Robux value anywhere; every theme's title and pieces return every #Themes seasons.
	local rewardsOk, amethyst = true, 0
	for season = 1, #Logbook.Themes do
		for page = 1, Logbook.Pages + 3 do
			local reward = Logbook.PageReward(page, season) :: any
			for key in reward do
				rewardsOk = rewardsOk
					and (
						key == "page"
						or key == "bonus"
						or key == "gold"
						or key == "bait"
						or key == "chaseBait"
						or key == "cosmeticId"
						or key == "titleId"
					)
			end
			if reward.bait then
				local def = Baits.Defs[reward.bait.id]
				rewardsOk = rewardsOk and def ~= nil and Rarities.Info[def.rarity].order <= Rarities.Info.Rare.order
			end
			if reward.chaseBait and season == 1 then
				amethyst += reward.chaseBait.amount
			end
			if reward.bonus then
				rewardsOk = rewardsOk and reward.gold == nil and reward.cosmeticId == nil and reward.titleId == nil
			end
		end
	end
	check("Logbook pages pay only Gold, Common-Rare bait, the chase pages, cosmetics and a title", rewardsOk)
	local themesOk = true
	local themeTitles = {}
	for _, theme in Logbook.Themes do
		local title = Titles.Get(theme.titleId)
		themesOk = themesOk and title ~= nil and title.source.kind == "Logbook" and title.source.id == theme.id
		themeTitles[theme.titleId] = true
	end
	for _, def in Titles.List do
		if def.source.kind == "Logbook" then
			themesOk = themesOk and themeTitles[def.id] == true
		end
	end
	check("every season theme has its own Logbook title, and every Logbook title has a theme", themesOk)
	check(
		"season pieces come back: themes cycle (season n and n + #Themes share a theme)",
		Logbook.ThemeOf(1) == Logbook.ThemeOf(1 + #Logbook.Themes) and #Logbook.Themes >= 2
	)

	-- Gold bounds (live x1). Logbook alone: <= 5% of 28 short sessions' pond income (the ladder's
	-- yardstick). Logbook + ladder + dailies at the guided sim's 1-h day: <= 15%.
	local pageSeconds = Logbook.Pages * Logbook.PageGold.incomeSeconds
	local SHORT_SESSION, GUIDED_SESSION = 25 * 60, 3600
	local ladderSeconds, dailySeconds, dailyCount = 0, 0, 0
	for day = 1, 28 do
		ladderSeconds += DailyRewards.GetReward(day).incomeSeconds
	end
	for _, def in Quests.Daily do
		dailySeconds += def.rewardIncomeSeconds or 0
		dailyCount += 1
	end
	local dailiesSeconds = 28 * Quests.DailyCount * dailySeconds / math.max(dailyCount, 1)
	local aloneShare = pageSeconds / (28 * SHORT_SESSION)
	local combinedShare = (pageSeconds + ladderSeconds + dailiesSeconds) / (28 * GUIDED_SESSION)
	print(
		string.format(
			"  a season's pages = %d s of income: %.1f%% of 28 x 25-min sessions; with ladder + dailies %.1f%% of 28 x 1-h sessions",
			pageSeconds,
			aloneShare * 100,
			combinedShare * 100
		)
	)
	check("Logbook page Gold is at most 5% of 28 short sessions' pond income", aloneShare <= 0.05)
	check("Logbook + login ladder + dailies stay at most 15% of 28 one-hour sessions", combinedShare <= 0.15)

	-- Chase bait: the season's Amethyst over its fastest finish (12 active short sessions), on top of
	-- the crate's stock, stays under the supply sweep's ceiling (section 6c).
	local cratesPerHour = Baits.Crate.StockPerRotation * 3600 / Baits.Merchant.RotationSeconds
	local chaseWeight, amethystWeight, amethystAmount = 0, 0, 1
	for _, entry in Baits.Crate.Entries do
		if Baits.IsChaseBait(Baits.Defs[entry.baitId]) then
			chaseWeight += entry.weight
			if entry.baitId == "AmethystLure" then
				amethystWeight += entry.weight
				amethystAmount = entry.amount
			end
		end
	end
	local crateAmethyst = cratesPerHour
		* Baits.ConsolidatedCrateChaseRate()
		* amethystWeight
		/ chaseWeight
		* amethystAmount
	local logbookAmethyst = amethyst / (activeDays * SHORT_SESSION / 3600)
	check(
		"crate + Logbook Amethyst per hour stays under the supply ceiling (18/h)",
		crateAmethyst + logbookAmethyst <= 18,
		string.format("(%.2f + %.2f)", crateAmethyst, logbookAmethyst)
	)
end

-- 7d. F4 Shoal Runs (Group A) ------------------------------------------------------------------
-- The schedule, goal, haul and Storm-overlap checks live in tools/sim/social.luau (plan F4 Verify).
failures += require("./social").RunShoals()

-- 7e. F5 Expeditions and Secret pity (Group C) -------------------------------------------------
do
	print("\n== 7e. F5 Expeditions and the Secret Compass ==")
	local Expeditions = requireNode(shared.Config.Expeditions)
	local Titles = requireNode(shared.Config.Titles)
	local Prestige = requireNode(shared.Config.Prestige)

	local chainsOk = true
	for _, biome in Biomes.Order do
		local chain = Expeditions.ForBiome(biome)
		local title = chain and Titles.Get(chain.titleId)
		chainsOk = chainsOk
			and chain ~= nil
			and title ~= nil
			and title.source.kind == "Expedition"
			and title.source.id == chain.id
			and #chain.steps == Expeditions.StepCount
		if chain then
			for _, step in chain.steps :: { any } do
				for key in step do
					-- Steps pay Gold and counter bait only: no Luck, odds or Robux value.
					chainsOk = chainsOk
						and table.find({
								"title",
								"kind",
								"goal",
								"minRarity",
								"weather",
								"night",
								"minRatio",
								"incomeSeconds",
								"flatGold",
								"bait",
							}, key)
							~= nil
				end
				if step.bait then
					local def = Baits.Defs[step.bait.id]
					chainsOk = chainsOk and def ~= nil and def.price ~= nil and not Baits.IsChaseBait(def)
				end
			end
		end
	end
	check("one Expedition per water, five steps, its own Expedition title, steps pay Gold + counter bait", chainsOk)
	local titlesBack = true
	for _, def in Titles.List do
		if def.source.kind == "Expedition" then
			local chain = Expeditions.Get(def.source.id)
			titlesBack = titlesBack and chain ~= nil and chain.titleId == def.id
		end
	end
	check("every Expedition title belongs to a chain", titlesBack)
	check(
		"the Grotto Expedition opens with the Ember Grotto (Tide 1), the starting waters at once",
		Expeditions.IsOpen(Expeditions.Get("Grotto"), Prestige.BiomeLevel("Thermal"))
			and not Expeditions.IsOpen(Expeditions.Get("Grotto"), Prestige.BiomeLevel("Thermal") - 1)
			and Expeditions.IsOpen(Expeditions.Get("River"), 0)
			and Expeditions.IsOpen(Expeditions.Get("Abyss"), 0)
	)
	local finalPhoenix = 0
	for _, chain in Expeditions.Chains do
		if chain.finalBait.id == "PhoenixEmber" then
			finalPhoenix += chain.finalBait.amount
		end
	end
	check("Expeditions pay at most 3 Phoenix Embers in a lifetime (one per water)", finalPhoenix <= 3)

	-- The Compass: N against the guided sim's casts per hour in one water (a cast every 22 s, split
	-- over the two starting waters). The tail it cuts is Secret Keeper's (longhorizon --hours 30:
	-- p90 > 30 h without it); N should land the guarantee 6-18 h of play after the chain.
	local pity = Creatures.SecretPity
	local castsPerHourPerWater = 3600 / 22 / 2
	local hoursAfter = pity.CastsPerWater / castsPerHourPerWater
	print(
		string.format(
			"  Secret Compass: %d casts = %.1f h of guided play in one water (%.0f casts/h, split over 2 waters)",
			pity.CastsPerWater,
			hoursAfter,
			castsPerHourPerWater
		)
	)
	check("the Compass guarantee lands 6-18 h of guided play after the chain", hoursAfter >= 6 and hoursAfter <= 18)
	local poolsOk = true
	for _, biome in Biomes.Order do
		poolsOk = poolsOk and #Creatures.GetPool(biome, "Secret") > 0
	end
	check("every water has a Secret, so a guaranteed cast always has a fish", poolsOk)
	local function guaranteed(ready: boolean): { [string]: number }
		return Creatures.GetRarityOdds(Creatures.ComposeRollContext({
			rodLuck = 1,
			pondLuckBonus = 0,
			indexLuckBonus = 0,
			baitLuck = 1,
			rarityMultipliers = nil,
			minRarity = nil,
			floorTilt = nil,
			socialLuck = 1,
			liveLuck = 1,
			pondRarePlusBonus = 0,
			weatherRarePlusBonus = 0,
			secretPityReady = ready,
		}))
	end
	local on, off = guaranteed(true), guaranteed(false)
	check(
		"a ready Compass makes the roll 100% Secret; otherwise the odds are untouched",
		math.abs(on.Secret - 1) < 1e-9 and off.Secret < 0.01 and off.Common > 0
	)
	local finished = { River = { step = Expeditions.StepCount + 1, progress = 0 } }
	local n = pity.CastsPerWater
	local statusOk = Expeditions.PityStatus(finished, { Freshwater = n - 1 }, "Freshwater").ready
		and not Expeditions.PityStatus(finished, { Freshwater = n - 2 }, "Freshwater").ready
		and Expeditions.PityStatus(finished, { Freshwater = n - 2 }, "Freshwater").left == 2
		and not Expeditions.PityStatus(finished, { Saltwater = n }, "Saltwater").ready -- no Abyss Compass
		and not Expeditions.PityStatus(nil, { Freshwater = n }, "Freshwater").ready
		and Expeditions.PityStatus(finished, { Freshwater = 0 / 0 }, "Freshwater").casts == 0
	check("PityStatus: cast N is guaranteed, only with that water's Compass, bad saves read as 0", statusOk)
end

-- 7f. F6 Challenge Tides (Group C) -------------------------------------------------------------
do
	print("\n== 7f. F6 Challenge Tides ==")
	local Prestige = requireNode(shared.Config.Prestige)
	local Titles = requireNode(shared.Config.Titles)
	local config = Prestige.ChallengeTides
	local highestBiome = 0
	for _, level in Prestige.BiomeUnlocks do
		highestBiome = math.max(highestBiome, level)
	end
	check("Challenge Tides open after every water is open (Tide 3)", config.UnlockTide > highestBiome)
	check(
		"challenge run-length band is 1.3-3x (measured in section 8, tools/sim/prestige.luau)",
		config.TargetRunRatio.min >= 1.3 and config.TargetRunRatio.max <= 3
	)
	local rulesOk = true
	local groups = {}
	for _, rule in config.Rules :: { any } do
		local title = Titles.Get(rule.titleId)
		rulesOk = rulesOk
			and title ~= nil
			and title.source.kind == "Challenge"
			and title.source.id == rule.group
			and (rule.water == nil or Biomes.Defs[rule.water] ~= nil)
			and (rule.allowRod == nil or Rods.Defs[rule.allowRod] ~= nil)
		groups[rule.group] = true
		for key in rule do
			-- Titles and a cosmetic trim only: no Pearls, Gold, Luck or odds.
			rulesOk = rulesOk
				and table.find({
						"id",
						"group",
						"name",
						"description",
						"forbids",
						"allowRod",
						"water",
						"waterBaitOnly",
						"maxBaitRarity",
						"titleId",
						"trimId",
						"trimName",
					}, key)
					~= nil
		end
	end
	for _, def in Titles.List do
		if def.source.kind == "Challenge" then
			rulesOk = rulesOk and groups[def.source.id] == true
		end
	end
	check("every rule pays its group's Challenge title + trim and nothing else", rulesOk)
	local allows = Prestige.ChallengeAllows
	local bare = Prestige.GetChallenge("BareHook")
	local starter = Prestige.GetChallenge("StarterRod")
	local river = Prestige.GetChallenge("OneWaterFreshwater")
	check("Starter Rod allows exactly Rods.Starter", starter ~= nil and starter.allowRod == Rods.Starter)
	check(
		"ChallengeAllows: no rule allows all; Bare Hook refuses bait only",
		allows(nil, "Bait", "AmethystLure")
			and not allows(bare, "Bait", "Earthworm")
			and allows(bare, "Rod", "ChronosSovereignRod")
			and allows(bare, "Biome", "Saltwater")
	)
	check(
		"ChallengeAllows: Starter Rod refuses other rods; One Water refuses the other water, chase and Rare bait",
		allows(starter, "Rod", Rods.Starter)
			and not allows(starter, "Rod", "CoralCaster")
			and allows(starter, "Bait", "PhoenixEmber")
			and allows(river, "Biome", "Freshwater")
			and not allows(river, "Biome", "Saltwater")
			and allows(river, "Bait", "Earthworm")
			and not allows(river, "Bait", "GlowingFirefly")
			and not allows(river, "Bait", "AmethystLure")
			and not allows(river, "Bait", "KrillPaste")
	)
	check(
		"a run counts as fresh only before its first Gold slot and under the first slot's price",
		Prestige.IsFreshRun(Prestige.Default(), PondConfig.FreeSlots, 0)
			and not Prestige.IsFreshRun(Prestige.Default(), PondConfig.FreeSlots + 1, 0)
			and not Prestige.IsFreshRun(Prestige.Default(), PondConfig.FreeSlots, config.FreshRunGold)
	)
	check(
		"an armed rule is not active; an active one is",
		Prestige.ActiveChallenge({ ruleId = "BareHook", startedAt = 0 }) == nil
			and Prestige.ChallengePending({ ruleId = "BareHook", startedAt = 0 })
			and Prestige.ActiveChallenge({ ruleId = "BareHook", startedAt = 1 }) == bare
			and Prestige.ActiveChallenge({ ruleId = "", startedAt = 1 }) == nil
	)
end

print(if failures == 0 then "\nAll config checks passed." else `\n{failures} config check(s) FAILED.`)
if failures > 0 then
	error("config self-test failed")
end
