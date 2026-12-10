--!strict
-- Mutation Index and condition bestiary (Phase 2.1, reports/Reel It In improvement plan.md).
--
-- The Fish Index grows a second axis: every species x every mutation (12 x 6 = 72 cells,
-- Normal included) plus one Colossal mark per species. Each species earns a tier from
-- the cells it has filled:
--   Bronze = 2 cells   Normal + one variant. Albino hooks 8% of the time at any hour,
--                      so this comes within ~12 catches of a species: an early "1 of 3".
--   Silver = 4 cells   Normal, Albino and Golden only make 3, so Silver needs a night
--                      catch (Bioluminescent) or a rain/storm catch (Storm-Charged): the
--                      tier teaches the player to read the conditions below.
--   Gold   = 6 cells   the whole row, which needs Void-Touched (Chronos Sovereign Rod or
--                      Starlight Roe): the long-tail chase after the Gold ladder ends.
-- The Colossal mark (1.5% of catches) is cosmetic and counts toward titles only.
--
-- Rewards are never flat Gold (plan rule: anything Gold-priced stops mattering at the
-- hour-one mark). Each tier adds permanent Luck, stacked with the species-discovery
-- milestones in IndexRewards and read by FishingService through
-- IndexService.GetPermanentLuckBonus, and titles mark status that outlives the unlocks.
-- Values are first-pass hypotheses [PLACEHOLDER until playtested]; tools/sim/economy.luau
-- asserts the cap and prints Mythic odds at full completion, and tools/sim/longhorizon.luau
-- models the luck against the pacing targets.

local Types = require(script.Parent.Parent.Types)
local Creatures = require(script.Parent.Creatures)
local Mutations = require(script.Parent.Mutations)
local Weather = require(script.Parent.Weather)
local Baits = require(script.Parent.Baits)
local Rods = require(script.Parent.Rods)
local Rarities = require(script.Parent.Rarities)
local Biomes = require(script.Parent.Biomes)

type MutationId = Types.MutationId
type Rarity = Types.Rarity
type IndexSpeciesStat = Types.IndexSpeciesStat

export type CellDef = {
	id: MutationId,
	short: string, -- chip label on the grid
	color: Color3,
}

export type TierDef = {
	id: string,
	name: string,
	rank: number, -- 1 Bronze, 2 Silver, 3 Gold
	cells: number, -- filled cells needed
	luck: number, -- permanent Luck this tier adds (on top of the tiers below it)
	color: Color3,
}

export type TitleDef = {
	id: string,
	name: string,
	description: string,
	tierRank: number?, -- count species at or above this tier...
	colossal: boolean?, -- ...or species with a Colossal mark
	goal: number,
}

export type GridSummary = {
	cells: number,
	totalCells: number,
	colossal: number,
	atLeast: { [number]: number }, -- tier rank -> species at or above it
	luck: number, -- grid Luck before the cap
}

export type ConditionLine = { label: string, text: string }

local MutationIndex = {}

-- Grid columns, in display order. Every mutation in Mutations.Defs must appear exactly once.
MutationIndex.Cells = {
	{ id = "Normal", short = "NRM", color = Color3.fromRGB(168, 180, 198) },
	{ id = "Albino", short = "ALB", color = Color3.fromRGB(238, 232, 255) },
	{ id = "Golden", short = "GLD", color = Color3.fromRGB(255, 208, 68) },
	{ id = "Bioluminescent", short = "BIO", color = Color3.fromRGB(62, 234, 255) },
	{ id = "StormCharged", short = "STM", color = Color3.fromRGB(130, 188, 255) },
	{ id = "VoidTouched", short = "VOID", color = Color3.fromRGB(196, 104, 255) },
} :: { CellDef }

MutationIndex.ColossalColor = Color3.fromRGB(255, 150, 64)

