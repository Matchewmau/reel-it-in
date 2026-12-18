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
local Expeditions = require(Shared.Config.Expeditions)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Kit)
local OddsModal = require(script.Parent.OddsModal)

type Rarity = Types.Rarity
type OddsLine = OddsModal.OddsLine
type OddsSheet = OddsModal.OddsSheet
type PityInfo = OddsModal.PityInfo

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

-- F5 Secret Compass (Creatures.SecretPity): the bad-luck protection for this water, read from the
-- player's own snapshot (expeditions + secretPity, both server state) through the same rule the
-- server applies (Expeditions.PityStatus). Returns the meter and its notes; no meter before the
-- water's Expedition is finished, just a note saying how to earn it.
local function secretPity(biome: Types.Biome?): (PityInfo?, { string })
	if not biome then
		return nil, {}
	end
	local chain = Expeditions.ForBiome(biome)
	if not chain then
		return nil, {}
	end
	local snapshot = ClientState.Snapshot :: any
	local state = if type(snapshot) == "table" then snapshot.expeditions else nil
	local counters = if type(snapshot) == "table" then snapshot.secretPity else nil
	local status = Expeditions.PityStatus(state, counters, biome)
	if not status.owned then
		return nil,
			{
				`Finish the {chain.name} and every Secret here is guaranteed within {status.threshold} casts.`,
			}
	end
	local notes = {
		if status.ready
			then "Your next cast here is a guaranteed Secret bite."
			else `A Secret is guaranteed within {status.threshold} casts here ({status.casts} so far). Landing one resets it; losing one keeps the count.`,
	}
	return {
		current = status.casts,
		threshold = status.threshold,
		unit = "cast",
		reward = "A Secret",
		color = Kit.RarityColor("Secret"),
	},
		notes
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

	-- The species split, per fish as the server computed it (Creatures.GetCatchOddsReport, the
	-- same weights Creatures.RollSpecies picks with): a fish not in your Index yet is weighted
	-- up within its tier and stays "???" here, as it does in the Index and on the reel.
	local undiscoveredWeight = Creatures.Discovery.UndiscoveredWeight
	table.insert(lines, { label = `Each fish, now (uncaught fish x{undiscoveredWeight})` })
	local speciesTotal = 0
	local speciesShown = 0
	for _, rarity: Rarity in Rarities.Order do
		local rawEntries = speciesByTier[rarity]
		-- A tier at 0% (below a floor bait's floor) lists no species. Named fish first, then
		-- the uncaught ones, so the "???" rows give nothing away by their position.
		local named: { OddsLine } = {}
		local hidden: { OddsLine } = {}
		if type(rawEntries) == "table" and odds[rarity] > 0 then
			for _, entry in rawEntries do
				local pct = if type(entry) == "table" then entry.pct else nil
				if type(pct) == "number" and pct == pct and pct >= 0 then
					local id = entry.id
					local known = entry.known == true and type(id) == "string"
					table.insert(if known then named else hidden, {
						label = if known then speciesName(id) else "??? (not caught yet)",
						pct = pct,
						color = Kit.RarityColor(rarity),
						rarity = rarity,
					})
					speciesTotal += pct
					speciesShown += shownPct(pct)
				end
			end
		end
		table.move(named, 1, #named, #lines + 1, lines)
		table.move(hidden, 1, #hidden, #lines + 1, lines)
	end
	table.insert(lines, { label = "Total", pct = speciesTotal, color = C.Mist })
	allAddUp = addsUp(speciesShown) and allAddUp

	table.insert(lines, { label = "Base (no rod, bait, weather or event bonus)" })
	allAddUp = addsUp(addTierLines(lines, baseOdds)) and allAddUp

	-- At a glance: the figures (and the rounding note the policy wants beside them). What
	-- changes them and how the fish split works sit behind the sheet's DETAILS button.
	local notes: { string } = {}
	if not allAddUp then
		table.insert(notes, ROUNDING_NOTE)
	end
	local boosts: { string } = {}
	if type(data.modifiers) == "table" then
		for _, modifier in data.modifiers do
			if type(modifier) == "table" and type(modifier.label) == "string" and type(modifier.value) == "string" then
				table.insert(boosts, `{modifier.label}: {modifier.value}`)
			end
		end
	end
	table.insert(boosts, "Weather, bait, your rod and live events change these numbers. This sheet updates while open.")
	local details: { Kit.DetailsSection } = {
		{ heading = "What changes your odds", lines = boosts },
		{
			heading = "Which fish",
			lines = {
				`Within a tier, a fish you haven't caught yet is {undiscoveredWeight}x as likely. Uncaught fish show as ???.`,
				"Mutations roll separately and aren't included here.",
			},
		},
	}

	local biome: Types.Biome? = Biomes.FromValue(data.biome)
	local pity, pityNotes = secretPity(biome)
	if #pityNotes > 0 then
		table.insert(details, 1, { heading = "Secret Compass", lines = pityNotes })
	end
	local water = if biome then Biomes.Get(biome).place else "this water"
	local baitId = if type(data.baitId) == "string" then data.baitId else ""
	local baitDef = Baits.Get(baitId)
	local bait = if baitDef then baitDef.name else "a bare hook"
	return {
		title = "CATCH ODDS",
		subtitle = `One cast in {water} with {bait}.`,
		lines = lines,
		notes = notes,
		pity = pity,
		details = details,
		detailsLabel = "WHAT CHANGES THESE",
	}
end

return CatchOdds
