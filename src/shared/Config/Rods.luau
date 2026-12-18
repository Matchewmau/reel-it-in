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
		-- 2026-12-19: x0.28 with the 35M pull (was 6.25M / 12.5M / 25M / 62.5M / 250M / 1.25B at 125M).
		Common = 1_750_000, -- was 6_250_000 (1_250_000 at the 25M pull)
		Uncommon = 3_500_000, -- was 12_500_000
		Rare = 7_000_000, -- was 25_000_000
		Epic = 17_500_000, -- was 62_500_000
		Legendary = 70_000_000, -- was 250_000_000
		Mythic = 350_000_000, -- was 1_250_000_000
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
-- 2026-12-19 (14-slot ladder, Epic+ income cut in Rarities incomeScale): unchanged. All rods to max
-- stars (~86B) is 2.6x the whole 14-slot ladder (~32.6B) and ~20 h of hour-20 income in
-- longhorizon.luau, so it stays the long tail after the last slot (economy.luau checks > 2x).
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
	-- (Pecorella), so the long game is carried by the odds and, since 2026-12-19, by a three-tier
	-- pity whose worst case is a fixed Gold bill (Pity below).
	-- History: 25M (2026-12-18 tier rework) -> 125M (2026-12-18 audit P1-1: the guided sim player
	-- earned ~5x the old model, 25M was ~11 s of hour-6 income) -> 35M (owner decision 2026-12-19,
	-- together with the 14-slot pond and the 50 / 100 / 200 pity). The 35M price is fixed; pond
	-- income, slot prices and every other sink were retuned around it instead (CLAUDE.md "Gacha /
	-- bait prices", research_notes/Build/economy_retune_owner.md).
	PullCost = 35_000_000, -- owner 2026-12-19 (was 125_000_000; 25_000_000 before the audit)
	MultiCount = 10,
	MultiDiscount = 0.10, -- a 10-pull is 10 pulls less 10%, the same every time (unchanged)
	-- The guide's "Pull a rod" step comes at minute ~4, long before a paid pull: a player's first Gold pull
	-- (rodPullsBought == 0, single pull) is free and at least WelcomeMinRarity, so it is always a
	-- new rod (the only Common rod is the starter). One per player, ever; it counts as a Gold pull.
	WelcomePull = true,
	-- Epic+ guarantee for a pity table that only tracks one counter (Robux Shrine Blessings,
	-- `pity.robuxRod`): the Epic tier of Pity below. Was 40 for every pull before 2026-12-19.
	PityThreshold = 50,
	RarityWeights = GACHA_WEIGHTS,
	-- Robux shrine pulls live in Config/Monetization (GuaranteedEpicPull, LuckyMultiPull).
}

-- Pity (owner decision 2026-12-19) ------------------------------------------------------------
-- Three counters for Gold pulls (free pulls included): Epic or better is guaranteed by pull 50,
-- Legendary or better by pull 100 and the Mythic rod by pull 200. Each counts pulls since that
-- tier (or better) last landed and resets when it does, so a Mythic resets all three and a
-- Legendary resets Legendary and Epic. When several guarantees are due on the same pull the
-- highest wins (the floor is the highest due tier). Was one Epic+ counter at 40.
-- Worst case to the Mythic rod: 200 x 35M = 7B Gold (minus the welcome pull and free pulls);
-- tools/sim/longhorizon.luau checks that this stays a long goal (Mythic rod median >= 8 h).
-- Robux Shrine Blessings keep their own single Epic+ counter (`pity.robuxRod`, Gacha.PityThreshold).
export type PityKey = "epic" | "legendary" | "mythic"
export type PityTier = {
	key: PityKey,
	rarity: Rarity,
	threshold: number, -- the pull that is guaranteed this tier or better
}
-- Highest tier first: the floor check walks this order.
local PITY_TIERS: { PityTier } = {
	{ key = "mythic", rarity = "Mythic", threshold = 200 },
	{ key = "legendary", rarity = "Legendary", threshold = 100 },
	{ key = "epic", rarity = "Epic", threshold = 50 }, -- was 40 (the only counter)
}
Rods.PityTiers = PITY_TIERS

-- Pulls since each tier last landed. A nil counter is not tracked (Robux pulls track Epic only).
export type RodPity = { epic: number, legendary: number?, mythic: number? }

function Rods.NewPity(): RodPity
	return { epic = 0, legendary = 0, mythic = 0 }
end

-- The saved shape (Types.Profile.pity: rod = Epic, rodLegendary, rodMythic) as a RodPity.
function Rods.PityFromSave(saved: { rod: number, rodLegendary: number?, rodMythic: number? }): RodPity
	return { epic = saved.rod, legendary = saved.rodLegendary or 0, mythic = saved.rodMythic or 0 }
end

-- Writes a RodPity back into the saved shape.
function Rods.WritePity(saved: { rod: number, rodLegendary: number?, rodMythic: number? }, pity: RodPity)
	saved.rod = pity.epic
	saved.rodLegendary = pity.legendary or 0
	saved.rodMythic = pity.mythic or 0
end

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

-- Threshold of a pity tier for a table: Gold pulls use PITY_TIERS; a table that tracks only the
-- Epic counter (Robux) uses Gacha.PityThreshold for it.
local function thresholdFor(tier: PityTier, pity: RodPity): number
	if tier.key == "epic" and pity.legendary == nil and pity.mythic == nil then
		return Rods.Gacha.PityThreshold
	end
	return tier.threshold
