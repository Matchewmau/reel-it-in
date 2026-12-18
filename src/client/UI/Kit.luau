--!strict
-- Shared UI construction kit. Theme: the "lagoon" redesign (UI/Tokens.luau) on a driftwood
-- and brass frame language; see reports/Reel It In UI redesign.md.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Types = require(ReplicatedStorage.Shared.Types)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Tokens = require(script.Parent.Tokens)

local Kit = {}

Kit.Tokens = Tokens
Kit.Color = Tokens.Color

local C = Tokens.Color

-- Legacy keys mapped onto the tokens, so code not yet migrated moves to the new palette.
-- New code should use the token names (Kit.Color.Abyss, Kit.Color.Kelp, ...).
Kit.Theme = {
	Panel = C.Abyss, -- was 20,29,43 navy-slate
	PanelLight = C.Shoal, -- was 74,90,112 brushed steel
	PanelDark = C.Ink, -- was 12,18,28
	Stroke = Color3.fromRGB(78, 136, 160), -- was 108,122,140; a lifted Shoal rim
	Brass = C.Brass,
	Wood = C.Driftwood,
	Steel = C.Shoal, -- was 74,90,112
	Text = C.Foam,
	SubText = C.Mist,
	Gold = C.Sun, -- was 255,208,68
	Good = C.Kelp, -- was 46,196,77
	Bad = C.Coral, -- was 240,84,78
	Accent = C.Lagoon, -- was 46,124,246 royal blue
	Danger = C.Coral, -- was 217,59,50; red has one job (Coral)
}

Kit.Font = Enum.Font.BuilderSansBold
Kit.FontHeavy = Enum.Font.FredokaOne
Kit.FontBody = Enum.Font.BuilderSansMedium

type Props = { [string]: any }
type Rarity = Types.Rarity

local Motion = Tokens.Motion

-- True when "Reduce motion and flashes" is on: the in-game setting or Roblox's system
-- Reduced Motion preference (ClientSettings.ReducesMotion). Pops, shakes, shines and scale
-- bounces should become short fades (or nothing) then, and full-screen flashes are skipped.
function Kit.ReducedMotion(): boolean
	return ClientSettings.ReducesMotion()
end

local soundHandler: ((eventName: string) -> ())? = nil

-- Optional UI audio callback registered by AudioController at startup (avoids circular deps).
function Kit.SetSoundHandler(fn: ((eventName: string) -> ())?)
	soundHandler = fn
end

local function emitSound(eventName: string)
	if soundHandler then
		soundHandler(eventName)
	end
end

local function apply(instance: Instance, props: Props?)
	if not props then
		return
	end
	local parent = nil
	for key, value in props do
		if key == "Parent" then
			parent = value
		else
			(instance :: any)[key] = value
		end
	end
	-- Parent last so the instance replicates into the tree fully configured.
	if parent then
		instance.Parent = parent
	end
end

function Kit.Corner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

function Kit.Stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Kit.Theme.Stroke
	stroke.Thickness = thickness or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function Kit.TextStroke(label: GuiObject, color: Color3?, thickness: number?): UIStroke
	if label:IsA("TextLabel") then
		label.TextStrokeTransparency = 1
	end
	if label:IsA("TextButton") then
		label.TextStrokeTransparency = 1
	end
	if label:IsA("TextBox") then
		label.TextStrokeTransparency = 1
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or C.Ink
	stroke.Thickness = thickness or 1.4
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	return stroke
end

function Kit.Padding(parent: Instance, x: number, y: number?): UIPadding
	local padding = Instance.new("UIPadding")
	local vertical = y or x
	padding.PaddingLeft = UDim.new(0, x)
	padding.PaddingRight = UDim.new(0, x)
	padding.PaddingTop = UDim.new(0, vertical)
	padding.PaddingBottom = UDim.new(0, vertical)
	padding.Parent = parent
	return padding
end

