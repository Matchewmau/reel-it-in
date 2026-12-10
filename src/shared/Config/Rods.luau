--!strict
-- Rod roster, star upgrades and the Rod Gacha Shrine tables (GDD §5).

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)
local Weighted = require(script.Parent.Parent.Util.Weighted)

type Rarity = Types.Rarity
type MutationId = Types.MutationId
type RodState = Types.RodState

export type RodDef = {
	id: string,
	name: string,
	rarity: Rarity,
	luck: number, -- luck multiplier
	weight: number, -- weight power (see Creatures.RollWeightRatio)
	mutationBonus: number, -- relative boost to every mutation chance (0.05 = +5%)
	barSizeBonus: number, -- reeling catch-zone size bonus (0.15 = +15%)
	hookSpeed: number, -- bite-delay multiplier (lower = faster)
	mutationAffinity: { [MutationId]: number }?,
	unlocksMutations: { [MutationId]: boolean }?,
	description: string,
}

export type RodStats = {
	luck: number,
	weight: number,
	mutationBonus: number,
	barSizeBonus: number,
	hookSpeed: number,
}

export type DuplicateResult = {
	starsGained: number,
	refundGold: number,
}

local Rods = {}

Rods.Starter = "DriftwoodRod"

Rods.Defs = {
	DriftwoodRod = {
		id = "DriftwoodRod",
		name = "Driftwood Rod",
		rarity = "Common",
		luck = 1.0,
		weight = 1.0,
		mutationBonus = 0,
		barSizeBonus = 0,
		hookSpeed = 1,
		description = "The trusty starter. Nothing fancy, never lets you down.",
	},
	CoralCaster = {
		id = "CoralCaster",
		name = "Coral Caster",
		rarity = "Uncommon",
		luck = 1.2,
		weight = 1.1,
		mutationBonus = 0.02,
		barSizeBonus = 0.10, -- GDD: 0
		hookSpeed = 1,
		description = "Reef-grown and a little lucky.",
	},
	TidebreakerRod = {
		id = "TidebreakerRod",
		name = "Tidebreaker Rod",
		rarity = "Rare",
		luck = 1.5,
		weight = 1.25,
		mutationBonus = 0.05,
		barSizeBonus = 0.22, -- GDD: 0.15
		hookSpeed = 1,
		description = "A steadier line: +22% reeling bar size.",
	},
	GildedHarpoon = {
		id = "GildedHarpoon",
		name = "Gilded Harpoon",
		rarity = "Epic",
		luck = 2.0,
		weight = 1.4,
		mutationBonus = 0.10,
		barSizeBonus = 0.30, -- GDD: 0
		hookSpeed = 1,
		mutationAffinity = { Golden = 2 },
		description = "Gold calls to gold: doubled Golden mutation odds.",
	},
	AbyssalTrident = {
		id = "AbyssalTrident",
		name = "Abyssal Trident",
		rarity = "Legendary",
		luck = 3.0,
		weight = 1.75,
		mutationBonus = 0.18,
		barSizeBonus = 0.42, -- GDD: 0
		hookSpeed = 0.85,
		mutationAffinity = { Bioluminescent = 2 },
		unlocksMutations = { Bioluminescent = true },
		description = "Forged in the trench. Hooks Bioluminescent catches day or night.",
	},
	ChronosSovereignRod = {
		id = "ChronosSovereignRod",
		name = "Chronos Sovereign Rod",
		rarity = "Mythic",
		luck = 5.0,
		weight = 2.2,
		mutationBonus = 0.30,
		barSizeBonus = 0.55, -- GDD: 0.10
		hookSpeed = 0.4,
		unlocksMutations = { VoidTouched = true },
		description = "Bends time for near-instant hooks and tears open the Void.",
	},
} :: { [string]: RodDef }

-- Star upgrades -----------------------------------------------------------------

