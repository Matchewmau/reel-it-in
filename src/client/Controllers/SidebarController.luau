--!strict
-- Top-left quest column and the Quests pop-up, on the lagoon tokens: Abyss panels with Brass
-- trim and Driftwood header signs, Deep list wells, Shoal row cards, Kelp progress, Sun for
-- Gold rewards.
--
-- The column (same on desktop and phones, reports/HUD content and popup panels.md step 3):
--   1. a row with the QUESTS button ("QUESTS 1/3" = dailies done, plus a Coral count badge of
--      quests completed since the pop-up was last opened) and the trophy that opens the
--      leaderboards;
--   2. a utility slot that hosts the HUD's Daily-claim + "?" guide row (MountUtility);
--   3. the pinned next-step card: the guide step with its one-tap action while the chain runs,
--      then the top NEXT GOAL (D4). The beginner step never hides behind a button (Andersen et
--      al., CHI 2012: context-sensitive guidance beats on-demand help);
--   4. a row with the ROBUX STORE button (Robux role), right under the card so the store is easy
--      to find, and INVITE (Kelp: social play, F2). Progressive (Config/Onboarding): the store
--      waits for the end of Learn the Ropes (or anything already bought), INVITE for the first
--      catch, so a new player's first minute shows one thing to do.
-- On phones the column ends Kit.Compact.ThumbstickClearance above the bottom; if the card
-- would cross that line, its detail text is dropped (the action button always stays). QUESTS,
-- the trophy and the card's action are COMPACT_ROW_HEIGHT tall on phones (Kit.HudRow).
--
-- The Quests pop-up (own ScreenGui above the HUD) holds GUIDE (seven chain dots above the
-- current step), NEXT GOALS (after the guide) and DAILY QUESTS (with the reset time in plain
-- Mist text) in one scrolling body. Completed rows carry a "DONE" stamp, so colour is never the
-- only cue. It closes by X, scrim, Escape, gamepad B, when a bite starts, and after any action
-- run from inside it. SERVER BEST CATCHES lives in the leaderboards' "This Server" tab (D3).
--
-- A/B flag (step 5): the server publishes the Player attribute HudQuestsMode (LiveConfigService,
-- a ConfigService experiment). "Popup" is the design above. "Sidebar" docks the same sections
-- open in the column under the pinned card (non-modal, scrollable) and hides the QUESTS button;
-- if the column has less than SIDEBAR_MIN_LIST of room left (the smallest phones), it falls back
-- to the button and pop-up, because a docked list there would be a few pixels tall.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Quests = require(Shared.Config.Quests)
local Onboarding = require(Shared.Config.Onboarding)
local Glossary = require(Shared.Config.Glossary)
local Logbook = require(Shared.Config.Logbook)
local Expeditions = require(Shared.Config.Expeditions)
local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local AudioController = require(script.Parent.AudioController)
local SocialController = require(script.Parent.SocialController)
local Kit = require(script.Parent.Parent.UI.Kit)
local ButtonIcon = require(script.Parent.Parent.UI.ButtonIcon)
local Tokens = require(script.Parent.Parent.UI.Tokens)
local LogbookPage = require(script.Parent.Parent.UI.LogbookPage)
local ExpeditionPage = require(script.Parent.Parent.UI.ExpeditionPage)

type Action = GoalTracker.Action
type Goal = GoalTracker.Goal

export type Handlers = {
	runAction: (action: Action) -> (),
	openLeaderboard: () -> (),
	openStore: () -> (),
}

export type HudQuestsMode = "Popup" | "Sidebar"

type GoalRow = {
	frame: Frame,
	title: TextLabel,
	bar: Kit.ProgressBar,
	percent: TextLabel,
	detail: TextLabel,
	button: TextButton,
}

local WIDTH = 282
local GOAL_REFRESH_SECONDS = 1 -- goal text follows Gold / GoldPerSec once a second
local DESKTOP_ACTION_HEIGHT = 30 -- action buttons inside the pop-up rows
local INLINE_ACTION_WIDTH = 92
local INVITE_WIDTH = 96 -- INVITE beside ROBUX STORE (fills the row alone while the store waits)
local PROGRESS_HEIGHT = 10 -- quest / goal bar track height (design px)
local GUIDE_COUNT = #Quests.Guide -- chain dots in the pop-up's GUIDE section

-- D6 touch floor (report "HUD content and popup panels", decision D6): 44 pt / 0.72 compact
-- UIScale floor = 61.1, so 62 design px (Kit.Compact.TouchFloor).
local TOUCH_FLOOR = Kit.Compact.TouchFloor
-- The column's own buttons on phones (QUESTS, trophy, the card action): smaller than the
-- touch floor so the column covers less of the scene (Kit.HudRow.CompactHeight). The pop-up
-- keeps TOUCH_FLOOR.
local COMPACT_ROW_HEIGHT = Kit.HudRow.CompactHeight

-- Column layout (design px; report "HUD content and popup panels" step 3 layout table).
local DESKTOP_ORIGIN = Vector2.new(20, 16)
local COMPACT_ORIGIN = Vector2.new(10, 10)
local DESKTOP_ROW_HEIGHT = Kit.HudRow.Height -- QUESTS / trophy row on desktop (same as CLAIM / ?)
local ROW_LABEL_STROKE = 1.3 -- QUESTS text outline, the same as the HUD's CLAIM label
local DESKTOP_CARD_ACTION = 36 -- pinned card action button on desktop
local DESKTOP_BOTTOM_RESERVE = 148 -- keeps the column off the CAST button / dock on desktop
local DESKTOP_COLUMN_GAP = 8
-- Phones: 2 px less between column items and inside the card, so the column (62 + 46 + card
-- with a 62 px action) still clears the thumbstick line on the iPhone 7 preset under the top bar.
local COMPACT_COLUMN_GAP = 6
local DESKTOP_CARD_PAD_Y = 8
local COMPACT_CARD_PAD_Y = 6
-- "Sidebar" variant: the docked list needs at least this much height (about three rows) or the
-- column falls back to the QUESTS button and pop-up.
local SIDEBAR_MIN_LIST = 140

-- Quests pop-up.
local POPUP_DISPLAY_ORDER = 12 -- above the HUD (10), with the leaderboards; below reeling (20)
local POPUP_SCRIM = 0.42
local POPUP_MAX = Vector2.new(480, 560) -- desktop window cap
local POPUP_DESKTOP_SHARE = Vector2.new(0.9, 0.86) -- of the safe area, for narrow desktop windows
local POPUP_COMPACT_SHARE = Vector2.new(0.88, 0.86)
local POPUP_DESKTOP_HEADER = 40
local POPUP_PADDING = 12

-- Guide chain dots (design px). Shape and size carry the state as well as colour: done = filled
-- Kelp, current = larger Foam dot with a Brass ring, to do = hollow ring.
local DOT_SIZE = 12
local DOT_CURRENT = 16
local DOT_GAP = 6

