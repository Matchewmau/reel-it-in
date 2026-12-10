--!strict
-- Friend-in-Server social bonus (+5% Luck & Gold per friend, capped at +25%).
--
-- Recomputes server-wide friend counts on PlayerAdded / PlayerRemoving using
-- pcall(player.IsFriendsWith, player, other.UserId) and replicates the result
-- as FriendCount / FriendBonusPct player attributes for HUD display.

local Players = game:GetService("Players")

local BONUS_PER_FRIEND_PCT = 5
local MAX_BONUS_PCT = 25

local SocialBonusService = {}

local bonusPctByPlayer: { [Player]: number } = {}
local generation = 0

local function setAttributes(player: Player, friendCount: number)
	local pct = math.min(MAX_BONUS_PCT, friendCount * BONUS_PER_FRIEND_PCT)
	bonusPctByPlayer[player] = pct
	player:SetAttribute("FriendCount", friendCount)
	player:SetAttribute("FriendBonusPct", pct)
end

local function recomputeAll(excluding: Player?)
	generation += 1
	local myGen = generation

	local active: { Player } = {}
	for _, player in Players:GetPlayers() do
		if player ~= excluding then
			table.insert(active, player)
		end
	end

	local counts: { [Player]: number } = {}
	for _, player in active do
		counts[player] = 0
	end

	for i = 1, #active do
		local a = active[i]
		for j = i + 1, #active do
			local b = active[j]
			if a.UserId > 0 and b.UserId > 0 then
				local ok, isFriend = pcall(a.IsFriendsWithAsync, a, b.UserId)
				if ok and isFriend == true then
					counts[a] += 1
					counts[b] += 1
				end
			end
		end
	end

	-- Discard stale results if another join/leave arrived while yielding.
	if myGen ~= generation then
		return
	end

	for _, player in active do
		if player:IsDescendantOf(Players) then
			setAttributes(player, counts[player] or 0)
		end
	end
end

function SocialBonusService.GetLuckMultiplier(player: Player): number
	return 1 + (bonusPctByPlayer[player] or 0) / 100
end

function SocialBonusService.GetGoldMultiplier(player: Player): number
	return 1 + (bonusPctByPlayer[player] or 0) / 100
end

function SocialBonusService.Init() end

function SocialBonusService.Start()
	Players.PlayerAdded:Connect(function(player: Player)
		setAttributes(player, 0)
		task.spawn(recomputeAll, nil)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		bonusPctByPlayer[player] = nil
		task.spawn(recomputeAll, player)
	end)

	for _, player in Players:GetPlayers() do
		setAttributes(player, 0)
	end
	if #Players:GetPlayers() > 0 then
		task.spawn(recomputeAll, nil)
	end
end

return SocialBonusService
