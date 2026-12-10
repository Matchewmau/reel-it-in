--!strict
-- Shared nautical management window: riveted iron frame, brass corner brackets,
-- carved wood sign header with ribbon tail wings & braided rope caps,
-- glossy close button, real caught-fish Backpack grid, and bevelled item cards.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Rarities = require(Shared.Config.Rarities)
local Mutations = require(Shared.Config.Mutations)
local MutationIndex = require(Shared.Config.MutationIndex)
local Seasons = require(Shared.Config.Seasons)

local Kit = require(script.Parent.Kit)
local ModelPreview = require(script.Parent.ModelPreview)
local PlacePreview = require(script.Parent.PlacePreview)
local ClientState = require(script.Parent.Parent.ClientState)

export type Action = {
	text: string,
	color: Color3?,
	disabled: boolean?,
	onClick: () -> (),
}
export type Pill = { text: string, color: Color3 }
export type Progress = { current: number, max: number, label: string?, color: Color3? }
export type SortMode = "Income" | "Sell" | "Weight" | "Rarity" | "Mutation"
export type FilterMode = "All" | "Mutated" | "Freshwater" | "Saltwater" | "Thermal" | "EpicPlus"
export type BackpackHandlers = {
	onSortChanged: (SortMode) -> (),
	onFilterChanged: (FilterMode) -> (),
	onSearchChanged: ((string) -> ())?,
	onBulkSell: (() -> ())?,
	onEquipBest: () -> (),
}
export type BackpackSummary = {
	shownCount: number,
	totalCount: number,
	capacity: number,
	lockedCount: number,
	unlockedCount: number,
	unlockedValueText: string,
	summaryText: string,
}
export type Row = {
	title: string,
	subtitle: string?,
	color: Color3?,
	buttons: { Action }?,
	preview: ModelPreview.Spec?,
	landmark: string?,
	quality: string?,
	pills: { Pill }?,
	progress: Progress?,
	silhouette: boolean?,
	spinPreview: boolean?,
	highlight: string?,
	uid: string?,
	tag: string?,
	badge: string?,
	countBadge: string?,
	countBadgeColor: Color3?,
	locked: boolean?,
	contextNote: string?,
	contextColor: Color3?,
}
type Card = { frame: Frame, row: Row, subtitleLabel: TextLabel? }
type FishSlot = {
	button: TextButton,
	gradient: UIGradient,
	stroke: UIStroke,
	tagLabel: TextLabel,
	badgeLabel: TextLabel,
	lockBadge: TextLabel,
	preview: ViewportFrame?,
	previewKey: string,
	row: Row,
}
type PillButtonRef = {
	id: string,
	button: TextButton,
	gradient: UIGradient,
	stroke: UIStroke,
	label: TextLabel,
}
export type View = {
	root: Frame,
	scale: UIScale,
	popTween: Tween?,
	title: TextLabel,
	equipBestButton: TextButton,
	tabPills: { PillButtonRef },
	onTabSelect: ((string) -> ())?,
	list: ScrollingFrame,
	backpackView: Frame,
	featuredCard: Frame,
	featuredRow: Row?,
	backpackGrid: ScrollingFrame,
	gridLayout: UIGridLayout,
	searchBox: TextBox,
	searchClearButton: TextButton,
	capacityPillLabel: TextLabel,
	capacityPillFill: Frame,
	summaryLabel: TextLabel,
	bulkSellButton: TextButton,
	bulkSellGradient: UIGradient,
	bulkSellStroke: UIStroke,
	bulkSellLabel: TextLabel,
	bulkConfirming: boolean,
	bulkConfirmToken: number,
	bulkCount: number,
	bulkValueText: string,
	sortCycleLabel: TextLabel,
	sortPills: { PillButtonRef },
	filterPills: { PillButtonRef },
	sortMode: SortMode,
	filterMode: FilterMode,
	searchQuery: string,
	totalBackpackCount: number,
	backpackHandlers: BackpackHandlers?,
	selectedUid: string?,
	fishSlots: { FishSlot },
	emptySlots: { Frame },
	backpackSignature: string,
	currentRows: { Row },
	currentCap: number,
	footer: TextLabel,
	count: TextLabel,
	tab: string,
	cards: { Card },
	-- Phase 2.1 Mutation Index section (Index tab only)
	indexSection: Frame?,
	indexSignature: string,
	indexSelected: string?,
}

local ManagementPanel = {}
local theme = Kit.Theme
local brass = theme.Brass
local woodDark = Color3.fromRGB(64, 38, 22)
local metal = Color3.fromRGB(92, 108, 128)
local cream = Color3.fromRGB(255, 240, 194)
local subtitleColor = Color3.fromRGB(220, 230, 242) -- #DCE6F2
local slotTagColor = Color3.fromRGB(232, 240, 250) -- #E8F0FA
local goldStrokeColor = Color3.fromRGB(78, 42, 8)
local emptyWellBg = Color3.fromRGB(14, 22, 36) -- #0E1624
local emptyWellStroke = Color3.fromRGB(42, 59, 82) -- #2A3B52
local skyBadgeBg = Color3.fromRGB(36, 134, 232)
local dark = theme.PanelDark
local navy = theme.Panel

local POP_IN_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local QUICK_TABS: { { id: string, label: string } } = {
	{ id = "Backpack", label = "Backpack" },
	{ id = "Rods", label = "Rods" },
	{ id = "Baits", label = "Baits" },
	{ id = "Pond", label = "Pond" },
	{ id = "Index", label = "Index" },
	{ id = "Shop", label = "Shop" },
	{ id = "Tide", label = "Tide" }, -- Phase 3.1 Tide Reset (UI/TidePage)
}

local SORT_OPTIONS: { { id: SortMode, label: string } } = {
	{ id = "Income", label = "Best $/s" },
	{ id = "Sell", label = "Sell Price" },
	{ id = "Weight", label = "Weight" },
	{ id = "Rarity", label = "Rarity" },
	{ id = "Mutation", label = "Mutation" },
}

local FILTER_OPTIONS: { { id: FilterMode, label: string } } = {
	{ id = "All", label = "All" },
	{ id = "Mutated", label = "Mutated" },
	{ id = "Freshwater", label = "Freshwater" },
	{ id = "Saltwater", label = "Saltwater" },
	{ id = "Thermal", label = "Thermal" },
	{ id = "EpicPlus", label = "Epic+" },
}

local function sortLabelFor(mode: SortMode): string
	for _, opt in SORT_OPTIONS do
		if opt.id == mode then
			return opt.label
		end
	end
	return "Best $/s"
end

local function styleControlPill(ref: PillButtonRef, active: boolean)
	if active then
		ref.gradient.Color = ColorSequence.new(Color3.fromRGB(246, 196, 78), Color3.fromRGB(178, 112, 24))
		ref.stroke.Color = Color3.fromRGB(255, 240, 176)
		ref.label.TextColor3 = Color3.new(1, 1, 1)
	else
		ref.gradient.Color = ColorSequence.new(Color3.fromRGB(48, 62, 84), Color3.fromRGB(24, 34, 50))
		ref.stroke.Color = Color3.fromRGB(78, 96, 120)
		ref.label.TextColor3 = subtitleColor
	end
end

local function edgePanel(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	top: Color3,
	bottom: Color3,
	rim: Color3,
	thickness: number?
): Frame
	local frame = Kit.Frame({
		Name = name,
		Position = position,
		Size = size,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = parent,
	})
	Kit.Corner(frame, 8)
	Kit.Gradient(frame, top, bottom)
	Kit.Stroke(frame, rim, thickness or 2)
	return frame
end

local function specKey(spec: ModelPreview.Spec?): string
	if not spec then
		return ""
	end
	return `{spec.kind}:{spec.id}:{spec.mutation or "Normal"}`
end

local function refreshBulkSellVisual(view: View)
	if view.bulkCount <= 0 then
		view.bulkConfirming = false
		view.bulkSellButton.Interactable = false
		view.bulkSellButton.AutoButtonColor = false
		view.bulkSellGradient.Color = ColorSequence.new(Color3.fromRGB(54, 62, 74), Color3.fromRGB(32, 38, 48))
		view.bulkSellStroke.Color = Color3.fromRGB(72, 82, 96)
		view.bulkSellLabel.TextColor3 = Color3.fromRGB(154, 164, 178)
		view.bulkSellLabel.Text = "Sell Unlocked (0)"
	elseif view.bulkConfirming then
		view.bulkSellButton.Interactable = true
		view.bulkSellButton.AutoButtonColor = true
		view.bulkSellGradient.Color = ColorSequence.new(Color3.fromRGB(238, 92, 54), Color3.fromRGB(168, 38, 28))
		view.bulkSellStroke.Color = Color3.fromRGB(255, 224, 152)
		view.bulkSellLabel.TextColor3 = Color3.new(1, 1, 1)
		view.bulkSellLabel.Text = `Confirm Sell {view.bulkCount} ({view.bulkValueText})?`
	else
		view.bulkSellButton.Interactable = true
		view.bulkSellButton.AutoButtonColor = true
		view.bulkSellGradient.Color = ColorSequence.new(Color3.fromRGB(224, 152, 46), Color3.fromRGB(154, 86, 20))
		view.bulkSellStroke.Color = brass
		view.bulkSellLabel.TextColor3 = Color3.new(1, 1, 1)
		view.bulkSellLabel.Text = `Sell Unlocked ({view.bulkCount} · {view.bulkValueText})`
	end
end

local function cancelBulkConfirm(view: View)
	if view.bulkConfirming then
		view.bulkConfirming = false
		view.bulkConfirmToken += 1
		refreshBulkSellVisual(view)
	end
end

