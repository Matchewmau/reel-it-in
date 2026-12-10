--!strict
-- "Odds" disclosure modal for every randomized purchase (Rod Shrine, Bait Crate,
-- Shrine Blessings). Paid-random-items policy: every outcome with its chance, the
-- chances summing to 100%, shown before purchase behind a labelled button, and kept
-- current (Refresh() rebuilds the open sheet when state such as pity changes).
--
-- Sheets are built from the same config the server rolls with (Rods.GetPullOdds,
-- Baits.GetCrateOdds), so the disclosure cannot drift from the roll.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)

local Kit = require(script.Parent.Kit)

type Rarity = Types.Rarity

export type OddsLine = {
	label: string,
	pct: number?, -- nil = section header
	color: Color3?,
}

export type OddsSheet = {
	title: string,
	subtitle: string?,
	lines: { OddsLine },
	notes: { string },
}

export type Handle = {
	Open: (build: () -> OddsSheet) -> (),
	Refresh: () -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local Theme = Kit.Theme
local OddsModal = {}

local ROUNDING_NOTE = "Shown rounded; the exact chances add up to 100%."
local NO_BOOST_NOTE = "No boosts apply: Luck, weather and live events never change these odds."

-- Sheet builders --------------------------------------------------------------------------

local function addPullLines(lines: { OddsLine }, pity: number, guaranteeEpic: boolean)
	local total = 0
	for _, entry in Rods.GetPullOdds(pity, guaranteeEpic) do
		local def = Rods.Get(entry.rodId)
		local rarity: Rarity = entry.rarity
		table.insert(lines, {
			label = `{if def then def.name else entry.rodId} ({rarity})`,
			pct = entry.pct,
			color = Rarities.Get(rarity).color,
		})
		total += entry.pct
	end
	table.insert(lines, { label = "Total", pct = total, color = Theme.SubText })
end

local function pityNotes(pity: number): { string }
	local untilPity = Rods.PullsUntilPity(pity)
	return {
		if untilPity <= 1
			then "Epic+ guaranteed on your next pull."
			else `Epic+ guaranteed in {untilPity} pulls (pity {pity}/{Rods.Gacha.PityThreshold}).`,
		`With pity, the long-run Epic+ rate is {Format.Odds(Rods.ConsolidatedEpicRate() * 100)} per pull ({Format.Odds(
			Rods.EpicPlusChance() * 100
		)} before pity).`,
		"Pity is shared by Gold pulls and Shrine Blessings, and resets on any Epic+.",
		NO_BOOST_NOTE,
		ROUNDING_NOTE,
	}
end

-- One shrine pull at the player's current pity (Gold pulls).
function OddsModal.ShrineSheet(pity: number): OddsSheet
	local lines: { OddsLine } = {}
	table.insert(lines, { label = "Your next pull" })
	addPullLines(lines, pity, false)
	if pity + 1 < Rods.Gacha.PityThreshold then
		table.insert(lines, { label = "Pity pull (guaranteed Epic+)" })
		addPullLines(lines, Rods.Gacha.PityThreshold - 1, false)
	end
	return {
		title = "ROD SHRINE ODDS",
		subtitle = "Each pull gives one rod. Duplicates add a shard toward the rod's next star.",
		lines = lines,
		notes = pityNotes(pity),
	}
end

-- A Robux Shrine Blessing: the first pull is guaranteed Epic+, the rest roll normally.
function OddsModal.BlessingSheet(name: string, pulls: number, pity: number): OddsSheet
	local lines: { OddsLine } = {}
	table.insert(lines, { label = "First pull (guaranteed Epic+)" })
	addPullLines(lines, pity, true)
	if pulls > 1 then
		table.insert(lines, { label = `Pulls 2-{pulls} (each, pity applies)` })
		addPullLines(lines, 0, false)
	end
	return {
		title = string.upper(name) .. " ODDS",
		subtitle = `{pulls} pull{if pulls == 1 then "" else "s"}. Paid with Robux.`,
		lines = lines,
		notes = pityNotes(pity),
	}
end

function OddsModal.CrateSheet(): OddsSheet
	local lines: { OddsLine } = {}
	local total = 0
	for _, entry in Baits.GetCrateOdds() do
		local def = Baits.Get(entry.baitId)
		table.insert(lines, {
			label = `{if def then def.name else entry.baitId} x{entry.amount}`,
			pct = entry.pct,
			color = Theme.Good,
		})
		total += entry.pct
	end
	table.insert(lines, { label = "Total", pct = total, color = Theme.SubText })
	return {
		title = "BAIT CRATE ODDS",
		subtitle = `One bundle per crate ({Format.Number(Baits.Crate.Cost)} Gold).`,
		lines = lines,
		notes = { NO_BOOST_NOTE, ROUNDING_NOTE },
	}
end

-- Modal ----------------------------------------------------------------------------------

function OddsModal.Create(parentGui: ScreenGui): Handle
	local compact = Kit.IsCompact()
	local builder: (() -> OddsSheet)? = nil

	local overlay = Kit.Frame({
		Name = "OddsModalOverlay",
		BackgroundColor3 = Color3.fromRGB(6, 10, 18),
		BackgroundTransparency = 0.42,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = 50,
		Parent = parentGui,
	})

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BackdropDismiss"
	backdrop.Text = ""
	backdrop.BackgroundTransparency = 1
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.AutoButtonColor = false
	backdrop.ZIndex = 50
	backdrop.Parent = overlay

	local root = Kit.Frame({
		Name = "OddsWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if compact then UDim2.fromScale(0.88, 0.86) else UDim2.fromScale(0.5, 0.74),
		BackgroundColor3 = Theme.Panel,
		Active = true,
		ZIndex = 51,
		Parent = overlay,
	})
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(480, 520)
	constraint.Parent = root
	Kit.Corner(root, 12)
	Kit.Gradient(root, Color3.fromRGB(54, 66, 86), Color3.fromRGB(22, 30, 42))
	Kit.Stroke(root, Theme.Brass, 2)

	local title = Kit.Label({
		Name = "Title",
		Font = Kit.FontHeavy,
		TextSize = if compact then 18 else 20,
		TextColor3 = Theme.Gold,
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -80, 0, 26),
		ZIndex = 52,
		Parent = root,
	})
	Kit.TextStroke(title, Theme.PanelDark, 1.5)

	local closeSize = if compact then Kit.Compact.ButtonHeight else 34
	local closeBtn = Kit.ActionButton({
		Name = "Close",
		Text = "X",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		Size = UDim2.fromOffset(closeSize, closeSize),
		ZIndex = 52,
		Parent = root,
	}, Theme.Danger, closeSize)

	local subtitle = Kit.Label({
		Name = "Subtitle",
		Font = Kit.FontBody,
		TextSize = 14,
		TextColor3 = Theme.SubText,
		Position = UDim2.fromOffset(14, 38),
		Size = UDim2.new(1, -28, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 52,
		Parent = root,
	})

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Lines"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(10, 76)
	scroll.Size = UDim2.new(1, -20, 1, -86)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ZIndex = 52
	scroll.Parent = root
	Kit.List(scroll, Enum.FillDirection.Vertical, 4)
	Kit.Padding(scroll, 4, 4)

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function render()
		local build = builder
		if not build then
			return
		end
		local sheet = build()
		title.Text = sheet.title
		subtitle.Text = sheet.subtitle or ""
		clear()
		local order = 0
		for _, line in sheet.lines do
			order += 1
			local pct = line.pct
			if pct == nil then
				Kit.Label({
					Text = string.upper(line.label),
					Font = Kit.FontHeavy,
					TextSize = 14,
					TextColor3 = Theme.Brass,
					Size = UDim2.new(1, -8, 0, 24),
					LayoutOrder = order,
					ZIndex = 53,
					Parent = scroll,
				})
			else
				local row = Kit.Frame({
					Size = UDim2.new(1, -8, 0, if compact then 30 else 26),
					BackgroundColor3 = Theme.PanelDark,
					BackgroundTransparency = 0.35,
					LayoutOrder = order,
					ZIndex = 53,
					Parent = scroll,
				})
				Kit.Corner(row, 6)
				Kit.Label({
					Text = line.label,
					TextSize = 15,
					TextColor3 = line.color or Theme.Text,
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(0.68, -8, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextWrapped = false,
					ZIndex = 54,
					Parent = row,
				})
				Kit.Label({
					Text = Format.Odds(pct),
					TextSize = 15,
					TextXAlignment = Enum.TextXAlignment.Right,
					Position = UDim2.fromScale(0.68, 0),
					Size = UDim2.new(0.32, -8, 1, 0),
					ZIndex = 54,
					Parent = row,
				})
			end
		end
		for _, note in sheet.notes do
			order += 1
			Kit.Label({
				Text = "• " .. note,
				Font = Kit.FontBody,
				TextSize = 13,
				TextColor3 = Theme.SubText,
				Size = UDim2.new(1, -8, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = order,
				ZIndex = 53,
				Parent = scroll,
			})
		end
	end

	local function close()
		builder = nil
		overlay.Visible = false
		clear()
	end

	backdrop.Activated:Connect(close)
	closeBtn.Activated:Connect(close)

	return {
		Open = function(build: () -> OddsSheet)
			builder = build
			overlay.Visible = true
			scroll.CanvasPosition = Vector2.zero
			render()
		end,
		Refresh = function()
			if overlay.Visible then
				render()
			end
		end,
		Close = close,
		IsOpen = function(): boolean
			return overlay.Visible
		end,
	}
end

return OddsModal