-- Lagoon tokens (UI/Tokens.luau): Abyss panel bodies, Deep list wells, Shoal raised row cards,
-- Brass trim, Driftwood header signs, Kelp progress and "go", Sun only for Gold rewards,
-- Coral only for the count badge ("look here"), Mist for secondary text like the reset time.
local C = Kit.Color
local T = Kit.Tokens
local CAPTION = T.Text.Caption
local Motion = Tokens.Motion

local SidebarController = {}

local player = Players.LocalPlayer

-- Column
local column: Frame
local columnLayout: UIListLayout
local columnScale: UIScale
local topRow: Frame
local questsButton: TextButton
local questsBadge: TextLabel
local questsBadgeScale: UIScale
local trophyButton: TextButton
local utilitySlot: Frame
local utilityRow: Frame? = nil
local nextCard: Frame
local nextCardPadding: UIPadding
local nextCardTitle: TextLabel
local nextCardDetail: TextLabel
local nextCardButton: TextButton
local storeRow: Frame -- ROBUX STORE + INVITE
local storeButton: TextButton
local inviteButton: TextButton
local nextCardAction: Action? = nil
local nextCardKey = "" -- the card's title; the detail is re-tried when it changes
local detailSuppressed = false -- the detail did not fit above the thumbstick zone
local hasNextCard = false
local dockBody: ScrollingFrame

-- Pop-up
local popupGui: ScreenGui
local popupScale: UIScale
local popupWindow: Frame
local popupWindowScale: UIScale
local popupHeader: Frame
local popupClose: TextButton
local popupBody: ScrollingFrame
local isOpen = false
local openListeners: { () -> () } = {}

