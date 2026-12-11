--!strict
-- Clean nautical Settings modal wired to ClientSettings.
-- Provides Audio controls (Master Volume, SFX, Ambience) and Gameplay & Visuals
-- toggles (Camera Shake & Flash, Floating +Gold, Waypoint Beam, Rare Banners, Low VFX).
--
-- Built on the shared pop-up shell (UI/Modal.luau): Abyss body with Brass trim, a Driftwood
-- sign header, Coral close top-right; this module adds Shoal option cards in a Deep well.
-- Toggles are Kelp when on and Disabled when off (the word ON / OFF carries the state too);
-- every slider is a Lagoon fill on a Deep track.

local UserInputService = game:GetService("UserInputService")

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)

export type Handle = {
	Open: () -> (),
	Close: () -> (),
	Toggle: () -> (),
	IsOpen: () -> boolean,
}

type Settings = ClientSettings.Settings

local C = Kit.Color
local T = Kit.Tokens
local MODAL_ZINDEX = 45 -- same layer as before the shell (under Odds at 50)
local DESKTOP_CONTROL_HEIGHT = 34 -- toggles and slider hit areas on desktop
local PCT_PILL_WIDTH = 54 -- slider percentage pill (tap to mute / restore)
local PCT_PILL_HEIGHT = 28

local SettingsModal = {}

