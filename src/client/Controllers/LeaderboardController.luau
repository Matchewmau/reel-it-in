--!strict
-- All-time leaderboards panel (Phase 1.6): tabs for the three persistent boards
-- served by LeaderboardService, a Global / Friends filter on Heaviest Catch, the
-- local player's row highlighted, and a refresh that respects the server's rate
-- limit. Opened from the sidebar. Phones get taller tap targets and a shorter
-- panel that fits the smallest landscape preset.
--
-- Read-only: renders server responses and the player's own snapshot stats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Parent.UI.Kit)

type BoardKey = Types.LeaderboardBoardKey
type Entry = Types.LeaderboardEntry
type Scope = "Global" | "Friends"

type BoardSpec = {
	key: BoardKey,
	label: string,
	youLabel: string,
	format: (value: number) -> string,
	friends: boolean, -- has a Friends filter (server: LeaderboardService FRIENDS_BOARDS)
}

local Theme = Kit.Theme
local DISPLAY_ORDER = 12 -- above the HUD (10), below the reeling minigame (20)
local REFRESH_COOLDOWN = 2.5 -- seconds; the server allows one request per 2 s
local STALE_AFTER = 30 -- seconds; reopening after this refetches automatically
local GLOBAL_TOP = 10 -- rows the global boards return (LeaderboardService TOP_COUNT)

local DESKTOP_SIZE = Vector2.new(540, 500)
local COMPACT_SIZE = Vector2.new(520, 430)
local DESKTOP_ROW = 38
local COMPACT_ROW = 40
local DESKTOP_CONTROL = 34

local SELF_FILL = Color3.fromRGB(58, 48, 20)
local ROW_FILL = Color3.fromHex("#101622")
local MEDALS = {
	Color3.fromRGB(255, 208, 68),
	Color3.fromRGB(206, 218, 236),
	Color3.fromRGB(222, 150, 96),
}

local BOARDS: { BoardSpec } = {
	{
		key = "heaviest",
		label = "HEAVIEST",
		youLabel = "Your heaviest catch",
		format = Format.Weight,
		friends = true,
	},
	{
		key = "richest",
		label = "GOLD EARNED",
		youLabel = "Your lifetime Gold",
		format = Format.Number,
		friends = false,
	},
	{
		key = "mythics",
		label = "MYTHICS",
		youLabel = "Your Mythic catches",
		format = function(value: number): string
			return Format.Number(value)
		end,
		friends = false,
	},
}

local LeaderboardController = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local root: Frame
local list: ScrollingFrame
local statusLabel: TextLabel
local youLabel: TextLabel
local updatedLabel: TextLabel
local refreshButton: TextButton
local scopeRow: Frame
local tabButtons: { [BoardKey]: TextButton } = {}
local scopeButtons: { [Scope]: TextButton } = {}

local isOpen = false
local activeBoard: BoardKey = "heaviest"
local activeScope: Scope = "Global"
local globalBoards: { [string]: { Entry } }? = nil
local globalFetchedAt = -math.huge
local friendsEntries: { Entry }? = nil
local friendsCount = 0
local friendsFetchedAt = -math.huge
local lastRequestAt = -math.huge
local loading = false
local lastError: string? = nil
local openListeners: { () -> () } = {}

local function boardSpec(key: BoardKey): BoardSpec
	for _, spec in BOARDS do
		if spec.key == key then
			return spec
		end
	end
	return BOARDS[1]
end

local function ownValue(key: BoardKey): number
	local snapshot = ClientState.Snapshot
	if not snapshot then
		return 0
	end
	if key == "heaviest" then
		return snapshot.stats.heaviestKg
	elseif key == "richest" then
		return math.floor(snapshot.stats.goldEarned)
	end
	return snapshot.stats.mythicsCaught
end

-- Rendering ---------------------------------------------------------------------------

local function clearList()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

-- A UIGradient also tints the button's text, so it stays a light shade (white to grey)
-- and the colour lives in BackgroundColor3; a dark gradient would turn white labels black.
local TOGGLE_SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 196))
local TOGGLE_ACTIVE = Color3.fromRGB(240, 186, 64)
local TOGGLE_IDLE = Color3.fromRGB(52, 64, 84)

local function styleToggle(button: TextButton, active: boolean)
	button.BackgroundColor3 = if active then TOGGLE_ACTIVE else TOGGLE_IDLE
	button.TextColor3 = if active then Color3.fromRGB(40, 26, 8) else Color3.new(1, 1, 1)
