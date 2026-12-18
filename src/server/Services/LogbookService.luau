--!strict
-- F3 Angler's Logbook (retention build plan, Group C): five weekly goals on the Saturday
-- 14:00 UTC beat and a 30-page track over a 4-week season. Tunables, the weekly pool, the
-- seeded weekly roll, page rewards and season themes live in Config/Logbook.luau.
--
-- Stamps. A completed daily quest (GameEvents QuestReward kind "Daily") stamps
-- Logbook.StampsPerDaily; a completed weekly goal stamps StampsPerWeekly. Weekly goals progress
-- on validated GameEvents (Catch, PerfectCatch, ShoalCatch) filtered by Logbook.Matches with the
-- server's own weather, clock and the player's friend state, so a client cannot move them.
--
-- Pages pay automatically (quest convention: no claim remote). Gold = Logbook.PageGoldAt(pond
-- income), live-scaled like quests; plus Common-Rare bait, chase bait on pages 10/20/30, a season
-- cosmetic on pages 8/16/24 (saved in profile.logbook.cosmetics; the renderer is not built yet)
-- and the season title on page 30 (IndexService.GrantTitle). Past page 30, bait only.
--
-- Calendar. Week and season numbers come from Logbook.WeekOf(os.time() + offset); the offset is
-- DevService.GetWeekOffset() weeks (Studio QA: `DevCommand SetWeekOffset`). A new week rerolls
-- the weekly goals (same goals on every server); a new season starts the stamps and pages at 0.
-- Nothing else resets: no streak, nothing lost for a missed day. Countdowns are server time
-- (os.time), shifted back by the QA offset so they stay true to the real schedule.
--
-- Events: WeeklyGoal { goalId, stamps }, LogbookPage { season, page, gold, baitId?, cosmeticId?,
-- titleId? } (page reached per season = the D8-28 proxy in analytics).
-- Replicates: snapshot.logbook (Types.LogbookView), replacing DataService's state-only view.
--
-- Gear styles (integration 2026-12-19, Config/GearStyles): EquipStyle(kind, styleId) wears an
-- owned Logbook piece or Challenge Tide trim, saved in profile.logbook.equipped and replicated as
-- the Player attributes GearStyles.Attributes (FishingVisualController draws bobber and line).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local Logbook = require(Shared.Config.Logbook)
local Titles = require(Shared.Config.Titles)
local GearStyles = require(Shared.Config.GearStyles)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local WeatherService = require(script.Parent.WeatherService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local IndexService = require(script.Parent.IndexService)
local DevService = require(script.Parent.DevService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type Profile = Types.Profile
type LogbookState = Types.LogbookState

-- The loop that notices a week / season change while nobody does anything (seconds).
local CALENDAR_CHECK_SECONDS = 5
local MAX_BAIT_STACK = 9999 -- QuestService's cap
-- Events that can move a weekly goal (Logbook.WeeklyPool `event`s).
local GOAL_EVENTS: { [string]: boolean } = {}
for _, def in Logbook.WeeklyPool do
	GOAL_EVENTS[def.event] = true
end

local LogbookService = {}

-- Seconds the QA offset moves the calendar (0 outside Studio QA).
local function offsetSeconds(): number
	return DevService.GetWeekOffset() * Logbook.WeekSeconds
end

local function currentWeek(): number
	return Logbook.WeekOf(os.time() + offsetSeconds())
end

local function cosmeticsOf(state: LogbookState): { [string]: boolean }
	local owned = state.cosmetics
	if type(owned) ~= "table" then
		owned = {}
		state.cosmetics = owned
	end
	return owned :: { [string]: boolean }
end

-- Repairs the saved cosmetics map (DataService reconciles the other fields).
local function sanitizeCosmetics(state: LogbookState)
	local clean: { [string]: boolean } = {}
	local raw: any = state.cosmetics
	if type(raw) == "table" then
		for id, value in raw do
			if type(id) == "string" and value == true and Logbook.GetCosmetic(id) then
				clean[id] = true
			end
		end
	end
	state.cosmetics = clean
end

-- Worn gear styles (kind -> style id). Created on first use, like the cosmetics map.
local function equippedOf(state: LogbookState): { [string]: string }
	local worn = state.equipped
	if type(worn) ~= "table" then
		worn = {}
		state.equipped = worn
	end
	return worn :: { [string]: string }
end

-- Keeps only known styles of the right kind that the player still owns (a hand-edited save, or
-- a style renamed in a later update, falls back to the default look).
local function sanitizeEquipped(profile: Profile)
	local state = profile.logbook
	local clean: { [string]: string } = {}
	local raw: any = state.equipped
	if type(raw) == "table" then
		for kind, id in raw do
			local def = if type(id) == "string" then GearStyles.Get(id) else nil
			if def and def.kind == kind and GearStyles.Owns(id, cosmeticsOf(state), profile.titles.owned) then
				clean[def.kind] = id
			end
		end
	end
	state.equipped = clean
end

local function syncStyleAttributes(player: Player, profile: Profile)
	local worn = equippedOf(profile.logbook)
	for _, kind in GearStyles.Kinds do
		player:SetAttribute(GearStyles.Attributes[kind], worn[kind])
	end
end

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- EquipStyle(kind, styleId): "" takes the kind's style off.
local function handleEquipStyle(player: Player, rawKind: any, styleId: any): { [string]: any }
	if not RateLimiter.Check(player, "EquipStyle", GearStyles.EquipRateSeconds) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	local kind = GearStyles.KindFromValue(rawKind)
	if not kind or type(styleId) ~= "string" or #styleId > 64 then
		return fail("Invalid request.")
	end
	local worn = equippedOf(profile.logbook)
	if styleId == "" then
		worn[kind] = nil
	else
		local def = GearStyles.Get(styleId)
		if not def or def.kind ~= kind then
			return fail("Unknown style.")
		end
		if not GearStyles.Owns(styleId, cosmeticsOf(profile.logbook), profile.titles.owned) then
			return fail("You haven't earned that style yet.")
		end
		worn[kind] = styleId
	end
	syncStyleAttributes(player, profile)
	DataService.MarkDirty(player)
	return { ok = true, kind = kind, equipped = worn[kind] or "" }
end

local function rollWeek(state: LogbookState, week: number)
	local weekly: { Types.QuestProgress } = {}
	for _, def in Logbook.WeeklyGoals(week) do
		table.insert(weekly, { id = def.id, progress = 0, goal = def.goal, baseline = 0, done = false })
	end
	state.week = week
	state.weekly = weekly
end

-- Brings the saved state up to the current week and season. Returns true if it changed.
local function ensureCurrent(profile: Profile): boolean
	local state = profile.logbook
	local week = currentWeek()
	local season = Logbook.SeasonOfWeek(week)
	local changed = false
	if state.season ~= season then
		state.season = season
		state.stamps = 0
		state.pagesClaimed = 0
		changed = true
	end
	local stale = state.week ~= week or #state.weekly ~= math.min(Logbook.WeeklyCount, #Logbook.WeeklyGoals(week))
	if not stale then
		for _, entry in state.weekly do
			if not Logbook.GetWeekly(entry.id) then
				stale = true -- a goal removed in an update
			end
		end
	end
	if stale then
		rollWeek(state, week)
		changed = true
	end
	return changed
end

local function payPage(player: Player, profile: Profile, page: number)
	local state = profile.logbook
	local reward = Logbook.PageReward(page, state.season)
	local parts: { string } = {}
	local gold = 0
	if reward.gold then
		gold = LiveConfigService.ScaleGold(Logbook.PageGoldAt(PondService.GetIncome(player)))
		DataService.AddGold(player, gold)
		table.insert(parts, `{Format.Number(gold)} Gold`)
	end
	for _, bait in { reward.bait, reward.chaseBait } do
		local def = if bait then Baits.Get(bait.id) else nil
		if bait and def then
			profile.baits[bait.id] = math.min(MAX_BAIT_STACK, (profile.baits[bait.id] or 0) + bait.amount)
			table.insert(parts, `{bait.amount}x {def.name}`)
		end
	end
	local cosmetic = if reward.cosmeticId then Logbook.GetCosmetic(reward.cosmeticId) else nil
	if cosmetic then
		cosmeticsOf(state)[cosmetic.id] = true
		table.insert(parts, cosmetic.name)
	end
	local title = if reward.titleId then Titles.Get(reward.titleId) else nil
	if title then
		IndexService.GrantTitle(player, title.id)
		table.insert(parts, `the "{title.name}" title`)
	end
	GameEvents.Fire(player, "LogbookPage", 1, {
		season = state.season,
		page = page,
		gold = gold,
		baitId = if reward.bait then reward.bait.id else nil,
		cosmeticId = reward.cosmeticId,
		titleId = reward.titleId,
	})
	local heading = if reward.bonus then `Logbook bonus page {page}` else `Logbook page {page} of {Logbook.Pages}`
	Net.Event("Notify"):FireClient(player, `{heading} filled!\nReward: {table.concat(parts, " + ")}`, "good")
end

local function addStamps(player: Player, profile: Profile, stamps: number)
	local state = profile.logbook
	state.stamps += stamps
	local pages = Logbook.PagesFor(state.stamps)
	while state.pagesClaimed < pages do
		-- Advance first: the page's own events must never see it unpaid.
		state.pagesClaimed += 1
		payPage(player, profile, state.pagesClaimed)
	end
end

local function goalEnv(player: Player): Logbook.GoalEnv
	local friendPct = player:GetAttribute("FriendBonusPct")
	return {
		weather = WeatherService.GetWeather(),
		night = WeatherService.IsNight(),
		withFriend = type(friendPct) == "number" and friendPct > 0,
	}
end

local function onEvent(player: Player, name: string, amount: number, context: { [string]: any })
	local daily = name == "QuestReward" and context.kind == "Daily"
	if not daily and not GOAL_EVENTS[name] then
		return
	end
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	ensureCurrent(profile)
	if daily then
		addStamps(player, profile, Logbook.StampsPerDaily)
		DataService.MarkDirty(player)
		return
	end
	local env = goalEnv(player)
	local completed: { Logbook.WeeklyDef } = {}
	for _, entry in profile.logbook.weekly do
		local def = Logbook.GetWeekly(entry.id)
		if def and not entry.done and def.event == name and Logbook.Matches(def, context, env) then
			entry.progress = math.min(entry.goal, entry.progress + math.max(1, amount))
			if entry.progress >= entry.goal then
				entry.done = true
				table.insert(completed, def)
			end
		end
	end
	for _, def in completed do
		GameEvents.Fire(player, "WeeklyGoal", 1, { goalId = def.id, stamps = Logbook.StampsPerWeekly })
		Net.Event("Notify")
			:FireClient(player, `Weekly goal done: {def.title}\n+{Logbook.StampsPerWeekly} Logbook stamps`, "good")
		addStamps(player, profile, Logbook.StampsPerWeekly)
	end
	DataService.MarkDirty(player)
end

local function buildView(profile: Profile): Types.LogbookView
	local state = profile.logbook
	local weekly: { Types.QuestView } = {}
	for _, entry in state.weekly do
		local def = Logbook.GetWeekly(entry.id)
		if def then
			table.insert(weekly, {
				id = def.id,
				kind = "Weekly",
				title = def.title,
				progress = entry.progress,
				goal = entry.goal,
				done = entry.done,
				reward = `+{Logbook.StampsPerWeekly} stamps`,
			})
		end
	end
	local owned: { string } = {}
	for id in cosmeticsOf(state) do
		table.insert(owned, id)
	end
	table.sort(owned)
	-- Real server time: undo the QA offset so the countdown matches the published schedule.
	local shift = offsetSeconds()
	return {
		season = state.season,
		seasonEndsAt = Logbook.SeasonEndsAt(state.season) - shift,
		week = state.week,
		weekEndsAt = Logbook.WeekEndsAt(state.week) - shift,
		stamps = state.stamps,
		pagesClaimed = state.pagesClaimed,
		weekly = weekly,
		cosmetics = owned,
		equipped = table.clone(equippedOf(state)),
	}
end

function LogbookService.Init()
	Net.Handle("EquipStyle", handleEquipStyle)
	GameEvents.On(onEvent)
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		sanitizeCosmetics(profile.logbook)
		sanitizeEquipped(profile)
		syncStyleAttributes(player, profile)
		if ensureCurrent(profile) then
			DataService.MarkDirty(player)
		end
	end)
	-- Registered after DataService's base snapshot, so this view replaces the state-only one.
	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if profile then
			ensureCurrent(profile)
			snapshot.logbook = buildView(profile)
		end
	end)
end

function LogbookService.Start()
	task.spawn(function()
		while true do
			task.wait(CALENDAR_CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				local profile = DataService.Get(player)
				if profile and ensureCurrent(profile) then
					DataService.MarkDirty(player)
				end
			end
		end
	end)
end

return LogbookService
