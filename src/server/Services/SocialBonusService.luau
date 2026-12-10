--!strict
-- Social Luck & Gold bonus (GDD friend bonus + Phase 2.4 party bonus and ride-along).
--
--   * Friends in the server: +Social.Bonus.FriendPct each, recomputed on join / leave with
--     pcall(Player.IsFriendsWithAsync) (web calls, so only when the roster changes).
--   * Roblox Party members in the server: +Social.Bonus.PartyPct each, read on the server
--     from Player.PartyId + SocialService:GetPlayersByPartyId (Party API best practice).
--     Re-read when any PartyId changes and every Social.Bonus.PartyRefreshSeconds.
--   * The two share one cap (Social.CombinedBonusPct) and apply to Luck and Gold.
--   * Ride-along: a timed Luck buff granted by CoopService to players near a Mythic or
--     Colossal catch. Luck only; refreshes, never stacks.
--
-- Replicated Player attributes (HUD + SocialController):
--   FriendCount, PartyCount     how many friends / party members are in the server
--   FriendBonusPct              the COMBINED friends + party percent (name kept so the
--                               existing HUD buff line keeps working)
--   RideAlongLuckPct            ride-along Luck percent while active, else nil
--   RideAlongLuckUntil          Workspace:GetServerTimeNow() when it ends, else nil

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local Workspace = game:GetService("Workspace")

local Social = require(ReplicatedStorage.Shared.Config.Social)

local SocialBonusService = {}

local friendCounts: { [Player]: number } = {}
local partyCounts: { [Player]: number } = {}
local bonusPctByPlayer: { [Player]: number } = {}
local rideAlongUntil: { [Player]: number } = {}
local generation = 0

local function applyBonus(player: Player)
	local friends = friendCounts[player] or 0
	local party = partyCounts[player] or 0
	local pct = Social.CombinedBonusPct(friends, party)
	bonusPctByPlayer[player] = pct
	player:SetAttribute("FriendCount", friends)
	player:SetAttribute("PartyCount", party)
	player:SetAttribute("FriendBonusPct", pct)
end

-- "" outside a party. PartyId is a hidden property, so read it defensively.
local function getPartyId(player: Player): string
	local ok, partyId = pcall(function(): any
		return (player :: any).PartyId
	end)
	return if ok and type(partyId) == "string" then partyId else ""
end

-- Party members of `player` in this server, not counting the player.
local function countPartyMembers(player: Player): number
	local partyId = getPartyId(player)
	if partyId == "" then
		return 0
	end
	local ok, members = pcall(function(): { Instance }
		return SocialService:GetPlayersByPartyId(partyId)
	end)
	if not ok or type(members) ~= "table" then
		return 0
	end
	local count = 0
	for _, member in members do
		if member ~= player and member:IsA("Player") and member:IsDescendantOf(Players) then
			count += 1
		end
	end
	return count
end

local function refreshParties()
	for _, player in Players:GetPlayers() do
		local count = countPartyMembers(player)
		if partyCounts[player] ~= count or bonusPctByPlayer[player] == nil then
			partyCounts[player] = count
			applyBonus(player)
		end
	end
end

local function recomputeFriends(excluding: Player?)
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
			friendCounts[player] = counts[player] or 0
			partyCounts[player] = countPartyMembers(player)
			applyBonus(player)
		end
	end
end

local function rideAlongActive(player: Player): boolean
	local untilTime = rideAlongUntil[player]
	return untilTime ~= nil and Workspace:GetServerTimeNow() < untilTime
end

-- Friends + party bonus in percent (capped), as shown on the HUD.
function SocialBonusService.GetBonusPct(player: Player): number
	return bonusPctByPlayer[player] or 0
end

function SocialBonusService.GetLuckMultiplier(player: Player): number
	local multiplier = 1 + (bonusPctByPlayer[player] or 0) / 100
	if rideAlongActive(player) then
		multiplier *= 1 + Social.RideAlong.LuckPct / 100
	end
	return multiplier
end

function SocialBonusService.GetGoldMultiplier(player: Player): number
	return 1 + (bonusPctByPlayer[player] or 0) / 100
end

-- Starts (or refreshes) the ride-along Luck buff. Returns the server time it ends.
function SocialBonusService.GrantRideAlong(player: Player): number
	local endsAt = Workspace:GetServerTimeNow() + Social.RideAlong.DurationSeconds
	rideAlongUntil[player] = endsAt
	player:SetAttribute("RideAlongLuckPct", Social.RideAlong.LuckPct)
	player:SetAttribute("RideAlongLuckUntil", endsAt)
	local token = endsAt
	task.delay(Social.RideAlong.DurationSeconds + 0.5, function()
		-- Clear the attributes unless a later catch refreshed the buff.
		if rideAlongUntil[player] == token and player:IsDescendantOf(Players) then
			rideAlongUntil[player] = nil
			player:SetAttribute("RideAlongLuckPct", nil)
			player:SetAttribute("RideAlongLuckUntil", nil)
		end
	end)
	return endsAt
end

function SocialBonusService.Init() end

function SocialBonusService.Start()
	local function watchParty(player: Player)
		local ok, signal = pcall(function(): RBXScriptSignal
			return player:GetPropertyChangedSignal("PartyId")
		end)
		if ok then
			signal:Connect(function()
				task.defer(refreshParties)
			end)
		end
	end

	Players.PlayerAdded:Connect(function(player: Player)
		friendCounts[player] = 0
		partyCounts[player] = 0
		applyBonus(player)
		watchParty(player)
		task.spawn(recomputeFriends, nil)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		friendCounts[player] = nil
		partyCounts[player] = nil
		bonusPctByPlayer[player] = nil
		rideAlongUntil[player] = nil
		task.spawn(recomputeFriends, player)
	end)

	for _, player in Players:GetPlayers() do
		friendCounts[player] = 0
		partyCounts[player] = 0
		applyBonus(player)
		watchParty(player)
	end
	if #Players:GetPlayers() > 0 then
		task.spawn(recomputeFriends, nil)
	end

	-- PartyId has a changed signal, but a party can also re-form across members' joins;
	-- a cheap local re-read keeps everyone's count right.
	task.spawn(function()
		while true do
			task.wait(Social.Bonus.PartyRefreshSeconds)
			refreshParties()
		end
	end)
end

return SocialBonusService
