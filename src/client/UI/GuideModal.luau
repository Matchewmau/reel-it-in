--!strict
-- "LEARN THE ROPES": the handbook is the starter quest. One page per step of the guide chain
-- (Quests.Guide, same order and ids), each with a few short lines of how-to with the key words
-- highlighted, the step's reward, its state (done / now / up next) and, on the current step,
-- the one-tap action that does it (GoalTracker.GuideAction). The step track along the bottom
-- doubles as the quest's progress. Rewards and completion stay server-side (QuestService);
-- this module only reads the snapshot.
--
-- 2026-12-15 (owner): the six long reference chapters were too wordy and separate from the
-- guide quest. Each page now teaches the one thing its step needs, in two or three lines.
-- 2026-12-19 (retention plan F2): page 6 teaches bait-for-the-water on the way to the Abyss
-- (was "Pull a rod", a 25M pull at minute ~4); page 3 introduces the Fish Index in its place; the
-- last page ends on the free welcome rod pull.
--
-- Built on the shared pop-up shell (UI/Modal.luau): Abyss body with Brass trim, a Driftwood
-- sign header, Coral close top-right; this module adds a Deep reading well. PREV / NEXT are
-- Lagoon (navigation); the step action and DONE on the last page are Kelp (go).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Quests = require(Shared.Config.Quests)
local Baits = require(Shared.Config.Baits)
local Mutations = require(Shared.Config.Mutations)
local Rods = require(Shared.Config.Rods)
local Format = require(Shared.Util.Format)
local Glossary = require(Shared.Config.Glossary)

local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)
local ModelPreview = require(script.Parent.ModelPreview)
local MutationIcon = require(script.Parent.MutationIcon)

export type Handle = {
	-- Opens on `page`, else the page SetPage picked, else the current quest step.
	Open: (page: number?) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	-- Picks the page the next Open() (with no page) shows, without opening the handbook.
	SetPage: (page: number) -> (),
}

export type Options = {
	onAction: (action: GoalTracker.Action) -> (), -- runs a step's do-it button (HUDController.RunAction)
}

-- Copy markup: *word* = a thing to find or press (light Lagoon), $word$ = Gold (Sun).
type GuidePage = {
	questId: string, -- a Quests.Guide id: the step this page teaches
	title: string,
	body: string,
	accent: Color3,
	preview: ModelPreview.Spec,
	mutationRow: boolean?, -- show every mutation's icon and income multiplier under the body
	-- Optional longer explanation behind a DETAILS button (Kit.DetailsSheet), so the page keeps
	-- to two short lines (studio pass 2: the reel page ran to three lines and 144 characters).
	more: { label: string, sections: { Kit.DetailsSection } }?,
}

type StepState = "Done" | "Now" | "Next"

local C = Kit.Color
local T = Kit.Tokens
local MODAL_ZINDEX = 45 -- same layer as before the shell (under Odds at 50)
local NAV_BUTTON_HEIGHT = 38 -- desktop PREV / NEXT; phones rise to the touch floor
local ACTION_BUTTON_HEIGHT = 40 -- desktop step action; phones rise to the touch floor
local KEY_COLOR = C.Lagoon:Lerp(C.Foam, 0.45) -- *word*: light enough on the Deep well
local GOLD_COLOR = C.Sun -- $word$: Gold only
local KNOT_SIZE = 22 -- step track markers (numbered: the steps are a real sequence)
local KNOT_SIZE_NOW = 30 -- the current step's knot is wider, so state is not colour alone
local KNOT_SIZE_COMPACT = 28 -- phones: ~20 px at the compact scale (PREV / NEXT keep the 44 pt floor)
local KNOT_SIZE_NOW_COMPACT = 38

