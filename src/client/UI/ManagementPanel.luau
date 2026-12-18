--!strict
-- Shared management window on the "lagoon" tokens (reports/Reel It In UI redesign.md):
-- an Abyss body with brass trim, a Driftwood sign header with ribbon wings and brass rope
-- caps, a Coral close button, Deep wells and Shoal cards. There is no in-panel tab strip:
-- the HUD's bottom dock is the one way to switch tabs (so players learn it), and the sign
-- names the open tab. Rarity is the loudest signal: backpack slots, the featured card and
-- rarity rows are painted by Kit.RarityFrame.
-- Buttons take their colour from their job (Sun = Gold, Kelp = go, Lagoon = secondary,
-- Coral = destructive, Robux = paid). Every colour here comes from Kit.Color (UI/Tokens).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Biomes = require(Shared.Config.Biomes)
local Rarities = require(Shared.Config.Rarities)
local Mutations = require(Shared.Config.Mutations)
local MutationIndex = require(Shared.Config.MutationIndex)
local Seasons = require(Shared.Config.Seasons)

local Kit = require(script.Parent.Kit)
local Tokens = require(script.Parent.Tokens)
local ModelPreview = require(script.Parent.ModelPreview)
local MutationIcon = require(script.Parent.MutationIcon)
local ButtonIcon = require(script.Parent.ButtonIcon)
local TitleTag = require(script.Parent.TitleTag)
local PlacePreview = require(script.Parent.PlacePreview)
local ClientState = require(script.Parent.Parent.ClientState)

export type Action = {
	text: string,
	color: Color3?,
	-- The button's job (Tokens.Role). When set it wins over `color`: Robux renders as the
	-- inverted white face with Robux-green text, Pearl as prestige, and so on.
	role: Tokens.Role?,
	disabled: boolean?,
	-- UI/ButtonIcon id drawn left of the label (Place, Lock, Unlock, ShowOff, Sell, ...).
	icon: string?,
	onClick: () -> (),
}
export type Pill = { text: string, color: Color3 }
-- Title preview chip on a Titles row (design px; Kit.AutoScale scales the panel).
local TITLE_PREVIEW_WIDTH = 230
local TITLE_PREVIEW_HEIGHT = 32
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
	-- Optional: the rarity that paints the card frame and earns a tier-name pill. When nil it
	-- is read from a creature preview's species. Never inferred from `color`: a row whose
	-- colour happens to match a rarity (the Rod Shrine) must not show false rarity pips.
	rarity: Types.Rarity?,
	-- Config/Titles id: the card leads with that title's live tag (UI/TitleTag) instead of a
	-- plain title line (the Fish Index Titles list).
	titleTag: string?,
	-- Optional: long explanations behind a DETAILS button (Kit.DetailsButton) under the
	-- subtitle, opened in the panel's Kit.DetailsSheet. Keeps the card to its short lines.
	details: RowDetails?,
	-- Optional: a shorter name for the Backpack's featured card when `title` does not fit at the
	-- Caption floor (a stacked "Void-Touched Golden Albino Abyssal Angler" lost the species to the
	-- ellipsis on phones, studio pass 2). The mutation coins and the multiplier pill stay beside it.
	shortTitle: string?,
}
export type RowDetails = { label: string?, title: string, sections: { Kit.DetailsSection } }
type Rarity = Types.Rarity
type Card = { frame: Frame, row: Row, subtitleLabel: TextLabel? }
type FishSlot = {
	button: TextButton,
	tagLabel: TextLabel,
	badgeLabel: TextLabel,
	lockBadge: TextLabel,
	tierLabel: TextLabel,
	mutationIcon: Frame?,
	tierKey: string,
	mutationKey: string,
	selectRing: Frame?,
	preview: ViewportFrame?,
	previewKey: string,
	row: Row,
}
-- Sort / filter chips.
type PillButtonRef = {
	id: string,
	button: TextButton,
	gradient: UIGradient,
	stroke: UIStroke,
	label: TextLabel,
	-- Ink outline for Foam text on the bright Lagoon face (enabled only while active).
	textStroke: UIStroke,
}
export type View = {
	root: Frame,
	scale: UIScale,
	popTween: Tween?,
	title: TextLabel,
	equipBestButton: TextButton,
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
	bulkSellLabel: TextLabel,
	bulkConfirming: boolean,
	bulkConfirmToken: number,
	bulkCount: number,
	bulkValueText: string,
	sortCycleLabel: TextButton,
	sortPills: { PillButtonRef },
	filterPills: { PillButtonRef },
	-- Phones: the filter chips live in a drop-down strip behind this toggle.
	filterToggle: TextButton?,
	filterRow: Frame,
	-- Backpack nearly full: the rail count chip takes a Coral rim (the one count on screen).
	countAlert: boolean,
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
	detailsSheet: Kit.DetailsSheet?, -- shared "how it works" sheet over the panel (made on first use)
	indexSignature: string,
	indexSelected: string?,
}

local ManagementPanel = {}
local C = Kit.Color
local T = Kit.Tokens
local Motion = T.Motion
local WHITE = Color3.new(1, 1, 1) -- lerp target for highlights; also the base under every UIGradient

-- Panel palette, all derived from the tokens (one job per colour).
local brass = C.Brass -- trim and rivets only: never a control (controls are Lagoon)
local dark = C.Ink -- outlines, text strokes, shadows
local navy = C.Abyss -- panel body
local cream = C.Foam -- primary text
local subtitleColor = C.Mist -- secondary text
local metal = Kit.Theme.Stroke -- neutral rim (a lifted Shoal) for cards without a hue
local wellColor = C.Deep -- inset wells, empty slots
local cardColor = C.Shoal -- raised card base before any tint
local woodDark = C.DriftwoodDark
local bodyTop = C.Abyss:Lerp(C.Shoal, 0.22)
local bodyBottom = C.Abyss:Lerp(C.Ink, 0.4)
local wellRim = C.Deep:Lerp(C.Shoal, 0.55)

-- The Fish Index reads as a logbook page (report: "Fish Index: a logbook"): Foam paper with
-- Ink text inside the Driftwood frame. Hues on paper are darkened toward Ink for contrast.
local paper = C.Foam
local paperRow = C.Foam:Lerp(C.Driftwood, 0.1)
local paperWell = C.Foam:Lerp(C.Driftwood, 0.3)
local paperRim = C.Driftwood:Lerp(C.Foam, 0.35)
local paperText = C.Ink
local paperSubText = C.Ink:Lerp(C.Shoal, 0.55)

-- Text sizes (design px at the 820 px layout). Caption is the floor (Kit.Tokens.Text).
local CAPTION = T.Text.Caption
local BUTTON_TEXT_MAX = 16
-- TextScaled floor when a label would otherwise truncate: the 14 px caption floor, never
-- below it (labels that cannot fit at 14 get more room or shorter text, not smaller type).
local FIT_TEXT_MIN = T.Text.Caption

local function onPaper(color: Color3): Color3
	return color:Lerp(C.Ink, 0.5)
end

-- TextScaled between FIT_TEXT_MIN and maxSize, so a long label shrinks a little instead of
-- truncating or spilling out of its box (it renders at maxSize whenever it fits). At the
-- floor itself there is nothing to scale: the label truncates with an ellipsis instead.
local function fitText(label: GuiObject, maxSize: number)
	if not (label:IsA("TextLabel") or label:IsA("TextButton")) then
		return
	end
	if maxSize <= FIT_TEXT_MIN then
		(label :: any).TextScaled = false
		(label :: any).TextSize = FIT_TEXT_MIN;
		(label :: any).TextTruncate = Enum.TextTruncate.AtEnd
		return
	end
	(label :: any).TextScaled = true
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = maxSize
	constraint.MinTextSize = FIT_TEXT_MIN
	constraint.Parent = label
end

-- "1.14Mg" reads as megagrams: write Gold amounts as "1.14M Gold". Only a number glued to a
-- "g" (optionally after a K/M/B/T/Qa suffix) is rewritten, so weights ("1.25kg") are safe.
local function goldText(text: string): string
	return (string.gsub(text, "(%d[%d,%.]*)(%u?a?)g%f[^%w]", "%1%2 Gold"))
end

-- The rarity that paints a row's frame, if it has one: the row's own `rarity`, else a
-- creature preview's species. (No colour-to-rarity guess: see Row.rarity.)
local function rowRarity(row: Row): Rarity?
	if row.rarity then
		return row.rarity
	end
	local preview = row.preview
	if preview and preview.kind == "Creature" then
		local species = Creatures.ById[preview.id]
		if species then
			return species.rarity
		end
	end
	return nil
end

-- Every mutation on the creature in a row's preview, rarest first (stacking, 2026-12-18);
-- empty for anything unmutated or not a creature.
local function rowMutations(row: Row): { string }
	local preview = row.preview
	if not preview or preview.kind ~= "Creature" then
		return {}
	end
	local list: { string } = {}
	for _, id in Mutations.ListOf({ mutation = preview.mutation or "Normal", mutations = preview.mutations }) do
		table.insert(list, id)
	end
	return list
end

-- Panel geometry in design px (820 px-tall layout). Content starts just under the carved
-- sign: the sign and its rope posts hang to y ~44, the rail's 46 px phone buttons to y ~42.
-- (The in-panel tab strip that used to sit here is gone; the HUD's bottom dock switches
-- tabs.) Phones (iPhone 7: 666x374 at UIScale 0.7, a ~374 px-tall panel) get 46 px tap
-- targets everywhere and one control row: 320 px view = featured 109 + 6 + controls 54 + 6
-- + a 145 px grid (6 padding + a full 68 px row + 8 gap + 57 px of the second row, so the
-- cut-off row says "scroll"). Desktop (520 px panel): a 418 px view, a 182 px grid with two
-- full 74 px rows.
type Layout = {
	listTop: number, -- y of the list (every tab but the Backpack)
	listBottom: number, -- space kept below the list (footer strip)
	backpackTop: number,
	backpackBottom: number, -- space kept below the backpack view
	featuredHeight: number,
	featuredPad: number, -- vertical padding inside the featured card
	controlsHeight: number,
	controlRow: number, -- height of search, bulk sell, sort and filter controls
	chipHeight: number, -- sort / filter chips
	cellHeight: number,
	cellGap: number,
	gridPad: number, -- room around the grid for the selection ring (6 px outside a slot)
	railButton: number, -- EQUIP BEST / back-to-Shop / close button height in the rail
}