function ManagementPanel.Create(gui: ScreenGui, close: () -> ()): View
	local compact = Kit.IsCompact()
	local featuredHeight = if compact then 100 else 116
	local controlsHeight = if compact then 84 else 108

	local root = Kit.Frame({
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.495),
		Size = if compact then UDim2.new(0.92, -8, 0.84, -4) else UDim2.new(0.82, -8, 0.70, -4),
		BackgroundColor3 = Color3.fromRGB(36, 44, 56),
		Visible = false,
		Active = true,
		ZIndex = 3,
		Parent = gui,
	})
	local limits = Instance.new("UISizeConstraint")
	limits.MaxSize = Vector2.new(664, 520)
	limits.Parent = root
	local rootScale = Instance.new("UIScale")
	rootScale.Scale = 1
	rootScale.Parent = root
	Kit.Corner(root, 11)
	Kit.Gradient(root, Color3.fromRGB(56, 68, 86), Color3.fromRGB(26, 33, 44))
	Kit.Trim(root, brass)

	edgePanel(
		root,
		"Inset",
		UDim2.fromOffset(11, 28),
		UDim2.new(1, -22, 1, -40),
		Color3.fromRGB(22, 33, 50),
		dark,
		metal,
		2
	)

	-- Wooden beam header rail (ZIndex 5 keeps the banner above scrolling cards)
	local rail = edgePanel(
		root,
		"HeaderRail",
		UDim2.fromOffset(10, 2),
		UDim2.new(1, -20, 0, 34),
		Color3.fromRGB(134, 86, 44),
		woodDark,
		Color3.fromRGB(48, 28, 16),
		2
	)
	rail.ZIndex = 5

	-- Angled/stepped wooden ribbon tail wings tucked behind CarvedSign (sibling ZIndex 4 < sign ZIndex 6)
	for _, isLeft in { true, false } do
		local sideSign = if isLeft then -1 else 1
		local wing = edgePanel(
			rail,
			if isLeft then "LeftRibbonWing" else "RightRibbonWing",
			UDim2.new(if isLeft then 0.26 else 0.74, sideSign * 22, 0.58, 0),
			UDim2.fromOffset(36, 32),
			Color3.fromRGB(162, 108, 52),
			Color3.fromRGB(88, 50, 24),
			brass:Lerp(woodDark, 0.35),
			2
		)
		wing.AnchorPoint = Vector2.new(if isLeft then 0 else 1, 0.5)
		wing.Rotation = sideSign * 6
		wing.Active = false
		wing.ZIndex = 4

		-- Outer stepped swallowtail tip extending past the main ribbon wing
		local tailTip = edgePanel(
			wing,
			"RibbonStep",
			UDim2.new(if isLeft then 0 else 1, sideSign * 8, 0.58, 0),
			UDim2.fromOffset(18, 22),
			Color3.fromRGB(136, 86, 40),
			Color3.fromRGB(68, 38, 18),
			Color3.fromRGB(52, 28, 14),
			1.5
		)
		tailTip.AnchorPoint = Vector2.new(if isLeft then 0 else 1, 0.5)
		tailTip.Active = false
		tailTip.ZIndex = 4

		-- Subtle wood grain line + fold shadow where the wing tucks beneath CarvedSign
		Kit.Frame({
			Name = "WingGrain",
			BackgroundColor3 = Color3.fromRGB(232, 182, 102),
			BackgroundTransparency = 0.76,
			Position = UDim2.fromOffset(5, 9),
			Size = UDim2.new(1, -10, 0, 2),
			Active = false,
			ZIndex = 5,
			Parent = wing,
		})
		Kit.Frame({
			Name = "FoldShadow",
			BackgroundColor3 = Color3.fromRGB(28, 14, 6),
			BackgroundTransparency = 0.45,
			AnchorPoint = Vector2.new(if isLeft then 1 else 0, 0),
			Position = UDim2.fromScale(if isLeft then 1 else 0, 0),
			Size = UDim2.new(0, 10, 1, 0),
			Active = false,
			ZIndex = 5,
			Parent = wing,
		})
	end

	-- Carved wooden sign plaque with wood-grain strips and braided gold/brass rope-post caps
	local sign = edgePanel(
		rail,
		"CarvedSign",
		UDim2.fromScale(0.5, 0.44),
		UDim2.new(0.48, 0, 0, 48),
		Color3.fromRGB(204, 148, 70),
		Color3.fromRGB(114, 68, 32),
		brass,
		3
	)
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.ZIndex = 6
	Kit.Gloss(sign)

	-- Subtle horizontal carved-plank wood grain highlights and grooves
	local grainStrips = {
		{
			name = "GrainHighlightTop",
			pos = UDim2.fromOffset(14, 11),
			size = UDim2.new(1, -28, 0, 2),
			col = Color3.fromRGB(248, 206, 128),
			trans = 0.76,
		},
		{
			name = "GrainGrooveMid",
			pos = UDim2.fromOffset(20, 25),
			size = UDim2.new(0.66, -20, 0, 2),
			col = Color3.fromRGB(68, 36, 14),
			trans = 0.74,
		},
		{
			name = "GrainHighlightLow",
			pos = UDim2.new(0.34, 0, 0, 35),
			size = UDim2.new(0.60, -14, 0, 1),
			col = Color3.fromRGB(236, 186, 104),
			trans = 0.80,
		},
		{
			name = "GrainShadowBottom",
			pos = UDim2.new(0, 14, 1, -9),
			size = UDim2.new(1, -28, 0, 2),
			col = Color3.fromRGB(58, 30, 12),
			trans = 0.68,
		},
	}
	for _, spec in grainStrips do
		local strip = Kit.Frame({
			Name = spec.name,
			BackgroundColor3 = spec.col,
			BackgroundTransparency = spec.trans,
			Position = spec.pos,
			Size = spec.size,
			Active = false,
			ZIndex = 6,
			Parent = sign,
		})
		Kit.Corner(strip, 1)
	end

	local ropeInner = Kit.Frame({
		Name = "InnerBorder",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 1, -8),
		Active = false,
		ZIndex = 7,
		Parent = sign,
	})
	Kit.Corner(ropeInner, 5)
	Kit.Stroke(ropeInner, Color3.fromRGB(82, 48, 22), 1.5)

	-- Braided gold/brass rope-post caps wrapping the left and right ends of CarvedSign
	for _, isLeft in { true, false } do
		local post = Kit.Frame({
			Name = if isLeft then "LeftRopePost" else "RightRopePost",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(if isLeft then 0 else 1, if isLeft then 4 else -4, 0.5, 0),
			Size = UDim2.new(0, 10, 1, 6),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Active = false,
			ZIndex = 8,
			Parent = sign,
		})
		Kit.Corner(post, 4)
		Kit.Gradient(post, Color3.fromRGB(255, 220, 114), Color3.fromRGB(152, 96, 28))
		Kit.Stroke(post, Color3.fromRGB(54, 30, 12), 1.5)

		for _, isTop in { true, false } do
			local knot = Kit.Frame({
				Name = if isTop then "TopRopeKnot" else "BottomRopeKnot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, if isTop then 0.04 else 0.96),
				Size = UDim2.fromOffset(13, 6),
				BackgroundColor3 = Color3.new(1, 1, 1),
				Active = false,
				ZIndex = 9,
				Parent = post,
			})
			Kit.Corner(knot, 3)
			Kit.Gradient(knot, Color3.fromRGB(255, 232, 138), Color3.fromRGB(168, 106, 32))
			Kit.Stroke(knot, Color3.fromRGB(54, 30, 12), 1)
		end

		for twistIndex = 1, 4 do
			local strand = Kit.Frame({
				Name = "RopeStrand" .. twistIndex,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.14 + (twistIndex - 1) * 0.24),
				Size = UDim2.fromOffset(11, 5),
				Rotation = if isLeft then -22 else 22,
				BackgroundColor3 = Color3.new(1, 1, 1),
				Active = false,
				ZIndex = 9,
				Parent = post,
			})
			Kit.Corner(strand, 3)
			Kit.Gradient(strand, Color3.fromRGB(255, 236, 150), Color3.fromRGB(178, 116, 36))
			Kit.Stroke(strand, Color3.fromRGB(72, 40, 14), 1)
		end
	end

	local title = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 23 else 26,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = cream,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		ZIndex = 9,
		Parent = sign,
	})
	Kit.TextStroke(title, Color3.fromRGB(48, 26, 12), 2.2)

	-- Glowing EQUIP BEST action button in the Backpack header rail
	local equipBestButton = Kit.Button({
		Name = "EquipBestButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, -1),
		Size = UDim2.fromOffset(if compact then 104 else 118, if compact then 34 else 32),
		Visible = false,
		ZIndex = 9,
		Parent = rail,
	})
	Kit.Corner(equipBestButton, 8)
	Kit.Gradient(equipBestButton, Color3.fromRGB(255, 214, 78), Color3.fromRGB(186, 114, 22))
	Kit.Stroke(equipBestButton, Color3.fromRGB(255, 244, 178), 2)
	Kit.Gloss(equipBestButton)
	Kit.HoverScale(equipBestButton, 1.05)
	local equipBestLbl = Kit.Label({
		Text = "★ EQUIP BEST",
		Font = Kit.FontHeavy,
		TextSize = if compact then 11 else 12,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = equipBestButton,
	})
	Kit.TextStroke(equipBestLbl, goldStrokeColor, 1.5)

	local count = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = 13,
		TextColor3 = cream,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -48, 0.5, 0),
		Size = UDim2.fromOffset(50, 25),
		BackgroundTransparency = 0,
		BackgroundColor3 = dark,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 8,
		Parent = rail,
	})
	Kit.Corner(count, 6)
	Kit.Stroke(count, brass, 1.5)
	Kit.TextStroke(count, dark, 1.2)

	local dismiss = Kit.Button({
		Name = "Close",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 4, 0.5, -2),
		Size = UDim2.fromOffset(40, 40),
		ZIndex = 9,
		Parent = rail,
	})
	Kit.Corner(dismiss, 9)
	Kit.Gradient(dismiss, Color3.fromRGB(238, 74, 64), Color3.fromRGB(152, 28, 24))
	Kit.Stroke(dismiss, brass, 2.5)
	Kit.Gloss(dismiss)
	Kit.HoverScale(dismiss, 1.08)
	local dismissLabel = Kit.Label({
		Text = "X",
		Font = Kit.FontHeavy,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = dismiss,
	})
	Kit.TextStroke(dismissLabel, Color3.fromRGB(72, 12, 12), 1.8)
	dismiss.Activated:Connect(close)

	-- Quick Tab Switcher Strip right below the carved wood banner
	local tabBar = Kit.Frame({
		Name = "QuickTabBar",
		BackgroundColor3 = Color3.fromRGB(14, 22, 34),
		BackgroundTransparency = 0.12,
		Position = UDim2.fromOffset(20, 56),
		Size = UDim2.new(1, -40, 0, 30),
		ZIndex = 5,
		Parent = root,
	})
	Kit.Corner(tabBar, 7)
	Kit.Stroke(tabBar, Color3.fromRGB(62, 78, 102), 1.4)
	Kit.Padding(tabBar, 4, 3)
	local tabBarLayout = Kit.List(tabBar, Enum.FillDirection.Horizontal, 5)
	tabBarLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(20, 94)
	list.Size = UDim2.new(1, -40, 1, -146)
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 5
	list.ScrollBarImageColor3 = brass
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ZIndex = 4
	list.Parent = root
	Kit.List(list, Enum.FillDirection.Vertical, 10)
	Kit.Padding(list, 10, 10)

	-- Dedicated Backpack container: Featured Inspector Card on top + Search/Sort/Filter + Caught-Fish Grid below
	local backpackView = Kit.Frame({
		Name = "BackpackView",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 92),
		Size = UDim2.new(1, -40, 1, -144),
		Visible = false,
		ZIndex = 4,
		Parent = root,
	})

	local featuredCard = Kit.Frame({
		Name = "FeaturedCard",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, featuredHeight),
		ZIndex = 4,
		Parent = backpackView,
	})
	Kit.Corner(featuredCard, 8)

	-- Search, Capacity/Summary, Bulk Sell, Sort & Filter Bar directly above the Backpack grid
	local controlsBar = Kit.Frame({
		Name = "SortFilterBar",
		BackgroundColor3 = Color3.fromRGB(16, 24, 38),
		BackgroundTransparency = 0.12,
		Position = UDim2.fromOffset(0, featuredHeight + 6),
		Size = UDim2.new(1, 0, 0, controlsHeight),
		ZIndex = 4,
		Parent = backpackView,
	})
	Kit.Corner(controlsBar, 7)
	Kit.Stroke(controlsBar, Color3.fromRGB(58, 74, 98), 1.4)

	-- Row 1: Live Search Input (left) + 2-Click Confirmed Bulk Sell Button (right)
	local bulkButtonWidth = if compact then 166 else 208
	local searchRow = Kit.Frame({
		Name = "SearchRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, 26),
		ZIndex = 5,
		Parent = controlsBar,
	})

	local searchWell = Kit.Frame({
		Name = "SearchWell",
		BackgroundColor3 = Color3.fromRGB(10, 16, 28),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -(bulkButtonWidth + 6), 1, 0),
		ZIndex = 5,
		Parent = searchRow,
	})
	Kit.Corner(searchWell, 6)
	Kit.Stroke(searchWell, Color3.fromRGB(68, 86, 112), 1.3)

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchInput"
	searchBox.BackgroundTransparency = 1
	searchBox.BorderSizePixel = 0
	searchBox.ClearTextOnFocus = false
	searchBox.Font = Kit.FontBody
	searchBox.Text = ""
	searchBox.PlaceholderText = "Search fish or mutation..."
	searchBox.PlaceholderColor3 = Color3.fromRGB(132, 148, 170)
	searchBox.TextColor3 = theme.Text
	searchBox.TextSize = 12
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.TextTruncate = Enum.TextTruncate.AtEnd
	searchBox.Position = UDim2.fromOffset(8, 0)
	searchBox.Size = UDim2.new(1, -30, 1, 0)
	searchBox.ZIndex = 6
	searchBox.Parent = searchWell

	local searchClearButton = Kit.Button({
		Name = "ClearSearch",
		Text = "×",
		Font = Kit.FontHeavy,
		TextSize = 15,
		TextColor3 = subtitleColor,
		BackgroundColor3 = Color3.fromRGB(40, 52, 72),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -3, 0.5, 0),
		Size = UDim2.fromOffset(20, 20),
		Visible = false,
		ZIndex = 7,
		Parent = searchWell,
	})
	Kit.Corner(searchClearButton, 5)

	local bulkSellButton = Kit.Button({
		Name = "BulkSellButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(bulkButtonWidth, 26),
		ZIndex = 5,
		Parent = searchRow,
	})
	Kit.Corner(bulkSellButton, 6)
	local bulkSellGradient = Kit.Gradient(bulkSellButton, Color3.fromRGB(54, 62, 74), Color3.fromRGB(32, 38, 48))
	local bulkSellStroke = Kit.Stroke(bulkSellButton, Color3.fromRGB(72, 82, 96), 1.4)
	Kit.HoverScale(bulkSellButton, 1.03)
	local bulkSellLabel = Kit.Label({
		Name = "Label",
		Text = "Sell Unlocked (0)",
		Font = Kit.FontHeavy,
		TextSize = if compact then 10 else 11,
		TextColor3 = Color3.fromRGB(154, 164, 178),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -12, 1, 0),
		ZIndex = 6,
		Parent = bulkSellButton,
	})
	Kit.TextStroke(bulkSellLabel, dark, 1.1)

	-- Row 2: Capacity Progress Pill + Contextual Summary Strip (+ compact sort cycle button on phones)
	local summaryRow = Kit.Frame({
		Name = "SummaryRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, if compact then 33 else 34),
		Size = UDim2.new(1, -12, 0, if compact then 22 else 20),
		ZIndex = 5,
		Parent = controlsBar,
	})

	local capPill = Kit.Frame({
		Name = "CapacityPill",
		BackgroundColor3 = Color3.fromRGB(12, 18, 30),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(58, 18),
		ClipsDescendants = true,
		ZIndex = 5,
		Parent = summaryRow,
	})
	Kit.Corner(capPill, 5)
	Kit.Stroke(capPill, Color3.fromRGB(72, 90, 114), 1.2)

	local capacityPillFill = Kit.Frame({
		Name = "Fill",
		BackgroundColor3 = Color3.fromRGB(48, 96, 152),
		Size = UDim2.fromScale(0, 1),
		Visible = false,
		ZIndex = 5,
		Parent = capPill,
	})
	Kit.Corner(capacityPillFill, 4)

	local capacityPillLabel = Kit.Label({
		Name = "Text",
		Text = "0/30",
		Font = Kit.FontHeavy,
		TextSize = 10,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = capPill,
	})
	Kit.TextStroke(capacityPillLabel, dark, 1.1)

	local compactSortWidth = if compact then 104 else 0
	local summaryLabel = Kit.Label({
		Name = "SummaryLabel",
		Text = "0 fish · 0 Locked · 0g",
		Font = Kit.FontBody,
		TextSize = 11,
		TextColor3 = subtitleColor,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(66, 0),
		Size = UDim2.new(1, -(66 + if compact then compactSortWidth + 6 else 0), 1, 0),
		ZIndex = 5,
		Parent = summaryRow,
	})

	-- Row 3 (desktop): Sort cycle button + quick sort pills (on compact, SortCycleButton sits on right of Row 2)
	local sortRow = Kit.Frame({
		Name = "SortRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 58),
		Size = UDim2.new(1, -12, 0, 22),
		Visible = not compact,
		ZIndex = 5,
		Parent = controlsBar,
	})

	local sortCycleBtn = Kit.Button({
		Name = "SortCycleButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = if compact then Vector2.new(1, 0.5) else Vector2.new(0, 0),
		Position = if compact then UDim2.fromScale(1, 0.5) else UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(if compact then compactSortWidth else 112, 22),
		ZIndex = 5,
		Parent = if compact then summaryRow else sortRow,
	})
	Kit.Corner(sortCycleBtn, 6)
	Kit.Gradient(sortCycleBtn, Color3.fromRGB(72, 98, 134), Color3.fromRGB(32, 46, 68))
	Kit.Stroke(sortCycleBtn, brass, 1.4)
	Kit.Gloss(sortCycleBtn)
	Kit.HoverScale(sortCycleBtn, 1.03)
	local sortCycleLabel = Kit.Label({
		Text = "SORT: Best $/s",
		Font = Kit.FontHeavy,
		TextSize = 10,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = sortCycleBtn,
	})
	Kit.TextStroke(sortCycleLabel, dark, 1.1)

	local sortScroll = Instance.new("ScrollingFrame")
	sortScroll.Name = "SortPills"
	sortScroll.BackgroundTransparency = 1
	sortScroll.BorderSizePixel = 0
	sortScroll.Position = UDim2.fromOffset(118, 0)
	sortScroll.Size = UDim2.new(1, -118, 1, 0)
	sortScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sortScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	sortScroll.ScrollBarThickness = 0
	sortScroll.ScrollingDirection = Enum.ScrollingDirection.X
	sortScroll.ZIndex = 5
	sortScroll.Parent = sortRow
	local sortLayout = Kit.List(sortScroll, Enum.FillDirection.Horizontal, 4)
	sortLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	-- Row 4 (or Row 3 on compact): Filter pills
	local filterRow = Kit.Frame({
		Name = "FilterRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, if compact then 58 else 83),
		Size = UDim2.new(1, -12, 0, 22),
		ZIndex = 5,
		Parent = controlsBar,
	})

	local filterTag = Kit.Label({
		Text = "FILTER",
		Font = Kit.FontHeavy,
		TextSize = 10,
		TextColor3 = Color3.fromRGB(154, 174, 200),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.fromOffset(42, 22),
		ZIndex = 5,
		Parent = filterRow,
	})
	Kit.TextStroke(filterTag, dark, 1)

	local filterScroll = Instance.new("ScrollingFrame")
	filterScroll.Name = "FilterPills"
	filterScroll.BackgroundTransparency = 1
	filterScroll.BorderSizePixel = 0
	filterScroll.Position = UDim2.fromOffset(44, 0)
	filterScroll.Size = UDim2.new(1, -44, 1, 0)
	filterScroll.CanvasSize = UDim2.fromOffset(0, 0)
	filterScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterScroll.ScrollBarThickness = 0
	filterScroll.ScrollingDirection = Enum.ScrollingDirection.X
	filterScroll.ZIndex = 5
	filterScroll.Parent = filterRow
	local filterLayout = Kit.List(filterScroll, Enum.FillDirection.Horizontal, 4)
	filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	local backpackGrid = Instance.new("ScrollingFrame")
	backpackGrid.Name = "BackpackGrid"
	backpackGrid.BackgroundTransparency = 1
	backpackGrid.BorderSizePixel = 0
	backpackGrid.Position = UDim2.fromOffset(0, featuredHeight + controlsHeight + 12)
	backpackGrid.Size = UDim2.new(1, 0, 1, -(featuredHeight + controlsHeight + 12))
	backpackGrid.CanvasSize = UDim2.fromOffset(0, 0)
	backpackGrid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	backpackGrid.ScrollBarThickness = 5
	backpackGrid.ScrollBarImageColor3 = brass
	backpackGrid.ScrollingDirection = Enum.ScrollingDirection.Y
	backpackGrid.ZIndex = 4
	backpackGrid.Parent = backpackView
	Kit.Padding(backpackGrid, 3, 3)

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = if compact then UDim2.new(1 / 5, -6, 0, 68) else UDim2.new(1 / 6, -6, 0, 74)
	gridLayout.CellPadding = UDim2.fromOffset(6, 6)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = backpackGrid

	local footerBar = Kit.Frame({
		Name = "FooterBar",
		BackgroundColor3 = dark,
		BackgroundTransparency = 0.35,
		Position = UDim2.new(0, 16, 1, -40),
		Size = UDim2.new(1, -32, 0, 26),
		ZIndex = 4,
		Parent = root,
	})
	Kit.Corner(footerBar, 5)
	Kit.Stroke(footerBar, Color3.fromRGB(52, 66, 84), 1)
	local footer = Kit.Label({
		Text = "",
		Font = Kit.FontBody,
		TextSize = 13,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, 0),
		ZIndex = 5,
		Parent = footerBar,
	})

	local tabPills: { PillButtonRef } = {}
	local sortPills: { PillButtonRef } = {}
	local filterPills: { PillButtonRef } = {}

	local view: View = {
		root = root,
		scale = rootScale,
		popTween = nil,
		title = title,
		equipBestButton = equipBestButton,
		tabPills = tabPills,
		onTabSelect = nil,
		list = list,
		backpackView = backpackView,
		featuredCard = featuredCard,
		featuredRow = nil,
		backpackGrid = backpackGrid,
		gridLayout = gridLayout,
		searchBox = searchBox,
		searchClearButton = searchClearButton,
		capacityPillLabel = capacityPillLabel,
		capacityPillFill = capacityPillFill,
		summaryLabel = summaryLabel,
		bulkSellButton = bulkSellButton,
		bulkSellGradient = bulkSellGradient,
		bulkSellStroke = bulkSellStroke,
		bulkSellLabel = bulkSellLabel,
		bulkConfirming = false,
		bulkConfirmToken = 0,
		bulkCount = 0,
		bulkValueText = "0g",
		sortCycleLabel = sortCycleLabel,
		sortPills = sortPills,
		filterPills = filterPills,
		sortMode = "Income",
		filterMode = "All",
		searchQuery = "",
		totalBackpackCount = 0,
		backpackHandlers = nil,
		selectedUid = nil,
		fishSlots = {},
		emptySlots = {},
		backpackSignature = "",
		currentRows = {},
		currentCap = 30,
		footer = footer,
		count = count,
		tab = "",
		cards = {},
		indexSection = nil,
		indexSignature = "",
		indexSelected = nil,
	}

	-- Populate Quick Tab Switcher pills
	for index, tabInfo in QUICK_TABS do
		local tabId = tabInfo.id
		local btn = Kit.Button({
			Name = "TabPill_" .. tabId,
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1 / #QUICK_TABS, -5 * (#QUICK_TABS - 1) / #QUICK_TABS, 1, 0),
			LayoutOrder = index,
			ZIndex = 6,
			Parent = tabBar,
		})
		Kit.Corner(btn, 6)
		local grad = Kit.Gradient(btn, Color3.fromRGB(48, 62, 84), Color3.fromRGB(24, 34, 50))
		local stroke = Kit.Stroke(btn, Color3.fromRGB(78, 96, 120), 1.3)
		local lbl = Kit.Label({
			Text = tabInfo.label,
			Font = Kit.FontHeavy,
			TextSize = if compact then 11 else 12,
			TextColor3 = subtitleColor,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 7,
			Parent = btn,
		})
		Kit.TextStroke(lbl, dark, 1.1)
		local ref: PillButtonRef = { id = tabId, button = btn, gradient = grad, stroke = stroke, label = lbl }
		btn.Activated:Connect(function()
			if view.tab ~= tabId and view.onTabSelect then
				view.onTabSelect(tabId)
			end
		end)
		table.insert(tabPills, ref)
	end

	local function makeControlPill(
		parent: Instance,
		id: string,
		text: string,
		order: number,
		onClick: () -> ()
	): PillButtonRef
		local btn = Kit.Button({
			Name = "Pill_" .. id,
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			ZIndex = 5,
			Parent = parent,
		})
		Kit.Corner(btn, 6)
		local grad = Kit.Gradient(btn, Color3.fromRGB(48, 62, 84), Color3.fromRGB(24, 34, 50))
		local stroke = Kit.Stroke(btn, Color3.fromRGB(78, 96, 120), 1.3)
		Kit.Padding(btn, 8, 0)
		local lbl = Kit.Label({
			Text = text,
			Font = Kit.FontHeavy,
			TextSize = 11,
			TextColor3 = subtitleColor,
			TextWrapped = false,
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 6,
			Parent = btn,
		})
		Kit.TextStroke(lbl, dark, 1)
		btn.Activated:Connect(onClick)
		return { id = id, button = btn, gradient = grad, stroke = stroke, label = lbl }
	end

	for index, opt in SORT_OPTIONS do
		local mode: SortMode = opt.id
		local pill = makeControlPill(sortScroll, mode, opt.label, index, function()
			if view.sortMode ~= mode then
				view.sortMode = mode
				view.sortCycleLabel.Text = "SORT: " .. opt.label
				for _, ref in view.sortPills do
					styleControlPill(ref, ref.id == mode)
				end
				if view.backpackHandlers then
					view.backpackHandlers.onSortChanged(mode)
				end
			end
		end)
		styleControlPill(pill, mode == view.sortMode)
		table.insert(sortPills, pill)
	end

	sortCycleBtn.Activated:Connect(function()
		local nextIdx = 1
		for idx, opt in SORT_OPTIONS do
			if opt.id == view.sortMode then
				nextIdx = (idx % #SORT_OPTIONS) + 1
				break
			end
		end
		local nextOpt = SORT_OPTIONS[nextIdx]
		view.sortMode = nextOpt.id
		view.sortCycleLabel.Text = "SORT: " .. nextOpt.label
		for _, ref in view.sortPills do
			styleControlPill(ref, ref.id == nextOpt.id)
		end
		if view.backpackHandlers then
			view.backpackHandlers.onSortChanged(nextOpt.id)
		end
	end)

	for index, opt in FILTER_OPTIONS do
		local mode: FilterMode = opt.id
		local pill = makeControlPill(filterScroll, mode, opt.label, index, function()
			if view.filterMode ~= mode then
				cancelBulkConfirm(view)
				view.filterMode = mode
				for _, ref in view.filterPills do
					styleControlPill(ref, ref.id == mode)
				end
				if view.backpackHandlers then
					view.backpackHandlers.onFilterChanged(mode)
				end
			end
		end)
		styleControlPill(pill, mode == view.filterMode)
		table.insert(filterPills, pill)
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		local nextQuery = searchBox.Text
		searchClearButton.Visible = nextQuery ~= ""
		if view.searchQuery ~= nextQuery then
			view.searchQuery = nextQuery
			cancelBulkConfirm(view)
			if view.backpackHandlers and view.backpackHandlers.onSearchChanged then
				view.backpackHandlers.onSearchChanged(nextQuery)
			end
		end
	end)

	searchClearButton.Activated:Connect(function()
		searchBox.Text = ""
	end)

	bulkSellButton.Activated:Connect(function()
		if view.bulkCount <= 0 then
			return
		end
		if not view.bulkConfirming then
			view.bulkConfirming = true
			view.bulkConfirmToken += 1
			local token = view.bulkConfirmToken
			refreshBulkSellVisual(view)
			task.delay(3.5, function()
				if view.bulkConfirmToken == token and view.bulkConfirming then
					view.bulkConfirming = false
					refreshBulkSellVisual(view)
				end
			end)
		else
			view.bulkConfirming = false
			view.bulkConfirmToken += 1
			refreshBulkSellVisual(view)
			if view.backpackHandlers and view.backpackHandlers.onBulkSell then
				view.backpackHandlers.onBulkSell()
			end
		end
	end)

	equipBestButton.Activated:Connect(function()
		if view.backpackHandlers then
			view.backpackHandlers.onEquipBest()
		end
	end)

	refreshBulkSellVisual(view)
	return view
