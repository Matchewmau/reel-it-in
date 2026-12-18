--!strict
-- Wearable gear styles (integration pass, 2026-12-19): the bobber, line and pond trim a player
-- shows. Two sources, one list, so the server's EquipStyle check, the Fish Index "Gear Style"
-- rows and the renderers read the same table:
--   * the Angler's Logbook season pieces (Config/Logbook Cosmetics, pages 8 / 16 / 24), owned
--     when the id is in `profile.logbook.cosmetics`;
--   * the Challenge Tide pond trims (Config/Prestige ChallengeTides `trimId`), owned while the
--     rule's title is in `profile.titles.owned` (the trim is derived from the title).
--
-- One style per kind is worn; it is saved in `profile.logbook.equipped` (kind -> id, "" or
-- missing = the default look) and replicated as the Player attributes in `Attributes`, so every
-- client can draw it on that player's gear. Cosmetic only: no stat, odds or Gold effect.
--
-- Renderers: FishingVisualController tints the bobber and the line; PondVisualController draws the
-- pond trim on the owner's pond banks (`Trim` and `TrimLayout` below).

local Logbook = require(script.Parent.Logbook)
local Prestige = require(script.Parent.Prestige)

local GearStyles = {}

export type Kind = "Bobber" | "Line" | "PondTrim"
export type StyleDef = {
	id: string,
	kind: Kind,
	name: string,
	-- colors[1] is the main colour (bobber top, the line, trim stone), colors[2] the second
	-- (bobber bottom, trim accent); a one-colour style repeats colors[1].
	colors: { Color3 },
	source: "Logbook" | "Challenge",
	titleId: string?, -- Challenge: the title that owns the trim
	howToGet: string, -- one line for the Fish Index row
}

GearStyles.Kinds = { "Bobber", "Line", "PondTrim" } :: { Kind }
GearStyles.KindNames = { Bobber = "Bobber", Line = "Line", PondTrim = "Pond Trim" } :: { [string]: string }

-- Player attributes the server sets from `profile.logbook.equipped` (nil = default look).
GearStyles.Attributes = {
	Bobber = "BobberStyle",
	Line = "LineStyle",
	PondTrim = "PondTrimStyle",
} :: { [string]: string }

-- EquipStyle: one request per player per this many seconds (the EquipTitle limit).
GearStyles.EquipRateSeconds = 0.5

-- Challenge trims carry no colours in Config/Prestige. Display and renderer colours, kept off
-- the rarity hues: weathered iron, driftwood, sage stone.
local CHALLENGE_TRIM_COLORS: { [string]: { Color3 } } = {
	BareHookTrim = { Color3.fromRGB(122, 112, 102), Color3.fromRGB(196, 184, 160) },
	DriftwoodTrim = { Color3.fromRGB(150, 108, 66), Color3.fromRGB(214, 184, 140) },
	OneWaterTrim = { Color3.fromRGB(132, 148, 150), Color3.fromRGB(186, 214, 196) },
}

local list: { StyleDef } = {}
local byId: { [string]: StyleDef } = {}

