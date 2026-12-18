--!strict
-- Bait roster, counter prices, the Bait Crate gacha and the Merchant's random deal (GDD §5).
-- Bait is consumed per cast and reshapes the loot table for that cast.
--
-- 2026-12-18 tier pass (owner request; reports/Rod and bait tier rework.md):
--   * Two rules every bait follows, applied below when the module loads so no def can break them:
--       1. Tier perks (Baits.TierPerks): a higher bait rarity always adds more mutation chance,
--          heavier fish and a slower, calmer fish on the reel.
--       2. The floor rule (Baits.FloorFor): a bait of Rare or better never hooks a fish more than
--          one tier below its own rarity (Rare bait: Uncommon or better; Epic: Rare or better;
--          Legendary: Epic or better; Mythic: Legendary or better). The owner caught an Uncommon on
--          the Epic Amethyst Lure, which had a x6 boost but no floor.
--   * Uncommon baits (one per water) fill the gap between 5-Gold Common bait and Rare bait, and the
--     Ember Grotto gets a second Rare bait (Brimstone Beetle).
--   * The chase baits (Epic and up) moved from the Merchant rotation into the Bait Crate, now a real
--     bait gacha (every rarity, pity, flat price, a restocking stock); the Merchant deal is a random
--     Common / Uncommon / Rare bait.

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
	-- Filled from Baits.TierPerks when the module loads (a def may set a larger value):
	weightPowerMult: number?, -- multiplies the rod's weight power for this cast
	mutationBonus: number?, -- relative boost to every mutation chance, multiplied with the rod's
	fishSlow: number?, -- share taken off the hooked fish's speed and dash chance (0.2 = 20% slower)
	-- Filled from Baits.FloorFor when the module loads (the floor rule):
	minRarity: Rarity?, -- floor: tiers below it cannot bite (zeroed in Creatures.GetRarityWeights)
	floorTilt: number?, -- luck exponent applied to the tiers above the floor tier (nil/0 = none)
	price: number?, -- gold per bundle at the Bait Merchant counter; nil = crate and rewards only
	bundle: number, -- units per counter purchase
	description: string,
}

export type TierPerk = {
	mutationBonus: number,
	weightPowerMult: number,
	fishSlow: number,
}

export type CrateEntry = {
	baitId: string,
	amount: number,
	weight: number, -- percent
}

export type CrateOdds = {
	baitId: string,
	amount: number,
	rarity: Rarity,
	pct: number, -- percent; a table's entries sum to 100
}

export type MerchantDeal = {
	baitId: string,
	basePrice: number, -- the counter price of one bundle
	salePrice: number, -- after Baits.Merchant.Discount
	maxBundles: number, -- per player per rotation
}

local Baits = {}