function Kit.List(parent: Instance, direction: Enum.FillDirection, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

function Kit.Frame(props: Props?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Kit.Theme.Panel
	frame.BorderSizePixel = 0
	apply(frame, props)
	return frame
end

-- Gradients tint the surface, leaving child labels and artwork at full brightness.
function Kit.Gradient(parent: GuiObject, top: Color3, bottom: Color3): UIGradient
	parent.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(top, bottom)
	gradient.Parent = parent
	return gradient
end

-- Subtle top-half white highlight overlay so CTA buttons and plaques look beveled and tactile.
function Kit.Gloss(parent: GuiObject): Frame
	local gloss = Kit.Frame({
		Name = "Gloss",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 0.46, 0),
		ZIndex = parent.ZIndex,
		Active = false,
		Parent = parent,
	})
	Kit.Corner(gloss, 6)
	return gloss
end

-- Hover and press feedback. Hover lightens the button's face and press darkens it; the
-- button's size, border and text never move. (It used to grow 4% on hover, which scaled
-- the border with it and pushed the button into its neighbours.) Lip buttons (RoleButton,
-- ActionButton) tint their face colour (the "KitFace" attribute); other buttons, whose face
-- is a gradient over a white background, get a faint tint overlay instead. The returned
-- UIScale stays at 1; it is kept for callers that animate a pop of their own.
local HOVER_LIGHTEN = 0.16 -- share of white mixed into the face under the pointer
local PRESS_DARKEN = 0.2 -- share of Ink mixed into the face while held
local HOVER_OVERLAY = 0.88 -- overlay transparency on hover (buttons without a KitFace)
local PRESS_OVERLAY = 0.8 -- Ink overlay transparency while held
local TINT_TWEEN = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function Kit.HoverScale(button: GuiButton, _legacyScale: number?): UIScale
	button.AutoButtonColor = false
	local existing = button:FindFirstChildOfClass("UIScale")
	local uiScale: UIScale
	if existing then
		uiScale = existing
	else
		local created = Instance.new("UIScale")
		created.Scale = 1
		created.Parent = button
		uiScale = created
	end
	local hovered = false
	local pressed = false
	local activeTween: Tween? = nil
	local overlay: Frame? = nil

	local function ensureOverlay(): Frame
		if overlay then
			return overlay
		end
		local created = Instance.new("Frame")
		created.Name = "HoverTint"
		created.BackgroundColor3 = Color3.new(1, 1, 1)
		created.BackgroundTransparency = 1
		created.BorderSizePixel = 0
		created.Size = UDim2.fromScale(1, 1)
		created.Active = false
		created.ZIndex = button.ZIndex
		local corner = button:FindFirstChildOfClass("UICorner")
		if corner then
			local copy = Instance.new("UICorner")
			copy.CornerRadius = corner.CornerRadius
			copy.Parent = created
		end
		created.Parent = button
		overlay = created
		return created
	end

	local function play(target: Instance, goal: { [string]: any })
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
		if Kit.ReducedMotion() then
			for key, value in goal do
				(target :: any)[key] = value
			end
			return
		end
		local tween = TweenService:Create(target, TINT_TWEEN, goal)
		activeTween = tween
		tween:Play()
	end

	local function refreshTint()
		local state = if not button.Interactable
			then 0
			elseif pressed then -1
			elseif hovered and UserInputService.MouseEnabled then 1
			else 0
		local face = button:GetAttribute("KitFace")
		if typeof(face) == "Color3" then
			local target = if state > 0
				then face:Lerp(Color3.new(1, 1, 1), HOVER_LIGHTEN)
				elseif state < 0 then face:Lerp(C.Ink, PRESS_DARKEN)
				else face
			play(button, { BackgroundColor3 = target })
		elseif state ~= 0 or overlay then
			local tint = ensureOverlay()
			tint.BackgroundColor3 = if state < 0 then C.Ink else Color3.new(1, 1, 1)
			play(tint, {
				BackgroundTransparency = if state > 0 then HOVER_OVERLAY elseif state < 0 then PRESS_OVERLAY else 1,
			})
		end
	end

	button.MouseEnter:Connect(function()
		hovered = true
		refreshTint()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		pressed = false
		refreshTint()
	end)
	button.MouseButton1Down:Connect(function()
		pressed = true
		refreshTint()
	end)
	button.MouseButton1Up:Connect(function()
		pressed = false
		refreshTint()
	end)
	button:GetPropertyChangedSignal("Interactable"):Connect(refreshTint)
	-- SetRole repaints the face; re-apply so a hovered button keeps its highlight.
	button:GetAttributeChangedSignal("KitPaint"):Connect(refreshTint)

	return uiScale
end

local RESERVED_STROKES: { [string]: boolean } = { Rim = true, Edge = true, RarityRim = true, TextOutline = true }

