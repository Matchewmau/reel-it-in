--!strict
-- Mutation table and roll logic (GDD §4 "Mutations").
--
-- Stacking (2026-12-18, owner request; was "at most one mutation"): a creature can carry any number
-- of mutations, Golden and Albino together included, on a Colossal too. Each mutation is rolled
-- independently at catch time (Mutations.RollAll). Value combines by bucket (Grow a Garden's
-- "variant x (1 + sum(m - 1))", reports/Mutation stacking and roster expansion.md): the higher of
-- the colour variants (Golden, Albino) multiplies on the outside, every other mutation (and the
-- lower variant) adds its multiplier - 1 inside one bracket. All five together pay x46.25, not the
-- x900 a straight product would; one mutation alone still pays exactly its own multiplier. CreatureInstance.mutation stays as the
-- primary (highest-multiplier) mutation for code that shows one badge or one tint.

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

-- Every mutation a catch gets: one independent roll per mutation, rarest first (the order of
-- RollOrder). Empty = Normal. Every RollOrder entry draws one number whatever happens, so a
-- given rng seed always consumes the same amount of randomness.
function Mutations.RollAll(rng: Random, ctx: RollContext): { MutationId }
	local list: { MutationId } = {}
	for _, id: MutationId in Mutations.RollOrder do
		local chance = Mutations.GetChance(id, ctx)
		local roll = rng:NextNumber()
		if chance > 0 and roll < chance then
			table.insert(list, id)
		end
	end
	return list
end

-- The primary mutation of a list: the highest multiplier ("Normal" for an empty list).
-- RollOrder is rarest first and multipliers rise with rarity, so this is the first entry
-- after Normalize; it is computed rather than assumed so a retuned multiplier can't break it.
function Mutations.Primary(list: { MutationId }): MutationId
	local best: MutationId = "Normal"
	local bestMult = 1
	for _, id: MutationId in list do
		local mult = Mutations.GetMultiplier(id)
		if id ~= "Normal" and (best == "Normal" or mult > bestMult) then
			best = id
			bestMult = mult
		end
	end
	return best
end

-- Sorts a list into RollOrder (rarest first) and drops duplicates, unknown ids and "Normal".
function Mutations.Normalize(list: { MutationId }): { MutationId }
	local present: { [MutationId]: boolean } = {}
	for _, id: MutationId in list do
		if id ~= "Normal" and Mutations.Defs[id] ~= nil then
			present[id] = true
		end
	end
	local out: { MutationId } = {}
	for _, id: MutationId in Mutations.RollOrder do
		if present[id] then
			table.insert(out, id)
		end
	end
	return out
end

-- Every mutation a creature (or pond fish / best-catch row) carries, rarest first. Saves from
-- before stacking have only `mutation`, so this falls back to it.
function Mutations.ListOf(item: { mutation: MutationId, mutations: { MutationId }? }): { MutationId }
	if item.mutations ~= nil then
		return Mutations.Normalize(item.mutations)
	end
	if item.mutation ~= nil and item.mutation ~= "Normal" then
		return { item.mutation }
	end
	return {}
end

-- Colour variants: at most one multiplies on the outside of the bracket (the highest).
Mutations.Variants = { Golden = true, Albino = true } :: { [MutationId]: boolean }

-- Bucket formula: variant x (1 + sum(multiplier - 1) of the rest). One mutation = its own
-- multiplier, none = 1. Golden + Void-Touched = 2.5 x 10 = 25; all five = 2.5 x 18.5 = 46.25.
function Mutations.CombinedMultiplier(list: { MutationId }): number
	local normalized = Mutations.Normalize(list)
	local variant: MutationId? = nil
	for _, id: MutationId in normalized do
		if
			Mutations.Variants[id]
			and (variant == nil or Mutations.GetMultiplier(id) > Mutations.GetMultiplier(variant))
		then
			variant = id
		end
	end
	local bracket = 1
	for _, id: MutationId in normalized do
		if id ~= variant then
			bracket += Mutations.GetMultiplier(id) - 1
		end
	end
	return (if variant then Mutations.GetMultiplier(variant) else 1) * bracket
end

-- Does the list contain `id`?
function Mutations.Has(list: { MutationId }, id: MutationId): boolean
	return table.find(list, id) ~= nil
end

-- Display names joined for a name prefix, primary first: "Void-Touched Golden Albino". "" when none.
function Mutations.PrefixName(list: { MutationId }): string
	local names: { string } = {}
	for _, id: MutationId in Mutations.Normalize(list) do
		table.insert(names, Mutations.Get(id).name)
	end
	return table.concat(names, " ")
end

-- "Golden Albino Spotted Koi": the species (or any) name with every mutation in front of it.
function Mutations.WithPrefix(list: { MutationId }, name: string): string
	local prefix = Mutations.PrefixName(list)
	return if prefix == "" then name else `{prefix} {name}`
end

-- A known mutation id from untrusted input (a remote argument, an attribute, a chat word), else nil.
function Mutations.FromValue(value: any): MutationId?
	if type(value) == "string" and Mutations.Defs[value :: any] ~= nil then
		return value :: any
	end
	return nil
end

-- Most ids one list may name: there are only so many mutations, so anything longer is junk.
Mutations.MaxListInput = 16

-- Parses a mutation list from untrusted input: an array of ids, or one string of ids joined by
-- "+" or "," ("Golden+VoidTouched"). "Normal" (or "") means none. Returns the normalized list, or
-- nil and the offending token when anything is unknown, so a typo is refused, never dropped.
function Mutations.ParseList(value: any): ({ MutationId }?, string?)
	local tokens: { any } = {}
	if type(value) == "string" then
		for token in string.gmatch(value, "[^%+,]+") do
			table.insert(tokens, (string.gsub(token, "^%s*(.-)%s*$", "%1")))
		end
	elseif type(value) == "table" then
		for _, token in value do
			if #tokens >= Mutations.MaxListInput then
				return nil, "too many mutations"
			end
			table.insert(tokens, token)
		end
	elseif value ~= nil then
		return nil, tostring(value)
	end
	if #tokens > Mutations.MaxListInput then
		return nil, "too many mutations"
	end
	local list: { MutationId } = {}
	for _, token in tokens do
		local id = Mutations.FromValue(token)
		if id == nil then
			return nil, tostring(token)
		end
		table.insert(list, id)
	end
	return Mutations.Normalize(list), nil
end

-- Player attribute form of a list (HeldMutations): ids joined by "," rarest first; "" when none.
function Mutations.ToAttribute(list: { MutationId }): string
	return table.concat(Mutations.Normalize(list), ",")
end

-- Reads an attribute written by ToAttribute; unknown ids are skipped (display only).
function Mutations.FromAttribute(value: any): { MutationId }
	local list: { MutationId } = {}
	if type(value) == "string" then
		for token in string.gmatch(value, "[^,]+") do
			local id = Mutations.FromValue(token)
			if id then
				table.insert(list, id)
			end
		end
	end
	return Mutations.Normalize(list)
end

-- The single-mutation roll from before stacking, kept for callers that need one id: the
-- primary of RollAll.
function Mutations.Roll(rng: Random, ctx: RollContext): MutationId
	return Mutations.Primary(Mutations.RollAll(rng, ctx))
end

return Mutations
