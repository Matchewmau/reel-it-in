--!strict
-- Phase 3.1 "Tide Reset" prestige (reports/Reel It In improvement plan.md, item 3.1).
--
-- Once a player owns every Gold pond slot, they may let the tide go out: Gold, pond
-- slots and every creature reset, and they are paid Tide Pearls from the Gold they
-- earned during the run. Pearls buy permanent multipliers, and Tide level 1 opens the
-- third biome. The point is the plan's: Phase 1.4 made slot 8 a wall at ~2.5 h, and a
-- reset turns the wall into a loop that is faster every time without getting trivial.
--
--   Reward     Pearls = floor((lifetime Gold since the reset / Unit) ^ Exponent)
--   Upgrades   cost(level) = BaseCost x CostGrowth ^ level (rounded), up to MaxLevel
--   Effects    every multiplier the game applies goes through Prestige.GetMultiplier
--
-- Every number here is checked and simulated by tools/sim/prestige.luau (run from
-- tools/sim/economy.luau). Re-run it after changing any value here or any Gold value.
--
-- Pure module: the server (PrestigeService, PondService, FishingService, TravelService)
-- and the client (Tide page, sell prices) both read it.

local Types = require(script.Parent.Parent.Types)
local PondConfig = require(script.Parent.PondConfig)

type PrestigeState = Types.PrestigeState
type CreatureInstance = Types.CreatureInstance

-- What an upgrade changes. Every key is a multiplier that starts at 1:
--   PondIncome    pond Gold/sec (and so everything paid in "seconds of income")
--   SellPrice     Appraiser and backpack-full sale prices
--   OfflineRate   PondConfig.Offline.Rate (the share of income paid while away)
--   OfflineCap    PondConfig.Offline.MaxSeconds (how long away still pays)
--   ReelZone      reel catch-zone width; still capped by Rarities.MaxZoneSize
export type EffectKey = "PondIncome" | "SellPrice" | "OfflineRate" | "OfflineCap" | "ReelZone"

export type UpgradeEffect = {
	key: EffectKey,
	perLevel: number, -- added to the multiplier per level (0.1 = +10%)
}

export type UpgradeDef = {
	id: string,
	name: string,
	description: string, -- what one level does, in plain words
	effects: { UpgradeEffect },
	maxLevel: number,
	baseCost: number, -- Pearls for level 1
	costGrowth: number, -- x per level already bought
}

local Prestige = {}

Prestige.CurrencyName = "Tide Pearls"
Prestige.CurrencySingular = "Tide Pearl"

