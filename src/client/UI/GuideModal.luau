--!strict
-- Multi-page nautical "ANGLER'S HANDBOOK — LEARN THE ROPES" interactive guide modal.
-- Features 6 illustrated cards with spinning 3D previews, clickable page dots,
-- Prev/Next navigation, and quick "Go There" teleport shortcuts.
--
-- Built on the shared pop-up shell (UI/Modal.luau): Abyss body with Brass trim, a Driftwood
-- sign header, Coral close top-right; this module adds a Deep reading well. Each chapter
-- keeps its own accent, taken from a token or a rarity colour. PREV / NEXT / Go There are
-- Lagoon (navigation); DONE on the last page is Kelp.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Net = require(Shared.Net)

local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)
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

local C = Kit.Color
local T = Kit.Tokens
local MODAL_ZINDEX = 45 -- same layer as before the shell (under Odds at 50)
local NAV_BUTTON_HEIGHT = 38 -- desktop PREV / NEXT; phones rise to the touch floor
local GO_BUTTON_HEIGHT = 46 -- desktop "Go There" (its caption may wrap to two lines)

-- Chapter accents: one token (or rarity colour) per chapter, matched to its subject.
local PAGES: { GuidePage } = {
	{
		tag = "CHAPTER I  •  WATERS",
		title = "Casting & Biomes",
		body = "The Basin has two fishing waters to start:\n• River & The Falls = Freshwater (Minnow, Koi, Axolotl, Jade River Dragon)\n• The Abyss = Saltwater (Clownfish, Goblin Shark, Angler, Leviathan)\nA third, the steaming Hot Springs (Thermal), opens later.\n\nWalk up to the shoreline and press [E] CAST (or tap CAST on mobile) to drop your line.",
		tip = "PRO TIP: Use the right-side Teleport bar anytime to zip straight between waters.",
		accent = C.Lagoon, -- water (was 68,192,248)
		preview = { kind = "Creature", id = "SpottedKoi", mutation = "Normal" },
		teleportKind = "Freshwater",
		teleportLabel = "Go to River",
	},
	{
		tag = "CHAPTER II  •  TACKLE",
		title = "Bait Biome Rules",
		body = "Every bait is tuned to a water type:\n• Freshwater Baits: Earthworm & Glowing Firefly only work in Freshwater.\n• Saltwater Baits: Krill Paste & Squid Ink Capsule only work in The Abyss.\n• Thermal Baits: Vent Shrimp & Mineral Geode only work in the Hot Springs.\n• Starlight Roe works in ANY water: Mythic ×4!\n\nYour equipped bait even dangles right on your rod tip as you fish.",
		tip = "PRO TIP: Check the Baits tab for the rotating 20% OFF Merchant Special!",
		accent = C.Brass, -- tackle box (was 246,174,72)
		preview = { kind = "Bait", id = "GlowingFirefly" },
		teleportKind = "Hub",
		teleportLabel = "Visit Bait Merchant",
	},
	{
		tag = "CHAPTER III  •  TECHNIQUE",
		title = "Reeling Mastery",
		body = "When a fish bites, the tension track appears near the bottom of your screen:\n• HOLD click, tap, or Space to push your green catch zone right.\n• RELEASE to let it drift back left.\n• Keep the fish marker inside the green zone until progress hits 100% — then watch your catch leap straight out of the water into your hands!",
		tip = "PRO TIP: Higher-rarity rods widen your green catch zone up to +55%!",
		accent = C.Kelp, -- the green catch zone (was 58,224,122)
		preview = { kind = "Creature", id = "AbyssalAngler", mutation = "Normal" },
		teleportKind = "Saltwater",
		teleportLabel = "Go to The Abyss",
	},
	{
		tag = "CHAPTER IV  •  TYCOON",
		title = "Pond Tycoon & Auras",
		body = "Slot your heaviest and rarest fish into My Pond to earn passive Gold every second — even while offline (25% rate for up to 2 hours!).\n\nTap ⚡ EQUIP BEST in Backpack or My Pond to automatically slot your highest-earning catches. Epic, Legendary, and Mythic fish also radiate powerful Pond Auras!",
		tip = "PRO TIP: Visit a neighbour's pond and feed it for a shared +15% Luck blessing!",
		accent = C.Sun, -- Gold income (was 255,208,68)
		preview = { kind = "Creature", id = "CrystalAxolotl", mutation = "Normal" },
		teleportKind = "MyPond",
		teleportLabel = "Go to My Pond",
	},
	{
		tag = "CHAPTER V  •  PHENOMENA",
		title = "Weather & Mutations",
		body = "Keep an eye on the sky and the top Weather Banner! Rare mutations multiply a creature's income dramatically:\n• Albino (1.5x) & Golden (2.5x) — anytime\n• Bioluminescent (4x) — Night, Squid Ink Capsule, or Abyssal Trident\n• Storm-Charged (6x) — Rain & Thunderstorms\n• Void-Touched (10x) — Starlight Roe or Chronos Sovereign Rod",
		tip = "PRO TIP: Storms double mutation odds AND boost Rare+ catch rates!",
		accent = Kit.RarityColor("Epic"), -- storm violet (was 186,114,255)
		preview = { kind = "Creature", id = "ThunderheadCatfish", mutation = "StormCharged" },
		teleportKind = nil,
		teleportLabel = nil,
	},
	{
		tag = "CHAPTER VI  •  MASTERY",
		title = "Rods, Fusion & Fish Index",
		body = "Spend Gold at the Rod Gacha Shrine to unlock stronger rods with higher Luck, Weight power, and wider catch bars (Epic+ guaranteed within 40 pulls).\n\nFuse shards directly in the Rods tab to ascend owned rods from ★1 up to ★5, and fill out every species in the Fish Index (seasonal ones return every other week) for permanent Luck bonuses and Gold milestones!",
		tip = "PRO TIP: Every rod star above ★1 adds +8% Luck and +4% Weight power!",
		-- The Mythic rod in the preview; was 255,110,126, too close to Coral (alerts only).
		accent = Kit.RarityColor("Mythic"),
		preview = { kind = "Rod", id = "ChronosSovereignRod" },
		teleportKind = "Hub",
		teleportLabel = "Go to Shrine",
	},
}

