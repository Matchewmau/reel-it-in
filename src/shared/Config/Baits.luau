--!strict
-- Bait roster, merchant prices and the Bait Crate gacha (GDD §5).
-- Bait is consumed per cast and reshapes the loot table for that cast.

local Types = require(script.Parent.Parent.Types)
local Weighted = require(script.Parent.Parent.Util.Weighted)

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
	price: number?, -- gold per bundle at the Bait Merchant; nil = crate only
	bundle: number, -- units per merchant purchase
	description: string,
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
		description = "Freshwater only. 2x Epic and Legendary odds.",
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
		description = "Saltwater only. 2x Bioluminescent odds, even in daylight.",
	},
	-- Thermal (the Hot Springs, plan 3.2). Counter-only: they are not in the crate or the
	-- Merchant rotation, which every player sees, because the Hot Springs open only after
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
		description = "Balanced Thermal pool.",
	},
	MineralGeode = {
		id = "MineralGeode",
		name = "Mineral Geode",
		rarity = "Rare",
		biome = "Thermal",
		luck = 1,
		-- The springs' minerals: 2x Golden (3% -> 6% of catches) plus a weight floor. Golden
		-- is the one "Always" mutation no bait boosted yet, and 2x keeps it under Albino's 8%.
		mutationAffinity = { Golden = 2 },
		minWeightRatio = 1.25,
		price = 15_000, -- same as the other Rare baits
		bundle = 5,
		description = "Thermal only. 2x Golden odds and at least 1.25x weight.",
	},
	StarlightRoe = {
		id = "StarlightRoe",
		name = "Starlight Roe",
		rarity = "Mythic",
		luck = 1,
		rarityMultipliers = { Mythic = 4 },
		unlocksMutations = { VoidTouched = true },
		minWeightRatio = 1.5,
		bundle = 1,
		description = "Any water. 4x Mythic odds, minimum 1.5x weight, and a whisper of the Void.",
	},
} :: { [string]: BaitDef }

Baits.DisplayOrder = {
	"Earthworm",
	"KrillPaste",
	"VentShrimp",
	"GlowingFirefly",
	"SquidInkCapsule",
	"MineralGeode",
	"StarlightRoe",
}

-- New players can fish both starting biomes immediately (the Hot Springs open later).
Baits.Starter = { Earthworm = 25, KrillPaste = 25 } :: { [string]: number }
Baits.DefaultEquipped = "Earthworm"

-- Casting with no usable bait is allowed (so nobody can soft-lock at 0 gold),
-- but at a luck penalty.
Baits.NoBaitLuck = 0.75

Baits.Crate = {
	Cost = 20_000,
	-- Published odds (percent). Shown in the shop UI.
	Entries = {
		{ baitId = "Earthworm", amount = 12, weight = 34 },
		{ baitId = "KrillPaste", amount = 12, weight = 34 },
		{ baitId = "GlowingFirefly", amount = 4, weight = 15 },
		{ baitId = "SquidInkCapsule", amount = 4, weight = 15 },
		{ baitId = "StarlightRoe", amount = 1, weight = 2 },
	} :: { CrateEntry },
}

-- Featured deal at the Bait Merchant: one non-starter bait at a discount, on a
-- deterministic rotation every player sees at the same time. Gold only (no Robux).
Baits.Merchant = {
	RotationSeconds = 15 * 60,
	Discount = 0.20,
	MaxBundles = 3, -- per player per rotation
	-- Regular price per bundle of each featured bait. Baits sold at the counter use
	-- their counter price (the sim checks they match); Starlight Roe has no counter
	-- price (crate or featured deal only), so its price is set here.
	Pool = {
		{ baitId = "GlowingFirefly", basePrice = 15_000 },
		{ baitId = "SquidInkCapsule", basePrice = 15_000 },
		{ baitId = "StarlightRoe", basePrice = 50_000 },
	} :: { { baitId: string, basePrice: number } },
}

function Baits.MerchantSalePrice(basePrice: number): number
	return math.floor(basePrice * (1 - Baits.Merchant.Discount) + 0.5)
end

function Baits.Get(baitId: string): BaitDef?
	return Baits.Defs[baitId]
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
