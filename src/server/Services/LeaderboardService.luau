--!strict
-- Persistent All-Time Leaderboards backed by OrderedDataStore.
--
-- Tracks 3 boards:
--   * heaviest -> HeaviestKg_v1 (stored as centi-kg integer, returned in kg)
--   * richest  -> TotalGold_v1  (lifetime gold earned)
--   * mythics  -> MythicsCaught_v1 (lifetime Mythic and Secret catches; key kept for old saves)
--
-- Skips DataStore writes in Studio unless Workspace attribute
-- `StudioSavesEnabled = true`, while still maintaining an in-memory cache so
-- Studio playtests show live rankings immediately.
--
-- Friends filter (heaviest only): `GetFriendsLeaderboard` reads the ids from
-- Player:GetFriendsWhoPlayedAsync() and fetches their scores in one
-- OrderedDataStore:BatchGetAsync() call (Roblox best practice for friend boards:
-- no per-friend GetAsync, no GetFriendsAsync paging). Both calls are pcall'd and
-- cached per player.
--
-- FriendRecord (F1, retention build): a catch that sets a new personal best and beats a friend's
-- best by Social.FriendRecord.MinBeatKg sends that friend the FriendRecord notification (closest
-- records first, at most MaxFriendsNotifiedPerCatch, never a friend in this server). It reuses the
-- friends list and BatchGetAsync of the Friends filter, runs at most once per CooldownSeconds per
-- catcher, and does nothing at all while Social.Notifications.SendEnabled is off.
--
-- leaderstats: every player gets `leaderstats.Best Catch` (kg, 1 decimal) and
-- `leaderstats.Gold Earned` (lifetime Gold, the same integer stored in
-- TotalGold_v1) so the built-in player list has a Here tab.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Social = require(Shared.Config.Social)

local DataService = require(script.Parent.DataService)
local NotificationService = require(script.Parent.NotificationService) -- F1 FriendRecord sender
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

export type LeaderboardEntry = Types.LeaderboardEntry

type BoardKey = Types.LeaderboardBoardKey
type ScoreItem = { userId: number, value: number }

local STORE_NAMES: { [BoardKey]: string } = {
	heaviest = "HeaviestKg_v1",
	richest = "TotalGold_v1",
	mythics = "MythicsCaught_v1",
}

local BOARD_KEYS: { BoardKey } = { "heaviest", "richest", "mythics" }
local TOP_COUNT = 10
local REFRESH_INTERVAL = 90
local RETRY_ATTEMPTS = 3
local WEIGHT_SCALE = 100
local STUDIO_SAVES_ATTRIBUTE = "StudioSavesEnabled"

-- Friends board tunables.
local FRIENDS_RATE_LIMIT = 2.0 -- seconds between requests (same as GetLeaderboards)
local FRIENDS_RESULT_CACHE_SECONDS = 30 -- a repeat request inside this window is served from memory
local FRIENDS_ID_CACHE_SECONDS = 300 -- friends-who-played list changes rarely; refetch every 5 min
local FRIENDS_BATCH_MAX = 100 -- BatchGetAsync key limit (default server-side maximum)
local FRIENDS_TOP_COUNT = 25 -- rows returned (each needs a name lookup)
local FRIENDS_BOARDS: { [string]: BoardKey } = { heaviest = "heaviest" } -- boards the friends filter supports

-- leaderstats (built-in player list "Here" tab).
local LEADERSTATS_BEST = "Best Catch" -- kg, rounded to LEADERSTATS_KG_STEP
local LEADERSTATS_GOLD = "Gold Earned" -- lifetime Gold (matches TotalGold_v1)
local LEADERSTATS_KG_STEP = 0.1

-- Display-name cache bound: names of leavers who are on no cached board are dropped when
-- they leave, and past this many entries the whole cache is cleared (it refills on demand).
local NAME_CACHE_MAX = 500

type FriendIdCache = { at: number, ids: { number } }
type FriendResultCache = { at: number, response: { [string]: any } }

local LeaderboardService = {}

local friendIdCache: { [Player]: FriendIdCache } = {}
local friendResultCache: { [Player]: FriendResultCache } = {}

local useDataStore = false
local stores: { [BoardKey]: OrderedDataStore? } = {}
local dirtyPlayers: { [Player]: boolean } = {}
local nameCache: { [number]: string } = {}
local lastUpdatedAt = 0