-- Rule 1: what each bait rarity adds on top of the bait's own effect. Every step is larger than
-- the last, so Epic and up are the big jumps. Mutation is relative (x(1 + bonus) on every chance,
-- multiplied with the rod's); weight multiplies the rod's weight power (a bigger roll, never past
-- the 6.0x cap); fishSlow is like Fisch's bait Resilience (-50% to +55%) and Stardew's Trap Bobber
-- (-33% drain), kept at or under 25% so a Mythic fish on Mythic bait still fights.
Baits.TierPerks = {
	Common = { mutationBonus = 0, weightPowerMult = 1, fishSlow = 0 },
	Uncommon = { mutationBonus = 0.05, weightPowerMult = 1.05, fishSlow = 0.05 },
	Rare = { mutationBonus = 0.10, weightPowerMult = 1.10, fishSlow = 0.10 },
	Epic = { mutationBonus = 0.20, weightPowerMult = 1.20, fishSlow = 0.15 },
	Legendary = { mutationBonus = 0.35, weightPowerMult = 1.35, fishSlow = 0.20 },
	Mythic = { mutationBonus = 0.50, weightPowerMult = 1.50, fishSlow = 0.25 },
} :: { [Rarity]: TierPerk }

-- Rule 2: a floor bait's tilt (see Creatures.Floor): without it the rod's luck divides out of the
-- tiers above a floor and every rod would see the same split.
Baits.FloorTilt = 0.5

-- The floor rule: Rare-or-better bait never hooks a fish more than one tier below its rarity.
-- Common and Uncommon bait have no floor (one tier below Uncommon is Common, the bottom).
function Baits.FloorFor(rarity: Rarity): Rarity?
	local order = Rarities.Info[rarity].order
	if order < Rarities.Get("Rare").order then
		return nil
	end
	return Rarities.Order[order - 1]
end

Baits.Defs = {
	-- Common: one per water, no effect, refunded when the fish gets away.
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
	VentShrimp = {
		id = "VentShrimp",
		name = "Vent Shrimp",
		rarity = "Common",
		biome = "Thermal",
		luck = 1,
		-- Same price as the other Common baits, so the new water is never priced against a freshly
		-- reset Gold balance (and Common bait is refunded on a lost fish).
		price = 50,
		bundle = 10,
		description = "Balanced Volcanic pool.",
	},
	-- Uncommon (new): one per water. Luck x1.25 (lifts Uncommon and up, never touches Common's
	-- weight) plus the Uncommon tier perks. 2,000 per 10: 200 a cast, between Common (5) and Rare.
	MayflyNymph = {
		id = "MayflyNymph",
		name = "Mayfly Nymph",
		rarity = "Uncommon",
		biome = "Freshwater",
		luck = 1.25,
		price = 2_000,
		bundle = 10,
		description = "Freshwater only. Luck ×1.25.",
	},
	SandFlea = {
		id = "SandFlea",
		name = "Sand Flea",
		rarity = "Uncommon",
		biome = "Saltwater",
		luck = 1.25,
		price = 2_000,
		bundle = 10,
		description = "Saltwater only. Luck ×1.25.",
	},
	TubeWorm = {
		id = "TubeWorm",
		name = "Tube Worm",
		rarity = "Uncommon",
		biome = "Thermal",
		luck = 1.25,
		price = 2_000,
		bundle = 10,
		description = "Volcanic only. Luck ×1.25.",
	},
	-- Rare: one rarity bait and one mutation bait per water, all with an Uncommon floor (rule 2).
	GlowingFirefly = {
		id = "GlowingFirefly",
		name = "Glowing Firefly",
		rarity = "Rare",
		biome = "Freshwater",
		luck = 1,
		-- Was Epic & Legendary x2 with no floor. The new Uncommon floor already doubles every tier
		-- above Common, so the boost drops to x1.5 (Epic 9.4% -> 14.6% on the starter rod).
		rarityMultipliers = { Epic = 1.5, Legendary = 1.5 },
		price = 40_000, -- was 15_000 (Rare prices: reports/Rod and bait tier rework.md; economy.luau 6d)
		bundle = 5,
		description = "Freshwater only. Epic & Legendary ×1.5.",
	},
	SquidInkCapsule = {
		id = "SquidInkCapsule",
		name = "Squid Ink Capsule",
		rarity = "Rare",
		biome = "Saltwater",
		luck = 1,
		mutationAffinity = { Bioluminescent = 2 },
		unlocksMutations = { Bioluminescent = true },
		price = 40_000, -- was 15_000
		bundle = 5,
		description = "Saltwater only. Bioluminescent ×2, even in daylight.",
	},
	MineralGeode = {
		id = "MineralGeode",
		name = "Mineral Geode",
		rarity = "Rare",
		biome = "Thermal",
		luck = 1,
		-- The vents' minerals: 2x Golden (3% -> 6% of catches) plus a weight floor.
		mutationAffinity = { Golden = 2 },
		minWeightRatio = 1.25,
		price = 40_000, -- was 15_000, the same as the other Rare baits
		bundle = 5,
		description = "Volcanic only. Golden ×2, weight at least ×1.25.",
	},
	-- New (2026-12-18, owner request): the Ember Grotto's rarity bait, the Thermal match for
	-- Glowing Firefly. It leans on the top end (Legendary & Mythic) where Firefly leans on Epic, so
	-- the two are not the same bait in two waters. Name checked against other fishing games' items:
	-- reports/Rod and bait tier rework.md (no Magma / Obsidian / Coal / Ember Berries).
	BrimstoneBeetle = {
		id = "BrimstoneBeetle",
		name = "Brimstone Beetle",
		rarity = "Rare",
		biome = "Thermal",
		luck = 1,
		rarityMultipliers = { Legendary = 2, Mythic = 2 },
		price = 40_000,
		bundle = 5,
		description = "Volcanic only. Legendary & Mythic ×2.",
	},
	-- Chase baits (any water). Supply is the Bait Crate (a capped stock, Baits.Crate) and rewards,
	-- never the counter. They are never refunded after a lost fish (Rarities.RefundsLostFishBait)
	-- because the bite reveals the rarity.
	AmethystLure = {
		id = "AmethystLure",
		name = "Amethyst Lure",
		rarity = "Epic",
		luck = 1,
		-- Was x6 on Rare+ with no floor, so a Common or Uncommon could still bite (owner report).
		-- With the Rare floor the old x6 would apply to every tier left and divide out; the tilt
		-- lets the rod lift Epic and up instead (Rare 74 / Epic 19 / Legendary 6.4 / Mythic 1.1% on
		-- the starter rod, with the Rare lean below). Rare x1.5 keeps it the Rare-heavy chase bait: without it, at Luck 20+ its
		-- Epic share caught up with the Phoenix Ember's (economy.luau 6c ladder check).
		rarityMultipliers = { Rare = 1.5 },
		bundle = 5,
		description = "Any water. Only Rare or better can bite.",
	},
	PhoenixEmber = {
		id = "PhoenixEmber",
		name = "Phoenix Ember",
		rarity = "Legendary",
		luck = 1,
		-- Only Epic or better can bite (71 / 24 / 4% on the starter rod), the floor rule's own value.
		bundle = 1,
		description = "Any water. Only Epic or better can bite. Better rods lift Legendary & Mythic.",
	},
	StarlightRoe = {
		id = "StarlightRoe",
		name = "Starlight Roe",
		rarity = "Mythic",
		luck = 1,
		-- Only Legendary or Mythic can bite (85 / 15% on the starter rod, 74 / 26% on Chronos).
		-- Weight power x1.5 is the Mythic tier perk (it was this bait's own stat before the tier pass).
		minWeightRatio = 1.5,
		mutationAffinity = { VoidTouched = 2 },
		unlocksMutations = { VoidTouched = true },
		bundle = 1,
		description = "Any water. Only Legendary or Mythic can bite. Heavier catches, Void-Touched ×2.",
	},
} :: { [string]: BaitDef }

-- Apply the two rules to every def (a def may only ask for more than its tier gives).
for _, def in Baits.Defs do
	local perk = Baits.TierPerks[def.rarity]
	def.weightPowerMult = math.max(def.weightPowerMult or 1, perk.weightPowerMult)
	def.mutationBonus = math.max(def.mutationBonus or 0, perk.mutationBonus)
	def.fishSlow = math.max(def.fishSlow or 0, perk.fishSlow)
	local floor: Rarity? = Baits.FloorFor(def.rarity)
	if floor then
		def.minRarity = floor
		def.floorTilt = def.floorTilt or Baits.FloorTilt
	end
end

Baits.DisplayOrder = {
	"Earthworm",
	"KrillPaste",
	"VentShrimp",
	"MayflyNymph",
	"SandFlea",
	"TubeWorm",
	"GlowingFirefly",
	"SquidInkCapsule",
	"MineralGeode",
	"BrimstoneBeetle",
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

-- Bait Crate: the bait gacha. Every rarity, the same flat price every time, a pity, and a stock
-- that restocks with the Merchant rotation.
--   * Price: flat 500k (was 20k for Common 70% / Rare 30%, no chase bait). ~80 s of income at
--     minute 15, ~17 s at hour 1, ~2 s at hour 4 (longhorizon medians).
--   * Odds: chase baits 7% (Amethyst 5, Phoenix 1.6, Roe 0.4); pity: an Epic-or-better bait at the
--     latest on the PityThreshold-th crate. Consolidated chase rate ~9.1% a crate.
--   * Stock: a flat price cannot throttle a Gold faucet once income grows (the crate was kept free
--     of chase bait for exactly that: reports/Epic and Legend bait design.md), so each player can
--     open StockPerRotation crates per 15-minute rotation (60 an hour, shown with its restock
--     timer). That caps chase supply at ~7.8 Amethyst Lure, ~1.25 Phoenix Ember and ~0.31 Starlight
--     Roe an hour per player, the same as the old Merchant rotation (10 / 1.33 / 0.33) and under the
--     sweep's ceilings (20 / 4 / 1; economy.luau section 6c).
--   * No Thermal bait in the crate: every player can open it, and the Ember Grotto opens at Tide 1.
Baits.Crate = {
	Cost = 500_000, -- was 20_000
	PityThreshold = 20,
	PityMinRarity = "Epic", -- display copy of CRATE_PITY_MIN below
	StockPerRotation = 15,
	MultiCount = 10,
	Entries = {
		{ baitId = "Earthworm", amount = 20, weight = 21 },
		{ baitId = "KrillPaste", amount = 20, weight = 21 },
		{ baitId = "MayflyNymph", amount = 10, weight = 15 },
		{ baitId = "SandFlea", amount = 10, weight = 15 },
		{ baitId = "GlowingFirefly", amount = 4, weight = 10.5 },
		{ baitId = "SquidInkCapsule", amount = 4, weight = 10.5 },
		{ baitId = "AmethystLure", amount = 2, weight = 5 },
		{ baitId = "PhoenixEmber", amount = 1, weight = 1.6 },
		{ baitId = "StarlightRoe", amount = 1, weight = 0.4 },
	} :: { CrateEntry },
}

-- Random featured deal at the Bait Merchant: every 15 minutes a new Common, Uncommon or Rare bait
-- at 20% off (owner request 2026-12-18: randomized over every rarity, Rare at most). The tier is
-- rolled first (TierWeights), then a bait of that tier uniformly; the previous rotation's bait is
-- never repeated. The roll is seeded by the rotation number, so every server and player sees the
-- same deal; a player who cannot fish the Ember Grotto yet gets the same tier's bait from another
-- water instead. Gold only (no Robux), and the timer is the real rotation (no fake urgency).
-- Was a fixed 12-entry list that also carried the chase baits (now in the crate).
Baits.Merchant = {
	RotationSeconds = 15 * 60,
	Discount = 0.20,
	-- Research suggestion 60 / 30 / 10 (Grow a Garden-style restock weights): a Rare deal about
	-- every 2.5 h of rotations.
	TierWeights = { Common = 60, Uncommon = 30, Rare = 10 } :: { [Rarity]: number },
	MaxBundles = { Common = 5, Uncommon = 4, Rare = 3 } :: { [Rarity]: number }, -- per player per rotation
	Seed = 7_340_011, -- mixes the rotation number into the roll's seed
	-- Rotations replayed to find the previous deal (see GetMerchantDeal); 16 x 15 min = 4 h.
	ReplayWindow = 16,
}

-- Tiers the Merchant can roll, in order (typed so the analyzer keeps the union).
local MERCHANT_TIERS: { Rarity } = { "Common", "Uncommon", "Rare" }
Baits.MerchantTiers = MERCHANT_TIERS

function Baits.MerchantSalePrice(basePrice: number): number
	return math.floor(basePrice * (1 - Baits.Merchant.Discount) + 0.5)
end

function Baits.Get(baitId: string): BaitDef?
	return Baits.Defs[baitId]
end

-- A chase bait is Epic or better: crate and rewards only, never the one-tap "fix it" suggestion
-- after a bait mismatch, and never the Club's daily bait.
function Baits.IsChaseBait(def: BaitDef): boolean
	return Rarities.IsAtLeast(def.rarity, "Epic")
end

function Baits.IsCompatible(baitId: string, biome: Biome): boolean
	local def = Baits.Defs[baitId]
	return def ~= nil and (def.biome == nil or def.biome == biome)
end

-- Bait Crate ----------------------------------------------------------------------------------

-- (A typed local: a union-typed table field would widen to string.)
local CRATE_PITY_MIN: Rarity = "Epic"

local function crateRarity(entry: CrateEntry): Rarity
	local def = Baits.Defs[entry.baitId]
	return if def then def.rarity else "Common"
end

-- True when the next crate is the pity crate (Epic-or-better bait only).
function Baits.IsCratePity(pity: number): boolean
	return pity + 1 >= Baits.Crate.PityThreshold
end

-- Crate odds as percentages (summing to 100), from the same entries and floor RollCrate uses.
-- `pity` = crates since the last Epic-or-better bait; on the pity crate only those remain.
function Baits.GetCrateOdds(pity: number?): { CrateOdds }
	local forced = Baits.IsCratePity(pity or 0)
	local total = 0
	for _, entry in Baits.Crate.Entries do
		if not forced or Rarities.IsAtLeast(crateRarity(entry), CRATE_PITY_MIN) then
			total += entry.weight
		end
	end
	local odds: { CrateOdds } = {}
	for _, entry in Baits.Crate.Entries do
		local rarity: Rarity = crateRarity(entry)
		if not forced or Rarities.IsAtLeast(rarity, CRATE_PITY_MIN) then
			table.insert(odds, {
				baitId = entry.baitId,
				amount = entry.amount,
				rarity = rarity,
				pct = entry.weight / total * 100,
			})
		end
	end
	return odds
end

-- One crate. Returns the entry and the updated pity counter.
function Baits.RollCrate(rng: Random, pity: number): (CrateEntry, number)
	local forced = Baits.IsCratePity(pity)
	local candidates: { CrateEntry } = {}
	local weights: { number } = {}
	for _, entry in Baits.Crate.Entries do
		if not forced or Rarities.IsAtLeast(crateRarity(entry), CRATE_PITY_MIN) then
			table.insert(candidates, entry)
			table.insert(weights, entry.weight)
		end
	end
	local entry = candidates[Weighted.PickIndex(rng, weights)]
	local newPity = if Rarities.IsAtLeast(crateRarity(entry), CRATE_PITY_MIN) then 0 else pity + 1
	return entry, newPity
end

-- Chance (0-1) that an unforced crate holds Epic-or-better bait.
function Baits.CrateChaseChance(): number
	local total, chase = 0, 0
	for _, entry in Baits.Crate.Entries do
		total += entry.weight
		if Rarities.IsAtLeast(crateRarity(entry), CRATE_PITY_MIN) then
			chase += entry.weight
		end
	end
	return if total > 0 then chase / total else 0
end

-- Long-run Epic-or-better rate per crate with pity: p / (1 - (1 - p)^T).
function Baits.ConsolidatedCrateChaseRate(): number
	local p = Baits.CrateChaseChance()
	local threshold = Baits.Crate.PityThreshold
	if p <= 0 then
		return 1 / threshold
	end
	return p / (1 - (1 - p) ^ threshold)
end

-- Merchant deal -------------------------------------------------------------------------------

-- Baits of `tier` the Merchant can feature (they all have a counter price), in display order.
local function merchantCandidates(tier: Rarity, thermalOpen: boolean): { string }
	local ids: { string } = {}
	for _, id in Baits.DisplayOrder do
		local def = Baits.Defs[id]
		if def.rarity == tier and def.price ~= nil and (thermalOpen or def.biome ~= "Thermal") then
			table.insert(ids, id)
		end
	end
	return ids
end

-- The rotation's roll for every player (`thermalOpen` = true): tier first, then a bait of it.
local function rollRotation(rotationId: number, avoid: string?): (Rarity, number, string)
	local rng = Random.new(rotationId * 1_000_003 + Baits.Merchant.Seed)
	local weights: { number } = {}
	for index, tier: Rarity in MERCHANT_TIERS do
		weights[index] = Baits.Merchant.TierWeights[tier]
	end
	local tier: Rarity = MERCHANT_TIERS[Weighted.PickIndex(rng, weights)]
	local pool = merchantCandidates(tier, true)
	local pick = rng:NextInteger(1, #pool)
	if pool[pick] == avoid and #pool > 1 then
		-- Never the same bait twice in a row: step to the next bait of the tier.
		pick = pick % #pool + 1
	end
	return tier, pick, pool[pick]
end

-- The deal of rotation `rotationId` for a player who can (`thermalOpen`) or cannot fish the
-- Ember Grotto yet. Deterministic: the same inputs always give the same deal.
function Baits.GetMerchantDeal(rotationId: number, thermalOpen: boolean): MerchantDeal
	-- Replay the last few rotations so "never the same bait twice in a row" holds against the
	-- deal that was really shown, not just the previous raw roll. Two replays that start at
	-- different points agree as soon as one rotation's roll differs from both chains' previous
	-- bait, so a short window gives every server and every call the same chain.
	local previous: string? = nil
	for past = rotationId - Baits.Merchant.ReplayWindow, rotationId - 1 do
		local _, _, shown = rollRotation(past, previous)
		previous = shown
	end
	local tier: Rarity, pick: number, baitId: string = rollRotation(rotationId, previous)
	if not thermalOpen and Baits.Defs[baitId].biome == "Thermal" then
		-- Same tier from a water the player can fish, picked from the same roll.
		local pool = merchantCandidates(tier, false)
		baitId = pool[(pick - 1) % #pool + 1]
	end
	local def = Baits.Defs[baitId]
	local basePrice = def.price or 0
	return {
		baitId = baitId,
		basePrice = basePrice,
		salePrice = Baits.MerchantSalePrice(basePrice),
		maxBundles = Baits.Merchant.MaxBundles[def.rarity] or 1,
	}
end

return Baits