end

local function counterOf(pity: RodPity, key: PityKey): number?
	if key == "epic" then
		return pity.epic
	elseif key == "legendary" then
		return pity.legendary
	end
	return pity.mythic
end

-- The highest pity tier due on the next pull (nil = none due).
function Rods.DuePity(pity: RodPity): Rarity?
	for _, tier in PITY_TIERS do
		local count = counterOf(pity, tier.key)
		if count ~= nil and count + 1 >= thresholdFor(tier, pity) then
			return tier.rarity
		end
	end
	return nil
end

-- The lowest rarity the next pull can give: the highest due pity tier, else Epic on a guaranteed
-- pull, else `minRarity` (the welcome pull), else nil (every tier).
local function pullFloor(pity: RodPity, guaranteeEpic: boolean?, minRarity: Rarity?): Rarity?
	local due: Rarity? = Rods.DuePity(pity)
	if due then
		return due
	end
	if guaranteeEpic == true then
		local epic: Rarity = "Epic"
		return epic
	end
	return minRarity
end

local function inFloor(candidate: Rarity, floor: Rarity?): boolean
	return floor == nil or Rarities.IsAtLeast(candidate, floor)
end

-- Every tracked counter after a pull of `rarity`: reset when the pull is that tier or better.
function Rods.AdvancePity(pity: RodPity, rarity: Rarity): RodPity
	local function step(count: number?, tierRarity: Rarity): number?
		if count == nil then
			return nil
		end
		return if Rarities.IsAtLeast(rarity, tierRarity) then 0 else count + 1
	end
	return {
		epic = step(pity.epic, "Epic") :: number,
		legendary = step(pity.legendary, "Legendary"),
		mythic = step(pity.mythic, "Mythic"),
	}
end

-- One gacha pull. Returns the rod id and the updated pity counters. `minRarity` (the welcome
-- pull) removes the tiers below it; a due pity removes every tier below the highest due one; a
-- guaranteed pull is Epic or better.
function Rods.RollPull(rng: Random, pity: RodPity, guaranteeEpic: boolean?, minRarity: Rarity?): (string, RodPity)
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
	return def.id, Rods.AdvancePity(pity, rarity)
end

-- Odds of the next pull, from the same weights and pools RollPull uses, so the
-- disclosure can never drift from the roll. When a pity is due only that tier and up remain
-- (or Epic+ on a guaranteed pull), and on the welcome pull only `minRarity` and up.
function Rods.GetPullOdds(pity: RodPity, guaranteeEpic: boolean?, minRarity: Rarity?): { PullOdds }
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

-- A pity table whose next pull is the `rarity` tier's guarantee (for the "pity pull" odds rows).
function Rods.PityDueAt(rarity: Rarity): RodPity
	local pity = Rods.NewPity()
	for _, tier in PITY_TIERS do
		if tier.rarity == rarity then
			if tier.key == "epic" then
				pity.epic = tier.threshold - 1
			elseif tier.key == "legendary" then
				pity.legendary = tier.threshold - 1
			else
				pity.mythic = tier.threshold - 1
			end
		end
	end
	return pity
end

-- Chance (0-1) that an unforced pull is `minimum` or better.
function Rods.ChanceAtLeast(minimum: Rarity): number
	local total, hit = 0, 0
	for _, candidate: Rarity in Rarities.Order do
		if rodsByRarity[candidate] then
			total += GACHA_WEIGHTS[candidate]
			if Rarities.IsAtLeast(candidate, minimum) then
				hit += GACHA_WEIGHTS[candidate]
			end
		end
	end
	return if total > 0 then hit / total else 0
end

-- Chance (0-1) that an unforced pull is Epic or better.
function Rods.EpicPlusChance(): number
	return Rods.ChanceAtLeast("Epic")
end

-- Long-run ("consolidated") rate of `minimum`-or-better per pull with that tier's own pity, as a
-- fraction: the wait is capped at the threshold, so the mean wait is
-- sum_{k=0}^{T-1} (1-p)^k = (1 - (1-p)^T) / p and the rate is its inverse. A lower tier's pity
-- pull can also land this tier (an Epic pity pull is Legendary+ ~24% of the time), so the true
-- rate is a little higher: this is a lower bound, and the odds sheet says "at least".
function Rods.ConsolidatedRate(minimum: Rarity): number
	local p = Rods.ChanceAtLeast(minimum)
	local threshold = Rods.Gacha.PityThreshold
	for _, tier in PITY_TIERS do
		if tier.rarity == minimum then
			threshold = tier.threshold
		end
	end
	if p <= 0 then
		return 1 / threshold
	end
	return p / (1 - (1 - p) ^ threshold)
end

-- Epic+ with the Epic pity (the Robux counter's tier too).
function Rods.ConsolidatedEpicRate(): number
	return Rods.ConsolidatedRate("Epic")
end

-- Pulls left until a tier's guarantee (1 = the next pull is guaranteed). `key` defaults to the
-- Epic counter; a table that does not track `key` returns nil.
function Rods.PullsUntilPity(pity: RodPity, key: PityKey?): number?
	local wanted: PityKey = key or "epic"
	for _, tier in PITY_TIERS do
		if tier.key == wanted then
			local count = counterOf(pity, wanted)
			if count == nil then
				return nil
			end
			return math.max(1, thresholdFor(tier, pity) - count)
		end
	end
	return nil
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