local GuideModal = {}

-- A centred caption over a role button (kept as a child label so existing names hold).
local function buttonCaption(button: TextButton, props: { [string]: any }): TextLabel
	local label = Kit.Label({
		Font = Kit.FontHeavy,
		TextSize = 16,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = button.ZIndex + 1,
		Parent = button,
	})
	for key, value in props do
		(label :: any)[key] = value
	end
	Kit.TextStroke(label, C.Ink, 1.4)
	return label
end

function GuideModal.Create(parentGui: ScreenGui, onToast: ((text: string, kind: string?) -> ())?): Handle
	local compact = Kit.IsCompact()
	local currentPage = 1
	local activePreview: ViewportFrame? = nil
	local teleporting = false

	-- The shared shell (UI/Modal) owns the scrim, sign, close button, Escape / ButtonB, focus,
	-- the panel-in pop and one-at-a-time. The body is a fixed layout: reading well + nav bar.
	local modal = Modal.Create(parentGui, {
		name = "Guide",
		title = "ANGLER'S HANDBOOK",
		tagline = "LEARN THE ROPES",
		titleAlign = "Center",
		size = {
			desktop = UDim2.fromScale(0.76, 0.74),
			compact = UDim2.fromScale(0.88, 0.84),
			max = Vector2.new(560, 446),
		},
		zIndex = MODAL_ZINDEX,
		body = "Frame",
	})
	local body = modal.Body

	-- Inner Deep reading well
	-- Nav buttons render at 44 pt or more on phones (Kit.Compact.TouchFloor, decision D6).
	local navBtnH = Modal.ActionHeight(NAV_BUTTON_HEIGHT)
	local navHeight = if compact then navBtnH + 10 else 48
	local contentStage = Kit.Frame({
		Name = "ContentStage",
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, -(navHeight + 12)),
		ZIndex = 47,
		Parent = body,
	})
	Kit.Corner(contentStage, T.Radius.M)
	Kit.Gradient(contentStage, C.Deep, C.Deep:Lerp(C.Ink, 0.45))
	local stageStroke = Kit.Stroke(contentStage, C.Ink, 2)

	-- Illustrated 3D medallion on left (desktop) or compact top-left
	local artSize = if compact then 82 else 118
	local medallion = Kit.Frame({
		Name = "Illustration",
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(artSize, artSize),
		ZIndex = 48,
		Parent = contentStage,
	})
	Kit.Corner(medallion, T.Radius.M)
	local medallionGrad = Kit.Gradient(medallion, C.Shoal, C.Ink)
	local medallionStroke = Kit.Stroke(medallion, C.Brass, 2.2)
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
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 10),
		Size = UDim2.fromOffset(60, 22),
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0,
		ZIndex = 50,
		Parent = medallion,
	})
	Kit.Corner(pageNumBadge, T.Radius.S)
	Kit.Stroke(pageNumBadge, C.Brass, T.Stroke.Hairline)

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
	textScroll.ScrollBarThickness = 6 -- visible enough to say "this scrolls" at Body size
	textScroll.ScrollBarImageColor3 = C.Brass
	textScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	textScroll.ZIndex = 48
	textScroll.Parent = contentStage
	Kit.List(textScroll, Enum.FillDirection.Vertical, 7)
	Kit.Padding(textScroll, 2, 2)

	local chapterLabel = Kit.Label({
		Name = "Chapter",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Brass,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 1,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.TextStroke(chapterLabel, C.Ink, 1.1)

	local pageTitle = Kit.Label({
		Name = "PageTitle",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 19 else 23,
		TextColor3 = C.Foam,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.TextStroke(pageTitle, C.Ink, 1.6)

	local bodyLabel = Kit.Label({
		Name = "Body",
		Text = "",
		Font = Kit.FontBody,
		-- Reading text: Body on desktop. Phones stay above the Caption floor (16 renders at
		-- ~11.5 px at the 0.72 compact scale) and the column scrolls instead of shrinking.
		TextSize = if compact then 16 else T.Text.Body,
		TextColor3 = C.Foam,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 49,
		Parent = textScroll,
	})

	local tipBox = Kit.Frame({
		Name = "TipBox",
		BackgroundColor3 = C.Shoal,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.Corner(tipBox, T.Radius.S)
	local tipStroke = Kit.Stroke(tipBox, C.Brass, T.Stroke.Hairline)
	Kit.Padding(tipBox, 9, 6)

	local tipLabel = Kit.Label({
		Name = "TipText",
		Text = "",
		Font = Kit.Font,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 50,
		Parent = tipBox,
	})

	-- Optional "Go There" button below medallion (left column) or inside textScroll on compact.
	-- Travel is navigation, so Lagoon. On desktop the caption may wrap to two lines.
	local goButtonHeight = Modal.ActionHeight(GO_BUTTON_HEIGHT)
	local goButton = Kit.RoleButton({
		Name = "GoThereButton",
		Text = "",
		Size = if compact then UDim2.new(1, 0, 0, goButtonHeight) else UDim2.fromOffset(artSize, goButtonHeight),
		Position = if compact then UDim2.fromOffset(0, 0) else UDim2.fromOffset(12, artSize + 30),
		LayoutOrder = 5,
		Visible = false,
		ZIndex = 50,
		Parent = if compact then textScroll else contentStage,
	}, "Lagoon", goButtonHeight)

	local goLabel = buttonCaption(goButton, {
		Name = "Caption",
		Text = "Go There",
		TextSize = if compact then 16 else T.Text.Caption,
		TextWrapped = not compact,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, 0),
	})

	-- Bottom navigation bar: Prev + Page Dots + Next
	local navBar = Kit.Frame({
		Name = "NavBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10),
		Size = UDim2.new(1, -28, 0, navHeight - 4),
		ZIndex = 48,
		Parent = body,
	})

	local navBtnW = if compact then 96 else 112

	local prevBtn = Kit.RoleButton({
		Name = "PrevButton",
		Text = "",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(navBtnW, navBtnH),
		ZIndex = 49,
		Parent = navBar,
	}, "Lagoon", navBtnH)
	local prevLabel = buttonCaption(prevBtn, { Text = "◀ PREV" })

	local nextBtn = Kit.RoleButton({
		Name = "NextButton",
		Text = "",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(navBtnW, navBtnH),
		ZIndex = 49,
		Parent = navBar,
	}, "Lagoon", navBtnH)
	local nextLabel = buttonCaption(nextBtn, { Text = "NEXT ▶" })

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

	local close = modal.Close

	-- However it closes (X, scrim, Escape, ButtonB, DONE, a bite, another pop-up opening),
	-- the spinning preview goes with it.
	modal.OnClose(function()
		if activePreview then
			activePreview:Destroy()
			activePreview = nil
		end
	end)

	local function renderPage(pageIdx: number)
		currentPage = math.clamp(pageIdx, 1, #PAGES)
		local spec = PAGES[currentPage]

		chapterLabel.Text = spec.tag
		chapterLabel.TextColor3 = spec.accent:Lerp(C.Foam, 0.25)
		pageTitle.Text = spec.title
		bodyLabel.Text = spec.body
		tipLabel.Text = spec.tip
		tipStroke.Color = spec.accent:Lerp(C.Brass, 0.5)
		stageStroke.Color = spec.accent:Lerp(C.Ink, 0.45)
		medallionGrad.Color = ColorSequence.new(spec.accent:Lerp(C.Deep, 0.55), C.Ink)
		medallionStroke.Color = spec.accent:Lerp(C.Brass, 0.4)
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

		-- First page: PREV greys out (Disabled) and stops taking taps.
		local canGoBack = currentPage > 1
		prevBtn.Interactable = canGoBack
		Kit.SetRole(prevBtn, if canGoBack then "Lagoon" else "Disabled")
		prevLabel.TextColor3 = if canGoBack then C.Foam else C.Mist

		-- Last page: NEXT becomes DONE, a Kelp "go" button that closes the handbook.
		local isLast = currentPage >= #PAGES
		nextLabel.Text = if isLast then "DONE ✓" else "NEXT ▶"
		Kit.SetRole(nextBtn, if isLast then "Kelp" else "Lagoon")

		for i, dot in dotButtons do
			local active = i == currentPage
			dot.Size = UDim2.fromOffset(if active then 22 else 11, 11)
			-- Navigation state is Lagoon (Brass is trim only and reads as Sun/Gold); the active
			-- dot is also wider, so colour is not the only cue.
			dot.BackgroundColor3 = if active then C.Lagoon else C.Shoal
			dotStrokes[i].Color = if active then C.Lagoon:Lerp(C.Foam, 0.6) else C.Ink
		end
	end

	for i = 1, #PAGES do
		local dot = Kit.Button({
			Name = "Dot" .. i,
			Text = "",
			BackgroundColor3 = C.Shoal,
			Size = UDim2.fromOffset(11, 11),
			LayoutOrder = i,
			ZIndex = 50,
			Parent = dotsHolder,
		})
		Kit.Corner(dot, 6)
		local stroke = Kit.Stroke(dot, C.Ink, 1.4)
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

	return {
		Open = function(page: number?)
			renderPage(page or currentPage)
			modal.Open()
		end,
		Close = close,
		IsOpen = modal.IsOpen,
	}
end

return GuideModal
