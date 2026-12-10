--!strict
-- Fish Index (Bestiary) completion milestones and permanent luck rewards.
--
-- Rewards are one-time claims tracked on `profile.claimedIndexRewards`.
-- Permanent luck bonuses stack across claimed milestones (+5% Freshwater Master,
-- +5% Saltwater Master, +10% Complete Basin Bestiary, +5% Hot Springs Keeper = +25%
-- total) and are applied during FishingService casts.
--
-- The Hot Springs (Thermal, plan 3.2) open only after a Tide Reset, so the Basin
-- Bestiary counts the two starting waters (`biomes`) and Thermal has its own milestone:
-- run-1 completion and its Free Rod Pull stay reachable without a reset.
--
-- Gold pays max(gold, pond income x incomeSeconds) at claim time (Phase 1.4). The flat
-- amounts alone (the first pass, kept as the floor) were worth under a second of
-- income after hour one, and Bestiary completion lands at ~2 h (tools/sim/longhorizon).
-- The seconds rise with each milestone's difficulty; completing the Bestiary pays
-- 10 min of income. The Free Rod Pull scales by itself: it is priced at the player's
-- current Gold pull price (Rods.GetPullCost).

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

-- The waters a first-run player can fish (the Hot Springs open after a Tide Reset).
local STARTING_WATERS: { Biome } = { "Freshwater", "Saltwater" }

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
		id = "FreshwaterMaster",
		title = "River Sovereign",
		description = "Discover all 6 Freshwater species.",
		goal = 6,
		biome = "Freshwater",
		reward = {
			gold = 75_000,
			incomeSeconds = 180,
			baitId = "GlowingFirefly",
			baitCount = 10,
			luckBonus = 0.05,
		},
	},
	{
		id = "SaltwaterMaster",
		title = "Abyss Diver",
		description = "Discover all 6 Saltwater species.",
		goal = 6,
		biome = "Saltwater",
		reward = {
			gold = 120_000,
			incomeSeconds = 180,
			baitId = "SquidInkCapsule",
			baitCount = 10,
			luckBonus = 0.05,
		},
	},
	{
		id = "Discover9",
		title = "Master Ichthyologist",
		description = "Discover 9 unique species across the Basin.",
		goal = 9,
		reward = {
			gold = 150_000,
			incomeSeconds = 240,
			baitId = "StarlightRoe",
			baitCount = 3,
			luckBonus = 0,
		},
	},
	{
		id = "CompleteAll12",
		title = "Complete Basin Bestiary",
		description = "Discover all 12 Freshwater and Saltwater species.",
		goal = 12,
		biomes = STARTING_WATERS, -- Thermal has its own milestone
		reward = {
			gold = 500_000,
			incomeSeconds = 600,
			baitId = "StarlightRoe",
			baitCount = 5,
			luckBonus = 0.10,
			freeRodPull = true,
		},
	},
	{
		-- Reached after a Tide Reset. Same shape as the other biome masters; a little more
		-- Gold time because it comes later, when a minute of income is worth more.
		id = "ThermalMaster",
		title = "Hot Springs Keeper",
		description = "Discover all 6 Thermal species.",
		goal = 6,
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
