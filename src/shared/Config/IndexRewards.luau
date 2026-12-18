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
-- every goal stays reachable.
--
-- Secret species (2026-12-18, about 1 in 5,000 base casts) count toward none of the
-- roster goals above (`Rarities.CountsForCompletion`): a capstone that needs a luck-gated
-- fish would feel unfair (reports/Mutation stacking and roster expansion.md: "Exclude
-- Secrets from CompleteAll and give them their own milestone"). They have one milestone of
-- their own, SecretKeeper (`secret = true`: counts only Secret species), for the two
-- starting-water Secrets. The Thermal Secret has no milestone: it is a post-reset bonus
-- fish with its first-catch bonus only. tools/sim/longhorizon.luau (--hours 30): the whole
-- Bestiary takes a median ~8 h of play with 24 species (was ~4 h with 12); the rotation
-- moves it by under 0.5 h at 0.5-1 h of play a day (7.5-7.8 h vs 8.0 h with --norotate).

local Types = require(script.Parent.Parent.Types)
local Baits = require(script.Parent.Baits)
local Creatures = require(script.Parent.Creatures)
local Rarities = require(script.Parent.Rarities)

type Biome = Types.Biome

export type IndexReward = {
	gold: number, -- flat floor (the original fixed reward)
	incomeSeconds: number, -- pays max(gold, pond income x this) when claimed
	baitId: string?,
	baitCount: number?,
	luckBonus: number,
	freeRodPull: boolean?,
	-- More bait on top of `baitId` (2026-12-18: the capstone pays several chase baits).
	bonusBaits: { BaitGrant }?,
}

export type BaitGrant = { baitId: string, count: number }

export type MilestoneDef = {
	id: string,
	title: string,
	description: string,
	goal: number,
	biome: Biome?, -- nil = counts unique species across any biome
	biomes: { Biome }?, -- several waters (used instead of `biome`)
	-- true = counts only Secret species; nil/false = counts only species that count for
	-- completion (every tier but Secret). See Rarities.CountsForCompletion.
	secret: boolean?,
	reward: IndexReward,
}

local IndexRewards = {}

-- Species of one water (nil = every water) that count for completion (no Secrets).
local function countSpeciesInBiome(biome: Biome?): number
	local count = 0
	for _, species in Creatures.List do
		if (biome == nil or species.biome == biome) and Rarities.CountsForCompletion(species.rarity) then
			count += 1
		end
	end
	return count
end

-- Secret species in the given waters.
local function countSecretsIn(biomes: { Biome }): number
	local count = 0
	for _, species in Creatures.List do
		if table.find(biomes, species.biome) and not Rarities.CountsForCompletion(species.rarity) then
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
-- At least 1 so the config still loads before the Secret species exist (the goal assert
-- below then fails loudly instead).
local STARTING_SECRETS = math.max(1, countSecretsIn(STARTING_WATERS))

-- Share of the starting waters' roster, rounded (58 species: half = 29, most = 44), so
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
			bonusBaits = { { baitId = "AmethystLure", count = 2 } },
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
			bonusBaits = { { baitId = "AmethystLure", count = 3 } },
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
			bonusBaits = { { baitId = "PhoenixEmber", count = 3 } },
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
			bonusBaits = { { baitId = "PhoenixEmber", count = 2 } },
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
			bonusBaits = { { baitId = "PhoenixEmber", count = 2 } },
		},
	},
	{
		id = "CompleteAll", -- was "CompleteAll12"
		title = "Complete Basin Bestiary",
		description = `Discover all {STARTING} Freshwater and Saltwater species.`,
		goal = STARTING,
		biomes = STARTING_WATERS, -- Thermal has its own milestone (Grotto Keeper)
		-- The capstone (owner, 2026-12-18: "a Mythic bait reward"). It already paid 3 Starlight
		-- Roe, but the milestone card never showed its rewards; now it pays 5 Roe (about 15 h of
		-- Merchant supply), 5 Phoenix Ember and 10 Amethyst Lure on top of the Gold, the
		-- free rod pull and the prismatic "Bestiary Master" title (Config/Titles). The Gold
		-- time stays 600 s and Luck stays +10%: research (`reports/Fish Index titles and
		-- rewards.md`) says the capstone should be permanent and visible, not more Luck.
		reward = {
			gold = 500_000,
			incomeSeconds = 600,
			baitId = "StarlightRoe",
			baitCount = 5, -- was 3 (first pass 5)
			luckBonus = 0.10,
			freeRodPull = true,
			bonusBaits = { { baitId = "PhoenixEmber", count = 5 }, { baitId = "AmethystLure", count = 10 } },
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
			bonusBaits = { { baitId = "StarlightRoe", count = 1 } },
		},
	},
	{
		-- Both starting-water Secrets (2026-12-18). A luck milestone, so it pays status and chase
		-- bait, not power: the tier-6 "Secret Keeper" title (Config/Titles), Gold like a biome
		-- master (300 s), 5 Phoenix Ember and 5 Amethyst Lure, and no Luck (Index Luck stays
		-- capped at +50%, and Luck for the luckiest players would widen the gap). No Starlight
		-- Roe: all Index Roe stays <= 8, under a day of crate supply (economy.luau 5d1). Phoenix
		-- Ember's Epic floor lifts Secret odds ~14x (0.02% -> 0.28% on the starter rod), so the
		-- reward still feeds the Thermal Secret hunt.
		-- 2026-12-18 audit: the hardest milestone (median ~25-28 h of play, longhorizon.luau
		-- --hours 40) paid less than the capstone (300 s vs 600 s of income). Now it pays the most
		-- Gold time of any milestone (900 s, floor 2M), twice the chase bait and a Free Rod Pull
		-- (one 125M pull); still no Luck and no Roe.
		id = "SecretKeeper",
		title = "Secret Keeper",
		description = `Catch both Secret species of the Basin ({STARTING_SECRETS}: one in each water).`,
		goal = STARTING_SECRETS,
		biomes = STARTING_WATERS,
		secret = true,
		reward = {
			gold = 2_000_000, -- was 300_000
			incomeSeconds = 900, -- was 300 (the capstone pays 600)
			baitId = "PhoenixEmber",
			baitCount = 10, -- was 5
			luckBonus = 0,
			freeRodPull = true, -- was none
			bonusBaits = { { baitId = "AmethystLure", count = 10 } }, -- was 5
		},
	},
} :: { MilestoneDef }

