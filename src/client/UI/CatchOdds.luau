--!strict
-- Catch odds sheet (HUD plan step 4, decision D5): rarity tiers with "Your odds now"
-- next to "Base", the in-season species split of each tier, and the factors behind
-- the numbers. Mutation chances are out of scope (D5).
--
-- Every figure comes from the server's GetCatchOdds response, which is built from the
-- cast's own roll context (FishingService.BuildRollContext -> Creatures.GetRarityOdds),
-- so the sheet cannot drift from the roll. The client never computes catch odds: rod,
-- pond, Index, social, live-event and weather modifiers are server-only state.
--
-- Rendered by UI/OddsModal (this module only builds an OddsModal.OddsSheet).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)
local Biomes = require(Shared.Config.Biomes)
local Seasons = require(Shared.Config.Seasons)

local Kit = require(script.Parent.Kit)
local OddsModal = require(script.Parent.OddsModal)

type Rarity = Types.Rarity
type OddsLine = OddsModal.OddsLine
type OddsSheet = OddsModal.OddsSheet

local C = Kit.Color
local CatchOdds = {}

-- Paid-random-items wording, kept identical to OddsModal's note.
local ROUNDING_NOTE = "Rounded figures may not add up to exactly 100%."
-- "1 in N" is added below this percentage, where a percentage alone is hard to read.
local ONE_IN_N_BELOW_PCT = 1
-- Rounded figures that total within this of 100 count as adding up.
local SUM_TOLERANCE = 1e-6

-- The tier percentages from a response map; anything malformed reads as 0.
local function readTierMap(raw: any): { [Rarity]: number }
	local map: { [Rarity]: number } = {}
	for _, rarity: Rarity in Rarities.Order do
		local value = if type(raw) == "table" then raw[rarity] else nil
		map[rarity] = if type(value) == "number" and value == value then value else 0
	end
	return map
end

-- The figure the row shows, read back as a number (Format.Odds rounds).
local function shownPct(pct: number): number
	local text = Format.Odds(pct)
	return tonumber(string.sub(text, 1, -2)) or 0
end

local function tierLabel(rarity: Rarity, pct: number): string
	if pct > 0 and pct < ONE_IN_N_BELOW_PCT then
		return `{rarity} · 1 in {Format.Number(math.floor(100 / pct + 0.5))}`
	end
	return rarity
end

-- Adds one tier row per rarity plus a Total row. Returns the sum of the shown
-- (rounded) figures, for the rounding note. A tier at exactly 0% (the tiers below a
-- floor bait's floor, which cannot bite at all) gets no row: it adds nothing to the total.
local function addTierLines(lines: { OddsLine }, odds: { [Rarity]: number }): number
	local total = 0
	local shownTotal = 0
	for _, rarity: Rarity in Rarities.Order do
		local pct = odds[rarity]
		if pct > 0 then
			table.insert(lines, {
				label = tierLabel(rarity, pct),
				pct = pct,
				color = Kit.RarityColor(rarity),
				rarity = rarity,
			})
			total += pct
			shownTotal += shownPct(pct)
		end
	end
	table.insert(lines, { label = "Total", pct = total, color = C.Mist })
	return shownTotal
end

local function speciesName(speciesId: string): string
	local species = Creatures.Get(speciesId)
	local name = if species then species.name else speciesId
	if Seasons.IsRotating(speciesId) then
		return name .. " (seasonal)"
	end
	return name
end

local function addsUp(shownTotal: number): boolean
	return math.abs(shownTotal - 100) <= SUM_TOLERANCE
end

-- `data` is a successful GetCatchOdds response.
function CatchOdds.Sheet(data: { [string]: any }): OddsSheet
	local odds = readTierMap(data.odds)
	local baseOdds = readTierMap(data.baseOdds)
	local speciesByTier = if type(data.species) == "table" then data.species else {}

	local lines: { OddsLine } = {}
	local allAddUp = true

	table.insert(lines, { label = "Your odds now" })
	allAddUp = addsUp(addTierLines(lines, odds)) and allAddUp

	-- The species split: each tier's chance shared equally by its in-season species,
	-- exactly as Creatures.RollSpecies picks.
	table.insert(lines, { label = "Each fish, now (equal split in its tier)" })
	local speciesTotal = 0
	local speciesShown = 0
	for _, rarity: Rarity in Rarities.Order do
		local rawIds = speciesByTier[rarity]
		local ids: { string } = {}
		-- A tier at 0% (below a floor bait's floor) lists no species.
		if type(rawIds) == "table" and odds[rarity] > 0 then
			for _, id in rawIds do
				if type(id) == "string" then
					table.insert(ids, id)
				end
			end
		end
		local count = #ids
		for _, id in ids do
			local each = odds[rarity] / count
			table.insert(lines, {
				label = speciesName(id),
				pct = each,
				color = Kit.RarityColor(rarity),
				rarity = rarity,
			})
			speciesTotal += each
			speciesShown += shownPct(each)
		end
	end
	table.insert(lines, { label = "Total", pct = speciesTotal, color = C.Mist })
	allAddUp = addsUp(speciesShown) and allAddUp

	table.insert(lines, { label = "Base (no rod, bait, weather or event bonus)" })
	allAddUp = addsUp(addTierLines(lines, baseOdds)) and allAddUp

	local notes: { string } = {
		"Weather, bait, your rod and live events change these numbers. This sheet updates while it is open.",
	}
	if type(data.modifiers) == "table" then
		for _, modifier in data.modifiers do
			if type(modifier) == "table" and type(modifier.label) == "string" and type(modifier.value) == "string" then
				table.insert(notes, `{modifier.label}: {modifier.value}`)
			end
		end
	end
	table.insert(notes, "Mutations are rolled separately and are not included here.")
	if not allAddUp then
		table.insert(notes, ROUNDING_NOTE)
	end

	local biome: Types.Biome? = Biomes.FromValue(data.biome)
	local water = if biome then Biomes.Get(biome).place else "this water"
	local baitId = if type(data.baitId) == "string" then data.baitId else ""
	local baitDef = Baits.Get(baitId)
	local bait = if baitDef then baitDef.name else "a bare hook"
	return {
		title = "CATCH ODDS",
		subtitle = `One cast in {water} with {bait}.`,
		lines = lines,
		notes = notes,
	}
end

return CatchOdds
