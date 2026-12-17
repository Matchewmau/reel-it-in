--!strict
-- Mutation table and roll logic (GDD §4 "Mutations").
--
-- A creature carries at most one mutation. Rolls go from rarest to most
-- common so a lucky Void-Touched roll is never masked by an Albino one.

local Types = require(script.Parent.Parent.Types)
local Weather = require(script.Parent.Weather)

type MutationId = Types.MutationId
type WeatherId = Types.WeatherId

export type MutationVisual = {
	tint: Color3?, -- body colour the palette is blended toward
	tintStrength: number, -- 0..1 blend amount
	material: Enum.Material?, -- body material override
	finNeon: Color3?, -- fins / lure switch to Neon in this colour
	light: Color3?, -- PointLight on the RootPart
	particle: Color3?, -- sparkle emitter on AuraAttachment
}

export type MutationDef = {
	id: MutationId,
	name: string,
	multiplier: number,
	-- Chance when the mutation's condition is met.
	baseChance: number,
	-- "Always": no condition. "Night": needs night or an unlock.
	-- "Weather": chance comes from weatherChance. "Unlock": needs a rod/bait unlock.
	condition: "Always" | "Night" | "Weather" | "Unlock" | "Never",
	weatherChance: { [WeatherId]: number }?,
	description: string,
	visual: MutationVisual,
	-- UI badge colour: the mutation pill in the Backpack, Index and catch cards. Mutation owns a
	-- corner pill (rarity owns the frame), so the world tint and the UI share one source
	-- (reports/Reel It In UI redesign.md, "Rarity needs a conventional order"). Badge hues stay
	-- clear of every Config/Rarities colour (grey, green, blue, purple, orange, rose-magenta),
	-- so a mutation pill never reads as a rarity.
	badge: Color3,
	-- Optional light rim for a badge too dark to stand out on the dark panels on its own.
	badgeRim: Color3?,
}

export type RollContext = {
	mutationBonus: number, -- rod "+X% Mutation", applied as a relative boost to every chance
	isNight: boolean,
	weather: WeatherId,
	affinity: { [MutationId]: number }?, -- per-mutation odds multipliers (rod x bait)
	unlocked: { [MutationId]: boolean }?, -- conditions bypassed by rod/bait
}

local Mutations = {}

Mutations.MaxChance = 0.9

Mutations.Defs = {
	Normal = {
		id = "Normal",
		name = "Normal",
		multiplier = 1.0,
		baseChance = 0,
		condition = "Never",
		description = "Standard VoxelMorph palette.",
		badge = Color3.fromRGB(168, 180, 198), -- neutral slate
		visual = { tintStrength = 0 },
	},
	Albino = {
		id = "Albino",
		name = "Albino",
		multiplier = 1.5,
		baseChance = 0.08,
		condition = "Always",
		description = "White/pastel body with a sparkle trail.",
		badge = Color3.fromRGB(238, 232, 255), -- pale pearl
		visual = {
			tint = Color3.fromRGB(250, 246, 255),
			tintStrength = 0.85,
			particle = Color3.fromRGB(255, 255, 255),
		},
	},
	Golden = {
		id = "Golden",
		name = "Golden",
		multiplier = 2.5,
		baseChance = 0.03,
		condition = "Always",
		description = "Reflective gold body shedding coin particles.",
		-- Metallic gold, kept off Legendary orange (255,150,36) and the Sun currency yellow.
		badge = Color3.fromRGB(230, 200, 90), -- was 255,208,68 (coin gold)
		visual = {
			tint = Color3.fromRGB(255, 200, 40),
			tintStrength = 0.9,
			material = Enum.Material.Metal,
			particle = Color3.fromRGB(255, 221, 87),
		},
	},
	Bioluminescent = {
		id = "Bioluminescent",
		name = "Bioluminescent",
		multiplier = 4.0,
		baseChance = 0.025,
		condition = "Night",
		description = "Glowing cyan/magenta fins. Appears at night or with deep-water bait.",
		badge = Color3.fromRGB(62, 234, 255), -- glow cyan
		visual = {
			tintStrength = 0,
			finNeon = Color3.fromRGB(0, 240, 255),
			light = Color3.fromRGB(80, 220, 255),
			particle = Color3.fromRGB(255, 80, 230),
		},
	},
	StormCharged = {
		id = "StormCharged",
		name = "Storm-Charged",
		multiplier = 6.0,
		baseChance = 0,
		condition = "Weather",
		weatherChance = { Clear = 0, Rain = 0.06, Storm = 0.15 }, -- GDD/initial: Clear 0, Rain 0.005, Storm 0.02
		description = "Crackling with electricity. Only hooks during rain and thunderstorms.",
		-- Pale electric yellow-white: the old lightning blue read as Rare (56,150,255).
		badge = Color3.fromRGB(240, 240, 150), -- was 130,188,255 (lightning blue)
		visual = {
			tint = Color3.fromRGB(120, 170, 255),
			tintStrength = 0.35,
			finNeon = Color3.fromRGB(255, 244, 120),
			light = Color3.fromRGB(190, 220, 255),
			particle = Color3.fromRGB(255, 250, 170),
		},
	},
	VoidTouched = {
		id = "VoidTouched",
		name = "Void-Touched",
		multiplier = 10.0,
		baseChance = 0.005,
		condition = "Unlock",
		description = "Obsidian core wrapped in a purple glitch aura. Needs a Mythic rod or void-grade bait.",
		-- Near-black violet-grey with a light rim: the old violet read as Epic (178,92,255).
		badge = Color3.fromRGB(60, 40, 80), -- was 196,104,255 (void violet)
		badgeRim = Color3.fromRGB(214, 208, 228),
		visual = {
			tint = Color3.fromRGB(22, 12, 34),
			tintStrength = 0.92,
			finNeon = Color3.fromRGB(190, 70, 255),
			light = Color3.fromRGB(170, 60, 255),
			particle = Color3.fromRGB(200, 90, 255),
		},
	},
} :: { [MutationId]: MutationDef }

