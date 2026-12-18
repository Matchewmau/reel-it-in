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
	resilience: number, -- share of reel progress drain removed while the fish is outside the zone (0.2 = -20%)
	colossalBonus: number, -- relative boost to the Colossal chance (0.5 = 1.5% -> 2.25%)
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
	resilience: number,
	colossalBonus: number,
}

export type DuplicateResult = {
	starsGained: number,
	refundGold: number,
}

local Rods = {}

Rods.Starter = "DriftwoodRod"

Rods.Defs = {
	-- 2026-12-18 tier pass (owner request: "higher quality = more benefits", Epic and up felt too close
	-- to Rare). Luck is unchanged on every rod: it drives the rarity odds, the gacha and the Index
	-- balance, and Fish It's ladder (x1.3 -> x6.6 Common to Mythic) already matches ours
	-- (reports/Rod and bait tier rework.md). Every other stat now steps up at every tier and the steps
	-- grow from Epic: Weight, Mutation, catch bar, hook speed, plus two new stats, Resilience (less
	-- progress lost off the zone, Stardew's Trap Bobber is -33%) and a Colossal boost. Epic and up keep
	-- a signature mutation, now x3 (was x2), the "named mutation" passive comparable games put on top rods.
	DriftwoodRod = {
		id = "DriftwoodRod",
		name = "Driftwood Rod",
		rarity = "Common",
		luck = 1.0,
		weight = 1.0,
		mutationBonus = 0,
		barSizeBonus = 0,
		hookSpeed = 1,
		resilience = 0,
		colossalBonus = 0,
		description = "The trusty starter. Nothing fancy, never lets you down.",
	},
	CoralCaster = {
		id = "CoralCaster",
		name = "Coral Caster",
		rarity = "Uncommon",
		luck = 1.2,
		weight = 1.1,
		mutationBonus = 0.03, -- was 0.02
		barSizeBonus = 0.10, -- GDD: 0
		hookSpeed = 1,
		resilience = 0.05,
		colossalBonus = 0,
		description = "Reef-grown and a little lucky.",
	},
	TidebreakerRod = {
		id = "TidebreakerRod",
		name = "Tidebreaker Rod",
		rarity = "Rare",
		luck = 1.5,
		weight = 1.3, -- was 1.25
		mutationBonus = 0.08, -- was 0.05
		barSizeBonus = 0.22, -- GDD: 0.15
		hookSpeed = 0.95, -- was 1
		resilience = 0.10,
		colossalBonus = 0.10,
		description = "A steadier line: +22% reeling bar size.",
	},
	GildedHarpoon = {
		id = "GildedHarpoon",
		name = "Gilded Harpoon",
		rarity = "Epic",
		luck = 2.0,
		weight = 1.6, -- was 1.4
		mutationBonus = 0.20, -- was 0.10
		barSizeBonus = 0.34, -- GDD: 0 (was 0.30)
		hookSpeed = 0.85, -- was 1
		resilience = 0.18,
		colossalBonus = 0.25,
		mutationAffinity = { Golden = 3 }, -- was 2
		description = "Gold calls to gold: Golden mutation ×3.",
	},
	AbyssalTrident = {
		id = "AbyssalTrident",
		name = "Abyssal Trident",
		rarity = "Legendary",
		luck = 3.0,
		weight = 2.0, -- was 1.75
		mutationBonus = 0.35, -- was 0.18
		barSizeBonus = 0.46, -- GDD: 0 (was 0.42)
		hookSpeed = 0.7, -- was 0.85
		resilience = 0.26,
		colossalBonus = 0.50,
		mutationAffinity = { Bioluminescent = 3 }, -- was 2
		unlocksMutations = { Bioluminescent = true },
		description = "Forged in the trench. Bioluminescent ×3, day or night.",
	},
	ChronosSovereignRod = {
		id = "ChronosSovereignRod",
		name = "Chronos Sovereign Rod",
		rarity = "Mythic",
		luck = 5.0,
		weight = 2.6, -- was 2.2
		mutationBonus = 0.60, -- was 0.30
		barSizeBonus = 0.60, -- GDD: 0.10 (was 0.55)
		hookSpeed = 0.4,
		resilience = 0.35,
		colossalBonus = 1.0,
		mutationAffinity = { VoidTouched = 3 }, -- was none (unlock only)
		unlocksMutations = { VoidTouched = true },
		description = "Bends time: near-instant hooks, Colossals twice as often, Void-Touched ×3.",
	},
} :: { [string]: RodDef }

-- Star upgrades -----------------------------------------------------------------

Rods.Stars = {
	Max = 5,
	-- Shards needed to go from star N to star N+1.
	ShardsToNext = { 2, 4, 8, 16 },
	LuckPerStar = 0.08, -- +8% luck per star above 1
	WeightPerStar = 0.04,
	-- Gold returned for each duplicate pulled after a rod is already at max stars. Scaled with the
	-- flat pull (was 2.5k / 5k / 10k / 25k / 100k / 500k against a 25k first pull, then x500 for the
	-- 25M pull): a maxed Common duplicate still returns 5% of the pull, as it did then.
	OverflowRefund = {
		Common = 6_250_000, -- was 1_250_000 (25M pull)
		Uncommon = 12_500_000, -- was 2_500_000
		Rare = 25_000_000, -- was 5_000_000
		Epic = 62_500_000, -- was 12_500_000
		Legendary = 250_000_000, -- was 50_000_000
		Mythic = 1_250_000_000, -- was 250_000_000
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
-- 2026-12-18: the pull price is flat (Rods.Gacha), so the odds carry the long game instead of an
-- escalating price. Was Common 45 / Uncommon 30 / Rare 17 / Epic 6 / Legendary 1.7 / Mythic 0.3.
-- Epic+ falls from 8% to 6%, so the 40-pull pity fires in ~9% of cycles (was ~4%: at 8% it barely
-- did anything, reports/Rod and bait tier rework.md); consolidated Epic+ ~6.55%. Legendary and Mythic
-- are set against the 25M price with tools/sim/longhorizon.luau (200 runs, seeds 1-3): Mythic rod
-- median 8.5-9.2 h (target >= 8 h; 8.8 h with the old rising price), Legendary 4.8-5.0 h (was 3.5 h),
-- ~220 pulls a run.
-- 2026-12-18 (roster expansion): Mythic 0.25 -> 0.18, Epic 4.5 -> 4.57. The 36 new species (their
-- tier tops: Pearlking Ammonite 1150 over the old best Legendary 750, Benthic Hydra 5200 over 4400),
-- a more varied pond under Tidal Harmony (6.8 unique species in an 8-slot pond, was 5.3), the Secret
-- tier and stacking mutations lift hour-6 pond income ~60% (272k -> 439k Gold/s), and the flat 25M
-- pull turns that straight into pulls: Mythic rod median 7.2-8.0 h (seeds 1-3, under the 8 h
-- target). That income is wanted content, so the chase rod is made rarer instead: at 0.18 the
-- median is back to 8.4-8.9 h (seeds 1-3; 8.2-8.9 h over seeds 1-5), 40-46% of runs owning it by
-- 8 h (37-46% before the expansion). Legendary rod 4.1-4.4 h (was 4.7-4.8 h). The
-- 0.07 moves to Epic so Epic+ stays 6.0%: the 40-pull pity rate and the consolidated Epic+ rate
-- are unchanged. Median pulls to the Mythic rod: 277 -> 385.
local GACHA_WEIGHTS: { [Rarity]: number } = {
	Common = 44.0,
	Uncommon = 30.0,
	Rare = 20.0,
	Epic = 4.57, -- was 4.5
	Legendary = 1.25,
	Mythic = 0.18, -- was 0.25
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
-- The Common ★1 shard stays cheap, so early fusion is still an option; the cost lands on
-- high stars of high-rarity rods, the long tail.
-- 2026-12-18 audit (P1-1): x5 with the pull and the slots (BaseCost 20k -> 100k, all six rods to
-- max stars ~86B): the guided sim player earns ~5x the old model's Gold (tools/sim/model.luau)
-- and finished the whole Gold ladder at ~5 h; now it lasts past hour 10.
Rods.Fusion = {
	BaseCost = 100_000, -- was 20_000 (10_000 in the first pass, linear in stars and rarity)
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
	-- One flat Gold price per pull (owner request 2026-12-18: "expensive but no incrementations").
	-- Was min(100M, 25k x 1.06^n) over the Gold pulls bought. A flat price cannot outgrow income
	-- (Pecorella), so it is set high and the long game is carried by the odds above: 25M is about
	-- slot 7's price, ~15 min of income at hour 1 (29k Gold/s), ~2.5 min at hour 4 and ~45 s at
	-- hour 10 (longhorizon medians). A 5M trial put the Mythic at 8.1 h but ~1,200 pulls a run, each
	-- ~15 s of hour-6 income: not "expensive". Every Gold pull costs the same.
	-- 2026-12-18 audit (P1-1): 125M, was 25M. The 25M price was tuned on a sim player who used no
	-- bait, took the welcome pull after slot 8 and earned no quest, ladder, Index or offline Gold.
	-- The guided player (tools/sim/model.luau) earns ~5x that, so 25M was ~11 s of hour-6 income and
	-- the Mythic rod fell at ~2.7 h (~615 pulls a run). Still flat, every pull the same price (the
	-- owner's "no incrementations"); 125M keeps the owner's "expensive": ~100 s of hour-6 income.
	-- longhorizon.luau --strict (guided, seeds 1-3): see CLAUDE.md "Gacha / bait prices".
	PullCost = 125_000_000,
	MultiCount = 10,
	MultiDiscount = 0.10, -- a 10-pull is 10 pulls less 10%, the same every time (unchanged)
	-- The guide's "Pull a rod" step comes at minute ~4, long before a paid pull: a player's first Gold pull
	-- (rodPullsBought == 0, single pull) is free and at least WelcomeMinRarity, so it is always a
	-- new rod (the only Common rod is the starter). One per player, ever; it counts as a Gold pull.
	WelcomePull = true,
	-- Pity: an Epic+ rod is guaranteed once this many pulls pass without one.
	PityThreshold = 40,
	RarityWeights = GACHA_WEIGHTS,
	-- Robux shrine pulls live in Config/Monetization (GuaranteedEpicPull, LuckyMultiPull).
}

-- (A typed local: a union-typed table field would widen to string.)
local WELCOME_MIN_RARITY: Rarity = "Uncommon"

-- Minimum rarity of the welcome pull.
function Rods.WelcomeMinRarity(): Rarity
	return WELCOME_MIN_RARITY
end

-- True when a `count`-pull by a player with `pullsBought` Gold pulls is the free welcome pull.
function Rods.IsWelcomePull(pullsBought: number, count: number): boolean
	return Rods.Gacha.WelcomePull and count == 1 and pullsBought <= 0
end

-- Price of the next single Gold pull: the flat PullCost, or 0 for the welcome pull.
function Rods.GetPullCost(pullsBought: number): number
	if Rods.IsWelcomePull(pullsBought, 1) then
		return 0
	end
	return Rods.Gacha.PullCost
end

-- Price of a MultiCount pull: MultiCount flat prices less MultiDiscount (never the welcome pull).
function Rods.GetMultiCost(_pullsBought: number): number
	local gacha = Rods.Gacha
	return roundPrice(gacha.PullCost * gacha.MultiCount * (1 - gacha.MultiDiscount))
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
		resilience = def.resilience,
		colossalBonus = def.colossalBonus,
	}
end

-- The lowest rarity the next pull can give: Epic on a pity or guaranteed pull, else `minRarity`
-- (the welcome pull), else nil (every tier).
local function pullFloor(pity: number, guaranteeEpic: boolean?, minRarity: Rarity?): Rarity?
	if guaranteeEpic == true or pity + 1 >= Rods.Gacha.PityThreshold then
		return "Epic"
	end
	return minRarity
end

local function inFloor(candidate: Rarity, floor: Rarity?): boolean
	return floor == nil or Rarities.IsAtLeast(candidate, floor)
end

-- One gacha pull. Returns the rod id and the updated pity counter. `minRarity` (the welcome
-- pull) removes the tiers below it; a pity or guaranteed pull is Epic or better.
function Rods.RollPull(rng: Random, pity: number, guaranteeEpic: boolean?, minRarity: Rarity?): (string, number)
	local floor: Rarity? = pullFloor(pity, guaranteeEpic, minRarity)

	local candidates: { Rarity } = {}
	local weights: { number } = {}
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] and inFloor(candidate, floor) then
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
-- when the next pull is the pity pull (or a guaranteed one) only Epic+ remains, and on the
-- welcome pull only `minRarity` and up.
function Rods.GetPullOdds(pity: number, guaranteeEpic: boolean?, minRarity: Rarity?): { PullOdds }
	local floor: Rarity? = pullFloor(pity, guaranteeEpic, minRarity)
	local total = 0
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] and inFloor(candidate, floor) then
			total += GACHA_WEIGHTS[candidate]
		end
	end
	local odds: { PullOdds } = {}
	for _, candidate: Rarity in Rarities.Order do
		local pool = rodsByRarity[candidate]
		if pool and inFloor(candidate, floor) then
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
