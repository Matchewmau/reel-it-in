--!strict
-- Bait roster, merchant prices and the Bait Crate gacha (GDD §5).
-- Bait is consumed per cast and reshapes the loot table for that cast.

local Types = require(script.Parent.Parent.Types)
local Weighted = require(script.Parent.Parent.Util.Weighted)
local Rarities = require(script.Parent.Rarities)

type Rarity = Types.Rarity
type Biome = Types.Biome
type MutationId = Types.MutationId

export type BaitDef = {
	id: string,
	name: string,
	rarity: Rarity,
	biome: Biome?, -- nil = works in any water
	luck: number, -- luck multiplier
	rarityMultipliers: { [Rarity]: number }?,
	mutationAffinity: { [MutationId]: number }?,
	unlocksMutations: { [MutationId]: boolean }?,
	minWeightRatio: number?, -- guaranteed minimum weight roll
	weightPowerMult: number?, -- multiplies the rod's weight power for this cast (Starlight Roe 1.5)
	minRarity: Rarity?, -- floor: tiers below it cannot bite (zeroed in Creatures.GetRarityWeights)
	floorTilt: number?, -- luck exponent applied to the tiers above the floor tier (nil/0 = none)
	price: number?, -- gold per bundle at the Bait Merchant; nil = no counter sale (deals and rewards only)
	bundle: number, -- units per merchant purchase
	description: string,
}

export type MerchantPoolEntry = {
	baitId: string,
	basePrice: number, -- regular price per bundle
	maxBundles: number?, -- per player per rotation; nil = Baits.Merchant.MaxBundles
}

export type CrateEntry = {
	baitId: string,
	amount: number,
	weight: number, -- percent
}

local Baits = {}