local PAGES: { GuidePage } = {
	{
		questId = "FirstCatch",
		title = "Catch your first fish",
		body = "Go to the *River* and press *CAST*.\nOn a bite, keep the fish in the *green zone* until the bar fills.",
		accent = C.Lagoon,
		more = {
			label = "HOW TO REEL",
			sections = {
				{
					lines = {
						"Hold to push the green zone right. Let go and it drifts left.",
						"Keep the fish inside the zone until the bar fills.",
						"Outside the zone the bar drains. Never leave it for a Perfect: a heavier fish.",
					},
				},
			},
		},
		preview = { kind = "Creature", id = "SpottedKoi", mutation = "Normal" },
	},
	{
		questId = "FirstPlace",
		title = "Stock your pond",
		body = "Fish in *My Pond* earn $Gold every second$, even offline.\nBackpack > *Place*, or tap *Equip Best*.",
		accent = C.Sun,
		preview = { kind = "Creature", id = "CrystalAxolotl", mutation = "Normal" },
	},
	{
		questId = "CatchFive",
		title = "Keep fishing",
		body = `Heavier fish earn more $Gold$.\nNew species pay a *first-catch bonus* and fill your *{Glossary.FishIndex}*.`,
		accent = C.Brass,
		preview = { kind = "Creature", id = "SpottedKoi", mutation = "Golden" },
	},
	{
		questId = "FillPond",
		title = "Find the big earners",
		body = "*Heavy*, *rare* and *mutated* fish earn the most.\n*Rain* and *Storms* raise mutation odds.",
		accent = Kit.RarityColor("Epic"),
		preview = { kind = "Creature", id = "ThunderheadCatfish", mutation = "StormCharged" },
		mutationRow = true,
	},
	{
		questId = "FirstSale",
		title = "Sell the spares",
		body = "The *Appraiser* buys fish you don't need.\n*Epic+* and *Colossal* catches lock, so they never sell by accident.",
		accent = C.Kelp,
		preview = { kind = "Creature", id = "AbyssalAngler", mutation = "Golden" },
	},
	{
		questId = "FirstAbyss",
		title = "Fish the Abyss",
		body = "Bait only works in its own water:\n*Earthworm* in the River, *Krill Paste* in *The Abyss*.",
		accent = Kit.RarityColor("Rare"),
		more = {
			label = "BAIT & WATER",
			sections = {
				{
					lines = {
						"GO TO ABYSS puts Krill Paste on your hook and takes you there.",
						"Each bait card names its water on a pill.",
						"Chase baits (Amethyst Lure, Phoenix Ember, Starlight Roe) work in any water.",
					},
				},
			},
		},
		preview = { kind = "Bait", id = "KrillPaste" },
	},
	{
		questId = "ExpandPond",
		title = "Grow your pond",
		body = `Buy a slot in *My Pond*: more fish, more $Gold/s$.\nThen claim your free *{Glossary.WelcomePull}*: *{Rods.WelcomeMinRarity()} or better*.`,
		accent = C.Sun,
		preview = { kind = "Rod", id = "ChronosSovereignRod" },
	},
}