local function layoutFor(compact: boolean): Layout
	if compact then
		local tap = Kit.Compact.ButtonHeight
		-- Just under the carved sign (y ~44) and the rail's 46 px buttons (y ~42). Was 99
		-- (45 + a 50 px tab strip + 4) while the panel had its own tab strip.
		local contentTop = 48
		local featuredPad = 6
		return {
			listTop = contentTop,
			listBottom = 46,
			backpackTop = contentTop,
			backpackBottom = 6,
			-- Two 46 px action rows with a 5 px gap inside the padding.
			featuredHeight = tap * 2 + 5 + featuredPad * 2,
			featuredPad = featuredPad,
			controlsHeight = tap + 8,
			controlRow = tap,
			chipHeight = tap,
			cellHeight = 68,
			cellGap = 8,
			gridPad = 6,
			railButton = tap,
		}
	end
	-- Was list 94 / backpack 92 (under a 30 px tab strip at y 56); the sign hangs to y ~44.
	return {
		listTop = 52,
		listBottom = 52,
		backpackTop = 50,
		backpackBottom = 52,
		featuredHeight = 116,
		featuredPad = 8,
		controlsHeight = 108,
		controlRow = 26,
		chipHeight = 20,
		cellHeight = 74,
		cellGap = 8,
		gridPad = 6,
		railButton = 32,
	}
end

-- Kit.RarityFrame when the row has a rarity; otherwise the same named gradient + rim in a
-- neutral Shoal-to-Abyss card, so a later RarityFrame call reuses them.
local function paintFrame(frame: GuiObject, rarity: Rarity?, ink: Color3, tint: number?)
	if rarity then
		Kit.RarityFrame(frame, rarity, { tint = tint or 0.42, pips = false })
		return
	end
	frame.BackgroundColor3 = WHITE
	local gradient = frame:FindFirstChild("RarityTint")
	if not (gradient and gradient:IsA("UIGradient")) then
		local created = Instance.new("UIGradient")
		created.Name = "RarityTint"
		created.Rotation = 90
		created.Parent = frame
		gradient = created
	end
	(gradient :: UIGradient).Color = ColorSequence.new(cardColor:Lerp(ink, 0.22), navy)
	local rim = frame:FindFirstChild("RarityRim")
	if not (rim and rim:IsA("UIStroke")) then
		local created = Instance.new("UIStroke")
		created.Name = "RarityRim"
		created.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		created.Parent = frame
		rim = created
	end
	local rimStroke = rim :: UIStroke
	rimStroke.Thickness = T.Stroke.Rim
	rimStroke.Color = metal:Lerp(ink, 0.6)
	local prismatic = rimStroke:FindFirstChild("Prismatic")
	if prismatic then
		prismatic:Destroy()
	end
end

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
	{ id = "Thermal", label = "Volcanic" },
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

-- Sort / filter chips sit in the Deep well; the active chip is Lagoon with a Foam rim.
local function styleControlPill(ref: PillButtonRef, active: boolean)
	ref.stroke.Thickness = if active then T.Stroke.Rim else T.Stroke.Hairline
	ref.textStroke.Enabled = active
	if active then
		ref.gradient.Color = ColorSequence.new(C.Lagoon:Lerp(WHITE, 0.12), C.LagoonDark)
		ref.stroke.Color = cream
		ref.label.TextColor3 = cream
	else
		ref.gradient.Color = ColorSequence.new(cardColor:Lerp(wellColor, 0.35), wellColor)
		ref.stroke.Color = wellRim
		ref.label.TextColor3 = subtitleColor
	end
end

local function filterLabelFor(mode: FilterMode): string
	for _, opt in FILTER_OPTIONS do
		if opt.id == mode then
			return opt.label
		end
	end
	return "All"
end

-- Phones only: the toggle names the current filter and which way the drop-down will move.
local function refreshFilterToggle(view: View)
	local toggle = view.filterToggle
	if toggle then
		local arrow = if view.filterRow.Visible then "▴" else "▾"
		toggle.Text = `Filter: {filterLabelFor(view.filterMode)} {arrow}`
	end
end

local function setFilterDropdown(view: View, open: boolean)
	if not view.filterToggle then
		return -- desktop: the filter row is always shown
	end
	view.filterRow.Visible = open
	refreshFilterToggle(view)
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
		BackgroundColor3 = WHITE,
		Parent = parent,
	})
	Kit.Corner(frame, T.Radius.S)
	Kit.Gradient(frame, top, bottom)
	Kit.Stroke(frame, rim, thickness or 2)
	return frame
end

local function specKey(spec: ModelPreview.Spec?): string
	if not spec then
		return ""
	end
	local stacked = if spec.mutations then table.concat(spec.mutations, "+") else ""
	return `{spec.kind}:{spec.id}:{spec.mutation or "Normal"}:{stacked}`
end

-- Paint a role onto a button whose text lives in a child label (bulk sell keeps its "Label").
local function paintRoleWithLabel(button: TextButton, label: TextLabel, role: Tokens.Role)
	Kit.SetRole(button, role)
	local style = Tokens.Role(role)
	label.TextColor3 = style.text
	local outline = label:FindFirstChildOfClass("UIStroke")
	if outline then
		outline.Color = style.textStroke
	end
end