local function add(def: StyleDef)
	assert(byId[def.id] == nil, `GearStyles: duplicate style {def.id}`)
	assert(#def.colors >= 1, `GearStyles: {def.id} has no colour`)
	byId[def.id] = def
	table.insert(list, def)
end

local PAGE_FOR_KIND: { [string]: number } = {}
for page, kind in Logbook.CosmeticPages do
	PAGE_FOR_KIND[kind] = page
end
-- The season theme that pays each piece ("Mistwater Log").
local THEME_FOR_PIECE: { [string]: string } = {}
for _, theme in Logbook.Themes do
	for _, id in theme.cosmetics do
		THEME_FOR_PIECE[id] = theme.name
	end
end

for _, cosmetic in Logbook.Cosmetics do
	local kind: Kind = cosmetic.kind
	add({
		id = cosmetic.id,
		kind = kind,
		name = cosmetic.name,
		colors = cosmetic.colors,
		source = "Logbook",
		titleId = nil,
		howToGet = `Angler's Logbook: page {PAGE_FOR_KIND[kind] or "?"} of a {THEME_FOR_PIECE[cosmetic.id] or "Logbook"} season.`,
	})
end

-- The three One Water rules share one trim (and one title): listed once, named by the part of
-- the rule name before the colon ("One Water").
local rulesPerTrim: { [string]: number } = {}
for _, rule in Prestige.ChallengeTides.Rules do
	rulesPerTrim[rule.trimId] = (rulesPerTrim[rule.trimId] or 0) + 1
end
for _, rule in Prestige.ChallengeTides.Rules do
	if byId[rule.trimId] == nil then
		local ruleName = if (rulesPerTrim[rule.trimId] or 0) > 1
			then `any {string.match(rule.name, "^(.-):") or rule.name}`
			else `the {rule.name}`
		add({
			id = rule.trimId,
			kind = "PondTrim",
			name = rule.trimName,
			colors = CHALLENGE_TRIM_COLORS[rule.trimId] or { Color3.fromRGB(150, 150, 150) },
			source = "Challenge",
			titleId = rule.titleId,
			howToGet = `Finish a Tide under {ruleName} Challenge Tide rule.`,
		})
	end
end

GearStyles.List = list

-- Pond trim rendering (PondVisualController, client only) ------------------------------------------
-- A coping band on the bank top round the shown tier's water (colors[1], the style's material), a
-- thin inlay stripe along it, a raised cap on each corner and studs along each side (colors[2]).
-- Built from plain anchored parts (no lights, no particles, no collision or queries), one Model per
-- pond. Low VFX keeps the band and the caps (8 parts), the full look is 16. Sizes in studs.
--   Map facts (tools/studio/BuildGreybox, GreyboxVersion 6): the bank top is 0.6 under the walkable
--   lid (y = 0) and the hole is dug 3 studs past the 70-stud top tier, so the band (1.4 wide) always
--   lies on the bank and nothing rises above the lid (players walk over the hole on the lid).
GearStyles.Trim = {
	BandWidth = 1.4, -- out from the water's edge; <= 2 so it fits the 3-stud lip at the top tier
	BandHeight = 0.3, -- above the bank top
	InlayWidth = 0.3, -- a stripe down the middle of the band
	InlayHeight = 0.06, -- above the band
	CapHeight = 0.55, -- corner caps (BandWidth square); their tops sit just under the lid
	StudSize = 0.7, -- square
	StudHeight = 0.25, -- tops at 0.55 over the bank, under the lid
	StudsPerSide = 1, -- evenly spaced along each side
	MaxRise = 0.6, -- nothing may rise more than this over the bank top (the lid is 0.6 above it)
	MaxParts = 16, -- the full look's part count (6 ponds: <= 96 parts in a full server)
	LowVfxRoles = { Band = true, Cap = true } :: { [string]: boolean }, -- what Low VFX keeps
	DefaultMaterial = Enum.Material.Slate,
}

export type TrimLook = {
	material: Enum.Material, -- the band and the caps
	glow: boolean, -- the inlay is Neon (a glint, not a light); SmoothPlastic otherwise
}

-- Per-style material. Kept off Neon for the big pieces so a trim reads as stone / wood from across
-- the map without competing with the Gold Aura (a Neon rim at the waterline, Monetization.GoldAura).
local TRIM_LOOKS: { [string]: TrimLook } = {
	MistTrim = { material = Enum.Material.Slate, glow = false },
	SunTrim = { material = Enum.Material.WoodPlanks, glow = false },
	FrostTrim = { material = Enum.Material.Ice, glow = true },
	BareHookTrim = { material = Enum.Material.CorrodedMetal, glow = false },
	DriftwoodTrim = { material = Enum.Material.Wood, glow = false },
	OneWaterTrim = { material = Enum.Material.Cobblestone, glow = false },
}

function GearStyles.TrimLook(id: string): TrimLook
	return TRIM_LOOKS[id] or { material = GearStyles.Trim.DefaultMaterial, glow = false }
end

export type TrimRole = "Band" | "Inlay" | "Cap" | "Stud"
export type TrimPiece = {
	name: string,
	role: TrimRole,
	size: Vector3,
	-- Centre in the pond's Water space, relative to (0, bank top, 0): x / z from the pond's centre,
	-- y up from the bank top. The renderer adds the bank top and multiplies by Water.CFrame.
	offset: Vector3,
}

