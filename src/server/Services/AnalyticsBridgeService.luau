--!strict
-- Roblox AnalyticsService bridge listening to GameEvents.
--
-- Instruments:
--   * Onboarding funnel (one-time, in the order the guide teaches): Joined, Playing, First
--     Cast, First Catch, First Pond Slot, First Pond Income, First Sell, First Abyss Catch,
--     First Slot Expansion, Welcome Pull. "Joined" is logged as the profile loads, so
--     players who leave before their first cast show up as drop-off; "Playing" waits for
--     Player.Presence (Config/Onboarding), so a pre-roll ad that ends the visit shows up as
--     Joined without Playing (retention plan F2). The F2 guide moved the rod pull to the end
--     (FirstAbyss replaced FirstWish), so the steps were renumbered on 2026-12-19: dashboards
--     must compare funnels from before and after that date separately.
--     Every funnel step carries CustomField01 = "HudQuests - Popup" | "HudQuests - Sidebar",
--     the player's arm of the HUD quests A/B flag (LiveConfigService.WaitHudQuestsMode), so
--     the funnel can be split by variant. The funnel dashboard segments on the first step's
--     fields, so "Joined" waits for the assignment before it is logged.
--   * Guide completion: each guide reward (QuestReward, kind Guide, an Onboarding economy
--     source with SKU Guide_<step>) carries the same field, so guide completion compares by
--     variant on the Economy dashboard; the last guide step's SKU is "guide finished". No
--     separate GuideCompleted custom event (that would double-log the same moment). D1 per
--     variant comes from the ConfigService experiment's own goal metric.
--   * Economy events for every Gold source and sink, including batched passive
--     pond income (see PondConfig.IncomeReportSeconds) and backpack-full auto-sales
--     (SKU "AutoSell", separate from player sales).
--   * Custom events: ReelResult (outcome / rarity / rod), CastBlocked (reason),
--     Mythic and Colossal catches, neighbour blessings, PerfectCatch (value = combo,
--     fields rarity / species); Phase 2.4/2.5 ReferralReward (role), StormSummon,
--     RideAlong, NotifyPrompt (opt-in card action) and NotificationJoin (launchData
--     route). Referral Gold is an economy source too.
--   * Phase 3.1 Tide Reset: Tide Pearls are logged as a second economy currency
--     ("TidePearls": source = a reset, sinks = upgrades), so the Economy dashboard shows
--     how many are earned and where they go, the same way as Gold. A reset's wiped Gold is
--     a Gold sink (SKU "TideReset") so Gold balances stay consistent. Custom events
--     TideReset (value = new Tide level) and PrestigeUpgrade (value = level, field = id).
--   * Phase 3.3 monetization: PurchasePrompt (fields key / category; the prompt side of
--     the Store conversion funnel), RobuxPurchase (value = Robux, fields key / category;
--     the built-in Monetization dashboards count purchases, this adds the Store context)
--     and the rewarded-ad offline bonus as a Gold source (TimedReward, SKU
--     "AdOfflineDouble"). No Robux purchase grants Gold, so there is no IAP source.
--
-- AnalyticsService allows 120 + 20 x CCU calls per minute per server, 3 custom
-- fields per event and 100 item SKUs per currency, so SKUs and fields here are
-- drawn from small fixed sets. Every call is wrapped in pcall so Studio, offline
-- and unconfigured environments run cleanly.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Rarities = require(Shared.Config.Rarities)
local Onboarding = require(Shared.Config.Onboarding)

