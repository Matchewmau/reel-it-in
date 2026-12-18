--!strict
-- Co-play, referral and notification tunables (improvement plan Phase 2.4 / 2.5).
--
--   Bonus          friends + party members in the server: one combined Luck & Gold bonus
--   RideAlong      a Mythic or Colossal catch lends nearby players a short Luck buff
--   StormSummon    3+ anglers fishing one zone together call in a Storm
--   Referral       Friend Referral System reward, paid once per invitee on their first catch
--   Notifications  Experience Notifications: opt-in prompt, message payloads, launchData routes
--
-- Every value here is checked by tools/sim/social.luau (run from tools/sim/economy.luau).

local Types = require(script.Parent.Parent.Types)

type WeatherId = Types.WeatherId

local Social = {}

-- Friends and party ------------------------------------------------------------------
-- GDD: +5% Luck & Gold per friend in the server, capped at +25% (5 friends is every other
-- seat in a 6-player server, so the old cap was the most anyone could have).
-- Phase 2.4 adds +5% per member of the player's Roblox Party in this server. A party
-- member who is also a friend counts twice: joining together on purpose is the co-play
-- day Roblox's ranking rewards, and a party is the strongest signal of it. The two share
-- ONE cap, raised from 25 to 30: a full party of five friends gets +30% instead of +25%,
-- so the Gold ceiling moves by 1.30 / 1.25 = +4%. tools/sim/social.luau checks the
-- starter-rod slot 8 still takes >= 2 h at the cap.
Social.Bonus = {
	FriendPct = 5, -- per friend in the server (GDD, unchanged)
	PartyPct = 5, -- per Roblox Party member in the server (Phase 2.4)
	MaxPct = 30, -- combined friends + party cap (was 25 for friends alone)
	PartyRefreshSeconds = 15, -- safety re-read of Player.PartyId (it also has a changed signal)
}

-- Combined friends + party bonus in percent, capped.
function Social.CombinedBonusPct(friends: number, partyMembers: number): number
	local raw = math.max(0, friends) * Social.Bonus.FriendPct + math.max(0, partyMembers) * Social.Bonus.PartyPct
	return math.min(Social.Bonus.MaxPct, raw)
end

-- Ride-along luck ----------------------------------------------------------------------
-- A Mythic or Colossal catch is already a server-wide banner and skybeam. Players standing
-- near the catcher also "ride along": a short Luck buff, so a big catch is good news for
-- the people fishing next to you rather than only a reason for envy (SAB-style shared
-- moments). It does not stack: another big catch refreshes the timer, it never adds.
-- The catcher does not get it (their reward is the fish). Colossal (1.5%) + Mythic (0.3%)
-- is ~1.8% of catches, so six anglers casting every 22 s land one every ~3.4 min
-- (tools/sim/social.luau). 60 s (about three casts) keeps the buff live at most ~25% of
-- the time even then, and only for players standing near the catcher (first draft: 90 s,
-- which the sim put at 36%). Worst case with the friends/party cap: 1.30 x 1.15 = 1.495x
-- Luck, still under one rod tier (Rare rod = 1.5x), asserted by the sim.
Social.RideAlong = {
	LuckPct = 15,
	Radius = 60, -- studs from the catcher: about one fishing zone's width (zones are 60-136 studs)
	DurationSeconds = 60, -- was 90 in the first draft
}

-- Co-op storm summon ----------------------------------------------------------------------
-- Three or more players with a line out in the same fishing zone (Workspace.Map.FishingZones)
-- for a sustained window call in a Storm for the whole server: Rare+ and mutation odds
-- go up for everyone (Config/Weather.luau). The sustain window stops a group passing
-- through from triggering it; the cooldown keeps storms special. Upper bound on storm
-- time: natural ~12% + 240 s per 30 min = 13% -> ~25%, below the ~28% "storms are
-- routine" level Phase 1.5 moved away from (asserted by the sim). In practice a summon
-- needs three players parked together, so the real share is far lower.
local SUMMON_WEATHER: WeatherId = "Storm"
Social.StormSummon = {
	MinAnglers = 3,
	SustainSeconds = 20, -- the group must keep fishing together this long
	DurationSeconds = 240, -- the Storm's shortest natural duration (Weather.Defs.Storm.minDuration)
	CooldownSeconds = 30 * 60, -- per server, from the moment a summon lands
	CheckSeconds = 1,
	ZonePadding = 6, -- studs of slack around a zone volume (FishingService ZONE_PADDING)
	ProgressStep = 0.05, -- replicated progress is rounded to this, to keep attribute traffic low
}

function Social.GetSummonWeather(): WeatherId
	return SUMMON_WEATHER
end

-- Friend referral -------------------------------------------------------------------------
-- Roblox Friend Referral System: Player:GetJoinData().ReferredByPlayerId names the inviter.
-- Rewards are paid when the INVITEE lands their first catch (not per invite sent, and not
-- on a bare join), once per invitee, to both sides. No Robux value.
--   Invitee: a new player, so a flat amount: 15k is a fifth of the first Gold slot (75k,
--            ~4 min of normal play), a head start rather than a skip, plus one bundle
--            of Glowing Firefly (5 baits, 15k at the counter; works with the starter rod).
--   Inviter: max(25k, 10 min of pond income), so it stays worth having at any stage
--            (QuestService pays the same shape), plus one Starlight Roe.
-- Inviter rewards are capped per lifetime (the docs' advice against referral farming with
-- alt accounts); invitee rewards can only ever happen once per account.
Social.Referral = {
	Enabled = true,
	InviteeGold = 15_000,
	InviteeBait = { id = "GlowingFirefly", amount = 5 },
	InviterFlatGold = 25_000,
	InviterIncomeSeconds = 600,
	InviterBait = { id = "StarlightRoe", amount = 1 },
	MaxInviterRewards = 20, -- lifetime referral rewards one inviter can collect
	PendingStoreName = "ReferralPending_v1", -- DataStore: inviter userId -> { [inviteeId]: time }
	PendingMax = 50, -- entries kept per inviter while they are offline
	MessagingTopic = "ReferralReward", -- tells the inviter's server (if any) to collect now
}

