--!strict
-- The one pop-up shell (reports/HUD content and popup panels.md, step 2). Every Modal-based
-- pop-up shares the same frame and the same behaviour:
--   * an Ink scrim (dimmed by GuiService.PreferredTransparency) that also covers the top-bar
--     inset, and closes the pop-up when tapped;
--   * an Abyss window with Brass trim, a Driftwood (or Coral, for alerts) sign header with a
--     Brass rim, and Kit.CloseButton top-right;
--   * four ways to close: the X, the scrim, Escape and gamepad ButtonB;
--   * one pop-up at a time: opening one closes whichever other Modal is open;
--   * gamepad focus: with UserInputService.PreferredInput = Gamepad, GuiService.SelectedObject
--     moves into the pop-up on open and goes back to where it was on close;
--   * a bite always wins: a pop-up closes itself when the player's FishingState turns to
--     Biting, so the reel bar is never hidden;
--   * reduced motion (Kit.ReducedMotion: the game setting or GuiService.ReducedMotionEnabled)
--     opens it in place; otherwise a short panel pop and scrim fade (Tokens.Motion).
--
-- Input: ButtonB goes through the Input Action System (an InputContext with Sink, enabled only
-- while a pop-up is open), the pattern Roblox's best-practice guidance gives for "block keys
-- while a menu is open". Escape is a Roblox-reserved key (it opens the Roblox menu, and the
-- Input Action System docs say reserved inputs cannot be overridden), so it is read from
-- UserInputService.InputBegan like the HUD's existing Escape shortcut.
--
-- Callers build their content inside handle.Body, render it, then call handle.Open().
-- Cleanup that must run however the pop-up closed goes in handle.OnClose.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Kit)
local Tokens = require(script.Parent.Tokens)

local C = Tokens.Color
local T = Tokens

-- Tunables ---------------------------------------------------------------------------------

-- Scrim transparency at the default PreferredTransparency (1): dims the world without hiding
-- it. A player who asks for less transparency (PreferredTransparency toward 0) gets a more
-- opaque scrim, as Roblox's accessibility guidance recommends.
local SCRIM_TRANSPARENCY = 0.42
local DEFAULT_ZINDEX = 50 -- above the HUD dock and Gold card (they sit below 45)

-- Header geometry, in design px (Kit.AutoScale applies the UIScale).
local RAIL_INSET_X = 10 -- window edge to the sign
local RAIL_TOP = 8 -- window top to the sign
local RAIL_PAD = 3 -- sign edge to the close button
local DESKTOP_CLOSE_SIZE = 34 -- today's desktop close button; phones use Kit.Compact.TouchFloor
local TAGLINE_RAIL_HEIGHT = 46 -- a sign with a tagline needs room for two lines on desktop
local TITLE_INSET = 12 -- sign edge to a left-aligned title
local TITLE_GAP = 8 -- clear space between the title and the close button
local TITLE_LINE = 24 -- title line height when a tagline sits under it
local TAGLINE_LINE = 18 -- tagline line height (Caption text)
local TITLE_SIZE_DESKTOP = 21
local TITLE_SIZE_COMPACT = 19
local TITLE_STROKE = 1.6
local TAGLINE_STROKE = 1.2

-- Subtitle under the sign: two Caption lines at most, so the body always starts in the same
-- place whatever the subtitle says.
local SUBTITLE_GAP = 6
local SUBTITLE_HEIGHT = 36
local SUBTITLE_INSET_X = 16
local SUBTITLE_BODY_GAP = 4 -- subtitle to body (the subtitle already has its own air)

-- Body placement.
local BODY_GAP = 8 -- sign (or subtitle) to body
local SCROLL_INSET = 10 -- a scrolling body keeps this margin from the window edges
local AUTO_INSET = 12 -- an auto-height body's side and bottom margin
local SCROLL_BAR = 6 -- visible enough to say "this scrolls"