-- Brass/iron edging with riveted corner brackets from the nautical HUD reference.
function Kit.Trim(parent: GuiObject, color: Color3?)
	local trimColor = color or Kit.Theme.Brass
	-- Reuse the frame's plain border stroke, but never one Kit painted for another job
	-- (a lip button's Rim/Edge, a rarity rim, or a text outline).
	local found: UIStroke? = nil
	for _, child in parent:GetChildren() do
		if
			child:IsA("UIStroke")
			and not RESERVED_STROKES[child.Name]
			and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border
		then
			found = child
			break
		end
	end
	local edge: UIStroke = found or Kit.Stroke(parent)
	edge.Color = trimColor
	edge.Thickness = 2.5

	local topPlate = trimColor:Lerp(Color3.new(1, 1, 1), 0.22)
	local botPlate = trimColor:Lerp(Kit.Theme.PanelDark, 0.52)

	for _, anchor in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		local cap = Kit.Frame({
			Name = "CornerPlate",
			AnchorPoint = anchor,
			Position = UDim2.new(anchor.X, if anchor.X == 0 then 2 else -2, anchor.Y, if anchor.Y == 0 then 2 else -2),
			Size = UDim2.fromOffset(9, 9),
			ZIndex = parent.ZIndex + 1,
			Active = false,
			Parent = parent,
		})
		Kit.Corner(cap, 2)
		Kit.Gradient(cap, topPlate, botPlate)
		Kit.Stroke(cap, Kit.Theme.PanelDark, 1)

		local rivet = Kit.Frame({
			Name = "Rivet",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(3, 3),
			BackgroundColor3 = Kit.Theme.PanelDark,
			ZIndex = parent.ZIndex + 2,
			Active = false,
			Parent = cap,
		})
		Kit.Corner(rivet, 2)
	end
end

-- A rounded, stroked panel.
function Kit.Panel(props: Props?): Frame
	local frame = Kit.Frame(props)
	Kit.Corner(frame, Tokens.Radius.M)
	Kit.Stroke(frame)
	return frame
end

function Kit.Label(props: Props?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Kit.Font
	label.TextColor3 = Kit.Theme.Text
	label.TextSize = 16
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	apply(label, props)
	return label
end

function Kit.Button(props: Props?): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = Kit.Theme.Accent
	button.BorderSizePixel = 0
	button.Font = Kit.Font
	button.TextColor3 = Kit.Theme.Text
	button.TextSize = 14
	apply(button, props)
	Kit.Corner(button, Tokens.Radius.S)
	button.MouseEnter:Connect(function()
		if button.Interactable and UserInputService.MouseEnabled then
			emitSound("UiHover")
		end
	end)
	button.Activated:Connect(function()
		if button.Interactable then
			emitSound("UiClick")
		end
	end)
	return button
end

function Kit.ScreenGui(name: string, displayOrder: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = displayOrder
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

-- Full-screen backdrops live in ScreenGuis that keep the top-bar inset, so a
-- Size (1, 1) frame leaves an undimmed strip under the Roblox top bar. This
-- stretches the frame up over the inset and pads its content by the same
-- amount, so children laid out by scale stay centred in the safe area. The
-- inset is re-measured whenever the frame is shown (it reads 0 until the top
-- bar has loaded) and divided by the ScreenGui's AutoScale.
function Kit.CoverTopInset(frame: GuiObject)
	local padding = Instance.new("UIPadding")
	padding.Name = "TopInsetPadding"
	padding.Parent = frame

	local function refresh()
		local inset = GuiService:GetGuiInset().Y
		local gui = frame:FindFirstAncestorOfClass("ScreenGui")
		local uiScale = gui and gui:FindFirstChildOfClass("UIScale")
		local scale = if uiScale and uiScale.Scale > 0 then uiScale.Scale else 1
		local offset = math.ceil(inset / scale)
		frame.Position = UDim2.fromOffset(0, -offset)
		frame.Size = UDim2.new(1, 0, 1, offset)
		padding.PaddingTop = UDim.new(0, offset)
	end

	-- Some backdrops are shown by enabling their whole ScreenGui rather than the frame, and
	-- the gui's AutoScale can be added after this call, so the gui and UIScale signals are
	-- bound whenever they first appear (the frame may also be parented later).
	local boundGui: ScreenGui? = nil
	local boundScale: UIScale? = nil
	local guiConnections: { RBXScriptConnection } = {}
	local scaleConnection: RBXScriptConnection? = nil

	local function bindScale(uiScale: UIScale?)
		if uiScale == boundScale then
			return
		end
		if scaleConnection then
			scaleConnection:Disconnect()
			scaleConnection = nil
		end
		boundScale = uiScale
		if uiScale then
			scaleConnection = uiScale:GetPropertyChangedSignal("Scale"):Connect(refresh)
		end
	end

	local function bindGui()
		local gui = frame:FindFirstAncestorOfClass("ScreenGui")
		if gui ~= boundGui then
			for _, connection in guiConnections do
				connection:Disconnect()
			end
			table.clear(guiConnections)
			boundGui = gui
			if gui then
				table.insert(guiConnections, gui:GetPropertyChangedSignal("Enabled"):Connect(refresh))
				table.insert(
					guiConnections,
					gui.ChildAdded:Connect(function(child: Instance)
						if child:IsA("UIScale") then
							bindScale(child)
							refresh()
						end
					end)
				)
			end
		end
		bindScale(if gui then gui:FindFirstChildOfClass("UIScale") else nil)
	end

	bindGui()
	refresh()
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			refresh()
		end
	end)
	frame.AncestryChanged:Connect(function()
		bindGui()
		refresh()
	end)
	-- The top bar loads after early UI is built.
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(refresh)
end

-- Scales fixed-pixel layouts down on small (mobile) viewports.
-- Compact mode = phones and other small or touch-only screens. Layouts are
-- authored for an 820-pixel-tall desktop viewport; shrinking that to a phone
-- (about 375 tall) would halve every button and make text unreadable, so in
-- compact mode the UI scale has a floor and controllers switch to a layout with
-- fewer, larger elements that keep clear of Roblox's thumbstick (bottom-left)
-- and jump button (bottom-right).
Kit.Compact = {
	MaxViewportHeight = 520, -- viewports shorter than this are compact
	MinPlausibleHeight = 100, -- below this the viewport has not been sized yet
	MinScale = 0.72, -- UI scale floor in compact mode
	ThumbstickClearance = 190, -- design pixels kept free at the bottom-left
	JumpClearance = 190, -- design pixels kept free at the bottom-right
	ButtonHeight = 46, -- row buttons, so they stay tappable after scaling
	-- Decision D6 (reports/HUD content and popup panels.md): pop-up controls must render at
	-- 44 pt or more on the smallest phone (Apple's 44x44 pt minimum; Roblox GUI pixels on iOS
	-- are points). At the 0.72 MinScale floor that is 44 / 0.72 = 61.1, so 62 design px.
	-- ButtonHeight (46) renders at about 33 pt there and stays only for legacy rows.
	TouchFloor = 62,
}

-- The HUD's mid band (owner wireframe, 2026-12-15): the left quest column and the right
-- TELEPORT stack start on one shared line part-way down the screen, so the top corners stay
-- for Roblox's own buttons (top-left), the Gold card (top-right) and the weather chip (top
-- centre). The line is a share of the design viewport height; each side clamps it so it never
-- rises above its own top items or pushes its stack into the bottom reserve.
Kit.HudBand = {
	Top = 0.28, -- owner review: a bit higher than the wireframe's ~36% (first pass was 0.36)
}

-- The left column's two button rows (QUESTS + trophy, CLAIM + ?) share one size so they read
-- as a set: the wide button fills the row and the square icon button is as wide as the row is
-- tall. Desktop height here; phones use Kit.Compact.TouchFloor for both.
Kit.HudRow = {
	Height = 40, -- was 40 for QUESTS and 36 for CLAIM
	-- Phones: the always-on HUD rows (QUESTS, CLAIM, the guide card's action, the TELEPORT
	-- toggle and its list). Owner review asked for smaller phone buttons so the HUD covers less
	-- of the scene: about 35 pt at the 0.72 compact floor, so below decision D6's 44 pt
	-- (Kit.Compact.TouchFloor, still used by pop-ups and modals). Was TouchFloor (62); the
	-- TELEPORT toggle was Compact.ButtonHeight (46).
	CompactHeight = 48,
}

-- Where a mid-band stack starts, in design px: the band line, but no higher than `minTop` (the
-- items above it) and no lower than `maxTop` (the last top that still clears the bottom).
function Kit.BandTop(designHeight: number, minTop: number, maxTop: number): number
	local wanted = designHeight * Kit.HudBand.Top
	return math.round(math.clamp(wanted, minTop, math.max(minTop, maxTop)))
end

function Kit.IsCompact(): boolean
	local camera = workspace.CurrentCamera
	local height = if camera then camera.ViewportSize.Y else 0
	-- The camera reports a 1x1 viewport for the first frames of a session; a
	-- controller building its layout then must not mistake that for a phone.
	local viewportKnown = height >= Kit.Compact.MinPlausibleHeight
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	return touchOnly or (viewportKnown and height < Kit.Compact.MaxViewportHeight)
end

function Kit.AutoScale(gui: ScreenGui): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function update()
		local camera = workspace.CurrentCamera
		if camera then
			local size = camera.ViewportSize
			local minimum = if Kit.IsCompact() then Kit.Compact.MinScale else 0.5
			local raw = math.clamp(math.min(size.Y / 820, size.X / 1180), minimum, 1.15)
			local snapped = math.round(raw * 20) / 20
			if math.abs(snapped - 1) <= 0.05 then
				snapped = 1
			end
			-- Rounding must never undercut the floor: 0.72 used to snap to 0.70, which left
			-- 46 px compact buttons at about 32 pt on the smallest phones.
			scale.Scale = math.max(snapped, minimum)
		end
	end
	update()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	return scale
end

-- The player's main input right now (UserInputService.PreferredInput, which
-- follows hybrid devices; prefer it over TouchEnabled for prompt wording).
export type InputKind = "Touch" | "Gamepad" | "KeyboardAndMouse"

