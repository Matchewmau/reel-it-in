--!strict
-- Live-event chip (Phase 2.3): a small, non-interactive line under the weather
-- forecast chip, top centre.
--   active event:   "★ Winter Storm Weekend · 1d 4h left"  + "1.5x Luck · Featured: Abyssal Angler"
--   boost, no event: "★ Live boost: 2x Gold"
--   otherwise:      "Next: Golden Hour in 2d 4h" or "Next update in 2d 4h" (whichever is sooner)
-- Everything is read from the server's Workspace attributes (LiveConfigService), so
-- each countdown is the real schedule. It never links to a shop or a Robux offer.

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local LiveEvents = require(Shared.Config.LiveEvents)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)

local Kit = require(script.Parent.Parent.UI.Kit)

-- Lagoon tokens: an Abyss chip for the quiet "next" countdown, a Lagoon chip with Brass trim for
-- a running event or boost (information, so never Sun, which is kept for Gold itself).
local C = Kit.Color
local T = Kit.Tokens

local LiveEventController = {}

-- Layout mirrors HUDController's top-centre stack: weather banner at topMargin (58
-- tall), forecast chip at topMargin + 60 (22 tall), this chip 4 px below it. Toasts
-- start at y = 146, so the two-line chip (36 tall) ends above them on every layout.
local GAP_BELOW_FORECAST = 86
local SINGLE_HEIGHT = 22
local DOUBLE_HEIGHT = 36
local REFRESH_SECONDS = 1
local TEXT_PAD = 16 -- design px of chip beyond the wider of its two lines
-- The chip grows to fit its text instead of truncating, up to this width. It stays clear of
-- the sidebar column (ends at x ~310) and the Gold card on the smallest landscape phone.
local MAX_WIDTH_DESKTOP = 420
local MAX_WIDTH_COMPACT = 300

local ATTRIBUTES = {
	"LiveEvent",
	"LiveEventEndsAt",
	"LiveEventSpecies",
	"LiveEventBait",
	"LiveEventNext",
	"LiveEventNextAt",
	"LiveLuck",
	"LiveGold",
	"LiveMutation",
	"NextUpdateAt",
}

local chip: Frame
local chipWidth = 0
local maxChipWidth = 0
local gradient: UIGradient
local stroke: UIStroke
local titleLabel: TextLabel
local detailLabel: TextLabel