Rods.Stars = {
	Max = 5,
	-- Shards needed to go from star N to star N+1.
	ShardsToNext = { 2, 4, 8, 16 },
	LuckPerStar = 0.08, -- +8% luck per star above 1
	WeightPerStar = 0.04,
	-- Gold returned for each duplicate pulled after a rod is already at max stars.
	OverflowRefund = {
		Common = 2_500,
		Uncommon = 5_000,
		Rare = 10_000,
		Epic = 25_000,
		Legendary = 100_000,
		Mythic = 500_000,
	} :: { [Rarity]: number },
}

-- Gacha -------------------------------------------------------------------------

-- One outcome of a shrine pull, for the odds disclosure (Rods.GetPullOdds).
export type PullOdds = {
	rodId: string,
	rarity: Rarity,
	pct: number, -- percent; a table's entries sum to 100
}

-- Published odds (percent). Shown in the shop UI.
local GACHA_WEIGHTS: { [Rarity]: number } = {
	Common = 45.0,
	Uncommon = 30.0,
	Rare = 17.0,
	Epic = 6.0,
	Legendary = 1.7,
	Mythic = 0.3,
}

-- Shard fusion at the Rod Shrine: buy one shard for an owned rod with Gold instead
-- of waiting for duplicates. Not in the GDD (see "GDD deviations" in CLAUDE.md).
--
-- Phase 1.4 reprice (Pecorella: exponential costs make walls; flat costs collapse).
-- Was `10_000 x stars x rarity order`, which maxed all six rods for ~20.6M Gold, less
-- than pond slot 8 and gone by hour ~1.3 (tools/sim/longhorizon.luau). Now each shard
-- costs BaseCost x RarityGrowth^(rarity order - 1) x StarGrowth^(stars - 1), so the
-- per-star stage cost (shards x price) grows 8x per star and 3.5x per rarity:
--   Common  shard  20k / 80k / 320k / 1.28M   (all stars ~23M, was ~0.98M)
--   Mythic  shard 10.5M / 42M / 168M / 672M   (all stars ~12.3B, was ~5.88M)
--   all six rods to max stars ~17.2B Gold, ~11 h of hour-10 income (was ~20.6M).
-- The Common ★1 shard stays near its old price (10k -> 20k), so early fusion is still
-- an option; the cost lands on high stars of high-rarity rods, the long tail.
Rods.Fusion = {
	BaseCost = 20_000, -- was 10_000 (first pass, linear in stars and rarity)
	RarityGrowth = 3.5, -- x per rarity tier above Common (was x rarity order, linear)
	StarGrowth = 4, -- x per star above 1 (was x stars, linear); shards per star double too
}

-- Rounds to three significant figures so prices read cleanly in the UI.
local function roundPrice(value: number): number
	if value < 1000 then
		return math.floor(value + 0.5)
	end
	local magnitude = 10 ^ (math.floor(math.log10(value)) - 2)
	return math.floor(value / magnitude + 0.5) * magnitude
end

function Rods.FuseCost(def: RodDef, stars: number): number
	local fusion = Rods.Fusion
	local tier = Rarities.Info[def.rarity].order - 1
	local star = math.clamp(stars, 1, Rods.Stars.Max) - 1
	return roundPrice(fusion.BaseCost * fusion.RarityGrowth ^ tier * fusion.StarGrowth ^ star)
end

