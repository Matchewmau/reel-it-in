--!strict
-- Clean nautical Settings modal wired to ClientSettings.
-- Provides Audio controls (Master Volume, SFX, Ambience) and Gameplay & Visuals
-- toggles (Camera Shake & Flash, Floating +Gold, Waypoint Beam, Rare Banners, Low VFX).

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Kit = require(script.Parent.Kit)

export type Handle = {
	Open: () -> (),
	Close: () -> (),
	Toggle: () -> (),
	IsOpen: () -> boolean,
}

type Settings = ClientSettings.Settings

local Theme = Kit.Theme
local DARK = Theme.PanelDark
local BRASS = Theme.Brass
local WOOD_DARK = Color3.fromRGB(64, 38, 22)
local CREAM = Color3.fromRGB(255, 240, 194)
local SUBTEXT = Color3.fromRGB(192, 206, 224)
local OPEN_TWEEN = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local SettingsModal = {}

function SettingsModal.Create(parentGui: ScreenGui): Handle
	local compact = Kit.IsCompact()
	local isOpen = false
	local popTween: Tween? = nil
	local refreshers: { (Settings) -> () } = {}

	local overlay = Kit.Frame({
		Name = "SettingsModalOverlay",
		BackgroundColor3 = Color3.fromRGB(6, 10, 18),
		BackgroundTransparency = 0.42,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = 45,
		Parent = parentGui,
	})

	local backdropClick = Instance.new("TextButton")
	backdropClick.Name = "BackdropDismiss"
	backdropClick.Text = ""
	backdropClick.BackgroundTransparency = 1
	backdropClick.Size = UDim2.fromScale(1, 1)
	backdropClick.AutoButtonColor = false
	backdropClick.ZIndex = 45
	backdropClick.Parent = overlay

	local root = Kit.Frame({
		Name = "SettingsWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if compact then UDim2.fromScale(0.86, 0.84) else UDim2.fromScale(0.70, 0.76),
		BackgroundColor3 = Color3.fromRGB(36, 44, 56),
		Active = true,
		ZIndex = 46,
		Parent = overlay,
	})
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(500, 480)
	constraint.Parent = root
	Kit.Corner(root, 12)
	Kit.Gradient(root, Color3.fromRGB(54, 66, 86), Color3.fromRGB(22, 30, 42))
	Kit.Trim(root, BRASS)

	local rootScale = Instance.new("UIScale")
	rootScale.Scale = 1
	rootScale.Parent = root

	-- Carved nautical header
	local rail = Kit.Frame({
		Name = "HeaderRail",
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 40),
		ZIndex = 48,
		Parent = root,
	})
	Kit.Corner(rail, 8)
	Kit.Gradient(rail, Color3.fromRGB(164, 108, 52), WOOD_DARK)
	Kit.Stroke(rail, BRASS, 2)
	Kit.Gloss(rail)

	local titleLbl = Kit.Label({
		Name = "Title",
		Text = "SETTINGS",
		Font = Kit.FontHeavy,
		TextSize = if compact then 19 else 22,
		TextColor3 = CREAM,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -88, 1, 0),
		ZIndex = 49,
		Parent = rail,
	})
	Kit.TextStroke(titleLbl, Color3.fromRGB(48, 26, 12), 1.8)

	local closeBtn = Kit.Button({
		Name = "Close",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		ZIndex = 50,
		Parent = rail,
	})
	Kit.Corner(closeBtn, 8)
	Kit.Gradient(closeBtn, Color3.fromRGB(238, 74, 64), Color3.fromRGB(152, 28, 24))
	Kit.Stroke(closeBtn, BRASS, 2)
	Kit.Gloss(closeBtn)
	Kit.HoverScale(closeBtn, 1.07)
	local closeLbl = Kit.Label({
		Text = "X",
		Font = Kit.FontHeavy,
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 51,
		Parent = closeBtn,
	})
	Kit.TextStroke(closeLbl, Color3.fromRGB(72, 12, 12), 1.6)

	-- Inner recessed scrolling body
	local inset = Kit.Frame({
		Name = "Inset",
		Position = UDim2.fromOffset(12, 56),
		Size = UDim2.new(1, -24, 1, -68),
		ZIndex = 47,
		Parent = root,
	})
	Kit.Corner(inset, 9)
	Kit.Gradient(inset, Color3.fromRGB(20, 30, 46), DARK)
	Kit.Stroke(inset, Color3.fromRGB(92, 108, 128), 2)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "OptionsScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(8, 8)
	scroll.Size = UDim2.new(1, -16, 1, -16)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = BRASS
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ZIndex = 48
	scroll.Parent = inset
	Kit.List(scroll, Enum.FillDirection.Vertical, 8)
	Kit.Padding(scroll, 4, 4)

	local nextOrder = 0
	local function takeOrder(): number
		nextOrder += 1
		return nextOrder
	end

	local function addSectionHeader(labelText: string)
		local header = Kit.Frame({
			Name = "Section_" .. labelText,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -4, 0, 24),
			LayoutOrder = takeOrder(),
			ZIndex = 48,
			Parent = scroll,
		})
		local textLbl = Kit.Label({
			Text = labelText,
			Font = Kit.FontHeavy,
			TextSize = 13,
			TextColor3 = Theme.Gold,
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.new(1, -8, 0, 18),
			ZIndex = 49,
			Parent = header,
		})
		Kit.TextStroke(textLbl, DARK, 1.3)
		Kit.Frame({
			BackgroundColor3 = BRASS,
			BackgroundTransparency = 0.55,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 49,
			Parent = header,
		})
	end

	local btnHeight = if compact then Kit.Compact.ButtonHeight else 34

	local function addRowFrame(name: string, titleText: string, descText: string, controlWidth: number): Frame
		local rowHeight = math.max(btnHeight + 14, 54)
		local row = Kit.Frame({
			Name = name,
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, -6, 0, rowHeight),
			LayoutOrder = takeOrder(),
			ZIndex = 48,
			Parent = scroll,
		})
		Kit.Corner(row, 8)
		Kit.Gradient(row, Color3.fromRGB(32, 44, 64), Color3.fromRGB(16, 23, 36))
		Kit.Stroke(row, Color3.fromRGB(72, 88, 110), 1.5)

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
			TextSize = if compact then 14 else 15,
			TextColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, 0, 0, 18),
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 1,
			ZIndex = 49,
			Parent = textCol,
		})
		Kit.TextStroke(rowTitle, DARK, 1.2)

		Kit.Label({
			Text = descText,
			Font = Kit.FontBody,
			TextSize = if compact then 11 else 12,
			TextColor3 = SUBTEXT,
			Size = UDim2.new(1, 0, 0, 16),
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 2,
			ZIndex = 49,
			Parent = textCol,
		})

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

		local toggleBtn = Kit.Button({
			Name = "Toggle",
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(toggleW, btnHeight),
			ZIndex = 50,
			Parent = row,
		})
		Kit.Corner(toggleBtn, 8)
		local btnGrad = Kit.Gradient(toggleBtn, Color3.fromRGB(76, 212, 108), Color3.fromRGB(28, 128, 56))
		local btnStroke = Kit.Stroke(toggleBtn, Color3.fromRGB(160, 244, 178), 1.6)
		Kit.Gloss(toggleBtn)
		Kit.HoverScale(toggleBtn, 1.04)

		local btnLbl = Kit.Label({
			Text = "ON",
			Font = Kit.FontHeavy,
			TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 51,
			Parent = toggleBtn,
		})
		Kit.TextStroke(btnLbl, DARK, 1.3)

		local currentOn = true
		local function refresh(settings: Settings)
			currentOn = readState(settings)
			if currentOn then
				btnGrad.Color = ColorSequence.new(Color3.fromRGB(76, 212, 108), Color3.fromRGB(28, 128, 56))
				btnStroke.Color = Color3.fromRGB(160, 244, 178)
				btnLbl.Text = "ON"
				btnLbl.TextColor3 = Color3.new(1, 1, 1)
			else
				btnGrad.Color = ColorSequence.new(Color3.fromRGB(78, 88, 104), Color3.fromRGB(36, 44, 56))
				btnStroke.Color = Color3.fromRGB(110, 124, 144)
				btnLbl.Text = "OFF"
				btnLbl.TextColor3 = SUBTEXT
			end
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
	local pctWidth = 44

	local function addSliderRow(
		name: string,
		titleText: string,
		descText: string,
		fillTop: Color3,
		fillBottom: Color3,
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
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(pctWidth, 26),
			ZIndex = 51,
			Parent = controlWrap,
		})
		Kit.Corner(pctBtn, 6)
		local pctGrad = Kit.Gradient(pctBtn, Color3.fromRGB(54, 68, 90), Color3.fromRGB(26, 34, 48))
		local pctStroke = Kit.Stroke(pctBtn, Color3.fromRGB(108, 126, 150), 1.4)
		local pctLbl = Kit.Label({
			Text = "100%",
			Font = Kit.FontHeavy,
			TextSize = 11,
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 52,
			Parent = pctBtn,
		})
		Kit.TextStroke(pctLbl, DARK, 1.1)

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
			BackgroundColor3 = Color3.fromRGB(16, 22, 34),
			Active = false,
			ZIndex = 51,
			Parent = hitArea,
		})
		Kit.Corner(track, 6)
		Kit.Stroke(track, Color3.fromRGB(82, 98, 122), 1.5)

		local fill = Kit.Frame({
			Name = "Fill",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Active = false,
			ZIndex = 52,
			Parent = track,
		})
		Kit.Corner(fill, 6)
		Kit.Gradient(fill, fillTop, fillBottom)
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
		Kit.Gradient(knob, Color3.fromRGB(255, 228, 134), Color3.fromRGB(196, 132, 32))
		local knobStroke = Kit.Stroke(knob, Color3.fromRGB(255, 246, 206), 2)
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
				pctLbl.Text = "MUTE"
				pctLbl.TextColor3 = Color3.fromRGB(255, 160, 152)
				pctGrad.Color = ColorSequence.new(Color3.fromRGB(116, 44, 46), Color3.fromRGB(64, 22, 26))
				pctStroke.Color = Color3.fromRGB(196, 86, 86)
			else
				pctLbl.Text = `{pct}%`
				pctLbl.TextColor3 = Color3.new(1, 1, 1)
				pctGrad.Color = ColorSequence.new(Color3.fromRGB(58, 76, 102), Color3.fromRGB(28, 38, 54))
				pctStroke.Color = Color3.fromRGB(116, 136, 162)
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
			if not dragging or not isOpen then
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

	addSliderRow(
		"MasterVolume",
		"Master Volume",
		"Overall game audio level",
		Color3.fromRGB(246, 198, 78),
		Color3.fromRGB(184, 118, 26),
		function(s: Settings): number
			return s.masterVolume
		end,
		function(v: number)
			ClientSettings.Set("masterVolume", v)
		end
	)

	addSliderRow(
		"SfxVolume",
		"Sound Effects",
		"Casting, reeling, catches, coins, and UI",
		Color3.fromRGB(78, 212, 168),
		Color3.fromRGB(28, 134, 102),
		function(s: Settings): number
			return s.sfxVolume
		end,
		function(v: number)
			ClientSettings.Set("sfxVolume", v)
		end
	)

	addSliderRow(
		"MusicAmbienceVolume",
		"Music & Ambience",
		"Music, waterfall, ocean, pond, and rain",
		Color3.fromRGB(86, 168, 246),
		Color3.fromRGB(36, 94, 166),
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

	local function close()
		if not isOpen then
			return
		end
		isOpen = false
		overlay.Visible = false
	end

	local function open()
		isOpen = true
		overlay.Visible = true
		scroll.CanvasPosition = Vector2.zero
		if popTween then
			popTween:Cancel()
		end
		rootScale.Scale = 0.93
		local tween = TweenService:Create(rootScale, OPEN_TWEEN, { Scale = 1 })
		popTween = tween
		tween:Play()
	end

	closeBtn.Activated:Connect(close)
	backdropClick.Activated:Connect(close)

	return {
		Open = open,
		Close = close,
		Toggle = function()
			if isOpen then
				close()
			else
				open()
			end
		end,
		IsOpen = function(): boolean
			return isOpen
		end,
	}
end

return SettingsModal