function Kit.PreferredInput(): InputKind
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "Touch"
	elseif preferred == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "KeyboardAndMouse"
end

-- Tactile "lip" button paint --------------------------------------------------------------
-- The face colour is the button's BackgroundColor3 and one gradient shades it: full face
-- down the top, a slight darkening toward the bottom, then a hard step into the darker lip
-- (Tokens.LipShare). A UIGradient on a TextButton/TextLabel multiplies the TEXT as well as
-- the background, so the gradient holds only brightness multipliers (white where the text
-- sits) and never the face colour itself; otherwise white text is tinted to the face colour
-- and vanishes into it. An inner rim stroke catches the light and an outer Ink edge
-- separates the button from any background. The pieces are named so SetRole can repaint
-- them (e.g. Disabled <-> Kelp) without rebuilding the button.

local WHITE = Color3.new(1, 1, 1)

-- Per-channel multiplier that turns `face` into `target` (both darker-or-equal targets).
local function shadeOf(face: Color3, target: Color3): Color3
	local function channel(f: number, t: number): number
		if f <= 0.001 then
			return 1
		end
		return math.clamp(t / f, 0, 1)
	end
	return Color3.new(channel(face.R, target.R), channel(face.G, target.G), channel(face.B, target.B))
end

local function lipSequence(face: Color3, lip: Color3): ColorSequence
	local edge = 1 - Tokens.LipShare
	local lipShade = shadeOf(face, lip)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.5, WHITE),
		ColorSequenceKeypoint.new(edge - 0.001, WHITE:Lerp(lipShade, 0.25)),
		ColorSequenceKeypoint.new(edge, lipShade),
		ColorSequenceKeypoint.new(1, lipShade),
	})
end

-- Button-text outline thickness by text size. FredokaOne's strokes are heavy, so
-- a 1.4 px ink outline fills the letter counters on small labels and smears them
-- (seen on 14-16 px tabs and quest buttons); big titles need the heavier edge.
local function outlineThickness(button: GuiObject): number
	local size = if button:IsA("TextButton") or button:IsA("TextLabel") then (button :: any).TextSize else 20
	if size <= Tokens.Text.Body then
		return Tokens.Stroke.Hairline - 0.5
	elseif size < Tokens.Text.Title then
		return 1.4
	end
	return 2
end

local function paintLip(button: GuiObject, face: Color3, lip: Color3, text: Color3, textStroke: Color3)
	button.BackgroundColor3 = face
	-- Kit.HoverScale tints from this colour (set after BackgroundColor3 so its re-apply wins).
	local gradient = button:FindFirstChild("LipGradient")
	if not (gradient and gradient:IsA("UIGradient")) then
		local created = Instance.new("UIGradient")
		created.Name = "LipGradient"
		created.Rotation = 90
		created.Parent = button
		gradient = created
	end
	(gradient :: UIGradient).Color = lipSequence(face, lip)

	local rim = button:FindFirstChild("Rim")
	if not (rim and rim:IsA("UIStroke")) then
		local created = Instance.new("UIStroke")
		created.Name = "Rim"
		created.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		created.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		created.Thickness = Tokens.Stroke.Hairline
		created.Transparency = 0.35
		created.Parent = button
		rim = created
	end
	(rim :: UIStroke).Color = face:Lerp(Color3.new(1, 1, 1), 0.55)

	local edgeStroke = button:FindFirstChild("Edge")
	if not (edgeStroke and edgeStroke:IsA("UIStroke")) then
		local created = Instance.new("UIStroke")
		created.Name = "Edge"
		created.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		created.BorderStrokePosition = Enum.BorderStrokePosition.Outer
		created.Thickness = 2
		created.Color = C.Ink
		created.Parent = button
	end

	if button:IsA("TextButton") or button:IsA("TextLabel") then
		-- (Cast: the analyzer cannot write through the TextButton | TextLabel union.)
		(button :: any).TextColor3 = text
		local outline = button:FindFirstChild("TextOutline")
		if not (outline and outline:IsA("UIStroke")) then
			local created = Kit.TextStroke(button, textStroke, outlineThickness(button))
			created.Name = "TextOutline"
			outline = created
			-- Callers often set TextSize after the button is painted.
			button:GetPropertyChangedSignal("TextSize"):Connect(function()
				created.Thickness = outlineThickness(button)
			end)
		end
		(outline :: UIStroke).Color = textStroke
	end
	button:SetAttribute("KitFace", face)
	-- Bumped on every paint (an unchanged KitFace fires no change signal), so a hovered
	-- button that repaints with the same colour gets its highlight back.
	local paints = button:GetAttribute("KitPaint")
	button:SetAttribute("KitPaint", (if type(paints) == "number" then paints else 0) + 1)
