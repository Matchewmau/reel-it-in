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
local Creatures = require(script.Parent.Creatures)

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
-- "Thermal" (the Ember Grotto, plan 3.2) joins Types.Biome. Unlisted ids are always open.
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
-- 2026-12-18 audit (P1-5), guided sim player (tools/sim/model.luau), 40 players, seeds 1-3: run 1
-- reaches slot 8 at 2.0-2.5 h and pays ~56-61 Pearls; run 2 at 0.55-0.84 of run 1 (0.80-1.03 with
-- Pearls unspent: the guide, first-catch and Index Gold are paid in run 1 only, so kept rods help
-- little and Pearls carry the speed-up); runs 3-6 at ~53-80 min. Rising Tide and Appraiser's
-- Favour now grow 1.15x / 1.25x a level so they stay open over ~12 resets.
Prestige.Upgrades = {
	{
		id = "RisingTide",
		name = "Rising Tide",
		description = "+10% pond Gold/sec",
		effects = { { key = "PondIncome", perLevel = 0.10 } },
		maxLevel = 25,
		-- 2026-12-18 audit (P1-5): 4 / x1.15, was 3 / x1.5. At x1.5 level 25 cost ~150k Pearls in
		-- all (unreachable: a reset pays ~60-75 Pearls in the guided sim); now ~850, so the line
		-- is still being bought around reset 12.
		baseCost = 4, -- was 3
		costGrowth = 1.15, -- was 1.5
	},
	{
		id = "AppraisersFavour",
		name = "Appraiser's Favour",
		description = "+10% sell price at the Appraiser",
		effects = { { key = "SellPrice", perLevel = 0.10 } },
		maxLevel = 10,
		baseCost = 3,
		costGrowth = 1.25, -- was 1.5 (all ten levels ~100 Pearls, was ~340)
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

-- The Tidekeeper's Exchange (second Pearl shop) --------------------------------------------
-- The upgrades above are four flat multipliers; on their own every reset buys "the same, a
-- bit faster", which is the complaint players have about thin prestige layers (research:
-- reports/Volcanic vents and prestige shop.md). The Exchange sells the other kinds of
-- permanent progress long-lived idle and Roblox games use, each a different category:
--   Keep       Keepsake Tank: your best fish survive the tide (Grow a Garden / Cookie
--              Clicker "permanent slot" pattern: a reset stops feeling like total loss)
--   Head start Seed Purse: start each run with Gold (Cookie Clicker Starter Kit)
--              Deep Foundations: pond slots 4-5 are kept (Grow a Garden's capacity shop)
--   Automation Auto-Appraiser: plain repeat catches sell themselves (Antimatter Dimensions
--              autobuyers, Pet Simulator 99 Auto Hatch)
--   Cosmetic   Pearlescent rod finish: status only, never sold for Robux
--   Sink       Geode Satchel: spare Pearls become Ember Grotto bait, so Pearls never pile up
--              unused (Trimps' uncapped soak line), without touching any capped stat
-- Shelves open by Tide level (Realm Grinder / Pet Simulator 99 rebirth milestones), so a
-- second and third reset each bring something new rather than only bigger numbers.
-- Fairness (Economy Designer + Experience Designer rules): nothing here changes Luck,
-- rarity, weight or mutation odds, and Pearls are never sold for Robux.
-- Prices are sized to a reset's ~21-27 Pearls (tools/sim/prestige.luau): every reset can
-- buy at least one Exchange level or two upgrade levels, so each one is a choice.
export type ShopKind = "Keepsake" | "SeedPurse" | "Foundations" | "AutoAppraiser" | "Finish" | "Exchange"

export type ShopItemDef = {
	id: string,
	name: string,
	kind: ShopKind,
	description: string, -- what the item does, in plain words
	tideLevel: number, -- shelf: the Tide level needed to buy it
	costs: { number }, -- Pearls for level 1, 2, ...; a repeatable item uses costs[1] every time
	values: { number }, -- what each level gives (fish kept, Gold, slots kept, rarity tier)
	repeatable: boolean?, -- Exchange: buy any number of times
	baits: { [string]: number }?, -- Exchange: baits granted per purchase
	rodSkin: string?, -- Finish: the Monetization.RodSkins id it unlocks
	toggle: boolean?, -- the player can switch it off (Auto-Appraiser)
}

Prestige.Shop = {
	{
		id = "KeepsakeTank",
		name = "Keepsake Tank",
		kind = "Keepsake",
		description = "Your most valuable fish survive a Tide Reset as trophies",
		-- 1 / 2 / 3 fish (by pond income), kept in the backpack as locked trophies that earn
		-- nothing and can't be placed or sold. A reset no longer deletes the Mythic you are
		-- proud of. They keep the collection, not the run: first pass put kept fish back in
		-- the pond, and the sim showed them carrying most of a run's income (runs 4-6 at
		-- 24-36 min vs 55-65 min without; the 30 min floor was missed).
		tideLevel = 1,
		costs = { 6, 15, 35 },
		values = { 1, 2, 3 },
	},
	{
		id = "SeedPurse",
		name = "Seed Purse",
		kind = "SeedPurse",
		description = "Start every run with Gold",
		-- Slot 4's price, slot 5's, then most of slot 6 (150k / 750k / 4M). Not counted as earned,
		-- so it never pays Pearls back (DataService.AddGold's countsAsEarned). Was 20k / 60k /
		-- 150k (first pass 25k / 100k / 400k), set against the old slot prices (75k / 375k):
		-- after the 2026-12-18 slot reprice (x2-x8) that was under half of slot 4.
		tideLevel = 1,
		costs = { 5, 12, 30 },
		values = { 150_000, 750_000, 4_000_000 }, -- was 20_000, 60_000, 150_000
	},
	{
		id = "AutoAppraiser",
		name = "Auto-Appraiser",
		kind = "AutoAppraiser",
		description = "Plain repeat catches sell themselves when they land",
		-- Level 1 Commons, level 2 Commons and Uncommons. Only species you have already
		-- discovered, never a mutation, Colossal or locked catch, so nothing new or rare is
		-- ever sold. It pays the Appraiser price (with Appraiser's Favour).
		tideLevel = 1,
		costs = { 8, 20 },
		values = { 1, 2 }, -- highest Rarities.Info[...].order sold
		toggle = true,
	},
	{
		id = "PearlescentFinish",
		name = "Pearlescent Finish",
		kind = "Finish",
		description = "A pearl-white rod finish with a sea-green shimmer",
		tideLevel = 2,
		costs = { 30 },
		values = { 1 },
		rodSkin = "Pearlescent",
	},
	{
		id = "DeepFoundations",
		name = "Deep Foundations",
		kind = "Foundations",
		description = "Gold pond slots you keep through a Tide Reset",
		-- Slot 4 (150k), slot 5 (750k), then slot 6 (7.92M). The requirement is still all 8 Gold
		-- slots, so a run must still buy slots 7-8 (87.1M, 2.08B: the real wall) every time.
		-- 2026-12-18 audit (P1-5): 30 / 90 Pearls for 0.45M of slots was a trap (a run earned that
		-- back in minutes, and 90 Pearls was more than a whole reset paid); now 8 / 20 / 45 and a
		-- third level that keeps slot 6.
		tideLevel = 3,
		costs = { 8, 20, 45 }, -- was 30, 90 (first pass 25 / 60)
		values = { 1, 2, 3 }, -- was 1, 2
	},
	{
		id = "GeodeSatchel",
		name = "Geode Satchel",
		kind = "Exchange",
		description = "5 Mineral Geodes and 10 Vent Shrimp for the Ember Grotto",
		-- 2 Pearls for ~40k Gold of counter bait (5 Geodes 40k + 10 Shrimp 50): a soak for spare
		-- Pearls, priced so it never beats an upgrade level while one is open.
		tideLevel = 1,
		costs = { 2 },
		values = { 1 },
		repeatable = true,
		baits = { MineralGeode = 5, VentShrimp = 10 },
	},
} :: { ShopItemDef }

local shopById: { [string]: ShopItemDef } = {}
for _, def in Prestige.Shop do
	assert(#def.costs >= 1 and (def.repeatable == true or #def.costs == #def.values), `Prestige.Shop {def.id}`)
	shopById[def.id] = def
end

-- State ------------------------------------------------------------------------------------

function Prestige.Default(): PrestigeState
	return {
		level = 0,
		currency = 0,
		lifetimeSinceReset = 0,
		upgrades = {},
		shop = {},
		toggles = {},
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
	-- Exchange levels (saves from before the Exchange have none). Repeatable items keep a
	-- purchase count, unclamped; the others clamp to their last level.
	local shop: { [string]: number } = {}
	if type(raw.shop) == "table" then
		for id, value in raw.shop do
			local def = if type(id) == "string" then shopById[id] else nil
			if def then
				local level = math.floor(cleanNumber(value, 0))
				if def.repeatable ~= true then
					level = math.min(level, #def.costs)
				end
				if level > 0 then
					shop[id] = level
				end
			end
		end
	end
	raw.shop = shop
	local toggles: { [string]: boolean } = {}
	if type(raw.toggles) == "table" then
		for id, value in raw.toggles do
			local def = if type(id) == "string" then shopById[id] else nil
			if def and def.toggle == true and type(value) == "boolean" then
				toggles[id] = value
			end
		end
	end
	raw.toggles = toggles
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

-- Exchange ------------------------------------------------------------------------------------

type ShopState = { shop: { [string]: number }, toggles: { [string]: boolean }? }

function Prestige.GetShopItem(id: string): ShopItemDef?
	return shopById[id]
end

-- Levels owned (a repeatable item: times bought).
function Prestige.GetShopLevel(state: ShopState?, id: string): number
	return if state and state.shop then (state.shop[id] or 0) else 0
end

-- Pearl price of the next purchase of `def` for a player who owns `level`; nil when maxed.
function Prestige.ShopCost(def: ShopItemDef, level: number): number?
	if def.repeatable == true then
		return def.costs[1]
	end
	return def.costs[level + 1]
end

-- What the owned level of an item of `kind` gives (0 = none). One item per kind.
function Prestige.ShopValue(state: ShopState?, kind: ShopKind): number
	for _, def in Prestige.Shop do
		if def.kind == kind then
			local level = Prestige.GetShopLevel(state, def.id)
			return if level > 0 then def.values[math.min(level, #def.values)] or 0 else 0
		end
	end
	return 0
end

-- Whether a toggle item is switched on (owned and not switched off; on by default).
function Prestige.IsToggleOn(state: ShopState?, id: string): boolean
	if Prestige.GetShopLevel(state, id) <= 0 then
		return false
	end
	local toggles = if state then state.toggles else nil
	return not (toggles and toggles[id] == false)
end

-- Fish kept, starting Gold and Gold slots kept by a Tide Reset.
function Prestige.KeptFish(state: ShopState?): number
	return Prestige.ShopValue(state, "Keepsake")
end

function Prestige.StartingGold(state: ShopState?): number
	return Prestige.ShopValue(state, "SeedPurse")
end

function Prestige.KeptSlots(state: ShopState?): number
	return math.min(Prestige.ShopValue(state, "Foundations"), PondConfig.MaxGoldSlots - PondConfig.FreeSlots)
end

-- The `count` creatures a Keepsake Tank keeps, best first: highest pond income, then
-- weight, then the oldest catch, then uid (a total order, so the Tide page preview always
-- names the fish the server keeps). Any fish counts, slotted or not, locked or not.
-- Kept fish are trophies (Types.CreatureInstance.keepsake): never in a pond, so their auras
-- (Lure Light touches catch odds) never apply, and Pearls never buy odds.
function Prestige.PickKeepsakes(creatures: { [string]: CreatureInstance }, count: number): { CreatureInstance }
	local list: { CreatureInstance } = {}
	if count <= 0 then
		return list
	end
	for _, creature in creatures do
		table.insert(list, creature)
	end
	table.sort(list, function(a: CreatureInstance, b: CreatureInstance): boolean
		local ia, ib = Creatures.BaseIncome(a), Creatures.BaseIncome(b)
		if ia ~= ib then
			return ia > ib
		end
		if a.weight ~= b.weight then
			return a.weight > b.weight
		end
		if a.caughtAt ~= b.caughtAt then
			return a.caughtAt < b.caughtAt
		end
		return a.uid < b.uid
	end)
	local kept: { CreatureInstance } = {}
	for index = 1, math.min(count, #list) do
		table.insert(kept, list[index])
	end
	return kept
end

-- Highest Rarities order the Auto-Appraiser sells (0 = off or not owned).
function Prestige.AutoAppraiseTier(state: ShopState?): number
	for _, def in Prestige.Shop do
		if def.kind == "AutoAppraiser" then
			return if Prestige.IsToggleOn(state, def.id) then Prestige.ShopValue(state, "AutoAppraiser") else 0
		end
	end
	return 0
end

-- Whether owning the Exchange's finish entitles the player to `skinId`.
function Prestige.OwnsRodSkin(state: ShopState?, skinId: string): boolean
	for _, def in Prestige.Shop do
		if def.rodSkin == skinId and Prestige.GetShopLevel(state, def.id) > 0 then
			return true
		end
	end
	return false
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
