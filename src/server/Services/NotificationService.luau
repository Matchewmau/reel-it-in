--!strict
-- Experience Notifications (improvement plan Phase 2.5).
-- Docs: https://create.roblox.com/docs/production/promotion/experience-notifications
--
-- What runs in game:
--   * Opt-in moment: after a positive moment (an offline payout, a Rare-or-better catch)
--     the server tells the client "now is a good time" ("OptInMoment" on the Social
--     remote), at most once per session and once per Social.Notifications.PromptCooldownDays.
--     The client only shows its card when ExperienceNotificationService:CanPromptOptInAsync()
--     says the player can be prompted: that call is where Roblox applies the 13+ rule,
--     "already opted in" and its own 30-day limit. The card reports back through the
--     NotifyOptIn remote (rate-limited, validated) so the cooldown is persisted.
--   * SocialAction remote (F1, retention build): invite / favorite / share prompt reports,
--     recorded in profile.prompts and fired as GameEvents "SocialAction" (Social.Actions).
--   * launchData routing: a join from one of our notifications carries
--     "<prefix>:pond" or "<prefix>:zone:<Biome>" (Social.ParseLaunchData). The client is
--     told the destination and asks TravelService for it through the normal Teleport remote.
--     A join from an invite or a shared capture carries "<prefix>:visit:<inviterId>"
--     (Social.ParseVisitUserId, F1): the friend is sent to the inviter's pond ("Pond", plot)
--     if the inviter is in this server. It fires GameEvents "SocialAction" with the server-only
--     kind "InviteJoin" (result "HostHere" / "HostAway"; the remote never accepts that kind).
--   * Sending (Social.Notifications.SendEnabled, off until Creator Hub setup is done):
--     when a player with pond income leaves, a "vault full" notice is queued in a
--     MemoryStore sorted map with sendAt = now + PondConfig.Offline.MaxSeconds (when their
--     offline earnings stop growing). Any live server polls the map and sends due notices
--     through the Open Cloud package (ServerScriptService.OpenCloud.V2.UserNotification).
--     Rejoining before then cancels it. A per-user UTC-day log (DataStore UpdateAsync)
--     enforces at most one notification per user per day across all servers.
--
-- Policy: opt-in only, 13+ only (Roblox enforces both on delivery and on the prompt),
-- one per user per day, no false urgency, and nothing in the game depends on opting in.

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local Social = require(Shared.Config.Social)
local Onboarding = require(Shared.Config.Onboarding)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type Profile = Types.Profile

local SECONDS_PER_DAY = 86400
local OPT_IN_ACTIONS: { [string]: boolean } = { Shown = true, Accepted = true, Declined = true }
local QUEUE_EXPIRY_SLACK = SECONDS_PER_DAY -- queue items outlive their sendAt by this much

local NotificationService = {}

-- One opt-in moment per session: nil -> "Offered" -> "Shown" -> "Done".
local promptStage: { [Player]: "Offered" | "Shown" | "Done" } = {}
local lastIncome: { [Player]: number } = {}
local vaultQueue: MemoryStoreSortedMap? = nil
local dailyLog: DataStore? = nil
local sender: any = nil -- the Open Cloud UserNotification module, when present

-- Opt-in moment ---------------------------------------------------------------------------

local function offerOptIn(player: Player, reason: string)
	local cfg = Social.Notifications
	if not cfg.PromptEnabled or promptStage[player] ~= nil then
		return
	end
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	if os.time() - profile.notify.promptedAt < cfg.PromptCooldownDays * SECONDS_PER_DAY then
		return
	end
	promptStage[player] = "Offered"
	-- Never during a pre-roll ad (Player.Presence, F2): the offline payout fires on join, before
	-- the player can see anything. A player who never becomes present is not offered this session.
	task.spawn(function()
		if Onboarding.WaitForPresence(player) then
			Net.Event("Social"):FireClient(player, "OptInMoment", { reason = reason, delay = cfg.PromptDelaySeconds })
		end
	end)
end

local function handleOptIn(player: Player, action: any): { [string]: any }
	if not RateLimiter.Check(player, "NotifyOptIn", 0.2) then
		return { ok = false, error = "Slow down!" }
	end
	local profile = DataService.Get(player)
	if not profile then
		return { ok = false, error = "Still loading your data..." }
	end
	if type(action) ~= "string" or not OPT_IN_ACTIONS[action] then
		return { ok = false, error = "Invalid request." }
	end
	-- Only a card the server offered this session can be reported, each stage once
	-- (Offered -> Shown -> Accepted / Declined), so the remote can't spam analytics.
	local stage = promptStage[player]
	if action == "Shown" then
		if stage ~= "Offered" then
			return { ok = false, error = "Nothing to answer." }
		end
		promptStage[player] = "Shown"
		profile.notify.promptedAt = os.time()
	else
		if stage ~= "Shown" then
			return { ok = false, error = "Nothing to answer." }
		end
		promptStage[player] = "Done"
	end
	GameEvents.Fire(player, "NotifyPrompt", 1, { action = action })
	return { ok = true }
end

-- launchData routing --------------------------------------------------------------------