-- Bulk sell earns Gold (Sun); the armed confirm is destructive (Coral); nothing to sell is
-- the one Disabled style.
-- Phones get shorter wording so the label fits its 176 px button at the 14 px floor.
local function refreshBulkSellVisual(view: View)
	local button, label = view.bulkSellButton, view.bulkSellLabel
	local compact = Kit.IsCompact()
	local value = goldText(view.bulkValueText)
	if view.bulkCount <= 0 then
		view.bulkConfirming = false
		button.Interactable = false
		paintRoleWithLabel(button, label, "Disabled")
		label.Text = if compact then "Nothing to sell" else "Sell Unlocked (0)"
	elseif view.bulkConfirming then
		button.Interactable = true
		paintRoleWithLabel(button, label, "Coral")
		label.Text = if compact then `Confirm: {value}?` else `Confirm Sell {view.bulkCount} ({value})?`
	else
		button.Interactable = true
		paintRoleWithLabel(button, label, "Sun")
		label.Text = if compact
			then `Sell {view.bulkCount} · {value}`
			else `Sell Unlocked ({view.bulkCount} · {value})`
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
	local layout = layoutFor(compact)
	local featuredHeight = layout.featuredHeight
	-- Phones: one control row (search, filter toggle, sort, bulk sell; the filter chips
	-- drop down over the grid) so the grid keeps at least one full row of fish at 46 px
	-- tap targets; two 46 px rows would leave it a sliver on an iPhone 7.
	local controlsHeight = layout.controlsHeight

	local root = Kit.Frame({
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.495),
		Size = if compact then UDim2.new(0.92, -8, 0.84, -4) else UDim2.new(0.82, -8, 0.70, -4),
		BackgroundColor3 = navy,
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
	Kit.Corner(root, T.Radius.M)
	Kit.Gradient(root, bodyTop, bodyBottom)
	Kit.Trim(root, brass)

	edgePanel(
		root,
		"Inset",
		UDim2.fromOffset(11, 28),
		UDim2.new(1, -22, 1, -40),
		navy:Lerp(C.Shoal, 0.08),
		navy:Lerp(dark, 0.45),
		dark:Lerp(cardColor, 0.45),
		2
	)

	-- Driftwood beam header rail (ZIndex 5 keeps the banner above scrolling cards)
	local rail = edgePanel(
		root,
		"HeaderRail",
		UDim2.fromOffset(10, 2),
		UDim2.new(1, -20, 0, 34),
		C.Driftwood:Lerp(woodDark, 0.25),
		woodDark:Lerp(dark, 0.2),
		woodDark:Lerp(dark, 0.55),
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
			C.Driftwood:Lerp(WHITE, 0.04),
			woodDark:Lerp(C.Driftwood, 0.15),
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
			C.Driftwood:Lerp(woodDark, 0.2),
			woodDark:Lerp(dark, 0.2),
			woodDark:Lerp(dark, 0.45),
			T.Stroke.Hairline
		)
		tailTip.AnchorPoint = Vector2.new(if isLeft then 0 else 1, 0.5)
		tailTip.Active = false
		tailTip.ZIndex = 4

		-- Subtle wood grain line + fold shadow where the wing tucks beneath CarvedSign
		Kit.Frame({
			Name = "WingGrain",
			BackgroundColor3 = C.Driftwood:Lerp(cream, 0.5),
			BackgroundTransparency = 0.76,
			Position = UDim2.fromOffset(5, 9),
			Size = UDim2.new(1, -10, 0, 2),
			Active = false,
			ZIndex = 5,
			Parent = wing,
		})
		Kit.Frame({
			Name = "FoldShadow",
			BackgroundColor3 = dark,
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
		C.Driftwood:Lerp(brass, 0.45),
		woodDark:Lerp(C.Driftwood, 0.3),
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
			col = brass:Lerp(cream, 0.5),
			trans = 0.76,
		},
		{
			name = "GrainGrooveMid",
			pos = UDim2.fromOffset(20, 25),
			size = UDim2.new(0.66, -20, 0, 2),
			col = woodDark:Lerp(dark, 0.3),
			trans = 0.74,
		},
		{
			name = "GrainHighlightLow",
			pos = UDim2.new(0.34, 0, 0, 35),
			size = UDim2.new(0.60, -14, 0, 1),
			col = brass:Lerp(cream, 0.35),
			trans = 0.80,
		},
		{
			name = "GrainShadowBottom",
			pos = UDim2.new(0, 14, 1, -9),
			size = UDim2.new(1, -28, 0, 2),
			col = woodDark:Lerp(dark, 0.4),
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
	Kit.Stroke(ropeInner, woodDark, T.Stroke.Hairline)

	-- Braided brass rope-post caps wrapping the left and right ends of CarvedSign. The
	-- strands carry no stroke of their own (the post's rim outlines the bundle).
	local ropeEdge = woodDark:Lerp(dark, 0.4)
	for _, isLeft in { true, false } do
		local post = Kit.Frame({
			Name = if isLeft then "LeftRopePost" else "RightRopePost",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(if isLeft then 0 else 1, if isLeft then 4 else -4, 0.5, 0),
			Size = UDim2.new(0, 10, 1, 6),
			BackgroundColor3 = WHITE,
			Active = false,
			ZIndex = 8,
			Parent = sign,
		})
		Kit.Corner(post, T.Radius.XS)
		Kit.Gradient(post, brass:Lerp(WHITE, 0.3), C.BrassDark)
		Kit.Stroke(post, ropeEdge, T.Stroke.Hairline)

		for _, isTop in { true, false } do
			local knot = Kit.Frame({
				Name = if isTop then "TopRopeKnot" else "BottomRopeKnot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, if isTop then 0.04 else 0.96),
				Size = UDim2.fromOffset(13, 6),
				BackgroundColor3 = WHITE,
				Active = false,
				ZIndex = 9,
				Parent = post,
			})
			Kit.Corner(knot, 3)
			Kit.Gradient(knot, brass:Lerp(WHITE, 0.4), C.BrassDark:Lerp(brass, 0.2))
			Kit.Stroke(knot, ropeEdge, 1)
		end

		for twistIndex = 1, 4 do
			local strand = Kit.Frame({
				Name = "RopeStrand" .. twistIndex,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.14 + (twistIndex - 1) * 0.24),
				Size = UDim2.fromOffset(11, 5),
				Rotation = if isLeft then -22 else 22,
				BackgroundColor3 = WHITE,
				Active = false,
				ZIndex = 9,
				Parent = post,
			})
			Kit.Corner(strand, 3)
			Kit.Gradient(strand, brass:Lerp(WHITE, 0.45), brass:Lerp(C.BrassDark, 0.6))
		end
	end

	local title = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 23 else T.Text.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = cream,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		ZIndex = 9,
		Parent = sign,
	})
	Kit.TextStroke(title, woodDark:Lerp(dark, 0.5), 2.2)

	-- EQUIP BEST in the Backpack header rail: a "go" action (Kelp).
	local equipBestButton = Kit.RoleButton({
		Name = "EquipBestButton",
		Text = "★ EQUIP BEST",
		TextSize = if compact then CAPTION else CAPTION + 1,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, -1),
		Size = UDim2.fromOffset(120, layout.railButton),
		Visible = false,
		ZIndex = 9,
		Parent = rail,
	}, "Kelp", layout.railButton)

	local count = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = CAPTION + 1,
		TextColor3 = cream,
		TextWrapped = false,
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
	Kit.Stroke(count, brass, T.Stroke.Hairline)

	-- One close style everywhere: Kit.CloseButton (Coral, drawn cross), top-right.
	local closeSize = if compact then Kit.Compact.ButtonHeight else 40
	local dismiss = Kit.CloseButton({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 4, 0.5, -2),
		Size = UDim2.fromOffset(closeSize, closeSize),
		ZIndex = 9,
		Parent = rail,
	}, closeSize)
	dismiss.Activated:Connect(close)

	-- No tab strip under the sign: the content starts right below it (see layoutFor).
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(20, layout.listTop)
	list.Size = UDim2.new(1, -40, 1, -(layout.listTop + layout.listBottom))
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 5
	list.ScrollBarImageColor3 = C.Lagoon -- a scrollbar is a control: never Brass
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ZIndex = 4
	list.Parent = root
	Kit.List(list, Enum.FillDirection.Vertical, 10)
	Kit.Padding(list, 10, 10)

	-- Dedicated Backpack container: Featured Inspector Card on top + Search/Sort/Filter + Caught-Fish Grid below
	local backpackView = Kit.Frame({
		Name = "BackpackView",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, layout.backpackTop),
		Size = UDim2.new(1, -40, 1, -(layout.backpackTop + layout.backpackBottom)),
		Visible = false,
		ZIndex = 4,
		Parent = root,
	})

	local featuredCard = Kit.Frame({
		Name = "FeaturedCard",
		BackgroundColor3 = WHITE,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, featuredHeight),
		ZIndex = 4,
		Parent = backpackView,
	})
	Kit.Corner(featuredCard, T.Radius.M)

	-- Search, Capacity/Summary, Bulk Sell, Sort & Filter Bar directly above the Backpack grid
	local controlsBar = Kit.Frame({
		Name = "SortFilterBar",
		BackgroundColor3 = wellColor,
		BackgroundTransparency = 0.1,
		Position = UDim2.fromOffset(0, featuredHeight + 6),
		Size = UDim2.new(1, 0, 0, controlsHeight),
		ZIndex = 4,
		Parent = backpackView,
	})
	Kit.Corner(controlsBar, T.Radius.S)
	Kit.Stroke(controlsBar, wellRim, T.Stroke.Hairline)

	-- Row 1: Live Search Input (left) + 2-Click Confirmed Bulk Sell Button (right). The bulk
	-- button is wide enough for "Sell Unlocked (12 · 1.14M Gold)" at the 14 px caption floor
	-- (phones use the shorter "Sell 12 · 1.14M Gold"). Phones also put the filter toggle and
	-- the sort cycle on this row, every control a full 46 px tall.
	local rowHeight = layout.controlRow
	local bulkButtonWidth = if compact then 176 else 264
	local compactSortWidth = if compact then 140 else 0
	local filterToggleWidth = if compact then 150 else 0
	local rightCluster = bulkButtonWidth + 6 + (if compact then compactSortWidth + 6 + filterToggleWidth + 6 else 0)
	local searchRow = Kit.Frame({
		Name = "SearchRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, rowHeight),
		ZIndex = 5,
		Parent = controlsBar,
	})

	local searchWell = Kit.Frame({
		Name = "SearchWell",
		BackgroundColor3 = dark:Lerp(wellColor, 0.4),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -rightCluster, 1, 0),
		ZIndex = 5,
		Parent = searchRow,
	})
	Kit.Corner(searchWell, 6)
	Kit.Stroke(searchWell, wellRim, T.Stroke.Hairline)

	local clearWidth = if compact then 40 else 20
	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchInput"
	searchBox.BackgroundTransparency = 1
	searchBox.BorderSizePixel = 0
	searchBox.ClearTextOnFocus = false
	searchBox.Font = Kit.FontBody
	searchBox.Text = ""
	searchBox.PlaceholderText = if compact then "Search..." else "Search fish or mutation..."
	searchBox.PlaceholderColor3 = subtitleColor:Lerp(wellColor, 0.35)
	searchBox.TextColor3 = cream
	searchBox.TextSize = CAPTION
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.TextTruncate = Enum.TextTruncate.AtEnd
	searchBox.Position = UDim2.fromOffset(8, 0)
	searchBox.Size = UDim2.new(1, -(clearWidth + 10), 1, 0)
	searchBox.ZIndex = 6
	searchBox.Parent = searchWell

	local searchClearButton = Kit.Button({
		Name = "ClearSearch",
		Text = "×",
		Font = Kit.FontHeavy,
		TextSize = if compact then 22 else 15,
		TextColor3 = subtitleColor,
		BackgroundColor3 = cardColor,
		-- Phones: the whole right end of the 46 px well is the tap target.
		BackgroundTransparency = if compact then 1 else 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -3, 0.5, 0),
		Size = if compact then UDim2.new(0, clearWidth, 1, 0) else UDim2.fromOffset(clearWidth, 20),
		Visible = false,
		ZIndex = 7,
		Parent = searchWell,
	})
	Kit.Corner(searchClearButton, 5)

	-- Bulk sell keeps its "Label" child; refreshBulkSellVisual repaints the role (Sun / Coral
	-- confirm / Disabled). The role's lip padding lifts the label off the lip band.
	local bulkSellButton = Kit.RoleButton({
		Name = "BulkSellButton",
		Text = "",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(bulkButtonWidth, rowHeight),
		ZIndex = 5,
		Parent = searchRow,
	}, "Disabled", rowHeight)
	local bulkSellLabel = Kit.Label({
		Name = "Label",
		Text = "Sell Unlocked (0)",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = subtitleColor,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -12, 1, 0),
		ZIndex = 6,
		Parent = bulkSellButton,
	})
	fitText(bulkSellLabel, CAPTION)
	Kit.TextStroke(bulkSellLabel, dark, 1.1)

	-- Row 2 (desktop): Contextual Summary Strip. The backpack count lives only in the header
	-- rail chip, so the capacity pill is kept (other code finds it) but never shown.
	local summaryRow = Kit.Frame({
		Name = "SummaryRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 34),
		Size = UDim2.new(1, -12, 0, 20),
		Visible = not compact,
		ZIndex = 5,
		Parent = controlsBar,
	})

	local capPill = Kit.Frame({
		Name = "CapacityPill",
		BackgroundColor3 = dark,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(58, 18),
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 5,
		Parent = summaryRow,
	})
	local capCorner = Instance.new("UICorner")
	capCorner.CornerRadius = UDim.new(0.5, 0)
	capCorner.Parent = capPill

	local capacityPillFill = Kit.Frame({
		Name = "Fill",
		BackgroundColor3 = C.Lagoon,
		Size = UDim2.fromScale(0, 1),
		Visible = false,
		ZIndex = 5,
		Parent = capPill,
	})

	local capacityPillLabel = Kit.Label({
		Name = "Text",
		Text = "0/30",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = capPill,
	})

	local summaryLabel = Kit.Label({
		Name = "SummaryLabel",
		Text = "0 Locked · 0 Gold",
		Font = Kit.FontBody,
		TextSize = CAPTION,
		TextColor3 = subtitleColor,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -4, 1, 0),
		Visible = not compact,
		ZIndex = 5,
		Parent = summaryRow,
	})

	-- Row 3 (desktop): Sort cycle button + quick sort pills (on phones the cycle button sits
	-- on Row 1 and the pills are not shown: the cycle covers every sort).
	local sortRow = Kit.Frame({
		Name = "SortRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 58),
		Size = UDim2.new(1, -12, 0, 22),
		Visible = not compact,
		ZIndex = 5,
		Parent = controlsBar,
	})

	-- Sorting is navigation, not an economy action: a Lagoon button. Wide enough for
	-- "SORT: Sell Price" at the 14 px floor.
	local sortCycleWidth = if compact then compactSortWidth else 144
	local sortCycleBtn = Kit.RoleButton({
		Name = "SortCycleButton",
		Text = "SORT: Best $/s",
		TextSize = CAPTION,
		TextWrapped = false,
		AnchorPoint = if compact then Vector2.new(1, 0) else Vector2.new(0, 0),
		Position = if compact then UDim2.new(1, -(bulkButtonWidth + 6), 0, 0) else UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(sortCycleWidth, if compact then rowHeight else 22),
		ZIndex = 5,
		Parent = if compact then searchRow else sortRow,
	}, "Lagoon", rowHeight)
	fitText(sortCycleBtn, CAPTION)
	local sortCycleLabel = sortCycleBtn

	local sortScroll = Instance.new("ScrollingFrame")
	sortScroll.Name = "SortPills"
	sortScroll.BackgroundTransparency = 1
	sortScroll.BorderSizePixel = 0
	sortScroll.Position = UDim2.fromOffset(sortCycleWidth + 6, 0)
	sortScroll.Size = UDim2.new(1, -(sortCycleWidth + 6), 1, 0)
	sortScroll.CanvasSize = UDim2.fromOffset(0, 0)
	sortScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	sortScroll.ScrollBarThickness = 0
	sortScroll.ScrollingDirection = Enum.ScrollingDirection.X
	sortScroll.ZIndex = 5
	sortScroll.Parent = sortRow
	local sortLayout = Kit.List(sortScroll, Enum.FillDirection.Horizontal, 4)
	sortLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	-- Phones: one Lagoon "Filter" toggle on Row 1; the chips drop down over the top of the
	-- grid (a sideways-scrolling strip of 46 px chips) and fold away once one is picked.
	local filterToggle: TextButton? = nil
	if compact then
		local toggle = Kit.RoleButton({
			Name = "FilterToggle",
			Text = "Filter: All ▾",
			TextSize = CAPTION,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -(bulkButtonWidth + 6 + compactSortWidth + 6), 0, 0),
			Size = UDim2.fromOffset(filterToggleWidth, rowHeight),
			ZIndex = 5,
			Parent = searchRow,
		}, "Lagoon", rowHeight)
		fitText(toggle, CAPTION)
		filterToggle = toggle
	end

	-- Row 4 (desktop): Filter pills. On phones the same row is the drop-down strip.
	local filterRow = Kit.Frame({
		Name = "FilterRow",
		BackgroundColor3 = wellColor,
		BackgroundTransparency = if compact then 0.04 else 1,
		Position = if compact
			then UDim2.fromOffset(0, featuredHeight + 6 + controlsHeight + 2)
			else UDim2.fromOffset(6, 83),
		Size = if compact then UDim2.new(1, 0, 0, layout.chipHeight + 8) else UDim2.new(1, -12, 0, 22),
		Visible = not compact,
		ZIndex = if compact then 8 else 5,
		Parent = if compact then backpackView else controlsBar,
	})
	if compact then
		Kit.Corner(filterRow, T.Radius.S)
		Kit.Stroke(filterRow, wellRim, T.Stroke.Rim)
	end

	local filterLabelWidth = if compact then 0 else 58
	Kit.Label({
		Text = "FILTER",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = subtitleColor,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.fromOffset(54, 22),
		Visible = not compact,
		ZIndex = 5,
		Parent = filterRow,
	})

	local filterScroll = Instance.new("ScrollingFrame")
	filterScroll.Name = "FilterPills"
	filterScroll.BackgroundTransparency = 1
	filterScroll.BorderSizePixel = 0
	filterScroll.Position = if compact then UDim2.fromOffset(4, 4) else UDim2.fromOffset(filterLabelWidth, 0)
	filterScroll.Size = if compact then UDim2.new(1, -8, 1, -8) else UDim2.new(1, -filterLabelWidth, 1, 0)
	filterScroll.CanvasSize = UDim2.fromOffset(0, 0)
	filterScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterScroll.ScrollBarThickness = 0
	filterScroll.ScrollingDirection = Enum.ScrollingDirection.X
	filterScroll.ZIndex = if compact then 8 else 5
	filterScroll.Parent = filterRow
	local filterLayout = Kit.List(filterScroll, Enum.FillDirection.Horizontal, if compact then 6 else 4)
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
	backpackGrid.ScrollBarImageColor3 = C.Lagoon
	backpackGrid.ScrollingDirection = Enum.ScrollingDirection.Y
	backpackGrid.ZIndex = 4
	backpackGrid.Parent = backpackView
	-- Room for the selection ring, which sits 6 px outside a slot.
	Kit.Padding(backpackGrid, layout.gridPad, layout.gridPad)

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(if compact then 1 / 5 else 1 / 6, -layout.cellGap, 0, layout.cellHeight)
	gridLayout.CellPadding = UDim2.fromOffset(layout.cellGap, layout.cellGap)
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
	Kit.Corner(footerBar, T.Radius.S)
	Kit.Stroke(footerBar, wellRim, 1)
	local footer = Kit.Label({
		Text = "",
		Font = Kit.FontBody,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, 0),
		ZIndex = 5,
		Parent = footerBar,
	})

	local sortPills: { PillButtonRef } = {}
	local filterPills: { PillButtonRef } = {}

	local view: View = {
		root = root,
		scale = rootScale,
		popTween = nil,
		title = title,
		equipBestButton = equipBestButton,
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
		bulkSellLabel = bulkSellLabel,
		bulkConfirming = false,
		bulkConfirmToken = 0,
		bulkCount = 0,
		bulkValueText = "0 Gold",
		sortCycleLabel = sortCycleLabel,
		sortPills = sortPills,
		filterPills = filterPills,
		filterToggle = filterToggle,
		filterRow = filterRow,
		countAlert = false,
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
		detailsSheet = nil,
		indexSignature = "",
		indexSelected = nil,
	}

	local function makeControlPill(
		parent: Instance,
		id: string,
		text: string,
		order: number,
		onClick: () -> ()
	): PillButtonRef
		-- Phones: every chip is a full 46 px tap target (Kit.Compact.ButtonHeight).
		local chipHeight = layout.chipHeight
		local btn = Kit.Button({
			Name = "Pill_" .. id,
			Text = "",
			BackgroundColor3 = WHITE,
			Size = UDim2.fromOffset(0, chipHeight),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			ZIndex = 5,
			Parent = parent,
		})
		local corner = btn:FindFirstChildOfClass("UICorner")
		if corner then
			corner.CornerRadius = UDim.new(0.5, 0) -- chips are pills
		end
		local grad = Kit.Gradient(btn, cardColor, wellColor)
		local stroke = Kit.Stroke(btn, wellRim, T.Stroke.Hairline)
		Kit.Padding(btn, if compact then 14 else 9, 0)
		local lbl = Kit.Label({
			Text = text,
			Font = Kit.FontHeavy,
			TextSize = CAPTION,
			TextColor3 = subtitleColor,
			TextWrapped = false,
			Size = UDim2.fromOffset(0, chipHeight),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = btn.ZIndex + 1,
			Parent = btn,
		})
		-- Foam on the active chip's Lagoon face needs an Ink outline; idle chips do not.
		local textStroke = Kit.TextStroke(lbl, dark, 1)
		textStroke.Enabled = false
		btn.Activated:Connect(onClick)
		return {
			id = id,
			button = btn,
			gradient = grad,
			stroke = stroke,
			label = lbl,
			textStroke = textStroke,
		}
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
			-- Phones: picking a chip folds the drop-down away so the grid shows the result.
			setFilterDropdown(view, false)
			if view.filterMode ~= mode then
				cancelBulkConfirm(view)
				view.filterMode = mode
				for _, ref in view.filterPills do
					styleControlPill(ref, ref.id == mode)
				end
				refreshFilterToggle(view)
				if view.backpackHandlers then
					view.backpackHandlers.onFilterChanged(mode)
				end
			end
		end)
		styleControlPill(pill, mode == view.filterMode)
		table.insert(filterPills, pill)
	end

	if filterToggle then
		filterToggle.Activated:Connect(function()
			setFilterDropdown(view, not view.filterRow.Visible)
		end)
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
	refreshFilterToggle(view)