Rods.Gacha = {
	-- Gold pull price grows geometrically with the Gold pulls this player has bought
	-- (Pecorella's cost_next = base x r^owned), up to a ceiling:
	--   price(n) = min(PullCostCap, PullCost x PullGrowth^n), n = profile.rodPullsBought
	-- Was a flat 25k (GDD: none). At hour one that was under a second of pond income,
	-- so a greedy player made ~280 pulls and owned the Mythic rod by ~1.2 h
	-- (tools/sim/longhorizon.luau). Pull 1 still costs 25k, so the guide's "pull a rod"
	-- step and the first-session "slot or rod?" choice are unchanged.
	-- The ceiling keeps the Mythic reachable for unlucky players. Odds and pity are
	-- unchanged, so the Mythic comes ~0.31% per pull: the median player needs ~220
	-- pulls and 10% need 740+. An uncapped geometric price would wall those players
	-- out for good; at the cap (reached at pull ~143) each pull costs fixed Gold, so
	-- progress turns linear in play time instead of stopping.
	-- Sim (longhorizon, 85% reel, slots first): slot 8 ~2.3-2.6 h, every rod up to
	-- Legendary within ~15 min after it, Mythic median ~9-13 h (p25 ~3.5 h, p90 ~35 h
	-- over 200 runs x 40 h); hour 4-10 the next pull costs 4-6 min of income.
	-- Free pulls (Day 7 login, Index completion) and Robux pulls don't advance n, so a
	-- free pull is always worth the current price.
	PullCost = 25_000, -- price of the first Gold pull (unchanged)
	PullGrowth = 1.06, -- x per Gold pull bought (was 1: flat)
	PullCostCap = 100_000_000, -- ceiling: ~4-6 min of hour 6-10 income
	MultiCount = 10,
	MultiDiscount = 0.10, -- 10-pull costs the next 10 single prices less 10% (unchanged)
	-- Pity: an Epic+ rod is guaranteed once this many pulls pass without one.
	PityThreshold = 40,
	RarityWeights = GACHA_WEIGHTS,
	-- Robux shrine pulls live in Config/Monetization (GuaranteedEpicPull, LuckyMultiPull).
}

-- Price of the next single Gold pull after `pullsBought` Gold pulls.
function Rods.GetPullCost(pullsBought: number): number
	local gacha = Rods.Gacha
	local n = math.max(0, math.floor(pullsBought))
	return math.min(gacha.PullCostCap, roundPrice(gacha.PullCost * gacha.PullGrowth ^ n))
end

-- Price of a MultiCount pull after `pullsBought` Gold pulls: the next MultiCount
-- single prices, less MultiDiscount.
function Rods.GetMultiCost(pullsBought: number): number
	local gacha = Rods.Gacha
	local total = 0
	for offset = 0, gacha.MultiCount - 1 do
		total += Rods.GetPullCost(pullsBought + offset)
	end
	return roundPrice(total * (1 - gacha.MultiDiscount))
end

-- Price of `count` Gold pulls (1 or MultiCount; anything else is invalid -> nil).
function Rods.GetPullBatchCost(pullsBought: number, count: number): number?
	if count == 1 then
		return Rods.GetPullCost(pullsBought)
	elseif count == Rods.Gacha.MultiCount then
		return Rods.GetMultiCost(pullsBought)
	end
	return nil
end

local rodsByRarity: { [Rarity]: { RodDef } } = {}
for _, def in Rods.Defs do
	rodsByRarity[def.rarity] = rodsByRarity[def.rarity] or {}
	table.insert(rodsByRarity[def.rarity], def)
end
for _, list in rodsByRarity do
	table.sort(list, function(a: RodDef, b: RodDef): boolean
		return a.id < b.id
	end)
end

function Rods.Get(rodId: string): RodDef?
	return Rods.Defs[rodId]
end

-- Rod stats at a given star level.
function Rods.GetStats(rodId: string, stars: number): RodStats
	local def = Rods.Defs[rodId] or Rods.Defs[Rods.Starter]
	local extra = math.clamp(stars, 1, Rods.Stars.Max) - 1
	return {
		luck = def.luck * (1 + Rods.Stars.LuckPerStar * extra),
		weight = def.weight * (1 + Rods.Stars.WeightPerStar * extra),
		mutationBonus = def.mutationBonus,
		barSizeBonus = def.barSizeBonus,
		hookSpeed = def.hookSpeed,
	}
end

-- One gacha pull. Returns the rod id and the updated pity counter.
function Rods.RollPull(rng: Random, pity: number, guaranteeEpic: boolean?): (string, number)
	local forceEpic = guaranteeEpic == true or pity + 1 >= Rods.Gacha.PityThreshold

	local candidates: { Rarity } = {}
	local weights: { number } = {}
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] and (not forceEpic or Rarities.IsAtLeast(candidate, "Epic")) then
			table.insert(candidates, candidate)
			table.insert(weights, GACHA_WEIGHTS[candidate])
		end
	end

	local rarity: Rarity = candidates[Weighted.PickIndex(rng, weights)]
	local pool = rodsByRarity[rarity]
	local def = pool[rng:NextInteger(1, #pool)]

	local newPity = if Rarities.IsAtLeast(rarity, "Epic") then 0 else pity + 1
	return def.id, newPity
end

-- Odds of the next pull, from the same weights and pools RollPull uses, so the
-- disclosure can never drift from the roll. `pity` = pulls since the last Epic+;
-- when the next pull is the pity pull (or a guaranteed one) only Epic+ remains.
function Rods.GetPullOdds(pity: number, guaranteeEpic: boolean?): { PullOdds }
	local forceEpic = guaranteeEpic == true or pity + 1 >= Rods.Gacha.PityThreshold
	local total = 0
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] and (not forceEpic or Rarities.IsAtLeast(candidate, "Epic")) then
			total += GACHA_WEIGHTS[candidate]
		end
	end
	local odds: { PullOdds } = {}
	for _, candidate: Rarity in Rarities.Order do
		local pool = rodsByRarity[candidate]
		if pool and (not forceEpic or Rarities.IsAtLeast(candidate, "Epic")) then
			local each = GACHA_WEIGHTS[candidate] / total * 100 / #pool
			for _, def in pool do
				table.insert(odds, { rodId = def.id, rarity = candidate, pct = each })
			end
		end
	end
	return odds
end

-- Chance (0-1) that an unforced pull is Epic or better.
function Rods.EpicPlusChance(): number
	local total, epic = 0, 0
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] then
			total += GACHA_WEIGHTS[candidate]
			if Rarities.IsAtLeast(candidate, "Epic") then
				epic += GACHA_WEIGHTS[candidate]
			end
		end
	end
	return if total > 0 then epic / total else 0
