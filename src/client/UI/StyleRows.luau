--!strict
-- Fish Index "Gear Style" rows (integration pass, 2026-12-19): the bobbers, lines and pond trims
-- a player has earned (Config/GearStyles: Angler's Logbook pages and Challenge Tide titles), with
-- the same Wear / Take Off buttons as the Titles rows above them. HUDController's Fish Index tab
-- appends these rows; the server's EquipStyle remote decides ownership.
--
-- Reads only the snapshot: `logbook.cosmetics` (owned Logbook pieces), `logbook.equipped` (worn
-- per kind) and the owned Index titles (Challenge trims come with their title).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local GearStyles = require(Shared.Config.GearStyles)

local Kit = require(script.Parent.Kit)
local ManagementPanel = require(script.Parent.ManagementPanel)

type Row = ManagementPanel.Row
type RowButton = ManagementPanel.Action
-- HUDController's request helper: sends a remote off the UI thread and toasts a refusal.
export type Request = (name: string, onSuccess: ((response: { [string]: any }) -> ())?, ...any) -> ()

local StyleRows = {}

local Color = Kit.Color

-- The pond trim is saved and replicated but not drawn yet (GearStyles header).
local TRIM_NOTE = "Saved to your pond: trims are drawn on the pond banks in a later update."

-- Owned title ids from the Fish Index title views.
local function ownedTitles(rawIndex: any): { [string]: boolean }
	local owned: { [string]: boolean } = {}
	local views = if type(rawIndex) == "table" then rawIndex.titles else nil
	if type(views) == "table" then
		for _, view in views do
			if type(view) == "table" and view.owned == true and type(view.id) == "string" then
				owned[view.id] = true
			end
		end
	end
	return owned
end

-- Appends the section to `rows`: a header, then one row per owned style; a hint row when none.
function StyleRows.Append(rows: { Row }, snapshot: Types.Snapshot, request: Request)
	local view = snapshot.logbook
	local cosmetics: { [string]: boolean } = {}
	if view and type(view.cosmetics) == "table" then
		for _, id in view.cosmetics do
			cosmetics[id] = true
		end
	end
	local equipped: { [string]: string } = if view and type(view.equipped) == "table" then view.equipped else {}
	local titles = ownedTitles((snapshot :: any).index)

	local owned: { GearStyles.StyleDef } = {}
	for _, def in GearStyles.List do
		if GearStyles.Owns(def.id, cosmetics, titles) then
			table.insert(owned, def)
		end
	end

	table.insert(rows, { title = `Gear Style · {#owned}/{#GearStyles.List}` })
	if #owned == 0 then
		table.insert(rows, {
			title = "Bobbers, lines and pond trims",
			color = Color.Shoal,
			subtitle = "Fill Angler's Logbook pages 8, 16 and 24 for a season's bobber, line and pond trim."
				.. "\nFinish a Challenge Tide for its pond trim.",
		})
		return
	end

	for _, def in owned do
		local kind = def.kind
		local worn = equipped[kind] == def.id
		local buttons: { RowButton } = if worn
			then {
				{
					text = "Take Off",
					icon = "PutAway",
					color = Color.Lagoon,
					onClick = function()
						request("EquipStyle", nil, kind, "")
					end,
				},
			}
			else {
				{
					text = "Wear",
					icon = "Equip",
					color = Color.Kelp,
					onClick = function()
						request("EquipStyle", nil, kind, def.id)
					end,
				},
			}
		local note = if kind == "PondTrim" then `\n{TRIM_NOTE}` else ""
		table.insert(rows, {
			title = def.name,
			quality = if worn then "WEARING" else "OWNED",
			color = if worn then Color.Pearl else Color.Lagoon,
			-- The kind as text, the style's own colour as the swatch (never colour alone).
			pills = { { text = string.upper(GearStyles.KindNames[kind] or kind), color = def.colors[1] } },
			subtitle = `{def.howToGet}{note}`,
			buttons = buttons,
		})
	end
end

return StyleRows
