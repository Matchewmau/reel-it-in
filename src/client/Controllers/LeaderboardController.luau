--!strict
-- Leaderboards panel (Phase 1.6): tabs for the three persistent boards served by
-- LeaderboardService, a Global / Friends filter on Heaviest Catch, the local player's
-- row highlighted, and a refresh that respects the server's rate limit. Opened from the
-- sidebar's trophy. Phones get taller tap targets and a shorter panel that fits the
-- smallest landscape preset.
--
-- A fourth tab, THIS SERVER, is the Server Best Catches board (each player's heaviest catch
-- since this server started, BestCatchService). It moved here from the quest sidebar
-- (reports/HUD content and popup panels.md, decision D3: it is a ranking, not a quest). It is
-- pushed live by the BestCatches event, so it has no refresh; late joiners fetch it once.
--
-- Read-only: renders server responses and the player's own snapshot stats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Tokens = require(script.Parent.Parent.UI.Tokens)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Parent.UI.Kit)
local SocialController = require(script.Parent.SocialController) -- F1: INVITE on the Friends filter

type BoardKey = Types.LeaderboardBoardKey
type Entry = Types.LeaderboardEntry
type BestCatch = Types.BestCatch
type Scope = "Global" | "Friends"
-- The persistent boards plus "server" (this server's best catches, live).
export type TabKey = BoardKey | "server"

type BoardSpec = {
	key: BoardKey,
	label: string,
	youLabel: string,
	format: (value: number) -> string,
	friends: boolean, -- has a Friends filter (server: LeaderboardService FRIENDS_BOARDS)
}

-- Lagoon tokens: Abyss panel with Brass trim, a Deep well for the list, Shoal raised rows,
-- Lagoon for tabs and Refresh (navigation), Coral for close, Brass marks "you".
local C = Kit.Color
local T = Kit.Tokens
local DISPLAY_ORDER = 12 -- above the HUD (10), below the reeling minigame (20)
local REFRESH_COOLDOWN = 2.5 -- seconds; the server allows one request per 2 s
local STALE_AFTER = 30 -- seconds; reopening after this refetches automatically
local GLOBAL_TOP = 10 -- rows the global boards return (LeaderboardService TOP_COUNT)

local DESKTOP_SIZE = Vector2.new(540, 500)
local COMPACT_SIZE = Vector2.new(520, 430)
local DESKTOP_ROW = 38
local COMPACT_ROW = 40
local DESKTOP_CONTROL = 34
local DESKTOP_SERVER_ROW = 42 -- This Server rows carry two lines (player, species)
local COMPACT_SERVER_ROW = 46
local PIP_SIZE = 6
local SERVER_LABEL = "THIS SERVER"

local SELF_FILL = C.Shoal:Lerp(C.Brass, 0.22)
local ROW_FILL = C.Shoal
-- Podium medals are a placement convention, not a role colour: first place reuses Brass,
-- silver and bronze stay local.
local MEDALS = {
	C.Brass,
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
		-- Counts Mythic and Secret catches (FishingService: Mythic or rarer), so a player is never
		-- behind on the board for landing the rarer fish. The store key stays MythicsCaught_v1.
		key = "mythics",
		label = "MYTHIC+",
		youLabel = "Your Mythic + Secret catches",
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
local serverNote: TextLabel
local tabButtons: { [TabKey]: TextButton } = {}
local scopeButtons: { [Scope]: TextButton } = {}
local inviteButton: TextButton? = nil -- F1: shown with the Friends filter; opens Roblox's invite on tap

local isOpen = false
local activeBoard: TabKey = "heaviest"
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
local serverCatches: { BestCatch } = {}
local serverLoaded = false

local function boardSpec(key: TabKey): BoardSpec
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

-- Tabs and the scope filter are Lagoon role buttons. The selected one keeps the full Lagoon
-- face with a Brass rim (the active-tab rule); the others sit back as Deep chips with Mist text.
-- They stay pressable, so they are not painted Disabled ("can't use").
local IDLE_FACE = C.Deep:Lerp(C.Shoal, 0.6)
-- Brightness only: a UIGradient on a TextButton also multiplies its text, so the colour lives
-- in BackgroundColor3 and the gradient just darkens the lower half (toward Deep).
local IDLE_TAB = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(1, Color3.new(0.76, 0.76, 0.76)),
})