-- Rim colour for a mutation badge: its light rim when it has one, else the badge colour.
function Mutations.BadgeRimColor(id: MutationId): Color3
	local def = Mutations.Defs[id]
	if def and def.badgeRim then
		return def.badgeRim
	end
	return Mutations.BadgeColor(id)
end

-- Rarest first.
local ROLL_ORDER: { MutationId } = { "VoidTouched", "StormCharged", "Bioluminescent", "Golden", "Albino" }
Mutations.RollOrder = ROLL_ORDER

function Mutations.Get(id: MutationId): MutationDef
	return Mutations.Defs[id]
end

-- UI badge colour for a mutation (falls back to Normal's for an unknown id).
function Mutations.BadgeColor(id: MutationId): Color3
	local def = Mutations.Defs[id]
	return if def then def.badge else Mutations.Get("Normal").badge
end

function Mutations.GetMultiplier(id: MutationId): number
	local def = Mutations.Defs[id]
	return if def then def.multiplier else 1
end

-- Final chance for one mutation under the given context (0 when unavailable).
function Mutations.GetChance(id: MutationId, ctx: RollContext): number
	local def = Mutations.Defs[id]
	local unlocked = ctx.unlocked ~= nil and ctx.unlocked[id] == true
	local chance = 0

	if def.condition == "Always" then
		chance = def.baseChance
	elseif def.condition == "Night" then
		if ctx.isNight or unlocked then
			chance = def.baseChance
		end
	elseif def.condition == "Weather" then
		chance = if def.weatherChance then def.weatherChance[ctx.weather] or 0 else 0
	elseif def.condition == "Unlock" then
		if unlocked then
			chance = def.baseChance
		end
	end

	if chance <= 0 then
		return 0
	end

	local affinity = if ctx.affinity then ctx.affinity[id] or 1 else 1
	local weatherMult = if def.condition ~= "Weather" then Weather.Get(ctx.weather).mutationMultiplier else 1
	return math.clamp(chance * weatherMult * affinity * (1 + ctx.mutationBonus), 0, Mutations.MaxChance)
end

-- The relative "+X% Mutation" of one cast: the rod's and the bait's (its tier perk) multiply, then
-- the live-event multiplier. Shared by the cast and tools/sim/economy.luau.
function Mutations.CombineBonus(rodBonus: number, baitBonus: number, liveMultiplier: number): number
	return (1 + rodBonus) * (1 + baitBonus) * liveMultiplier - 1
end

-- Rod and bait mutation affinities multiply together; unlocks are OR-ed. One definition for the
-- cast (FishingService.handleCast) and for tools/sim/economy.luau, so the sim checks the real merge.
function Mutations.MergeAffinity(a: { [MutationId]: number }?, b: { [MutationId]: number }?): { [MutationId]: number }
	local merged: { [MutationId]: number } = {}
	if a then
		for id: MutationId, value in a do
			merged[id] = value
		end
	end
	if b then
		for id: MutationId, value in b do
			merged[id] = (merged[id] or 1) * value
		end
	end
	return merged
end

function Mutations.MergeUnlocks(a: { [MutationId]: boolean }?, b: { [MutationId]: boolean }?): { [MutationId]: boolean }
	local merged: { [MutationId]: boolean } = {}
	if a then
		for id: MutationId, value in a do
			merged[id] = value
		end
	end
	if b then
		for id: MutationId, value in b do
			merged[id] = merged[id] or value
		end
	end
	return merged
end

function Mutations.Roll(rng: Random, ctx: RollContext): MutationId
	for _, id: MutationId in Mutations.RollOrder do
		local chance = Mutations.GetChance(id, ctx)
		if chance > 0 and rng:NextNumber() < chance then
			return id
		end
	end
	return "Normal"
end

return Mutations