local DataService = require(script.Parent.DataService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

type FunnelStep = {
	step: number,
	name: string,
	event: string?, -- GameEvent that completes the step; nil = logged directly (Joined)
}

-- Order matches Quests.Guide (catch -> place -> sell -> Abyss -> expand -> welcome pull), with
-- Joined, Playing, FirstCast and FirstPondIncome added where the guide has no step.
-- Before 2026-12-19 (F2): 1 Joined, 2 FirstCast, 3 FirstCatch, 4 FirstPondSlot,
-- 5 FirstPondIncome, 6 FirstSell, 7 FirstRodPull, 8 FirstSlotExpansion.
local PLAYING_STEP = 2 -- logged directly once Player.Presence is Connected
local ONBOARDING_STEPS: { FunnelStep } = {
	{ step = 1, name = "Joined" },
	{ step = PLAYING_STEP, name = "Playing" },
	{ step = 3, name = "FirstCast", event = "Cast" },
	{ step = 4, name = "FirstCatch", event = "Catch" },
	{ step = 5, name = "FirstPondSlot", event = "PondSlotted" },
	{ step = 6, name = "FirstPondIncome", event = "PondIncome" },
	{ step = 7, name = "FirstSell", event = "Sell" },
	{ step = 8, name = "FirstAbyssCatch", event = "SaltwaterCatch" }, -- guide step 6, FirstAbyss
	{ step = 9, name = "FirstSlotExpansion", event = "BuySlot" }, -- guide step 7, ExpandPond
	{ step = 10, name = "WelcomePull", event = "RodPull" }, -- the guide's finale (moment of joy)
}

local SINK_EVENTS: { [string]: boolean } = {
	BuySlot = true,
	RodPull = true,
	BuyBait = true,
	BaitCrate = true,
	MerchantBuy = true,
	RodFuse = true,
}

-- Enum.AnalyticsEconomyTransactionType names (passed as strings, per the docs).
local TX_SHOP = "Shop"
local TX_GAMEPLAY = "Gameplay"
local TX_TIMED = "TimedReward"
local TX_ONBOARDING = "Onboarding"
local PEARL_CURRENCY = "TidePearls" -- Phase 3.1 (Config/Prestige.luau)
local TX_IAP = "IAP"

local AnalyticsBridgeService = {}

local analyticsService: any = nil
local loggedSteps: { [Player]: { [number]: boolean } } = {}

-- { CustomField01 = "HudQuests - <arm>" } for the player's HUD quests A/B arm. Yields until the
-- arm is assigned (bounded by LiveConfigService), so call it from a spawned thread.
local function hudVariantFields(player: Player): { [string]: string }
	local mode = LiveConfigService.WaitHudQuestsMode(player)
	local keys = (Enum :: any).AnalyticsCustomFieldKeys
	return { [keys.CustomField01.Name] = `HudQuests - {mode}` }
end

local function logOnboardingStep(player: Player, step: number, stepName: string)
	-- The table exists from profile load until PlayerRemoving; events fired outside
	-- that window (the final income report on leave) are not funnel progress.
	local steps = loggedSteps[player]
	if not steps or steps[step] then
		return
	end
	steps[step] = true

	if not analyticsService then
		return
	end
	-- Gameplay services fire GameEvents synchronously, so the wait for the variant runs in its
	-- own thread and never holds up the action that completed the step.
	task.spawn(function()
		local fields = hudVariantFields(player)
		pcall(function()
			analyticsService:LogOnboardingFunnelStepEvent(player, step, stepName, fields)
		end)
	end)
end

local function logEconomy(
	player: Player,
	isSource: boolean,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string,
	currency: string?,
	customFields: { [string]: string }?
)
	if not analyticsService or amount <= 0 then
		return
	end
	pcall(function()
		local flowEnum = (Enum :: any).AnalyticsEconomyFlowType
		local flowType = if isSource then flowEnum.Source else flowEnum.Sink
		analyticsService:LogEconomyEvent(
			player,
			flowType,
			currency or "Gold",
			math.floor(amount),
			math.floor(endingBalance),
			transactionType,
			itemSku,
			customFields
		)
	end)
end

-- fields: up to three string values, mapped to CustomField01..03.
local function logCustom(player: Player, eventName: string, value: number, fields: { string }?)
	if not analyticsService then
		return
	end
	pcall(function()
		local customFields: { [string]: string }? = nil
		if fields then
			local keys = (Enum :: any).AnalyticsCustomFieldKeys
			local fieldKeys = { keys.CustomField01, keys.CustomField02, keys.CustomField03 }
			local built: { [string]: string } = {}
			for index, fieldValue in fields do
				local key = fieldKeys[index]
				if key then
					built[key.Name] = fieldValue
				end
			end
			customFields = built
		end
		analyticsService:LogCustomEvent(player, eventName, value, customFields)
	end)
end

local function contextGold(context: { [string]: any }): number
	local gold = context.gold
	return if type(gold) == "number" and gold > 0 then gold else 0
end

-- Gold sources: transaction type + item SKU for each event that pays Gold.
local function sourceFor(name: string, amount: number, context: { [string]: any }): (string?, string)
	if name == "Sell" then
		return TX_GAMEPLAY, "CreatureSale"
	elseif name == "AutoSell" then
		-- Its own SKU so backpack-full sales can be told apart from player sales.
		return TX_GAMEPLAY, "AutoSell"
	elseif name == "PondIncome" then
		return TX_GAMEPLAY, "PondIncome"
	elseif name == "DailyClaim" then
		return TX_TIMED, "DailyDay_" .. tostring(amount)
	elseif name == "OfflineEarnings" then
		return TX_TIMED, "OfflineEarnings"
	elseif name == "QuestReward" then
		if context.kind == "Guide" then
			return TX_ONBOARDING, "Guide_" .. tostring(context.questId or "Unknown")
		end
		return TX_GAMEPLAY, "DailyQuest"
	elseif name == "IndexClaim" then
		return TX_GAMEPLAY, "IndexMilestone_" .. tostring(context.milestoneId or "Unknown")
	elseif name == "IndexDiscovery" then
		return TX_GAMEPLAY, "IndexDiscovery_" .. tostring(context.rarity or "Unknown")
	elseif name == "RodRefund" then
		return TX_GAMEPLAY, "RodRefund_" .. tostring(context.rodId or "Unknown")
	elseif name == "ReferralReward" then
		-- Phase 2.4: Friend Referral System payout; the invitee's is part of onboarding.
		if context.role == "Invitee" then
			return TX_ONBOARDING, "Referral_Invitee"
		end
		return TX_GAMEPLAY, "Referral_Inviter"
	elseif name == "AdReward" then
		-- Phase 3.3: rewarded video ad that repeats the last offline payout.
		return TX_TIMED, tostring(context.key or "AdReward")
	elseif name == "ShoalHaul" then
		-- F4 Shoal Runs (Group A): the server-wide shoal goal filled; one haul per player per shoal.
		return TX_GAMEPLAY, "ShoalHaul"
	elseif name == "LogbookPage" then
		-- F3 Angler's Logbook (Group C): a page of the season track paid out.
		return TX_GAMEPLAY, "LogbookPage"
	elseif name == "ExpeditionStep" then
		-- F5 Expeditions (Group C): one SKU per chain, so each water's chain reads on its own.
		return TX_GAMEPLAY, "Expedition_" .. tostring(context.chainId or "Unknown")
	elseif name == "AdminGrant" then
		-- Gold an admin command added (AdminService). Logged so the Gold total reconciles;
		-- filter the SKU out of the Economy dashboard to see player-earned Gold only.
		return TX_GAMEPLAY, "AdminGrant"
	elseif name == "RobuxPurchase" then
		-- Only the ad-only offline bonus can pay Gold, and only if it was bought with
		-- Robux instead of earned from an ad (a misconfigured product); log it honestly.
		return TX_IAP, tostring(context.key or "Unknown")
	end
	return nil, ""
end

local function itemSkuForSink(name: string, context: { [string]: any }): string
	if name == "BuySlot" then
		return "PondSlot_" .. tostring(context.slot or 0)
	elseif name == "BuyBait" then
		return "Bait_" .. tostring(context.baitId or "Unknown")
	elseif name == "MerchantBuy" then
		return "Merchant_" .. tostring(context.baitId or "Unknown")
	elseif name == "RodFuse" then
		return "Fuse_" .. tostring(context.rodId or "Unknown")
	end
	return name
end

local function onEvent(player: Player, name: string, amount: number, context: { [string]: any })
	local profile = DataService.Get(player)
	if not profile then
		return
	end

	-- 1. Onboarding funnel (each step logged once per player)
	for _, entry in ONBOARDING_STEPS do
		if entry.event == name and amount >= 1 then
			logOnboardingStep(player, entry.step, entry.name)
		end
	end

	-- 2. Economy: every Gold sink and source
	if SINK_EVENTS[name] then
		local cost = context.cost
		if type(cost) == "number" and cost > 0 then
			logEconomy(player, false, cost, profile.gold, TX_SHOP, itemSkuForSink(name, context))
		end
	else
		local transactionType, sku = sourceFor(name, amount, context)
		local gold = contextGold(context)
		if transactionType and gold > 0 then
			if name == "QuestReward" and context.kind == "Guide" then
				-- Guide completion, tagged with the HUD quests arm. The balance is read now, not
				-- after the (normally instant) wait for the arm.
				local balance = profile.gold
				local guideTx: string = transactionType
				task.spawn(function()
					local fields = hudVariantFields(player)
					logEconomy(player, true, gold, balance, guideTx, sku, nil, fields)
				end)
			else
				logEconomy(player, true, gold, profile.gold, transactionType, sku)
			end
		end
	end

	-- 2b. Phase 3.1 Tide Reset: wiped Gold, and the Tide Pearl currency
	if name == "TideReset" then
		local wiped = if type(context.goldWiped) == "number" then context.goldWiped else 0
		-- The Exchange's Seed Purse refills the wallet after the wipe: log the wipe down to 0,
		-- then the purse as its own source, so both balances add up on the dashboard.
		local seed = if type(context.startingGold) == "number" then context.startingGold else 0
		logEconomy(player, false, wiped, profile.gold - seed, TX_GAMEPLAY, "TideReset")
		if seed > 0 then
			logEconomy(player, true, seed, profile.gold, TX_GAMEPLAY, "SeedPurse")
		end
		logEconomy(player, true, amount, profile.prestige.currency, TX_GAMEPLAY, "TideReset", PEARL_CURRENCY)
	elseif name == "PrestigeUpgrade" then
		local cost = if type(context.cost) == "number" then context.cost else 0
		logEconomy(
			player,
			false,
			cost,
			profile.prestige.currency,
			TX_SHOP,
			"TideUpgrade_" .. tostring(context.upgradeId or "Unknown"),
			PEARL_CURRENCY
		)
	end

	-- 3. Custom events
	if name == "ReelResult" then
		logCustom(player, "ReelResult", 1, {
			tostring(context.outcome or "Unknown"),
			tostring(context.rarity or "Unknown"),
			tostring(context.rodId or "Unknown"),
		})
	elseif name == "CastBlocked" then
		logCustom(player, "CastBlocked", 1, { tostring(context.reason or "Unknown") })
	elseif name == "Catch" then
		local weight = if type(context.weight) == "number" then context.weight else 1
		-- Mythic or rarer (the Secret tier counts as a Mythic catch here too).
		local rarity = context.rarity
		if
			type(rarity) == "string"
			and Rarities.Info[rarity :: any] ~= nil
			and Rarities.IsAtLeast(rarity :: any, "Mythic")
		then
			logCustom(player, "MythicCatch", weight)
		end
		if context.colossal == true then
			logCustom(player, "ColossalCatch", weight)
		end
	elseif name == "Bless" then
		logCustom(player, "NeighborBlessing", 1)
	elseif name == "PerfectCatch" then
		local combo = if type(context.combo) == "number" then context.combo else 1
		logCustom(player, "PerfectCatch", combo, {
			tostring(context.rarity or "Unknown"),
			tostring(context.speciesId or "Unknown"),
		})
	-- Phase 2.4/2.5 co-play, referral and notification events
	elseif name == "ReferralReward" then
		logCustom(player, "ReferralReward", 1, { tostring(context.role or "Unknown") })
	elseif name == "StormSummon" then
		logCustom(player, "StormSummon", amount, { tostring(context.biome or "Unknown") })
	elseif name == "RideAlong" then
		logCustom(player, "RideAlong", 1, {
			tostring(context.rarity or "Unknown"),
			if context.colossal == true then "Colossal" else "Normal",
		})
	elseif name == "NotifyPrompt" then
		logCustom(player, "NotifyPrompt", 1, { tostring(context.action or "Unknown") })
	elseif name == "NotificationJoin" then
		logCustom(player, "NotificationJoin", 1, { tostring(context.route or "Unknown") })
	-- Phase 3.1
	elseif name == "TideReset" then
		logCustom(player, "TideReset", if type(context.level) == "number" then context.level else 1)
	elseif name == "PrestigeUpgrade" then
		logCustom(
			player,
			"PrestigeUpgrade",
			if type(context.level) == "number" then context.level else 1,
			{ tostring(context.upgradeId or "Unknown") }
		)
	-- Phase 3.3 monetization
	elseif name == "PurchasePrompt" then
		logCustom(player, "PurchasePrompt", 1, {
			tostring(context.key or "Unknown"),
			tostring(context.category or "Unknown"),
		})
	elseif name == "RobuxPurchase" then
		local robux = if type(context.robux) == "number" then context.robux else 0
		logCustom(player, "RobuxPurchase", robux, {
			tostring(context.key or "Unknown"),
			tostring(context.category or "Unknown"),
		})
	-- Retention build (F3 Logbook, F5 Secret Compass, F6 Challenge Tides; Group C). Their Gold
	-- (LogbookPage, ExpeditionStep) is in sourceFor above; these are the non-Gold beats.
	elseif name == "WeeklyGoal" then
		logCustom(player, "LogbookWeeklyGoal", 1, { tostring(context.goalId or "Unknown") })
	elseif name == "SecretPity" then
		logCustom(player, "SecretCompass", 1, { tostring(context.biome or "Unknown") })
	elseif name == "ChallengeTideStart" then
		logCustom(player, "ChallengeTideStart", 1, { tostring(context.ruleId or "Unknown") })
	elseif name == "ChallengeTideComplete" then
		logCustom(
			player,
			"ChallengeTideComplete",
			if type(context.level) == "number" then context.level else 1,
			{ tostring(context.ruleId or "Unknown") }
		)
	end
end

function AnalyticsBridgeService.Init()
	local ok, service = pcall(function(): any
		return (game :: any):GetService("AnalyticsService")
	end)
	if ok and service then
		analyticsService = service
	end

	-- Pre-seed completed onboarding steps from persisted lifetime counts so
	-- returning players do not re-fire early funnel steps on later sessions. A
	-- completed step implies every earlier one (the funnel treats skipped steps
	-- the same way), which also covers steps added after a player passed them.
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		local steps: { [number]: boolean } = {}
		local furthest = 0
		for _, entry in ONBOARDING_STEPS do
			local event = entry.event
			if event and (profile.quests.counts[event] or 0) >= 1 then
				furthest = math.max(furthest, entry.step)
			end
		end
		for _, entry in ONBOARDING_STEPS do
			if entry.step <= furthest then
				steps[entry.step] = true
			end
		end
		loggedSteps[player] = steps
		local first = ONBOARDING_STEPS[1]
		logOnboardingStep(player, first.step, first.name)
		-- "Playing": the device has loaded and any pre-roll ad is over (Player.Presence).
		local playing = ONBOARDING_STEPS[PLAYING_STEP]
		task.spawn(function()
			if Onboarding.WaitForPresence(player) then
				logOnboardingStep(player, playing.step, playing.name)
			end
		end)
	end)

	GameEvents.On(onEvent)
end

function AnalyticsBridgeService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		loggedSteps[player] = nil
	end)
end

return AnalyticsBridgeService