-- Quests.Guide index for each page (the chain's order is the page order; checked below).
local STEP_INDEX: { [string]: number } = {}
for index, def in Quests.Guide do
	STEP_INDEX[def.id] = index
end
for page, spec in PAGES do
	assert(STEP_INDEX[spec.questId] == page, `GuideModal page {page} is not guide step {spec.questId}`)
end
assert(#PAGES == #Quests.Guide, "GuideModal needs one page per Quests.Guide step")

local GuideModal = {}

-- "Step 3: Match your bait" for a page, for hints that point at the handbook.
function GuideModal.ChapterName(page: number): string?
	local spec = PAGES[page]
	return if spec then `Step {page}: {spec.title}` else nil
end

local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- *word* / $word$ markup to RichText (copy is authored here; escaped first all the same).
local function highlight(text: string): string
	local out = escape(text)
	out = string.gsub(out, "%*(.-)%*", `<font color="#{KEY_COLOR:ToHex()}"><b>%1</b></font>`)
	out = string.gsub(out, "%$(.-)%$", `<font color="#{GOLD_COLOR:ToHex()}"><b>%1</b></font>`)
	return out
end

-- Which step the player is on: 1..n, or n + 1 once the chain is done; nil before a snapshot.
local function currentStep(snapshot: Types.Snapshot?): number?
	if not snapshot or not snapshot.quests then
		return nil
	end
	local step = GoalTracker.GuideStep(snapshot)
	return if step then step.index else #PAGES + 1
end

local function stateOf(page: number, current: number?): StepState
	if current == nil then
		return "Next"
	elseif page < current then
		return "Done"
	elseif page == current then
		return "Now"
	end
	return "Next"
end

-- Reward line. The current step shows the server's own figure (it pays the larger of the
-- flat Gold and N seconds of pond income); other steps show the flat floor.
local function rewardText(page: number, state: StepState, snapshot: Types.Snapshot?): string
	if state == "Done" then
		return "Reward collected"
	end
	local def = Quests.Guide[page]
	if state == "Now" and snapshot then
		local step = GoalTracker.GuideStep(snapshot)
		if step and step.quest.reward ~= "" then
			return `Reward: {step.quest.reward}`
		end
	end
	local parts = { `{Format.Number(def.rewardGold)}+ Gold` }
	local bait = def.rewardBait
	if bait then
		local baitDef = Baits.Get(bait.id)
		table.insert(parts, `{bait.amount} {if baitDef then baitDef.name else bait.id}`)
	end
	if def.rewardWelcomePull then
		table.insert(parts, `your free {Glossary.WelcomePull}`)
	end
	return `Reward: {table.concat(parts, " + ")}`
end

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

-- Every mutation, mildest first, as icon + "x1.5" (multipliers read from Config/Mutations).
local function buildMutationRow(parent: Instance, compact: boolean, order: number): Frame
	local row = Kit.Frame({
		Name = "MutationRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if compact then 24 else 26),
		LayoutOrder = order,
		ZIndex = 49,
		Parent = parent,
	})
	local layout = Kit.List(row, Enum.FillDirection.Horizontal, if compact then 6 else 9)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	local iconSize = if compact then 20 else 22
	local ids = Mutations.RollOrder
	for i = #ids, 1, -1 do
		local id: Types.MutationId = ids[i]
		local item = Kit.Frame({
			Name = id,
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, iconSize),
			LayoutOrder = #ids - i,
			ZIndex = 49,
			Parent = row,
		})
		local itemLayout = Kit.List(item, Enum.FillDirection.Horizontal, 3)
		itemLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		local icon = MutationIcon.Create(id, iconSize, 50)
		if icon then
			icon.LayoutOrder = 1
			icon.Parent = item
		end
		local mult = Kit.Label({
			Name = "Multiplier",
			Text = `x{Mutations.GetMultiplier(id)}`,
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Foam,
			TextWrapped = false,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, iconSize),
			LayoutOrder = 2,
			ZIndex = 50,
			Parent = item,
		})
		Kit.TextStroke(mult, C.Ink, 1.1)
	end
	return row
end