end

function ManagementPanel.SetTabHandler(view: View, onTabSelect: (string) -> ())
	view.onTabSelect = onTabSelect
end

function ManagementPanel.SetBackpackHandlers(view: View, handlers: BackpackHandlers)
	view.backpackHandlers = handlers
end

function ManagementPanel.SetBackpackFilterState(
	view: View,
	sortMode: SortMode,
	filterMode: FilterMode,
	totalBackpackCount: number
)
	view.sortMode = sortMode
	view.filterMode = filterMode
	view.totalBackpackCount = totalBackpackCount
	view.sortCycleLabel.Text = "SORT: " .. sortLabelFor(sortMode)
	for _, ref in view.sortPills do
		styleControlPill(ref, ref.id == sortMode)
	end
	for _, ref in view.filterPills do
		styleControlPill(ref, ref.id == filterMode)
	end
end

function ManagementPanel.SetBackpackSummary(view: View, summary: BackpackSummary)
	local ratio = if summary.capacity > 0 then math.clamp(summary.totalCount / summary.capacity, 0, 1) else 0
	view.capacityPillLabel.Text = `{summary.totalCount}/{summary.capacity}`
	view.capacityPillFill.Visible = ratio > 0
	view.capacityPillFill.Size = UDim2.fromScale(ratio, 1)
	view.capacityPillFill.BackgroundColor3 = if ratio >= 0.95
		then theme.Danger
		elseif ratio >= 0.75 then theme.Gold
		else Color3.fromRGB(48, 96, 152)
	view.summaryLabel.Text = summary.summaryText

	if view.bulkCount ~= summary.unlockedCount or view.bulkValueText ~= summary.unlockedValueText then
		view.bulkConfirming = false
		view.bulkConfirmToken += 1
	end
	view.bulkCount = summary.unlockedCount
	view.bulkValueText = summary.unlockedValueText
	refreshBulkSellVisual(view)