end

local function ensureCompactHeight(button: GuiObject, compactHeight: number?)
	if Kit.IsCompact() then
		local size = button.Size
		button.Size = UDim2.new(
			size.X.Scale,
			size.X.Offset,
			size.Y.Scale,
			if size.Y.Scale > 0
				then size.Y.Offset
				else math.max(size.Y.Offset, compactHeight or Kit.Compact.ButtonHeight)
		)
	end
end

-- Keep the label centred on the face, above the lip band.
local function liftTextOffLip(button: GuiObject)
	if button:FindFirstChild("LipPadding") then
		return
	end
	local padding = Instance.new("UIPadding")
	padding.Name = "LipPadding"
	padding.PaddingBottom = UDim.new(Tokens.LipShare * 0.8, 0)
	padding.Parent = button
end

-- A role button (Sun, Kelp, Lagoon, Coral, Pearl, Robux, Driftwood, Disabled): the default
-- builder for any new button. At least Kit.Compact.ButtonHeight tall on compact screens.
function Kit.RoleButton(props: Props?, role: Tokens.Role, compactHeight: number?): TextButton
	local style = Tokens.Role(role)
	local button = Kit.Button(props)
	button.Font = Kit.FontHeavy
	button.AutoButtonColor = false
	ensureCompactHeight(button, compactHeight)
	paintLip(button, style.face, style.lip, style.text, style.textStroke)
	liftTextOffLip(button)
	Kit.HoverScale(button)
	button:SetAttribute("KitRole", role)
	return button
end

-- Repaint a RoleButton / ActionButton in another role (e.g. Disabled while unaffordable).
function Kit.SetRole(button: GuiObject, role: Tokens.Role)
	local style = Tokens.Role(role)
	paintLip(button, style.face, style.lip, style.text, style.textStroke)
	button:SetAttribute("KitRole", role)
end

-- Legacy colour-driven action button, now painted with the same lip as RoleButton. Prefer
-- RoleButton for new code: a colour has one job, and a role says which.
function Kit.ActionButton(props: Props?, color: Color3?, compactHeight: number?): TextButton
	local base = color or C.Kelp
	local button = Kit.Button(props)
	button.Font = Kit.FontHeavy
	button.AutoButtonColor = false
	ensureCompactHeight(button, compactHeight)
	paintLip(button, base, base:Lerp(C.Ink, 0.42), C.Foam, C.Ink)
	liftTextOffLip(button)
	Kit.HoverScale(button)
	return button
end

-- The one close button: a Coral lip button with a drawn cross (no letter "X"), so every
-- panel and modal closes the same way. `size` is the side length; it is also the compact
-- height, so pass at least Kit.Compact.ButtonHeight on phones.
function Kit.CloseButton(props: Props?, size: number): TextButton
	local button = Kit.RoleButton(props, "Coral", size)
	button.Name = if props and props.Name then props.Name else "Close"
	button.Text = ""
	for i, angle in { 45, -45 } do
		local bar = Kit.Frame({
			Name = "CloseIcon" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5 - Tokens.LipShare * 0.4),
			Size = UDim2.new(0.52, 0, 0, 4),
			Rotation = angle,
			BackgroundColor3 = C.Foam,
			Active = false,
			ZIndex = button.ZIndex + 1,
			Parent = button,
		})
		Kit.Corner(bar, 2)
		Kit.Stroke(bar, C.Ink, 1)
	end
	return button
end

-- Pills and badges ------------------------------------------------------------------------

-- A rounded tag (rarity name, mutation, status). Auto-sizes to its text.
function Kit.Pill(props: Props?, color: Color3?): TextLabel
	local tint = color or C.Lagoon
	local pill = Kit.Label({
		Font = Kit.Font,
		TextSize = Tokens.Text.Caption,
		TextColor3 = C.Foam,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = tint:Lerp(C.Ink, 0.55),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
	})
	apply(pill, props)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	Kit.Stroke(pill, tint, Tokens.Stroke.Hairline)
	Kit.Padding(pill, Tokens.Space.S, 0)
	return pill
end