local localScores: { [BoardKey]: { [number]: number } } = {
	heaviest = {},
	richest = {},
	mythics = {},
}

local lastWritten: { [BoardKey]: { [number]: number } } = {
	heaviest = {},
	richest = {},
	mythics = {},
}

local cachedBoards: { [BoardKey]: { LeaderboardEntry } } = {
	heaviest = {},
	richest = {},
	mythics = {},
}

local function retryAsync(fn: () -> any, maxAttempts: number): (boolean, any)
	local lastResult: any = nil
	for attempt = 1, maxAttempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastResult = result
		if attempt < maxAttempts then
			task.wait(2 ^ attempt)
		end
	end
	return false, lastResult
end

local function resolveName(userId: number): string
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	if userId > 0 then
		local ok, fetched = pcall(Players.GetNameFromUserIdAsync, Players, userId)
		if ok and type(fetched) == "string" and #fetched > 0 then
			nameCache[userId] = fetched
			return fetched
		end
	end
	return `Angler #{userId}`
end

local function onCachedBoard(userId: number): boolean
	for _, key: BoardKey in BOARD_KEYS do
		for _, entry in cachedBoards[key] do
			if entry.userId == userId then
				return true
			end
		end
	end
	return false
end

-- Drops a departed player's per-UserId cache entries (audit SEC-16), after their final flush.
local function forgetUser(userId: number)
	for _, key: BoardKey in BOARD_KEYS do
		lastWritten[key][userId] = nil
		-- In DataStore mode the boards come from the store; the in-memory scores only stand in
		-- for players on this server. Without a DataStore they ARE the board, so they stay.
		if useDataStore then
			localScores[key][userId] = nil
		end
	end
	if not onCachedBoard(userId) then
		nameCache[userId] = nil
	end
	local count = 0
	for _ in nameCache do
		count += 1
	end
	if count > NAME_CACHE_MAX then
		table.clear(nameCache)
	end
end

local function encodeScore(key: BoardKey, value: number): number
	if key == "heaviest" then
		return math.floor(math.max(0, value) * WEIGHT_SCALE + 0.5)
	end
	return math.floor(math.max(0, value))
end

local function decodeScore(key: BoardKey, encoded: number): number
	if key == "heaviest" then
		return encoded / WEIGHT_SCALE
	end
	return encoded
end

local function readProfileValues(profile: Profile): { [BoardKey]: number }
	return {
		heaviest = profile.stats.heaviestKg,
		richest = math.floor(profile.stats.goldEarned),
		mythics = profile.stats.mythicsCaught,
	}
end

local function ensureStat(folder: Folder, className: "NumberValue" | "IntValue", name: string): ValueBase
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing :: any
	end
	local value: ValueBase = if className == "IntValue" then Instance.new("IntValue") else Instance.new("NumberValue")
	value.Name = name
	value.Parent = folder
	return value
end

-- Mirrors the profile into the player's leaderstats (server-created, so it replicates).
local function updateLeaderstats(player: Player, profile: Profile)
	if player.Parent == nil then
		return
	end
	local folder = player:FindFirstChild("leaderstats")
	if not folder or not folder:IsA("Folder") then
		local created = Instance.new("Folder")
		created.Name = "leaderstats"
		created.Parent = player
		folder = created
	end
	local stats = folder :: Folder
	local best = ensureStat(stats, "NumberValue", LEADERSTATS_BEST) :: NumberValue
	local gold = ensureStat(stats, "IntValue", LEADERSTATS_GOLD) :: IntValue
	local roundedKg = math.floor(math.max(0, profile.stats.heaviestKg) / LEADERSTATS_KG_STEP + 0.5)
		* LEADERSTATS_KG_STEP
	if best.Value ~= roundedKg then
		best.Value = roundedKg
	end
	local earned = math.floor(math.max(0, profile.stats.goldEarned))
	if gold.Value ~= earned then
		gold.Value = earned
	end
end

local function syncPlayerToMemory(player: Player, profile: Profile)
	updateLeaderstats(player, profile)
	local userId = player.UserId
	nameCache[userId] = player.DisplayName
	local values = readProfileValues(profile)
	for _, key: BoardKey in BOARD_KEYS do
		local val = values[key]
		if val > 0 then
			local prev = localScores[key][userId] or 0
			if val > prev then
				localScores[key][userId] = val
			end
		end
	end
