--!strict
-- Fish Index (Bestiary) completion milestones and permanent luck rewards.
--
-- Rewards are one-time claims tracked on `profile.claimedIndexRewards`.
-- Permanent luck bonuses stack across claimed milestones (+5% Freshwater Master,
-- +5% Saltwater Master, +10% Complete Basin Bestiary = +20% total) and are
-- applied during FishingService casts.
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
	reward: IndexReward,
}

local IndexRewards = {}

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
		description = "Discover all 12 species in the Basin.",
		goal = 12,
		reward = {
			gold = 500_000,
			incomeSeconds = 600,
			baitId = "StarlightRoe",
			baitCount = 5,
			luckBonus = 0.10,
			freeRodPull = true,
		},
	},
} :: { MilestoneDef }

local byId: { [string]: MilestoneDef } = {}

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

for _, def in IndexRewards.Milestones do
	assert(byId[def.id] == nil, `Duplicate IndexRewards milestone id "{def.id}"`)
	local maxPossible = countSpeciesInBiome(def.biome)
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

-- Returns (progress, goal, completed) for one milestone given a player's discovered map.
function IndexRewards.GetProgress(def: MilestoneDef, discovered: { [string]: boolean }): (number, number, boolean)
	local count = 0
	for _, species in Creatures.List do
		if (def.biome == nil or species.biome == def.biome) and discovered[species.id] == true then
			count += 1
		end
	end
	local progress = math.min(count, def.goal)
	return progress, def.goal, progress >= def.goal
end

return IndexRewards