-- Quest sections (hosted by the pop-up body, or by the dock in the "Sidebar" variant)
local sectionsHost: Frame
local guidePanel: Frame
local guideList: Frame
local guideNote: TextLabel
local guideDots: { Frame } = {}
local dailyPanel: Frame
local dailyList: Frame
local resetLabel: TextLabel
local goalsPanel: Frame
local goalsList: Frame
local goalRows: { GoalRow } = {}
local goalSignature = ""
-- LOGBOOK & EXPEDITIONS section (Group C's long loops; shown once the guide is done)
local longPanel: Frame
local logbookRow: GoalRow
local expeditionRow: GoalRow

local compact = false
local hudMode: HudQuestsMode = "Popup"
local isDocked = false
local dockRoom = 0 -- design px left for the docked list (Sidebar variant)
local dailiesDone = 0
local dailiesTotal = 0
local unseenDone = 0 -- quests completed since the pop-up was last opened (the badge)
local hasHydratedQuests = false
local previousDoneById: { [string]: boolean } = {}
local previousGuideDone: number? = nil

local handlers: Handlers? = nil

local function runAction(action: Action?)
	if not action then
		return
	end
	if action.kind == "Quests" then
		SidebarController.Open()
		return
	elseif action.kind == "Logbook" then
		LogbookPage.Open()
		return
	elseif action.kind == "Expedition" then
		ExpeditionPage.Open()
		return
	end
	local current = handlers
	if current then
		current.runAction(action)
	end
end

-- INVITE: Roblox's invite prompt through SocialController (F2). SocialController looks the HUD
-- up lazily, so requiring it here makes no cycle.
local function promptInvite()
	SocialController.PromptInvite("hud")
end

-- Actions run from inside the pop-up (guide row, goal rows) close it first, so the panel or
-- travel they start is never hidden behind the scrim.
local function runPopupAction(action: Action?)
	SidebarController.Close()
	runAction(action)
end

local function escapeRich(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- Rows are rebuilt on every sync; frames marked Persistent (the guide chain dots) stay.
local function clearRows(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("Frame") and child:GetAttribute("Persistent") ~= true then
			child:Destroy()
		end
	end
end

local function richColor(color: Color3): string
	return "#" .. color:ToHex()
end

local function columnGap(): number
	return if compact then COMPACT_COLUMN_GAP else DESKTOP_COLUMN_GAP
end

-- A raised Shoal row card inside a Deep list well.
local function rowCard(parent: Instance, order: number, rim: Color3): Frame
	local row = Kit.Frame({
		BackgroundColor3 = C.Shoal,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(row, T.Radius.S)
	Kit.Stroke(row, rim, T.Stroke.Hairline)
	return row
end

local function section(
	parent: Instance,
	name: string,
	title: string,
	order: number,
	edge: Color3
): (Frame, Frame, TextLabel, Frame)
	local panel = Kit.Frame({
		Name = name,
		BackgroundColor3 = C.Abyss,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(panel, T.Radius.M)
	Kit.Trim(panel, edge)

	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	Kit.Padding(content, T.Space.S, T.Space.S)
	Kit.List(content, Enum.FillDirection.Vertical, 6)

	-- Driftwood header sign (the frame language: driftwood signs, brass trim).
	local header = Kit.Frame({
		Name = "Header",
		BackgroundColor3 = C.Driftwood,
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = 1,
		Parent = content,
	})
	Kit.Corner(header, T.Radius.XS + 1)
	Kit.Gradient(header, C.Driftwood:Lerp(C.Brass, 0.2), C.DriftwoodDark)
	Kit.Stroke(header, C.Ink, T.Stroke.Hairline)
	Kit.Gloss(header)

	local heading = Kit.Label({
		Text = title,
		Font = Kit.FontHeavy,
		TextSize = CAPTION,
		TextColor3 = C.Foam,
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -16, 1, 0),
		Parent = header,
	})
	Kit.TextStroke(heading, C.Ink, 1.4)

	local note = Kit.Label({
		Text = "",
		Font = Kit.FontBody,
		TextColor3 = C.Foam,
		TextSize = CAPTION,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(0.52, 0),
		Size = UDim2.new(0.48, -10, 1, 0),
		Parent = header,
	})
	Kit.TextStroke(note, C.DriftwoodDark, 1)
	local list = Kit.Frame({
		Name = "Rows",
		BackgroundColor3 = C.Deep,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = content,
	})
	Kit.Corner(list, T.Radius.S)
	Kit.Stroke(list, C.Ink, 1)
	Kit.Padding(list, T.Space.S, T.Space.S)
	Kit.List(list, Enum.FillDirection.Vertical, T.Space.S)
	return panel, list, note, header
end

-- Primary next-step buttons are "go" (Kelp); a Sell step spends nothing but earns Gold (Sun).
local function primaryRole(action: Action?): Tokens.Role
	if action and action.label == "SELL" then
		return "Sun"
	end
	return "Kelp"
end

-- Badge ------------------------------------------------------------------------------------

-- The badge reports a fact (quests completed since you last looked), never urgency: no loop,
-- no timer styling. It pops once when the count rises, and not at all under reduced motion.
local function updateBadge(popped: boolean?)
	if not questsBadge then
		return
	end
	local show = unseenDone > 0 and not isDocked
	questsBadge.Visible = show
	questsBadge.Text = tostring(unseenDone)
	if show and popped and not Kit.ReducedMotion() then
		questsBadgeScale.Scale = Motion.StampFrom
		TweenService:Create(questsBadgeScale, Motion.Stamp, { Scale = 1 }):Play()
	else
		questsBadgeScale.Scale = 1
	end
end

local function updateChrome()
	if questsButton then
		questsButton.Text = if dailiesTotal > 0 then `QUESTS {dailiesDone}/{dailiesTotal}` else "QUESTS"
		questsButton.Visible = not isDocked
	end
	if nextCard then
		nextCard.Visible = hasNextCard
	end
	updateBadge()
end

-- Column fitting ---------------------------------------------------------------------------

-- Height (design px) of the column's fixed items: QUESTS row, utility row, pinned card and the
-- gaps between them. The docked list is not counted; it takes whatever is left.
local function fixedHeight(scale: number): number
	local used = 0
	local count = 0
	for _, item: GuiObject in { topRow, utilitySlot, nextCard, storeRow } :: { GuiObject } do
		if item.Visible then
			used += item.AbsoluteSize.Y / scale
			count += 1
		end
	end
	return used + math.max(count - 1, 0) * columnGap()
end

-- Drops the pinned card's detail line when the column would run into the reserved bottom
-- area (thumbstick on phones, CAST / dock on desktop). It is retried when the card's title
-- changes or the viewport resizes, never on a content-size change, so it cannot oscillate.
local function columnOrigin(): Vector2
	return if compact then COMPACT_ORIGIN else DESKTOP_ORIGIN
end

local function columnReserve(): number
	return if compact then Kit.Compact.ThumbstickClearance else DESKTOP_BOTTOM_RESERVE
end

-- Design-px height of the column's ScreenGui (the whole viewport under the top bar).
local function designHeight(scale: number): number
	local gui = column.Parent :: ScreenGui?
	return if gui then gui.AbsoluteSize.Y / scale else 0
end

-- The most room the column can have: from the top origin down to the bottom reserve. The
-- detail line is judged against this, not the band position, so moving the column down to
-- the mid band never costs the card its detail.
local function fitColumn()
	if not column or not columnScale then
		return
	end
	local scale = if columnScale.Scale > 0 then columnScale.Scale else 1
	local available = designHeight(scale) - columnOrigin().Y - columnReserve()
	if nextCardDetail.Visible and fixedHeight(scale) > available + 0.5 then
		detailSuppressed = true
		nextCardDetail.Visible = false
	end
end

-- Puts the quest sections in the dock (Sidebar variant with room) or in the pop-up body.
local function applyMode()
	if not sectionsHost or not dockBody or not popupBody then
		return
	end
	local docked = hudMode == "Sidebar" and dockRoom >= SIDEBAR_MIN_LIST
	local host: Instance = if docked then dockBody else popupBody
	if docked == isDocked and sectionsHost.Parent == host then
		return
	end
	if docked then
		SidebarController.Close()
		unseenDone = 0 -- the list is always in view, so everything is seen
	end
	isDocked = docked
	sectionsHost.Parent = host
	dockBody.Visible = docked
	updateChrome()
end

-- Sizes the docked list to the room left under the pinned card. The fixed items never depend
-- on the dock, so this cannot feed back into itself.
local function layoutDock()
	if not column or not dockBody then
		return
	end
	local scale = if columnScale.Scale > 0 then columnScale.Scale else 1
	local available = designHeight(scale) - column.Position.Y.Offset - columnReserve()
	dockRoom = math.floor(available - fixedHeight(scale) - columnGap())
	dockBody.Size = UDim2.new(1, -8, 0, math.max(dockRoom, 0))
	applyMode()
end

-- Popup (default): the column starts on the HUD's mid band (Kit.HudBand), level with the
-- TELEPORT stack, and rises only as far as it must to clear the bottom reserve. Sidebar: the
-- docked list needs the height, so the column stays at the top origin.
local function placeColumn()
	if not column or not columnScale then
		return
	end
	local scale = if columnScale.Scale > 0 then columnScale.Scale else 1
	local origin = columnOrigin()
	local reserve = columnReserve()
	local height = designHeight(scale)
	local top = origin.Y
	if hudMode ~= "Sidebar" then
		top = Kit.BandTop(height, origin.Y, height - reserve - fixedHeight(scale))
	end
	if column.Position.Y.Offset ~= top or column.Position.X.Offset ~= origin.X then
		column.Position = UDim2.fromOffset(origin.X, top)
	end
	local size = UDim2.new(0, WIDTH + 8, 1, -(top + reserve))
	if column.Size ~= size then
		column.Size = size
	end
end

local function relayout()
	fitColumn()
	placeColumn()
	layoutDock()
end

-- Quest rows -------------------------------------------------------------------------------

-- The "DONE" stamp: text in a Kelp-rimmed pill, so completion never relies on colour alone.
-- A freshly completed row stamps in (Motion.Stamp) unless reduced motion is on.
local function doneStamp(parent: Instance, fresh: boolean)
	local stamp = Kit.Pill({
		Name = "DoneStamp",
		Text = "DONE",
		Font = Kit.FontHeavy,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, 18),
		Parent = parent,
	}, C.Kelp)
	if fresh and not Kit.ReducedMotion() then
		local scale = Instance.new("UIScale")
		scale.Scale = Motion.StampFrom
		scale.Parent = stamp
		TweenService:Create(scale, Motion.Stamp, { Scale = 1 }):Play()
	end
end

local function questRow(
	parent: Frame,
	order: number,
	quest: Types.QuestView,
	guideStep: GoalTracker.GuideStepInfo?,
	fresh: boolean
)
	local isGuide = quest.kind == "Guide"
	-- The open guide step gets the Brass rim; finished quests sink back toward the well.
	local row = rowCard(parent, order, if isGuide and not quest.done then C.Brass else C.Ink)
	row.Name = if isGuide then "GuideStep" else "Daily" .. order
	if quest.done then
		row.BackgroundColor3 = C.Shoal:Lerp(C.Deep, 0.5)
	end
	Kit.Padding(row, 10, T.Space.S)
	Kit.List(row, Enum.FillDirection.Vertical, T.Space.XS)

	local title = quest.title
	if isGuide then
		local stepText = if guideStep then ` {guideStep.index}/{guideStep.count}` else ""
		title = `<font color="{richColor(C.Brass)}"><b>GUIDE{stepText}</b></font> - ` .. escapeRich(title)
	end
	Kit.Label({
		Name = "Objective",
		Text = title,
		Font = Kit.Font,
		RichText = isGuide,
		TextColor3 = if quest.done then C.Mist else C.Foam,
		TextSize = CAPTION,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = row,
	})

	-- The guide row carries the pinned card's hint too, so the card is a strict subset of it.
	if isGuide and guideStep and guideStep.hint ~= "" and not quest.done then
		Kit.Label({
			Name = "Hint",
			Text = guideStep.hint,
			Font = Kit.FontBody,
			TextColor3 = C.Mist,
			TextSize = CAPTION,
			TextStrokeTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = row,
		})
	end

	local progress = Kit.Frame({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 3,
		Parent = row,
	})
	local fraction = if quest.goal > 0 then math.clamp(quest.progress / quest.goal, 0, 1) else 0
	local bar = Kit.ProgressBar({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, -78, 0, PROGRESS_HEIGHT),
		Parent = progress,
	}, C.Kelp)
	-- Rows are rebuilt on every state sync, so the bar is set, not tweened from zero.
	bar.set(if quest.done then 1 else fraction, true)

	if quest.done then
		doneStamp(progress, fresh)
	else
		Kit.Label({
			Text = `{Format.Number(quest.progress)}/{Format.Number(quest.goal)}`,
			Font = Kit.Font,
			TextColor3 = C.Foam,
			TextSize = CAPTION,
			TextStrokeTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 74, 1, 0),
			Parent = progress,
		})
		-- The reward is earned value, so its amount is Sun; the prefix stays secondary.
		Kit.Label({
			Text = `<font color="{richColor(C.Mist)}">Reward:</font> ` .. escapeRich(quest.reward),
			RichText = true,
			Font = Kit.Font,
			TextColor3 = C.Sun,
			TextSize = CAPTION,
			TextStrokeTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 4,
			Parent = row,
		})
	end

	local guideAction = if isGuide and not quest.done and guideStep then guideStep.action else nil
	if guideAction then
		-- Same height as the pinned card's action on phones (D6 touch floor).
		local actionHeight = if compact then TOUCH_FLOOR else DESKTOP_ACTION_HEIGHT
		local actionButton = Kit.RoleButton({
			Name = "GuideAction",
			Text = guideAction.label,
			TextSize = CAPTION + 2,
			Size = UDim2.new(1, 0, 0, actionHeight),
			LayoutOrder = 5,
			Parent = row,
		}, primaryRole(guideAction), actionHeight)
		actionButton.Activated:Connect(function()
			runPopupAction(guideAction)
		end)
	end
end

-- Seven dots for the guide chain: done (filled Kelp), current (larger, Foam with a Brass ring),
-- to do (hollow Mist ring). The header note spells the step out ("Step 3 of 7").
local function paintGuideDots(stepIndex: number, currentDone: boolean)
	for index, dot in guideDots do
		local stroke = dot:FindFirstChildOfClass("UIStroke")
		local isDone = index < stepIndex or (index == stepIndex and currentDone)
		local isCurrent = index == stepIndex and not currentDone
		local side = if isCurrent then DOT_CURRENT else DOT_SIZE
		dot.Size = UDim2.fromOffset(side, side)
		if isDone then
			dot.BackgroundColor3 = C.Kelp
			dot.BackgroundTransparency = 0
		elseif isCurrent then
			dot.BackgroundColor3 = C.Foam
			dot.BackgroundTransparency = 0
		else
			dot.BackgroundColor3 = C.Deep
			dot.BackgroundTransparency = 0
		end
		if stroke then
			stroke.Color = if isCurrent then C.Brass elseif isDone then C.Ink else C.Mist
			stroke.Thickness = if isCurrent then T.Stroke.Rim else T.Stroke.Hairline
		end
	end
end

-- Guide steps completed so far (nil before the first state arrives).
local function guideStepsDone(snapshot: Types.Snapshot): number?
	if not snapshot.quests then
		return nil
	end
	local step = GoalTracker.GuideStep(snapshot)
	if step then
		return step.index - 1 + (if step.quest.done then 1 else 0)
	end
	return GUIDE_COUNT
end

local function renderQuests(snapshot: Types.Snapshot)
	local quests: { Types.QuestView } = snapshot.quests or {}
	local guideStep = GoalTracker.GuideStep(snapshot)

	-- Completions since the last render: dailies that turned done, and guide steps passed.
	local newlyDone = 0
	local freshIds: { [string]: boolean } = {}
	local nextDoneById: { [string]: boolean } = {}
	for _, quest in quests do
		nextDoneById[quest.id] = quest.done
		if hasHydratedQuests and quest.done and previousDoneById[quest.id] == false then
			freshIds[quest.id] = true
			if quest.kind ~= "Guide" then
				newlyDone += 1
			end
		end
	end
	local guideDone = guideStepsDone(snapshot)
	if hasHydratedQuests and guideDone and previousGuideDone then
		newlyDone += math.max(guideDone - previousGuideDone, 0)
	end
	previousDoneById = nextDoneById
	previousGuideDone = guideDone
	hasHydratedQuests = true

	-- GUIDE section: chain dots above the current step.
	clearRows(guideList)
	guidePanel.Visible = guideStep ~= nil
	if guideStep then
		guideNote.Text = `Step {guideStep.index} of {guideStep.count}`
		paintGuideDots(guideStep.index, guideStep.quest.done)
		questRow(guideList, 2, guideStep.quest, guideStep, freshIds[guideStep.quest.id] == true)
	end

	-- DAILY QUESTS section.
	clearRows(dailyList)
	dailiesDone = 0
	dailiesTotal = 0
	for index, quest in quests do
		if quest.kind ~= "Guide" then
			dailiesTotal += 1
			if quest.done then
				dailiesDone += 1
			end
			questRow(dailyList, index, quest, nil, freshIds[quest.id] == true)
		end
	end
	dailyPanel.Visible = dailiesTotal > 0

	if newlyDone > 0 then
		AudioController.Play("QuestComplete")
		if not isOpen and not isDocked then
			unseenDone += newlyDone
			updateChrome()
			updateBadge(true)
			return
		end
	end
	updateChrome()
end

-- Next goals (after the guide) -------------------------------------------------------

local function buildGoalRow(parent: Frame, index: number): GoalRow
	local row = rowCard(parent, index, C.Brass:Lerp(C.Ink, 0.35))
	row.Name = "Goal" .. index
	Kit.Padding(row, 10, T.Space.S)
	Kit.List(row, Enum.FillDirection.Vertical, T.Space.XS)

	local actionHeight = if compact then Kit.Compact.ButtonHeight else DESKTOP_ACTION_HEIGHT
	local top = Kit.Frame({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, actionHeight),
		LayoutOrder = 1,
		Parent = row,
	})
	local title = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.Font,
		TextSize = CAPTION,
		TextColor3 = C.Foam,
		TextStrokeTransparency = 1,
		Size = UDim2.new(1, -(INLINE_ACTION_WIDTH + 6), 1, 0),
		Parent = top,
	})
	-- Goal buttons only navigate (open a tab), so they are Lagoon, not the primary Kelp.
	local button = Kit.RoleButton({
		Name = "GoalAction",
		Text = "",
		TextSize = CAPTION,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(INLINE_ACTION_WIDTH, actionHeight),
		Parent = top,
	}, "Lagoon", actionHeight)

	local progress = Kit.Frame({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 2,
		Parent = row,
	})
	local bar = Kit.ProgressBar({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, -56, 0, PROGRESS_HEIGHT),
		Parent = progress,
	}, C.Kelp)
	local percent = Kit.Label({
		Text = "",
		Font = Kit.Font,
		TextColor3 = C.Foam,
		TextSize = CAPTION,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 52, 1, 0),
		Parent = progress,
	})
	local detail = Kit.Label({
		Name = "Detail",
		Text = "",
		Font = Kit.FontBody,
		TextColor3 = C.Mist,
		TextSize = CAPTION,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = row,
	})
	return { frame = row, title = title, bar = bar, percent = percent, detail = detail, button = button }
