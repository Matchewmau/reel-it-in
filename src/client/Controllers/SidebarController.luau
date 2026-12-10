--!strict
-- Quest log and session records boards in riveted iron/steel nautical style.
--
-- Phase 1 additions:
--   * The guide row carries the step's one-tap action ("GO FISH" on step 1).
--   * After the guide chain, a NEXT GOALS block: the next Gold purchase with
--     Gold still needed + an ETA at the current GoldPerSec, and the nearest Fish
--     Index milestone, closest first (GoalTracker).
--   * Phones: the quest boards stay collapsed behind the QUESTS toggle, and a
--     small "next step" card under it shows the guide step (or top goal) with
--     its action button, so a new player never has to open anything to start.
--   * A leaderboard button (trophy next to the toggle on phones, a full-width
--     button under the boards on desktop).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Rarities = require(Shared.Config.Rarities)
local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local AudioController = require(script.Parent.AudioController)
local Kit = require(script.Parent.Parent.UI.Kit)

type Action = GoalTracker.Action
type Goal = GoalTracker.Goal

export type Handlers = {
	runAction: (action: Action) -> (),
	openLeaderboard: () -> (),
}

type GoalRow = {
	frame: Frame,
	title: TextLabel,
	fill: Frame,
	percent: TextLabel,
	detail: TextLabel,
	button: TextButton,
}

local WIDTH = 282
local GOAL_REFRESH_SECONDS = 1 -- goal text follows Gold / GoldPerSec once a second
local DESKTOP_ACTION_HEIGHT = 30
local INLINE_ACTION_WIDTH = 92
local TROPHY_SIZE = 46
local Theme = Kit.Theme
local INK = Theme.PanelDark
local ROW_BG = Color3.fromHex("#101622")
local STEEL = Theme.Steel
local STEEL_EDGE = Color3.fromRGB(112, 128, 150)
local BRASS = Theme.Brass
local SKY_TOP = Color3.fromRGB(92, 206, 255)
local SKY_BOT = Color3.fromRGB(38, 128, 210)
local GOLD_TOP = Color3.fromRGB(255, 214, 78)
local GOLD_BOT = Color3.fromRGB(204, 134, 28)
local GOOD_TOP = Color3.fromRGB(64, 218, 96)
local GOOD_BOT = Color3.fromRGB(28, 140, 56)
local MUTED = Theme.SubText

local MEDALS: { { top: Color3, bot: Color3, rim: Color3 } } = {
	{ top = Color3.fromRGB(255, 218, 86), bot = Color3.fromRGB(198, 132, 24), rim = Color3.fromRGB(255, 242, 174) },
	{ top = Color3.fromRGB(224, 234, 248), bot = Color3.fromRGB(132, 146, 166), rim = Color3.fromRGB(246, 250, 255) },
	{ top = Color3.fromRGB(232, 166, 112), bot = Color3.fromRGB(148, 86, 44), rim = Color3.fromRGB(248, 204, 164) },
}

local SidebarController = {}

local questList: Frame
local bestList: Frame
local bestPanel: Frame
local resetLabel: TextLabel
local toggle: TextButton
local desktopCollapseBtn: TextButton
local scroll: ScrollingFrame
local openQuests = 0
local collapsed = false
local desktopCollapsed = false
local hasBestCatches = false
local compact = false
local hasHydratedQuests = false
local previousDoneById: { [string]: boolean } = {}
local previousGuideId: string? = nil

local handlers: Handlers? = nil
local goalsPanel: Frame
local goalsList: Frame
local goalRows: { GoalRow } = {}
local goalSignature = ""
local nextCard: Frame
local nextCardTitle: TextLabel
local nextCardDetail: TextLabel
local nextCardButton: TextButton
local nextCardAction: Action? = nil
local trophyButton: TextButton
local hasNextCard = false

local function runAction(action: Action?)
	local current = handlers
	if action and current then
		current.runAction(action)
	end
end

