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
-- Renderers: FishingVisualController tints the bobber and the line. The pond trim is saved and
-- replicated but not drawn yet (it belongs on PondVisualController's banks; handoff).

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