end

local function fillGoalRow(row: GoalRow, goal: Goal)
	row.title.Text = goal.title
	row.detail.Text = goal.detail
	-- Tweened toward the new value; the bar only moves when the goal actually progresses.
	if row.frame:GetAttribute("Progress") ~= goal.progress then
		row.frame:SetAttribute("Progress", goal.progress)
		row.bar.set(goal.progress)
	end
	row.percent.Text = `{math.floor(goal.progress * 100)}%`
	local action = goal.action
	row.button.Visible = action ~= nil
	row.button.Text = if action then action.label else ""
end

local function setNextCard(title: string?, detail: string, action: Action?)
	hasNextCard = title ~= nil
	nextCardAction = action
	if title then
		nextCardTitle.Text = title
		nextCardDetail.Text = detail
		-- A new step or goal gets another chance to show its detail line.
		if title ~= nextCardKey then
			nextCardKey = title
			detailSuppressed = false
		end
		nextCardDetail.Visible = detail ~= "" and not detailSuppressed
		nextCardButton.Visible = action ~= nil
		nextCardButton.Text = if action then action.label else ""
		local role: Tokens.Role = primaryRole(action)
		if nextCardButton:GetAttribute("KitRole") ~= role then
			Kit.SetRole(nextCardButton, role)
		end
	end
	updateChrome()
