--!strict
-- Design tokens for the "lagoon" UI redesign (reports/Reel It In UI redesign.md, "Give every
-- colour a job"). Every colour has one job. Values are starting points to tune on the
-- smallest phone preset, not measured optima. Kit.Theme maps its legacy keys onto these, so
-- unmigrated code shifts palette with everything else.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Tokens = {}

-- Surfaces lift from grey-navy slate toward deep water; actions carry the hue.
Tokens.Color = {
	-- Neutrals (dark enough for white text over a bright world)
	Ink = Color3.fromRGB(10, 24, 36), -- outlines, text strokes, drop shadows (was PanelDark 12,18,28)
	Abyss = Color3.fromRGB(18, 44, 64), -- panel body (was Panel 20,29,43)
	Deep = Color3.fromRGB(24, 60, 84), -- inset wells, list backgrounds
	Shoal = Color3.fromRGB(38, 92, 118), -- raised card base before rarity tint (was Steel 74,90,112)
	Foam = Color3.fromRGB(255, 248, 232), -- primary text
	Mist = Color3.fromRGB(190, 214, 226), -- secondary text

	-- Frame language: driftwood signs and brass trim
	Driftwood = Color3.fromRGB(158, 102, 48),
	DriftwoodDark = Color3.fromRGB(96, 58, 28),
	Brass = Color3.fromRGB(229, 175, 69),
	BrassDark = Color3.fromRGB(150, 104, 30),

	-- Roles (face, then the darker "lip" under it)
	Sun = Color3.fromRGB(255, 200, 48), -- Gold counter and every Gold earn/spend action
	SunDark = Color3.fromRGB(196, 124, 20),
	Kelp = Color3.fromRGB(72, 206, 96), -- "go": Cast, Keep, Place, Equip
	KelpDark = Color3.fromRGB(30, 128, 52),
	Lagoon = Color3.fromRGB(40, 178, 226), -- neutral, secondary, navigation, info
	LagoonDark = Color3.fromRGB(20, 102, 150),
	Coral = Color3.fromRGB(255, 94, 86), -- alerts, count badges, NEW dots, close, destructive
	CoralDark = Color3.fromRGB(176, 44, 44),
	Pearl = Color3.fromRGB(132, 222, 236), -- Tide Reset and prestige only
	PearlDark = Color3.fromRGB(70, 150, 170),
	RobuxFace = Color3.fromRGB(255, 255, 255), -- paid items only: inverted white face
	RobuxText = Color3.fromRGB(0, 176, 111),
	RobuxDark = Color3.fromRGB(0, 120, 76),
	Disabled = Color3.fromRGB(92, 108, 120),
	DisabledDark = Color3.fromRGB(56, 66, 76),
}

-- Button roles. Sun never appears on anything bought with Robux (paid uses the Robux role).
export type Role = "Sun" | "Kelp" | "Lagoon" | "Coral" | "Pearl" | "Robux" | "Driftwood" | "Disabled"

export type RoleStyle = {
	face: Color3,
	lip: Color3,
	text: Color3,
	textStroke: Color3,
}

local C = Tokens.Color
Tokens.Roles = {
	Sun = { face = C.Sun, lip = C.SunDark, text = C.Ink, textStroke = C.Sun:Lerp(Color3.new(1, 1, 1), 0.5) },
	Kelp = { face = C.Kelp, lip = C.KelpDark, text = C.Foam, textStroke = C.Ink },
	Lagoon = { face = C.Lagoon, lip = C.LagoonDark, text = C.Foam, textStroke = C.Ink },
	Coral = { face = C.Coral, lip = C.CoralDark, text = C.Foam, textStroke = C.Ink },
	Pearl = { face = C.Pearl, lip = C.PearlDark, text = C.Ink, textStroke = C.Pearl:Lerp(Color3.new(1, 1, 1), 0.5) },
	Robux = { face = C.RobuxFace, lip = C.RobuxDark, text = C.RobuxText, textStroke = C.RobuxFace },
	Driftwood = { face = C.Driftwood, lip = C.DriftwoodDark, text = C.Foam, textStroke = C.Ink },
	Disabled = { face = C.Disabled, lip = C.DisabledDark, text = C.Mist, textStroke = C.Ink },
} :: { [Role]: RoleStyle }

function Tokens.Role(role: Role): RoleStyle
	return Tokens.Roles[role]
end

-- Scales, in design pixels at the 820 px-tall layout (Kit.AutoScale applies the UIScale).
Tokens.Radius = {
	XS = 4, -- chips
	S = 8, -- buttons
	M = 12, -- cards
	L = 18, -- panels
}

-- Caption is the floor. 14 design px renders at ~10 px at the 0.72 compact scale, under Apple's
-- smallest text style (11 pt; Roblox GUI pixels are points on iOS), so touch-only screens get
-- 16 (11.5 pt at the floor). Read once when the HUD is built.
local CAPTION_DESKTOP = 14
local CAPTION_TOUCH = 16
-- Roblox's PreferredTextSize (Settings > Accessibility): design px added to Caption and Body.
-- Only the two small sizes grow; titles and numbers are already large, and the fixed-width
-- layouts measure Caption text, so growing everything would clip the HUD.
local PREFERRED_TEXT_EXTRA = { Medium = 0, Large = 1, Larger = 2, Largest = 3 }

local function preferredTextExtra(): number
	local ok, size = pcall(function()
		return GuiService.PreferredTextSize
	end)
	if not ok or typeof(size) ~= "EnumItem" then
		return 0
	end
	return (PREFERRED_TEXT_EXTRA :: { [string]: number })[size.Name] or 0
end

local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local textExtra = preferredTextExtra()

Tokens.Text = {
	Caption = (if touchOnly then CAPTION_TOUCH else CAPTION_DESKTOP) + textExtra,
	Body = 18 + textExtra,
	Button = 20,
	Title = 26,
	Number = 30,
	Display = 40,
	Hero = 64,
}

Tokens.Stroke = {
	Hairline = 1.5,
	Rim = 2.5,
	Bold = 4,
}

Tokens.Space = {
	XS = 4,
	S = 8,
	M = 12,
	L = 16,
	XL = 24,
	XXL = 32,
}

-- Lip height of a role button, as a share of its height (the bottom band of the gradient).
Tokens.LipShare = 0.16

-- Motion tokens. Animate a child UIScale, not Size, so layouts do not recompute.
Tokens.Motion = {
	Press = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	PressScale = 0.94,
	Hover = TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	HoverScale = 1.04,
	Release = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	PanelIn = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	PanelInFrom = 0.85,
	PanelOut = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	CardSlide = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Stamp = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	StampFrom = 1.25,
	Fade = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Bar = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

return Tokens
