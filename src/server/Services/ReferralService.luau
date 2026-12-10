--!strict
-- Friend Referral System (improvement plan Phase 2.4).
-- Docs: https://create.roblox.com/docs/production/promotion/referral-system
--
--   1. Join: Player:GetJoinData().ReferredByPlayerId names the inviter. It is recorded on
--      the invitee's profile only for a brand-new account (no catches yet), never for
--      yourself, and never over an earlier referral.
--   2. The invitee's FIRST catch (GameEvents "Catch") pays the invitee once
--      (profile.referral.inviteeRewarded) and credits the inviter.
--   3. The inviter may be offline or on another server, and their profile is session-
--      locked, so the credit goes to a DataStore of pending rewards keyed by the inviter
--      (Social.Referral.PendingStoreName). The inviter's server collects it when their
--      profile loads, or straight away when MessagingService says one is waiting.
--      `profile.referral.credited` stops an invitee ever paying the same inviter twice,
--      and `inviterRewards` caps lifetime payouts (anti alt-farming, per the docs).
--
-- Never per invite sent, never for Robux. In Studio (DataService in-memory mode) pending
-- rewards live in memory, so tests never write real data. To test in Studio, set the
-- Workspace attribute StudioReferredBy = <inviter UserId> before starting play.

local MessagingService = game:GetService("MessagingService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Baits = require(Shared.Config.Baits)
local Social = require(Shared.Config.Social)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile
type Pending = { [string]: number } -- invitee UserId (string) -> os.time() credited

local ReferralService = {}

local MAX_BAIT_STACK = 9999
local STORE_ATTEMPTS = 3
local STUDIO_REFERRER_ATTRIBUTE = "StudioReferredBy"

local pendingStore: DataStore? = nil
local memoryPending: { [number]: Pending } = {} -- Studio / no-DataStore fallback
local claiming: { [Player]: boolean } = {}
local claimAgain: { [Player]: boolean } = {}
local inviterNames: { [number]: string } = {}

local function retry(fn: () -> ()): (boolean, any)
	local ok, result = false, nil
	for attempt = 1, STORE_ATTEMPTS do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if attempt < STORE_ATTEMPTS then
			task.wait(2 ^ attempt)
		end
	end
	return false, result
end

local function nameFor(userId: number): string
	local cached = inviterNames[userId]
	if cached then
		return cached
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		inviterNames[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, name = pcall(function(): string
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resolved = if ok and type(name) == "string" then name else "your friend"
	inviterNames[userId] = resolved
	return resolved
end

local function addBait(profile: Profile, baitId: string, amount: number): boolean
	if not Baits.Get(baitId) or amount <= 0 then
		return false
	end
	profile.baits[baitId] = math.min(MAX_BAIT_STACK, (profile.baits[baitId] or 0) + amount)
	return true
end

local function readReferrer(player: Player): number
	local referrer: any = nil
	local ok, joinData = pcall(function(): any
		return player:GetJoinData()
	end)
	if ok and type(joinData) == "table" then
		referrer = joinData.ReferredByPlayerId
	end
	if (referrer == nil or referrer == 0) and RunService:IsStudio() then
		referrer = Workspace:GetAttribute(STUDIO_REFERRER_ATTRIBUTE)
	end
	if type(referrer) ~= "number" or referrer ~= referrer or referrer <= 0 or referrer ~= math.floor(referrer) then
		return 0
	end
	return referrer
end

-- Inviter side --------------------------------------------------------------------------

local function payInviter(inviter: Player, profile: Profile, inviteeId: number)
	local cfg = Social.Referral
	local key = tostring(inviteeId)
	if profile.referral.credited[key] then
		return
	end
	if profile.referral.inviterRewards >= cfg.MaxInviterRewards then
		return
	end
	profile.referral.credited[key] = true
	profile.referral.inviterRewards += 1

	local gold = math.max(cfg.InviterFlatGold, math.floor(PondService.GetIncome(inviter) * cfg.InviterIncomeSeconds))
	DataService.AddGold(inviter, gold)
	local bait = cfg.InviterBait
	local gaveBait = addBait(profile, bait.id, bait.amount)
	GameEvents.Fire(inviter, "ReferralReward", 1, {
		role = "Inviter",
		gold = gold,
		baitId = if gaveBait then bait.id else nil,
		inviteeId = inviteeId,
	})
	DataService.MarkDirty(inviter)
	Net.Event("Social"):FireClient(inviter, "Referral", {
		role = "Inviter",
		gold = gold,
		baitId = if gaveBait then bait.id else nil,
		baitAmount = if gaveBait then bait.amount else nil,
		name = nameFor(inviteeId),
	})
end

-- Takes every pending credit for this inviter and pays it out.
local function takePending(inviterId: number): Pending?
	local store = pendingStore
	if not store then
		local entries = memoryPending[inviterId]
		memoryPending[inviterId] = nil
		return entries
	end
	local taken: Pending? = nil
	local ok, err = retry(function()
		taken = nil
		store:UpdateAsync(
			tostring(inviterId),
			(
					function(old: any): any
						if type(old) ~= "table" or next(old) == nil then
							return nil -- nothing waiting: cancel the write
						end
						taken = old
						return {}
					end
				) :: any
		)
	end)
	if not ok then
		warn(`[ReferralService] Could not read pending rewards for {inviterId}: {err}`)
		return nil
	end
	return taken
end

local function claimPending(player: Player)
	if claiming[player] then
		claimAgain[player] = true
		return
	end
	claiming[player] = true
	repeat
		claimAgain[player] = nil
		local entries = takePending(player.UserId)
		local profile = DataService.Get(player)
		if entries and profile and player:IsDescendantOf(Players) then
			for key in entries do
				local inviteeId = tonumber(key)
				if inviteeId and inviteeId > 0 then
					payInviter(player, profile, inviteeId)
				end
			end
		end
	until not claimAgain[player]
	claiming[player] = nil
end

-- Records a credit for `inviterId` and gets it to them as soon as possible.
local function creditInviter(inviterId: number, inviteeId: number)
	local store = pendingStore
	local key = tostring(inviteeId)
	if store then
		local ok, err = retry(function()
			store:UpdateAsync(
				tostring(inviterId),
				(
						function(old: any): any
							local entries: Pending = if type(old) == "table" then old else {}
							if entries[key] then
								return nil
							end
							local count = 0
							for _ in entries do
								count += 1
							end
							if count >= Social.Referral.PendingMax then
								return nil -- the inviter has a full mailbox; they are capped anyway
							end
							entries[key] = os.time()
							return entries
						end
					) :: any
			)
		end)
		if not ok then
			warn(`[ReferralService] Could not credit inviter {inviterId}: {err}`)
			return
		end
	else
		local entries = memoryPending[inviterId] or {}
		entries[key] = os.time()
		memoryPending[inviterId] = entries
	end

	local inviter = Players:GetPlayerByUserId(inviterId)
	if inviter and DataService.Get(inviter) then
		claimPending(inviter)
	elseif store then
		pcall(function()
			MessagingService:PublishAsync(Social.Referral.MessagingTopic, inviterId)
		end)
	end
end

-- Invitee side --------------------------------------------------------------------------

local function payInvitee(player: Player, profile: Profile)
	local cfg = Social.Referral
	local referral = profile.referral
	if referral.referredBy == 0 or referral.inviteeRewarded then
		return
	end
	referral.inviteeRewarded = true
	local inviterId = referral.referredBy

	local gold = cfg.InviteeGold
	DataService.AddGold(player, gold)
	local bait = cfg.InviteeBait
	local gaveBait = addBait(profile, bait.id, bait.amount)
	GameEvents.Fire(player, "ReferralReward", 1, {
		role = "Invitee",
		gold = gold,
		baitId = if gaveBait then bait.id else nil,
		inviterId = inviterId,
	})
	DataService.MarkDirty(player)

	task.spawn(function()
		Net.Event("Social"):FireClient(player, "Referral", {
			role = "Invitee",
			gold = gold,
			baitId = if gaveBait then bait.id else nil,
			baitAmount = if gaveBait then bait.amount else nil,
			name = nameFor(inviterId),
		})
		creditInviter(inviterId, player.UserId)
	end)
end

local function onProfileLoaded(player: Player, profile: Profile)
	if not Social.Referral.Enabled then
		return
	end
	local referral = profile.referral
	if referral.referredBy == 0 and profile.stats.catches == 0 then
		local referrer = readReferrer(player)
		if referrer > 0 and referrer ~= player.UserId then
			referral.referredBy = referrer
			DataService.MarkDirty(player)
		end
	end
	-- Remind a referred newcomer what their first catch unlocks for both of them.
	if referral.referredBy ~= 0 and not referral.inviteeRewarded then
		task.spawn(function()
			Net.Event("Social"):FireClient(player, "Referral", {
				role = "Welcome",
				name = nameFor(referral.referredBy),
				gold = Social.Referral.InviteeGold,
			})
		end)
	end
	task.spawn(claimPending, player)
end

function ReferralService.Init()
	DataService.OnProfileLoaded(onProfileLoaded)
	GameEvents.On(function(player: Player, name: string, _amount: number, _context: { [string]: any })
		if name ~= "Catch" or not Social.Referral.Enabled then
			return
		end
		local profile = DataService.Get(player)
		if profile and profile.stats.catches >= 1 then
			payInvitee(player, profile)
		end
	end)
end

function ReferralService.Start()
	-- DataService.Init has run by now, so it knows whether profiles really persist.
	if DataService.IsPersistent() then
		local ok, result = pcall(function(): DataStore
			return DataStoreService:GetDataStore(Social.Referral.PendingStoreName)
		end)
		if ok then
			pendingStore = result
		else
			warn(`[ReferralService] Could not open the pending-reward store: {result}`)
		end
	end

	if pendingStore then
		task.spawn(function()
			local ok, err = pcall(function()
				MessagingService:SubscribeAsync(Social.Referral.MessagingTopic, function(message: any)
					local inviterId = if type(message) == "table" then tonumber(message.Data) else nil
					local inviter = if inviterId then Players:GetPlayerByUserId(inviterId) else nil
					if inviter and DataService.Get(inviter) then
						claimPending(inviter)
					end
				end)
			end)
			if not ok then
				warn(`[ReferralService] MessagingService subscribe failed: {err}`)
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		claiming[player] = nil
		claimAgain[player] = nil
	end)
end

return ReferralService