end

-- Rebuilds goal rows only when the set of goals changes; otherwise updates text in
-- place so the once-a-second refresh never flickers.
local function renderGoals(snapshot: Types.Snapshot?)
	local goals = GoalTracker.Goals(snapshot, player)
	goalsPanel.Visible = #goals > 0
	local parts: { string } = {}
	for _, goal in goals do
		table.insert(parts, goal.id)
	end
	local signature = table.concat(parts, "|")
	if signature ~= goalSignature then
		goalSignature = signature
		for _, row in goalRows do
			row.frame:Destroy()
		end
		table.clear(goalRows)
		for index, goal in goals do
			local row = buildGoalRow(goalsList, index)
			local goalAction = goal.action
			row.button.Activated:Connect(function()
				-- Rows are rebuilt whenever the goal set changes, so this action stays current.
				runPopupAction(goalAction)
			end)
			table.insert(goalRows, row)
		end
	end
	for index, goal in goals do
		local row = goalRows[index]
		if row then
			fillGoalRow(row, goal)
		end
	end
end

-- LOGBOOK & EXPEDITIONS: one row each, opening Group C's pages. Text comes from the snapshot
-- fields LogbookService / ExpeditionService send (`logbook`, `expeditions`, `prestige.level`)
-- through the same pure helpers GoalTracker uses. Hidden until the guide is done, like NEXT GOALS.
local function renderLongLoops(snapshot: Types.Snapshot?)
	if not longPanel then
		return
	end
	local view = if snapshot then snapshot.logbook else nil
	longPanel.Visible = snapshot ~= nil and GoalTracker.GuideComplete(snapshot) and view ~= nil
	if not longPanel.Visible then
		return
	end

	-- Logbook: pages filled (count), stamps toward the next page (bar), this week's goals (detail).
	local stamps = if view and type(view.stamps) == "number" then view.stamps else 0
	local filled = Logbook.PagesFor(stamps)
	local count = stamps % Logbook.StampsPerPage
	local weeklyDone, weeklyTotal = 0, 0
	local weekly: { Types.QuestView } = if view and type(view.weekly) == "table" then view.weekly else {}
	for _, goal in weekly do
		weeklyTotal += 1
		if goal.done then
			weeklyDone += 1
		end
	end
	local pageLine = if filled >= Logbook.Pages
		then `{count} / {Logbook.StampsPerPage} stamps to a bonus page`
		else `{count} / {Logbook.StampsPerPage} stamps to page {filled + 1}`
	logbookRow.title.Text = Glossary.Logbook
	logbookRow.detail.Text = `{pageLine} · weekly goals {weeklyDone}/{weeklyTotal}`
	logbookRow.percent.Text = `{math.min(filled, Logbook.Pages)}/{Logbook.Pages}`
	local logbookProgress = count / Logbook.StampsPerPage
	if logbookRow.frame:GetAttribute("Progress") ~= logbookProgress then
		logbookRow.frame:SetAttribute("Progress", logbookProgress)
		logbookRow.bar.set(logbookProgress)
	end

	-- Expeditions: the open step nearest to done; every open chain finished reads DONE.
	local step = Expeditions.NextStep(snapshot)
	expeditionRow.title.Text = Glossary.Expeditions
	expeditionRow.detail.Text = if step then `{step.title} · {step.detail}` else "Every open expedition is finished."
	expeditionRow.percent.Text = if step then `{math.floor(step.progress * 100)}%` else "DONE"
	local expeditionProgress = if step then step.progress else 1
	if expeditionRow.frame:GetAttribute("Progress") ~= expeditionProgress then
		expeditionRow.frame:SetAttribute("Progress", expeditionProgress)
		expeditionRow.bar.set(expeditionProgress)
	end
end

-- Pinned card: the guide step while the chain runs, then the closest goal (D4).
local function renderNextCard(snapshot: Types.Snapshot?)
	if not nextCard then
		return
	end
	local step = GoalTracker.GuideStep(snapshot)
	if step and not step.quest.done then
		local prefix = `<font color="{richColor(C.Brass)}"><b>LEARN THE ROPES {step.index}/{step.count}</b></font>`
		setNextCard(`{prefix} - {escapeRich(step.quest.title)}`, step.hint, step.action)
		return
	end
	local goals = GoalTracker.Goals(snapshot, player)
	local top = goals[1]
	if top then
		local prefix = `<font color="{richColor(C.Brass)}"><b>NEXT GOAL</b></font>`
		setNextCard(`{prefix} - {escapeRich(top.title)}`, top.detail, top.action)
	else
		setNextCard(nil, "", nil)
	end
end

-- The daily reset time is plain Mist text: a fact, never styled as urgent.
local function refreshReset()
	local snapshot = ClientState.Snapshot
	if snapshot and snapshot.questResetIn then
		resetLabel.Text = "New quests in " .. Format.Duration(ClientState.Remaining(snapshot.questResetIn))
	end
end

-- ROBUX STORE after Learn the Ropes (or once anything was bought), INVITE after the first catch
-- (Config/Onboarding). Display only; both open Roblox's own prompts.
local function refreshStoreRow(snapshot: Types.Snapshot?)
	if not storeRow then
		return
	end
	local store = if snapshot then snapshot.store else nil
	local ownsSomething = store ~= nil and next(store.ownedKeys) ~= nil
	local showStore = not Onboarding.StoreButtonAfterGuide or Onboarding.GuideFinished(snapshot) or ownsSomething
	local catches = if snapshot then snapshot.stats.catches or 0 else 0
	local showInvite = catches >= Onboarding.InviteAfterCatches
	storeButton.Visible = showStore
	inviteButton.Visible = showInvite
	storeButton.Size = if showInvite
		then UDim2.new(1, -(INVITE_WIDTH + DESKTOP_COLUMN_GAP), 1, 0)
		else UDim2.fromScale(1, 1)
	inviteButton.Size = if showStore then UDim2.new(0, INVITE_WIDTH, 1, 0) else UDim2.fromScale(1, 1)
	storeRow.Visible = showStore or showInvite