Baits.Defs = {
	Earthworm = {
		id = "Earthworm",
		name = "Earthworm",
		rarity = "Common",
		biome = "Freshwater",
		luck = 1,
		price = 50,
		bundle = 10,
		description = "Balanced Freshwater pool.",
	},
	KrillPaste = {
		id = "KrillPaste",
		name = "Krill Paste",
		rarity = "Common",
		biome = "Saltwater",
		luck = 1,
		price = 50,
		bundle = 10,
		description = "Balanced Saltwater pool.",
	},
	GlowingFirefly = {
		id = "GlowingFirefly",
		name = "Glowing Firefly",
		rarity = "Rare",
		biome = "Freshwater",
		luck = 1,
		rarityMultipliers = { Epic = 2, Legendary = 2 },
		price = 15_000,
		bundle = 5,
		description = "Freshwater only. Epic & Legendary ×2.",
	},
	SquidInkCapsule = {
		id = "SquidInkCapsule",
		name = "Squid Ink Capsule",
		rarity = "Rare",
		biome = "Saltwater",
		luck = 1,
		mutationAffinity = { Bioluminescent = 2 },
		unlocksMutations = { Bioluminescent = true },
		price = 15_000,
		bundle = 5,
		description = "Saltwater only. Bioluminescent ×2, even in daylight.",
	},
	-- Thermal (the Ember Grotto, plan 3.2). Counter-only: they are not in the crate or the
	-- Merchant rotation, which every player sees, because the Ember Grotto opens only after
	-- a Tide Reset and a run-1 player would be rolling or offered bait they cannot use.
	VentShrimp = {
		id = "VentShrimp",
		name = "Vent Shrimp",
		rarity = "Common",
		biome = "Thermal",
		luck = 1,
		-- Same price as the other Common baits, so the new water is never priced
		-- against a freshly reset Gold balance (and Common bait is refunded on a lost fish).
		price = 50,
		bundle = 10,
		description = "Balanced Volcanic pool.",
	},
	MineralGeode = {
		id = "MineralGeode",
		name = "Mineral Geode",
		rarity = "Rare",
		biome = "Thermal",
		luck = 1,
		-- The vents' minerals: 2x Golden (3% -> 6% of catches) plus a weight floor. Golden
		-- is the one "Always" mutation no bait boosted yet, and 2x keeps it under Albino's 8%.
		mutationAffinity = { Golden = 2 },
		minWeightRatio = 1.25,
		price = 15_000, -- same as the other Rare baits
		bundle = 5,
		description = "Volcanic only. Golden ×2, weight at least ×1.25.",
	},
	-- Chase baits (any water). Three steps of one ladder, none strictly better than the other
	-- two: Amethyst Lure is the only one that lifts Rare, Phoenix Ember the strongest at Epic,
	-- Starlight Roe the strongest at Legendary and Mythic. The ladder is carried by supply
	-- (Merchant deals and rewards only, never the counter or the crate: reports/Epic and Legend
	-- bait design.md), not by the odds alone. They are never refunded after a lost fish
	-- (Rarities.RefundsLostFishBait) because the bite reveals the rarity.
	AmethystLure = {
		id = "AmethystLure",
		name = "Amethyst Lure",
		rarity = "Epic",
		luck = 1,
		-- x6 on Rare+ (Rare ~39%, Epic+ 21%, Legendary+ 6% on the starter rod; Epic+ 41% on Chronos).
		-- No floor, so the equipped rod's luck still scales every tier by itself.
		rarityMultipliers = { Rare = 6, Epic = 6, Legendary = 6, Mythic = 6 },
		bundle = 5,
		description = "Any water. Rare, Epic, Legendary & Mythic ×6.",
	},
	PhoenixEmber = {
		id = "PhoenixEmber",
		name = "Phoenix Ember",
		rarity = "Legendary",
		luck = 1,
		-- Only Epic or better can bite (71 / 24 / 4% on the starter rod). The tilt puts the rod
		-- back in the roll: without it Epic, Legendary and Mythic all scale by luck^1 and the
		-- split would be identical on every rod.
		minRarity = "Epic",
		floorTilt = 0.5,
		bundle = 1,
		description = "Any water. Only Epic or better can bite. Better rods lift Legendary & Mythic.",
	},
	StarlightRoe = {
		id = "StarlightRoe",
		name = "Starlight Roe",
		rarity = "Mythic",
		luck = 1,
		-- Only Legendary or Mythic can bite (85 / 15% on the starter rod, 74 / 26% on Chronos).
		-- Was Mythic x4 (1.2% Mythic on the starter rod, worse than Glowing Firefly at Epic+).
		minRarity = "Legendary",
		floorTilt = 0.5,
		-- "Higher quality base": weight power x1.5 on top of the 1.5x minimum (mean ratio 2.66 -> 3.26
		-- on the starter rod) and it still stacks with the rod's own Weight stat.
		weightPowerMult = 1.5,
		minWeightRatio = 1.5,
		-- Void-Touched: unlocked (Chronos already unlocks it) and doubled, the same x2 step as
		-- Squid Ink Capsule and Mineral Geode (0.5% -> 1.0% on the starter rod).
		mutationAffinity = { VoidTouched = 2 },
		unlocksMutations = { VoidTouched = true },
		bundle = 1,
		description = "Any water. Only Legendary or Mythic can bite. Heavier catches, Void-Touched ×2.",
	},
} :: { [string]: BaitDef }

Baits.DisplayOrder = {
	"Earthworm",
	"KrillPaste",
	"VentShrimp",
	"GlowingFirefly",
	"SquidInkCapsule",
	"MineralGeode",
	"AmethystLure",
	"PhoenixEmber",
	"StarlightRoe",
}

-- New players can fish both starting biomes immediately (the Ember Grotto opens later).
Baits.Starter = { Earthworm = 25, KrillPaste = 25 } :: { [string]: number }
Baits.DefaultEquipped = "Earthworm"

-- Casting with no usable bait is allowed (so nobody can soft-lock at 0 gold),
-- but at a luck penalty.
Baits.NoBaitLuck = 0.75

Baits.Crate = {
	Cost = 20_000,
	-- Published odds (percent). Shown in the shop UI. No chase bait (Amethyst Lure, Phoenix Ember,
	-- Starlight Roe) is in the crate: it is a 20k-Gold faucet (10 pulls per 0.3 s), and Starlight
	-- Roe at 2% was already ~100 Roe an hour at hour-1 income, which a Legendary floor turns into
	-- a Gold-for-Mythic button. Their supply is the Merchant rotation and rewards (the 2% went to
	-- the other four entries).
	Entries = {
		{ baitId = "Earthworm", amount = 12, weight = 35 }, -- was 34
		{ baitId = "KrillPaste", amount = 12, weight = 35 }, -- was 34
		{ baitId = "GlowingFirefly", amount = 4, weight = 15 },
		{ baitId = "SquidInkCapsule", amount = 4, weight = 15 },
	} :: { CrateEntry },
}