local function styleToggle(button: TextButton, active: boolean)
	Kit.SetRole(button, "Lagoon")
	local rim = button:FindFirstChild("Rim")
	if active then
		if rim and rim:IsA("UIStroke") then
			rim.Color = C.Brass
			rim.Transparency = 0
		end
		return
	end
	local gradient = button:FindFirstChild("LipGradient")
	if gradient and gradient:IsA("UIGradient") then
		gradient.Color = IDLE_TAB
	end
	button.BackgroundColor3 = IDLE_FACE
	if rim and rim:IsA("UIStroke") then
		rim.Color = C.Shoal
		rim.Transparency = 0.35 -- Kit's resting rim transparency (the active tab sets 0)
	end
	button.TextColor3 = C.Mist
end

local function currentEntries(): ({ Entry }?, boolean)
	if activeBoard == "heaviest" and activeScope == "Friends" then
		return friendsEntries, true
	end
	local boards = globalBoards
	if not boards or activeBoard == "server" then
		return nil, false
	end
	return boards[activeBoard], false
end

local function rankBadge(row: Frame, rank: number, height: number)
	local medalColor = MEDALS[rank]
	local badge = Kit.Label({
		Text = `#{rank}`,
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if medalColor then C.Ink else C.Foam,
		BackgroundColor3 = medalColor or C.Deep,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(40, height - 10),
		Parent = row,
	})
	Kit.Corner(badge, T.Radius.XS + 2)
end

-- One This Server row: rank, player, species (rarity colour + pips) and weight. Names are
-- plain text (RichText off), so a player name can never inject markup.
local function makeServerRow(entry: BestCatch, index: number, rowHeight: number)
	local species = Creatures.Get(entry.speciesId)
	local isSelf = entry.userId == player.UserId
	local row = Kit.Frame({
		Name = "Server" .. index,
		BackgroundColor3 = if isSelf then SELF_FILL else ROW_FILL,
		Size = UDim2.new(1, -6, 0, rowHeight),
		LayoutOrder = index,
		Parent = list,
	})
	Kit.Corner(row, T.Radius.S)
	Kit.Stroke(row, if isSelf then C.Brass else C.Ink, if isSelf then 2 else 1)
	rankBadge(row, index, rowHeight)

	local lineHeight = math.floor((rowHeight - 6) / 2)
	Kit.Label({
		Name = "Player",
		Text = if isSelf then `{entry.name} (You)` else entry.name,
		Font = Kit.Font,
		RichText = false,
		TextSize = T.Text.Caption,
		TextColor3 = if isSelf then C.Brass else C.Foam,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Position = UDim2.fromOffset(54, 3),
		Size = UDim2.new(1, -180, 0, lineHeight),
		Parent = row,
	})
	-- Rarity reads three ways: the species name in its rarity colour, the tier pips beside the
	-- weight, and (for colour-blind players) the pip count alone.
	local speciesLabel = Kit.Label({
		Name = "Species",
		Text = if species then species.name else "Unknown",
		Font = Kit.Font,
		RichText = false,
		TextSize = T.Text.Caption,
		TextColor3 = if species then Kit.RarityColor(species.rarity) else C.Mist,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Position = UDim2.fromOffset(54, 3 + lineHeight),
		Size = UDim2.new(1, -180, 0, lineHeight),
		Parent = row,
	})
	Kit.TextStroke(speciesLabel, C.Ink, 1)
	local weightLabel = Kit.Label({
		Name = "Weight",
		Text = Format.Weight(entry.weight),
		Font = Kit.FontHeavy,
		TextSize = T.Text.Body,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 2),
		Size = UDim2.fromOffset(110, lineHeight),
		Parent = row,
	})
	Kit.TextStroke(weightLabel, C.Ink, 1.2)
	if species then
		local pips = Kit.RarityPips(row, species.rarity, PIP_SIZE)
		pips.AnchorPoint = Vector2.new(1, 0.5)
		pips.Position = UDim2.new(1, -12, 0, 3 + lineHeight + lineHeight / 2)
	end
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
	Kit.Corner(row, T.Radius.S)
	Kit.Stroke(row, if isSelf then C.Brass else C.Ink, if isSelf then 2 else 1)

	rankBadge(row, entry.rank, rowHeight)

	Kit.Label({
		Text = if isSelf then `{entry.name} (You)` else entry.name,
		Font = Kit.Font,
		TextSize = T.Text.Body,
		TextColor3 = if isSelf then C.Brass else C.Foam,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -170, 1, 0),
		Parent = row,
	})
	-- The Mythics board's counts take the Mythic colour (the tab names the rarity); Gold earned
	-- is the one Gold figure, so it is Sun.
	local valueLabel = Kit.Label({
		Text = spec.format(entry.value),
		Font = Kit.FontHeavy,
		TextSize = T.Text.Body,
		TextColor3 = if spec.key == "mythics"
			then Kit.RarityColor("Mythic")
			elseif spec.key == "richest" then C.Sun
			else C.Foam,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0, 110, 1, 0),
		Parent = row,
	})
	Kit.TextStroke(valueLabel, C.Ink, 1.2)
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
	local isServer = activeBoard == "server"
	scopeRow.Visible = spec.friends and not isServer
	refreshButton.Visible = not isServer
	serverNote.Visible = isServer
	for scope, button in scopeButtons do
		styleToggle(button, scope == activeScope)
	end
	if inviteButton then
		inviteButton.Visible = activeScope == "Friends"
	end

	clearList()
	if isServer then
		local rowHeight = if Kit.IsCompact() then COMPACT_SERVER_ROW else DESKTOP_SERVER_ROW
		for index, entry in serverCatches do
			makeServerRow(entry, index, rowHeight)
		end
		renderMeta()
		return
	end
	local entries = currentEntries()
	local rowHeight = if Kit.IsCompact() then COMPACT_ROW else DESKTOP_ROW
	if entries then
		for index, entry in entries do
			makeRow(entry, index, spec, rowHeight)
		end
	end
	renderMeta()
