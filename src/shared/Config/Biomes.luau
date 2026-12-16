--!strict
-- The fishing waters (biomes): what each is called, where it is fished and how the
-- UI colours it. One place for every "which biome is this" switch, so a new biome is
-- a row here plus its zone, travel point, species and baits.
--
-- Zones are parts under Workspace.Map.FishingZones with a "Biome" attribute; each
-- biome's Travel destination and TravelPoints marker share its id.
-- Thermal (the Ember Grotto, plan 3.2; shown to players as "Volcanic") is opened by a Tide Reset (plan 3.1); that gate
-- is enforced by the server (reason "BiomeLocked"), never here.

local Types = require(script.Parent.Parent.Types)

type Biome = Types.Biome

export type BiomeDef = {
	id: Biome,
	name: string, -- "Freshwater"
	place: string, -- where it is fished, for sentences: "the River, Falls and Lagoon"
	waterName: string, -- lower case, for status lines: "Line's in the {waterName}..."
	color: Color3, -- pills, filters and travel buttons
	glyph: string, -- one-character landmark glyph on menu cards
}

local Biomes = {}

-- Display / iteration order. Sims and UI iterate this, never a hardcoded pair.
Biomes.Order = { "Freshwater", "Saltwater", "Thermal" } :: { Biome }

-- Keyed by plain string: use Biomes.Get (union-keyed maps trip the analyzer).
Biomes.Defs = {
	Freshwater = {
		id = "Freshwater",
		name = "Freshwater",
		place = "the River, Falls and Lagoon",
		waterName = "river",
		color = Color3.fromRGB(56, 186, 248),
		glyph = "~",
	},
	Saltwater = {
		id = "Saltwater",
		name = "Saltwater",
		place = "The Abyss",
		waterName = "deep",
		color = Color3.fromRGB(122, 108, 255),
		glyph = "O",
	},
	Thermal = {
		id = "Thermal",
		name = "Volcanic", -- the id stays "Thermal" (saves, zones, configs)
		place = "the Ember Grotto",
		waterName = "vent pools",
		-- Warm coral, so the third water never reads as another shade of blue.
		color = Color3.fromRGB(250, 132, 72),
		glyph = "^",
	},
} :: { [string]: BiomeDef }

for _, id: Biome in Biomes.Order do
	local def = Biomes.Defs[id]
	assert(def ~= nil and def.id == id, `Biomes: missing or mismatched def for {id}`)
end

function Biomes.Get(id: Biome): BiomeDef
	return Biomes.Defs[id]
end

-- Validates an untyped value (a zone attribute, a remote argument) as a Biome.
function Biomes.FromValue(value: any): Biome?
	for _, id: Biome in Biomes.Order do
		if id == value then
			return id
		end
	end
	return nil
end

return Biomes