end

local function buildLocalBoard(key: BoardKey): { LeaderboardEntry }
	local list: { ScoreItem } = {}
	for userId, value in localScores[key] do
		if value > 0 then
			table.insert(list, { userId = userId, value = value })
		end
	end
	table.sort(list, function(a: ScoreItem, b: ScoreItem): boolean
		if a.value == b.value then
			return a.userId < b.userId
		end
		return a.value > b.value
	end)
	local entries: { LeaderboardEntry } = {}
	for i = 1, math.min(TOP_COUNT, #list) do
		local item = list[i]
		table.insert(entries, {
			rank = i,
			userId = item.userId,
			name = resolveName(item.userId),
			value = item.value,
		})
	end
	return entries
end

local function flushPlayerToDataStore(player: Player, profile: Profile)
	if not useDataStore or player.UserId <= 0 then
		return
	end
	local userId = player.UserId
	local userKey = tostring(userId)
	local values = readProfileValues(profile)

	for _, key: BoardKey in BOARD_KEYS do
		local store = stores[key]
		local encoded = encodeScore(key, values[key])
		if store and encoded > 0 and encoded > (lastWritten[key][userId] or 0) then
			local ok, err = retryAsync(function(): any
				return store:SetAsync(userKey, encoded)
			end, RETRY_ATTEMPTS)
			if ok then
				lastWritten[key][userId] = encoded
			else
				warn(`[LeaderboardService] Failed to write {key} for {player.Name}: {err}`)
			end
		end
	end
end

local function fetchRemoteBoard(key: BoardKey): { LeaderboardEntry }?
	local store = stores[key]
	if not store then
		return nil
	end
	local ok, page = retryAsync(function(): any
		local pages = store:GetSortedAsync(false, TOP_COUNT)
		return pages:GetCurrentPage()
	end, RETRY_ATTEMPTS)
	if not ok or type(page) ~= "table" then
		warn(`[LeaderboardService] Failed to fetch {key} leaderboard: {page}`)
		return nil
	end

	local entries: { LeaderboardEntry } = {}
	for index: number, row in page :: { { key: string, value: any } } do
		local userId = tonumber(row.key)
		local rawValue = tonumber(row.value)
		if userId and rawValue then
			table.insert(entries, {
				rank = index,
				userId = userId,
				name = resolveName(userId),
				value = decodeScore(key, rawValue),
			})
		end
	end
	return entries
end

local function getCachedBoard(key: BoardKey): { LeaderboardEntry }
	return cachedBoards[key]
end

local function refreshBoards()
	for _, player in Players:GetPlayers() do
		local profile = DataService.Get(player)
		if profile then
			syncPlayerToMemory(player, profile)
			if dirtyPlayers[player] then
				dirtyPlayers[player] = nil
				flushPlayerToDataStore(player, profile)
			end
		end
	end

	for _, key: BoardKey in BOARD_KEYS do
		if useDataStore then
			local remote = fetchRemoteBoard(key)
			if remote then
				cachedBoards[key] = remote
			end
		else
			cachedBoards[key] = buildLocalBoard(key)
		end
	end
	lastUpdatedAt = os.time()
end

local function onEvent(player: Player, name: string, _amount: number, _context: { [string]: any })
	if name ~= "Catch" and name ~= "Sell" and name ~= "DailyClaim" then
		return
	end
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	dirtyPlayers[player] = true
	syncPlayerToMemory(player, profile)
end

local function handleGetLeaderboards(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "GetLeaderboards", 2.0) then
		return { ok = false, error = "Slow down!" }
	end
	if not DataService.Get(player) then
		return { ok = false, error = "Still loading your data..." }
	end

	if not useDataStore then
		for _, other in Players:GetPlayers() do
			local otherProfile = DataService.Get(other)
			if otherProfile then
				syncPlayerToMemory(other, otherProfile)
			end
		end
		for _, key: BoardKey in BOARD_KEYS do
			cachedBoards[key] = buildLocalBoard(key)
		end
		lastUpdatedAt = os.time()
	end

	return {
		ok = true,
		boards = {
			heaviest = getCachedBoard("heaviest"),
			richest = getCachedBoard("richest"),
			mythics = getCachedBoard("mythics"),
		},
		updatedAt = lastUpdatedAt,
	}
end

-- Friends filter ---------------------------------------------------------------------

-- User ids of the player's friends who have played this experience (cached, pcall'd).
local function getFriendIds(player: Player): { number }
	local cached = friendIdCache[player]
	if cached and os.clock() - cached.at < FRIENDS_ID_CACHE_SECONDS then
		return cached.ids
	end
	local ids: { number } = {}
	local ok, result = pcall(function(): { any }
		return player:GetFriendsWhoPlayedAsync()
	end)
	if ok and type(result) == "table" then
		for _, raw in result do
			local id = tonumber(raw)
			if id and id > 0 and id ~= player.UserId then
				table.insert(ids, id)
			end
		end
	elseif not ok then
		warn(`[LeaderboardService] GetFriendsWhoPlayedAsync failed for {player.Name}: {result}`)
		if cached then
			return cached.ids -- keep serving the last good list
		end
	end
	friendIdCache[player] = { at = os.clock(), ids = ids }
	return ids
