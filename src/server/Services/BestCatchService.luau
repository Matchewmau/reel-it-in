--!strict
-- "Server Best Catches": each player's heaviest catch this server session,
-- ranked. Kept in memory only (it is a per-server brag board, not saved data)
-- and replicated to everyone whenever it changes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local ServerGuards = require(Shared.Config.ServerGuards)

local GameEvents = require(script.Parent.Parent.Util.GameEvents)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type BestCatch = Types.BestCatch

local MAX_ENTRIES = 5

local BestCatchService = {}

-- userId -> that player's best. A leaver's entry stays while it is on the board (it is the
-- server's record board); one that has dropped off it is pruned, so the table holds at
-- most MAX_ENTRIES leavers plus the players in the server (audit SEC-16).
local best: { [number]: BestCatch } = {}

local function ranked(): { BestCatch }
	local list: { BestCatch } = {}
	for _, entry in best do
		table.insert(list, entry)
	end
	table.sort(list, function(a: BestCatch, b: BestCatch): boolean
		if a.weight == b.weight then
			return a.userId < b.userId
		end
		return a.weight > b.weight
	end)
	while #list > MAX_ENTRIES do
		table.remove(list)
	end
	return list
end

-- Drops entries of players who have left (or are leaving: `leaving`) and are no longer in
-- the top MAX_ENTRIES.
local function prune(leaving: number?)
	local onBoard: { [number]: boolean } = {}
	for _, entry in ranked() do
		onBoard[entry.userId] = true
	end
	for userId in best do
		local gone = userId == leaving or Players:GetPlayerByUserId(userId) == nil
		if not onBoard[userId] and gone then
			best[userId] = nil
		end
	end
end

local function onEvent(player: Player, name: string, _amount: number, context: { [string]: any })
	if name ~= "Catch" then
		return
	end
	local weight = context.weight
	local speciesId = context.speciesId
	if type(weight) ~= "number" or type(speciesId) ~= "string" then
		return
	end
	local current = best[player.UserId]
	if current and current.weight >= weight then
		return
	end
	best[player.UserId] = {
		userId = player.UserId,
		name = player.DisplayName,
		speciesId = speciesId,
		weight = weight,
		mutation = context.mutation,
		mutations = if type(context.mutations) == "table" then context.mutations else nil,
	}
	Net.Event("BestCatches"):FireAllClients(ranked())
	prune() -- a new best can push a leaver off the board
end

function BestCatchService.Init()
	GameEvents.On(onEvent)
	Net.Handle("GetBestCatches", function(player: Player): { [string]: any }
		if not RateLimiter.Check(player, "GetBestCatches", ServerGuards.RateLimits.GetBestCatches) then
			return { ok = false, error = "Slow down!" }
		end
		return { ok = true, catches = ranked() }
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		prune(player.UserId)
	end)
end

-- Late joiners fetch the board themselves (GetBestCatches).
function BestCatchService.Start() end

return BestCatchService