-- The one count / NEW badge: Coral, top-right of its parent. Red means "look here".
function Kit.Badge(parent: GuiObject, text: string?): TextLabel
	local badge = Kit.Label({
		Name = "Badge",
		Text = text or "",
		Font = Kit.FontHeavy,
		TextSize = Tokens.Text.Caption,
		TextColor3 = C.Foam,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Coral,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		-- Tall enough for the Caption line (20 clipped "NEW" at Caption 14 / 16, sweep 2026-12-19).
		Size = UDim2.fromOffset(20, math.max(20, Tokens.Text.Caption + 6)),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = parent.ZIndex + 3,
		Parent = parent,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = badge
	Kit.Stroke(badge, C.Ink, Tokens.Stroke.Hairline)
	Kit.Padding(badge, 5, 0)
	return badge
end

-- Progress bar ----------------------------------------------------------------------------

export type ProgressBar = {
	frame: Frame,
	fill: Frame,
	set: (fraction: number, instant: boolean?) -> (),
}

-- A rounded track with a tweened fill (never snapped, except under reduced motion).
function Kit.ProgressBar(props: Props?, color: Color3?): ProgressBar
	local tint = color or C.Kelp
	local track = Kit.Frame({
		Name = "ProgressBar",
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.2,
		Size = UDim2.new(1, 0, 0, 12),
		ClipsDescendants = true,
	})
	apply(track, props)
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	Kit.Stroke(track, C.Ink, Tokens.Stroke.Hairline)

	local fill = Kit.Frame({
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		ZIndex = track.ZIndex,
		Parent = track,
	})
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
	Kit.Gradient(fill, tint:Lerp(Color3.new(1, 1, 1), 0.25), tint:Lerp(C.Ink, 0.2))

	local active: Tween? = nil
	local function set(fraction: number, instant: boolean?)
		local target = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		if active then
			active:Cancel()
			active = nil
		end
		if instant or Kit.ReducedMotion() then
			fill.Size = target
			return
		end
		local tween = TweenService:Create(fill, Motion.Bar, { Size = target })
		active = tween
		tween:Play()
	end

	return { frame = track, fill = fill, set = set }
end

-- Rarity ------------------------------------------------------------------------------------
-- Rarity owns the frame: rim colour, a tinted gradient, pips (one per tier) and, for Mythic,
-- a moving prismatic rim; for Secret, a moving monochrome scanline rim (a rainbow reads as a
-- mutation in the genre, so the tier above Mythic gets a different motion and palette, not a
-- brighter rainbow). Colour never carries rarity alone (pips + names do too).

function Kit.RarityColor(rarity: Rarity): Color3
	return Rarities.Get(rarity).color
end

function Kit.RarityTier(rarity: Rarity): number
	return table.find(Rarities.Order, rarity) or 1
end

-- Animated rims by kind: "Prismatic" (Mythic) rotates, "Secret" sweeps a scanline across.
type RimKind = "Prismatic" | "Secret"
local prismaticRims: { [UIGradient]: RimKind } = setmetatable({}, { __mode = "k" }) :: any
local prismaticConnection: RBXScriptConnection? = nil

local PRISMATIC = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 170)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 200, 48)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(72, 206, 96)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(40, 178, 226)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 92, 255)),
})
-- The Mythic rainbow, for anything that should match the rim (confetti, the bite mark).
Kit.Prismatic = PRISMATIC

-- The Secret scanline: spectral aquamarine with one hard-edged white band and a dark Ink
-- seam (the "glitch"), swept left to right once per SECRET_SWEEP_SECONDS. Monochrome on
-- purpose (see the Rarity header); a smooth sweep, never a flash.
local SECRET_TEAL = Color3.fromRGB(30, 236, 190) -- = Rarities.Info.Secret.color
local SECRET_SCANLINE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, SECRET_TEAL),
	ColorSequenceKeypoint.new(0.4, SECRET_TEAL),
	ColorSequenceKeypoint.new(0.44, Color3.fromRGB(10, 24, 36)),
	ColorSequenceKeypoint.new(0.46, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.56, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.6, SECRET_TEAL),
	ColorSequenceKeypoint.new(1, SECRET_TEAL),
})
Kit.SecretRim = SECRET_SCANLINE
local SECRET_SWEEP_SECONDS = 2.5 -- one pass per 2.5 s (0.4 Hz), the title sweeps' pace

-- True when the stroke's frame and every GuiObject above it are visible and its ScreenGui
-- is enabled; hidden Mythic rims (a closed panel) are not rotated.
local function rimOnScreen(gradient: UIGradient): boolean
	local node: Instance? = gradient.Parent and gradient.Parent.Parent
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
		elseif node:IsA("LayerCollector") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

local function trackPrismatic(gradient: UIGradient, kind: RimKind?)
	prismaticRims[gradient] = kind or "Prismatic"
	if prismaticConnection then
		return
	end
	-- One connection drives every Mythic and Secret rim; it moves the gradient, never rewrites it.
	prismaticConnection = game:GetService("RunService").Heartbeat:Connect(function(dt: number)
		if Kit.ReducedMotion() then
			return
		end
		local any = false
		for rimGradient, rimKind in prismaticRims do
			if rimGradient.Parent then
				if rimOnScreen(rimGradient) then
					if rimKind == "Secret" then
						-- Offset runs -1 -> 1 so the band enters and leaves the rim fully.
						local x = rimGradient.Offset.X + dt * 2 / SECRET_SWEEP_SECONDS
						rimGradient.Offset = Vector2.new(if x > 1 then x - 2 else x, 0)
					else
						rimGradient.Rotation = (rimGradient.Rotation + dt * 90) % 360
					end
				end
				any = true
			else
				prismaticRims[rimGradient] = nil
			end
		end
		if not any and prismaticConnection then
			prismaticConnection:Disconnect()
			prismaticConnection = nil
		end
	end)
end

-- A row of small diamonds, one per tier, so rarity reads without colour.
function Kit.RarityPips(parent: GuiObject, rarity: Rarity, pipSize: number?): Frame
	local size = pipSize or 6
	local tier = Kit.RarityTier(rarity)
	local color = Kit.RarityColor(rarity)
	local existing = parent:FindFirstChild("RarityPips")
	if existing then
		existing:Destroy()
	end
	local row = Kit.Frame({
		Name = "RarityPips",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		ZIndex = parent.ZIndex + 2,
		Active = false,
		Parent = parent,
	})
	local layout = Kit.List(row, Enum.FillDirection.Horizontal, 2)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	for i = 1, tier do
		local pip = Kit.Frame({
			Name = "Pip" .. i,
			BackgroundColor3 = color,
			Rotation = 45,
			Size = UDim2.fromOffset(size, size),
			LayoutOrder = i,
			ZIndex = row.ZIndex,
			Active = false,
			Parent = row,
		})
		Kit.Stroke(pip, C.Ink, 1)
	end
	return row
end

