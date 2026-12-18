--!strict
-- F3 Angler's Logbook pop-up (retention build, Group C). One-way API: LogbookPage.Open().
-- Group B adds the entry point (a Quests pop-up row; see research_notes/Build/groupC_long_loops.md).
--
-- Shows, from snapshot.logbook only (LogbookService builds it; the client never decides
-- progress or rewards): this week's five goals with their progress, the stamp bar to the next
-- page, the season's milestone pages (pieces, chase bait, title) and the season pieces owned.
-- Countdowns are the server's own end times (seasonEndsAt / weekEndsAt) against
-- Workspace:GetServerTimeNow(), the fixed Saturday 14:00 UTC beat; nothing here is urgent and
-- nothing points at a purchase (the Logbook is free and has no streaks).
--
-- The pop-up builds itself on first Open (its own ScreenGui, the shared Modal shell) and
-- re-renders on every new snapshot while open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local Logbook = require(Shared.Config.Logbook)
local Titles = require(Shared.Config.Titles)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)

local C = Kit.Color
local T = Kit.Tokens

local DISPLAY_ORDER = 30 -- over the HUD (10) and the reel (20); a pop-up, like the Leaderboards
local Z = 50 -- Modal's default layer; content sits at Z + 3 and up
local ROW_HEIGHT = 58
local BAR_HEIGHT = 10
local COUNTDOWN_TICK = 1 -- seconds between subtitle countdown refreshes while open
local DAY = 24 * 60 * 60
local MILESTONE_KINDS = { "cosmetic", "chase", "title" }

local LogbookPage = {}

local modal: Modal.Handle? = nil
local tickRunning = false
local detailsSheet: Kit.DetailsSheet? = nil -- HOW IT WORKS (stamp rules), over the Logbook window

local function untilText(endsAt: number?): string
	if not endsAt then
		return "-"
	end
	local left = math.max(0, endsAt - Workspace:GetServerTimeNow())
	if left >= DAY then
		return `{left // DAY}d {(left % DAY) // 3600}h`
	end
	return Format.Duration(left)
end

local function label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local lbl = Kit.Label({
		Text = text,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = Z + 4,
		Parent = parent,
	})
	if props then
		for key, value in props do
			(lbl :: any)[key] = value
		end
	end
	return lbl
end

local function section(parent: Instance, order: number, text: string)
	local header = label(parent, text, {
		Font = Kit.FontHeavy,
		TextColor3 = C.Brass,
		LayoutOrder = order,
		Size = UDim2.new(1, -8, 0, 24),
	})
	Kit.TextStroke(header, C.Ink, 1.3)
end

local function card(parent: Instance, order: number, height: number): Frame
	local row = Kit.Frame({
		BackgroundColor3 = C.Shoal,
		Size = UDim2.new(1, -8, 0, height),
		LayoutOrder = order,
		ZIndex = Z + 3,
		Parent = parent,
	})
	Kit.Corner(row, T.Radius.M)
	Kit.Stroke(row, C.Ink, T.Stroke.Hairline)
	return row
end

local function bar(parent: Instance, fraction: number, color: Color3, position: UDim2, size: UDim2)
	local progress = Kit.ProgressBar({
		Position = position,
		Size = size,
		ZIndex = Z + 4,
		Parent = parent,
	}, color)
	progress.set(math.clamp(fraction, 0, 1), true)
end

local function baitName(id: string): string
	local def = Baits.Get(id)
	return if def then def.name else id
end

-- One line for what a page pays besides its Gold and bait.
local function milestoneText(reward: Logbook.PageReward, kind: string): string?
	if kind == "cosmetic" and reward.cosmeticId then
		local def = Logbook.GetCosmetic(reward.cosmeticId)
		return if def then def.name else nil
	elseif kind == "chase" and reward.chaseBait then
		return `{reward.chaseBait.amount}x {baitName(reward.chaseBait.id)}`
	elseif kind == "title" and reward.titleId then
		local def = Titles.Get(reward.titleId)
		return if def then `"{def.name}" title` else nil
	end
	return nil
end

