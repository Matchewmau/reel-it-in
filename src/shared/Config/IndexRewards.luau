--!strict
-- Fish Index (Bestiary) completion milestones and permanent luck rewards.
--
-- Rewards are one-time claims tracked on `profile.claimedIndexRewards`.
-- Permanent luck bonuses stack across claimed milestones (+5% Freshwater Master,
-- +5% Saltwater Master, +10% Complete Basin Bestiary, +5% Grotto Keeper = +25%
-- total) and are applied during FishingService casts.
--
-- The Ember Grotto (Thermal, plan 3.2) opens only after a Tide Reset, so the Basin
-- Bestiary counts the two starting waters (`biomes`) and Thermal has its own milestone:
-- run-1 completion and its Free Rod Pull stay reachable without a reset.
--
-- Gold pays max(gold, pond income x incomeSeconds) at claim time (Phase 1.4). The flat
-- amounts alone (the first pass, kept as the floor) were worth under a second of
-- income after hour one. The seconds rise with each milestone's difficulty; completing
-- the Bestiary pays 10 min of income. The Free Rod Pull scales by itself: it is priced
-- at the player's current Gold pull price (Rods.GetPullCost).
--
-- Goals that depend on the roster are derived from Creatures.List, so adding species
-- (a new biome, a seasonal) needs no edit here: "half", "most" and "all" grow with it,
-- and a biome master counts that biome's species. The early milestones (3 and 6) stay
-- fixed on purpose: they are first-session hooks, not a share of the collection.
-- Seasonal species (Config/Seasons.luau) are out for at most a week at a time, so
-- every goal stays reachable. tools/sim/longhorizon.luau (--hours 30): the whole
-- Bestiary takes a median ~8 h of play with 24 species (was ~4 h with 12); the rotation
-- moves it by under 0.5 h at 0.5-1 h of play a day (7.5-7.8 h vs 8.0 h with --norotate).

local Types = require(script.Parent.Parent.Types)
local Baits = require(script.Parent.Baits)
local Creatures = require(script.Parent.Creatures)

type Biome = Types.Biome

export type IndexReward = {
	gold: number, -- flat floor (the original fixed reward)
	incomeSeconds: number, -- pays max(gold, pond income x this) when claimed
	baitId: string?,
	baitCount: number?,
	luckBonus: number,
	freeRodPull: boolean?,
}

export type MilestoneDef = {
	id: string,
	title: string,
	description: string,
	goal: number,
	biome: Biome?, -- nil = counts unique species across any biome
	biomes: { Biome }?, -- several waters (used instead of `biome`)
	reward: IndexReward,
}

local IndexRewards = {}

local function countSpeciesInBiome(biome: Biome?): number
	if biome == nil then
		return #Creatures.List
	end
	local count = 0
	for _, species in Creatures.List do
		if species.biome == biome then
			count += 1
		end
	end
	return count
end

-- The waters a first-run player can fish (the Ember Grotto opens after a Tide Reset).
local STARTING_WATERS: { Biome } = { "Freshwater", "Saltwater" }
local FRESHWATER = countSpeciesInBiome("Freshwater")
local SALTWATER = countSpeciesInBiome("Saltwater")
local THERMAL = countSpeciesInBiome("Thermal")
local STARTING = FRESHWATER + SALTWATER

-- Share of the starting waters' roster, rounded (24 species: half = 12, most = 18), so
-- every run-1 milestone stays reachable without a Tide Reset.
local function shareOfStarting(fraction: number): number
	return math.max(1, math.floor(STARTING * fraction + 0.5))
end

local HALF = shareOfStarting(0.5)
local MOST = shareOfStarting(0.75)