-- Featured deal at the Bait Merchant: one non-starter bait at a discount, on a
-- deterministic rotation every player sees at the same time. Gold only (no Robux).
Baits.Merchant = {
	RotationSeconds = 15 * 60,
	Discount = 0.20,
	MaxBundles = 3, -- per player per rotation (a pool entry's maxBundles overrides it)
	-- Regular price per bundle of each featured bait, one entry per 15-minute rotation (a 3-hour
	-- cycle). Baits sold at the counter use their counter price (the sim checks they match); the
	-- chase baits have no counter price, so theirs is set here. A longer pool lengthens each
	-- bait's gap, so rarity is expressed by frequency: per player and hour the caps below allow
	-- at most Amethyst Lure 10 units, Phoenix Ember 1.33, Starlight Roe 0.33 before rewards
	-- (the sim's safe ceilings are 20 / 4 / 1; reports/Epic and Legend bait design.md).
	-- Prices (after the 20% discount) are 12k per Amethyst Lure, 100k per Phoenix Ember and
	-- 640k per Starlight Roe: 0.86x / 1.16x / 2.0x the extra Appraiser value of one cast on the
	-- starter rod. Flat prices decay against income, so the stock cap is the real throttle.
	Pool = {
		{ baitId = "GlowingFirefly", basePrice = 15_000 },
		{ baitId = "SquidInkCapsule", basePrice = 15_000 },
		{ baitId = "AmethystLure", basePrice = 75_000, maxBundles = 2 },
		{ baitId = "GlowingFirefly", basePrice = 15_000 },
		{ baitId = "PhoenixEmber", basePrice = 125_000, maxBundles = 2 },
		{ baitId = "SquidInkCapsule", basePrice = 15_000 },
		{ baitId = "AmethystLure", basePrice = 75_000, maxBundles = 2 },
		{ baitId = "GlowingFirefly", basePrice = 15_000 },
		{ baitId = "StarlightRoe", basePrice = 800_000, maxBundles = 1 }, -- was 50_000 (x3 per player per rotation)
		{ baitId = "SquidInkCapsule", basePrice = 15_000 },
		{ baitId = "AmethystLure", basePrice = 75_000, maxBundles = 2 },
		{ baitId = "PhoenixEmber", basePrice = 125_000, maxBundles = 2 },
	} :: { MerchantPoolEntry },
}

function Baits.MerchantSalePrice(basePrice: number): number
	return math.floor(basePrice * (1 - Baits.Merchant.Discount) + 0.5)
end

function Baits.Get(baitId: string): BaitDef?
	return Baits.Defs[baitId]
end

-- A chase bait forces or hugely lifts the top tiers (a floor, or Epic rarity and above). Those are
-- never the one-tap "fix it" suggestion after a bait mismatch, and never the Club's daily bait.
function Baits.IsChaseBait(def: BaitDef): boolean
	return def.minRarity ~= nil or Rarities.IsAtLeast(def.rarity, "Epic")
end

function Baits.IsCompatible(baitId: string, biome: Biome): boolean
	local def = Baits.Defs[baitId]
	return def ~= nil and (def.biome == nil or def.biome == biome)
end

-- Crate odds as percentages (summing to 100), from the same entries RollCrate uses.
function Baits.GetCrateOdds(): { { baitId: string, amount: number, pct: number } }
	local total = 0
	for _, entry in Baits.Crate.Entries do
		total += entry.weight
	end
	local odds: { { baitId: string, amount: number, pct: number } } = {}
	for _, entry in Baits.Crate.Entries do
		table.insert(odds, { baitId = entry.baitId, amount = entry.amount, pct = entry.weight / total * 100 })
	end
	return odds
end

function Baits.RollCrate(rng: Random): CrateEntry
	return Weighted.Pick(rng, Baits.Crate.Entries, function(entry: CrateEntry): number
		return entry.weight
	end)
end

return Baits