end

local function currentEntries(): ({ Entry }?, boolean)
	if activeBoard == "heaviest" and activeScope == "Friends" then
		return friendsEntries, true
	end
	local boards = globalBoards
	return if boards then boards[activeBoard] else nil, false
end

local function makeRow(entry: Entry, index: number, spec: BoardSpec, rowHeight: number)
	local isSelf = entry.userId == player.UserId
	local row = Kit.Frame({
		Name = "Row" .. index,
		BackgroundColor3 = if isSelf then SELF_FILL else ROW_FILL,
		Size = UDim2.new(1, -6, 0, rowHeight),
		LayoutOrder = index,
		Parent = list,
	})
	Kit.Corner(row, 6)
	Kit.Stroke(row, if isSelf then Theme.Gold else Color3.fromRGB(36, 48, 66), if isSelf then 2 else 1)

	local medalColor = MEDALS[entry.rank]
	local badge = Kit.Label({
		Text = `#{entry.rank}`,
		Font = Kit.FontHeavy,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if medalColor then Color3.fromRGB(40, 26, 10) else Theme.Text,
		BackgroundColor3 = medalColor or Theme.Steel,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(40, rowHeight - 10),
		Parent = row,
	})
	Kit.Corner(badge, 6)

	Kit.Label({
		Text = if isSelf then `{entry.name} (You)` else entry.name,
		Font = Kit.Font,
		TextSize = 15,
		TextColor3 = if isSelf then Theme.Gold else Theme.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -170, 1, 0),
		Parent = row,
	})
	Kit.Label({
		Text = spec.format(entry.value),
		Font = Kit.FontHeavy,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(246, 240, 224),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0, 110, 1, 0),
		Parent = row,
	})
end

local renderMeta: () -> ()

local function render()
	if not root then
		return
	end
	local spec = boardSpec(activeBoard)
	for key, button in tabButtons do
		styleToggle(button, key == activeBoard)
	end
	scopeRow.Visible = spec.friends
	for scope, button in scopeButtons do
		styleToggle(button, scope == activeScope)
	end

	clearList()
	local entries = currentEntries()
	local rowHeight = if Kit.IsCompact() then COMPACT_ROW else DESKTOP_ROW
	if entries then
		for index, entry in entries do
			makeRow(entry, index, spec, rowHeight)
		end
	end
	renderMeta()
end

-- Status, footer and refresh button only (cheap; runs every second while open).
renderMeta = function()
	if not root then
		return
	end
	local spec = boardSpec(activeBoard)
	local entries, isFriends = currentEntries()
	local selfRank: number? = nil
	if entries then
		for _, entry in entries do
			if entry.userId == player.UserId then
				selfRank = entry.rank
			end
		end
	end

	if loading and not entries then
		statusLabel.Text = "Loading..."
	elseif lastError and not entries then
		statusLabel.Text = lastError
	elseif entries and #entries == 0 then
		statusLabel.Text = if isFriends
			then "None of your friends have a catch on record yet. Invite them to the Basin!"
			else "No records yet. Be the first!"
	else
		statusLabel.Text = ""
	end
	statusLabel.Visible = statusLabel.Text ~= ""

	local rankText = if selfRank
		then `You are #{selfRank}`
		elseif isFriends then "Catch something to join your friends' board"
		else `Not in the top {GLOBAL_TOP} yet`
	youLabel.Text = `{spec.youLabel}: {spec.format(ownValue(activeBoard))}  ·  {rankText}`

	local fetchedAt = if isFriends then friendsFetchedAt else globalFetchedAt
	if fetchedAt > -math.huge then
		local age = os.clock() - fetchedAt
		local scopeText = if isFriends then `{friendsCount} friends played` else "Global"
		updatedLabel.Text = `{scopeText} · updated {if age < 60 then "just now" else Format.Duration(age) .. " ago"}`
	else
		updatedLabel.Text = ""
	end

	local cooling = os.clock() - lastRequestAt < REFRESH_COOLDOWN
	refreshButton.Interactable = not cooling and not loading
	refreshButton.Text = if loading then "..." elseif cooling then "WAIT" else "REFRESH"
end

-- Requests -----------------------------------------------------------------------------