-- SocialAction(kind, result, context?) -> { ok } (F1, retention build Step 0). Validates the
-- report against Social.Actions, records it in profile.prompts and fires GameEvents
-- "SocialAction". The favorite card is answered once per account; its Roblox result only after a
-- "Yes". Nothing here is rewarded.
local function handleSocialAction(player: Player, kind: any, result: any, context: any): { [string]: any }
	local cfg = Social.Actions
	if not RateLimiter.Check(player, "SocialAction", cfg.RateLimitSeconds) then
		return { ok = false, error = "Slow down!" }
	end
	local profile = DataService.Get(player)
	if not profile then
		return { ok = false, error = "Still loading your data..." }
	end
	if type(kind) ~= "string" or type(result) ~= "string" then
		return { ok = false, error = "Invalid request." }
	end
	local results = cfg.Kinds[kind]
	if not results or results[result] ~= true then
		return { ok = false, error = "Invalid request." }
	end
	if
		context ~= nil
		and (type(context) ~= "string" or #context > cfg.MaxContextLength or string.find(context, "[^%w_]") ~= nil)
	then
		return { ok = false, error = "Invalid request." }
	end

	local prompts = profile.prompts
	if kind == "FavoriteAsk" then
		if prompts.favoriteAskedAt > 0 then
			return { ok = false, error = "Already answered." }
		end
		prompts.favoriteAskedAt = os.time()
		prompts.favoriteResult = result
	elseif kind == "FavoriteResult" then
		if prompts.favoriteResult ~= "Yes" then
			return { ok = false, error = "Nothing to answer." }
		end
		prompts.favoriteResult = result
	elseif kind == "ShareResult" and result == "Shared" then
		prompts.shareCount += 1
	end
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "SocialAction", 1, { kind = kind, result = result, context = context })
	return { ok = true }
end