end

-- Long-run ("consolidated") Epic+ rate per pull with pity included, as a fraction.
-- The wait for the next Epic+ is capped at PityThreshold pulls, so the mean wait is
-- sum_{k=0}^{T-1} (1-p)^k = (1 - (1-p)^T) / p and the consolidated rate is its inverse.
function Rods.ConsolidatedEpicRate(): number
	local p = Rods.EpicPlusChance()
	local threshold = Rods.Gacha.PityThreshold
	if p <= 0 then
		return 1 / threshold
	end
	return p / (1 - (1 - p) ^ threshold)
end

-- Pulls left until the pity guarantee (1 = the next pull is guaranteed Epic+).
function Rods.PullsUntilPity(pity: number): number
	return math.max(1, Rods.Gacha.PityThreshold - pity)
end

-- Adds one duplicate shard to an owned rod, levelling stars as thresholds are met.
function Rods.ApplyDuplicate(state: RodState, def: RodDef): DuplicateResult
	local result: DuplicateResult = { starsGained = 0, refundGold = 0 }
	if state.stars >= Rods.Stars.Max then
		result.refundGold = Rods.Stars.OverflowRefund[def.rarity]
		return result
	end

	state.shards += 1
	while state.stars < Rods.Stars.Max do
		local needed = Rods.Stars.ShardsToNext[state.stars]
		if state.shards < needed then
			break
		end
		state.shards -= needed
		state.stars += 1
		result.starsGained += 1
	end
	if state.stars >= Rods.Stars.Max then
		state.shards = 0
	end
	return result
end

return Rods