-- With 12 species the ladder was 3 / 6 / 9 / biome masters (6 each) / all 12. With two
-- species per tier (plan 3.2) a biome master needs both Mythics of its water, so the
-- masters now sit after "most" and pay more (300 s of income, was 180 s); "half" keeps
-- the old Discover9 reward and "most" fills the long gap before completion. Permanent
-- Luck is unchanged: +5% per biome master and +10% for the whole Bestiary (+20% in all).
IndexRewards.Milestones = {
	{
		id = "Discover3",
		title = "Budding Naturalist",
		description = "Discover 3 unique species across the Basin.",
		goal = 3,
		reward = {
			gold = 10_000,
			incomeSeconds = 60,
			baitId = "GlowingFirefly",
			baitCount = 5,
			luckBonus = 0,
		},
	},
	{
		id = "Discover6",
		title = "Basin Explorer",
		description = "Discover 6 unique species across the Basin.",
		goal = 6,
		reward = {
			gold = 35_000,
			incomeSeconds = 90,
			baitId = "SquidInkCapsule",
			baitCount = 5,
			luckBonus = 0,
		},
	},
	{
		id = "DiscoverHalf", -- was "Discover9" (9 of 12)
		title = "Master Ichthyologist",
		description = `Discover {HALF} unique species across the Basin.`,
		goal = HALF,
		reward = {
			gold = 150_000,
			incomeSeconds = 240,
			baitId = "PhoenixEmber", -- was 3 Starlight Roe: a Roe is now a Legendary-or-better floor
			baitCount = 3,
			luckBonus = 0,
		},
	},
	{
		id = "DiscoverMost",
		title = "Basin Cartographer",
		description = `Discover {MOST} unique species across the Basin.`,
		goal = MOST,
		reward = {
			gold = 250_000,
			incomeSeconds = 360,
			baitId = "StarlightRoe",
			baitCount = 2, -- was 3
			luckBonus = 0,
		},
	},
	{
		id = "FreshwaterMaster",
		title = "River Sovereign",
		description = `Discover all {FRESHWATER} Freshwater species.`,
		goal = FRESHWATER,
		biome = "Freshwater",
		reward = {
			gold = 200_000, -- was 75k / 180 s with 6 Freshwater species
			incomeSeconds = 300,
			baitId = "GlowingFirefly",
			baitCount = 10,
			luckBonus = 0.05,
		},
	},
	{
		id = "SaltwaterMaster",
		title = "Abyss Diver",
		description = `Discover all {SALTWATER} Saltwater species.`,
		goal = SALTWATER,
		biome = "Saltwater",
		reward = {
			gold = 200_000, -- was 120k / 180 s with 6 Saltwater species
			incomeSeconds = 300,
			baitId = "SquidInkCapsule",
			baitCount = 10,
			luckBonus = 0.05,
		},
	},
	{
		id = "CompleteAll", -- was "CompleteAll12"
		title = "Complete Basin Bestiary",
		description = `Discover all {STARTING} Freshwater and Saltwater species.`,
		goal = STARTING,
		biomes = STARTING_WATERS, -- Thermal has its own milestone (Grotto Keeper)
		reward = {
			gold = 500_000,
			incomeSeconds = 600,
			baitId = "StarlightRoe",
			baitCount = 3, -- was 5
			luckBonus = 0.10,
			freeRodPull = true,
		},
	},
	{
		-- Reached after a Tide Reset. Same shape as the other biome masters; a little more
		-- Gold time because it comes later, when a minute of income is worth more.
		id = "ThermalMaster",
		title = "Grotto Keeper",
		description = `Discover all {THERMAL} Volcanic species.`,
		goal = THERMAL,
		biome = "Thermal",
		reward = {
			gold = 200_000,
			incomeSeconds = 240,
			baitId = "MineralGeode",
			baitCount = 10,
			luckBonus = 0.05,
		},
	},
} :: { MilestoneDef }

local byId: { [string]: MilestoneDef } = {}

-- Does a species count toward this milestone?
local function counts(def: MilestoneDef, speciesBiome: Biome): boolean
	local biomes = def.biomes
	if biomes then
		return table.find(biomes, speciesBiome) ~= nil
	end
	return def.biome == nil or def.biome == speciesBiome
end

local function countSpeciesFor(def: MilestoneDef): number
	local count = 0
	for _, species in Creatures.List do
		if counts(def, species.biome) then
			count += 1
		end
	end
	return count
end

for _, def in IndexRewards.Milestones do
	assert(byId[def.id] == nil, `Duplicate IndexRewards milestone id "{def.id}"`)
	assert(def.biome == nil or def.biomes == nil, `Milestone "{def.id}" sets both biome and biomes`)
	local maxPossible = countSpeciesFor(def)
	assert(def.goal >= 1 and def.goal <= maxPossible, `Invalid goal on milestone "{def.id}"`)
	assert(def.reward.gold > 0, `Invalid gold reward on milestone "{def.id}"`)
	assert(def.reward.incomeSeconds >= 0, `Invalid incomeSeconds on milestone "{def.id}"`)
	assert(def.reward.luckBonus >= 0, `Invalid luckBonus on milestone "{def.id}"`)
	local baitId = def.reward.baitId
	if baitId ~= nil then
		assert(Baits.Get(baitId) ~= nil, `Unknown bait "{baitId}" on milestone "{def.id}"`)
		assert((def.reward.baitCount or 0) >= 1, `Invalid baitCount on milestone "{def.id}"`)
	end
	byId[def.id] = def
end
assert(HALF > 6 and MOST > HALF and STARTING > MOST, "IndexRewards: roster too small for the discovery ladder")

function IndexRewards.Get(id: string): MilestoneDef?
	return byId[id]
end

-- Gold a milestone pays at the given pond income (gold/sec).
function IndexRewards.ComputeGold(reward: IndexReward, pondIncome: number): number
	local scaled = math.floor(math.max(0, pondIncome) * reward.incomeSeconds)
	return math.max(reward.gold, scaled)
end

-- Species a milestone counts (its biome, its biomes, or the whole roster).
function IndexRewards.CountSpecies(def: MilestoneDef): number
	return countSpeciesFor(def)
end

-- Returns (progress, goal, completed) for one milestone given a player's discovered map.
function IndexRewards.GetProgress(def: MilestoneDef, discovered: { [string]: boolean }): (number, number, boolean)
	local count = 0
	for _, species in Creatures.List do
		if counts(def, species.biome) and discovered[species.id] == true then
			count += 1
		end
	end
	local progress = math.min(count, def.goal)
	return progress, def.goal, progress >= def.goal
end

return IndexRewards