end

-- Construction ------------------------------------------------------------------------

local function buildColumn()
	local gui = Kit.ScreenGui("Sidebar", 5)
	columnScale = Kit.AutoScale(gui)

	column = Kit.Frame({
		Name = "Column",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, WIDTH + 8, 1, 0),
		Parent = gui,
	})
	columnLayout = Kit.List(column, Enum.FillDirection.Vertical, DESKTOP_COLUMN_GAP)

	-- (a) QUESTS + trophy. Both open a panel (navigation), so Lagoon.
	topRow = Kit.Frame({
		Name = "TopRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, DESKTOP_ROW_HEIGHT),
		LayoutOrder = 1,
		Parent = column,
	})
	Kit.List(topRow, Enum.FillDirection.Horizontal, DESKTOP_COLUMN_GAP)
	questsButton = Kit.RoleButton({
		Name = "QuestsButton",
		Text = "QUESTS",
		TextSize = CAPTION,
		Size = UDim2.new(1, -(DESKTOP_ROW_HEIGHT + DESKTOP_COLUMN_GAP), 0, DESKTOP_ROW_HEIGHT),
		LayoutOrder = 1,
		Parent = topRow,
	}, "Lagoon", COMPACT_ROW_HEIGHT)
	ButtonIcon.Attach(questsButton, "Quests")
	questsButton.Activated:Connect(function()
		SidebarController.Toggle()
	end)
	-- Coral count badge (Kit.Badge): quests completed since the pop-up was last opened.
	questsBadge = Kit.Badge(questsButton, "")
	questsBadge.Name = "DoneBadge"
	questsBadge.Visible = false
	questsBadgeScale = Instance.new("UIScale")
	questsBadgeScale.Parent = questsBadge

	trophyButton = Kit.RoleButton({
		Name = "LeaderboardsTrophy",
		Text = "🏆",
		TextSize = T.Text.Button,
		Size = UDim2.fromOffset(DESKTOP_ROW_HEIGHT, DESKTOP_ROW_HEIGHT),
		LayoutOrder = 2,
		Parent = topRow,
	}, "Lagoon", COMPACT_ROW_HEIGHT)
	trophyButton.Activated:Connect(function()
		local current = handlers
		if current then
			current.openLeaderboard()
		end
	end)

	-- (b) Utility slot: the HUD's Daily-claim + "?" row lands here (MountUtility).
	utilitySlot = Kit.Frame({
		Name = "UtilitySlot",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Visible = false,
		Parent = column,
	})

	-- (c) The pinned next-step card.
	nextCard = Kit.Frame({
		Name = "NextStepCard",
		BackgroundColor3 = C.Abyss,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Visible = false,
		Parent = column,
	})
	Kit.Corner(nextCard, T.Radius.M)
	Kit.Trim(nextCard, C.Brass)
	-- Content goes in an inner frame: a list layout on the trimmed card itself would stack
	-- Kit.Trim's four corner plates in a column at the card's top-left.
	local nextCardContent = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = nextCard,
	})
	nextCardPadding = Kit.Padding(nextCardContent, 10, DESKTOP_CARD_PAD_Y)
	Kit.List(nextCardContent, Enum.FillDirection.Vertical, 6)
	nextCardTitle = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.Font,
		RichText = true,
		TextSize = CAPTION,
		TextColor3 = C.Foam,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = nextCardContent,
	})
	nextCardDetail = Kit.Label({
		Name = "Detail",
		Text = "",
		Font = Kit.FontBody,
		TextSize = CAPTION,
		TextColor3 = C.Mist,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = nextCardContent,
	})
	nextCardButton = Kit.RoleButton({
		Name = "NextStepAction",
		Text = "",
		TextSize = T.Text.Body,
		Size = UDim2.new(1, 0, 0, DESKTOP_CARD_ACTION),
		LayoutOrder = 3,
		Parent = nextCardContent,
	}, "Kelp", COMPACT_ROW_HEIGHT)
	nextCardButton.Activated:Connect(function()
		runAction(nextCardAction)
	end)

	-- (d) The Robux Store, straight under the pinned card where players already look (owner,
	-- 2026-12-18: it used to be the last row of the Shop list and was hard to find). Robux role:
	-- paid items only, never Sun.
	storeRow = Kit.Frame({
		Name = "StoreRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -8, 0, DESKTOP_ROW_HEIGHT),
		LayoutOrder = 4,
		Visible = false,
		Parent = column,
	})
	Kit.List(storeRow, Enum.FillDirection.Horizontal, DESKTOP_COLUMN_GAP)
	storeButton = Kit.RoleButton({
		Name = "RobuxStoreButton",
		Text = string.upper(Glossary.RobuxStore),
		TextSize = CAPTION,
		Size = UDim2.fromScale(1, 1),
		LayoutOrder = 1,
		Visible = false,
		Parent = storeRow,
	}, "Robux", COMPACT_ROW_HEIGHT)
	storeButton.Activated:Connect(function()
		local current = handlers
		if current then
			current.openStore()
		end
	end)
	-- Kelp ("go"): it starts something with a friend; never Robux or Sun.
	inviteButton = Kit.RoleButton({
		Name = "InviteButton",
		Text = string.upper(Glossary.Invite),
		TextSize = CAPTION,
		Size = UDim2.new(0, INVITE_WIDTH, 1, 0),
		LayoutOrder = 2,
		Visible = false,
		Parent = storeRow,
	}, "Kelp", COMPACT_ROW_HEIGHT)
	inviteButton.Activated:Connect(promptInvite)

	-- (e) "Sidebar" variant: the quest sections docked open under the store (non-modal).
	dockBody = Instance.new("ScrollingFrame")
	dockBody.Name = "QuestDock"
	dockBody.BackgroundTransparency = 1
	dockBody.BorderSizePixel = 0
	dockBody.ScrollBarThickness = 4
	dockBody.ScrollBarImageColor3 = C.Mist
	dockBody.ScrollingDirection = Enum.ScrollingDirection.Y
	dockBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	dockBody.CanvasSize = UDim2.fromOffset(0, 0)
	dockBody.Size = UDim2.new(1, -8, 0, 0)
	dockBody.LayoutOrder = 5
	dockBody.Visible = false
	dockBody.Parent = column
	Kit.List(dockBody, Enum.FillDirection.Vertical, 10)

	local function layoutColumn()
		compact = Kit.IsCompact()
		columnLayout.Padding = UDim.new(0, columnGap())

		-- Phones: QUESTS, the trophy (matches QUESTS) and the card action at Kit.HudRow's
		-- compact height, the same as the HUD's CLAIM / "?" row.
		local rowHeight = if compact then COMPACT_ROW_HEIGHT else DESKTOP_ROW_HEIGHT
		topRow.Size = UDim2.new(1, -8, 0, rowHeight)
		-- QUESTS fills the row beside the square trophy, exactly like CLAIM beside "?" below it.
		questsButton.Size = UDim2.new(1, -(rowHeight + DESKTOP_COLUMN_GAP), 0, rowHeight)
		questsButton.TextSize = if compact then T.Text.Body else CAPTION
		-- Kit re-derives the outline from TextSize (above); match the CLAIM label's weight instead.
		local outline = questsButton:FindFirstChild("TextOutline")
		if outline and outline:IsA("UIStroke") then
			outline.Thickness = ROW_LABEL_STROKE
		end
		trophyButton.Size = UDim2.fromOffset(rowHeight, rowHeight)
		storeRow.Size = UDim2.new(1, -8, 0, rowHeight)
		for _, rowButton in { storeButton, inviteButton } do
			rowButton.TextSize = if compact then T.Text.Body else CAPTION
			local rowOutline = rowButton:FindFirstChild("TextOutline")
			if rowOutline and rowOutline:IsA("UIStroke") then
				rowOutline.Thickness = ROW_LABEL_STROKE
			end
		end
		trophyButton.TextSize = if compact then T.Text.Title else T.Text.Button
		nextCardButton.Size = UDim2.new(1, 0, 0, if compact then COMPACT_ROW_HEIGHT else DESKTOP_CARD_ACTION)
		local padY = if compact then COMPACT_CARD_PAD_Y else DESKTOP_CARD_PAD_Y
		nextCardPadding.PaddingTop = UDim.new(0, padY)
		nextCardPadding.PaddingBottom = UDim.new(0, padY)

		-- A new viewport may have room for the detail line again.
		detailSuppressed = false
		nextCardDetail.Visible = nextCardDetail.Text ~= "" and hasNextCard
		relayout()
	end
	column:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutColumn)
	columnScale:GetPropertyChangedSignal("Scale"):Connect(layoutColumn)
	-- Kit.IsCompact reads the camera, which can report the real (phone) viewport after the gui
	-- and scale have settled; without this the column kept its desktop layout on a phone.
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutColumn)
	end
	for _, item: GuiObject in { topRow, utilitySlot, nextCard, storeRow } :: { GuiObject } do
		item:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
		item:GetPropertyChangedSignal("Visible"):Connect(relayout)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	layoutColumn()
