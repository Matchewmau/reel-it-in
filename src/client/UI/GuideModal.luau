--!strict
-- Multi-page nautical "ANGLER'S HANDBOOK — LEARN THE ROPES" interactive guide modal.
-- Features 6 illustrated cards with spinning 3D previews, clickable page dots,
-- Prev/Next navigation, and quick "Go There" teleport shortcuts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Net = require(Shared.Net)

local Kit = require(script.Parent.Kit)
local ModelPreview = require(script.Parent.ModelPreview)

export type Handle = {
	Open: (page: number?) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

type GuidePage = {
	tag: string,
	title: string,
	body: string,
	tip: string,
	accent: Color3,
	preview: ModelPreview.Spec,
	teleportKind: string?,
	teleportLabel: string?,
}

local Theme = Kit.Theme
local DARK = Theme.PanelDark
local BRASS = Theme.Brass
local WOOD_DARK = Color3.fromRGB(64, 38, 22)
local CREAM = Color3.fromRGB(255, 240, 194)
local BODY_INK = Color3.fromRGB(224, 234, 246)
local OPEN_TWEEN = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local PAGES: { GuidePage } = {
	{
		tag = "CHAPTER I  •  WATERS",
		title = "Casting & Biomes",
		body = "The Basin has two fishing waters to start:\n• River & The Falls = Freshwater (Minnow, Koi, Axolotl, Jade River Dragon)\n• The Abyss = Saltwater (Clownfish, Goblin Shark, Angler, Leviathan)\nA third, the steaming Hot Springs (Thermal), opens later.\n\nWalk up to the shoreline and press [E] CAST (or tap CAST on mobile) to drop your line.",
		tip = "PRO TIP: Use the right-side Teleport bar anytime to zip straight between waters.",
		accent = Color3.fromRGB(68, 192, 248),
		preview = { kind = "Creature", id = "SpottedKoi", mutation = "Normal" },
		teleportKind = "Freshwater",
		teleportLabel = "Go to River",
	},
	{
		tag = "CHAPTER II  •  TACKLE",
		title = "Bait Biome Rules",
		body = "Every bait is tuned to a water type:\n• Freshwater Baits: Earthworm & Glowing Firefly only work in Freshwater.\n• Saltwater Baits: Krill Paste & Squid Ink Capsule only work in The Abyss.\n• Thermal Baits: Vent Shrimp & Mineral Geode only work in the Hot Springs.\n• Starlight Roe works in ANY water with 4x Mythic odds!\n\nYour equipped bait even dangles right on your rod tip as you fish.",
		tip = "PRO TIP: Check the Baits tab for the rotating 20% OFF Merchant Special!",
		accent = Color3.fromRGB(246, 174, 72),
		preview = { kind = "Bait", id = "GlowingFirefly" },
		teleportKind = "Hub",
		teleportLabel = "Visit Bait Merchant",
	},
	{
		tag = "CHAPTER III  •  TECHNIQUE",
		title = "Reeling Mastery",
		body = "When a fish bites, the tension track appears near the bottom of your screen:\n• HOLD click, tap, or Space to push your green catch zone right.\n• RELEASE to let it drift back left.\n• Keep the fish marker inside the green zone until progress hits 100% — then watch your catch leap straight out of the water into your hands!",
		tip = "PRO TIP: Higher-rarity rods widen your green catch zone up to +55%!",
		accent = Color3.fromRGB(58, 224, 122),
		preview = { kind = "Creature", id = "AbyssalAngler", mutation = "Normal" },
		teleportKind = "Saltwater",
		teleportLabel = "Go to The Abyss",
	},
	{
		tag = "CHAPTER IV  •  TYCOON",
		title = "Pond Tycoon & Auras",
		body = "Slot your heaviest and rarest fish into My Pond to earn passive Gold every second — even while offline (25% rate for up to 2 hours!).\n\nTap ⚡ EQUIP BEST in Backpack or My Pond to automatically slot your highest-earning catches. Epic, Legendary, and Mythic fish also radiate powerful Pond Auras!",
		tip = "PRO TIP: Visit a neighbour's pond and feed it for a shared +15% Luck blessing!",
		accent = Color3.fromRGB(255, 208, 68),
		preview = { kind = "Creature", id = "CrystalAxolotl", mutation = "Normal" },
		teleportKind = "MyPond",
		teleportLabel = "Go to My Pond",
	},
	{
		tag = "CHAPTER V  •  PHENOMENA",
		title = "Weather & Mutations",
		body = "Keep an eye on the sky and the top Weather Banner! Rare mutations multiply a creature's income dramatically:\n• Albino (1.5x) & Golden (2.5x) — anytime\n• Bioluminescent (4x) — Night, Squid Ink Capsule, or Abyssal Trident\n• Storm-Charged (6x) — Rain & Thunderstorms\n• Void-Touched (10x) — Starlight Roe or Chronos Sovereign Rod",
		tip = "PRO TIP: Storms double mutation odds AND boost Rare+ catch rates!",
		accent = Color3.fromRGB(186, 114, 255),
		preview = { kind = "Creature", id = "ThunderheadCatfish", mutation = "StormCharged" },
		teleportKind = nil,
		teleportLabel = nil,
	},
	{
		tag = "CHAPTER VI  •  MASTERY",
		title = "Rods, Fusion & Fish Index",
		body = "Spend Gold at the Rod Gacha Shrine to unlock stronger rods with higher Luck, Weight power, and wider catch bars (Epic+ guaranteed within 40 pulls).\n\nFuse shards directly in the Rods tab to ascend owned rods from ★1 up to ★5, and fill out every species in the Fish Index (seasonal ones return every other week) for permanent Luck bonuses and Gold milestones!",
		tip = "PRO TIP: Every rod star above ★1 adds +8% Luck and +4% Weight power!",
		accent = Color3.fromRGB(255, 110, 126),
		preview = { kind = "Rod", id = "ChronosSovereignRod" },
		teleportKind = "Hub",
		teleportLabel = "Go to Shrine",
	},
}

local GuideModal = {}

function GuideModal.Create(parentGui: ScreenGui, onToast: ((text: string, kind: string?) -> ())?): Handle
	local compact = Kit.IsCompact()
	local currentPage = 1
	local isOpen = false
	local popTween: Tween? = nil
	local activePreview: ViewportFrame? = nil
	local teleporting = false

	local overlay = Kit.Frame({
		Name = "GuideModalOverlay",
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
		Name = "GuideWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if compact then UDim2.fromScale(0.88, 0.84) else UDim2.fromScale(0.76, 0.74),
		BackgroundColor3 = Color3.fromRGB(36, 44, 56),
		Active = true,
		ZIndex = 46,
		Parent = overlay,
	})
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(560, 446)
	constraint.Parent = root
	Kit.Corner(root, 12)
	Kit.Gradient(root, Color3.fromRGB(54, 66, 86), Color3.fromRGB(22, 30, 42))
	Kit.Trim(root, BRASS)

	local rootScale = Instance.new("UIScale")
	rootScale.Scale = 1
	rootScale.Parent = root

	-- Carved wood header rail
	local rail = Kit.Frame({
		Name = "HeaderRail",
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 42),
		ZIndex = 48,
		Parent = root,
	})
	Kit.Corner(rail, 8)
	Kit.Gradient(rail, Color3.fromRGB(164, 108, 52), WOOD_DARK)
	Kit.Stroke(rail, BRASS, 2)
	Kit.Gloss(rail)

	local headerTitle = Kit.Label({
		Name = "Title",
		Text = "ANGLER'S HANDBOOK",
		Font = Kit.FontHeavy,
		TextSize = if compact then 17 else 21,
		TextColor3 = CREAM,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(44, 2),
		Size = UDim2.new(1, -88, 0, 24),
		ZIndex = 49,
		Parent = rail,
	})
	Kit.TextStroke(headerTitle, Color3.fromRGB(48, 26, 12), 1.8)

	local headerSub = Kit.Label({
		Name = "Subtitle",
		Text = "LEARN THE ROPES",
		Font = Kit.FontHeavy,
		TextSize = if compact then 10 else 11,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(44, 24),
		Size = UDim2.new(1, -88, 0, 15),
		ZIndex = 49,
		Parent = rail,
	})
	Kit.TextStroke(headerSub, DARK, 1.2)

	local closeBtn = Kit.Button({
		Name = "Close",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(36, 36),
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
		TextSize = 19,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 51,
		Parent = closeBtn,
	})
	Kit.TextStroke(closeLbl, Color3.fromRGB(72, 12, 12), 1.6)

	-- Inner recessed parchment/navy stage
	local navHeight = if compact then Kit.Compact.ButtonHeight + 10 else 48
	local contentStage = Kit.Frame({
		Name = "ContentStage",
		Position = UDim2.fromOffset(14, 58),
		Size = UDim2.new(1, -28, 1, -(58 + navHeight + 12)),
		ZIndex = 47,
		Parent = root,
	})
	Kit.Corner(contentStage, 9)
	Kit.Gradient(contentStage, Color3.fromRGB(24, 35, 52), DARK)
	local stageStroke = Kit.Stroke(contentStage, Color3.fromRGB(96, 114, 138), 2)

	-- Illustrated 3D medallion on left (desktop) or compact top-left
	local artSize = if compact then 82 else 118
	local medallion = Kit.Frame({
		Name = "Illustration",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(artSize, artSize),
		ZIndex = 48,
		Parent = contentStage,
	})
	Kit.Corner(medallion, 10)
	local medallionGrad = Kit.Gradient(medallion, Color3.fromRGB(48, 76, 108), DARK)
	local medallionStroke = Kit.Stroke(medallion, BRASS, 2.2)
	Kit.Gloss(medallion)

	local previewMount = Kit.Frame({
		Name = "PreviewMount",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 49,
		Parent = medallion,
	})

	local pageNumBadge = Kit.Label({
		Name = "PageBadge",
		Text = "1 / 6",
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = CREAM,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 8),
		Size = UDim2.fromOffset(54, 20),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0,
		ZIndex = 50,
		Parent = medallion,
	})
	Kit.Corner(pageNumBadge, 6)
	Kit.Stroke(pageNumBadge, BRASS, 1.5)
	Kit.TextStroke(pageNumBadge, DARK, 1.1)

	-- Scrollable text column on the right of the illustration
	local textLeft = artSize + 24
	local textScroll = Instance.new("ScrollingFrame")
	textScroll.Name = "BodyScroll"
	textScroll.BackgroundTransparency = 1
	textScroll.BorderSizePixel = 0
	textScroll.Position = UDim2.fromOffset(textLeft, 10)
	textScroll.Size = UDim2.new(1, -(textLeft + 12), 1, -20)
	textScroll.CanvasSize = UDim2.new()
	textScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	textScroll.ScrollBarThickness = 4
	textScroll.ScrollBarImageColor3 = BRASS
	textScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	textScroll.ZIndex = 48
	textScroll.Parent = contentStage
	Kit.List(textScroll, Enum.FillDirection.Vertical, 7)
	Kit.Padding(textScroll, 2, 2)

	local chapterLabel = Kit.Label({
		Name = "Chapter",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = Theme.Gold,
		Size = UDim2.new(1, 0, 0, 16),
		LayoutOrder = 1,
		ZIndex = 49,
		Parent = textScroll,
	})

	local pageTitle = Kit.Label({
		Name = "PageTitle",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 19 else 23,
		TextColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.TextStroke(pageTitle, DARK, 1.6)

	local bodyLabel = Kit.Label({
		Name = "Body",
		Text = "",
		Font = Kit.FontBody,
		TextSize = if compact then 13 else 14,
		TextColor3 = BODY_INK,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 49,
		Parent = textScroll,
	})

	local tipBox = Kit.Frame({
		Name = "TipBox",
		BackgroundColor3 = Color3.fromRGB(28, 42, 62),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.Corner(tipBox, 7)
	local tipStroke = Kit.Stroke(tipBox, BRASS, 1.4)
	Kit.Padding(tipBox, 9, 6)

	local tipLabel = Kit.Label({
		Name = "TipText",
		Text = "",
		Font = Kit.Font,
		TextSize = if compact then 12 else 13,
		TextColor3 = CREAM,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 50,
		Parent = tipBox,
	})

	-- Optional "Go There" button below medallion (left column) or inside textScroll on compact
	local goButtonHeight = if compact then Kit.Compact.ButtonHeight else 36
	local goButton = Kit.Button({
		Name = "GoThereButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = if compact then UDim2.new(1, 0, 0, goButtonHeight) else UDim2.fromOffset(artSize, goButtonHeight),
		Position = if compact then UDim2.fromOffset(0, 0) else UDim2.fromOffset(12, artSize + 30),
		LayoutOrder = 5,
		Visible = false,
		ZIndex = 50,
		Parent = if compact then textScroll else contentStage,
	})
	Kit.Corner(goButton, 8)
	Kit.Gradient(goButton, Color3.fromRGB(82, 224, 114), Color3.fromRGB(24, 134, 62))
	Kit.Stroke(goButton, Color3.fromRGB(162, 246, 182), 1.8)
	Kit.Gloss(goButton)
	Kit.HoverScale(goButton, 1.04)

	local goLabel = Kit.Label({
		Name = "Caption",
		Text = "Go There",
		Font = Kit.FontHeavy,
		TextSize = if compact then 13 else 12,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 51,
		Parent = goButton,
	})
	Kit.TextStroke(goLabel, DARK, 1.3)

	-- Bottom navigation bar: Prev + Page Dots + Next
	local navBar = Kit.Frame({
		Name = "NavBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10),
		Size = UDim2.new(1, -28, 0, navHeight - 4),
		ZIndex = 48,
		Parent = root,
	})

	local navBtnH = if compact then Kit.Compact.ButtonHeight else 38
	local navBtnW = if compact then 96 else 112

	local prevBtn = Kit.Button({
		Name = "PrevButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(navBtnW, navBtnH),
		ZIndex = 49,
		Parent = navBar,
	})
	Kit.Corner(prevBtn, 8)
	Kit.Gradient(prevBtn, Color3.fromRGB(82, 102, 130), Color3.fromRGB(38, 48, 66))
	Kit.Stroke(prevBtn, Color3.fromRGB(132, 150, 174), 1.8)
	Kit.Gloss(prevBtn)
	Kit.HoverScale(prevBtn, 1.04)
	local prevLabel = Kit.Label({
		Text = "◀ PREV",
		Font = Kit.FontHeavy,
		TextSize = if compact then 13 else 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = prevBtn,
	})
	Kit.TextStroke(prevLabel, DARK, 1.3)

	local nextBtn = Kit.Button({
		Name = "NextButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(navBtnW, navBtnH),
		ZIndex = 49,
		Parent = navBar,
	})
	Kit.Corner(nextBtn, 8)
	local nextGrad = Kit.Gradient(nextBtn, Color3.fromRGB(246, 196, 78), Color3.fromRGB(178, 112, 24))
	Kit.Stroke(nextBtn, Color3.fromRGB(255, 232, 156), 1.8)
	Kit.Gloss(nextBtn)
	Kit.HoverScale(nextBtn, 1.04)
	local nextLabel = Kit.Label({
		Text = "NEXT ▶",
		Font = Kit.FontHeavy,
		TextSize = if compact then 13 else 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = nextBtn,
	})
	Kit.TextStroke(nextLabel, Color3.fromRGB(68, 36, 8), 1.4)

	local dotsHolder = Kit.Frame({
		Name = "PageDots",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(180, 28),
		ZIndex = 49,
		Parent = navBar,
	})
	local dotsLayout = Kit.List(dotsHolder, Enum.FillDirection.Horizontal, 7)
	dotsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	local dotButtons: { TextButton } = {}
	local dotStrokes: { UIStroke } = {}

	local function close()
		if not isOpen then
			return
		end
		isOpen = false
		overlay.Visible = false
		if activePreview then
			activePreview:Destroy()
			activePreview = nil
		end
	end

	local function renderPage(pageIdx: number)
		currentPage = math.clamp(pageIdx, 1, #PAGES)
		local spec = PAGES[currentPage]

		chapterLabel.Text = spec.tag
		chapterLabel.TextColor3 = spec.accent:Lerp(Color3.new(1, 1, 1), 0.25)
		pageTitle.Text = spec.title
		bodyLabel.Text = spec.body
		tipLabel.Text = spec.tip
		tipStroke.Color = spec.accent:Lerp(BRASS, 0.5)
		stageStroke.Color = spec.accent:Lerp(Color3.fromRGB(96, 114, 138), 0.55)
		medallionGrad.Color = ColorSequence.new(spec.accent:Lerp(Color3.fromRGB(40, 56, 78), 0.55), DARK)
		medallionStroke.Color = spec.accent:Lerp(BRASS, 0.4)
		pageNumBadge.Text = `{currentPage} / {#PAGES}`
		textScroll.CanvasPosition = Vector2.zero

		if activePreview then
			activePreview:Destroy()
			activePreview = nil
		end
		local viewport = ModelPreview.Create(spec.preview)
		viewport.Size = UDim2.fromScale(1, 1)
		viewport.Parent = previewMount
		ModelPreview.SetSpin(viewport, true)
		activePreview = viewport

		local hasTeleport = spec.teleportKind ~= nil
		goButton.Visible = hasTeleport
		if hasTeleport then
			goLabel.Text = spec.teleportLabel or "Go There"
		end

		prevBtn.Interactable = currentPage > 1
		prevBtn.BackgroundTransparency = if currentPage > 1 then 0 else 0.45
		prevLabel.TextTransparency = if currentPage > 1 then 0 else 0.45

		local isLast = currentPage >= #PAGES
		nextLabel.Text = if isLast then "DONE ✓" else "NEXT ▶"
		if isLast then
			nextGrad.Color = ColorSequence.new(Color3.fromRGB(82, 224, 114), Color3.fromRGB(24, 134, 62))
		else
			nextGrad.Color = ColorSequence.new(Color3.fromRGB(246, 196, 78), Color3.fromRGB(178, 112, 24))
		end

		for i, dot in dotButtons do
			local active = i == currentPage
			dot.Size = UDim2.fromOffset(if active then 22 else 11, 11)
			dot.BackgroundColor3 = if active then Theme.Gold else Color3.fromRGB(76, 92, 116)
			dotStrokes[i].Color = if active then Color3.fromRGB(255, 246, 186) else DARK
		end
	end

	for i = 1, #PAGES do
		local dot = Kit.Button({
			Name = "Dot" .. i,
			Text = "",
			BackgroundColor3 = Color3.fromRGB(76, 92, 116),
			Size = UDim2.fromOffset(11, 11),
			LayoutOrder = i,
			ZIndex = 50,
			Parent = dotsHolder,
		})
		Kit.Corner(dot, 6)
		local stroke = Kit.Stroke(dot, DARK, 1.4)
		table.insert(dotButtons, dot)
		table.insert(dotStrokes, stroke)
		dot.Activated:Connect(function()
			renderPage(i)
		end)
	end

	prevBtn.Activated:Connect(function()
		if currentPage > 1 then
			renderPage(currentPage - 1)
		end
	end)

	nextBtn.Activated:Connect(function()
		if currentPage < #PAGES then
			renderPage(currentPage + 1)
		else
			close()
		end
	end)

	goButton.Activated:Connect(function()
		local spec = PAGES[currentPage]
		local kind = spec.teleportKind
		if teleporting or not kind then
			return
		end
		teleporting = true
		task.spawn(function()
			local response = Net.Invoke("Teleport", kind)
			teleporting = false
			if response.ok then
				close()
				if onToast then
					onToast(`Arrived at {tostring(response.name)}.`, "good")
				end
			else
				if onToast then
					onToast(tostring(response.error or "Couldn't teleport right now."), "bad")
				end
			end
		end)
	end)

	closeBtn.Activated:Connect(close)
	backdropClick.Activated:Connect(close)

	local function open(page: number?)
		renderPage(page or currentPage)
		isOpen = true
		overlay.Visible = true
		if popTween then
			popTween:Cancel()
		end
		rootScale.Scale = 0.93
		local tween = TweenService:Create(rootScale, OPEN_TWEEN, { Scale = 1 })
		popTween = tween
		tween:Play()
	end

	return {
		Open = open,
		Close = close,
		IsOpen = function(): boolean
			return isOpen
		end,
	}
end

return GuideModal