export type RarityFrameOptions = {
	tint: number?, -- top tint strength, 0-1 (default 0.4: the 35-45% band in the report)
	pips: boolean?, -- add the pip row at the bottom-left (default true)
	base: Color3?, -- body colour the tint fades into (default Abyss)
}

-- Paint a card frame for a rarity. Safe to call again when the rarity changes.
-- `frame` must not show text: a UIGradient on a TextLabel/TextButton multiplies its text
-- too, so the dark tint would swallow the label. Put text in a child label instead.
function Kit.RarityFrame(frame: GuiObject, rarity: Rarity, options: RarityFrameOptions?)
	local opts: RarityFrameOptions = options or {}
	if (frame:IsA("TextLabel") or frame:IsA("TextButton")) and (frame :: any).Text ~= "" then
		warn(`Kit.RarityFrame: {frame:GetFullName()} shows text; the rarity tint will darken it`)
	end
	local color = Kit.RarityColor(rarity)
	local tier = Kit.RarityTier(rarity)
	local base = opts.base or C.Abyss
	local tint = opts.tint or (if tier == 1 then 0 else 0.4)

	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = frame:FindFirstChild("RarityTint")
	if not (gradient and gradient:IsA("UIGradient")) then
		local created = Instance.new("UIGradient")
		created.Name = "RarityTint"
		created.Rotation = 90
		created.Parent = frame
		gradient = created
	end
	local top = if tier == 1 then C.Shoal else C.Shoal:Lerp(color, tint);
	(gradient :: UIGradient).Color = ColorSequence.new(top, base)

	local rim = frame:FindFirstChild("RarityRim")
	if not (rim and rim:IsA("UIStroke")) then
		local created = Instance.new("UIStroke")
		created.Name = "RarityRim"
		created.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		created.Parent = frame
		rim = created
	end
	local rimStroke = rim :: UIStroke
	rimStroke.Thickness = if tier >= 5 then Tokens.Stroke.Rim + 0.5 else Tokens.Stroke.Rim
	local animated = rarity == "Mythic" or rarity == "Secret"
	rimStroke.Color = if animated then Color3.new(1, 1, 1) else color

	local prismatic = rimStroke:FindFirstChild("Prismatic")
	if animated then
		if not (prismatic and prismatic:IsA("UIGradient")) then
			local created = Instance.new("UIGradient")
			created.Name = "Prismatic"
			created.Parent = rimStroke
			prismatic = created
		end
		local rimGradient = prismatic :: UIGradient
		rimGradient.Color = if rarity == "Secret" then SECRET_SCANLINE else PRISMATIC
		rimGradient.Rotation = 0
		rimGradient.Offset = Vector2.zero
		trackPrismatic(rimGradient, if rarity == "Secret" then "Secret" else "Prismatic")
	elseif prismatic then
		prismatic:Destroy()
	end

	if opts.pips ~= false then
		local pips = Kit.RarityPips(frame, rarity)
		pips.AnchorPoint = Vector2.new(0, 1)
		pips.Position = UDim2.new(0, 6, 1, -5)
	end
end

-- Details: the one "more about this" pattern --------------------------------------------
-- A panel shows what reads at a glance (the numbers, one short line); the rules, long-run
-- rates and fine print sit one tap away behind a DETAILS button that opens a sheet over the
-- same panel. The sheet never closes the panel under it, has a drawn close (X) and a GOT IT
-- button, and blocks taps to the panel while open. Rule-required disclosures (odds, pity,
-- prices) stay on the purchase screen; only their explanations move here.
-- Owner, 2026-12-19: "panels are overcrowded with words" (research_notes/Build/ui_declutter.md).

local DETAILS_BUTTON_HEIGHT = 30 -- desktop; phones use Kit.Compact.ButtonHeight (46)
local DETAILS_SHEET_MAX = Vector2.new(440, 460)
local DETAILS_Z = 300 -- above everything a panel or modal draws (their contents sit under 100)

export type DetailsSection = {
	heading: string?, -- a small Brass caption over the lines
	lines: { string },
}

export type DetailsSheet = {
	-- `sections` may also be a plain list of lines (one section without a heading).
	Open: (title: string, sections: { DetailsSection }) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	Overlay: Frame,
}

-- The DETAILS button: a small Lagoon lip button with a round "i" mark and a label. Callers
-- position it (props) and connect Activated to sheet.Open. `text` defaults to "DETAILS".
function Kit.DetailsButton(props: Props?, text: string?): TextButton
	local height = if Kit.IsCompact() then Kit.Compact.ButtonHeight else DETAILS_BUTTON_HEIGHT
	local button = Kit.RoleButton({
		Name = "DetailsButton",
		Text = "",
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
	}, "Lagoon", height)
	apply(button, props)
	local z = button.ZIndex + 1
	local row = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		ZIndex = z,
		Parent = button,
	})
	local list = Kit.List(row, Enum.FillDirection.Horizontal, Tokens.Space.XS + 2)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	Kit.Padding(row, Tokens.Space.M, 0)
	local markSize = math.floor(height * 0.5)
	local mark = Kit.Label({
		Name = "InfoMark",
		Text = "i",
		Font = Kit.FontHeavy,
		TextSize = markSize - 2,
		TextColor3 = Tokens.Role("Lagoon").face,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Foam,
		Size = UDim2.fromOffset(markSize, markSize),
		LayoutOrder = 1,
		ZIndex = z,
		Parent = row,
	})
	Kit.Corner(mark, markSize)
	local label = Kit.Label({
		Name = "Label",
		Text = text or "DETAILS",
		Font = Kit.FontHeavy,
		TextSize = Tokens.Text.Caption,
		TextColor3 = C.Foam,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 2,
		ZIndex = z,
		Parent = row,
	})
	Kit.TextStroke(label, C.Ink, 1.2)
	return button