local function routeFromLaunchData(player: Player)
	local ok, joinData = pcall(function(): any
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return
	end
	-- F1 invite / shared capture: "rii1:visit:<inviterId>". Walk the friend to the inviter's pond
	-- when the inviter is in this server with a plot; otherwise they stay at their own pond (where
	-- everyone arrives). The client asks the normal Teleport remote ("Pond", plot), so
	-- TravelService still checks the trip.
	local visitId = Social.ParseVisitUserId(joinData.LaunchData)
	if visitId then
		local host = Players:GetPlayerByUserId(visitId)
		local plot = if host and host ~= player then PondService.GetPlot(host) else 0
		GameEvents.Fire(player, "SocialAction", 1, {
			kind = "InviteJoin",
			result = if plot > 0 then "HostHere" else "HostAway",
		})
		if host and plot > 0 then
			Net.Event("Social"):FireClient(player, "Route", {
				destination = "Pond",
				plot = plot,
				hostName = host.DisplayName,
			})
		end
		return
	end
	local destination = Social.ParseLaunchData(joinData.LaunchData)
	if not destination then
		return
	end
	GameEvents.Fire(player, "NotificationJoin", 1, { route = destination })
	Net.Event("Social"):FireClient(player, "Route", { destination = destination })
end

-- Sending -------------------------------------------------------------------------------

local function today(): number
	return os.time() // SECONDS_PER_DAY
end

-- Claims today's single notification for `userId` across every server. Returns true if
-- this caller may send.
local function claimDailySlot(userId: number): boolean
	local log = dailyLog
	if not log then
		return false
	end
	local claimed = false
	local day = today()
	local ok, err = pcall(function()
		log:UpdateAsync(
			tostring(userId),
			(
					function(old: any): any
						local entry = if type(old) == "table" then old else {}
						local count = if entry.day == day and type(entry.count) == "number" then entry.count else 0
						if count >= Social.Notifications.MaxPerUserPerDay then
							claimed = false
							return nil
						end
						claimed = true
						return { day = day, count = count + 1 }
					end
				) :: any
		)
	end)
	if not ok then
		warn(`[NotificationService] Daily log failed for {userId}: {err}`)
		return false
	end
	return claimed
end

-- Sends one notification. `params` values are strings (rendered as stringValue).
function NotificationService.Send(userId: number, messageKey: string, params: { [string]: string }?): boolean
	local cfg = Social.Notifications
	local message = cfg.Messages[messageKey]
	if not cfg.SendEnabled or not sender or not message or message.messageId == "" then
		return false
	end
	if not claimDailySlot(userId) then
		return false
	end
	local parameters: { [string]: any } = {}
	if params then
		for key, value in params do
			parameters[key] = { stringValue = value }
		end
	end
	local ok, result = pcall(function(): any
		return sender.createUserNotification(userId, {
			payload = {
				messageId = message.messageId,
				type = "MOMENT",
				parameters = parameters,
				joinExperience = { launchData = Social.BuildLaunchData(message.route) },
				analyticsData = { category = message.category },
			},
		})
	end)
	if not ok then
		warn(`[NotificationService] Send failed: {result}`)
		return false
	end
	if type(result) == "table" and result.statusCode ~= 200 then
		local errorInfo = if type(result.error) == "table" then result.error else {}
		warn(`[NotificationService] Send refused ({result.statusCode}): {errorInfo.message}`)
		return false
	end
	return true
end

local function queueVault(player: Player)
	local queue = vaultQueue
	local income = lastIncome[player] or 0
	if not queue or income < Social.Notifications.VaultMinIncome then
		return
	end
	local offline = PondConfig.Offline
	-- Phase 3.1: the vault fills at the player's own offline rate and cap (Still Waters).
	local profile = DataService.Get(player)
	local prestige = if profile then profile.prestige else nil
	local maxSeconds = math.floor(offline.MaxSeconds * Prestige.GetMultiplier(prestige, "OfflineCap"))
	local rate = offline.Rate * Prestige.GetMultiplier(prestige, "OfflineRate")
	local gold = math.floor(income * maxSeconds * rate)
	local sendAt = os.time() + maxSeconds
	local userId = player.UserId
	task.spawn(function()
		pcall(function()
			queue:SetAsync(tostring(userId), { gold = gold }, maxSeconds + QUEUE_EXPIRY_SLACK, sendAt)
		end)
	end)
end

local function cancelVault(player: Player)
	local queue = vaultQueue
	if not queue then
		return
	end
	local key = tostring(player.UserId)
	task.spawn(function()
		pcall(function()
			queue:RemoveAsync(key)
		end)
	end)
end

local function pollVault()
	local queue = vaultQueue
	if not queue then
		return
	end
	local ok, items = pcall(function(): { any }
		return queue:GetRangeAsync(
			Enum.SortDirection.Ascending,
			Social.Notifications.PollBatch,
			nil,
			{ sortKey = os.time() + 1 }
		)
	end)
	if not ok or type(items) ~= "table" then
		return
	end
	for _, item in items do
		local key = item.key
		local userId = tonumber(key)
		-- Remove first: whichever server removes it sends it; the daily log stops doubles.
		local removed = pcall(function()
			queue:RemoveAsync(key)
		end)
		if removed and userId and not Players:GetPlayerByUserId(userId) then
			local value = item.value
			local gold = if type(value) == "table" and type(value.gold) == "number" then value.gold else 0
			if gold > 0 then
				NotificationService.Send(userId, "PondVault", { gold = Format.Number(gold) })
			end
		end
	end
end

local function loadSender()
	local package = ServerScriptService:FindFirstChild("OpenCloud")
	local v2 = package and package:FindFirstChild("V2")
	local module = v2 and v2:FindFirstChild("UserNotification")
	if not module or not module:IsA("ModuleScript") then
		warn("[NotificationService] SendEnabled, but ServerScriptService.OpenCloud.V2.UserNotification is missing.")
		return
	end
	local ok, result = pcall(require, module)
	if ok and type(result) == "table" and type(result.createUserNotification) == "function" then
		sender = result
	else
		warn(`[NotificationService] Could not load the Open Cloud package: {result}`)
	end
end

function NotificationService.Init()
	Net.Handle("NotifyOptIn", handleOptIn)
	Net.Handle("SocialAction", handleSocialAction)

	DataService.OnProfileLoaded(function(player: Player, _profile: Profile)
		cancelVault(player)
		routeFromLaunchData(player)
	end)

	GameEvents.On(function(player: Player, name: string, _amount: number, context: { [string]: any })
		if name == "OfflineEarnings" then
			offerOptIn(player, "OfflineEarnings")
		elseif name == "Catch" then
			local rarity = context.rarity
			if type(rarity) == "string" then
				for _, tier: Types.Rarity in Rarities.Order do
					if tier == rarity then
						if Rarities.IsAtLeast(tier, "Rare") then
							offerOptIn(player, "RareCatch")
						end
						break
					end
				end
			end
		end
	end)
end

function NotificationService.Start()
	local cfg = Social.Notifications
	-- Sending needs real persistence and the Open Cloud package; Studio's in-memory mode
	-- never queues or sends anything.
	if cfg.SendEnabled and DataService.IsPersistent() then
		loadSender()
		local okLog, log = pcall(function(): DataStore
			return DataStoreService:GetDataStore(cfg.DailyLogStoreName)
		end)
		local okQueue, queue = pcall(function(): MemoryStoreSortedMap
			return MemoryStoreService:GetSortedMap(cfg.VaultQueueName)
		end)
		dailyLog = if okLog then log else nil
		vaultQueue = if okQueue then queue else nil
		if not okLog or not okQueue then
			warn("[NotificationService] Could not open the notification log / queue; sending is off.")
		end
		task.spawn(function()
			while true do
				task.wait(cfg.PollSeconds)
				if sender then
					pollVault()
				end
			end
		end)
	end

	-- Income is sampled while the player is here: PondService drops its state on leave.
	task.spawn(function()
		while true do
			task.wait(30)
			for _, player in Players:GetPlayers() do
				lastIncome[player] = PondService.GetIncome(player)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local income = PondService.GetIncome(player)
		if income > 0 then
			lastIncome[player] = income
		end
		queueVault(player)
		promptStage[player] = nil
		lastIncome[player] = nil
	end)
end

return NotificationService