local function escapeRich(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function clearRows(frame: Frame)
	for _, child in frame:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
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
		BackgroundColor3 = Color3.fromRGB(58, 70, 88),
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Kit.Corner(panel, 8)
	Kit.Gradient(panel, Color3.fromRGB(76, 90, 110), Color3.fromRGB(36, 44, 58))
	Kit.Trim(panel, edge)

	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	Kit.Padding(content, 8, 8)
	Kit.List(content, Enum.FillDirection.Vertical, 6)

	local header = Kit.Frame({
		Name = "Header",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 0, 28),
		LayoutOrder = 1,
		Parent = content,
	})
	Kit.Corner(header, 5)
	Kit.Gradient(header, Color3.fromRGB(96, 112, 134), Color3.fromRGB(46, 56, 74))
	Kit.Stroke(header, INK, 1.5)
	Kit.Gloss(header)

	local heading = Kit.Label({
		Text = title,
		Font = Kit.FontHeavy,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -16, 1, 0),
		Parent = header,
	})
	Kit.TextStroke(heading, INK, 1.4)

	local note = Kit.Label({
		Text = "",
		Font = Kit.FontBody,
		TextColor3 = Color3.fromHex("#C8D4E4"),
		TextSize = 12,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(0.52, 0),
		Size = UDim2.new(0.48, -10, 1, 0),
		Parent = header,
	})
	local list = Kit.Frame({
		Name = "Rows",
		BackgroundColor3 = Theme.Panel,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = content,
	})
	Kit.Corner(list, 5)
	Kit.Stroke(list, INK, 1)
	Kit.Padding(list, 8, 8)
	Kit.List(list, Enum.FillDirection.Vertical, 8)
	return panel, list, note, header
end

local function updateToggle()
	toggle.Visible = compact
	scroll.Visible = not compact or not collapsed
	toggle.Text = if collapsed then `QUESTS  ({openQuests})  +` else "CLOSE QUESTS  -"
	if desktopCollapseBtn then
		desktopCollapseBtn.Visible = not compact
		desktopCollapseBtn.Text = if desktopCollapsed then "+" else "-"
	end
	if resetLabel then
		resetLabel.Size = UDim2.new(0.48, if compact then -10 else -34, 1, 0)
	end
	local hideDesktopBody = (not compact) and desktopCollapsed
	if questList then
		questList.Visible = not hideDesktopBody
	end
	if bestPanel then
		bestPanel.Visible = hasBestCatches and not hideDesktopBody
	end
	if goalsList then
		goalsList.Visible = not hideDesktopBody
	end
	if nextCard then
		nextCard.Visible = compact and collapsed and hasNextCard
	end
	if trophyButton then
		trophyButton.Visible = compact
	end
end