-- Every trim piece for a pond showing `footprint` (studs, square: PondConfig.GrowthTier). Pure, so
-- tools/test/gearstyles.luau checks the part budget and that nothing leaves the bank or rises
-- above the lid at any tier.
function GearStyles.TrimLayout(footprint: number, lowVfx: boolean): { TrimPiece }
	local cfg = GearStyles.Trim
	local half = footprint / 2
	local w = cfg.BandWidth
	local mid = half + w / 2 -- the band's centre line
	local h = cfg.BandHeight
	local pieces: { TrimPiece } = {}
	local function piece(name: string, role: TrimRole, size: Vector3, offset: Vector3)
		if lowVfx and not cfg.LowVfxRoles[role] then
			return
		end
		table.insert(pieces, { name = name, role = role, size = size, offset = offset })
	end
	-- North / south bands run the full outer length; east / west fit between them.
	local outer = footprint + w * 2
	piece("BandN", "Band", Vector3.new(outer, h, w), Vector3.new(0, h / 2, -mid))
	piece("BandS", "Band", Vector3.new(outer, h, w), Vector3.new(0, h / 2, mid))
	piece("BandE", "Band", Vector3.new(w, h, footprint), Vector3.new(mid, h / 2, 0))
	piece("BandW", "Band", Vector3.new(w, h, footprint), Vector3.new(-mid, h / 2, 0))
	local iy = h + cfg.InlayHeight / 2
	piece("InlayN", "Inlay", Vector3.new(footprint, cfg.InlayHeight, cfg.InlayWidth), Vector3.new(0, iy, -mid))
	piece("InlayS", "Inlay", Vector3.new(footprint, cfg.InlayHeight, cfg.InlayWidth), Vector3.new(0, iy, mid))
	piece("InlayE", "Inlay", Vector3.new(cfg.InlayWidth, cfg.InlayHeight, footprint), Vector3.new(mid, iy, 0))
	piece("InlayW", "Inlay", Vector3.new(cfg.InlayWidth, cfg.InlayHeight, footprint), Vector3.new(-mid, iy, 0))
	local capSize = Vector3.new(w, cfg.CapHeight, w)
	for index, corner in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		piece(`Cap{index}`, "Cap", capSize, Vector3.new(corner[1] * mid, cfg.CapHeight / 2, corner[2] * mid))
	end
	local studSize = Vector3.new(cfg.StudSize, cfg.StudHeight, cfg.StudSize)
	local sy = h + cfg.StudHeight / 2
	for k = 1, cfg.StudsPerSide do
		local along = -half + footprint * k / (cfg.StudsPerSide + 1)
		piece(`StudN{k}`, "Stud", studSize, Vector3.new(along, sy, -mid))
		piece(`StudS{k}`, "Stud", studSize, Vector3.new(-along, sy, mid))
		piece(`StudE{k}`, "Stud", studSize, Vector3.new(mid, sy, along))
		piece(`StudW{k}`, "Stud", studSize, Vector3.new(-mid, sy, -along))
	end
	return pieces
end

function GearStyles.Get(id: string): StyleDef?
	return byId[id]
end

-- "Bobber" / "Line" / "PondTrim" from any value (nil when it is not one).
function GearStyles.KindFromValue(value: any): Kind?
	for _, kind: Kind in GearStyles.Kinds do
		if kind == value then
			return kind
		end
	end
	return nil
end

-- Does a player own `id`? `cosmetics` = the owned Logbook pieces (profile.logbook.cosmetics,
-- or the snapshot's sorted list turned into a set), `titles` = the owned title ids.
function GearStyles.Owns(id: string, cosmetics: { [string]: boolean }?, titles: { [string]: boolean }?): boolean
	local def = byId[id]
	if not def then
		return false
	end
	if def.source == "Logbook" then
		return cosmetics ~= nil and cosmetics[id] == true
	end
	local titleId = def.titleId
	return titleId ~= nil and titles ~= nil and titles[titleId] == true
end

-- The style a Player attribute names, if it is a known style of that kind (nil = default look).
function GearStyles.FromAttribute(player: Player, kind: Kind): StyleDef?
	local raw = player:GetAttribute(GearStyles.Attributes[kind])
	local def = if type(raw) == "string" then byId[raw] else nil
	return if def and def.kind == kind then def else nil
end

return GearStyles