end

function ManagementPanel.SetBackpackSummary(view: View, summary: BackpackSummary)
	local ratio = if summary.capacity > 0 then math.clamp(summary.totalCount / summary.capacity, 0, 1) else 0
	view.capacityPillLabel.Text = `{summary.totalCount}/{summary.capacity}`
	view.capacityPillFill.Visible = ratio > 0
	view.capacityPillFill.Size = UDim2.fromScale(ratio, 1)
	-- Coral only when nearly full (an alert); Lagoon otherwise. Not Sun: capacity is not Gold.
	view.capacityPillFill.BackgroundColor3 = if ratio >= 0.95
		then C.Coral
		elseif ratio >= 0.75 then C.Lagoon:Lerp(C.Coral, 0.35)
		else C.Lagoon:Lerp(navy, 0.25)
	-- The count ("4/30") is shown once, in the header rail chip, which takes the Coral alert
	-- when the backpack is nearly full; the summary strip drops its leading "N fish".
	view.countAlert = ratio >= 0.95
	view.summaryLabel.Text = goldText((string.gsub(summary.summaryText, "^%d+ fish%s*·%s*", "")))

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
		or a.titleTag ~= b.titleTag
		or (a.details == nil) ~= (b.details == nil)
		or (a.details and a.details.label) ~= (b.details and b.details.label)
	then
		return false
	end
	local ap, bp = a.preview, b.preview
	if ap and bp then
		if ap.kind ~= bp.kind or ap.id ~= bp.id or ap.mutation ~= bp.mutation or specKey(ap) ~= specKey(bp) then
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
		if
			button.text ~= ba[i].text
			or button.color ~= ba[i].color
			or button.role ~= ba[i].role
			or button.disabled ~= ba[i].disabled
			or button.icon ~= ba[i].icon
		then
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

-- Ink or Foam, whichever reads on a solid fill of this colour.
local function textOn(fill: Color3): Color3
	local luminance = 0.2126 * fill.R + 0.7152 * fill.G + 0.0722 * fill.B
	return if luminance > 0.55 then dark else cream
end