end

-- Status and footer for the This Server tab (live board, no refresh or cooldown).
local function renderServerMeta()
	local selfRank: number? = nil
	local selfWeight: number? = nil
	for index, entry in serverCatches do
		if entry.userId == player.UserId then
			selfRank = index
			selfWeight = entry.weight
		end
	end
	statusLabel.Text = if not serverLoaded
		then "Loading..."
		elseif #serverCatches == 0 then "No catches on this server yet. Land one to take #1!"
		else ""
	statusLabel.Visible = statusLabel.Text ~= ""
	youLabel.Text = if selfRank and selfWeight
		then `Your best on this server: {Format.Weight(selfWeight)}  ·  You are #{selfRank}`
		else "Your best on this server: none on the board yet"
	updatedLabel.Text = "This server only · live · clears when the server closes"
end

-- Status, footer and refresh button only (cheap; runs every second while open).
renderMeta = function()
	if not root then
		return
	end
	if activeBoard == "server" then
		renderServerMeta()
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
	local ownKey: BoardKey = spec.key
	youLabel.Text = `{spec.youLabel}: {spec.format(ownValue(ownKey))}  ·  {rankText}`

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
	-- Greyed while it can't be pressed (one Disabled style for every unusable button).
	local refreshRole: Tokens.Role = if refreshButton.Interactable then "Lagoon" else "Disabled"
	if refreshButton:GetAttribute("KitRole") ~= refreshRole then
		Kit.SetRole(refreshButton, refreshRole)
	end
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

-- The This Server board arrives by push (BestCatches); this fetch is for late joiners.
local function fetchServer()
	task.spawn(function()
		local response = Net.Invoke("GetBestCatches")
		if response.ok and type(response.catches) == "table" then
			serverCatches = response.catches :: { BestCatch }
			serverLoaded = true
		end
		if isOpen and activeBoard == "server" then
			render()
		end
	end)
end