local function renderQuests(quests: { Types.QuestView }, guideStep: GoalTracker.GuideStepInfo?)
	clearRows(questList)
	openQuests = 0
	local completedAny = false
	local nextDoneById: { [string]: boolean } = {}
	local currentGuideId: string? = nil
	for index, quest in quests do
		nextDoneById[quest.id] = quest.done
		if quest.kind == "Guide" then
			currentGuideId = quest.id
		end
		if hasHydratedQuests and quest.done and previousDoneById[quest.id] == false then
			completedAny = true
		end
		if not quest.done then
			openQuests += 1
		end
		local isGuide = quest.kind == "Guide"
		local row = Kit.Frame({
			BackgroundColor3 = ROW_BG,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = index,
			Parent = questList,
		})
		Kit.Corner(row, 5)
		Kit.Stroke(
			row,
			if isGuide and not quest.done then Color3.fromRGB(134, 104, 46) else Color3.fromRGB(36, 48, 66),
			1
		)
		Kit.Padding(row, 10, 8)
		Kit.List(row, Enum.FillDirection.Vertical, 4)

		local title = quest.title
		if isGuide then
			local stepText = if guideStep then ` {guideStep.index}/{guideStep.count}` else ""
			title = `<font color="#FFD044"><b>GUIDE{stepText}</b></font> - ` .. escapeRich(title)
		end
		Kit.Label({
			Name = "Objective",
			Text = title,
			Font = Kit.Font,
			RichText = isGuide,
			TextColor3 = if quest.done then MUTED else Theme.Text,
			TextSize = 14,
			TextStrokeTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Parent = row,
		})

		local progress = Kit.Frame({
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 17),
			LayoutOrder = 2,
			Parent = row,
		})
		local track = Kit.Frame({
			BackgroundColor3 = Color3.fromRGB(34, 44, 58),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, -78, 0, 8),
			Parent = progress,
		})
		Kit.Corner(track, 4)
		Kit.Stroke(track, INK, 1)

		local fraction = if quest.goal > 0 then math.clamp(quest.progress / quest.goal, 0, 1) else 0
		local fill = Kit.Frame({
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(fraction, 1),
			Visible = fraction > 0,
			Parent = track,
		})
		Kit.Corner(fill, 4)
		local fillTop = if quest.done then GOOD_TOP elseif isGuide then GOLD_TOP else SKY_TOP
		local fillBot = if quest.done then GOOD_BOT elseif isGuide then GOLD_BOT else SKY_BOT
		Kit.Gradient(fill, fillTop, fillBot)

		local counterColor = if quest.done then Theme.Good elseif isGuide then Theme.Gold else SKY_TOP
		Kit.Label({
			Text = if quest.done then "DONE" else `{Format.Number(quest.progress)}/{Format.Number(quest.goal)}`,
			Font = Kit.Font,
			TextColor3 = counterColor,
			TextSize = 13,
			TextStrokeTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 74, 1, 0),
			Parent = progress,
		})
		if not quest.done then
			Kit.Label({
				Text = "Reward: " .. quest.reward,
				Font = Kit.FontBody,
				TextColor3 = Color3.fromHex("#DAE2EE"),
				TextSize = 13,
				TextStrokeTransparency = 1,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 3,
				Parent = row,
			})
		end
		local guideAction = if isGuide and not quest.done and guideStep then guideStep.action else nil
		if guideAction then
			local actionButton = Kit.ActionButton({
				Name = "GuideAction",
				Text = guideAction.label,
				TextSize = 14,
				Size = UDim2.new(1, 0, 0, DESKTOP_ACTION_HEIGHT),
				LayoutOrder = 4,
				Parent = row,
			}, Theme.Good)
			actionButton.Activated:Connect(function()
				runAction(guideAction)
			end)
		end
	end
	if hasHydratedQuests and previousGuideId ~= nil and currentGuideId ~= previousGuideId then
		completedAny = true
	end
	previousDoneById = nextDoneById
	previousGuideId = currentGuideId
	hasHydratedQuests = true
	if completedAny then
		AudioController.Play("QuestComplete")
	end
	updateToggle()
end