-- Reward curve -------------------------------------------------------------------------
-- A square root (AdVenture Capitalist's angel formula; Pecorella, "The Math of Idle
-- Games III"): doubling the Pearls takes 4x the Gold, so a longer run always pays more
-- but the extra hours pay less and less, which is what makes resetting a decision.
-- A cube root (Cookie Clicker, 8x the Gold per doubling) was the other option; it pays
-- so little for a longer run that waiting past the requirement stops being worth it, and
-- sqrt keeps that a real choice. Unit = 1M Gold: the first reset (slot 8 owned + 30 min,
-- ~470M Gold earned, ~2.8 h in tools/sim/prestige.luau) pays ~21 Pearls, enough for four
-- upgrade levels, and Pearls stay small whole numbers in the UI.
Prestige.Reward = {
	Unit = 1_000_000,
	Exponent = 0.5,
}

-- Requirement --------------------------------------------------------------------------
-- Own every Gold pond slot (slot 8: 257M Gold, ~2.5 h on run 1 in longhorizon.luau). The
-- reset is the answer to that wall, so it is not offered before the wall is climbed, and
-- it cannot be farmed by resetting early: a run must buy slots 4-8 again every time.
-- Pass slots (Robux) don't count and are never taken away.
Prestige.Requirement = {
	GoldSlots = PondConfig.MaxGoldSlots,
}

-- Two-step confirm on the client (the button arms, a second tap within this window resets).
Prestige.ConfirmWindowSeconds = 6
-- Server rate limit between reset requests (a reset is rare; this only stops spam).
Prestige.ResetCooldownSeconds = 5

-- Third biome ----------------------------------------------------------------------------
-- Tide level needed to fish in (and fast-travel to) a biome / Travel destination. Keys are
-- biome ids, which are also Travel destination ids. String-keyed so the gate compiles before
-- "Thermal" (the hot springs, plan 3.2) joins Types.Biome. Unlisted ids are always open.
Prestige.BiomeUnlocks = {
	Thermal = 1,
} :: { [string]: number }

-- Upgrades ------------------------------------------------------------------------------
-- Rationale for the set (Economy Designer: every value has a reason):
--   * Income and sell price are what make the next run faster; they compound with rods
--     and the Index, which a reset keeps.
--   * Offline pay helps the D8-28 returning player the plan targets; capped so idling
--     never beats playing (rate stays well under the 100% of active play).
--   * Reel zone is feel, not odds: it is clamped by Rarities.MaxZoneSize like every
--     other zone bonus, and the anti-cheat minimum reel time does not depend on it.
--   * No Luck upgrade. Permanent Luck already has two capped budgets (Index up to +50%,
--     MutationIndex.PermanentLuckCap; friends/party + ride-along up to x1.495, under a
--     Rare rod's x1.5, Config/Social). A third multiplier on top would push Mythic odds
--     past what the rod ladder is priced for, and the rod gacha would lose its meaning.
-- Costs grow 1.5x per level, so each level costs about as much as the last two put
-- together. A reset pays ~21-27 Pearls (sim), so each reset buys one or two income levels
-- and the lines stay open for many resets instead of being maxed after the second.
-- Sim (tools/sim/prestige.luau, 100 players x 6 runs, seeds 1-3): run 1 reaches slot 8 at
-- 2.3-2.5 h; run 2 at ~1.07 h (ratio 0.42-0.47; 0.52 with Pearls unspent: kept rods and
-- Index Luck do most of it); runs 3-6 at ~54-60 min. First pass (+15% income, +20% sell,
-- 1.6x growth) put run 2 at ~0.42 with Pearls doing twice as much as now.
Prestige.Upgrades = {
	{
		id = "RisingTide",
		name = "Rising Tide",
		description = "+10% pond Gold/sec",
		effects = { { key = "PondIncome", perLevel = 0.10 } },
		maxLevel = 25,
		baseCost = 3,
		costGrowth = 1.5,
	},
	{
		id = "AppraisersFavour",
		name = "Appraiser's Favour",
		description = "+10% sell price at the Appraiser",
		effects = { { key = "SellPrice", perLevel = 0.10 } },
		maxLevel = 10,
		baseCost = 3,
		costGrowth = 1.5,
	},
	{
		id = "StillWaters",
		name = "Still Waters",
		description = "+5% offline pay rate and +30 min offline time",
		-- 25% -> 50% of income for up to 2 h -> 4.5 h at level 5 (PondConfig.Offline).
		effects = {
			{ key = "OfflineRate", perLevel = 0.20 }, -- 0.25 x (1 + 0.2 x 5) = 0.50
			{ key = "OfflineCap", perLevel = 0.25 }, -- 2 h x (1 + 0.25 x 5) = 4.5 h
		},
		maxLevel = 5,
		baseCost = 4,
		costGrowth = 1.8,
	},
	{
		id = "SteadyHands",
		name = "Steady Hands",
		description = "+5% reel catch zone (capped like every zone bonus)",
		effects = { { key = "ReelZone", perLevel = 0.05 } },
		maxLevel = 4,
		baseCost = 3,
		costGrowth = 1.8,
	},
} :: { UpgradeDef }

local upgradesById: { [string]: UpgradeDef } = {}
for _, def in Prestige.Upgrades do
	upgradesById[def.id] = def
end

-- State ------------------------------------------------------------------------------------

function Prestige.Default(): PrestigeState
	return {
		level = 0,
		currency = 0,
		lifetimeSinceReset = 0,
		upgrades = {},
		totalCurrencyEarned = 0,
		lastResetAt = 0,
	}
end

local function cleanNumber(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return math.max(0, value)
end

-- Repairs a saved (or missing) prestige table in place and returns it. Saves from before
-- Phase 3.1 have none: `lifetimeFallback` (the profile's lifetime Gold earned) seeds
-- lifetimeSinceReset, so existing players' first run counts everything they have earned.
function Prestige.Sanitize(raw: any, lifetimeFallback: number): PrestigeState
	if type(raw) ~= "table" then
		local fresh = Prestige.Default()
		fresh.lifetimeSinceReset = cleanNumber(lifetimeFallback, 0)
		return fresh
	end
	raw.level = math.floor(cleanNumber(raw.level, 0))
	raw.currency = math.floor(cleanNumber(raw.currency, 0))
	raw.lifetimeSinceReset = cleanNumber(raw.lifetimeSinceReset, 0)
	raw.totalCurrencyEarned = math.floor(cleanNumber(raw.totalCurrencyEarned, 0))
	raw.lastResetAt = math.floor(cleanNumber(raw.lastResetAt, 0))
	local upgrades: { [string]: number } = {}
	if type(raw.upgrades) == "table" then
		for id, value in raw.upgrades do
			local def = if type(id) == "string" then upgradesById[id] else nil
			if def then
				local level = math.clamp(math.floor(cleanNumber(value, 0)), 0, def.maxLevel)
				if level > 0 then
					upgrades[id] = level
				end
			end
		end
	end
	raw.upgrades = upgrades
	return raw :: PrestigeState
end

function Prestige.GetLevel(state: PrestigeState?): number
	return if state then state.level else 0
end

function Prestige.GetUpgrade(id: string): UpgradeDef?
	return upgradesById[id]
end

function Prestige.GetUpgradeLevel(state: PrestigeState?, id: string): number
	return if state then (state.upgrades[id] or 0) else 0
end

-- Reward -------------------------------------------------------------------------------------

-- Pearls a reset pays for `lifetimeGold` earned since the last reset.
function Prestige.PearlsFor(lifetimeGold: number): number
	local reward = Prestige.Reward
	if type(lifetimeGold) ~= "number" or lifetimeGold ~= lifetimeGold or lifetimeGold <= 0 then
		return 0
	end
	-- The tiny epsilon keeps exact squares (e.g. 400M -> 20) from flooring to 19.
	return math.floor((lifetimeGold / reward.Unit) ^ reward.Exponent + 1e-9)
end

-- Lifetime Gold at which a reset pays `pearls` (the inverse of PearlsFor), for the
-- "next Pearl at ..." line in the UI.
function Prestige.GoldForPearls(pearls: number): number
	local reward = Prestige.Reward
	return reward.Unit * math.max(0, pearls) ^ (1 / reward.Exponent)
end

-- Whether a player with this many Gold slots may reset, and the requirement in words.
function Prestige.MeetsRequirement(goldSlotsUnlocked: number): (boolean, string)
	local need = Prestige.Requirement.GoldSlots
	return goldSlotsUnlocked >= need, `Own all {need} Gold pond slots`
end

-- Upgrades -------------------------------------------------------------------------------------

-- Pearl price of the next level of `def` for a player who owns `level`; nil at max.
function Prestige.UpgradeCost(def: UpgradeDef, level: number): number?
	if level >= def.maxLevel then
		return nil
	end
	return math.max(1, math.floor(def.baseCost * def.costGrowth ^ math.max(0, level) + 0.5))
end

-- The one place prestige effects are read: 1 + the sum of every owned level's bonus.
-- `state` is profile.prestige on the server or snapshot.prestige on the client; nil = 1.
function Prestige.GetMultiplier(state: { upgrades: { [string]: number } }?, key: EffectKey): number
	if not state then
		return 1
	end
	local multiplier = 1
	for _, def in Prestige.Upgrades do
		local level = state.upgrades[def.id] or 0
		if level > 0 then
			for _, effect in def.effects do
				if effect.key == key then
					multiplier += effect.perLevel * math.min(level, def.maxLevel)
				end
			end
		end
	end
	return multiplier
end

-- Appraiser price of a creature with the SellPrice upgrade (the live Gold event, when one
-- runs, is applied on top by the server).
function Prestige.SellValue(state: { upgrades: { [string]: number } }?, creature: CreatureInstance): number
	return math.max(1, math.floor(PondConfig.SellValue(creature) * Prestige.GetMultiplier(state, "SellPrice")))
end

-- Third biome gate ---------------------------------------------------------------------------

-- Tide level a biome / destination id needs (0 = always open).
function Prestige.BiomeLevel(biome: string): number
	return Prestige.BiomeUnlocks[biome] or 0
end

function Prestige.IsBiomeUnlocked(tideLevel: number, biome: string): boolean
	return tideLevel >= Prestige.BiomeLevel(biome)
end

return Prestige