function GuideModal.Create(parentGui: ScreenGui, opts: Options): Handle
	local compact = Kit.IsCompact()
	local currentPage = 1
	local pendingPage: number? = nil
	local activePreview: ViewportFrame? = nil
	local previewKey = ""

	local modal = Modal.Create(parentGui, {
		name = "Guide",
		title = "LEARN THE ROPES",
		tagline = "STARTER QUEST",
		titleAlign = "Center",
		size = {
			desktop = UDim2.fromScale(0.76, 0.7),
			compact = UDim2.fromScale(0.88, 0.84),
			max = Vector2.new(540, 340), -- was 560 x 446 for the long chapters
		},
		zIndex = MODAL_ZINDEX,
		body = "Frame",
	})
	local body = modal.Body
	local tagline = modal.Window:FindFirstChild("Tagline") :: TextLabel?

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

	-- 3D medallion: left column on desktop, top-left on phones.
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

	-- Done stamp over the medallion's corner (a check, in Kelp, on finished steps).
	local doneStamp = Kit.Label({
		Name = "DoneStamp",
		Text = "✓",
		Font = Kit.FontHeavy,
		TextSize = 18,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = C.Kelp,
		BackgroundTransparency = 0,
		Visible = false,
		ZIndex = 51,
		Parent = medallion,
	})
	Kit.Corner(doneStamp, 14)
	Kit.Stroke(doneStamp, C.Ink, 2)
	Kit.TextStroke(doneStamp, C.KelpDark, 1.2)

	-- Text column right of the medallion (scrolls on small phones rather than shrinking text).
	local textLeft = artSize + 24
	local textScroll = Instance.new("ScrollingFrame")
	textScroll.Name = "BodyScroll"
	textScroll.BackgroundTransparency = 1
	textScroll.BorderSizePixel = 0
	textScroll.Position = UDim2.fromOffset(textLeft, 10)
	textScroll.Size = UDim2.new(1, -(textLeft + 12), 1, -20)
	textScroll.CanvasSize = UDim2.new()
	textScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	textScroll.ScrollBarThickness = 6
	textScroll.ScrollBarImageColor3 = C.Brass
	textScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	textScroll.ZIndex = 48
	textScroll.Parent = contentStage
	Kit.List(textScroll, Enum.FillDirection.Vertical, 8)
	Kit.Padding(textScroll, 2, 2)

	-- "STEP 3 OF 7" with the step's state chip at the right end, and the page's DETAILS button
	-- left of the chip (studio pass 2: as a row of its own under the reward it fell below the fold
	-- on a phone, half drawn and untappable).
	local stepRow = Kit.Frame({
		Name = "StepRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 1,
		ZIndex = 49,
		Parent = textScroll,
	})
	local stepLabel = Kit.Label({
		Name = "Step",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Mist,
		TextWrapped = false,
		Size = UDim2.fromScale(0.45, 1),
		ZIndex = 49,
		Parent = stepRow,
	})
	Kit.TextStroke(stepLabel, C.Ink, 1.1)
	local rowEnd = Kit.Frame({
		Name = "RowEnd",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 49,
		Parent = stepRow,
	})
	local rowEndList = Kit.List(rowEnd, Enum.FillDirection.Horizontal, 6)
	rowEndList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rowEndList.VerticalAlignment = Enum.VerticalAlignment.Center
	local stateChip = Kit.Label({
		Name = "StateChip",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Lagoon,
		LayoutOrder = 2,
		ZIndex = 50,
		Parent = rowEnd,
	})
	local chipCorner = Instance.new("UICorner")
	chipCorner.CornerRadius = UDim.new(0.5, 0)
	chipCorner.Parent = stateChip
	Kit.Padding(stateChip, 8, 0)
	local chipTextStroke = Kit.TextStroke(stateChip, C.Ink, 1.1)

	local pageTitle = Kit.Label({
		Name = "PageTitle",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 20 else 24,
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
		RichText = true,
		Font = Kit.FontBody,
		-- Reading text: Body on desktop; phones stay above the Caption floor and scroll.
		TextSize = if compact then 16 else T.Text.Body,
		TextColor3 = C.Mist:Lerp(C.Foam, 0.5),
		LineHeight = 1.12,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 49,
		Parent = textScroll,
	})

	local mutationRow = buildMutationRow(textScroll, compact, 4)

	-- DETAILS (pages with `more`): the longer explanation in a sheet over the handbook.
	local detailsSheet = Kit.DetailsSheet(modal.Window)
	local detailsButton = Kit.DetailsButton({
		LayoutOrder = 1,
		Visible = false,
		ZIndex = 50,
		Parent = rowEnd,
	})
	local stepRowHeight = stepRow.Size.Y.Offset
	local detailsRowHeight = math.max(stepRowHeight, detailsButton.Size.Y.Offset)
	local detailsCaption = detailsButton:FindFirstChild("Label", true) :: TextLabel?
	local detailsSpec: GuidePage? = nil
	detailsButton.Activated:Connect(function()
		local spec = detailsSpec
		if spec and spec.more then
			detailsSheet.Open(spec.title, spec.more.sections)
		end
	end)

	-- Reward line: a quiet Shoal strip; the Gold figure is Sun (it is Gold).
	local rewardBox = Kit.Frame({
		Name = "RewardBox",
		BackgroundColor3 = C.Shoal,
		BackgroundTransparency = 0.25,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 5,
		ZIndex = 49,
		Parent = textScroll,
	})
	Kit.Corner(rewardBox, T.Radius.S)
	Kit.Padding(rewardBox, 9, 5)
	local rewardLabel = Kit.Label({
		Name = "RewardText",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Sun,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 50,
		Parent = rewardBox,
	})
	Kit.TextStroke(rewardLabel, C.Ink, 1.1)

	-- The current step's do-it button, under the medallion on every layout so it never
	-- scrolls out of view (on phones it used to sit last in the text column). Kelp: it starts
	-- the step.
	local actionHeight = Modal.ActionHeight(ACTION_BUTTON_HEIGHT)
	local actionButton = Kit.RoleButton({
		Name = "StepAction",
		Text = "",
		Size = UDim2.fromOffset(artSize, actionHeight),
		Position = UDim2.fromOffset(12, artSize + (if compact then 18 else 22)),
		Visible = false,
		ZIndex = 50,
		Parent = contentStage,
	}, "Kelp", actionHeight)
	local actionLabel = buttonCaption(actionButton, {
		Name = "Caption",
		Text = "",
		TextSize = 16,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, 0),
	})

	-- Bottom bar: PREV, the step track, NEXT.
	local navBar = Kit.Frame({
		Name = "NavBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -10),
		Size = UDim2.new(1, -28, 0, navHeight - 4),
		ZIndex = 48,
		Parent = body,
	})

	local navBtnW = if compact then 84 else 104
	local knotSize = if compact then KNOT_SIZE_COMPACT else KNOT_SIZE
	local knotSizeNow = if compact then KNOT_SIZE_NOW_COMPACT else KNOT_SIZE_NOW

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

	local track = Kit.Frame({
		Name = "StepTrack",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -(navBtnW * 2 + 12), 0, knotSize + 6),
		ZIndex = 49,
		Parent = navBar,
	})
	local trackLayout = Kit.List(track, Enum.FillDirection.Horizontal, if compact then 3 else 5)
	trackLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	trackLayout.VerticalAlignment = Enum.VerticalAlignment.Center

	type Knot = { button: TextButton, label: TextLabel, stroke: UIStroke }
	local knots: { Knot } = {}

	modal.OnClose(function()
		if activePreview then
			activePreview:Destroy()
			activePreview = nil
		end
		previewKey = ""
	end)

	local function renderPage(pageIdx: number)
		currentPage = math.clamp(pageIdx, 1, #PAGES)
		local spec = PAGES[currentPage]
		local snapshot = ClientState.Snapshot
		local current = currentStep(snapshot)
		local state: StepState = stateOf(currentPage, current)

		local doneCount = if current then math.min(current - 1, #PAGES) else 0
		if tagline then
			tagline.Text = if doneCount >= #PAGES
				then "STARTER QUEST COMPLETE"
				else `STARTER QUEST  {doneCount} / {#PAGES} DONE`
		end

		stepLabel.Text = `STEP {currentPage} OF {#PAGES}`
		pageTitle.Text = spec.title
		bodyLabel.Text = highlight(spec.body)
		mutationRow.Visible = spec.mutationRow == true
		detailsSpec = spec
		detailsButton.Visible = spec.more ~= nil
		stepRow.Size = UDim2.new(1, 0, 0, if spec.more then detailsRowHeight else stepRowHeight)
		if spec.more and detailsCaption then
			detailsCaption.Text = spec.more.label
		end
		detailsSheet.Close()
		rewardLabel.Text = rewardText(currentPage, state, snapshot)
		rewardLabel.TextColor3 = if state == "Done" then C.Mist else C.Sun

		-- State chip: words and colour together (Done Kelp, Now Lagoon, Up next Shoal).
		if state == "Done" then
			stateChip.Text = "DONE ✓"
			stateChip.BackgroundColor3 = C.KelpDark
		elseif state == "Now" then
			stateChip.Text = "YOUR STEP"
			stateChip.BackgroundColor3 = C.LagoonDark
		else
			stateChip.Text = "UP NEXT"
			stateChip.BackgroundColor3 = C.Shoal
		end
		chipTextStroke.Color = C.Ink
		doneStamp.Visible = state == "Done"

		stageStroke.Color = spec.accent:Lerp(C.Ink, 0.45)
		medallionGrad.Color = ColorSequence.new(spec.accent:Lerp(C.Deep, 0.55), C.Ink)
		medallionStroke.Color = spec.accent:Lerp(C.Brass, 0.4)
		textScroll.CanvasPosition = Vector2.zero

		local key = `{spec.preview.kind}:{spec.preview.id}`
		if key ~= previewKey or not activePreview then
			if activePreview then
				activePreview:Destroy()
				activePreview = nil
			end
			local viewport = ModelPreview.Create(spec.preview)
			viewport.Size = UDim2.fromScale(1, 1)
			viewport.Parent = previewMount
			ModelPreview.SetSpin(viewport, true)
			activePreview = viewport
			previewKey = key
		end

		-- The do-it button only on the step the player is on.
		local action = if state == "Now" then GoalTracker.GuideAction(spec.questId) else nil
		actionButton.Visible = action ~= nil
		if action then
			actionLabel.Text = action.label
		end

		local canGoBack = currentPage > 1
		prevBtn.Interactable = canGoBack
		Kit.SetRole(prevBtn, if canGoBack then "Lagoon" else "Disabled")
		prevLabel.TextColor3 = if canGoBack then C.Foam else C.Mist

		local isLast = currentPage >= #PAGES
		nextLabel.Text = if isLast then "DONE ✓" else "NEXT ▶"
		Kit.SetRole(nextBtn, if isLast then "Kelp" else "Lagoon")

		-- Step track: done = Kelp with a check, the player's step = Lagoon and wider, the page
		-- being read = a Foam ring.
		for i, knot in knots do
			local knotState = stateOf(i, current)
			local reading = i == currentPage
			knot.button.Size = UDim2.fromOffset(if knotState == "Now" then knotSizeNow else knotSize, knotSize)
			knot.button.BackgroundColor3 = if knotState == "Done"
				then C.Kelp
				elseif knotState == "Now" then C.Lagoon
				else C.Shoal
			knot.label.Text = if knotState == "Done" then "✓" else tostring(i)
			knot.label.TextColor3 = if knotState == "Next" then C.Mist else C.Foam
			knot.stroke.Color = if reading then C.Foam else C.Ink
			knot.stroke.Thickness = if reading then 2.2 else 1.4
		end
	end

	for i = 1, #PAGES do
		local knot = Kit.Button({
			Name = "Step" .. i,
			Text = "",
			BackgroundColor3 = C.Shoal,
			Size = UDim2.fromOffset(knotSize, knotSize),
			LayoutOrder = i,
			ZIndex = 50,
			Parent = track,
		})
		Kit.Corner(knot, knotSize // 2)
		local stroke = Kit.Stroke(knot, C.Ink, 1.4)
		local label = Kit.Label({
			Name = "Number",
			Text = tostring(i),
			Font = Kit.FontHeavy,
			TextSize = if compact then 16 else 13,
			TextColor3 = C.Foam,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 51,
			Parent = knot,
		})
		Kit.TextStroke(label, C.Ink, 1)
		table.insert(knots, { button = knot, label = label, stroke = stroke })
		knot.Activated:Connect(function()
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
			modal.Close()
		end
	end)

	actionButton.Activated:Connect(function()
		local action = GoalTracker.GuideAction(PAGES[currentPage].questId)
		if action and stateOf(currentPage, currentStep(ClientState.Snapshot)) == "Now" then
			modal.Close()
			opts.onAction(action)
		end
	end)

	-- A step completed while the handbook is open: move on to the new current step if the
	-- player was reading the one they just finished, otherwise just repaint the states.
	local lastStep = currentStep(ClientState.Snapshot)
	ClientState.OnState(function(snapshot: Types.Snapshot)
		local step = currentStep(snapshot)
		if step == lastStep then
			return
		end
		local previous = lastStep
		lastStep = step
		if modal.IsOpen() then
			if previous and step and currentPage == previous and step <= #PAGES then
				renderPage(step)
			else
				renderPage(currentPage)
			end
		end
	end)

	return {
		Open = function(page: number?)
			local step = currentStep(ClientState.Snapshot)
			local fallback: number = if step and step <= #PAGES then step else currentPage
			local target: number = page or pendingPage or fallback
			pendingPage = nil
			renderPage(target)
			modal.Open()
		end,
		Close = modal.Close,
		IsOpen = modal.IsOpen,
		SetPage = function(page: number)
			if not modal.IsOpen() then
				pendingPage = math.clamp(page, 1, #PAGES)
			end
		end,
	}
end

return GuideModal