local function renderBest(catches: { Types.BestCatch })
	clearRows(bestList)
	hasBestCatches = #catches > 0
	bestPanel.Visible = hasBestCatches and not ((not compact) and desktopCollapsed)
	for index, entry in catches do
		local species = Creatures.Get(entry.speciesId)
		local isSelf = entry.userId == Players.LocalPlayer.UserId
		local row = Kit.Frame({
			BackgroundColor3 = if isSelf then Color3.fromRGB(28, 40, 58) else ROW_BG,
			Size = UDim2.new(1, 0, 0, 42),
			LayoutOrder = index,
			Parent = bestList,
		})
		Kit.Corner(row, 5)
		Kit.Stroke(row, if isSelf then Color3.fromRGB(92, 128, 174) else Color3.fromRGB(36, 48, 66), 1)

		local medalStyle = MEDALS[index]
		local medal = Kit.Frame({
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 6, 0.5, 0),
			Size = UDim2.fromOffset(30, 30),
			BackgroundColor3 = if medalStyle then Color3.new(1, 1, 1) else STEEL,
			Parent = row,
		})
		Kit.Corner(medal, 15)
		if medalStyle then
			Kit.Gradient(medal, medalStyle.top, medalStyle.bot)
			Kit.Stroke(medal, medalStyle.rim, 1.5)
		else
			Kit.Stroke(medal, INK, 1)
		end

		Kit.Label({
			Text = "#" .. index,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = if medalStyle then Color3.fromRGB(40, 26, 10) else Theme.Text,
			TextSize = 13,
			TextStrokeTransparency = 1,
			Font = Kit.FontHeavy,
			Size = UDim2.fromScale(1, 1),
			Parent = medal,
		})
		Kit.Label({
			Text = entry.name,
			Font = Kit.Font,
			TextSize = 14,
			TextStrokeTransparency = 1,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			Position = UDim2.fromOffset(44, 3),
			Size = UDim2.new(1, -118, 0, 19),
			Parent = row,
		})
		Kit.Label({
			Text = if species then species.name else "Unknown",
			Font = Kit.FontBody,
			TextColor3 = if species then Rarities.Get(species.rarity).color else MUTED,
			TextSize = 13,
			TextStrokeTransparency = 1,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			Position = UDim2.fromOffset(44, 21),
			Size = UDim2.new(1, -118, 0, 17),
			Parent = row,
		})
		Kit.Label({
			Text = Format.Weight(entry.weight),
			Font = Kit.Font,
			TextSize = 13,
			TextStrokeTransparency = 1,
			TextColor3 = Color3.fromRGB(246, 240, 224),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 0),
			Size = UDim2.new(0, 68, 1, 0),
			Parent = row,
		})
	end
end

-- Next goals (after the guide) -------------------------------------------------------

local function buildGoalRow(index: number): GoalRow
	local row = Kit.Frame({
		Name = "Goal" .. index,
		BackgroundColor3 = ROW_BG,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = index,
		Parent = goalsList,
	})
	Kit.Corner(row, 5)
	Kit.Stroke(row, Color3.fromRGB(134, 104, 46), 1)
	Kit.Padding(row, 10, 8)
	Kit.List(row, Enum.FillDirection.Vertical, 4)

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
		TextSize = 14,
		TextStrokeTransparency = 1,
		Size = UDim2.new(1, -(INLINE_ACTION_WIDTH + 6), 1, 0),
		Parent = top,
	})
	local button = Kit.ActionButton({
		Name = "GoalAction",
		Text = "",
		TextSize = 13,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(INLINE_ACTION_WIDTH, actionHeight),
		Parent = top,
	}, Theme.Accent)

	local progress = Kit.Frame({
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 17),
		LayoutOrder = 2,
		Parent = row,
	})
	local track = Kit.Frame({
		BackgroundColor3 = Color3.fromRGB(34, 44, 58),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, -56, 0, 8),
		Parent = progress,
	})
	Kit.Corner(track, 4)
	Kit.Stroke(track, INK, 1)
	local fill = Kit.Frame({
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	})
	Kit.Corner(fill, 4)
	Kit.Gradient(fill, GOLD_TOP, GOLD_BOT)
	local percent = Kit.Label({
		Text = "",
		Font = Kit.Font,
		TextColor3 = Theme.Gold,
		TextSize = 13,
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
		TextColor3 = Color3.fromHex("#DAE2EE"),
		TextSize = 13,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = row,
	})
	return { frame = row, title = title, fill = fill, percent = percent, detail = detail, button = button }
end

local function fillGoalRow(row: GoalRow, goal: Goal)
	row.title.Text = goal.title
	row.detail.Text = goal.detail
	row.fill.Size = UDim2.fromScale(goal.progress, 1)
	row.fill.Visible = goal.progress > 0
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
		nextCardButton.Visible = action ~= nil
		nextCardButton.Text = if action then action.label else ""
	end
	updateToggle()
end

