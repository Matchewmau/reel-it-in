--!strict
-- Persistent All-Time Leaderboards backed by OrderedDataStore.
--
-- Tracks 3 boards:
--   * heaviest -> HeaviestKg_v1 (stored as centi-kg integer, returned in kg)
--   * richest  -> TotalGold_v1  (lifetime gold earned)
--   * mythics  -> MythicsCaught_v1 (lifetime Mythic catches)
--
-- Skips DataStore writes in Studio unless Workspace attribute
-- `StudioSavesEnabled = true`, while still maintaining an in-memory cache so
-- Studio playtests show live rankings immediately.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)

local DataService = require(script.Parent.DataService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

export type LeaderboardEntry = {
	rank: number,
	userId: number,
	name: string,
	value: number,
}

type BoardKey = "heaviest" | "richest" | "mythics"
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

local LeaderboardService = {}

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

local function syncPlayerToMemory(player: Player, profile: Profile)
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

	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		syncPlayerToMemory(player, profile)
		dirtyPlayers[player] = true
	end)

	DataService.OnProfileReleasing(function(player: Player, profile: Profile)
		syncPlayerToMemory(player, profile)
		dirtyPlayers[player] = nil
		flushPlayerToDataStore(player, profile)
	end)

	Net.Handle("GetLeaderboards", handleGetLeaderboards)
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