end

-- Scores for `userIds` on one board, from one BatchGetAsync call (DataStore mode)
-- merged with the live in-memory values of players on this server.
local function fetchScores(key: BoardKey, userIds: { number }): { [number]: number }
	local scores: { [number]: number } = {}
	for _, userId in userIds do
		local live = localScores[key][userId]
		if live and live > 0 then
			scores[userId] = live
		end
	end

	local store = stores[key]
	if useDataStore and store and #userIds > 0 then
		local keys: { string } = {}
		for index = 1, math.min(#userIds, FRIENDS_BATCH_MAX) do
			table.insert(keys, tostring(userIds[index]))
		end
		local ok, result = retryAsync(function(): any
			return store:BatchGetAsync(keys)
		end, RETRY_ATTEMPTS)
		if ok and type(result) == "table" then
			for userKey, row in result :: { [string]: any } do
				local userId = tonumber(userKey)
				local raw = if type(row) == "table" then tonumber(row.value) else nil
				if userId and raw then
					local value = decodeScore(key, raw)
					if value > (scores[userId] or 0) then
						scores[userId] = value
					end
				end
			end
		else
			warn(`[LeaderboardService] BatchGetAsync failed for {key}: {result}`)
		end
	end
	return scores
end

-- FriendRecord trigger ---------------------------------------------------------------

local personalBest: { [Player]: number } = {} -- heaviest kg before the latest catch
local friendRecordAt: { [Player]: number } = {} -- os.clock() of the last friend lookup

local function notifyBeatenFriends(player: Player, weight: number)
	local cfg = Social.FriendRecord
	local now = os.clock()
	if now - (friendRecordAt[player] or -math.huge) < cfg.CooldownSeconds then
		return
	end
	friendRecordAt[player] = now
	task.spawn(function()
		local ids = getFriendIds(player)
		if #ids == 0 then
			return
		end
		local scores = fetchScores("heaviest", ids)
		local beaten: { ScoreItem } = {}
		for userId, best in scores do
			if best > 0 and weight - best >= cfg.MinBeatKg and not Players:GetPlayerByUserId(userId) then
				table.insert(beaten, { userId = userId, value = best })
			end
		end
		table.sort(beaten, function(a: ScoreItem, b: ScoreItem): boolean
			return a.value > b.value
		end)
		for index = 1, math.min(#beaten, cfg.MaxFriendsNotifiedPerCatch) do
			NotificationService.Send(beaten[index].userId, "FriendRecord", {
				["userId-friend"] = tostring(player.UserId),
				weight = Format.Weight(weight),
			})
		end
	end)
end

local function onFriendRecordEvent(player: Player, name: string, _amount: number, context: { [string]: any })
	if name ~= "Catch" then
		return
	end
	local weight = context.weight
	if type(weight) ~= "number" or weight ~= weight or weight <= 0 then
		return
	end
	local previous = personalBest[player]
	if previous == nil or weight <= previous then
		return
	end
	personalBest[player] = weight
	if Social.Notifications.SendEnabled then
		notifyBeatenFriends(player, weight)
	end
end

local function handleGetFriendsLeaderboard(player: Player, boardArg: any): { [string]: any }
	if not RateLimiter.Check(player, "GetFriendsLeaderboard", FRIENDS_RATE_LIMIT) then
		return { ok = false, error = "Slow down!" }
	end
	local profile = DataService.Get(player)
	if not profile then
		return { ok = false, error = "Still loading your data..." }
	end
	if boardArg ~= nil and type(boardArg) ~= "string" then
		return { ok = false, error = "Unknown leaderboard." }
	end
	local requested: BoardKey? = FRIENDS_BOARDS[if boardArg == nil then "heaviest" else boardArg]
	if not requested then
		return { ok = false, error = "Friends ranking is only available for Heaviest Catch." }
	end
	local key: BoardKey = requested

	local cached = friendResultCache[player]
	if cached and cached.response.board == key and os.clock() - cached.at < FRIENDS_RESULT_CACHE_SECONDS then
		return cached.response
	end

	syncPlayerToMemory(player, profile)
	local friendIds = getFriendIds(player)
	local userIds: { number } = { player.UserId }
	for _, id in friendIds do
		if #userIds >= FRIENDS_BATCH_MAX then
			break
		end
		table.insert(userIds, id)
	end

	local scores = fetchScores(key, userIds)
	local ownValue = readProfileValues(profile)[key]
	if ownValue > (scores[player.UserId] or 0) then
		scores[player.UserId] = ownValue
	end

	local list: { ScoreItem } = {}
	for userId, value in scores do
		if value > 0 then
			table.insert(list, { userId = userId, value = value })
		end
	end
	table.sort(list, function(a: ScoreItem, b: ScoreItem): boolean
		if a.value == b.value then
			return a.userId < b.userId
		end
		return a.value > b.value
	end)

	local entries: { LeaderboardEntry } = {}
	for index, item in list do
		-- Always include the requester so the client can highlight their rank.
		if index <= FRIENDS_TOP_COUNT or item.userId == player.UserId then
			table.insert(entries, {
				rank = index,
				userId = item.userId,
				name = resolveName(item.userId),
				value = item.value,
			})
		end
	end

	local response = {
		ok = true,
		board = key,
		entries = entries,
		friendCount = #friendIds,
		updatedAt = os.time(),
	}
	friendResultCache[player] = { at = os.clock(), response = response }
	return response
end

function LeaderboardService.Init()
	local studioSaves = Workspace:GetAttribute(STUDIO_SAVES_ATTRIBUTE) == true
	useDataStore = not (RunService:IsStudio() and (game.GameId == 0 or not studioSaves))

	if useDataStore then
		for _, key: BoardKey in BOARD_KEYS do
			local ok, store = pcall(function(): OrderedDataStore
				return DataStoreService:GetOrderedDataStore(STORE_NAMES[key])
			end)
			if ok and store then
				stores[key] = store
			else
				warn(`[LeaderboardService] Could not open OrderedDataStore {STORE_NAMES[key]}: {store}`)
				if RunService:IsStudio() then
					useDataStore = false
				end
			end
		end
	end

	GameEvents.On(onEvent)
	GameEvents.On(onFriendRecordEvent)

	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		syncPlayerToMemory(player, profile)
		dirtyPlayers[player] = true
		personalBest[player] = profile.stats.heaviestKg
	end)

	-- Leaving: capture the final values without yielding, and write them only after the
	-- profile save has finished (OnProfileReleased), so the OrderedDataStore retries never
	-- delay the save or eat the shutdown budget first (audit SEC-4).
	DataService.OnProfileReleasing(function(player: Player, profile: Profile)
		syncPlayerToMemory(player, profile)
		dirtyPlayers[player] = nil
	end)
	DataService.OnProfileReleased(function(player: Player, profile: Profile)
		flushPlayerToDataStore(player, profile)
		forgetUser(player.UserId)
	end)

	Net.Handle("GetLeaderboards", handleGetLeaderboards)
	Net.Handle("GetFriendsLeaderboard", handleGetFriendsLeaderboard)

	Players.PlayerRemoving:Connect(function(player: Player)
		friendIdCache[player] = nil
		friendResultCache[player] = nil
		dirtyPlayers[player] = nil
		personalBest[player] = nil
		friendRecordAt[player] = nil
	end)
end

function LeaderboardService.Start()
	task.spawn(function()
		refreshBoards()
		while true do
			task.wait(REFRESH_INTERVAL)
			refreshBoards()
		end
	end)
end

return LeaderboardService