-- Rebuilds goal rows only when the set of goals changes; otherwise updates text in
-- place so the once-a-second refresh never flickers.
local function renderGoals(snapshot: Types.Snapshot?)
	local goals = GoalTracker.Goals(snapshot, Players.LocalPlayer)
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
			local row = buildGoalRow(index)
			local goalAction = goal.action
			row.button.Activated:Connect(function()
				-- Rows are rebuilt whenever the goal set changes, so this action stays current.
				runAction(goalAction)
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

-- Phone card: the guide step while the chain runs, then the closest goal.
local function renderNextCard(snapshot: Types.Snapshot?)
	if not nextCard then
		return
	end
	local step = GoalTracker.GuideStep(snapshot)
	if step and not step.quest.done then
		setNextCard(`GUIDE {step.index}/{step.count} - {step.quest.title}`, step.hint, step.action)
		return
	end
	local goals = GoalTracker.Goals(snapshot, Players.LocalPlayer)
	local top = goals[1]
	if top then
		setNextCard(`NEXT GOAL - {top.title}`, top.detail, top.action)
	else
		setNextCard(nil, "", nil)
	end
end

local function refreshReset()
	local snapshot = ClientState.Snapshot
	if snapshot and snapshot.questResetIn then
		resetLabel.Text = "Reset " .. Format.Duration(ClientState.Remaining(snapshot.questResetIn))
	end
end

function SidebarController.Init()
	local gui = Kit.ScreenGui("Sidebar", 5)
	local scale = Kit.AutoScale(gui)
	compact = Kit.IsCompact()
	collapsed = compact
	local column = Kit.Frame({
		Name = "Column",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(if compact then 10 else 20, if compact then 10 else 16),
		Size = UDim2.new(0, WIDTH + 8, 1, -164),
		Parent = gui,
	})

	toggle = Kit.Button({
		Name = "Toggle",
		Text = "QUESTS",
		Font = Kit.FontHeavy,
		TextSize = 14,
		TextStrokeTransparency = 1,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(156, 46),
		Parent = column,
	})
	Kit.TextStroke(toggle, INK, 1.4)
	Kit.Gradient(toggle, Color3.fromRGB(72, 86, 108), INK)
	Kit.Trim(toggle, BRASS)
	Kit.Gloss(toggle)
	Kit.HoverScale(toggle, 1.04)
	toggle.Activated:Connect(function()
		collapsed = not collapsed
		updateToggle()
	end)

	scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Boards"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = STEEL_EDGE
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = column
	Kit.Padding(scroll, 3, 3)
	local layout = Kit.List(scroll, Enum.FillDirection.Vertical, 10)

	local _, quests, reset, questHeader = section(scroll, "Quests", "ACTIVE QUESTS", 1, BRASS)
	questList = quests
	resetLabel = reset

	desktopCollapseBtn = Kit.Button({
		Name = "DesktopCollapse",
		Text = "-",
		Font = Kit.FontHeavy,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = questHeader.ZIndex + 2,
		Parent = questHeader,
	})
	Kit.Corner(desktopCollapseBtn, 5)
	Kit.Gradient(desktopCollapseBtn, Color3.fromRGB(78, 94, 118), Color3.fromRGB(34, 44, 62))
	Kit.Stroke(desktopCollapseBtn, BRASS, 1.3)
	Kit.TextStroke(desktopCollapseBtn, INK, 1.2)
	Kit.HoverScale(desktopCollapseBtn, 1.08)

	local best, bestRows = section(scroll, "BestCatches", "SERVER BEST CATCHES", 2, STEEL_EDGE)
	bestPanel = best
	bestList = bestRows
	bestPanel.Visible = false

	local goals, goalRowsFrame, goalsNote = section(scroll, "Goals", "NEXT GOALS", 0, Theme.Gold)
	goalsPanel = goals
	goalsList = goalRowsFrame
	goalsNote.Text = "closest first"
	goalsPanel.Visible = false

	-- Desktop: all-time leaderboards under the boards.
	local boardsButton = Kit.ActionButton({
		Name = "LeaderboardsButton",
		Text = "🏆  ALL-TIME LEADERBOARDS",
		TextSize = 14,
		Size = UDim2.new(1, -8, 0, 36),
		LayoutOrder = 10,
		Parent = scroll,
	}, Color3.fromRGB(176, 124, 40))
	boardsButton.Activated:Connect(function()
		local current = handlers
		if current then
			current.openLeaderboard()
		end
	end)

	-- Phones: trophy button beside the QUESTS toggle.
	trophyButton = Kit.ActionButton({
		Name = "LeaderboardsTrophy",
		Text = "🏆",
		TextSize = 20,
		Position = UDim2.fromOffset(164, 0),
		Size = UDim2.fromOffset(TROPHY_SIZE, TROPHY_SIZE),
		Visible = compact,
		Parent = column,
	}, Color3.fromRGB(176, 124, 40))
	trophyButton.Activated:Connect(function()
		local current = handlers
		if current then
			current.openLeaderboard()
		end
	end)

	-- Phones: the next-step card under the toggle while the boards are collapsed.
	nextCard = Kit.Frame({
		Name = "NextStepCard",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = column,
	})
	Kit.Corner(nextCard, 8)
	Kit.Gradient(nextCard, Color3.fromRGB(76, 90, 110), Color3.fromRGB(36, 44, 58))
	Kit.Trim(nextCard, BRASS)
	Kit.Padding(nextCard, 10, 8)
	Kit.List(nextCard, Enum.FillDirection.Vertical, 6)
	nextCardTitle = Kit.Label({
		Name = "Title",
		Text = "",
		Font = Kit.Font,
		TextSize = 14,
		TextColor3 = Theme.Gold,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = nextCard,
	})
	nextCardDetail = Kit.Label({
		Name = "Detail",
		Text = "",
		Font = Kit.FontBody,
		TextSize = 13,
		TextColor3 = Color3.fromHex("#DAE2EE"),
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = nextCard,
	})
	nextCardButton = Kit.ActionButton({
		Name = "NextStepAction",
		Text = "",
		TextSize = 16,
		Size = UDim2.new(1, 0, 0, Kit.Compact.ButtonHeight),
		LayoutOrder = 3,
		Parent = nextCard,
	}, Theme.Good)
	nextCardButton.Activated:Connect(function()
		runAction(nextCardAction)
	end)

	local function resize()
		local newCompact = Kit.IsCompact()
		if compact ~= newCompact then
			compact = newCompact
			collapsed = compact
		end
		column.Position = UDim2.fromOffset(if compact then 10 else 20, if compact then 10 else 16)
		local top = if compact then 52 else 0
		local available = math.max(0, column.AbsoluteSize.Y / scale.Scale - top)
		local height = math.min(available, layout.AbsoluteContentSize.Y / scale.Scale + 8)
		scroll.Position = UDim2.fromOffset(0, top)
		scroll.Size = UDim2.new(1, 0, 0, height)
		updateToggle()
	end
	desktopCollapseBtn.Activated:Connect(function()
		desktopCollapsed = not desktopCollapsed
		updateToggle()
		resize()
	end)
	column:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(resize)
	scale:GetPropertyChangedSignal("Scale"):Connect(resize)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	resize()
end

-- Wired by the client bootstrap: how to run a guide/goal action and open the
-- leaderboards (keeps this controller free of HUD requires).
function SidebarController.SetHandlers(value: Handlers)
	handlers = value
end

function SidebarController.Start()
	ClientState.OnState(function(snapshot: Types.Snapshot)
		renderQuests(snapshot.quests or {}, GoalTracker.GuideStep(snapshot))
		renderGoals(snapshot)
		renderNextCard(snapshot)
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
	Net.Event("BestCatches").OnClientEvent:Connect(renderBest)
	task.spawn(function()
		local response = Net.Invoke("GetBestCatches")
		if response.ok then
			renderBest(response.catches :: { Types.BestCatch })
		end
	end)
	task.spawn(function()
		while true do
			task.wait(30)
			refreshReset()
		end
	end)
end

return SidebarController