end

-- The GUIDE / NEXT GOALS / DAILY QUESTS sections, built once into a host frame that moves
-- between the pop-up body and the dock.
local function buildSections()
	sectionsHost = Kit.Frame({
		Name = "QuestSections",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Kit.List(sectionsHost, Enum.FillDirection.Vertical, 10)

	-- GUIDE: chain dots, then the current step (the pinned card's superset).
	local guide, guideRows, note = section(sectionsHost, "Guide", "LEARN THE ROPES", 1, C.Brass)
	guidePanel = guide
	guideList = guideRows
	guideNote = note
	guidePanel.Visible = false
	local dots = Kit.Frame({
		Name = "ChainDots",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, DOT_CURRENT + 2),
		LayoutOrder = 1,
		Parent = guideRows,
	})
	dots:SetAttribute("Persistent", true) -- kept when clearRows rebuilds the step row
	local dotsLayout = Kit.List(dots, Enum.FillDirection.Horizontal, DOT_GAP)
	dotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	for index = 1, GUIDE_COUNT do
		local dot = Kit.Frame({
			Name = "Dot" .. index,
			BackgroundColor3 = C.Deep,
			Size = UDim2.fromOffset(DOT_SIZE, DOT_SIZE),
			LayoutOrder = index,
			Parent = dots,
		})
		Kit.Corner(dot, DOT_CURRENT)
		Kit.Stroke(dot, C.Mist, T.Stroke.Hairline)
		table.insert(guideDots, dot)
	end

	local goals, goalRowsFrame, goalsNote = section(sectionsHost, "Goals", "NEXT GOALS", 2, C.Brass)
	goalsPanel = goals
	goalsList = goalRowsFrame
	goalsNote.Text = "closest first"
	goalsPanel.Visible = false

	local daily, dailyRows = section(sectionsHost, "Quests", "DAILY QUESTS", 3, C.Brass)
	dailyPanel = daily
	dailyList = dailyRows
	-- The reset time sits under the rows in plain Mist (never Coral, never animated).
	local content = dailyRows.Parent
	resetLabel = Kit.Label({
		Name = "ResetNote",
		Text = "",
		Font = Kit.FontBody,
		TextColor3 = C.Mist,
		TextSize = CAPTION,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 3,
		Parent = content,
	})

	-- LOGBOOK & EXPEDITIONS: one OPEN row per long loop (Lagoon: they only navigate).
	local long, longRows = section(sectionsHost, "LongLoops", "LOGBOOK & EXPEDITIONS", 4, C.Brass)
	longPanel = long
	longPanel.Visible = false
	logbookRow = buildGoalRow(longRows, 1)
	logbookRow.frame.Name = "Logbook"
	logbookRow.button.Text = "OPEN"
	logbookRow.button.Activated:Connect(function()
		runPopupAction({ kind = "Logbook", target = "", label = "OPEN" })
	end)
	expeditionRow = buildGoalRow(longRows, 2)
	expeditionRow.frame.Name = "Expeditions"
	expeditionRow.button.Text = "OPEN"
	expeditionRow.button.Activated:Connect(function()
		runPopupAction({ kind = "Expedition", target = "", label = "OPEN" })
	end)
end

local function buildPopup()
	popupGui = Kit.ScreenGui("QuestsPopup", POPUP_DISPLAY_ORDER)
	popupGui.Enabled = false
	popupScale = Kit.AutoScale(popupGui)

	local backdrop = Kit.Button({
		Name = "Backdrop",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = POPUP_SCRIM,
		Parent = popupGui,
	})
	Kit.CoverTopInset(backdrop)
	backdrop.Activated:Connect(function()
		SidebarController.Close()
	end)

	-- Abyss body with Brass trim, the same shell as the other modals.
	popupWindow = Kit.Frame({
		Name = "QuestsWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(POPUP_MAX.X, POPUP_MAX.Y),
		Active = true, -- taps on the window must not fall through to the scrim
		ZIndex = 2,
		Parent = popupGui,
	})
	Kit.Corner(popupWindow, T.Radius.L)
	Kit.Gradient(popupWindow, C.Abyss:Lerp(C.Shoal, 0.22), C.Abyss)
	Kit.Trim(popupWindow, C.Brass)
	popupWindowScale = Instance.new("UIScale")
	popupWindowScale.Name = "OpenScale"
	popupWindowScale.Parent = popupWindow

	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = popupWindow,
	})
	Kit.Padding(content, POPUP_PADDING, POPUP_PADDING)

	-- Driftwood sign header: title + the one close button (Coral).
	popupHeader = Kit.Frame({
		Name = "Header",
		BackgroundColor3 = C.Driftwood,
		Size = UDim2.new(1, 0, 0, POPUP_DESKTOP_HEADER),
		Parent = content,
	})
	Kit.Corner(popupHeader, T.Radius.S)
	Kit.Gradient(popupHeader, C.Driftwood, C.DriftwoodDark)
	Kit.Stroke(popupHeader, C.Brass, T.Stroke.Rim)
	Kit.Gloss(popupHeader)
	local title = Kit.Label({
		Name = "Title",
		Text = "QUESTS",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Title,
		TextColor3 = C.Foam,
		TextWrapped = false,
		Position = UDim2.fromOffset(T.Space.M, 0),
		Size = UDim2.new(1, -(POPUP_DESKTOP_HEADER + T.Space.M * 2), 1, 0),
		Parent = popupHeader,
	})
	Kit.TextStroke(title, C.Ink, 1.6)
	popupClose = Kit.CloseButton({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(POPUP_DESKTOP_HEADER, POPUP_DESKTOP_HEADER),
		ZIndex = popupHeader.ZIndex + 2,
		Parent = popupHeader,
	}, TOUCH_FLOOR)
	popupClose.Activated:Connect(function()
		SidebarController.Close()
	end)

	popupBody = Instance.new("ScrollingFrame")
	popupBody.Name = "Body"
	popupBody.BackgroundTransparency = 1
	popupBody.BorderSizePixel = 0
	popupBody.ScrollBarThickness = 4
	popupBody.ScrollBarImageColor3 = C.Mist
	popupBody.ScrollingDirection = Enum.ScrollingDirection.Y
	popupBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	popupBody.CanvasSize = UDim2.fromOffset(0, 0)
	popupBody.Parent = content
	Kit.Padding(popupBody, 3, 3)
	Kit.List(popupBody, Enum.FillDirection.Vertical, 10)

	sectionsHost.Parent = popupBody

	local function layoutPopup()
		local isCompact = Kit.IsCompact()
		local scale = if popupScale.Scale > 0 then popupScale.Scale else 1
		local area = popupGui.AbsoluteSize / scale
		local share = if isCompact then POPUP_COMPACT_SHARE else POPUP_DESKTOP_SHARE
		local width = area.X * share.X
		local height = area.Y * share.Y
		if not isCompact then
			width = math.min(width, POPUP_MAX.X)
			height = math.min(height, POPUP_MAX.Y)
		end
		popupWindow.Size = UDim2.fromOffset(math.floor(width), math.floor(height))

		-- The close button meets the D6 touch floor on phones too.
		local headerHeight = if isCompact then TOUCH_FLOOR else POPUP_DESKTOP_HEADER
		popupHeader.Size = UDim2.new(1, 0, 0, headerHeight)
		popupClose.Size = UDim2.fromOffset(headerHeight, headerHeight)
		title.Size = UDim2.new(1, -(headerHeight + T.Space.M * 2), 1, 0)
		popupBody.Position = UDim2.fromOffset(0, headerHeight + T.Space.S)
		popupBody.Size = UDim2.new(1, 0, 1, -(headerHeight + T.Space.S))
	end
	popupGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutPopup)
	popupScale:GetPropertyChangedSignal("Scale"):Connect(layoutPopup)
	popupGui.Parent = player:WaitForChild("PlayerGui")
	layoutPopup()