local function countdown(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 86_400 then
		return `{s // 86_400}d {(s % 86_400) // 3600}h`
	elseif s >= 3600 then
		return `{s // 3600}h {(s % 3600) // 60}m`
	elseif s >= 60 then
		return `{s // 60}m`
	end
	return "<1m"
end

local function numberAttr(name: string): number?
	local value = Workspace:GetAttribute(name)
	return if type(value) == "number" and value == value then value else nil
end

local function stringAttr(name: string): string?
	local value = Workspace:GetAttribute(name)
	return if type(value) == "string" and value ~= "" then value else nil
end

local function multipliers(): LiveEvents.Multipliers
	return {
		luck = numberAttr("LiveLuck") or 1,
		gold = numberAttr("LiveGold") or 1,
		mutation = numberAttr("LiveMutation") or 1,
	}
end

local function featuredText(): string?
	local parts: { string } = {}
	local speciesId = stringAttr("LiveEventSpecies")
	local species = if speciesId then Creatures.Get(speciesId) else nil
	if species then
		table.insert(parts, species.name)
	end
	local baitId = stringAttr("LiveEventBait")
	local bait = if baitId then Baits.Get(baitId) else nil
	if bait then
		table.insert(parts, bait.name)
	end
	return if #parts > 0 then "Featured: " .. table.concat(parts, " & ") else nil
end

local function setStyle(active: boolean)
	if active then
		gradient.Color = ColorSequence.new(C.Lagoon, C.LagoonDark)
		stroke.Color = C.Brass
		titleLabel.TextColor3 = C.Foam
		detailLabel.TextColor3 = C.Foam
	else
		gradient.Color = ColorSequence.new(C.Abyss, C.Ink)
		stroke.Color = C.Shoal
		titleLabel.TextColor3 = C.Foam
		detailLabel.TextColor3 = C.Mist
	end
end

local function textWidth(label: TextLabel, text: string): number
	return TextService:GetTextSize(text, label.TextSize, label.Font, Vector2.new(10_000, 100)).X
end

local function show(title: string, detail: string?, active: boolean)
	setStyle(active)
	titleLabel.Text = title
	detailLabel.Text = detail or ""
	detailLabel.Visible = detail ~= nil
	-- Widen to the longer line (never below the stack width, never past the cap; past the
	-- cap the label still truncates rather than overflowing).
	local needed = textWidth(titleLabel, title)
	if detail then
		needed = math.max(needed, textWidth(detailLabel, detail))
	end
	local width = math.clamp(math.ceil(needed) + TEXT_PAD, chipWidth, math.max(chipWidth, maxChipWidth))
	chip.Size = UDim2.fromOffset(width, if detail then DOUBLE_HEIGHT else SINGLE_HEIGHT)
	titleLabel.Size = UDim2.new(1, -12, 0, if detail then 18 else SINGLE_HEIGHT)
	chip.Visible = true
end

local function refresh()
	if not chip then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local boost = LiveEvents.Describe(multipliers())

	local name = stringAttr("LiveEvent")
	local endsAt = numberAttr("LiveEventEndsAt")
	if name and endsAt and endsAt > now then
		local detailParts: { string } = {}
		if boost ~= "" then
			table.insert(detailParts, boost)
		end
		local featured = featuredText()
		if featured then
			table.insert(detailParts, featured)
		end
		show(
			`★ {name} · {countdown(endsAt - now)} left`,
			if #detailParts > 0 then table.concat(detailParts, " · ") else nil,
			true
		)
		return
	end

	if boost ~= "" then
		show(`★ Live boost: {boost}`, nil, true)
		return
	end

	local nextName = stringAttr("LiveEventNext")
	local nextAt = numberAttr("LiveEventNextAt")
	local updateAt = numberAttr("NextUpdateAt")
	local eventSoon = nextName ~= nil and nextAt ~= nil and nextAt > now
	local updateSoon = updateAt ~= nil and updateAt > now
	if eventSoon and (not updateSoon or (nextAt :: number) < (updateAt :: number)) then
		show(`Next: {nextName} in {countdown((nextAt :: number) - now)}`, nil, false)
	elseif updateSoon then
		show(`Next update in {countdown((updateAt :: number) - now)}`, nil, false)
	else
		chip.Visible = false
	end
end

-- Re-applied when the viewport changes (phone rotation, window resize), so the chip
-- always sits under the HUD's compact or desktop top-centre stack.
local function layout()
	local compact = Kit.IsCompact()
	local topMargin = if compact then 10 else 16 -- HUDController's topMargin
	local centerWidth = if compact then 224 else 300 -- HUDController's weather banner width
	chipWidth = centerWidth - 24
	maxChipWidth = if compact then MAX_WIDTH_COMPACT else MAX_WIDTH_DESKTOP
	chip.Position = UDim2.new(0.5, 0, 0, topMargin + GAP_BELOW_FORECAST)
	chip.Size = UDim2.fromOffset(math.max(chipWidth, chip.Size.X.Offset), chip.Size.Y.Offset)
	-- The Caption floor on both layouts (it renders at ~10 px at the 0.72 compact scale).
	titleLabel.TextSize = T.Text.Caption
	detailLabel.TextSize = T.Text.Caption
end

local function build()
	-- Under the HUD (10): at an equal DisplayOrder the chip drew over the management panel's
	-- title, the phone tab bar and every modal dimmer.
	local gui = Kit.ScreenGui("LiveEvent", 9)
	Kit.AutoScale(gui)

	chip = Kit.Frame({
		Name = "LiveEventChip",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(276, SINGLE_HEIGHT),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.1,
		Active = false,
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(chip, T.Radius.XS + 2)
	gradient = Kit.Gradient(chip, C.Abyss, C.Ink)
	stroke = Kit.Stroke(chip, C.Shoal, T.Stroke.Hairline)

	titleLabel = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -12, 0, SINGLE_HEIGHT),
		Parent = chip,
	})
	Kit.TextStroke(titleLabel, C.Ink, 1.2)

	detailLabel = Kit.Label({
		Name = "Detail",
		Text = "",
		Font = Kit.Font,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(6, 17),
		Size = UDim2.new(1, -12, 0, 16),
		Visible = false,
		Parent = chip,
	})
	Kit.TextStroke(detailLabel, C.Ink, 1)
	layout()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end

	local player = Players.LocalPlayer
	gui.Parent = player:WaitForChild("PlayerGui")
end

function LiveEventController.Init()
	build()
end

function LiveEventController.Start()
	for _, name in ATTRIBUTES do
		Workspace:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			refresh()
		end
	end)
end

return LiveEventController