local function fetch()
	if loading or os.clock() - lastRequestAt < REFRESH_COOLDOWN then
		return
	end
	loading = true
	lastRequestAt = os.clock()
	lastError = nil
	render()
	local wantFriends = activeBoard == "heaviest" and activeScope == "Friends"
	task.spawn(function()
		if wantFriends then
			local response = Net.Invoke("GetFriendsLeaderboard", "heaviest")
			if response.ok and type(response.entries) == "table" then
				friendsEntries = response.entries :: { Entry }
				friendsCount = if type(response.friendCount) == "number" then response.friendCount else 0
				friendsFetchedAt = os.clock()
			else
				lastError = tostring(response.error or "Couldn't load your friends' board.")
			end
		else
			local response = Net.Invoke("GetLeaderboards")
			if response.ok and type(response.boards) == "table" then
				globalBoards = response.boards :: { [string]: { Entry } }
				globalFetchedAt = os.clock()
			else
				lastError = tostring(response.error or "Couldn't load the leaderboards.")
			end
		end
		loading = false
		render()
		-- Re-enable the refresh button once the cooldown has passed.
		task.delay(REFRESH_COOLDOWN, renderMeta)
	end)
end

local function fetchIfStale()
	local isFriends = activeBoard == "heaviest" and activeScope == "Friends"
	local fetchedAt = if isFriends then friendsFetchedAt else globalFetchedAt
	if os.clock() - fetchedAt >= STALE_AFTER then
		fetch()
	else
		render()
	end
end

-- Construction ------------------------------------------------------------------------

local function makeToggle(parent: Instance, text: string, order: number, height: number): TextButton
	local button = Kit.Button({
		Text = text,
		Font = Kit.FontHeavy,
		TextSize = 13,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	})
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = TOGGLE_SHADE
	shade.Parent = button
	styleToggle(button, false)
	Kit.Stroke(button, Theme.Brass, 1.3)
	Kit.Padding(button, 12, 0)
	Kit.HoverScale(button, 1.04)
	return button
end