end

-- The A/B arm the server assigned (Player attribute HudQuestsMode); "Popup" until it arrives.
local function readHudMode()
	local value = player:GetAttribute("HudQuestsMode")
	hudMode = if value == "Sidebar" then "Sidebar" else "Popup"
	relayout() -- the mode decides the column's top (placeColumn), then applies the dock
end

-- Public API ---------------------------------------------------------------------------

-- Wired by the client bootstrap: how to run a guide/goal action and open the
-- leaderboards (keeps this controller free of HUD requires).
function SidebarController.SetHandlers(value: Handlers)
	handlers = value
end

-- Hosts another controller's row (the HUD's Daily-claim + "?" guide row) in the column,
-- between the QUESTS row and the pinned card. The row keeps its own height.
function SidebarController.MountUtility(row: Frame)
	if utilityRow and utilityRow ~= row and utilityRow.Parent == utilitySlot then
		utilityRow.Parent = nil
	end
	utilityRow = row
	row.AnchorPoint = Vector2.zero
	row.Position = UDim2.fromOffset(0, 0)
	row.Size = UDim2.new(1, 0, 0, row.Size.Y.Offset)
	row.LayoutOrder = 1
	row.Parent = utilitySlot
	utilitySlot.Visible = true
end

-- Called just before the pop-up opens (the bootstrap closes HUD panels and the leaderboards).
function SidebarController.OnOpen(fn: () -> ())
	table.insert(openListeners, fn)
end

function SidebarController.IsOpen(): boolean
	return isOpen
end

-- The quest layout in use: "Sidebar" only while the docked list actually has room.
function SidebarController.GetMode(): HudQuestsMode
	return if isDocked then "Sidebar" else "Popup"
end

function SidebarController.Open()
	if isOpen or not popupGui then
		return
	end
	-- Sidebar variant: the list is already open in the column; bring it back to the top.
	if isDocked then
		dockBody.CanvasPosition = Vector2.zero
		return
	end
	-- A bite needs the screen.
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	for _, fn in openListeners do
		fn()
	end
	isOpen = true
	-- Opening the pop-up is "looking": the completion badge clears.
	unseenDone = 0
	updateBadge()
	popupBody.CanvasPosition = Vector2.zero
	popupGui.Enabled = true
	if Kit.ReducedMotion() then
		popupWindowScale.Scale = 1
	else
		popupWindowScale.Scale = Motion.PanelInFrom
		TweenService:Create(popupWindowScale, Motion.PanelIn, { Scale = 1 }):Play()
	end
	if Kit.PreferredInput() == "Gamepad" then
		GuiService.SelectedObject = popupClose
	end
end

function SidebarController.Close()
	if not isOpen then
		return
	end
	isOpen = false
	popupGui.Enabled = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(popupGui) then
		GuiService.SelectedObject = if Kit.PreferredInput() == "Gamepad" and questsButton.Visible
			then questsButton
			else nil
	end
end

function SidebarController.Toggle()
	if isOpen then
		SidebarController.Close()
	else
		SidebarController.Open()
	end
end

function SidebarController.Init()
	compact = Kit.IsCompact()
	buildSections()
	buildColumn()
	buildPopup()
	readHudMode()
end

function SidebarController.Start()
	ClientState.OnState(function(snapshot: Types.Snapshot)
		renderQuests(snapshot)
		renderGoals(snapshot)
		renderNextCard(snapshot)
		renderLongLoops(snapshot)
		refreshStoreRow(snapshot)
		refreshReset()
	end)
	task.spawn(function()
		while true do
			task.wait(GOAL_REFRESH_SECONDS)
			local snapshot = ClientState.Snapshot
			if snapshot and GoalTracker.GuideComplete(snapshot) then
				renderGoals(snapshot)
				renderNextCard(snapshot)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(30)
			refreshReset()
		end
	end)

	player:GetAttributeChangedSignal("HudQuestsMode"):Connect(readHudMode)

	-- A bite needs the screen: get the pop-up out of the reeling minigame's way.
	player:GetAttributeChangedSignal("FishingState"):Connect(function()
		if isOpen and player:GetAttribute("FishingState") == "Biting" then
			SidebarController.Close()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if isOpen and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			SidebarController.Close()
		end
	end)
end

return SidebarController
