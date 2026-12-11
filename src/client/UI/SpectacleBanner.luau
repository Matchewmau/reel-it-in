--!strict
-- Top-centre spectacle banner for rare catches, server announcements and milestone flex
-- moments, on the lagoon tokens (Abyss plaque, Brass trim, the caller's accent on the trim).
-- Queues back-to-back calls cleanly (max 4) and adapts to compact phones via Kit.IsCompact().
-- When the accent is a rarity colour the banner also shows that tier's pips, so rarity never
-- rests on colour alone. Under reduced motion it appears and leaves in place (no slide, pop
-- or shimmer sweep).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Types = require(ReplicatedStorage.Shared.Types)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local Kit = require(script.Parent.Kit)

local SpectacleBanner = {}

type Rarity = Types.Rarity

local C = Kit.Color
local T = Kit.Tokens

local MAX_QUEUE = 4
local DEFAULT_DURATION = 4.2
local MIN_DURATION = 1.2
local MAX_DURATION = 12.0
local ENTER_TIME = 0.38
local EXIT_TIME = 0.28
local SHIMMER_TIME = 0.85
local QUEUE_GAP = 0.16

local DESKTOP_WIDTH = 440
local DESKTOP_HEIGHT = 66
local DESKTOP_REST_Y = 74 -- sits cleanly below HUDController's WeatherHolder (Y = 10..68)

local COMPACT_WIDTH = 312 -- fits between top-left sidebar and top-right GoldCard on small phones
local COMPACT_HEIGHT = 56
local COMPACT_REST_Y = 72

local HIDDEN_Y = -92
local BANNER_ZINDEX = 30
local PIP_SIZE = 6
local SUBTITLE_MAX_LINES = 2 -- a long subtitle wraps (the banner grows) instead of truncating
local RARITY_MATCH = 0.02 -- per-channel tolerance when matching an accent to a rarity colour

local ENTER_TWEEN = TweenInfo.new(ENTER_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local EXIT_TWEEN = TweenInfo.new(EXIT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local SHIMMER_TWEEN = TweenInfo.new(SHIMMER_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local GLOW_IN_TWEEN = TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GLOW_SETTLE_TWEEN = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

type BannerEntry = {
	title: string,
	subtitle: string,
	accentColor: Color3,
	duration: number,
}

type BannerRefs = {
	root: Frame,
	uiScale: UIScale,
	glow: Frame,
	plaque: Frame,
	plaqueStroke: UIStroke,
	topTrimGradient: UIGradient,
	bottomTrimGradient: UIGradient,
	shimmerGradient: UIGradient,
	leftPip: Frame,
	rightPip: Frame,
	leftPipCore: Frame,
	rightPipCore: Frame,
	titleLabel: TextLabel,
	subtitleLabel: TextLabel,
	pipHolder: Frame,
}

local refs: BannerRefs? = nil
local queue: { BannerEntry } = {}
local isShowing = false
local isEnabled = true
local activeTweens: { Tween } = {}
local showToken = 0
local initToken = 0

local function cancelActiveTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function trackTween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local tween = TweenService:Create(instance, info, goal)
	table.insert(activeTweens, tween)
	tween:Play()
	return tween
end

local function makePip(parent: GuiObject, name: string, anchorX: number, posOffsetX: number): (Frame, Frame)
	local pip = Kit.Frame({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(anchorX, posOffsetX, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
		Rotation = 45,
		BackgroundColor3 = C.Brass,
		ZIndex = BANNER_ZINDEX + 4,
		Active = false,
		Parent = parent,
	})
	Kit.Corner(pip, 2)
	Kit.Stroke(pip, C.Ink, 1.4)

	local core = Kit.Frame({
		Name = "Core",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = C.Foam,
		ZIndex = BANNER_ZINDEX + 5,
		Active = false,
		Parent = pip,
	})
	Kit.Corner(core, 1)

	return pip, core
end

local function textInsetFor(compact: boolean): number
	return if compact then 30 else 42
end

local function applyResponsiveLayout(banner: BannerRefs): number
	local compact = Kit.IsCompact()
	local width = if compact then COMPACT_WIDTH else DESKTOP_WIDTH
	local height = if compact then COMPACT_HEIGHT else DESKTOP_HEIGHT
	local restY = if compact then COMPACT_REST_Y else DESKTOP_REST_Y

	banner.root.Size = UDim2.fromOffset(width, height)

	local pipSize = if compact then 8 else 10
	local pipInset = if compact then 16 else 22
	banner.leftPip.Size = UDim2.fromOffset(pipSize, pipSize)
	banner.leftPip.Position = UDim2.new(0, pipInset, 0.5, 0)
	banner.rightPip.Size = UDim2.fromOffset(pipSize, pipSize)
	banner.rightPip.Position = UDim2.new(1, -pipInset, 0.5, 0)

	local textInset = textInsetFor(compact)
	banner.titleLabel.TextSize = if compact then T.Text.Body else T.Text.Button
	banner.titleLabel.Position = UDim2.fromOffset(textInset, if compact then 7 else 9)
	banner.titleLabel.Size = UDim2.new(1, -textInset * 2, 0, if compact then 22 else 26)

	banner.subtitleLabel.TextSize = T.Text.Caption
	banner.subtitleLabel.TextWrapped = false
	banner.subtitleLabel.Position = UDim2.fromOffset(textInset, if compact then 30 else 36)
	banner.subtitleLabel.Size = UDim2.new(1, -textInset * 2, 0, if compact then 18 else 20)

	return restY
end

local function textSize(text: string, size: number, font: Enum.Font, width: number): Vector2
	return TextService:GetTextSize(text, size, font, Vector2.new(width, 10_000))
end

-- Fit the text instead of truncating it: the title steps down toward the Caption floor until it
-- fits on one line, and a long subtitle wraps onto a second line with the plaque growing to hold it.
local function fitText(banner: BannerRefs, entry: BannerEntry)
	local compact = Kit.IsCompact()
	local available = banner.root.Size.X.Offset - textInsetFor(compact) * 2

	local title = banner.titleLabel
	local size = title.TextSize
	while size > T.Text.Caption and textSize(entry.title, size, title.Font, 10_000).X > available do
		size -= 1
	end
	title.TextSize = size

	if entry.subtitle == "" then
		return
	end
	local subtitle = banner.subtitleLabel
	local lineHeight = textSize("Ag", subtitle.TextSize, subtitle.Font, 10_000).Y
	local wrapped = textSize(entry.subtitle, subtitle.TextSize, subtitle.Font, available).Y
	local lines = math.clamp(math.round(wrapped / lineHeight), 1, SUBTITLE_MAX_LINES)
	if lines > 1 then
		local extra = (lines - 1) * lineHeight
		subtitle.TextWrapped = true
		subtitle.Size = UDim2.new(1, -textInsetFor(compact) * 2, 0, subtitle.Size.Y.Offset + extra)
		banner.root.Size = UDim2.fromOffset(banner.root.Size.X.Offset, banner.root.Size.Y.Offset + extra)
	end
end

-- The rarity whose colour the accent is, if any (callers pass Rarities colours for catches).
local function rarityForAccent(color: Color3): Rarity?
	for _, tier: Rarity in Rarities.Order do
		local tierColor = Kit.RarityColor(tier)
		if
			math.abs(tierColor.R - color.R) <= RARITY_MATCH
			and math.abs(tierColor.G - color.G) <= RARITY_MATCH
			and math.abs(tierColor.B - color.B) <= RARITY_MATCH
		then
			return tier
		end
	end
	return nil
end

local function applyTheme(banner: BannerRefs, entry: BannerEntry)
	local accent = entry.accentColor
	local brightAccent = accent:Lerp(C.Foam, 0.36)
	local brassMix = accent:Lerp(C.Brass, 0.28)
	local deepAccent = accent:Lerp(C.Ink, 0.35)

	banner.glow.BackgroundColor3 = accent
	banner.plaqueStroke.Color = brassMix

	local trimSequence = ColorSequence.new({
		ColorSequenceKeypoint.new(0, deepAccent),
		ColorSequenceKeypoint.new(0.25, accent),
		ColorSequenceKeypoint.new(0.5, brightAccent),
		ColorSequenceKeypoint.new(0.75, accent),
		ColorSequenceKeypoint.new(1, deepAccent),
	})
	banner.topTrimGradient.Color = trimSequence
	banner.bottomTrimGradient.Color = trimSequence

	banner.shimmerGradient.Color = ColorSequence.new(accent:Lerp(C.Foam, 0.68))

	banner.leftPip.BackgroundColor3 = accent
	banner.rightPip.BackgroundColor3 = accent
	banner.leftPipCore.BackgroundColor3 = brightAccent
	banner.rightPipCore.BackgroundColor3 = brightAccent

	banner.titleLabel.Text = entry.title
	banner.titleLabel.TextColor3 = brightAccent
	banner.subtitleLabel.Text = entry.subtitle
	banner.subtitleLabel.Visible = entry.subtitle ~= ""

	-- Tier pips on the bottom trim when the accent is a rarity colour.
	local rarity: Rarity? = rarityForAccent(accent)
	for _, child in banner.pipHolder:GetChildren() do
		child:Destroy()
	end
	banner.pipHolder.Visible = rarity ~= nil
	if rarity then
		local pips = Kit.RarityPips(banner.pipHolder, rarity, PIP_SIZE)
		pips.AnchorPoint = Vector2.new(0.5, 0.5)
		pips.Position = UDim2.fromScale(0.5, 0.5)
	end

	fitText(banner, entry)

	-- When subtitle is omitted, vertically centre the title cleanly inside the plaque.
	if entry.subtitle == "" then
		local compact = Kit.IsCompact()
		local textInset = textInsetFor(compact)
		banner.titleLabel.Position = UDim2.new(0, textInset, 0.5, if compact then -11 else -13)
	end
end

local function runShimmerSweep(banner: BannerRefs, token: number)
	if showToken ~= token or not banner.root.Parent then
		return
	end
	banner.shimmerGradient.Offset = Vector2.new(-1.35, 0)
	trackTween(banner.shimmerGradient, SHIMMER_TWEEN, { Offset = Vector2.new(1.35, 0) })
end

local function processQueue(sessionToken: number)
	while #queue > 0 do
		local banner = refs
		if initToken ~= sessionToken or not banner or not banner.root.Parent then
			break
		end

		local entry = table.remove(queue, 1)
		if not entry then
			break
		end

		cancelActiveTweens()
		showToken += 1
		local token = showToken

		local restY = applyResponsiveLayout(banner)
		applyTheme(banner, entry)

		local reduced = Kit.ReducedMotion()
		banner.glow.BackgroundTransparency = 0.85
		banner.shimmerGradient.Offset = Vector2.new(-1.35, 0)
		if reduced then
			-- Reduced motion: appear in place; only the halo fades in.
			banner.root.Position = UDim2.new(0.5, 0, 0, restY)
			banner.uiScale.Scale = 1
		else
			banner.root.Position = UDim2.new(0.5, 0, 0, HIDDEN_Y)
			banner.uiScale.Scale = 0.78
		end
		banner.root.Visible = true

		-- Slide down from top with Back.Out scale pop and rarity halo flare.
		if not reduced then
			trackTween(banner.root, ENTER_TWEEN, { Position = UDim2.new(0.5, 0, 0, restY) })
			trackTween(banner.uiScale, ENTER_TWEEN, { Scale = 1.0 })
		end
		trackTween(banner.glow, GLOW_IN_TWEEN, { BackgroundTransparency = 0.52 })

		if not reduced then
			task.delay(0.18, function()
				runShimmerSweep(banner, token)
			end)
		end

		task.delay(0.45, function()
			if showToken ~= token or not banner.root.Parent then
				return
			end
			trackTween(banner.glow, GLOW_SETTLE_TWEEN, { BackgroundTransparency = 0.72 })
		end)

		if entry.duration >= 2.8 and not reduced then
			task.delay(entry.duration * 0.52, function()
				runShimmerSweep(banner, token)
			end)
		end

		task.wait(entry.duration)
		if initToken ~= sessionToken or not banner.root.Parent then
			break
		end

		-- Smooth slide-up exit (reduced motion: the halo fades, then the banner is gone).
		if not reduced then
			trackTween(banner.root, EXIT_TWEEN, { Position = UDim2.new(0.5, 0, 0, HIDDEN_Y) })
			trackTween(banner.uiScale, EXIT_TWEEN, { Scale = 0.9 })
		end
		trackTween(banner.glow, EXIT_TWEEN, { BackgroundTransparency = 1 })
		task.wait(EXIT_TIME + 0.03)

		if initToken ~= sessionToken or not banner.root.Parent then
			break
		end

		banner.root.Visible = false
		if #queue > 0 then
			task.wait(QUEUE_GAP)
		end
	end

	if initToken == sessionToken then
		isShowing = false
	end
end

function SpectacleBanner.Init(parentGui: ScreenGui)
	initToken += 1
	showToken += 1
	cancelActiveTweens()
	table.clear(queue)
	isShowing = false

	if refs then
		refs.root:Destroy()
		refs = nil
	end

	-- Ensure responsive viewport scaling if parentGui does not already have Kit.AutoScale.
	if not parentGui:FindFirstChildOfClass("UIScale") then
		Kit.AutoScale(parentGui)
	end

	local root = Kit.Frame({
		Name = "SpectacleBanner",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, HIDDEN_Y),
		Size = UDim2.fromOffset(DESKTOP_WIDTH, DESKTOP_HEIGHT),
		ZIndex = BANNER_ZINDEX,
		Active = false,
		Visible = false,
		Parent = parentGui,
	})

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = root

	local glow = Kit.Frame({
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 14, 1, 12),
		BackgroundColor3 = C.Brass,
		BackgroundTransparency = 0.72,
		ZIndex = BANNER_ZINDEX,
		Active = false,
		Parent = root,
	})
	Kit.Corner(glow, T.Radius.L - 3)

	local plaque = Kit.Frame({
		Name = "Plaque",
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = BANNER_ZINDEX + 1,
		Active = false,
		Parent = root,
	})
	Kit.Corner(plaque, T.Radius.M)
	Kit.Gradient(plaque, C.Abyss, C.Ink)
	Kit.Trim(plaque, C.Brass)
	Kit.Gloss(plaque)

	local plaqueStroke = plaque:FindFirstChildOfClass("UIStroke") :: UIStroke

	-- Top and bottom accent trim bars nested inside the brass-riveted frame.
	local topTrim = Kit.Frame({
		Name = "TopTrim",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, -24, 0, 4),
		ZIndex = BANNER_ZINDEX + 2,
		Active = false,
		Parent = plaque,
	})
	Kit.Corner(topTrim, 2)
	local topTrimGradient = Kit.Gradient(topTrim, C.Brass, C.BrassDark)
	topTrimGradient.Rotation = 0

	local bottomTrim = Kit.Frame({
		Name = "BottomTrim",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -24, 0, 4),
		ZIndex = BANNER_ZINDEX + 2,
		Active = false,
		Parent = plaque,
	})
	Kit.Corner(bottomTrim, 2)
	local bottomTrimGradient = Kit.Gradient(bottomTrim, C.Brass, C.BrassDark)
	bottomTrimGradient.Rotation = 0

	-- Metallic shimmer sweep layer clipped inside the plaque, sweeping across brass/rarity trim.
	local shimmer = Kit.Frame({
		Name = "Shimmer",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		ZIndex = BANNER_ZINDEX + 3,
		Active = false,
		Parent = plaque,
	})
	local shimmerGradient = Instance.new("UIGradient")
	shimmerGradient.Rotation = 20
	shimmerGradient.Offset = Vector2.new(-1.35, 0)
	shimmerGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(0.46, 0.62),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(0.54, 0.62),
		NumberSequenceKeypoint.new(0.65, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	shimmerGradient.Parent = shimmer

	local leftPip, leftPipCore = makePip(plaque, "LeftEmblem", 0, 22)
	local rightPip, rightPipCore = makePip(plaque, "RightEmblem", 1, -22)

	local titleLabel = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Button,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(42, 9),
		Size = UDim2.new(1, -84, 0, 26),
		ZIndex = BANNER_ZINDEX + 4,
		Active = false,
		Parent = plaque,
	})
	Kit.TextStroke(titleLabel, C.Ink, 2.0)

	local subtitleLabel = Kit.Label({
		Name = "Subtitle",
		Text = "",
		Font = Kit.Font,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(42, 36),
		Size = UDim2.new(1, -84, 0, 20),
		ZIndex = BANNER_ZINDEX + 4,
		Active = false,
		Parent = plaque,
	})
	Kit.TextStroke(subtitleLabel, C.Ink, 1.4)

	-- Holds the tier pips (applyTheme fills it when the accent is a rarity colour).
	local pipHolder = Kit.Frame({
		Name = "RarityPipHolder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(80, 12),
		ZIndex = BANNER_ZINDEX + 4,
		Active = false,
		Visible = false,
		Parent = plaque,
	})

	refs = {
		root = root,
		uiScale = uiScale,
		glow = glow,
		plaque = plaque,
		plaqueStroke = plaqueStroke,
		topTrimGradient = topTrimGradient,
		bottomTrimGradient = bottomTrimGradient,
		shimmerGradient = shimmerGradient,
		leftPip = leftPip,
		rightPip = rightPip,
		leftPipCore = leftPipCore,
		rightPipCore = rightPipCore,
		titleLabel = titleLabel,
		subtitleLabel = subtitleLabel,
		pipHolder = pipHolder,
	}

	applyResponsiveLayout(refs :: BannerRefs)
end

function SpectacleBanner.SetEnabled(enabled: boolean)
	isEnabled = enabled
	if not enabled then
		table.clear(queue)
	end
end

function SpectacleBanner.Show(title: string, subtitle: string, accentColor: Color3, duration: number?)
	if not isEnabled then
		return
	end
	if not refs or not refs.root.Parent then
		return
	end
	if title == "" and subtitle == "" then
		return
	end

	local clampedDuration = math.clamp(duration or DEFAULT_DURATION, MIN_DURATION, MAX_DURATION)
	if #queue >= MAX_QUEUE then
		table.remove(queue, 1)
	end
	local entry: BannerEntry = {
		title = title :: string,
		subtitle = subtitle :: string,
		accentColor = accentColor,
		duration = clampedDuration,
	}
	table.insert(queue, entry)

	if not isShowing then
		isShowing = true
		local sessionToken = initToken
		task.spawn(processQueue, sessionToken)
	end
end

return SpectacleBanner