-- Item counts ride on the Kit badge (an Ink-edged pill on the art's corner). A count is
-- inventory, not an alert, so it keeps the row builder's colour; Coral only when none is given.
local function attachCountBadge(housing: Frame, row: Row)
	if not row.countBadge or row.countBadge == "" then
		return
	end
	local badge = Kit.Badge(housing, row.countBadge)
	badge.Name = "CountBadge"
	badge.AnchorPoint = Vector2.new(1, 1)
	badge.Position = UDim2.new(1, -2, 1, -2)
	local tint = row.countBadgeColor
	if tint then
		badge.BackgroundColor3 = tint
		badge.TextColor3 = textOn(tint)
	end
end

local function thumbnail(parent: Frame, row: Row, size: number, tint: Color3, spin: boolean?)
	if row.silhouette then
		local housing = edgePanel(
			parent,
			"Art",
			UDim2.fromOffset(4, 0),
			UDim2.fromOffset(size, size),
			wellColor,
			dark:Lerp(wellColor, 0.4),
			wellRim,
			2
		)
		Kit.Label({
			Text = "?",
			Font = Kit.FontHeavy,
			TextSize = 30,
			TextColor3 = subtitleColor:Lerp(wellColor, 0.45),
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = housing,
		})
		attachCountBadge(housing, row)
		return
	end

	local housing = edgePanel(
		parent,
		"Art",
		UDim2.fromOffset(4, 0),
		UDim2.fromOffset(size, size),
		wellColor:Lerp(tint, 0.35),
		dark:Lerp(wellColor, 0.3),
		tint:Lerp(WHITE, 0.2),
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
		if (spin or row.spinPreview) and row.preview and art:IsA("ViewportFrame") and not Kit.ReducedMotion() then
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
	Kit.Pill({
		Name = "Pill_" .. order,
		Text = text,
		Size = UDim2.fromOffset(0, 20),
		LayoutOrder = order,
		Parent = parent,
	}, color)
end

-- Trim spaces and stray separators (" · ", " • ", " | ", " - ") from both ends.
local function trimSeparators(text: string): string
	local separators = { "·", "•", "|", "-" }
	local changed = true
	while changed do
		changed = false
		text = string.match(text, "^%s*(.-)%s*$") or text
		for _, sep in separators do
			if string.sub(text, 1, #sep) == sep then
				text = string.sub(text, #sep + 1)
				changed = true
			end
			if #text >= #sep and string.sub(text, -#sep) == sep then
				text = string.sub(text, 1, #text - #sep)
				changed = true
			end
		end
	end
	return text
end

-- The row's own pill without a bracketed rarity name ("[Mythic] · Storm-Charged" ->
-- "Storm-Charged"): the rarity has its own pill now, so it is never said twice.
local function qualityWithoutRarity(quality: string, rarity: Rarity): string
	local plain = string.gsub(quality, "%[" .. rarity .. "%]", "")
	return trimSeparators(plain)
end

-- Rarity first, as a tier-name pill in the rarity colour (rarity never rests on colour alone),
-- then the mutation icon, the row's own pill (mutation / Colossal) and extra pills. The rarity
-- pip bar that used to lead the strip is gone (2026-12-15): the name pill and the card frame
-- already carry the tier, and the mutation icon took its place.
local function pillsStrip(
	parent: Frame,
	quality: string?,
	baseColor: Color3,
	extraPills: { Pill }?,
	order: number,
	rarity: Rarity?,
	mutations: { string }?
)
	local wrap = Instance.new("ScrollingFrame")
	wrap.Name = "PillsWrap"
	wrap.BackgroundTransparency = 1
	wrap.BorderSizePixel = 0
	wrap.Size = UDim2.new(1, 0, 0, 22)
	wrap.CanvasSize = UDim2.new()
	wrap.AutomaticCanvasSize = Enum.AutomaticSize.X
	wrap.ScrollBarThickness = 0
	wrap.ScrollingDirection = Enum.ScrollingDirection.X
	wrap.LayoutOrder = order
	wrap.Parent = parent
	local layout = Kit.List(wrap, Enum.FillDirection.Horizontal, 5)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local tag = quality
	if rarity then
		Kit.Pill({
			Name = "RarityPill",
			Text = rarity,
			Font = Kit.FontHeavy,
			Size = UDim2.fromOffset(0, 20),
			LayoutOrder = 0,
			Parent = wrap,
		}, Kit.RarityColor(rarity))
		if tag then
			tag = qualityWithoutRarity(tag, rarity)
		end
	end
	local nextIdx = 0
	-- One icon per mutation (stacking): the strip scrolls sideways, so a full stack fits.
	local mutationList: { string } = mutations or {}
	for _, id in mutationList do
		local icon = MutationIcon.Create(id, 20, wrap.ZIndex)
		if icon then
			nextIdx += 1
			icon.LayoutOrder = nextIdx
			icon.Parent = wrap
		end
	end
	if tag and tag ~= "" then
		nextIdx += 1
		-- The tag is a mutation / Colossal mark, not the rarity: a neutral Lagoon pill
		-- unless the row has no rarity (then the row's own colour, as before).
		addSinglePill(wrap, tag, if rarity then C.Lagoon else baseColor, nextIdx)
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
	local bar = Kit.ProgressBar({
		Name = "ProgressBar",
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = order,
		Parent = parent,
	}, fillColor)
	-- Cards are rebuilt when the value changes, so the bar starts at its value.
	bar.set(fraction, true)

	local label = Kit.Label({
		Text = spec.label or `{spec.current}/{spec.max}`,
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = bar.frame.ZIndex + 1,
		Parent = bar.frame,
	})
	fitText(label, CAPTION)
	Kit.TextStroke(label, dark, 1.2)
end

-- Which role paints an action. An explicit `role` wins. Otherwise it is read from the colour
-- the row builder chose (legacy Kit.Theme colours now equal the tokens): Brass (Odds, Unlock)
-- is secondary / info, so Lagoon. Anything else (Shoal "already done" toggles, a custom hue)
-- is lip-painted in its own colour by Kit.ActionButton.
local function actionRole(spec: Action): (Tokens.Role?, Color3?)
	if spec.disabled == true then
		return "Disabled", nil
	end
	if spec.role then
		return spec.role, nil
	end
	local color = spec.color
	if color == nil or color == C.Lagoon or color == C.Brass then
		return "Lagoon", nil
	elseif color == C.Sun then
		return "Sun", nil
	elseif color == C.Kelp then
		return "Kelp", nil
	elseif color == C.Coral then
		return "Coral", nil
	elseif color == C.Pearl then
		return "Pearl", nil
	elseif color == C.RobuxText or color == C.RobuxFace then
		return "Robux", nil
	elseif color == C.Driftwood then
		return "Driftwood", nil
	end
	return nil, color
end

local function createActionButton(
	parent: Instance,
	index: number,
	spec: Action,
	size: UDim2,
	getAction: () -> Action?,
	compactHeight: number?
): TextButton
	local isDisabled = spec.disabled == true
	local role: Tokens.Role?, hue: Color3? = actionRole(spec)
	local props: { [string]: any } = {
		Name = "Button" .. index,
		Text = spec.text,
		TextSize = BUTTON_TEXT_MAX,
		TextWrapped = false,
		Interactable = not isDisabled,
		Size = size,
		LayoutOrder = index,
		Parent = parent,
	}
	local button = if role
		then Kit.RoleButton(props, role, compactHeight)
		else Kit.ActionButton(props, hue, compactHeight)
	fitText(button, BUTTON_TEXT_MAX)
	local lipPadding = button:FindFirstChild("LipPadding")
	if lipPadding and lipPadding:IsA("UIPadding") then
		lipPadding.PaddingLeft = UDim.new(0, T.Space.XS)
		lipPadding.PaddingRight = UDim.new(0, T.Space.XS)
	end
	if spec.icon then
		ButtonIcon.Attach(button, spec.icon)
	end

	button.Activated:Connect(function()
		local action = getAction()
		if action and not action.disabled then
			action.onClick()
		end
	end)
	return button
end

-- A row with nothing but a title is a section header (the Robux Store's "Membership",
-- "Pond passes", ...).
local function isSectionHeader(row: Row): boolean
	local buttons = row.buttons
	local pills = row.pills
	return row.subtitle == nil
		and (buttons == nil or #buttons == 0)
		and (pills == nil or #pills == 0)
		and row.preview == nil
		and row.landmark == nil
		and row.silhouette ~= true
		and row.progress == nil
		and row.rarity == nil
		and (row.quality == nil or row.quality == "")
		and (row.highlight == nil or row.highlight == "")
		and (row.countBadge == nil or row.countBadge == "")
end

-- Section headers are flat Foam type over a thin Brass rule (trim), never a filled bar: a
-- filled bar read as a disabled button.
local function makeSectionHeader(view: View, row: Row, index: number): Card
	local frame = Kit.Frame({
		Name = "Row" .. index,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 32),
		LayoutOrder = index,
		Parent = view.list,
	})
	Kit.Label({
		Name = "SectionTitle",
		Text = row.title,
		Font = Kit.FontHeavy,
		TextSize = T.Text.Body,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, -7),
		Parent = frame,
	})
	Kit.Frame({
		Name = "Rule",
		BackgroundColor3 = brass,
		BackgroundTransparency = 0.25,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 2),
		Active = false,
		Parent = frame,
	})
	return { frame = frame, row = row, subtitleLabel = nil }
end

local function makeCard(view: View, row: Row, index: number): Card
	if isSectionHeader(row) then
		return makeSectionHeader(view, row, index)
	end
	local compact = Kit.IsCompact()
	local side = view.tab == "Travel"
	local sideWidth = 96
	local height = if compact then Kit.Compact.ButtonHeight else 32
	local gap = 8
	local artSize = if view.tab == "Shop" then 76 else 60
	local hasArt = row.preview ~= nil or row.landmark ~= nil or row.silhouette == true
	local ink = row.color or metal
	local rarity: Rarity? = rowRarity(row)
	local highlighted = row.highlight ~= nil and row.highlight ~= ""
	-- Sun frames only rows whose own colour is Sun (Gold deals, claimables). A highlight
	-- ("READY") speaks in the row's own accent, so prestige never borrows Gold's colour.
	local isGoldCard = ink == C.Sun
	local isRobux = ink == C.RobuxText

	local frame = Kit.Frame({
		Name = "Row" .. index,
		BackgroundColor3 = WHITE,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = index,
		Parent = view.list,
	})
	Kit.Corner(frame, T.Radius.M)
	if rarity and not isGoldCard then
		-- Rods and pond creatures: the rarity owns the frame.
		paintFrame(frame, rarity, ink)
	else
		local top = if isGoldCard
			then cardColor:Lerp(C.Sun, 0.3)
			elseif isRobux then cardColor:Lerp(C.RobuxFace, 0.22)
			else cardColor:Lerp(ink, 0.2)
		local rim = if isGoldCard
			then C.Sun
			elseif isRobux then C.RobuxFace
			elseif highlighted then ink:Lerp(WHITE, 0.2)
			else metal:Lerp(ink, 0.6)
		Kit.Gradient(frame, top, navy)
		Kit.Stroke(frame, rim, if isGoldCard or highlighted then T.Stroke.Rim else 2)
	end
	Kit.Padding(frame, 12, 10)

	-- Rarity / accent bar on the left edge
	local accentBar = Kit.Frame({
		Name = "AccentBar",
		BackgroundColor3 = if isRobux then C.RobuxText else ink,
		Position = UDim2.fromOffset(-7, 0),
		Size = UDim2.new(0, 3, 1, 0),
		Parent = frame,
	})
	Kit.Corner(accentBar, 2)

	if highlighted then
		local ribbonColor = if ink == metal then C.Lagoon else ink
		local ribbon = Kit.Label({
			Name = "HighlightRibbon",
			Text = row.highlight,
			Font = Kit.FontHeavy,
			TextSize = CAPTION,
			TextColor3 = textOn(ribbonColor),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, -2),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = ribbonColor,
			BackgroundTransparency = 0,
			ZIndex = 6,
			Parent = frame,
		})
		Kit.Corner(ribbon, T.Radius.XS + 1)
		Kit.Padding(ribbon, 8, 1)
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
	local tagArt = if row.titleTag then TitleTag.Create(row.titleTag, 3) else nil
	if tagArt then
		-- The title as players will see it over your head, effects and all.
		local holder = Kit.Frame({
			Name = "TitlePreview",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(TITLE_PREVIEW_WIDTH, TITLE_PREVIEW_HEIGHT),
			LayoutOrder = 1,
			Parent = copy,
		})
		tagArt.Parent = holder
	else
		line(copy, row.title, ink:Lerp(WHITE, 0.45), T.Text.Body, 1, Kit.FontHeavy, 1.5)
	end
	if rarity or row.quality or (row.pills and #row.pills > 0) then
		pillsStrip(copy, row.quality, ink, row.pills, 2, rarity, rowMutations(row))
	end
	if row.progress then
		progressBar(copy, row.progress, ink, 3)
	end
	if row.subtitle then
		card.subtitleLabel = line(copy, row.subtitle, subtitleColor, CAPTION, 4, Kit.FontBody, nil)
	end
	local rowDetails = row.details
	if rowDetails then
		local detailsButton = Kit.DetailsButton({ LayoutOrder = 5, Parent = copy }, rowDetails.label)
		detailsButton.Activated:Connect(function()
			-- Read the card's current row: a refresh can swap in new figures without a rebuild.
			local current = card.row.details or rowDetails
			local existing = view.detailsSheet
			local sheet: Kit.DetailsSheet = if existing then existing else Kit.DetailsSheet(view.root)
			view.detailsSheet = sheet
			sheet.Open(current.title, current.sections)
		end)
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
			end, height)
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
	local layout = layoutFor(compact)
	local featuredHeight = layout.featuredHeight
	local featuredPad = layout.featuredPad
	card.Size = UDim2.new(1, 0, 0, featuredHeight)

	if not selectedRow then
		Kit.Gradient(card, wellColor, navy:Lerp(dark, 0.3))
		Kit.Stroke(card, wellRim, 2)
		local emptyLabel = Kit.Label({
			Name = "EmptyLabel",
			Text = emptyMsg,
			Font = Kit.FontBody,
			TextSize = CAPTION,
			TextColor3 = subtitleColor,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(18, 0),
			Size = UDim2.new(1, -36, 1, 0),
			Parent = card,
		})
		emptyLabel.TextYAlignment = Enum.TextYAlignment.Center
		return
	end

	-- The featured card is the loudest rarity surface: tint ~45% at the top, rarity rim,
	-- prismatic for Mythic; the pips and the rarity-name pill sit below the name.
	local ink = selectedRow.color or metal
	local rarity: Rarity? = rowRarity(selectedRow)
	paintFrame(card, rarity, ink, 0.45)
	-- Phones: a little less vertical padding so two 46 px action rows fit the card.
	Kit.Padding(card, 10, featuredPad)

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
		wellColor:Lerp(ink, 0.4),
		dark:Lerp(wellColor, 0.3),
		ink:Lerp(WHITE, 0.25),
		2
	)
	housing.AnchorPoint = Vector2.new(0, 0.5)
	Kit.Gloss(housing)
	if selectedRow.preview then
		local art = ModelPreview.Create(selectedRow.preview)
		art.Position = UDim2.fromOffset(3, 3)
		art.Size = UDim2.new(1, -6, 1, -6)
		art.Parent = housing
		-- The one living portrait in the backpack (still under reduced motion).
		ModelPreview.SetSpin(art, not Kit.ReducedMotion())
	end

	local actions: { Action } = selectedRow.buttons or {}
	-- Phones: two columns from three actions up, so every button gets a full 46 px row
	-- (three stacked rows would not fit the card).
	local useTwoCol = #actions >= 4 or (compact and #actions >= 3)
	-- 216 wide on phones too, so "Sell 1.14M Gold" fits a half-width button at the floor.
	local buttonWidth = if useTwoCol then 216 else 112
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
		TextColor3 = ink:Lerp(WHITE, 0.55),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, if compact then 20 else 23),
		LayoutOrder = 1,
		Parent = details,
	})
	fitText(nameLabel, if compact then 18 else 21)
	Kit.TextStroke(nameLabel, dark, 1.6)
	local shortTitle = selectedRow.shortTitle
	if shortTitle and shortTitle ~= selectedRow.title then
		-- TextFits is known once the label has been laid out at its final width.
		task.delay(0, function()
			if nameLabel.Parent and not nameLabel.TextFits then
				nameLabel.Text = shortTitle
			end
		end)
	end

	if rarity or selectedRow.quality or (selectedRow.pills and #selectedRow.pills > 0) then
		pillsStrip(details, selectedRow.quality, ink, selectedRow.pills, 2, rarity, rowMutations(selectedRow))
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
				TextSize = CAPTION,
				TextColor3 = cream,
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
				TextSize = CAPTION,
				TextColor3 = C.Sun, -- Gold income: Sun's one job
				TextWrapped = false,
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = 2,
				Parent = statsRow,
			})
			Kit.TextStroke(incomeLabel, dark, 1.2)
		else
			line(details, selectedRow.subtitle, subtitleColor, CAPTION, 3, Kit.Font, nil)
		end
	end

	-- Contextual decision note (Pond Upgrade comparison or Lock protection)
	if selectedRow.contextNote and selectedRow.contextNote ~= "" then
		local ctxLabel = Kit.Label({
			Name = "ContextNote",
			Text = selectedRow.contextNote,
			Font = Kit.Font,
			TextSize = CAPTION,
			TextColor3 = selectedRow.contextColor or C.Kelp,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			Size = UDim2.new(1, 0, 0, 17),
			LayoutOrder = 4,
			Parent = details,
		})
		fitText(ctxLabel, CAPTION)
		Kit.TextStroke(ctxLabel, dark, 1.1)
	end

	if #actions > 0 then
		local gap = 5
		local innerHeight = featuredHeight - featuredPad * 2
		-- Never under the 46 px phone floor (the card is sized for two such rows).
		local minHeight = if compact then Kit.Compact.ButtonHeight else 0
		if useTwoCol then
			local rowCount = math.ceil(#actions / 2)
			local btnHeight = math.max(minHeight, math.floor((innerHeight - gap * (rowCount - 1)) / rowCount))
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
				end, btnHeight)
			end
		else
			local btnHeight = math.max(minHeight, math.floor((innerHeight - gap * (#actions - 1)) / #actions))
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
				end, btnHeight)
			end
		end
	end
end

-- Selection is a 3 px Foam ring outside the slot's rarity rim plus a 2 px Ink line just
-- inside the slot, so the rarity rim (Mythic's prismatic one included) stays visible between
-- them and selection never reads as another rarity or as Gold. Built lazily: only slots that
-- were ever selected own one. The grid's 6 px padding and 8 px gaps leave room for it.
local SELECT_RIM_GAP = T.Stroke.Rim + 0.5 -- the thickest rarity rim (tier 5+)
local function updateSlotSelectionVisual(slot: FishSlot, selected: boolean)
	local ring = slot.selectRing
	if not selected then
		if ring then
			ring.Visible = false
		end
		return
	end
	if not ring then
		local created = Kit.Frame({
			Name = "SelectRing",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, SELECT_RIM_GAP * 2, 1, SELECT_RIM_GAP * 2),
			ZIndex = slot.button.ZIndex + 5,
			Active = false,
			Parent = slot.button,
		})
		Kit.Corner(created, T.Radius.S + SELECT_RIM_GAP)
		local outer = Kit.Stroke(created, cream, 3)
		outer.BorderStrokePosition = Enum.BorderStrokePosition.Outer
		local innerLine = Kit.Frame({
			Name = "InnerLine",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -SELECT_RIM_GAP * 2, 1, -SELECT_RIM_GAP * 2),
			ZIndex = created.ZIndex,
			Active = false,
			Parent = created,
		})
		Kit.Corner(innerLine, T.Radius.S)
		local inner = Kit.Stroke(innerLine, dark, 2)
		inner.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		slot.selectRing = created
		ring = created
	end
	(ring :: Frame).Visible = true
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

-- A grid slot is a square rarity card: tinted top, rarity rim, a tier-initial chip top-left,
-- badge (HELD / Colossal star) top-right with the lock below it, the mutation icon (if any)
-- bottom-left over the weight. Only rims and the selection ring are stroked: a 30-slot grid
-- must not spend the HUD's UIStroke budget (MutationIcon uses none). The rarity pip bar that
-- sat above the weight was removed on 2026-12-15 (the tier letter, rarity frame and name pill
-- already say the tier); the mutation icon is the one mark that tile did not show before.
local SLOT_ICON_SIZE = 18
local SLOT_ICON_SIZE_COMPACT = 20
local SLOT_MARK_TOP = 3
local SLOT_TIER_HEIGHT = 18
-- Second line of top-corner marks (the lock moves here under a HELD / Colossal badge).
local SLOT_SECOND_LINE = SLOT_MARK_TOP + SLOT_TIER_HEIGHT + 2
-- The icon sits in the bottom-left corner just above the weight tag, clear of the model.
local SLOT_ICON_BOTTOM = 2 + 16 + 1

local function slotIconSize(): number
	return if Kit.IsCompact() then SLOT_ICON_SIZE_COMPACT else SLOT_ICON_SIZE
end

local function makeFishSlot(view: View, index: number, row: Row): FishSlot
	local slotBtn = Kit.Button({
		Name = "Slot" .. index,
		Text = "",
		BackgroundColor3 = WHITE,
		AutoButtonColor = false,
		LayoutOrder = index,
		Parent = view.backpackGrid,
	})
	Kit.HoverScale(slotBtn, 1.05)

	local tagLabel = Kit.Label({
		Name = "WeightTag",
		Text = row.tag or "",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(1, -6, 0, 16),
		ZIndex = slotBtn.ZIndex + 2,
		Parent = slotBtn,
	})
	fitText(tagLabel, CAPTION)

	-- Tier initial (C / U / R / E / L / M) on a small Ink chip, so rarity reads by name too.
	local tierLabel = Kit.Label({
		Name = "TierInitial",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Position = UDim2.fromOffset(3, SLOT_MARK_TOP),
		Size = UDim2.fromOffset(SLOT_TIER_HEIGHT, SLOT_TIER_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.15,
		Visible = false,
		ZIndex = slotBtn.ZIndex + 3,
		Parent = slotBtn,
	})
	local tierCorner = Instance.new("UICorner")
	tierCorner.CornerRadius = UDim.new(0, T.Radius.XS + 1)
	tierCorner.Parent = tierLabel
	Kit.Padding(tierLabel, 4, 0)

	local badgeLabel = Kit.Label({
		Name = "Badge",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = slotBtn.ZIndex + 3,
		Parent = slotBtn,
	})
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badgeLabel
	Kit.Padding(badgeLabel, 5, 0)

	-- A lock icon, not the word: the emoji stands in until the icon sheet (Config/UiAssets) lands.
	local lockBadge = Kit.Label({
		Name = "LockBadge",
		Text = "🔒",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = dark,
		BackgroundTransparency = 0.2,
		Visible = false,
		ZIndex = slotBtn.ZIndex + 3,
		Parent = slotBtn,
	})
	local lockCorner = Instance.new("UICorner")
	lockCorner.CornerRadius = UDim.new(0.5, 0)
	lockCorner.Parent = lockBadge

	local slot: FishSlot = {
		button = slotBtn,
		tagLabel = tagLabel,
		badgeLabel = badgeLabel,
		lockBadge = lockBadge,
		tierLabel = tierLabel,
		mutationIcon = nil,
		tierKey = "",
		mutationKey = "",
		selectRing = nil,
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
	local rarity: Rarity? = rowRarity(row)
	paintFrame(slot.button, rarity, row.color or metal, 0.4)
	local rarityKey = rarity or ""
	if slot.tierKey ~= rarityKey then
		slot.tierKey = rarityKey
		slot.tierLabel.Visible = rarity ~= nil
		if rarity then
			slot.tierLabel.Text = string.sub(rarity, 1, 1)
			slot.tierLabel.TextColor3 = Kit.RarityColor(rarity):Lerp(WHITE, 0.2)
		end
	end
	updateSlotSelectionVisual(slot, row.uid ~= nil and row.uid == selectedUid)

	-- Stacking: the primary (rarest) mutation's coin, then a "+N" coin for the rest; the
	-- detail card lists every one.
	local mutations = rowMutations(row)
	local mutationKey = table.concat(mutations, "+")
	if slot.mutationKey ~= mutationKey then
		slot.mutationKey = mutationKey
		if slot.mutationIcon then
			slot.mutationIcon:Destroy()
			slot.mutationIcon = nil
		end
		local icon = MutationIcon.CreateStack(mutations, slotIconSize(), slot.button.ZIndex + 3, 1)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 1)
			icon.Position = UDim2.new(0, 3, 1, -SLOT_ICON_BOTTOM)
			icon.Parent = slot.button
			slot.mutationIcon = icon
		end
	end

	slot.tagLabel.Text = row.tag or ""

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
	local hasBadge = badge ~= nil and badge ~= ""
	if badge and hasBadge then
		slot.badgeLabel.Visible = true
		slot.badgeLabel.Text = badge
		-- HELD is a state (Lagoon); the Colossal star takes the Index's Colossal colour
		-- (Sun means Gold and nothing else).
		local fill = if badge == "HELD" then C.Lagoon else MutationIndex.ColossalColor
		slot.badgeLabel.BackgroundColor3 = fill
		slot.badgeLabel.TextColor3 = textOn(fill)
	else
		slot.badgeLabel.Visible = false
	end
	slot.lockBadge.Visible = row.locked == true
	slot.lockBadge.Position = UDim2.new(1, -3, 0, if hasBadge then SLOT_SECOND_LINE else SLOT_MARK_TOP)
end

local function makeEmptySlot(parent: Instance, slotNumber: number): Frame
	-- Empty wells are Deep with no stroke (they outnumber the fish early on).
	local well = Kit.Frame({
		Name = "EmptySlot" .. slotNumber,
		BackgroundColor3 = wellColor,
		LayoutOrder = slotNumber,
		Parent = parent,
	})
	Kit.Corner(well, T.Radius.S)

	Kit.Label({
		Name = "SlotIndex",
		Text = tostring(slotNumber),
		Font = Kit.Font,
		TextSize = CAPTION,
		TextColor3 = wellColor:Lerp(subtitleColor, 0.3),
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
	local layout = layoutFor(compact)
	local featuredHeight = layout.featuredHeight
	-- Phones: one 54 px control row (46 px controls; the filter chips drop down over the
	-- grid) so the grid keeps a full row of fish on an iPhone 7 (see layoutFor).
	local controlsHeight = layout.controlsHeight
	view.featuredCard.Size = UDim2.new(1, 0, 0, featuredHeight)
	-- Phones: the backpack takes the footer strip (hidden in Render) for more grid.
	view.backpackView.Position = UDim2.fromOffset(20, layout.backpackTop)
	view.backpackView.Size = UDim2.new(1, -40, 1, -(layout.backpackTop + layout.backpackBottom))
	local bar = view.backpackView:FindFirstChild("SortFilterBar")
	if bar and bar:IsA("Frame") then
		bar.Position = UDim2.fromOffset(0, featuredHeight + 6)
		bar.Size = UDim2.new(1, 0, 0, controlsHeight)
	end
	if view.filterToggle then
		view.filterRow.Position = UDim2.fromOffset(0, featuredHeight + 6 + controlsHeight + 2)
	end
	view.backpackGrid.Position = UDim2.fromOffset(0, featuredHeight + controlsHeight + 12)
	view.backpackGrid.Size = UDim2.new(1, 0, 1, -(featuredHeight + controlsHeight + 12))
	view.gridLayout.CellSize = UDim2.new(if compact then 1 / 5 else 1 / 6, -layout.cellGap, 0, layout.cellHeight)
	view.gridLayout.CellPadding = UDim2.fromOffset(layout.cellGap, layout.cellGap)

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
	seen: boolean, -- bit at least once (Pokémon "seen"): reveals rarity and catch conditions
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
local GRID_ROW_HEIGHT = 40 -- was 34; room for the species icon
local GRID_CHIP_WIDTH = 38 -- "VOID" at the 14 px caption floor
local GRID_NAME_WIDTH = 128
local GRID_GAP = 4
local PICKER_BUTTON_WIDTH = 176 -- the 36 px icon plus two lines of a long name at the 14 px floor
local PICKER_ICON_SIZE = 36
local GRID_ICON_SIZE = GRID_ROW_HEIGHT - 6
local DETAIL_ICON_SIZE = 84
-- Undiscovered species: their model drawn as a solid shadow. Until it has bitten once it
-- also wears a "?" badge in the corner (this share of the well's side).
local SILHOUETTE_COLOR = Color3.fromRGB(20, 26, 38)
local UNSEEN_BADGE_SHARE = 0.46
-- The phone picker stacks species in this many rows and scrolls sideways, so a 24-30
-- species roster stays about 12-15 buttons wide instead of 24-30.
local PICKER_ROWS = 2
-- Seasonal countdown colours, dark enough to read on the logbook paper.
local SEASON_COLOR = C.KelpDark
local OFF_SEASON_COLOR = paperSubText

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
			seen = (view ~= nil and (view.discovered or view.seen == true)) or snapshot.discovered[species.id] == true,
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
			`{entry.id}:{entry.discovered}:{entry.seen}:{entry.count}:{math.floor(entry.best * 100)}:{entry.colossal}:{mask}`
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

-- A tier's colour as ink on the logbook paper (paper rim when the species has no tier yet).
local function tierInk(rank: number): Color3
	local tier = MutationIndex.GetTier(rank)
	return if tier then onPaper(tier.color) else paperRim
end

local function speciesLabel(entry: IndexEntry): string
	local species = Creatures.ById[entry.id]
	return if entry.discovered and species then species.name else "???"
end

-- Name colour: the rarity once the species is seen; plain sub-text while it is a mystery.
local function speciesInk(entry: IndexEntry): Color3
	local species = Creatures.ById[entry.id]
	if species and entry.seen then
		return onPaper(Rarities.Get(species.rarity).color)
	end
	return paperSubText
end

-- The species' icon in a paper well: its real 3D model once caught; until then a solid
-- silhouette of that model (Fisch, WEBFISHING, Pokémon) with a "?" badge until it has been seen. A
-- black silhouette on the light logbook paper keeps well over 3:1 contrast (WCAG 1.4.11), and
-- the "???" name says it in text too, so the state never rides on darkness alone.
local function speciesIcon(parent: Instance, entry: IndexEntry, size: number, order: number, spin: boolean?): Frame
	local well = Kit.Frame({
		Name = "Icon",
		BackgroundColor3 = if entry.discovered then paperWell:Lerp(WHITE, 0.35) else paperWell,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(well, T.Radius.XS + 2)
	local art = ModelPreview.Create({ kind = "Creature", id = entry.id, mutation = "Normal", zoom = 1.15 })
	art.Size = UDim2.fromScale(1, 1)
	art.Parent = well
	if not entry.discovered then
		art.ImageColor3 = SILHOUETTE_COLOR
		if not entry.seen then
			local side = math.max(14, math.floor(size * UNSEEN_BADGE_SHARE))
			local badge = Kit.Frame({
				Name = "Unknown",
				BackgroundColor3 = SILHOUETTE_COLOR,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, 1, 1, 1),
				Size = UDim2.fromOffset(side, side),
				ZIndex = art.ZIndex + 1,
				Parent = well,
			})
			Kit.Corner(badge, math.floor(side / 2))
			Kit.Label({
				Text = "?",
				Font = Kit.FontHeavy,
				TextSize = math.max(CAPTION, math.floor(side * 0.72)), -- CAPTION - 2 drew 10 pt on phones
				TextColor3 = paper,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = false,
				Size = UDim2.fromScale(1, 1),
				ZIndex = art.ZIndex + 2,
				Parent = badge,
			})
		end
	elseif spin and not Kit.ReducedMotion() then
		ModelPreview.SetSpin(art, true)
	end
	return well
end

local function indexChip(parent: Instance, text: string, color: Color3, filled: boolean, size: UDim2, order: number)
	local chip = Kit.Frame({
		Name = "Chip_" .. order,
		BackgroundColor3 = if filled then color else paperWell,
		Size = size,
		LayoutOrder = order,
		Parent = parent,
	})
	-- No stroke: up to 30 rows x 7 chips would blow the UIStroke budget, and a filled chip
	-- (its mutation colour) already stands off the paper.
	Kit.Corner(chip, T.Radius.XS + 1)
	Kit.Label({
		Text = if filled then text else "?",
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = if filled then textOn(color) else paperWell:Lerp(paperText, 0.45),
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
		TextSize = CAPTION,
		TextColor3 = if tier then textOn(tier.color) else paperSubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		BackgroundTransparency = 0,
		BackgroundColor3 = if tier then tier.color else paperWell,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(badge, size // 2)
end

local function indexDetail(parent: Instance, entry: IndexEntry, compact: boolean, order: number)
	local species = Creatures.ById[entry.id]
	if not species then
		return
	end
	local card = Kit.Frame({
		Name = "Detail_" .. entry.id,
		BackgroundColor3 = paperRow,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(card, T.Radius.S)
	Kit.Stroke(card, tierInk(entry.tier), 1.6)
	Kit.Padding(card, 10, 8)
	Kit.List(card, Enum.FillDirection.Vertical, 5)

	local tier = MutationIndex.GetTier(entry.tier)
	local tierText = if tier then tier.name .. " tier" else "No tier yet"
	-- Header: the model (spinning once caught, a silhouette before) beside the name line.
	local header = Kit.Frame({
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, DETAIL_ICON_SIZE),
		LayoutOrder = 0,
		Parent = card,
	})
	local headerLayout = Kit.List(header, Enum.FillDirection.Horizontal, 10)
	headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	speciesIcon(header, entry, DETAIL_ICON_SIZE, 1, true)
	local water = Biomes.Get(species.biome)
	local rarityText = if entry.seen then species.rarity else "???"
	local nameBlock = Kit.Frame({
		Name = "NameBlock",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(DETAIL_ICON_SIZE + 10), 1, 0),
		LayoutOrder = 2,
		Parent = header,
	})
	local nameLayout = Kit.List(nameBlock, Enum.FillDirection.Vertical, 2)
	nameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	line(nameBlock, speciesLabel(entry), speciesInk(entry), 18, 1, Kit.FontHeavy, nil)
	line(nameBlock, `[{rarityText}]  {tierText}`, speciesInk(entry), CAPTION, 2, Kit.Font, nil)
	line(nameBlock, `Habitat: {water.place} ({water.name})`, paperSubText, CAPTION, 3, Kit.FontBody, nil)

	local stats = if entry.seen
		then "Seen, but it got away. Land one to reveal its name."
		else "Not discovered yet. Hook one to learn more."
	if entry.discovered then
		local best = if entry.best > 0 then Format.Weight(entry.best) else "-"
		local colossalText = if entry.colossal then " · Colossal" else ""
		stats = `Caught {entry.count} · Best {best} · {entry.cells}/{MutationIndex.CellCount} variants{colossalText}`
	end
	line(card, stats, paperSubText, CAPTION, 2, Kit.FontBody, nil)
	local season = Seasons.GetStatus(entry.id, serverNow())
	if season then
		line(
			card,
			`Seasonal · {seasonText(entry.id)}`,
			if season.inSeason then SEASON_COLOR else OFF_SEASON_COLOR,
			CAPTION,
			3,
			Kit.Font,
			nil
		)
	end

	local nextTier = MutationIndex.GetTier(entry.tier + 1)
	if nextTier then
		-- Secret species earn no grid Luck (MutationIndex.CountsForLuck): say so instead of a +0%.
		local countsForLuck = MutationIndex.CountsForLuck(entry.id)
		local gained = if countsForLuck
			then MutationIndex.LuckForRank(nextTier.rank) - MutationIndex.LuckForRank(entry.tier)
			else 0
		local reward = if countsForLuck then `+{Format.Percent(gained)} permanent Luck` else "no Luck: a Secret"
		line(
			card,
			`Next: {nextTier.name} at {nextTier.cells} variants ({reward})`,
			onPaper(nextTier.color),
			CAPTION,
			4,
			Kit.Font,
			nil
		)
	else
		line(card, "Row complete!", C.KelpDark, CAPTION, 4, Kit.Font, nil)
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

	line(card, "HOW TO CATCH", woodDark, CAPTION, 6, Kit.FontHeavy, nil)
	if entry.seen then
		for i, condition in MutationIndex.GetConditions(entry.id, serverNow()) do
			line(card, `{condition.label}: {condition.text}`, paperSubText, CAPTION, 6 + i, Kit.FontBody, nil)
		end
	else
		-- One hint only (the water) until it has bitten once.
		line(card, `??? · Fish {water.place} until it bites.`, paperSubText, CAPTION, 7, Kit.FontBody, nil)
	end
	if not entry.discovered then
		line(card, "VARIANTS: ??? (catch one to start its row)", woodDark, CAPTION, 20, Kit.FontHeavy, nil)
		return
	end
	line(card, "VARIANTS", woodDark, CAPTION, 20, Kit.FontHeavy, nil)
	for i, cell in MutationIndex.Cells do
		local have = entry.mutations[cell.id] == true
		local mark = if have then "✓" else "·"
		line(
			card,
			`{mark} {Mutations.Get(cell.id).name}: {MutationIndex.GetCellHint(entry.id, cell.id)}`,
			if have then onPaper(cell.color) else paperSubText,
			CAPTION,
			20 + i,
			Kit.FontBody,
			nil
		)
	end
	line(
		card,
		`{if entry.colossal then "✓" else "·"} Colossal: any catch can roll one (counts toward titles)`,
		if entry.colossal then onPaper(MutationIndex.ColossalColor) else paperSubText,
		CAPTION,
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
		BackgroundColor3 = if selected then C.Lagoon:Lerp(paper, 0.7) else paperRow,
		Size = UDim2.new(1, 0, 0, GRID_ROW_HEIGHT),
		LayoutOrder = order,
		Parent = parent,
	})
	-- Selection is navigation (Lagoon); Brass stays trim only.
	Kit.Stroke(
		button,
		if selected then C.LagoonDark else paperRim:Lerp(tierInk(entry.tier), 0.4),
		if selected then 2 else 1
	)
	Kit.Padding(button, 6, 4)
	local layout = Kit.List(button, Enum.FillDirection.Horizontal, GRID_GAP)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	medal(button, entry.tier, GRID_ROW_HEIGHT - 10, 0)
	speciesIcon(button, entry, GRID_ICON_SIZE, 1)
	Kit.Label({
		Name = "Name",
		Text = speciesLabel(entry),
		Font = Kit.Font,
		TextSize = CAPTION,
		TextColor3 = speciesInk(entry),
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
	local fixedWidth = (GRID_ROW_HEIGHT - 10)
		+ GRID_ICON_SIZE
		+ GRID_NAME_WIDTH
		+ 7 * GRID_CHIP_WIDTH
		+ 10 * GRID_GAP
		+ 12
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
		TextSize = CAPTION,
		TextColor3 = if season then (if season.inSeason then SEASON_COLOR else OFF_SEASON_COLOR) else paperSubText,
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
		TextSize = CAPTION,
		TextWrapped = true,
		TextColor3 = if season and season.inSeason and not selected then SEASON_COLOR else paperText,
		BackgroundColor3 = if selected then C.Lagoon:Lerp(paper, 0.7) else paperRow,
		Size = UDim2.fromOffset(PICKER_BUTTON_WIDTH, Kit.Compact.ButtonHeight),
		LayoutOrder = order,
		Parent = parent,
	})
	fitText(button, CAPTION)
	button.TextColor3 = if season and season.inSeason and not selected then SEASON_COLOR else speciesInk(entry)
	-- The icon sits in the left of the button; the label keeps the rest.
	local icon = speciesIcon(button, entry, PICKER_ICON_SIZE, 0)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, PICKER_ICON_SIZE + 6)
	padding.PaddingRight = UDim.new(0, 4)
	padding.Parent = button
	-- Children sit in the padded box, so pull the icon back to 4 px from the left edge.
	icon.Position = UDim2.new(0, -(PICKER_ICON_SIZE + 2), 0.5, 0)
	Kit.Stroke(button, if selected then C.LagoonDark else tierInk(entry.tier), if selected then 2 else 1.2)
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
		BackgroundColor3 = WHITE,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = INDEX_SECTION_ORDER,
		Parent = view.list,
	})
	view.indexSection = section
	-- A logbook page in a Driftwood frame: Foam paper, Ink text, every blank a goal.
	Kit.Corner(section, T.Radius.M)
	Kit.Gradient(section, paper, paper:Lerp(C.Driftwood, 0.14))
	Kit.Stroke(section, C.Driftwood, T.Stroke.Rim)
	Kit.Padding(section, 12, 10)
	Kit.List(section, Enum.FillDirection.Vertical, 6)

	line(section, "MUTATION INDEX", woodDark, T.Text.Body, 1, Kit.FontHeavy, nil)
	local counts = `Gold {grid.gold} · Silver {grid.silver} · Bronze {grid.bronze}`
	line(
		section,
		`{grid.cells}/{grid.totalCells} variants · {counts} · Colossal {grid.colossal}/{#data.entries}`,
		paperSubText,
		CAPTION,
		2,
		Kit.FontBody,
		nil
	)
	-- Two short lines up front; the tier table, the Luck split and the next title's goal
	-- moved behind HOW IT WORKS (they ran to five caption lines, one 119 characters).
	local total = math.min(grid.gridLuck + grid.milestoneLuck, grid.luckCap)
	line(section, `Permanent Luck +{Format.Percent(total)}`, C.KelpDark, CAPTION, 3, Kit.Font, nil)
	line(section, `Title: {grid.title or "none yet"}`, paperText, CAPTION, 4, Kit.Font, nil)

	local tierLines: { string } = {}
	for _, tier in MutationIndex.Tiers do
		table.insert(
			tierLines,
			`{tier.name}: {tier.cells} variants, +{Format.Percent(MutationIndex.TierLuck(tier))} Luck`
		)
	end
	local luckLines = {
		`From tiers: +{Format.Percent(grid.gridLuck)}`,
		`From milestones: +{Format.Percent(grid.milestoneLuck)}`,
		`All Index Luck stops at +{Format.Percent(grid.luckCap)}.`,
	}
	local titleLines = { `Now: {grid.title or "none yet"}` }
	if grid.nextTitle then
		table.insert(
			titleLines,
			`Next: {grid.nextTitle} ({grid.nextTitleDescription or ""}, {grid.nextTitleProgress}/{grid.nextTitleGoal})`
		)
	end
	local sections: { Kit.DetailsSection } = {
		{ heading = "Each species", lines = tierLines },
		{ heading = "Your Luck", lines = luckLines },
		{ heading = "Titles", lines = titleLines },
		{
			lines = {
				"Every mutation you catch on a species fills one of its cells.",
				if compact
					then "Pick a species below to see how to get each one."
					else "Tap a species for its conditions.",
			},
		},
	}
	local detailsButton = Kit.DetailsButton({ LayoutOrder = 5, Parent = section }, "HOW IT WORKS")
	detailsButton.Activated:Connect(function()
		local existing = view.detailsSheet
		local sheet: Kit.DetailsSheet = if existing then existing else Kit.DetailsSheet(view.root)
		view.detailsSheet = sheet
		sheet.Open("Mutation Index", sections)
	end)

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
		picker.ScrollBarImageColor3 = C.LagoonDark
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
	setFilterDropdown(view, false)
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
	local isBackpack = tab == "Backpack"
	-- The backpack count ("4/30") is shown once, in the rail chip: drop the footer's copy.
	local footerText = if isBackpack then (string.gsub(footer, "^%d+/%d+ creatures%s*·%s*", "")) else footer
	view.tab, view.title.Text, view.footer.Text = tab, title, goldText(footerText)
	view.count.Visible = count ~= nil
	view.count.Text = count or ""
	local countRim = view.count:FindFirstChildOfClass("UIStroke")
	if countRim then
		countRim.Color = if isBackpack and view.countAlert then C.Coral else brass
		countRim.Thickness = if isBackpack and view.countAlert then T.Stroke.Rim else T.Stroke.Hairline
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

	view.backpackView.Visible = isBackpack
	local footerBar = view.footer.Parent
	if footerBar and footerBar:IsA("GuiObject") then
		footerBar.Visible = not (isBackpack and Kit.IsCompact())
	end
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
			view.popTween = nil
		end
		if Kit.ReducedMotion() then
			view.scale.Scale = 1
		else
			view.scale.Scale = Motion.PanelInFrom
			local tween = TweenService:Create(view.scale, Motion.PanelIn, { Scale = 1 })
			view.popTween = tween
			tween:Play()
		end
	end
end

return ManagementPanel