-- A tap on the scrim in the first moments after opening is ignored: the window is still popping
-- in (Tokens.Motion.PanelIn), so a tap aimed at a button can land just outside the scaled window
-- (playtest 2026-12-19: two taps on the finale's PULL MY ROD! closed the card instead).
local SCRIM_GRACE_SECONDS = 0.45

-- Above Roblox's default PlayerScripts contexts, so ButtonB is sunk before character controls
-- see it (the Input Action System guide uses 2000 for the same job).
local INPUT_PRIORITY = 2000

-- Types -----------------------------------------------------------------------------------

export type SizeSpec = {
	desktop: UDim2,
	compact: UDim2,
	max: Vector2, -- UISizeConstraint.MaxSize
}

-- Driftwood = an ordinary pop-up; Coral = an alert (the action the player tried was refused).
export type HeaderRole = "Driftwood" | "Coral"

-- Scroll = a ScrollingFrame filling the window under the header (lists).
-- Frame  = a plain Frame filling the window under the header (fixed layouts).
-- Auto   = a Frame whose height follows its content; the window grows with it.
export type BodyKind = "Scroll" | "Frame" | "Auto"

export type Options = {
	name: string, -- instances are "<name>ModalOverlay" and "<name>Window"
	title: string,
	subtitle: string?, -- non-nil reserves a two-line subtitle under the sign (SetSubtitle)
	tagline: string?, -- a short second line on the sign itself, under the title
	titleAlign: ("Left" | "Center")?, -- default Left
	size: SizeSpec,
	zIndex: number?,
	headerRole: HeaderRole?,
	body: BodyKind?, -- default Scroll
	bodyName: string?, -- default "Body"
	closeSize: number?, -- desktop close button side (default 34); phones never go below the touch floor
	keepOnBite: boolean?, -- true = stay open when a bite starts (default: close)
	scrimCloses: boolean?, -- false = a tap on the scrim does nothing (X, Escape, ButtonB still close)
}

export type Handle = {
	Open: () -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	Body: GuiObject, -- a ScrollingFrame when body = "Scroll"
	Window: Frame,
	Scrim: Frame,
	CloseButton: TextButton,
	SetTitle: (text: string) -> (),
	SetSubtitle: (text: string) -> (),
	OnClose: (callback: () -> ()) -> (),
	-- For a card whose one button must not be lost to a mis-tap (the guide finale's free pull):
	-- false = only the X, Escape or ButtonB close it.
	SetScrimCloses: (closes: boolean) -> (),
}

-- What the module-level registry needs from each pop-up.
type Entry = {
	close: (fromBack: boolean) -> (),
	keepOnBite: boolean,
}

local Modal = {}

-- Registry and shared input -----------------------------------------------------------------

local current: Entry? = nil -- the one open pop-up
local backContext: InputContext? = nil
local inputReady = false

local function setBackEnabled(enabled: boolean)
	if backContext then
		backContext.Enabled = enabled
	end
end

local function closeCurrent(fromBack: boolean)
	local entry = current
	if entry then
		entry.close(fromBack)
	end
end

-- Built on the first Create: the ButtonB InputContext, the Escape listener and the bite rule.
local function ensureInput()
	if inputReady then
		return
	end
	inputReady = true

	-- ButtonB through the Input Action System. Created in code (UI is built in code in this
	-- project) and parented to ReplicatedStorage, where the guide keeps InputContexts; it is
	-- client-local, so nothing replicates. If the client cannot create one, ButtonB falls back
	-- to the InputBegan listener below.
	local ok, created = pcall(function(): InputContext
		local context = Instance.new("InputContext")
		context.Name = "ModalInput"
		context.Priority = INPUT_PRIORITY
		context.Sink = true
		context.Enabled = false
		local action = Instance.new("InputAction")
		action.Name = "CloseModal"
		action.Type = Enum.InputActionType.Bool
		action.Parent = context
		local gamepad = Instance.new("InputBinding")
		gamepad.Name = "GamepadBinding"
		gamepad.KeyCode = Enum.KeyCode.ButtonB
		gamepad.Parent = action
		action.Pressed:Connect(function()
			closeCurrent(true)
		end)
		context.Parent = ReplicatedStorage
		return context
	end)
	if ok then
		backContext = created
	else
		warn(`[Modal] InputContext unavailable, ButtonB falls back to UserInputService: {created}`)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if current == nil or UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			-- Deferred: other Escape listeners (the HUD's panel close) run on this same press
			-- in no guaranteed order, and must still see the pop-up open so only it closes.
			task.defer(closeCurrent, false)
		elseif input.KeyCode == Enum.KeyCode.ButtonB and backContext == nil then
			closeCurrent(true)
		end
	end)

	-- A bite needs the screen: never let a pop-up hide the reel bar.
	local player = Players.LocalPlayer
	if player then
		player:GetAttributeChangedSignal("FishingState"):Connect(function()
			local entry = current
			if entry and not entry.keepOnBite and player:GetAttribute("FishingState") == "Biting" then
				entry.close(false)
			end
		end)
	end
end

-- True while any Modal-based pop-up is open (for controllers with their own Escape handling).
function Modal.IsAnyOpen(): boolean
	return current ~= nil
end

-- Closes whichever Modal-based pop-up is open, if any.
function Modal.CloseAll()
	closeCurrent(false)
end

-- Height for an action button inside a pop-up: the desktop height, raised to the touch floor
-- on phones (decision D6: 44 pt at the 0.72 compact scale).
function Modal.ActionHeight(desktopHeight: number): number
	if Kit.IsCompact() then
		return math.max(desktopHeight, Kit.Compact.TouchFloor)
	end
	return desktopHeight
end

-- Focus helpers -----------------------------------------------------------------------------

-- Visible all the way up to `stop`.
local function isShown(object: GuiObject, stop: Instance): boolean
	local node: Instance? = object
	while node and node ~= stop do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		node = node.Parent
	end
	return node == stop
end

-- The top-most (then left-most) selectable, interactable button under `root`.
local function firstSelectable(root: Instance, stop: Instance): GuiObject?
	local best: GuiObject? = nil
	local bestPosition = Vector2.zero
	for _, descendant in root:GetDescendants() do
		if
			descendant:IsA("GuiButton")
			and descendant.Selectable
			and descendant.Interactable
			and isShown(descendant, stop)
		then
			local position = descendant.AbsolutePosition
			local higher = position.Y < bestPosition.Y - 1
			local sameRowLeft = math.abs(position.Y - bestPosition.Y) <= 1 and position.X < bestPosition.X
			if best == nil or higher or sameRowLeft then
				best = descendant
				bestPosition = position
			end
		end
	end
	return best
end

local function stillUsable(object: GuiObject?): boolean
	return object ~= nil and object:IsDescendantOf(game) and object.Visible
end

-- Shell ---------------------------------------------------------------------------------------

function Modal.Create(parentGui: ScreenGui, opts: Options): Handle
	ensureInput()

	local compact = Kit.IsCompact()
	local z = opts.zIndex or DEFAULT_ZINDEX
	local bodyKind: BodyKind = opts.body or "Scroll"
	local headerRole: HeaderRole = opts.headerRole or "Driftwood"
	local centred = opts.titleAlign == "Center"
	local hasTagline = opts.tagline ~= nil
	local hasSubtitle = opts.subtitle ~= nil

	local isOpen = false
	local openedAt = 0
	local scrimCloses = opts.scrimCloses ~= false
	local openSerial = 0
	local closeCallbacks: { () -> () } = {}
	local popTween: Tween? = nil
	local fadeTween: Tween? = nil
	local previousSelection: GuiObject? = nil
	local movedSelection = false

	-- Scrim: dims the world, covers the top-bar strip, and closes the pop-up when tapped.
	local scrim = Kit.Frame({
		Name = opts.name .. "ModalOverlay",
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = SCRIM_TRANSPARENCY,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = z,
		Parent = parentGui,
	})
	Kit.CoverTopInset(scrim)

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "BackdropDismiss"
	backdrop.Text = ""
	backdrop.BackgroundTransparency = 1
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.AutoButtonColor = false
	backdrop.Selectable = false -- gamepad focus stays inside the window
	backdrop.ZIndex = z
	backdrop.Parent = scrim

	-- Window: Abyss body, faintly lifted at the top, with the Brass trim and rivets.
	local window = Kit.Frame({
		Name = opts.name .. "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if compact then opts.size.compact else opts.size.desktop,
		BackgroundColor3 = C.Abyss,
		Active = true,
		ZIndex = z + 1,
		Parent = scrim,
	})
	if bodyKind == "Auto" then
		window.AutomaticSize = Enum.AutomaticSize.Y
	end
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = opts.size.max
	constraint.Parent = window
	Kit.Corner(window, T.Radius.L)
	Kit.Gradient(window, C.Abyss:Lerp(C.Shoal, 0.22), C.Abyss)
	Kit.Trim(window, C.Brass)

	local popScale = Instance.new("UIScale")
	popScale.Name = "PopScale"
	popScale.Scale = 1
	popScale.Parent = window

	-- Sign header. Title and Close are direct children of the window (so "<name>Window.Title"
	-- and "<name>Window.Close" are stable paths for playtests); the rail is drawn behind them.
	local closeSize = if compact
		then math.max(opts.closeSize or DESKTOP_CLOSE_SIZE, Kit.Compact.TouchFloor)
		else opts.closeSize or DESKTOP_CLOSE_SIZE
	local railHeight = closeSize + 2 * RAIL_PAD
	if hasTagline then
		railHeight = math.max(railHeight, TAGLINE_RAIL_HEIGHT)
	end

	local rail = Kit.Frame({
		Name = "HeaderRail",
		Position = UDim2.fromOffset(RAIL_INSET_X, RAIL_TOP),
		Size = UDim2.new(1, -2 * RAIL_INSET_X, 0, railHeight),
		ZIndex = z + 2,
		Parent = window,
	})
	Kit.Corner(rail, T.Radius.S)
	if headerRole == "Coral" then
		Kit.Gradient(rail, C.Coral, C.Coral:Lerp(C.Ink, 0.45))
	else
		Kit.Gradient(rail, C.Driftwood, C.DriftwoodDark)
		Kit.Gloss(rail)
	end
	Kit.Stroke(rail, C.Brass, T.Stroke.Rim)

	-- Room kept clear for the close button on the right (and mirrored on the left when centred).
	local closeReserve = closeSize + RAIL_PAD + TITLE_GAP
	local titleLeft = if centred then RAIL_INSET_X + closeReserve else RAIL_INSET_X + TITLE_INSET
	local titleRight = RAIL_INSET_X + closeReserve
	local titleTop = RAIL_TOP
	local titleHeight = railHeight
	if hasTagline then
		titleTop = RAIL_TOP + math.floor((railHeight - (TITLE_LINE + TAGLINE_LINE)) / 2)
		titleHeight = TITLE_LINE
	end
	local alignment = if centred then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left

	local title = Kit.Label({
		Name = "Title",
		Text = opts.title,
		Font = Kit.FontHeavy,
		TextSize = if compact then TITLE_SIZE_COMPACT else TITLE_SIZE_DESKTOP,
		TextColor3 = C.Foam,
		TextXAlignment = alignment,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(titleLeft, titleTop),
		Size = UDim2.new(1, -(titleLeft + titleRight), 0, titleHeight),
		ZIndex = z + 3,
		Parent = window,
	})
	Kit.TextStroke(title, C.Ink, TITLE_STROKE)

	if hasTagline then
		local tagline = Kit.Label({
			Name = "Tagline",
			Text = opts.tagline,
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Brass:Lerp(C.Foam, 0.55),
			TextXAlignment = alignment,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(titleLeft, titleTop + TITLE_LINE),
			Size = UDim2.new(1, -(titleLeft + titleRight), 0, TAGLINE_LINE),
			ZIndex = z + 3,
			Parent = window,
		})
		Kit.TextStroke(tagline, C.Ink, TAGLINE_STROKE)
	end

	local closeButton = Kit.CloseButton({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		-- Centred on the sign (a tagline can make the sign taller than the button).
		Position = UDim2.new(1, -(RAIL_INSET_X + RAIL_PAD), 0, RAIL_TOP + math.floor((railHeight - closeSize) / 2)),
		Size = UDim2.fromOffset(closeSize, closeSize),
		ZIndex = z + 3,
		Parent = window,
	}, closeSize)

	local contentTop = RAIL_TOP + railHeight + BODY_GAP
	local subtitle: TextLabel? = nil
	if hasSubtitle then
		local subtitleTop = RAIL_TOP + railHeight + SUBTITLE_GAP
		subtitle = Kit.Label({
			Name = "Subtitle",
			Text = opts.subtitle,
			Font = Kit.FontBody,
			TextSize = T.Text.Caption,
			TextColor3 = C.Mist,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(SUBTITLE_INSET_X, subtitleTop),
			Size = UDim2.new(1, -2 * SUBTITLE_INSET_X, 0, SUBTITLE_HEIGHT),
			ZIndex = z + 2,
			Parent = window,
		})
		contentTop = subtitleTop + SUBTITLE_HEIGHT + SUBTITLE_BODY_GAP
	end

	-- Body.
	local bodyName = opts.bodyName or "Body"
	local body: GuiObject
	if bodyKind == "Scroll" then
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = bodyName
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Position = UDim2.fromOffset(SCROLL_INSET, contentTop)
		scroll.Size = UDim2.new(1, -2 * SCROLL_INSET, 1, -(contentTop + SCROLL_INSET))
		scroll.CanvasSize = UDim2.new()
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.ScrollBarThickness = SCROLL_BAR
		scroll.ScrollBarImageColor3 = C.Brass
		scroll.ZIndex = z + 2
		scroll.Parent = window
		body = scroll
	elseif bodyKind == "Auto" then
		local frame = Kit.Frame({
			Name = bodyName,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(AUTO_INSET, contentTop),
			Size = UDim2.new(1, -2 * AUTO_INSET, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = z + 2,
			Parent = window,
		})
		-- The window's automatic height ends at the body's bottom edge, so the margin lives here.
		local padding = Instance.new("UIPadding")
		padding.PaddingBottom = UDim.new(0, AUTO_INSET)
		padding.Parent = frame
		body = frame
	else
		body = Kit.Frame({
			Name = bodyName,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, contentTop),
			Size = UDim2.new(1, 0, 1, -contentTop),
			ZIndex = z + 2,
			Parent = window,
		})
	end

	local function scrimTarget(): number
		-- PreferredTransparency 1 = the designed dim; 0 = the player wants solid backgrounds.
		return SCRIM_TRANSPARENCY * GuiService.PreferredTransparency
	end

	local function cancelTweens()
		if popTween then
			popTween:Cancel()
			popTween = nil
		end
		if fadeTween then
			fadeTween:Cancel()
			fadeTween = nil
		end
	end

	-- Gamepad: focus the first control in the body; a list with no buttons takes focus itself
	-- so the right stick scrolls it; failing both, the close button.
	local function focusInside()
		local target = firstSelectable(body, scrim)
		if not target and body:IsA("ScrollingFrame") then
			body.Selectable = true
			target = body
		end
		previousSelection = GuiService.SelectedObject
		GuiService.SelectedObject = target or closeButton
		movedSelection = true
	end

	local entry: Entry

	local function close(fromBack: boolean)
		if not isOpen then
			return
		end
		isOpen = false
		openSerial += 1
		if current == entry then
			current = nil
			setBackEnabled(false)
		end
		cancelTweens()
		scrim.Visible = false
		popScale.Scale = 1

		-- Hand focus back to where it was (the button that opened the pop-up).
		local selected = GuiService.SelectedObject
		if movedSelection or (selected ~= nil and selected:IsDescendantOf(scrim)) then
			local back = previousSelection
			local restore = if stillUsable(back) then back else nil
			GuiService.SelectedObject = restore
			if fromBack and restore then
				-- ButtonB can also clear the selection in the engine's own UI navigation after
				-- this runs; put the focus back once that has happened.
				task.defer(function()
					if current == nil and GuiService.SelectedObject == nil and stillUsable(restore) then
						GuiService.SelectedObject = restore
					end
				end)
			end
		end
		movedSelection = false
		previousSelection = nil

		for _, callback in closeCallbacks do
			callback()
		end
	end

	entry = {
		close = close,
		keepOnBite = opts.keepOnBite == true,
	}

	local function open()
		if isOpen then
			-- Re-opening an open pop-up just keeps it up (callers re-render first).
			return
		end
		-- One at a time: the pop-up being replaced hands focus back first, so this one
		-- remembers the original opener.
		local other = current
		if other and other ~= entry then
			other.close(false)
		end
		isOpen = true
		openedAt = os.clock()
		openSerial += 1
		local serial = openSerial
		current = entry
		setBackEnabled(true)

		cancelTweens()
		scrim.Visible = true
		if body:IsA("ScrollingFrame") then
			body.CanvasPosition = Vector2.zero
		end
		if Kit.ReducedMotion() then
			popScale.Scale = 1
			scrim.BackgroundTransparency = scrimTarget()
		else
			popScale.Scale = T.Motion.PanelInFrom
			scrim.BackgroundTransparency = 1
			local pop = TweenService:Create(popScale, T.Motion.PanelIn, { Scale = 1 })
			local fade = TweenService:Create(scrim, T.Motion.Fade, { BackgroundTransparency = scrimTarget() })
			popTween = pop
			fadeTween = fade
			pop:Play()
			fade:Play()
		end

		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			-- Wait a frame so freshly built rows have their on-screen positions.
			task.spawn(function()
				RunService.RenderStepped:Wait()
				if isOpen and openSerial == serial then
					focusInside()
				end
			end)
		end
	end

	backdrop.Activated:Connect(function()
		if not scrimCloses or os.clock() - openedAt < SCRIM_GRACE_SECONDS then
			return
		end
		close(false)
	end)
	closeButton.Activated:Connect(function()
		close(false)
	end)
	GuiService:GetPropertyChangedSignal("PreferredTransparency"):Connect(function()
		if isOpen then
			if fadeTween then
				fadeTween:Cancel()
				fadeTween = nil
			end
			scrim.BackgroundTransparency = scrimTarget()
		end
	end)

	return {
		Open = open,
		Close = function()
			close(false)
		end,
		IsOpen = function(): boolean
			return isOpen
		end,
		Body = body,
		Window = window,
		Scrim = scrim,
		CloseButton = closeButton,
		SetTitle = function(text: string)
			title.Text = text
		end,
		SetScrimCloses = function(closes: boolean)
			scrimCloses = closes
		end,
		SetSubtitle = function(text: string)
			local label = subtitle
			if label then
				label.Text = text
			end
		end,
		OnClose = function(callback: () -> ())
			table.insert(closeCallbacks, callback)
		end,
	}
end

return Modal