local function fetchIfStale()
	if activeBoard == "server" then
		if not serverLoaded then
			fetchServer()
		end
		render()
		return
	end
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
	local button = Kit.RoleButton({
		Text = text,
		TextSize = T.Text.Caption,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Parent = parent,
	}, "Lagoon", height)
	-- Side padding goes on the role button's own LipPadding (a second UIPadding is ignored).
	local padding = button:FindFirstChild("LipPadding")
	if padding and padding:IsA("UIPadding") then
		padding.PaddingLeft = UDim.new(0, T.Space.M)
		padding.PaddingRight = UDim.new(0, T.Space.M)
	end
	styleToggle(button, false)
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
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 0.45,
		Parent = gui,
	})
	Kit.CoverTopInset(backdrop)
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
	local rootCorner = root:FindFirstChildOfClass("UICorner")
	if rootCorner then
		rootCorner.CornerRadius = UDim.new(0, T.Radius.L)
	end
	Kit.Gradient(root, C.Abyss:Lerp(C.Shoal, 0.3), C.Abyss)
	Kit.Trim(root, C.Brass)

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
		Text = "LEADERBOARDS",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Title,
		TextColor3 = C.Foam,
		TextWrapped = false,
		Size = UDim2.new(1, -(controlHeight + 8), 1, 0),
		Parent = header,
	})
	Kit.TextStroke(title, C.Ink, 1.6)
	-- The one close button (Coral, drawn cross), same as every modal.
	local closeButton = Kit.CloseButton({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(controlHeight, controlHeight),
		Parent = header,
	}, controlHeight)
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
	local function addTab(key: TabKey, label: string, order: number)
		local button = makeToggle(tabs, label, order, controlHeight)
		button.Name = "Tab_" .. key
		tabButtons[key] = button
		button.Activated:Connect(function()
			if activeBoard ~= key then
				activeBoard = key
				fetchIfStale()
			end
		end)
	end
	for index, spec in BOARDS do
		addTab(spec.key, spec.label, index)
	end
	addTab("server", SERVER_LABEL, #BOARDS + 1)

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
	-- F1: invite friends right where their board is (Kelp: an action, not a filter toggle).
	local invite = Kit.RoleButton({
		Name = "InviteFriends",
		Text = "INVITE",
		TextSize = T.Text.Caption,
		Size = UDim2.fromOffset(0, controlHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Visible = false,
		Parent = scopeRow,
	}, "Kelp", controlHeight)
	local invitePadding = invite:FindFirstChild("LipPadding")
	if invitePadding and invitePadding:IsA("UIPadding") then
		invitePadding.PaddingLeft = UDim.new(0, T.Space.M)
		invitePadding.PaddingRight = UDim.new(0, T.Space.M)
	end
	invite.Activated:Connect(function()
		SocialController.PromptInvite("friends")
	end)
	inviteButton = invite
	refreshButton = Kit.RoleButton({
		Name = "Refresh",
		Text = "REFRESH",
		TextSize = T.Text.Caption,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(110, controlHeight),
		Parent = controls,
	}, "Lagoon", controlHeight)
	refreshButton.Activated:Connect(fetch)
	-- This Server tab: one line saying what the board is, where the filter and refresh sit.
	serverNote = Kit.Label({
		Name = "ServerNote",
		Text = "Each player's heaviest catch since this server started",
		Font = Kit.FontBody,
		TextSize = T.Text.Caption,
		TextColor3 = C.Mist,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = controls,
	})

	-- Rows.
	local footerHeight = if compact then 40 else 44
	local listHeight = size.Y - 20 - controlHeight * 3 - 8 * 4 - footerHeight
	list = Instance.new("ScrollingFrame")
	list.Name = "Rows"
	list.BackgroundColor3 = C.Deep
	list.BackgroundTransparency = 0
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = C.Mist
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.Size = UDim2.new(1, 0, 0, listHeight)
	list.LayoutOrder = 4
	list.Parent = content
	Kit.Corner(list, T.Radius.S)
	Kit.Stroke(list, C.Ink, 1)
	Kit.Padding(list, T.Space.XS, T.Space.XS)
	Kit.List(list, Enum.FillDirection.Vertical, 4)

	statusLabel = Kit.Label({
		Name = "Status",
		Text = "",
		Font = Kit.FontBody,
		TextSize = T.Text.Body,
		TextColor3 = C.Mist,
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
		TextSize = T.Text.Caption,
		TextColor3 = C.Brass,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 0.55),
		Parent = footer,
	})
	updatedLabel = Kit.Label({
		Name = "Updated",
		Text = "",
		Font = Kit.FontBody,
		TextSize = T.Text.Caption,
		TextColor3 = C.Mist,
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

function LeaderboardController.Open(board: TabKey?)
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
	-- This Server board (BestCatchService pushes the ranked list on every change).
	Net.Event("BestCatches").OnClientEvent:Connect(function(catches: { BestCatch })
		if type(catches) ~= "table" then
			return
		end
		serverCatches = catches
		serverLoaded = true
		if isOpen and activeBoard == "server" then
			render()
		end
	end)
	fetchServer()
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