function SettingsModal.Create(parentGui: ScreenGui): Handle
	local compact = Kit.IsCompact()
	local refreshers: { (Settings) -> () } = {}

	-- The shared shell (UI/Modal) owns the scrim, sign, close button, Escape / ButtonB, focus,
	-- the panel-in pop and one-at-a-time. The body holds the Deep well of options.
	local modal = Modal.Create(parentGui, {
		name = "Settings",
		title = "SETTINGS",
		titleAlign = "Center",
		size = {
			desktop = UDim2.fromScale(0.70, 0.76),
			compact = UDim2.fromScale(0.86, 0.84),
			max = Vector2.new(500, 480),
		},
		zIndex = MODAL_ZINDEX,
		body = "Frame",
	})

	-- Inner Deep well holding the scrolling options
	local inset = Kit.Frame({
		Name = "Inset",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, -12),
		ZIndex = 47,
		Parent = modal.Body,
	})
	Kit.Corner(inset, T.Radius.M)
	Kit.Gradient(inset, C.Deep, C.Deep:Lerp(C.Ink, 0.45))
	Kit.Stroke(inset, C.Ink, T.Stroke.Rim)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "OptionsScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(8, 8)
	scroll.Size = UDim2.new(1, -16, 1, -16)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = C.Brass
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ZIndex = 48
	scroll.Parent = inset
	Kit.List(scroll, Enum.FillDirection.Vertical, T.Space.S)
	Kit.Padding(scroll, T.Space.XS, T.Space.XS)

	local nextOrder = 0
	local function takeOrder(): number
		nextOrder += 1
		return nextOrder
	end

	local function addSectionHeader(labelText: string)
		local header = Kit.Frame({
			Name = "Section_" .. labelText,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -4, 0, 26),
			LayoutOrder = takeOrder(),
			ZIndex = 48,
			Parent = scroll,
		})
		local textLbl = Kit.Label({
			Text = labelText,
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Brass,
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.new(1, -8, 0, 20),
			ZIndex = 49,
			Parent = header,
		})
		Kit.TextStroke(textLbl, C.Ink, 1.3)
		Kit.Frame({
			BackgroundColor3 = C.Brass,
			BackgroundTransparency = 0.55,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 49,
			Parent = header,
		})
	end

	-- Toggles and slider hit areas render at 44 pt or more on phones (decision D6).
	local btnHeight = Modal.ActionHeight(DESKTOP_CONTROL_HEIGHT)

	-- A raised Shoal card: title plus a description that may wrap to a second line (the
	-- 14 px text floor no longer fits every description on one line beside a slider).
	local function addRowFrame(name: string, titleText: string, descText: string, controlWidth: number): Frame
		local rowHeight = math.max(btnHeight + 16, 64)
		local row = Kit.Frame({
			Name = name,
			BackgroundColor3 = C.Shoal,
			Size = UDim2.new(1, -6, 0, rowHeight),
			LayoutOrder = takeOrder(),
			ZIndex = 48,
			Parent = scroll,
		})
		Kit.Corner(row, T.Radius.M)
		Kit.Gradient(row, C.Shoal, C.Shoal:Lerp(C.Deep, 0.7))
		Kit.Stroke(row, C.Ink, T.Stroke.Hairline)

		local textCol = Kit.Frame({
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.new(1, -(controlWidth + 24), 0, rowHeight - 8),
			ZIndex = 49,
			Parent = row,
		})
		local colLayout = Kit.List(textCol, Enum.FillDirection.Vertical, 2)
		colLayout.VerticalAlignment = Enum.VerticalAlignment.Center

		local rowTitle = Kit.Label({
			Text = titleText,
			Font = Kit.FontHeavy,
			TextSize = 16,
			TextColor3 = C.Foam,
			Size = UDim2.new(1, 0, 0, 20),
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 1,
			ZIndex = 49,
			Parent = textCol,
		})
		Kit.TextStroke(rowTitle, C.Ink, 1.2)

		local desc = Kit.Label({
			Text = descText,
			Font = Kit.FontBody,
			TextSize = T.Text.Caption,
			TextColor3 = C.Mist,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			LayoutOrder = 2,
			ZIndex = 49,
			Parent = textCol,
		})
		-- Two lines at most; a longer description ends in "..." instead of spilling out.
		local descCap = Instance.new("UISizeConstraint")
		descCap.MaxSize = Vector2.new(math.huge, 34)
		descCap.Parent = desc
		desc.TextTruncate = Enum.TextTruncate.AtEnd

		return row
	end

	local function addToggleRow(
		name: string,
		titleText: string,
		descText: string,
		readState: (Settings) -> boolean,
		onToggle: (nextEnabled: boolean) -> ()
	)
		local toggleW = if compact then 86 else 80
		local row = addRowFrame(name, titleText, descText, toggleW)

		-- Kelp = on, Disabled = off; the label says ON / OFF so colour is never the only cue.
		local toggleBtn = Kit.RoleButton({
			Name = "Toggle",
			Text = "ON",
			TextSize = 16,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(toggleW, btnHeight),
			ZIndex = 50,
			Parent = row,
		}, "Kelp", btnHeight)

		local currentOn = true
		local function refresh(settings: Settings)
			currentOn = readState(settings)
			Kit.SetRole(toggleBtn, if currentOn then "Kelp" else "Disabled")
			toggleBtn.Text = if currentOn then "ON" else "OFF"
		end

		toggleBtn.Activated:Connect(function()
			onToggle(not currentOn)
		end)
		table.insert(refreshers, refresh)
	end

	-- AUDIO SECTION ---------------------------------------------------------------------
	addSectionHeader("AUDIO & MUSIC")

	local sliderControlW = if compact then 186 else 214
	local knobSize = if compact then 24 else 20
	-- Fits "100%" / "MUTE" at the 14 px floor; a tap target, so phones get the touch floor.
	local pctWidth = Modal.ActionHeight(PCT_PILL_WIDTH)
	local pctHeight = if compact then btnHeight else PCT_PILL_HEIGHT

	local function addSliderRow(
		name: string,
		titleText: string,
		descText: string,
		readValue: (Settings) -> number,
		onValueChanged: (nextValue: number) -> ()
	)
		local row = addRowFrame(name, titleText, descText, sliderControlW)

		local controlWrap = Kit.Frame({
			Name = "SliderControl",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(sliderControlW, math.max(btnHeight, 34)),
			ZIndex = 50,
			Parent = row,
		})

		-- Clickable percentage readout pill (click to quick-mute / restore)
		local pctBtn = Kit.Button({
			Name = "PercentPill",
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(pctWidth, pctHeight),
			ZIndex = 51,
			Parent = controlWrap,
		})
		Kit.Corner(pctBtn, T.Radius.S)
		local pctGrad = Kit.Gradient(pctBtn, C.Shoal, C.Deep)
		local pctStroke = Kit.Stroke(pctBtn, C.Lagoon, T.Stroke.Hairline)
		local pctLbl = Kit.Label({
			Text = "100%",
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Foam,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 52,
			Parent = pctBtn,
		})
		Kit.TextStroke(pctLbl, C.Ink, 1.1)

		-- Generous hit-target wrapper around the slider track for easy mouse & touch dragging
		local trackAreaW = sliderControlW - pctWidth - 10
		local hitArea = Kit.Button({
			Name = "SliderHitArea",
			Text = "",
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(trackAreaW, math.max(btnHeight, 32)),
			ZIndex = 51,
			Parent = controlWrap,
		})

		local track = Kit.Frame({
			Name = "Track",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, 12),
			BackgroundColor3 = C.Deep:Lerp(C.Ink, 0.35),
			Active = false,
			ZIndex = 51,
			Parent = hitArea,
		})
		Kit.Corner(track, 6)
		Kit.Stroke(track, C.Ink, T.Stroke.Hairline)

		local fill = Kit.Frame({
			Name = "Fill",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Active = false,
			ZIndex = 52,
			Parent = track,
		})
		Kit.Corner(fill, 6)
		Kit.Gradient(fill, C.Lagoon:Lerp(Color3.new(1, 1, 1), 0.2), C.LagoonDark)
		Kit.Gloss(fill)

		local knob = Kit.Frame({
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(knobSize, knobSize),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Active = false,
			ZIndex = 54,
			Parent = track,
		})
		Kit.Corner(knob, knobSize)
		Kit.Gradient(knob, C.Foam, C.Mist)
		local knobStroke = Kit.Stroke(knob, C.LagoonDark, 2)
		Kit.Gloss(knob)

		local currentVal = 1.0
		local lastNonZero = 0.8
		local dragging = false

		local function renderValue(val: number)
			local clamped = math.clamp(val, 0, 1)
			currentVal = clamped
			if clamped > 0.02 then
				lastNonZero = clamped
			end
			fill.Size = UDim2.fromScale(clamped, 1)
			fill.Visible = clamped > 0.005
			knob.Position = UDim2.fromScale(clamped, 0.5)
			local pct = math.floor(clamped * 100 + 0.5)
			if pct <= 0 then
				-- Muted reads as an alert (Coral), with the word MUTE as the second cue.
				pctLbl.Text = "MUTE"
				pctGrad.Color = ColorSequence.new(C.Coral:Lerp(C.Ink, 0.35), C.CoralDark:Lerp(C.Ink, 0.45))
				pctStroke.Color = C.Coral
			else
				pctLbl.Text = `{pct}%`
				pctGrad.Color = ColorSequence.new(C.Shoal, C.Deep)
				pctStroke.Color = C.Lagoon
			end
		end

		local function applyFromScreenX(screenX: number)
			local absPos = track.AbsolutePosition.X
			local absWidth = track.AbsoluteSize.X
			if absWidth <= 1 then
				return
			end
			local raw = math.clamp((screenX - absPos) / absWidth, 0, 1)
			-- Snap neatly to 0% or 100% near the ends for effortless muting/maxing
			local snapped = if raw < 0.03 then 0 elseif raw > 0.97 then 1 else math.floor(raw * 100 + 0.5) / 100
			if math.abs(snapped - currentVal) >= 0.005 then
				renderValue(snapped)
				onValueChanged(snapped)
			end
		end

		hitArea.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = true
				knobStroke.Thickness = 2.6
				applyFromScreenX(input.Position.X)
			end
		end)

		UserInputService.InputChanged:Connect(function(input: InputObject)
			if not dragging or not modal.IsOpen() then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			then
				applyFromScreenX(input.Position.X)
			end
		end)

		UserInputService.InputEnded:Connect(function(input: InputObject)
			if not dragging then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = false
				knobStroke.Thickness = 2
			end
		end)

		pctBtn.Activated:Connect(function()
			local nextVal = if currentVal > 0.01 then 0 else math.max(lastNonZero, 0.8)
			renderValue(nextVal)
			onValueChanged(nextVal)
		end)

		table.insert(refreshers, function(settings: Settings)
			if not dragging then
				renderValue(readValue(settings))
			end
		end)
	end

	addSliderRow("MasterVolume", "Master Volume", "Overall game audio level", function(s: Settings): number
		return s.masterVolume
	end, function(v: number)
		ClientSettings.Set("masterVolume", v)
	end)

	addSliderRow("SfxVolume", "Sound Effects", "Casting, reeling, catches, coins, and UI", function(s: Settings): number
		return s.sfxVolume
	end, function(v: number)
		ClientSettings.Set("sfxVolume", v)
	end)

	addSliderRow(
		"MusicAmbienceVolume",
		"Music & Ambience",
		"Music, waterfall, ocean, pond, and rain",
		function(s: Settings): number
			return s.ambienceVolume
		end,
		function(v: number)
			ClientSettings.Set("ambienceVolume", v)
		end
	)

	-- GAMEPLAY & VISUALS SECTION --------------------------------------------------------
	addSectionHeader("GAMEPLAY & VISUALS")

	-- Phase 2.2: the server reads this when it builds your next reel.
	addToggleRow(
		"ReelAssist",
		"Reel Assist",
		"Wider catch zone, calmer fish (Perfect pays half)",
		function(s: Settings): boolean
			return s.reelAssist
		end,
		function(on: boolean)
			ClientSettings.Set("reelAssist", on)
		end
	)

	addToggleRow(
		"CameraShakeFlash",
		"Camera Shake & Flash",
		"Screen punch and rarity catch flashes",
		function(s: Settings): boolean
			return not s.reducedMotion
		end,
		function(on: boolean)
			ClientSettings.Set("reducedMotion", not on)
		end
	)

	addToggleRow(
		"FloatingGold",
		"Floating +Gold Numbers",
		"3D +Gold and aura popups above ponds",
		function(s: Settings): boolean
			return s.floatingGold
		end,
		function(on: boolean)
			ClientSettings.Set("floatingGold", on)
		end
	)

	addToggleRow(
		"WaypointBeam",
		"Guide Waypoint Beam",
		"Glowing path arc and home pond beacon",
		function(s: Settings): boolean
			return s.waypointBeam
		end,
		function(on: boolean)
			ClientSettings.Set("waypointBeam", on)
		end
	)

	addToggleRow(
		"RareBanners",
		"Rare Catch Banners",
		"Top announcements for Legendary+ catches",
		function(s: Settings): boolean
			return s.rareBanners
		end,
		function(on: boolean)
			ClientSettings.Set("rareBanners", on)
		end
	)

	addToggleRow(
		"LowVfx",
		"Low Graphics VFX",
		"Lighter splash particles for older phones",
		function(s: Settings): boolean
			return s.lowVfx
		end,
		function(on: boolean)
			ClientSettings.Set("lowVfx", on)
		end
	)

	ClientSettings.OnChanged(function(settings: Settings)
		for _, refresh in refreshers do
			refresh(settings)
		end
	end)

	local function open()
		if not modal.IsOpen() then
			scroll.CanvasPosition = Vector2.zero
		end
		modal.Open()
	end

	return {
		Open = open,
		Close = modal.Close,
		Toggle = function()
			if modal.IsOpen() then
				modal.Close()
			else
				open()
			end
		end,
		IsOpen = modal.IsOpen,
	}
end

return SettingsModal