-- Per-species tiers. The full grid pays GridLuck (+24%) however big the roster is: each
-- species' share is split 1/4 Bronze, 1/4 Silver, 1/2 Gold. With the first 12 species that
-- was +0.5% / +0.5% / +1% (+2% a species); the Hot Springs (plan 3.2) made it 18 species,
-- so a share is now +0.33% / +0.33% / +0.67%. Held constant so the Index keeps rewarding
-- completion without outgrowing a rod tier step (x1.2 to x1.67): +24% beside the
-- milestones' +25% is +49% in all, under the cap below. It sits beside the other additive
-- Luck sources (Dragon's Hoard +25%, friends up to +25%).
MutationIndex.GridLuck = 0.24 -- first pass: +2% x 12 species
local speciesShare = MutationIndex.GridLuck / #Creatures.List
MutationIndex.Tiers = {
	{
		id = "Bronze",
		name = "Bronze",
		rank = 1,
		cells = 2,
		luck = speciesShare * 0.25, -- first pass 0.005
		color = Color3.fromRGB(205, 127, 50),
	},
	{
		id = "Silver",
		name = "Silver",
		rank = 2,
		cells = 4,
		luck = speciesShare * 0.25, -- first pass 0.005
		color = Color3.fromRGB(200, 214, 230),
	},
	{
		id = "Gold",
		name = "Gold",
		rank = 3,
		cells = 6,
		luck = speciesShare * 0.5, -- first pass 0.01
		color = Color3.fromRGB(255, 208, 68),
	},
} :: { TierDef }

-- Ceiling on all permanent Index Luck (milestones + grid). The configured total is +49%;
-- the cap keeps a later tuning pass from letting the Index outgrow a rod tier.
MutationIndex.PermanentLuckCap = 0.5

-- Titles, lowest to highest; a player shows the highest one earned. Pure status: no
-- stats ride on them. Published as the Player attribute "IndexTitle" for nameplates/boards.
MutationIndex.Titles = {
	{
		id = "VariantSpotter",
		name = "Variant Spotter",
		description = "Bronze on 3 species",
		tierRank = 1,
		goal = 3,
	},
	{
		id = "MutationHunter",
		name = "Mutation Hunter",
		description = "Silver on 3 species",
		tierRank = 2,
		goal = 3,
	},
	{
		id = "PrismaticAngler",
		name = "Prismatic Angler",
		description = "Gold on 1 species",
		tierRank = 3,
		goal = 1,
	},
	{
		id = "TitanTamer",
		name = "Titan Tamer",
		description = "A Colossal of 6 species",
		colossal = true,
		goal = 6,
	},
	{
		id = "BasinNaturalist",
		name = "Basin Naturalist",
		description = "Silver on 12 species",
		tierRank = 2,
		goal = 12,
	},
	{
		id = "VoidCurator",
		name = "Void Curator",
		description = "Gold on 6 species",
		tierRank = 3,
		goal = 6,
	},
	{
		id = "LivingLegend",
		name = "Living Legend",
		description = "Gold on 12 species",
		tierRank = 3,
		goal = 12,
	},
} :: { TitleDef }

local cellIndex: { [string]: number } = {}
local cellById: { [string]: CellDef } = {}
for index, cell in MutationIndex.Cells do
	assert(cellIndex[cell.id] == nil, `Duplicate Mutation Index cell "{cell.id}"`)
	assert(Mutations.Defs[cell.id] ~= nil, `Mutation Index cell "{cell.id}" is not a mutation`)
	cellIndex[cell.id] = index
	cellById[cell.id] = cell
end
for id in Mutations.Defs do
	assert(cellIndex[id] ~= nil, `Mutation "{id}" has no Mutation Index cell`)
end
MutationIndex.CellCount = #MutationIndex.Cells
MutationIndex.TotalCells = #Creatures.List * MutationIndex.CellCount

do
	local previousCells = 0
	for rank, tier in MutationIndex.Tiers do
		assert(tier.rank == rank, `Mutation Index tier "{tier.id}" is out of order`)
		assert(tier.cells > previousCells and tier.cells <= MutationIndex.CellCount, `Bad cells on tier "{tier.id}"`)
		assert(tier.luck >= 0, `Bad luck on tier "{tier.id}"`)
		previousCells = tier.cells
	end
	for _, title in MutationIndex.Titles do
		assert((title.tierRank ~= nil) ~= (title.colossal == true), `Title "{title.id}" needs a tier or Colossal`)
		assert(title.goal >= 1 and title.goal <= #Creatures.List, `Bad goal on title "{title.id}"`)
	end
end

function MutationIndex.GetCell(id: string): CellDef?
	return cellById[id]
end

-- Filled cells in one species' mutation map (unknown keys are ignored).
function MutationIndex.CountCells(mutations: { [string]: boolean }?): number
	if mutations == nil then
		return 0
	end
	local count = 0
	for id, seen in mutations do
		if seen == true and cellIndex[id] ~= nil then
			count += 1
		end
	end
	return count
end

-- Tier rank (0 = none, 1 Bronze, 2 Silver, 3 Gold) for a number of filled cells.
function MutationIndex.GetTierRank(cells: number): number
	local rank = 0
	for _, tier in MutationIndex.Tiers do
		if cells >= tier.cells then
			rank = tier.rank
		end
	end
	return rank
end

function MutationIndex.GetTier(rank: number): TierDef?
	return MutationIndex.Tiers[rank]
end

-- Permanent Luck a species earns at a tier rank (its tiers stack).
function MutationIndex.LuckForRank(rank: number): number
	local luck = 0
	for _, tier in MutationIndex.Tiers do
		if tier.rank <= rank then
			luck += tier.luck
		end
	end
	return luck
end

-- Grid Luck with every species at Gold.
function MutationIndex.MaxGridLuck(): number
	return #Creatures.List * MutationIndex.LuckForRank(#MutationIndex.Tiers)
end

function MutationIndex.Summarize(indexStats: { [string]: IndexSpeciesStat }): GridSummary
	local summary: GridSummary = {
		cells = 0,
		totalCells = MutationIndex.TotalCells,
		colossal = 0,
		atLeast = {},
		luck = 0,
	}
	for _, tier in MutationIndex.Tiers do
		summary.atLeast[tier.rank] = 0
	end
	for _, species in Creatures.List do
		local stat = indexStats[species.id]
		if stat then
			local cells = MutationIndex.CountCells(stat.mutations)
			local rank = MutationIndex.GetTierRank(cells)
			summary.cells += cells
			summary.luck += MutationIndex.LuckForRank(rank)
			for r = 1, rank do
				summary.atLeast[r] += 1
			end
			if stat.colossal == true then
				summary.colossal += 1
			end
		end
	end
	return summary
end

-- Total permanent Index Luck: milestone Luck + grid Luck, clamped to the cap.
function MutationIndex.TotalLuck(milestoneLuck: number, gridLuck: number): number
	return math.clamp(milestoneLuck + gridLuck, 0, MutationIndex.PermanentLuckCap)
end

function MutationIndex.TitleProgress(title: TitleDef, summary: GridSummary): number
	local count = if title.colossal then summary.colossal else summary.atLeast[title.tierRank or 0] or 0
	return math.min(count, title.goal)
end

-- Highest title earned (nil = none yet) and the first title not yet earned.
function MutationIndex.GetTitles(summary: GridSummary): (TitleDef?, TitleDef?)
	local best: TitleDef? = nil
	local nextTitle: TitleDef? = nil
	for _, title in MutationIndex.Titles do
		if MutationIndex.TitleProgress(title, summary) >= title.goal then
			best = title
		elseif nextTitle == nil then
			nextTitle = title
		end
	end
	return best, nextTitle
end

-- Condition bestiary ------------------------------------------------------------------
-- Everything below is derived from the configs that drive the real rolls (Creatures,
-- Rarities, Baits, Rods, Weather, Mutations), so the Index never shows a condition the
-- server does not apply.

local function pct(fraction: number): string
	local value = fraction * 100
	if math.abs(value - math.round(value)) < 0.05 then
		return `{math.round(value)}%`
	end
	return string.format("%.1f%%", value)
end

local function clockText(hours: number): string
	local whole = math.floor(hours)
	local minutes = math.round((hours - whole) * 60)
	return string.format("%02d:%02d", whole, minutes)
end

local function joinNames(names: { string }): string
	if #names <= 1 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

-- Rod and bait names that unlock / boost a mutation for a biome (baits filtered to ones
-- that work in that water).
local function sourcesFor(
	id: MutationId,
	biome: Types.Biome,
	field: "unlocksMutations" | "mutationAffinity"
): { string }
	local names: { string } = {}
	local rodIds: { string } = {}
	for rodId in Rods.Defs do
		table.insert(rodIds, rodId)
	end
	table.sort(rodIds, function(a, b)
		return Rarities.Info[Rods.Defs[a].rarity].order < Rarities.Info[Rods.Defs[b].rarity].order
	end)
	for _, rodId in rodIds do
		local def = Rods.Defs[rodId]
		local map: { [string]: any }? = if field == "unlocksMutations"
			then def.unlocksMutations :: any
			else def.mutationAffinity :: any
		if map and map[id] then
			table.insert(names, def.name)
		end
	end
	for _, baitId in Baits.DisplayOrder do
		local def = Baits.Defs[baitId]
		local map: { [string]: any }? = if field == "unlocksMutations"
			then def.unlocksMutations :: any
			else def.mutationAffinity :: any
		if map and map[id] and Baits.IsCompatible(baitId, biome) then
			table.insert(names, def.name)
		end
	end
	return names
end

-- How to fill one cell of a species' row, e.g. "2.5% at night, or any time with Abyssal Trident".
function MutationIndex.GetCellHint(speciesId: string, id: MutationId): string
	local species = Creatures.Get(speciesId)
	local def = Mutations.Defs[id]
	if not species or not def then
		return ""
	end
	local text: string
	if def.condition == "Never" then
		text = "Any catch without a mutation"
	elseif def.condition == "Always" then
		text = `{pct(def.baseChance)} of catches, any time`
	elseif def.condition == "Night" then
		local unlocks = sourcesFor(id, species.biome, "unlocksMutations")
		text = `{pct(def.baseChance)} at night`
		if #unlocks > 0 then
			text ..= `, or any time with {joinNames(unlocks)}`
		end
	elseif def.condition == "Weather" then
		local parts: { string } = {}
		for _, weatherId: Types.WeatherId in Weather.Order do
			local chance = if def.weatherChance then def.weatherChance[weatherId] or 0 else 0
			if chance > 0 then
				table.insert(parts, `{pct(chance)} in {Weather.Get(weatherId).name}`)
			end
		end
		text = `Only in bad weather: {table.concat(parts, ", ")}`
	else
		local unlocks = sourcesFor(id, species.biome, "unlocksMutations")
		text = `{pct(def.baseChance)} with {joinNames(unlocks)}`
	end
	local boosts = sourcesFor(id, species.biome, "mutationAffinity")
	if #boosts > 0 then
		text ..= ` (2x with {joinNames(boosts)})`
	end
	return text
end

-- One species' bestiary entry: where, which bait, weather, time of day and odds.
function MutationIndex.GetConditions(speciesId: string): { ConditionLine }
	local species = Creatures.Get(speciesId)
	if not species then
		return {}
	end
	local lines: { ConditionLine } = {}

	local water = Biomes.Get(species.biome)
	table.insert(lines, {
		label = "Water",
		text = `{string.upper(string.sub(water.place, 1, 1))}{string.sub(water.place, 2)} ({water.name})`,
	})

	local works: { string } = {}
	local best: { string } = {}
	for _, baitId in Baits.DisplayOrder do
		if Baits.IsCompatible(baitId, species.biome) then
			local def = Baits.Defs[baitId]
			table.insert(works, def.name)
			local multiplier = if def.rarityMultipliers then def.rarityMultipliers[species.rarity] else nil
			if multiplier and multiplier > 1 then
				table.insert(best, `{def.name} ({multiplier}x {species.rarity} odds)`)
			end
		end
	end
	local baitText = table.concat(works, ", ")
	if #best > 0 then
		baitText ..= `. Best: {table.concat(best, ", ")}`
	end
	table.insert(lines, { label = "Bait", text = baitText })

	if Rarities.IsAtLeast(species.rarity, "Rare") then
		local parts: { string } = {}
		for _, weatherId: Types.WeatherId in Weather.Order do
			local bonus = Weather.Get(weatherId).rarePlusBonus
			if bonus > 0 then
				table.insert(parts, `{Weather.Get(weatherId).name} +{pct(bonus)}`)
			end
		end
		table.insert(lines, { label = "Weather", text = `Favours bad weather: {table.concat(parts, ", ")} Rare+ odds` })
	else
		table.insert(lines, { label = "Weather", text = "Any weather" })
	end

	table.insert(lines, {
		label = "Time",
		text = `Bites day and night. Night ({clockText(Weather.NightStart)}-{clockText(Weather.NightEnd)}) brings Bioluminescent`,
	})

	-- Base odds per cast in its water (starter rod, no bait, clear day).
	local odds = Creatures.GetRarityOdds({ luck = 1 })
	local pool = #Creatures.GetPool(species.biome, species.rarity)
	local chance = odds[species.rarity] / math.max(pool, 1)
	table.insert(lines, {
		label = "Odds",
		text = `About 1 in {math.max(1, math.round(1 / chance))} catches here ({species.rarity})`,
	})
	return lines
end

return MutationIndex