-- Experience Notifications ------------------------------------------------------------------
-- Docs: https://create.roblox.com/docs/production/promotion/experience-notifications
-- Policy (Roblox + plan guardrails): users 13+ only (ExperienceNotificationService handles
-- age on the client), opt-in only, at most one per user per day, no false urgency, never
-- required for progress.
--
-- SendEnabled stays false until the Creator Hub setup in the Phase 2.5 report is done
-- (the game needs 100+ visits, a notification string per message, and the Open Cloud
-- package in ServerScriptService). messageId "" = not created yet (a placeholder: the
-- Creator Hub hands out a UUID string).
export type MessageDef = {
	messageId: string, -- notification string asset id from Creator Hub; "" = not created
	category: string, -- analyticsData.category
	route: string, -- launchData route, see Social.ParseLaunchData
	text: string, -- the string to paste into Creator Hub (<= 99 chars), for reference
}

Social.Notifications = {
	SendEnabled = false,
	PromptEnabled = true, -- the in-game opt-in card (it only appears where Roblox allows the prompt)
	PromptCooldownDays = 30, -- matches Roblox's own 30-day re-prompt window
	PromptDelaySeconds = 5, -- let the positive moment land before asking
	PromptCardSeconds = 15, -- the card dismisses itself (counts as "not now")
	MaxPerUserPerDay = 1, -- Roblox's throttle; our own UTC-day log enforces it too
	DailyLogStoreName = "NotificationLog_v1", -- DataStore: userId -> { day }
	-- Offline "vault full" notice: queued when a player leaves, sent once their offline
	-- earnings hit the cap (PondConfig.Offline.MaxSeconds), cancelled if they return first.
	VaultQueueName = "NotifyVault_v1", -- MemoryStore sorted map: userId -> { gold }, sortKey = sendAt
	VaultMinIncome = 1, -- gold/sec; nothing to tell someone with an empty pond
	PollSeconds = 60,
	PollBatch = 50,
	LaunchPrefix = "rii1",
	Messages = {
		PondVault = {
			messageId = "",
			category = "PondVault",
			route = "pond",
			text = "Your pond's 2-hour vault is full: {gold} Gold is ready at your pond.",
		},
		-- Payload ready; no trigger yet (needs a friend-best lookup, see the Phase 2.5 report).
		FriendRecord = {
			messageId = "",
			category = "FriendRecord",
			route = "zone:Freshwater",
			text = "{userId-friend} just landed a {weight} catch, beating your best. Time for a rematch?",
		},
	} :: { [string]: MessageDef },
}

-- F1 social prompts (retention build Step 0, 2026-12-19): what the SocialAction remote accepts
-- (NotificationService). The client reports a card it showed or Roblox's answer to a prompt;
-- the server validates it against this table, records profile.prompts and fires GameEvents
-- "SocialAction" for analytics. Nothing is ever rewarded. Group A owns these values.
Social.Actions = {
	RateLimitSeconds = 1, -- per player; every prompt is one tap, so 1/s is never reached by hand
	MaxContextLength = 32, -- `context` names where the prompt opened ("hud", "storm", "shoal", ...)
	-- kind -> the results it may report
	Kinds = {
		InvitePrompt = { Shown = true, Opened = true, Unavailable = true }, -- invite card / Roblox prompt
		InviteClosed = { Sent = true, Closed = true }, -- GameInvitePromptClosed (any recipients = Sent)
		-- The favorite card's answer: once per account (Yes then opens Roblox's prompt).
		FavoriteAsk = { Yes = true, NotNow = true },
		-- Roblox's favorite prompt result; only after FavoriteAsk "Yes", once.
		FavoriteResult = { Favorited = true, NotFavorited = true, Failed = true },
		ShareResult = { Shared = true, Closed = true, Failed = true }, -- capture share prompt
	} :: { [string]: { [string]: boolean } },
}

-- launchData routes: "<prefix>:pond", "<prefix>:zone:<Biome>" (Freshwater, Saltwater, Thermal).
-- Returns the Travel destination the client should request ("MyPond" or the biome's
-- Travel id), or nil for anything that is not ours (invite prompts also carry launchData).
-- A zone the player has not unlocked yet is refused by TravelService like any other trip.
local ZONE_ROUTES: { [string]: string } = {
	Freshwater = "Freshwater",
	Saltwater = "Saltwater",
	Thermal = "Thermal",
}

function Social.BuildLaunchData(route: string): string
	return `{Social.Notifications.LaunchPrefix}:{route}`
end

function Social.ParseLaunchData(launchData: any): string?
	if type(launchData) ~= "string" or #launchData > 200 then
		return nil
	end
	local prefix = Social.Notifications.LaunchPrefix .. ":"
	if string.sub(launchData, 1, #prefix) ~= prefix then
		return nil
	end
	local route = string.sub(launchData, #prefix + 1)
	if route == "pond" then
		return "MyPond"
	end
	local zone = string.match(route, "^zone:(%a+)$")
	if zone then
		return ZONE_ROUTES[zone]
	end
	return nil
end

return Social