end

local function sameStructure(a: Row, b: Row): boolean
	if
		a.title ~= b.title
		or a.color ~= b.color
		or a.quality ~= b.quality
		or a.landmark ~= b.landmark
		or a.uid ~= b.uid
		or a.tag ~= b.tag
		or a.badge ~= b.badge
		or a.silhouette ~= b.silhouette
		or a.spinPreview ~= b.spinPreview
		or a.highlight ~= b.highlight
		or a.countBadge ~= b.countBadge
		or a.countBadgeColor ~= b.countBadgeColor
		or a.locked ~= b.locked
		or a.contextNote ~= b.contextNote
		or a.contextColor ~= b.contextColor
	then
		return false
	end
	local ap, bp = a.preview, b.preview
	if ap and bp then
		if ap.kind ~= bp.kind or ap.id ~= bp.id or ap.mutation ~= bp.mutation then
			return false
		end
	elseif ap ~= bp then
		return false
	end
	local apills: { Pill } = a.pills or {}
	local bpills: { Pill } = b.pills or {}
	if #apills ~= #bpills then
		return false
	end
	for i, pill in apills do
		if pill.text ~= bpills[i].text or pill.color ~= bpills[i].color then
			return false
		end
	end
	local aprog, bprog = a.progress, b.progress
	if aprog and bprog then
		if
			aprog.current ~= bprog.current
			or aprog.max ~= bprog.max
			or aprog.label ~= bprog.label
			or aprog.color ~= bprog.color
		then
			return false
		end
	elseif aprog ~= bprog then
		return false
	end
	local aa: { Action } = a.buttons or {}
	local ba: { Action } = b.buttons or {}
	if #aa ~= #ba then
		return false
	end
	for i, button in aa do
		if button.text ~= ba[i].text or button.color ~= ba[i].color or button.disabled ~= ba[i].disabled then
			return false
		end
	end
	return true
end

local function sameAppearance(a: Row, b: Row): boolean
	return a.subtitle == b.subtitle and sameStructure(a, b)
end

local GLYPHS: { [string]: string } = {
	Pond = "~",
	Hub = "H",
	Freshwater = "~",
	Saltwater = "O",
	Thermal = "^",
	Shrine = "★",
	Crate = "#",
	Merchant = "M",
}

local function attachCountBadge(housing: Frame, row: Row)
	if not row.countBadge or row.countBadge == "" then
		return
	end
	local badge = Kit.Label({
		Name = "CountBadge",
		Text = row.countBadge,
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(0, 17),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = row.countBadgeColor or Color3.fromRGB(28, 42, 64),
		BackgroundTransparency = 0.04,
		ZIndex = housing.ZIndex + 4,
		Parent = housing,
	})
	Kit.Corner(badge, 5)
	Kit.Padding(badge, 5, 0)
	Kit.Stroke(badge, dark, 1.5)
	Kit.TextStroke(badge, dark, 1.2)
end

local function thumbnail(parent: Frame, row: Row, size: number, tint: Color3, spin: boolean?)
	if row.silhouette then
		local housing = edgePanel(
			parent,
			"Art",
			UDim2.fromOffset(4, 0),
			UDim2.fromOffset(size, size),
			Color3.fromRGB(22, 30, 44),
			Color3.fromRGB(10, 14, 22),
			Color3.fromRGB(64, 78, 98),
			2
		)
		local qMark = Kit.Label({
			Text = "?",
			Font = Kit.FontHeavy,
			TextSize = 30,
			TextColor3 = Color3.fromRGB(118, 134, 158),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = housing,
		})
		Kit.TextStroke(qMark, dark, 1.6)
		attachCountBadge(housing, row)
		return
	end

	local housing = edgePanel(
		parent,
		"Art",
		UDim2.fromOffset(4, 0),
		UDim2.fromOffset(size, size),
		tint:Lerp(Color3.fromRGB(48, 66, 86), 0.58),
		dark,
		tint:Lerp(Color3.new(1, 1, 1), 0.2),
		2
	)
	Kit.Gloss(housing)
	local art = if row.preview
		then ModelPreview.Create(row.preview)
		elseif row.landmark then PlacePreview.Create(row.landmark)
		else nil
	if art then
		art.Position = UDim2.fromOffset(3, 3)
		art.Size = UDim2.new(1, -6, 1, -6)
		art.Parent = housing
		if (spin or row.spinPreview) and row.preview and art:IsA("ViewportFrame") then
			ModelPreview.SetSpin(art, true)
		end
	elseif row.landmark then
		Kit.Label({
			Text = GLYPHS[row.landmark] or "★",
			TextSize = 32,
			TextColor3 = tint,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = housing,
		})
	end
	attachCountBadge(housing, row)
end