local function subtitleFor(view: { [string]: any }?): string
	if not view then
		return "Loading your Logbook..."
	end
	local theme = Logbook.ThemeOf(view.season)
	return `{theme.name}, week {Logbook.WeekInSeason(view.week)} of {Logbook.WeeksPerSeason}. `
		.. `New goals in {untilText(view.weekEndsAt)}; season ends in {untilText(view.seasonEndsAt)}.`
end

local function render()
	local handle = modal
	if not handle then
		return
	end
	local body = handle.Body
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local snapshot = ClientState.Snapshot :: any
	local view = if snapshot then snapshot.logbook else nil
	handle.SetSubtitle(subtitleFor(view))
	if type(view) ~= "table" then
		return
	end
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	-- Weekly goals ------------------------------------------------------------------------
	section(body, nextOrder(), `THIS WEEK (+{Logbook.StampsPerWeekly} stamps each)`)
	for _, goal in view.weekly do
		local row = card(body, nextOrder(), ROW_HEIGHT)
		local done = goal.done == true
		label(row, goal.title, {
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(1, -110, 0, 22),
			TextColor3 = if done then C.Mist else C.Foam,
		})
		label(row, if done then "DONE" else `{goal.progress} / {goal.goal}`, {
			Font = Kit.FontHeavy,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = if done then C.Kelp else C.Foam,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 6),
			Size = UDim2.fromOffset(90, 22),
		})
		bar(
			row,
			if done then 1 else goal.progress / math.max(1, goal.goal),
			if done then C.Kelp else C.Lagoon,
			UDim2.new(0, 12, 1, -(BAR_HEIGHT + 10)),
			UDim2.new(1, -24, 0, BAR_HEIGHT)
		)
	end

	-- Pages -------------------------------------------------------------------------------
	local stamps: number = view.stamps
	local pages = Logbook.PagesFor(stamps)
	local next = pages + 1
	section(body, nextOrder(), "PAGES")
	local pageCard = card(body, nextOrder(), ROW_HEIGHT + 22)
	local reward = Logbook.PageReward(next, view.season)
	local pays: { string } = {}
	if reward.gold then
		table.insert(pays, "Gold")
	end
	if reward.bait then
		table.insert(pays, `{reward.bait.amount}x {baitName(reward.bait.id)}`)
	end
	for _, kind in MILESTONE_KINDS do
		local text = milestoneText(reward, kind)
		if text then
			table.insert(pays, text)
		end
	end
	label(
		pageCard,
		if next > Logbook.Pages
			then `Bonus page {next} (all {Logbook.Pages} pages filled!)`
			else `Page {next} of {Logbook.Pages}`,
		{ Font = Kit.FontHeavy, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 22) }
	)
	label(pageCard, `Pays: {table.concat(pays, ", ")}`, {
		TextColor3 = C.Mist,
		Position = UDim2.fromOffset(12, 28),
		Size = UDim2.new(1, -110, 0, 20),
	})
	label(pageCard, `{stamps % Logbook.StampsPerPage} / {Logbook.StampsPerPage}`, {
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 28),
		Size = UDim2.fromOffset(90, 20),
	})
	bar(
		pageCard,
		(stamps % Logbook.StampsPerPage) / Logbook.StampsPerPage,
		C.Brass,
		UDim2.new(0, 12, 1, -(BAR_HEIGHT + 10)),
		UDim2.new(1, -24, 0, BAR_HEIGHT)
	)

	-- Milestone pages of this season (pieces, chase bait, title), claimed or still ahead.
	for page = 1, Logbook.Pages do
		local pageReward = Logbook.PageReward(page, view.season)
		local parts: { string } = {}
		for _, kind in MILESTONE_KINDS do
			local text = milestoneText(pageReward, kind)
			if text then
				table.insert(parts, text)
			end
		end
		if #parts > 0 then
			local claimed = page <= view.pagesClaimed
			local row = card(body, nextOrder(), 30)
			label(row, `Page {page}: {table.concat(parts, " + ")}`, {
				Position = UDim2.fromOffset(12, 5),
				Size = UDim2.new(1, -96, 0, 20),
				TextColor3 = if claimed then C.Mist else C.Foam,
			})
			label(row, if claimed then "EARNED" else "", {
				Font = Kit.FontHeavy,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Kelp,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 5),
				Size = UDim2.fromOffset(80, 20),
			})
		end
	end

	-- Season pieces -------------------------------------------------------------------------
	section(body, nextOrder(), "SEASON PIECES")
	local owned: { [string]: boolean } = {}
	if type(view.cosmetics) == "table" then
		for _, id in view.cosmetics do
			owned[id] = true
		end
	end
	local theme = Logbook.ThemeOf(view.season)
	for _, kind in { "Bobber", "Line", "PondTrim" } do
		local id = theme.cosmetics[kind]
		local def = if id then Logbook.GetCosmetic(id) else nil
		if def then
			local row = card(body, nextOrder(), 30)
			local swatch = Kit.Frame({
				BackgroundColor3 = def.colors[1],
				Position = UDim2.fromOffset(10, 7),
				Size = UDim2.fromOffset(16, 16),
				ZIndex = Z + 4,
				Parent = row,
			})
			Kit.Corner(swatch, T.Radius.XS)
			Kit.Stroke(swatch, C.Ink, T.Stroke.Hairline)
			label(row, def.name, { Position = UDim2.fromOffset(34, 5), Size = UDim2.new(1, -130, 0, 20) })
			label(row, if owned[id] then "OWNED" else "", {
				Font = Kit.FontHeavy,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = C.Kelp,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 5),
				Size = UDim2.fromOffset(80, 20),
			})
		end
	end

	-- One short line; the stamp rules are behind HOW IT WORKS (studio pass 2: the footer was a
	-- 208-character, three-line paragraph on phones).
	label(body, "Free for everyone. No streaks: a missed day costs nothing.", {
		TextColor3 = C.Mist,
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	local howButton = Kit.DetailsButton({ LayoutOrder = nextOrder(), ZIndex = Z + 3, Parent = body }, "HOW IT WORKS")
	howButton.Activated:Connect(function()
		local sheet = detailsSheet
		if sheet then
			sheet.Open("Angler's Logbook", {
				{
					heading = "Stamps",
					lines = {
						`+{Logbook.StampsPerDaily} for each daily quest.`,
						`+{Logbook.StampsPerWeekly} for each weekly goal.`,
						`Every {Logbook.StampsPerPage} stamps fill a page, and each page pays.`,
					},
				},
				{
					heading = "Seasons",
					lines = {
						`A season lasts {Logbook.WeeksPerSeason} weeks; stamps stay until it ends.`,
						"No streaks: a missed day costs nothing.",
						`Every season's pieces and title come back every {#Logbook.Themes} seasons.`,
					},
				},
			})
		end
	end)
end

local function build(): Modal.Handle
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Kit.ScreenGui("Logbook", DISPLAY_ORDER)
	Kit.AutoScale(gui)
	gui.Parent = playerGui
	local handle = Modal.Create(gui, {
		name = "Logbook",
		title = "ANGLER'S LOGBOOK",
		subtitle = "",
		size = {
			desktop = UDim2.fromScale(0.62, 0.8),
			compact = UDim2.fromScale(0.86, 0.88),
			max = Vector2.new(560, 620),
		},
		zIndex = Z,
		body = "Scroll",
	})
	detailsSheet = Kit.DetailsSheet(handle.Window)
	local body = handle.Body
	if body:IsA("ScrollingFrame") then
		body.AutomaticCanvasSize = Enum.AutomaticSize.Y
		body.CanvasSize = UDim2.new()
	end
	local layout = Kit.List(body, Enum.FillDirection.Vertical, T.Space.S)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	ClientState.OnState(function()
		if handle.IsOpen() then
			render()
		end
	end)
	return handle
end

-- Opens the Logbook (builds it on first use).
function LogbookPage.Open()
	local handle: Modal.Handle = modal or build()
	modal = handle
	render()
	handle.Open()
	if not tickRunning then
		tickRunning = true
		task.spawn(function()
			while modal and modal.IsOpen() do
				local snapshot = ClientState.Snapshot :: any
				modal.SetSubtitle(subtitleFor(if snapshot then snapshot.logbook else nil))
				task.wait(COUNTDOWN_TICK)
			end
			tickRunning = false
		end)
	end
end

function LogbookPage.Close()
	if modal then
		modal.Close()
	end
end

return LogbookPage