end

-- A details sheet over `host` (a pop-up window or a panel). Build it once per host; Open()
-- fills it. While it is open it covers the host and swallows taps; X, GOT IT or a tap on the
-- dimmed host area close it (the sheet only, never the host).
function Kit.DetailsSheet(host: GuiObject): DetailsSheet
	local compact = Kit.IsCompact()
	local overlay = Kit.Frame({
		Name = "DetailsOverlay",
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = DETAILS_Z,
		Parent = host,
	})
	Kit.Corner(overlay, Tokens.Radius.L)
	local dismiss = Instance.new("TextButton")
	dismiss.Name = "DetailsDismiss"
	dismiss.Text = ""
	dismiss.BackgroundTransparency = 1
	dismiss.AutoButtonColor = false
	dismiss.Selectable = false
	dismiss.Size = UDim2.fromScale(1, 1)
	dismiss.ZIndex = DETAILS_Z
	dismiss.Parent = overlay

	local card = Kit.Frame({
		Name = "DetailsCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -Tokens.Space.L * 2, 1, -Tokens.Space.L * 2),
		BackgroundColor3 = C.Abyss,
		Active = true,
		ZIndex = DETAILS_Z + 1,
		Parent = overlay,
	})
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = DETAILS_SHEET_MAX
	constraint.Parent = card
	Kit.Corner(card, Tokens.Radius.M)
	Kit.Stroke(card, C.Brass, Tokens.Stroke.Rim)

	local closeSize = if compact then Kit.Compact.ButtonHeight else 34
	local title = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 19 else 21,
		TextColor3 = C.Foam,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(Tokens.Space.M, Tokens.Space.S),
		Size = UDim2.new(1, -(closeSize + Tokens.Space.M * 2), 0, closeSize),
		ZIndex = DETAILS_Z + 2,
		Parent = card,
	})
	Kit.TextStroke(title, C.Ink, 1.6)
	local close = Kit.CloseButton({
		Name = "DetailsClose",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Tokens.Space.S, 0, Tokens.Space.S),
		Size = UDim2.fromOffset(closeSize, closeSize),
		ZIndex = DETAILS_Z + 2,
		Parent = card,
	}, closeSize)

	local gotItHeight = if compact then Kit.Compact.ButtonHeight else 38
	local bodyTop = closeSize + Tokens.Space.S * 2
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "DetailsBody"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(Tokens.Space.M, bodyTop)
	scroll.Size = UDim2.new(1, -Tokens.Space.M * 2, 1, -(bodyTop + gotItHeight + Tokens.Space.M * 2))
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = C.Mist
	scroll.ZIndex = DETAILS_Z + 2
	scroll.Parent = card
	local bodyLayout = Kit.List(scroll, Enum.FillDirection.Vertical, Tokens.Space.S)
	Kit.Padding(scroll, 0, Tokens.Space.XS)

	local gotIt = Kit.RoleButton({
		Name = "DetailsGotIt",
		Text = "GOT IT",
		TextSize = Tokens.Text.Button,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Tokens.Space.M),
		Size = UDim2.new(0.6, 0, 0, gotItHeight),
		ZIndex = DETAILS_Z + 2,
		Parent = card,
	}, "Lagoon", gotItHeight)

	local isOpen = false
	-- The card hugs its text: short sheets don't sit in a tall empty box, long ones stop at the
	-- host's height (less a margin) or DETAILS_SHEET_MAX and scroll.
	local function fitCard()
		local scale = 1
		local node: Instance? = card
		while node do
			local uiScale = node:FindFirstChildOfClass("UIScale")
			if uiScale and uiScale.Scale > 0 then
				scale *= uiScale.Scale
			end
			node = node.Parent
		end
		local content = bodyLayout.AbsoluteContentSize.Y / scale + Tokens.Space.XS * 3 -- padding + rounding slack
		local wanted = bodyTop + content + gotItHeight + Tokens.Space.M * 2
		local room = overlay.AbsoluteSize.Y / scale - Tokens.Space.L * 2
		card.Size = UDim2.new(1, -Tokens.Space.L * 2, 0, math.max(0, math.min(wanted, room)))
	end
	bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if isOpen then
			fitCard()
		end
	end)

	local function closeSheet()
		isOpen = false
		overlay.Visible = false
	end

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function openSheet(text: string, sections: { DetailsSection })
		clear()
		title.Text = text
		local order = 0
		for _, section in sections do
			local heading = section.heading
			if heading then
				order += 1
				local head = Kit.Label({
					Text = string.upper(heading),
					Font = Kit.FontHeavy,
					TextSize = Tokens.Text.Caption,
					TextColor3 = C.Brass,
					Size = UDim2.new(1, -8, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = order,
					ZIndex = DETAILS_Z + 3,
					Parent = scroll,
				})
				Kit.TextStroke(head, C.Ink, 1.1)
			end
			for _, line in section.lines do
				order += 1
				Kit.Label({
					Text = "• " .. line,
					Font = Kit.FontBody,
					TextSize = Tokens.Text.Caption,
					TextColor3 = C.Foam,
					Size = UDim2.new(1, -8, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = order,
					ZIndex = DETAILS_Z + 3,
					Parent = scroll,
				})
			end
		end
		scroll.CanvasPosition = Vector2.zero
		isOpen = true
		overlay.Visible = true
		fitCard()
		task.defer(fitCard)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = gotIt
		end
	end

	dismiss.Activated:Connect(closeSheet)
	close.Activated:Connect(closeSheet)
	gotIt.Activated:Connect(closeSheet)

	return {
		Open = openSheet,
		Close = closeSheet,
		IsOpen = function(): boolean
			return isOpen
		end,
		Overlay = overlay,
	}
end

return Kit