local function build()
	gui = Kit.ScreenGui("Leaderboards", DISPLAY_ORDER)
	gui.Enabled = false
	Kit.AutoScale(gui)
	local compact = Kit.IsCompact()
	local controlHeight = if compact then Kit.Compact.ButtonHeight else DESKTOP_CONTROL
	local size = if compact then COMPACT_SIZE else DESKTOP_SIZE

	local backdrop = Kit.Button({
		Name = "Backdrop",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.5,
		Size = UDim2.new(1, 0, 1, 80),
		Position = UDim2.fromOffset(0, -40),
		Parent = gui,
	})
	backdrop.Activated:Connect(function()
		LeaderboardController.Close()
	end)

	root = Kit.Panel({
		Name = "LeaderboardPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		ZIndex = 2,
		Parent = gui,
	})
	Kit.Gradient(root, Color3.fromRGB(54, 66, 86), Color3.fromRGB(22, 30, 42))
	Kit.Trim(root, Theme.Brass)

	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	})
	Kit.Padding(content, 12, 10)
	Kit.List(content, Enum.FillDirection.Vertical, 8)

	-- Header: title + close.
	local header = Kit.Frame({
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, controlHeight),
		LayoutOrder = 1,
		Parent = content,
	})
	local title = Kit.Label({
		Text = "ALL-TIME LEADERBOARDS",
		Font = Kit.FontHeavy,
		TextSize = if compact then 18 else 20,
		TextColor3 = Theme.Gold,
		TextWrapped = false,
		Size = UDim2.new(1, -(controlHeight + 8), 1, 0),
		Parent = header,
	})
	Kit.TextStroke(title, Theme.PanelDark, 1.6)
	local closeButton = Kit.ActionButton({
		Name = "Close",
		Text = "X",
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(controlHeight, controlHeight),
		Parent = header,
	}, Theme.Danger)
	closeButton.Activated:Connect(function()
		LeaderboardController.Close()
	end)

	-- Board tabs.
	local tabs = Kit.Frame({
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, controlHeight),
		LayoutOrder = 2,
		Parent = content,
	})
	Kit.List(tabs, Enum.FillDirection.Horizontal, 6)
	for index, spec in BOARDS do
		local key: BoardKey = spec.key
		local button = makeToggle(tabs, spec.label, index, controlHeight)
		button.Name = "Tab_" .. key
		tabButtons[key] = button
		button.Activated:Connect(function()
			if activeBoard ~= key then
				activeBoard = key
				fetchIfStale()
			end
		end)
	end

	-- Scope filter (Heaviest only) + refresh.
	local controls = Kit.Frame({
		Name = "Controls",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, controlHeight),
		LayoutOrder = 3,
		Parent = content,
	})
	scopeRow = Kit.Frame({
		Name = "Scope",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -120, 1, 0),
		Parent = controls,
	})
	Kit.List(scopeRow, Enum.FillDirection.Horizontal, 6)
	for index, scope: Scope in { "Global", "Friends" } :: { Scope } do
		local button = makeToggle(scopeRow, string.upper(scope), index, controlHeight)
		button.Name = "Scope_" .. scope
		scopeButtons[scope] = button
		button.Activated:Connect(function()
			if activeScope ~= scope then
				activeScope = scope
				fetchIfStale()
			end
		end)
	end
	refreshButton = Kit.ActionButton({
		Name = "Refresh",
		Text = "REFRESH",
		TextSize = 13,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(110, controlHeight),
		Parent = controls,
	}, Theme.Accent)
	refreshButton.Activated:Connect(fetch)

	-- Rows.
	local footerHeight = if compact then 40 else 44
	local listHeight = size.Y - 20 - controlHeight * 3 - 8 * 4 - footerHeight
	list = Instance.new("ScrollingFrame")
	list.Name = "Rows"
	list.BackgroundColor3 = Theme.PanelDark
	list.BackgroundTransparency = 0.2
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.Size = UDim2.new(1, 0, 0, listHeight)
	list.LayoutOrder = 4
	list.Parent = content
	Kit.Corner(list, 6)
	Kit.Padding(list, 4, 4)
	Kit.List(list, Enum.FillDirection.Vertical, 4)

	statusLabel = Kit.Label({
		Name = "Status",
		Text = "",
		Font = Kit.FontBody,
		TextSize = 15,
		TextColor3 = Theme.SubText,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 60),
		LayoutOrder = 0,
		Visible = false,
		Parent = list,
	})

	-- Footer: own value + rank, last update.
	local footer = Kit.Frame({
		Name = "Footer",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, footerHeight),
		LayoutOrder = 5,
		Parent = content,
	})
	youLabel = Kit.Label({
		Name = "You",
		Text = "",
		Font = Kit.Font,
		TextSize = 14,
		TextColor3 = Theme.Gold,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 0.55),
		Parent = footer,
	})
	updatedLabel = Kit.Label({
		Name = "Updated",
		Text = "",
		Font = Kit.FontBody,
		TextSize = 12,
		TextColor3 = Theme.SubText,
		TextWrapped = false,
		Position = UDim2.fromScale(0, 0.55),
		Size = UDim2.fromScale(1, 0.45),
		Parent = footer,
	})

	gui.Parent = player:WaitForChild("PlayerGui")
end

-- Public API ---------------------------------------------------------------------------

function LeaderboardController.IsOpen(): boolean
	return isOpen
end

-- Called just before the panel opens (the HUD closes its own panels here).
function LeaderboardController.OnOpen(fn: () -> ())
	table.insert(openListeners, fn)
end

function LeaderboardController.Open(board: BoardKey?)
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	for _, fn in openListeners do
		fn()
	end
	if board then
		activeBoard = board
	end
	isOpen = true
	gui.Enabled = true
	fetchIfStale()
end

function LeaderboardController.Close()
	isOpen = false
	if gui then
		gui.Enabled = false
	end
end

function LeaderboardController.Toggle()
	if isOpen then
		LeaderboardController.Close()
	else
		LeaderboardController.Open()
	end
end

function LeaderboardController.Init()
	build()
	render()
end

function LeaderboardController.Start()
	-- A bite needs the screen: get out of the way of the reeling minigame.
	player:GetAttributeChangedSignal("FishingState"):Connect(function()
		if isOpen and player:GetAttribute("FishingState") == "Biting" then
			LeaderboardController.Close()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if isOpen and input.KeyCode == Enum.KeyCode.Escape then
			LeaderboardController.Close()
		end
	end)
	ClientState.OnState(function()
		if isOpen then
			render()
		end
	end)
	-- Keep "updated N ago" and the refresh cooldown honest while open.
	task.spawn(function()
		while true do
			task.wait(1)
			if isOpen and not loading then
				renderMeta()
			end
		end
	end)
end

return LeaderboardController