local function line(
	parent: Frame,
	text: string,
	color: Color3,
	size: number,
	order: number,
	font: Enum.Font,
	strokeThickness: number?
): TextLabel
	local lbl = Kit.Label({
		Text = text,
		TextSize = size,
		TextColor3 = color,
		Font = font,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	if strokeThickness then
		Kit.TextStroke(lbl, dark, strokeThickness)
	end
	return lbl
end

local function addSinglePill(parent: Instance, text: string, color: Color3, order: number)
	local pill = Kit.Frame({
		Name = "Pill_" .. order,
		BackgroundColor3 = color:Lerp(dark, 0.78),
		Size = UDim2.fromOffset(0, 19),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(pill, 5)
	Kit.Stroke(pill, color:Lerp(Color3.new(1, 1, 1), 0.15), 1.2)
	Kit.Padding(pill, 7, 1)
	Kit.Label({
		Text = text,
		Font = Kit.Font,
		TextSize = 11,
		TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.28),
		TextWrapped = false,
		Size = UDim2.fromOffset(0, 17),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = pill,
	})
end

local function pillsStrip(parent: Frame, quality: string?, baseColor: Color3, extraPills: { Pill }?, order: number)
	local wrap = Instance.new("ScrollingFrame")
	wrap.Name = "PillsWrap"
	wrap.BackgroundTransparency = 1
	wrap.BorderSizePixel = 0
	wrap.Size = UDim2.new(1, 0, 0, 21)
	wrap.CanvasSize = UDim2.new()
	wrap.AutomaticCanvasSize = Enum.AutomaticSize.X
	wrap.ScrollBarThickness = 0
	wrap.ScrollingDirection = Enum.ScrollingDirection.X
	wrap.LayoutOrder = order
	wrap.Parent = parent
	local layout = Kit.List(wrap, Enum.FillDirection.Horizontal, 5)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local nextIdx = 0
	if quality and quality ~= "" then
		nextIdx += 1
		addSinglePill(wrap, quality, baseColor, nextIdx)
	end
	if extraPills then
		for _, pill in extraPills do
			nextIdx += 1
			addSinglePill(wrap, pill.text, pill.color, nextIdx)
		end
	end
end

local function progressBar(parent: Frame, spec: Progress, fallbackColor: Color3, order: number)
	local fillColor = spec.color or fallbackColor
	local fraction = if spec.max > 0 then math.clamp(spec.current / spec.max, 0, 1) else 0
	local bar = Kit.Frame({
		Name = "ProgressBar",
		BackgroundColor3 = Color3.fromRGB(12, 18, 30),
		Size = UDim2.new(1, 0, 0, 18),
		ClipsDescendants = true,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(bar, 5)
	Kit.Stroke(bar, fillColor:Lerp(metal, 0.45), 1.3)

	if fraction > 0 then
		local fill = Kit.Frame({
			Name = "Fill",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(fraction, 1),
			ZIndex = 2,
			Parent = bar,
		})
		Kit.Corner(fill, 4)
		Kit.Gradient(fill, fillColor:Lerp(Color3.new(1, 1, 1), 0.2), fillColor:Lerp(dark, 0.35))
	end

	local label = Kit.Label({
		Text = spec.label or `{spec.current}/{spec.max}`,
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = bar,
	})
	Kit.TextStroke(label, dark, 1.2)
end

local function createActionButton(
	parent: Instance,
	index: number,
	spec: Action,
	size: UDim2,
	getAction: () -> Action?
): TextButton
	local isDisabled = spec.disabled == true
	local tint = spec.color or theme.Accent
	local isGold = (not isDisabled) and tint == theme.Gold
	local button = Kit.Button({
		Name = "Button" .. index,
		Text = spec.text,
		TextTransparency = 1,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Interactable = not isDisabled,
		AutoButtonColor = not isDisabled,
		Size = size,
		LayoutOrder = index,
		Parent = parent,
	})
	Kit.Corner(button, 7)
	if isDisabled then
		Kit.Gradient(button, Color3.fromRGB(54, 62, 74), Color3.fromRGB(32, 38, 48))
		Kit.Stroke(button, Color3.fromRGB(72, 82, 96), 1.3)
	else
		Kit.Gradient(
			button,
			tint:Lerp(Color3.new(1, 1, 1), 0.18),
			tint:Lerp(if isGold then Color3.fromRGB(168, 96, 16) else dark, 0.48)
		)
		Kit.Stroke(button, if isGold then brass else tint:Lerp(Color3.new(1, 1, 1), 0.25), 1.5)
		Kit.Gloss(button)
		Kit.HoverScale(button, 1.04)
	end

	local btnLabel = Kit.Label({
		Text = spec.text,
		Font = Kit.FontHeavy,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if isDisabled then Color3.fromRGB(154, 164, 178) else Color3.new(1, 1, 1),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, 0),
		Parent = button,
	})
	Kit.TextStroke(btnLabel, if isGold then goldStrokeColor else dark, 1.4)

	button.Activated:Connect(function()
		local action = getAction()
		if action and not action.disabled then
			action.onClick()
		end
	end)
	return button
end

local function makeCard(view: View, row: Row, index: number): Card
	local compact = Kit.IsCompact()
	local side = view.tab == "Travel"
	local sideWidth = 96
	local height = if compact then Kit.Compact.ButtonHeight else 32
	local gap = 8
	local artSize = if view.tab == "Shop" then 76 else 60
	local hasArt = row.preview ~= nil or row.landmark ~= nil or row.silhouette == true
	local ink = row.color or metal
	local isGoldCard = ink == theme.Gold or row.highlight ~= nil

	local frame = Kit.Frame({
		Name = "Row" .. index,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = index,
		Parent = view.list,
	})
	Kit.Corner(frame, 8)
	Kit.Gradient(
		frame,
		if isGoldCard then Color3.fromRGB(64, 48, 22) else navy:Lerp(ink, 0.16),
		if isGoldCard then Color3.fromRGB(28, 22, 14) else Color3.fromRGB(16, 22, 34)
	)
	Kit.Stroke(frame, if isGoldCard then theme.Gold else metal:Lerp(ink, 0.62), if isGoldCard then 2.4 else 2)
	Kit.Padding(frame, 12, 10)

	-- Subtle rarity/accent left glow bar
	local accentBar = Kit.Frame({
		Name = "AccentBar",
		BackgroundColor3 = if row.highlight then theme.Gold else ink,
		Position = UDim2.fromOffset(-7, 0),
		Size = UDim2.new(0, 3, 1, 0),
		Parent = frame,
	})
	Kit.Corner(accentBar, 2)

	if row.highlight and row.highlight ~= "" then
		local ribbon = Kit.Label({
			Name = "HighlightRibbon",
			Text = row.highlight,
			Font = Kit.FontHeavy,
			TextSize = 10,
			TextColor3 = Color3.fromRGB(48, 24, 4),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, -2),
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = theme.Gold,
			BackgroundTransparency = 0,
			ZIndex = 6,
			Parent = frame,
		})
		Kit.Corner(ribbon, 5)
		Kit.Padding(ribbon, 7, 1)
		Kit.Stroke(ribbon, Color3.fromRGB(255, 244, 186), 1.2)
	end

	local card: Card = { frame = frame, row = row, subtitleLabel = nil }
	local left = if hasArt then artSize + 18 else 4
	if hasArt then
		thumbnail(frame, row, artSize, ink, row.spinPreview)
	end

	local actions: { Action } = row.buttons or {}
	local buttonArea = if side and #actions > 0 then sideWidth + 10 else 0
	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(left, 0),
		Size = UDim2.new(1, -left, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = frame,
	})
	local copy = Kit.Frame({
		Name = "Details",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -buttonArea, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = content,
	})
	Kit.List(copy, Enum.FillDirection.Vertical, 5)
	line(copy, row.title, ink:Lerp(Color3.new(1, 1, 1), 0.45), 17, 1, Kit.FontHeavy, 1.5)
	if row.quality or (row.pills and #row.pills > 0) then
		pillsStrip(copy, row.quality, ink, row.pills, 2)
	end
	if row.progress then
		progressBar(copy, row.progress, ink, 3)
	end
	if row.subtitle then
		card.subtitleLabel = line(copy, row.subtitle, subtitleColor, 13, 4, Kit.FontBody, nil)
	end

	if #actions > 0 then
		local buttons = Kit.Frame({ Name = "Buttons", BackgroundTransparency = 1, LayoutOrder = 2, Parent = content })
		if side then
			buttons.AnchorPoint = Vector2.new(1, 0)
			buttons.Position = UDim2.fromScale(1, 0)
			buttons.Size = UDim2.fromOffset(sideWidth, #actions * (height + gap) - gap)
			Kit.List(buttons, Enum.FillDirection.Vertical, gap)
		else
			Kit.List(content, Enum.FillDirection.Vertical, 8)
			copy.LayoutOrder = 1
			buttons.Size = UDim2.new(1, 0, 0, height)
			Kit.List(buttons, Enum.FillDirection.Horizontal, gap)
		end
		for i, spec in actions do
			local btnSize = if side
				then UDim2.new(1, 0, 0, height)
				else UDim2.new(1 / #actions, -gap * (#actions - 1) / #actions, 1, 0)
			createActionButton(buttons, i, spec, btnSize, function(): Action?
				local current = card.row.buttons
				return if current then current[i] else nil
			end)
		end
	end
	return card
end

local function clearFeaturedCard(featured: Frame)
	for _, child in featured:GetChildren() do
		if not child:IsA("UICorner") then
			child:Destroy()
		end
	end
end

local function renderFeaturedCard(view: View, selectedRow: Row?)
	local emptyMsg = if view.totalBackpackCount > 0 and view.searchQuery ~= ""
		then `No catches match "{view.searchQuery}" — clear search to see your backpack!`
		elseif
			view.totalBackpackCount > 0 and view.filterMode ~= "All"
		then "No catches match this filter — switch back to All to see your backpack!"
		else "Your backpack is empty — cast a line at the river or the Abyss!"

	if view.featuredRow == nil and selectedRow == nil then
		local existingEmpty = view.featuredCard:FindFirstChild("EmptyLabel")
		if existingEmpty and existingEmpty:IsA("TextLabel") then
			existingEmpty.Text = emptyMsg
			return
		end
	end
	if view.featuredRow and selectedRow and sameAppearance(view.featuredRow, selectedRow) then
		view.featuredRow = selectedRow
		return
	end
	view.featuredRow = selectedRow

	local card = view.featuredCard
	clearFeaturedCard(card)

	local compact = Kit.IsCompact()
	local featuredHeight = if compact then 100 else 116
	card.Size = UDim2.new(1, 0, 0, featuredHeight)

	if not selectedRow then
		Kit.Gradient(card, Color3.fromRGB(24, 34, 52), dark)
		Kit.Stroke(card, metal, 2)
		local emptyLabel = Kit.Label({
			Name = "EmptyLabel",
			Text = emptyMsg,
			Font = Kit.FontBody,
			TextSize = 14,
			TextColor3 = subtitleColor,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(18, 0),
			Size = UDim2.new(1, -36, 1, 0),
			Parent = card,
		})
		emptyLabel.TextYAlignment = Enum.TextYAlignment.Center
		return
	end

	local ink = selectedRow.color or metal
	Kit.Gradient(card, navy:Lerp(ink, 0.22), Color3.fromRGB(14, 20, 32))
	Kit.Stroke(card, metal:Lerp(ink, 0.72), 2)
	Kit.Padding(card, 10, 8)

	local accentBar = Kit.Frame({
		Name = "AccentBar",
		BackgroundColor3 = ink,
		Position = UDim2.fromOffset(-5, 0),
		Size = UDim2.new(0, 3, 1, 0),
		Parent = card,
	})
	Kit.Corner(accentBar, 2)

	local artSize = if compact then 70 else 86
	local housing = edgePanel(
		card,
		"Art",
		UDim2.new(0, 2, 0.5, 0),
		UDim2.fromOffset(artSize, artSize),
		ink:Lerp(Color3.fromRGB(48, 66, 86), 0.52),
		dark,
		ink:Lerp(Color3.new(1, 1, 1), 0.25),
		2
	)
	housing.AnchorPoint = Vector2.new(0, 0.5)
	Kit.Gloss(housing)
	if selectedRow.preview then
		local art = ModelPreview.Create(selectedRow.preview)
		art.Position = UDim2.fromOffset(3, 3)
		art.Size = UDim2.new(1, -6, 1, -6)
		art.Parent = housing
		ModelPreview.SetSpin(art, true)
	end

	local actions: { Action } = selectedRow.buttons or {}
	local useTwoCol = #actions >= 4
	local buttonWidth = if useTwoCol then (if compact then 188 else 216) else 112
	local leftOffset = artSize + 14
	local rightReserve = if #actions > 0 then buttonWidth + 10 else 0

	local details = Kit.Frame({
		Name = "Details",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, leftOffset, 0.5, 0),
		Size = UDim2.new(1, -(leftOffset + rightReserve), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = card,
	})
	Kit.List(details, Enum.FillDirection.Vertical, 3)

	local nameLabel = Kit.Label({
		Text = selectedRow.title,
		Font = Kit.FontHeavy,
		TextSize = if compact then 18 else 21,
		TextColor3 = ink:Lerp(Color3.new(1, 1, 1), 0.55),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, if compact then 20 else 23),
		LayoutOrder = 1,
		Parent = details,
	})
	Kit.TextStroke(nameLabel, dark, 1.6)

	if selectedRow.quality or (selectedRow.pills and #selectedRow.pills > 0) then
		pillsStrip(details, selectedRow.quality, ink, selectedRow.pills, 2)
	end

	-- Weight + bright gold +X.X/s income line
	if selectedRow.subtitle then
		local weightPart, ratePart = string.match(selectedRow.subtitle, "^(.-)%s*·%s*(.+)$")
		if weightPart and ratePart then
			local statsRow = Kit.Frame({
				Name = "StatsRow",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 18),
				LayoutOrder = 3,
				Parent = details,
			})
			local statsLayout = Kit.List(statsRow, Enum.FillDirection.Horizontal, 8)
			statsLayout.VerticalAlignment = Enum.VerticalAlignment.Center

			Kit.Label({
				Name = "WeightLabel",
				Text = weightPart,
				Font = Kit.Font,
				TextSize = 14,
				TextColor3 = slotTagColor,
				TextWrapped = false,
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = 1,
				Parent = statsRow,
			})
			local incomeLabel = Kit.Label({
				Name = "IncomeLabel",
				Text = ratePart,
				Font = Kit.Font,
				TextSize = 14,
				TextColor3 = theme.Gold,
				TextWrapped = false,
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = 2,
				Parent = statsRow,
			})
			Kit.TextStroke(incomeLabel, dark, 1.2)
		else
			line(details, selectedRow.subtitle, subtitleColor, 14, 3, Kit.Font, nil)
		end
	end

	-- Contextual decision note (Pond Upgrade comparison or Lock protection)
	if selectedRow.contextNote and selectedRow.contextNote ~= "" then
		local ctxLabel = Kit.Label({
			Name = "ContextNote",
			Text = selectedRow.contextNote,
			Font = Kit.Font,
			TextSize = 12,
			TextColor3 = selectedRow.contextColor or theme.Good,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			Size = UDim2.new(1, 0, 0, 16),
			LayoutOrder = 4,
			Parent = details,
		})
		Kit.TextStroke(ctxLabel, dark, 1.1)
	end

	if #actions > 0 then
		local gap = 5
		if useTwoCol then
			local rowCount = math.ceil(#actions / 2)
			local btnHeight = math.floor((featuredHeight - 16 - gap * (rowCount - 1)) / rowCount)
			local colWidth = math.floor((buttonWidth - gap) / 2)
			local buttons = Kit.Frame({
				Name = "Buttons",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(buttonWidth, rowCount * btnHeight + gap * (rowCount - 1)),
				Parent = card,
			})
			local btnGrid = Instance.new("UIGridLayout")
			btnGrid.CellSize = UDim2.fromOffset(colWidth, btnHeight)
			btnGrid.CellPadding = UDim2.fromOffset(gap, gap)
			btnGrid.SortOrder = Enum.SortOrder.LayoutOrder
			btnGrid.Parent = buttons

			for i, spec in actions do
				createActionButton(buttons, i, spec, UDim2.fromOffset(colWidth, btnHeight), function(): Action?
					local current = view.featuredRow
					local currentButtons = if current then current.buttons else nil
					return if currentButtons then currentButtons[i] else nil
				end)
			end
		else
			local btnHeight = math.floor((featuredHeight - 16 - gap * (#actions - 1)) / #actions)
			local buttons = Kit.Frame({
				Name = "Buttons",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(buttonWidth, #actions * btnHeight + gap * (#actions - 1)),
				Parent = card,
			})
			Kit.List(buttons, Enum.FillDirection.Vertical, gap)

			for i, spec in actions do
				createActionButton(buttons, i, spec, UDim2.new(1, 0, 0, btnHeight), function(): Action?
					local current = view.featuredRow
					local currentButtons = if current then current.buttons else nil
					return if currentButtons then currentButtons[i] else nil
				end)
			end
		end
	end
end

local function updateSlotSelectionVisual(slot: FishSlot, selected: boolean)
	local ink = slot.row.color or metal
	slot.stroke.Color = if selected then theme.Gold else ink
	slot.stroke.Thickness = if selected then 3 else 1.8
end

local function buildBackpackSignature(rows: { Row }, selectedUid: string?, totalSlots: number, compact: boolean): string
	local parts: { string } = { `{if compact then "C" else "D"}|{totalSlots}|{selectedUid or ""}` }
	for _, r in rows do
		local lockFlag = if r.locked then "L" else ""
		table.insert(
			parts,
			`{r.uid or ""}:{specKey(r.preview)}:{r.tag or ""}:{r.badge or ""}:{lockFlag}:{r.subtitle or ""}`
		)
	end
	return table.concat(parts, ";")
end

local function makeFishSlot(view: View, index: number, row: Row): FishSlot
	local ink = row.color or metal
	local slotBtn = Kit.Button({
		Name = "Slot" .. index,
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		LayoutOrder = index,
		Parent = view.backpackGrid,
	})
	Kit.Corner(slotBtn, 7)
	local gradient = Kit.Gradient(slotBtn, navy:Lerp(ink, 0.22), dark)
	local stroke = Kit.Stroke(slotBtn, ink, 1.8)
	Kit.HoverScale(slotBtn, 1.05)

	local tagLabel = Kit.Label({
		Name = "WeightTag",
		Text = row.tag or "",
		Font = Kit.Font,
		TextSize = 11,
		TextColor3 = slotTagColor,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(1, -6, 0, 15),
		ZIndex = slotBtn.ZIndex + 2,
		Parent = slotBtn,
	})
	Kit.TextStroke(tagLabel, dark, 1.1)

	local badgeLabel = Kit.Label({
		Name = "Badge",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = 10,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(0, 14),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = slotBtn.ZIndex + 3,
		Parent = slotBtn,
	})
	Kit.Corner(badgeLabel, 4)
	Kit.Padding(badgeLabel, 4, 0)
	Kit.TextStroke(badgeLabel, dark, 1.1)

	local lockBadge = Kit.Label({
		Name = "LockBadge",
		Text = "LOCK",
		Font = Kit.FontHeavy,
		TextSize = 9,
		TextColor3 = theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.fromOffset(0, 14),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(68, 46, 10),
		BackgroundTransparency = 0.08,
		Visible = false,
		ZIndex = slotBtn.ZIndex + 3,
		Parent = slotBtn,
	})
	Kit.Corner(lockBadge, 4)
	Kit.Padding(lockBadge, 4, 0)
	Kit.Stroke(lockBadge, theme.Gold, 1)
	Kit.TextStroke(lockBadge, dark, 1)

	local slot: FishSlot = {
		button = slotBtn,
		gradient = gradient,
		stroke = stroke,
		tagLabel = tagLabel,
		badgeLabel = badgeLabel,
		lockBadge = lockBadge,
		preview = nil,
		previewKey = "",
		row = row,
	}

	slotBtn.Activated:Connect(function()
		local uid = slot.row.uid
		if uid and view.selectedUid ~= uid then
			view.selectedUid = uid
			for _, candidate in view.fishSlots do
				updateSlotSelectionVisual(candidate, candidate.row.uid == uid)
			end
			renderFeaturedCard(view, slot.row)
		end
	end)

	return slot
end

local function updateFishSlot(slot: FishSlot, index: number, row: Row, selectedUid: string?)
	slot.row = row
	slot.button.LayoutOrder = index
	local ink = row.color or metal
	slot.gradient.Color = ColorSequence.new(navy:Lerp(ink, 0.22), dark)
	updateSlotSelectionVisual(slot, row.uid ~= nil and row.uid == selectedUid)

	slot.tagLabel.Text = row.tag or ""
	slot.lockBadge.Visible = row.locked == true

	local key = specKey(row.preview)
	if slot.previewKey ~= key then
		if slot.preview then
			slot.preview:Destroy()
			slot.preview = nil
		end
		slot.previewKey = key
		if row.preview then
			local art = ModelPreview.Create(row.preview)
			art.Position = UDim2.fromOffset(4, 2)
			art.Size = UDim2.new(1, -8, 1, -20)
			art.Parent = slot.button
			slot.preview = art
		end
	end

	local badge = row.badge
	if badge and badge ~= "" then
		slot.badgeLabel.Visible = true
		slot.badgeLabel.Text = badge
		if badge == "HELD" then
			slot.badgeLabel.BackgroundTransparency = 0.08
			slot.badgeLabel.BackgroundColor3 = skyBadgeBg
			slot.badgeLabel.TextColor3 = Color3.new(1, 1, 1)
		else
			slot.badgeLabel.BackgroundTransparency = 0.15
			slot.badgeLabel.BackgroundColor3 = Color3.fromRGB(58, 42, 12)
			slot.badgeLabel.TextColor3 = theme.Gold
		end
	else
		slot.badgeLabel.Visible = false
	end
end

local function makeEmptySlot(parent: Instance, slotNumber: number): Frame
	local well = Kit.Frame({
		Name = "EmptySlot" .. slotNumber,
		BackgroundColor3 = emptyWellBg,
		LayoutOrder = slotNumber,
		Parent = parent,
	})
	Kit.Corner(well, 7)
	Kit.Stroke(well, emptyWellStroke, 1)

	Kit.Label({
		Name = "SlotIndex",
		Text = tostring(slotNumber),
		Font = Kit.Font,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(52, 70, 94),
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = well,
	})
	return well
end

local function renderBackpack(view: View, rows: { Row }, capacity: number?)
	local compact = Kit.IsCompact()
	local featuredHeight = if compact then 100 else 116
	local controlsHeight = if compact then 84 else 108
	view.featuredCard.Size = UDim2.new(1, 0, 0, featuredHeight)
	local bar = view.backpackView:FindFirstChild("SortFilterBar")
	if bar and bar:IsA("Frame") then
		bar.Position = UDim2.fromOffset(0, featuredHeight + 6)
		bar.Size = UDim2.new(1, 0, 0, controlsHeight)
	end
	view.backpackGrid.Position = UDim2.fromOffset(0, featuredHeight + controlsHeight + 12)
	view.backpackGrid.Size = UDim2.new(1, 0, 1, -(featuredHeight + controlsHeight + 12))
	view.gridLayout.CellSize = if compact then UDim2.new(1 / 5, -6, 0, 68) else UDim2.new(1 / 6, -6, 0, 74)

	local fishRows: { Row } = {}
	for _, row in rows do
		if row.preview ~= nil then
			table.insert(fishRows, row)
		end
	end

	-- Resolve selectedUid (default to rows[1].uid if nil or sold/placed)
	local selectedRow: Row? = nil
	if #fishRows > 0 then
		if view.selectedUid then
			for _, row in fishRows do
				if row.uid == view.selectedUid then
					selectedRow = row
					break
				end
			end
		end
		if not selectedRow then
			selectedRow = fishRows[1]
			view.selectedUid = fishRows[1].uid
		end
	else
		view.selectedUid = nil
	end

	view.currentRows = fishRows
	local totalSlots = math.max(capacity or 30, #fishRows)
	view.currentCap = totalSlots

	renderFeaturedCard(view, selectedRow)

	local sig = buildBackpackSignature(fishRows, view.selectedUid, totalSlots, compact)
	if view.backpackSignature == sig then
		-- Refresh live closure references on existing slots without rebuilding UI/viewports
		for i, row in fishRows do
			local slot = view.fishSlots[i]
			if slot then
				slot.row = row
			end
		end
		return
	end
	view.backpackSignature = sig

	-- Caught-fish slots (1 .. #fishRows)
	for i, row in fishRows do
		local slot = view.fishSlots[i]
		if not slot then
			slot = makeFishSlot(view, i, row)
			view.fishSlots[i] = slot
		end
		updateFishSlot(slot, i, row, view.selectedUid)
	end
	for i = #view.fishSlots, #fishRows + 1, -1 do
		view.fishSlots[i].button:Destroy()
		table.remove(view.fishSlots, i)
	end

	-- Empty inventory wells (#fishRows + 1 .. totalSlots)
	local emptyNeeded = totalSlots - #fishRows
	for k = 1, emptyNeeded do
		local slotNum = #fishRows + k
		local well = view.emptySlots[k]
		if not well then
			well = makeEmptySlot(view.backpackGrid, slotNum)
			view.emptySlots[k] = well
		else
			well.LayoutOrder = slotNum
			local idxLabel = well:FindFirstChild("SlotIndex")
			if idxLabel and idxLabel:IsA("TextLabel") then
				idxLabel.Text = tostring(slotNum)
			end
		end
	end
	for k = #view.emptySlots, emptyNeeded + 1, -1 do
		view.emptySlots[k]:Destroy()
		table.remove(view.emptySlots, k)
	end
end

-- Mutation Index (Phase 2.1) ------------------------------------------------------------
-- The Index tab's species rows (built by the HUD) are replaced by a species x mutation
-- grid read from ClientState (snapshot.index, built by IndexService). Wide screens show
-- one row per species with a chip per mutation; tapping a row opens its conditions below
-- it. Compact screens collapse to a species picker plus one species' detail card, with
-- every tap target at least Kit.Compact.ButtonHeight tall.

type IndexEntry = {
	id: string,
	discovered: boolean,
	count: number,
	best: number,
	mutations: { [string]: boolean },
	colossal: boolean,
	cells: number,
	tier: number,
}

type IndexData = {
	grid: Types.MutationIndexView,
	entries: { IndexEntry },
}

local INDEX_SECTION_ORDER = 2 -- right below the HUD's Fish Index header card
local GRID_ROW_HEIGHT = 34
local GRID_CHIP_WIDTH = 40
local GRID_NAME_WIDTH = 128
local GRID_GAP = 4
local PICKER_BUTTON_WIDTH = 108
-- The phone picker stacks species in this many rows and scrolls sideways, so a 24-30
-- species roster stays about 12-15 buttons wide instead of 24-30.
local PICKER_ROWS = 2
local SEASON_COLOR = Color3.fromRGB(150, 236, 190)
local OFF_SEASON_COLOR = Color3.fromRGB(150, 160, 178)

-- Server clock (UTC epoch seconds): the same time base Creatures.RollSpecies uses.
local function serverNow(): number
	return workspace:GetServerTimeNow()
end

-- Season countdown for a rotating species ("" for the rest), to the minute.
local function seasonText(speciesId: string): string
	return Seasons.Describe(speciesId, serverNow())
end

local function readIndexData(): IndexData?
	local snapshot = ClientState.Snapshot
	local index = if snapshot then snapshot.index else nil
	if not snapshot or not index or not index.grid then
		return nil
	end
	local entries: { IndexEntry } = {}
	for _, species in Creatures.List do
		local view = index.species[species.id]
		local mutations: { [string]: boolean } = if view and type(view.mutations) == "table" then view.mutations else {}
		local cells = if view and type(view.cells) == "number" then view.cells else MutationIndex.CountCells(mutations)
		table.insert(entries, {
			id = species.id,
			discovered = (view ~= nil and view.discovered) or snapshot.discovered[species.id] == true,
			count = if view then view.count else 0,
			best = if view then view.bestWeight else 0,
			mutations = mutations,
			colossal = view ~= nil and view.colossal == true,
			cells = cells,
			tier = if view and type(view.tier) == "number" then view.tier else MutationIndex.GetTierRank(cells),
		})
	end
	return { grid = index.grid, entries = entries }
end

local function indexSignature(data: IndexData, compact: boolean, selected: string?): string
	local grid = data.grid
	local parts: { string } = {
		if compact then "c" else "w",
		selected or "-",
		tostring(grid.cells),
		tostring(grid.colossal),
		string.format("%.4f/%.4f", grid.gridLuck, grid.milestoneLuck),
		grid.title or "-",
		`{grid.nextTitleProgress}/{grid.nextTitleGoal}`,
	}
	for _, entry in data.entries do
		local mask = ""
		for _, cell in MutationIndex.Cells do
			mask ..= if entry.mutations[cell.id] then "1" else "0"
		end
		table.insert(
			parts,
			`{entry.id}:{entry.discovered}:{entry.count}:{math.floor(entry.best * 100)}:{entry.colossal}:{mask}`
		)
		-- Seasonal countdowns are part of the picture: the grid rebuilds when one ticks
		-- over (at most once a minute while the Index is open).
		local season = seasonText(entry.id)
		if season ~= "" then
			table.insert(parts, season)
		end
	end
	return table.concat(parts, "|")
end

local function tierColor(rank: number): Color3
	local tier = MutationIndex.GetTier(rank)
	return if tier then tier.color else metal
end

local function speciesLabel(entry: IndexEntry): string
	local species = Creatures.ById[entry.id]
	return if entry.discovered and species then species.name else "???"
end

local function indexChip(parent: Instance, text: string, color: Color3, filled: boolean, size: UDim2, order: number)
	local chip = Kit.Frame({
		Name = "Chip_" .. order,
		BackgroundColor3 = if filled then color else emptyWellBg,
		Size = size,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(chip, 5)
	Kit.Stroke(chip, if filled then color:Lerp(Color3.new(1, 1, 1), 0.4) else emptyWellStroke, 1.2)
	Kit.Label({
		Text = if filled then text else "?",
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = if filled then dark else emptyWellStroke:Lerp(Color3.new(1, 1, 1), 0.35),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		Parent = chip,
	})
end

local function medal(parent: Instance, rank: number, size: number, order: number)
	local tier = MutationIndex.GetTier(rank)
	local badge = Kit.Label({
		Name = "Tier",
		Text = if tier then string.sub(tier.name, 1, 1) else "-",
		Font = Kit.FontHeavy,
		TextSize = 13,
		TextColor3 = if tier then dark else subtitleColor,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		BackgroundTransparency = 0,
		BackgroundColor3 = if tier then tier.color else emptyWellBg,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(badge, size // 2)
	Kit.Stroke(badge, if tier then tier.color:Lerp(Color3.new(1, 1, 1), 0.4) else emptyWellStroke, 1.2)
end

local function indexDetail(parent: Instance, entry: IndexEntry, compact: boolean, order: number)
	local species = Creatures.ById[entry.id]
	if not species then
		return
	end
	local card = Kit.Frame({
		Name = "Detail_" .. entry.id,
		BackgroundColor3 = Color3.fromRGB(14, 21, 33),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(card, 7)
	Kit.Stroke(card, tierColor(entry.tier), 1.6)
	Kit.Padding(card, 10, 8)
	Kit.List(card, Enum.FillDirection.Vertical, 5)

	local tier = MutationIndex.GetTier(entry.tier)
	local rarityColor = Rarities.Get(species.rarity).color
	local tierText = if tier then tier.name .. " tier" else "No tier yet"
	line(
		card,
		`{speciesLabel(entry)}  [{species.rarity}]  {tierText}`,
		rarityColor:Lerp(Color3.new(1, 1, 1), 0.45),
		15,
		1,
		Kit.FontHeavy,
		1.2
	)
	local stats = "Not discovered yet. The conditions below show where to look."
	if entry.discovered then
		local best = if entry.best > 0 then Format.Weight(entry.best) else "-"
		local colossalText = if entry.colossal then " · Colossal" else ""
		stats = `Caught {entry.count} · Best {best} · {entry.cells}/{MutationIndex.CellCount} variants{colossalText}`
	end
	line(card, stats, subtitleColor, 13, 2, Kit.FontBody, nil)
	local season = Seasons.GetStatus(entry.id, serverNow())
	if season then
		line(
			card,
			`Seasonal · {seasonText(entry.id)}`,
			if season.inSeason then SEASON_COLOR else OFF_SEASON_COLOR,
			13,
			3,
			Kit.Font,
			nil
		)
	end

	local nextTier = MutationIndex.GetTier(entry.tier + 1)
	if nextTier then
		local gained = MutationIndex.LuckForRank(nextTier.rank) - MutationIndex.LuckForRank(entry.tier)
		line(
			card,
			`Next: {nextTier.name} at {nextTier.cells} variants (+{Format.Percent(gained)} permanent Luck)`,
			nextTier.color,
			13,
			4,
			Kit.Font,
			nil
		)
	else
		line(card, "Row complete!", theme.Gold, 13, 4, Kit.Font, nil)
	end

	if compact then
		-- Phones get the row as a 3-wide grid of tall chips instead of a wide strip.
		local chips = Kit.Frame({
			Name = "Chips",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 5,
			Parent = card,
		})
		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.new(1 / 3, -6, 0, Kit.Compact.ButtonHeight)
		gridLayout.CellPadding = UDim2.fromOffset(6, 6)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = chips
		for i, cell in MutationIndex.Cells do
			indexChip(chips, cell.short, cell.color, entry.mutations[cell.id] == true, UDim2.new(), i)
		end
		indexChip(chips, "COLOSSAL", MutationIndex.ColossalColor, entry.colossal, UDim2.new(), #MutationIndex.Cells + 1)
	end

	line(card, "HOW TO CATCH", brass, 12, 6, Kit.FontHeavy, nil)
	for i, condition in MutationIndex.GetConditions(entry.id, serverNow()) do
		line(card, `{condition.label}: {condition.text}`, subtitleColor, 12, 6 + i, Kit.FontBody, nil)
	end
	line(card, "VARIANTS", brass, 12, 20, Kit.FontHeavy, nil)
	for i, cell in MutationIndex.Cells do
		local have = entry.mutations[cell.id] == true
		local mark = if have then "✓" else "·"
		line(
			card,
			`{mark} {Mutations.Get(cell.id).name}: {MutationIndex.GetCellHint(entry.id, cell.id)}`,
			if have then cell.color else subtitleColor,
			12,
			20 + i,
			Kit.FontBody,
			nil
		)
	end
	line(
		card,
		`{if entry.colossal then "✓" else "·"} Colossal: any catch can roll one (counts toward titles)`,
		if entry.colossal then MutationIndex.ColossalColor else subtitleColor,
		12,
		40,
		Kit.FontBody,
		nil
	)
end

local renderMutationIndex: (view: View, data: IndexData, force: boolean) -> ()

local function selectIndexSpecies(view: View, speciesId: string?)
	view.indexSelected = speciesId
	local data = readIndexData()
	if data then
		renderMutationIndex(view, data, true)
	end
end

local function gridRow(view: View, parent: Instance, entry: IndexEntry, order: number, selected: boolean)
	local species = Creatures.ById[entry.id]
	if not species then
		return
	end
	local button = Kit.Button({
		Name = "Species_" .. entry.id,
		Text = "",
		BackgroundColor3 = if selected then navy:Lerp(brass, 0.22) else Color3.fromRGB(18, 27, 41),
		Size = UDim2.new(1, 0, 0, GRID_ROW_HEIGHT),
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Stroke(button, if selected then brass else metal:Lerp(tierColor(entry.tier), 0.5), if selected then 2 else 1)
	Kit.Padding(button, 6, 4)
	local layout = Kit.List(button, Enum.FillDirection.Horizontal, GRID_GAP)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	medal(button, entry.tier, GRID_ROW_HEIGHT - 10, 1)
	Kit.Label({
		Name = "Name",
		Text = speciesLabel(entry),
		Font = Kit.Font,
		TextSize = 13,
		TextColor3 = Rarities.Get(species.rarity).color:Lerp(Color3.new(1, 1, 1), 0.4),
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(0, GRID_NAME_WIDTH, 1, 0),
		LayoutOrder = 2,
		Parent = button,
	})
	local chipSize = UDim2.new(0, GRID_CHIP_WIDTH, 1, -2)
	for i, cell in MutationIndex.Cells do
		indexChip(button, cell.short, cell.color, entry.mutations[cell.id] == true, chipSize, 2 + i)
	end
	indexChip(button, "COL", MutationIndex.ColossalColor, entry.colossal, chipSize, 10)
	local fixedWidth = (GRID_ROW_HEIGHT - 10) + GRID_NAME_WIDTH + 7 * GRID_CHIP_WIDTH + 9 * GRID_GAP + 12
	-- Seasonal species show their countdown here (the detail card has the full line).
	local season = Seasons.GetStatus(entry.id, serverNow())
	local bestText = if entry.best > 0 then Format.Weight(entry.best) else "-"
	if season then
		local left = Seasons.FormatRemaining(season.changesAt - serverNow())
		bestText = if season.inSeason then `Leaves {left}` else `Back {left}`
	end
	Kit.Label({
		Name = "Best",
		Text = bestText,
		Font = Kit.FontBody,
		TextSize = 12,
		TextColor3 = if season then (if season.inSeason then SEASON_COLOR else OFF_SEASON_COLOR) else subtitleColor,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		Size = UDim2.new(1, -fixedWidth, 1, 0),
		LayoutOrder = 11,
		Parent = button,
	})
	button.Activated:Connect(function()
		selectIndexSpecies(view, if view.indexSelected == entry.id then nil else entry.id)
	end)
end

local function pickerButton(view: View, parent: Instance, entry: IndexEntry, order: number, selected: boolean)
	local tier = MutationIndex.GetTier(entry.tier)
	local progress = if tier then tier.name else `{entry.cells}/{MutationIndex.CellCount}`
	local season = Seasons.GetStatus(entry.id, serverNow())
	if season then
		-- A seasonal species' second line is its countdown.
		local left = Seasons.FormatRemaining(season.changesAt - serverNow())
		progress = if season.inSeason then `{left} left` else `back in {left}`
	end
	local button = Kit.Button({
		Name = "Pick_" .. entry.id,
		Text = `{speciesLabel(entry)}\n{progress}`,
		Font = Kit.Font,
		TextSize = 12,
		TextWrapped = true,
		TextColor3 = if selected then cream elseif season and season.inSeason then SEASON_COLOR else subtitleColor,
		BackgroundColor3 = if selected then navy:Lerp(brass, 0.3) else Color3.fromRGB(18, 27, 41),
		Size = UDim2.fromOffset(PICKER_BUTTON_WIDTH, Kit.Compact.ButtonHeight),
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Stroke(button, if selected then brass else tierColor(entry.tier), if selected then 2 else 1.2)
	button.Activated:Connect(function()
		selectIndexSpecies(view, entry.id)
	end)
end

renderMutationIndex = function(view: View, data: IndexData, force: boolean)
	local compact = Kit.IsCompact()
	if compact and view.indexSelected == nil then
		-- The phone layout always shows one species: start on the first discovered one.
		for _, entry in data.entries do
			if entry.discovered then
				view.indexSelected = entry.id
				break
			end
		end
		if view.indexSelected == nil and data.entries[1] then
			view.indexSelected = data.entries[1].id
		end
	end
	local signature = indexSignature(data, compact, view.indexSelected)
	if not force and view.indexSection and signature == view.indexSignature then
		return
	end
	view.indexSignature = signature

	-- Rebuilding changes the canvas height for a frame; keep the player's scroll position.
	local listPosition = view.list.CanvasPosition
	local pickerPosition: Vector2? = nil
	local oldSection = view.indexSection
	if oldSection then
		local oldPicker = oldSection:FindFirstChild("Picker")
		if oldPicker and oldPicker:IsA("ScrollingFrame") then
			pickerPosition = oldPicker.CanvasPosition
		end
		oldSection:Destroy()
	end

	local grid = data.grid
	local section = Kit.Frame({
		Name = "MutationIndex",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = INDEX_SECTION_ORDER,
		Parent = view.list,
	})
	view.indexSection = section
	Kit.Corner(section, 8)
	Kit.Gradient(section, navy:Lerp(brass, 0.12), Color3.fromRGB(16, 22, 34))
	Kit.Stroke(section, brass, 2)
	Kit.Padding(section, 12, 10)
	Kit.List(section, Enum.FillDirection.Vertical, 6)

	line(section, "MUTATION INDEX", brass:Lerp(Color3.new(1, 1, 1), 0.35), 17, 1, Kit.FontHeavy, 1.5)
	local counts = `Gold {grid.gold} · Silver {grid.silver} · Bronze {grid.bronze}`
	line(
		section,
		`{grid.cells}/{grid.totalCells} variants · {counts} · Colossal {grid.colossal}/{#data.entries}`,
		subtitleColor,
		13,
		2,
		Kit.FontBody,
		nil
	)
	local total = math.min(grid.gridLuck + grid.milestoneLuck, grid.luckCap)
	local luckParts = `tiers +{Format.Percent(grid.gridLuck)}, milestones +{Format.Percent(grid.milestoneLuck)}`
	line(section, `Permanent Luck +{Format.Percent(total)} ({luckParts})`, theme.Good, 13, 3, Kit.Font, nil)
	local titleText = `Title: {grid.title or "none yet"}`
	if grid.nextTitle then
		local goalText = `{grid.nextTitleDescription or ""}, {grid.nextTitleProgress}/{grid.nextTitleGoal}`
		titleText ..= ` · Next: {grid.nextTitle} ({goalText})`
	end
	line(section, titleText, cream, 13, 4, Kit.Font, nil)

	local tierParts: { string } = {}
	for _, tier in MutationIndex.Tiers do
		table.insert(tierParts, `{tier.name} {tier.cells} variants +{Format.Percent(MutationIndex.TierLuck(tier))}`)
	end
	local hint = if compact then "Pick a species below." else "Tap a species for its conditions."
	line(
		section,
		`Per species: {table.concat(tierParts, " · ")} Luck. {hint}`,
		subtitleColor,
		12,
		5,
		Kit.FontBody,
		nil
	)

	if compact then
		local picker = Instance.new("ScrollingFrame")
		picker.Name = "Picker"
		picker.BackgroundTransparency = 1
		picker.BorderSizePixel = 0
		-- PICKER_ROWS rows filled column by column, scrolling sideways: species stay in
		-- roster order (biome, then rarity) reading down each column.
		local pickerGap = 6
		picker.Size = UDim2.new(1, 0, 0, PICKER_ROWS * (Kit.Compact.ButtonHeight + pickerGap))
		picker.CanvasSize = UDim2.new()
		picker.AutomaticCanvasSize = Enum.AutomaticSize.X
		picker.ScrollBarThickness = 3
		picker.ScrollBarImageColor3 = brass
		picker.ScrollingDirection = Enum.ScrollingDirection.X
		picker.LayoutOrder = 6
		picker.Parent = section
		local pickerLayout = Instance.new("UIGridLayout")
		pickerLayout.CellSize = UDim2.fromOffset(PICKER_BUTTON_WIDTH, Kit.Compact.ButtonHeight)
		pickerLayout.CellPadding = UDim2.fromOffset(pickerGap, pickerGap)
		pickerLayout.FillDirection = Enum.FillDirection.Vertical
		pickerLayout.FillDirectionMaxCells = PICKER_ROWS
		pickerLayout.SortOrder = Enum.SortOrder.LayoutOrder
		pickerLayout.Parent = picker
		local selectedEntry: IndexEntry? = nil
		for i, entry in data.entries do
			local selected = entry.id == view.indexSelected
			if selected then
				selectedEntry = entry
			end
			pickerButton(view, picker, entry, i, selected)
		end
		if pickerPosition then
			picker.CanvasPosition = pickerPosition
		end
		if selectedEntry then
			indexDetail(section, selectedEntry, true, 7)
		end
	else
		local rows = Kit.Frame({
			Name = "Grid",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 6,
			Parent = section,
		})
		Kit.List(rows, Enum.FillDirection.Vertical, GRID_GAP)
		for i, entry in data.entries do
			local selected = entry.id == view.indexSelected
			gridRow(view, rows, entry, i * 2, selected)
			if selected then
				indexDetail(rows, entry, false, i * 2 + 1)
			end
		end
	end

	task.defer(function()
		if view.list.Parent then
			view.list.CanvasPosition = listPosition
		end
	end)
end

local function clearMutationIndex(view: View)
	local section = view.indexSection
	if section then
		section:Destroy()
		view.indexSection = nil
	end
	view.indexSignature = ""
end

-- The HUD's per-species Index cards (3D preview or silhouette): the grid replaces them.
local function isIndexSpeciesRow(row: Row): boolean
	local preview = row.preview
	return row.silhouette == true or (preview ~= nil and preview.kind == "Creature")
end

function ManagementPanel.Clear(view: View)
	cancelBulkConfirm(view)
	clearMutationIndex(view)
	for _, card in view.cards do
		card.frame:Destroy()
	end
	table.clear(view.cards)
end

function ManagementPanel.Render(
	view: View,
	tab: string,
	title: string,
	rows: { Row },
	footer: string,
	count: string?,
	capacity: number?
)
	if view.tab ~= tab then
		ManagementPanel.Clear(view)
		view.list.CanvasPosition = Vector2.zero
		if tab == "Backpack" then
			view.backpackGrid.CanvasPosition = Vector2.zero
		end
	end
	view.tab, view.title.Text, view.footer.Text = tab, title, footer
	view.count.Visible = count ~= nil
	view.count.Text = count or ""

	for _, ref in view.tabPills do
		styleControlPill(ref, ref.id == tab)
	end

	-- Index tab: the Mutation Index grid stands in for the HUD's per-species cards.
	local indexData = if tab == "Index" then readIndexData() else nil
	if indexData then
		local kept: { Row } = {}
		for _, row in rows do
			if not isIndexSpeciesRow(row) then
				table.insert(kept, row)
			end
		end
		rows = kept
	end

	local isBackpack = tab == "Backpack"
	view.backpackView.Visible = isBackpack
	view.equipBestButton.Visible = isBackpack
	view.list.Visible = not isBackpack

	if isBackpack then
		renderBackpack(view, rows, capacity)
	else
		for i, row in rows do
			local card = view.cards[i]
			if card and sameAppearance(card.row, row) then
				card.row = row
			elseif card and card.subtitleLabel and row.subtitle ~= nil and sameStructure(card.row, row) then
				card.row = row
				card.subtitleLabel.Text = row.subtitle
			else
				if card then
					card.frame:Destroy()
				end
				view.cards[i] = makeCard(view, row, i)
			end
		end
		for i = #view.cards, #rows + 1, -1 do
			view.cards[i].frame:Destroy()
			table.remove(view.cards, i)
		end
	end

	if indexData then
		-- Leave LayoutOrder INDEX_SECTION_ORDER free under the header card for the grid.
		for i, card in view.cards do
			card.frame.LayoutOrder = if i < INDEX_SECTION_ORDER then i else i + 1
		end
		renderMutationIndex(view, indexData, false)
	elseif view.indexSection then
		clearMutationIndex(view)
	end

	local wasVisible = view.root.Visible
	view.root.Visible = true
	if not wasVisible then
		if view.popTween then
			view.popTween:Cancel()
		end
		view.scale.Scale = 0.93
		local tween = TweenService:Create(view.scale, POP_IN_TWEEN, { Scale = 1 })
		view.popTween = tween
		tween:Play()
	end
end

return ManagementPanel