local byId: { [string]: MilestoneDef } = {}

-- Does a species count toward this milestone? Secret species count only toward
-- `secret` milestones, and every other species only toward the rest.
local function counts(def: MilestoneDef, species: Creatures.Species): boolean
	if (def.secret == true) == Rarities.CountsForCompletion(species.rarity) then
		return false
	end
	local biomes = def.biomes
	if biomes then
		return table.find(biomes, species.biome) ~= nil
	end
	return def.biome == nil or def.biome == species.biome
end

local function countSpeciesFor(def: MilestoneDef): number
	local count = 0
	for _, species in Creatures.List do
		if counts(def, species) then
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
	local bonusBaits: { BaitGrant } = def.reward.bonusBaits or {}
	for _, grant in bonusBaits do
		assert(Baits.Get(grant.baitId) ~= nil, `Unknown bonus bait "{grant.baitId}" on milestone "{def.id}"`)
		assert(grant.count >= 1, `Invalid bonus bait count on milestone "{def.id}"`)
	end
	byId[def.id] = def
end
assert(HALF > 6 and MOST > HALF and STARTING > MOST, "IndexRewards: roster too small for the discovery ladder")

-- Every bait a milestone pays: `baitId` first, then `bonusBaits`.
function IndexRewards.BaitGrants(reward: IndexReward): { BaitGrant }
	local grants: { BaitGrant } = {}
	if reward.baitId and (reward.baitCount or 0) > 0 then
		table.insert(grants, { baitId = reward.baitId, count = reward.baitCount :: number })
	end
	local bonusBaits: { BaitGrant } = reward.bonusBaits or {}
	for _, grant in bonusBaits do
		table.insert(grants, grant)
	end
	return grants
end

-- First-catch bonus per new species (2026-12-18). The last species of the Index are the slow
-- part (the Legendaries and Mythics), so each new species pays max(floor, pond income x
-- seconds), weighted to the rare tiers (`reports/Fish Index titles and rewards.md`; Pet
-- Simulator 99 and Slime RNG pay per entry). The design total is "about 8 min of income over
-- the starting waters, under the 10 min capstone" (economy.luau 5d1 asserts < 600 s). The
-- roster grew from 24 to 60 starting species (2026-12-18), so the seconds were cut to keep that
-- total: was Common 5 / Uncommon 8 / Rare 12 / Epic 20 / Legendary 30 / Mythic 45 s (795 s over
-- the new roster); now 2 / 3 / 5 / 8 / 12 / 20 s plus Secret 40 s = 540 s (460 s without the two
-- Secrets). The Gold floors are unchanged and carry the first hour.
IndexRewards.FirstCatch = {
	Common = { gold = 500, incomeSeconds = 2 }, -- was 5 s
	Uncommon = { gold = 1_000, incomeSeconds = 3 }, -- was 8 s
	Rare = { gold = 2_500, incomeSeconds = 5 }, -- was 12 s
	Epic = { gold = 5_000, incomeSeconds = 8 }, -- was 20 s
	Legendary = { gold = 10_000, incomeSeconds = 12 }, -- was 30 s
	Mythic = { gold = 25_000, incomeSeconds = 20 }, -- was 45 s
	Secret = { gold = 60_000, incomeSeconds = 40 }, -- new: the rarest first catch pays most
} :: { [string]: { gold: number, incomeSeconds: number } }

-- Gold for the first catch of a species of `rarity` at the given pond income (gold/sec).
function IndexRewards.FirstCatchGold(rarity: string, pondIncome: number): number
	local def = IndexRewards.FirstCatch[rarity]
	if not def then
		return 0
	end
	return math.max(def.gold, math.floor(math.max(0, pondIncome) * def.incomeSeconds))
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
		if counts(def, species) and discovered[species.id] == true then
			count += 1
		end
	end
	local progress = math.min(count, def.goal)
	return progress, def.goal, progress >= def.goal
end

return IndexRewards
