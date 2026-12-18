--!strict
-- Live-ops configuration bridge backed by Roblox ConfigService (Phase 2.3).
--
-- Reads five Configs keys (Config/LiveEvents.luau documents the schemas):
--   LuckMultiplier, GoldMultiplier, MutationMultiplier   base multipliers (numbers)
--   EventCalendar    JSON list of timed events (weather override, featured species /
--                    bait, luck / gold / mutation multipliers)
--   UpdateSchedule   JSON weekly update slot (weekday + UTC hour, boosted weather
--                    in the hour before it)
-- Every read is pcall-wrapped and validated; a malformed value is ignored with a
-- warning and the last good value (or the default) stays, so Studio, offline tests and
-- unconfigured places run cleanly.
--
-- Effective multiplier = base x (best active event value), clamped
-- (LiveEvents.EffectiveMin..Max). Gold sources call LiveConfigService.ScaleGold.
--
-- Replicated for the HUD as Workspace attributes (nil when there is nothing to show):
--   LiveEvent        string   name of the active event (the one that ends first)
--   LiveEventEndsAt  number   server time it ends
--   LiveEventKind    string   "LiveEvent" (calendar) | "UpdateBoost" (update eve)
--   LiveEventSpecies string   featured species id of the active event
--   LiveEventBait    string   featured bait id of the active event
--   LiveEventNext    string   name of the next event to start
--   LiveEventNextAt  number   server time it starts
--   LiveLuck, LiveGold, LiveMutation  number  effective multipliers (always set)
--   NextUpdateAt     number   next weekly update slot (nil if the slot is disabled)
-- All times are Workspace:GetServerTimeNow() seconds, the clock clients count down on.
--
-- HUD quests A/B flag (reports/HUD content and popup panels.md, step 5). Configs key
-- HudQuestsMode (string): "Popup" (default: QUESTS button + pop-up, guide pinned) or "Sidebar"
-- (the quest list docked open under the pinned guide card). It is assigned per player through
-- a ConfigService experiment on that key, so the value is read from the player's own snapshot
-- (GetConfigForPlayerAsync); the first GetValue on it is what enrolls the player. Enrollment is
-- targeted (the skill's "only enroll players who reach the feature"): a player whose guide is
-- not finished when their profile loads is enrolled; anyone past the guide gets the published
-- value without being enrolled, so veterans do not dilute a guide-completion / D1 test. The
-- result is published as the Player attribute HudQuestsMode, and AnalyticsBridgeService tags
-- the onboarding funnel and guide rewards with it (WaitHudQuestsMode).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LiveEvents = require(ReplicatedStorage.Shared.Config.LiveEvents)
local Quests = require(ReplicatedStorage.Shared.Config.Quests)
local Types = require(ReplicatedStorage.Shared.Types)

local DataService = require(script.Parent.DataService)
local WeatherService = require(script.Parent.WeatherService)

type LiveEvent = LiveEvents.LiveEvent
type Multipliers = LiveEvents.Multipliers
type Profile = Types.Profile

export type HudQuestsMode = "Popup" | "Sidebar"

-- HUD quests flag. The key and its values are a contract with Creator Hub Configs and
-- SidebarController, not tunables. HUD_MODE_WAIT bounds how long analytics holds a funnel step
-- for the assignment: GetConfigForPlayerAsync normally answers in well under a second, and a
-- step logged after the wait carries the default rather than being lost.
local HUD_MODE_KEY = "HudQuestsMode"
local HUD_MODE_DEFAULT: HudQuestsMode = "Popup"
local HUD_MODE_WAIT = 10 -- seconds

local LiveConfigService = {}

local base: Multipliers = { luck = 1, gold = 1, mutation = 1 }
local effective: Multipliers = { luck = 1, gold = 1, mutation = 1 }
local calendar: { LiveEvent } = LiveEvents.DefaultCalendar
local schedule: LiveEvents.UpdateSchedule = LiveEvents.DefaultSchedule
local started = false
local hudModes: { [Player]: HudQuestsMode } = {}
local hudModeResolved = Instance.new("BindableEvent") -- (player, mode)

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function readValue(snapshot: any, key: string): any
	local ok, value = pcall(function(): any
		return snapshot:GetValue(key)
	end)
	return if ok then value else nil
end

-- A JSON config arrives as a table; tolerate a JSON string too (a key created as
-- type String by mistake).
local function readJson(snapshot: any, key: string): (boolean, any)
	local value = readValue(snapshot, key)
	if type(value) == "string" then
		local ok, decoded = pcall(function(): any
			return HttpService:JSONDecode(value)
		end)
		if not ok then
			warn(`[LiveConfig] {key} is not valid JSON; keeping the previous value`)
			return false, nil
		end
		return true, decoded
	end
	return true, value
end

local function applySnapshot(snapshot: any)
	base = {
		luck = LiveEvents.BaseMultiplier(readValue(snapshot, LiveEvents.Keys.Luck)),
		gold = LiveEvents.BaseMultiplier(readValue(snapshot, LiveEvents.Keys.Gold)),
		mutation = LiveEvents.BaseMultiplier(readValue(snapshot, LiveEvents.Keys.Mutation)),
	}

	local okCalendar, rawCalendar = readJson(snapshot, LiveEvents.Keys.Calendar)
	if okCalendar then
		local parsedOk, events, problems = pcall(LiveEvents.ParseCalendar, rawCalendar)
		if parsedOk then
			calendar = events
			for _, problem in problems do
				warn(`[LiveConfig] EventCalendar: {problem} (skipped)`)
			end
		else
			warn(`[LiveConfig] EventCalendar could not be read; keeping the previous calendar`)
		end
	end

	local okSchedule, rawSchedule = readJson(snapshot, LiveEvents.Keys.Schedule)
	if okSchedule then
		local parsedOk, parsed, problems = pcall(LiveEvents.ParseSchedule, rawSchedule)
		if parsedOk then
			schedule = parsed
			for _, problem in problems do
				warn(`[LiveConfig] UpdateSchedule: {problem} (default kept)`)
			end
		else
			warn(`[LiveConfig] UpdateSchedule could not be read; keeping the previous schedule`)
		end
	end
end

local function setAttribute(name: string, value: any)
	if Workspace:GetAttribute(name) ~= value then
		Workspace:SetAttribute(name, value)
	end
end

-- Recomputes the active event, multipliers, HUD attributes and weather segments.
local function refresh()
	local t = now()
	local resolved = LiveEvents.Resolve(calendar, schedule, t)
	effective = LiveEvents.Effective(base, resolved.multipliers)

	local active = resolved.active
	setAttribute("LiveEvent", if active then active.name else nil)
	setAttribute("LiveEventEndsAt", if active then active.endsAt else nil)
	setAttribute("LiveEventKind", if active then active.source else nil)
	setAttribute("LiveEventSpecies", if active then active.featuredSpecies else nil)
	setAttribute("LiveEventBait", if active then active.featuredBait else nil)
	local nextEvent = resolved.next
	setAttribute("LiveEventNext", if nextEvent then nextEvent.name else nil)
	setAttribute("LiveEventNextAt", if nextEvent then nextEvent.startsAt else nil)
	setAttribute("LiveLuck", effective.luck)
	setAttribute("LiveGold", effective.gold)
	setAttribute("LiveMutation", effective.mutation)
	setAttribute("NextUpdateAt", resolved.nextUpdateAt)

	if started then
		WeatherService.SetScheduledSegments(LiveEvents.WeatherSegments(calendar, schedule, t))
	end
end

function LiveConfigService.GetLuckMultiplier(): number
	return effective.luck
end

function LiveConfigService.GetGoldMultiplier(): number
	return effective.gold
end

function LiveConfigService.GetMutationMultiplier(): number
	return effective.mutation
end

-- The Gold a one-off grant pays out after the live Gold multiplier. Every activity
-- Gold source goes through this (pond income, sells, auto-sell, quest and daily rewards);
-- Fish Index milestones are a one-time collection reward and deliberately do not, and
-- offline earnings are paid at 1x since the 2026-12-18 audit (an event must not multiply
-- time spent away). Fire the grant's GameEvent with the returned amount.
function LiveConfigService.ScaleGold(amount: number): number
	if amount <= 0 or amount ~= amount then
		return 0
	end
	return math.floor(amount * effective.gold)
end

-- HUD quests flag ------------------------------------------------------------------------

local function parseHudMode(value: any): HudQuestsMode?
	if value == "Popup" then
		return "Popup"
	elseif value == "Sidebar" then
		return "Sidebar"
	end
	return nil
end

local function resolveHudMode(player: Player, mode: HudQuestsMode)
	if player.Parent == nil or hudModes[player] then
		return
	end
	hudModes[player] = mode
	player:SetAttribute(HUD_MODE_KEY, mode)
	hudModeResolved:Fire(player, mode)
end

-- Reads the flag for one player: their own snapshot (enrolls them) while the guide is
-- unfinished, the published global value otherwise. Any failure falls back to the default.
local function assignHudMode(player: Player, profile: Profile)
	local guideFinished = profile.quests.step > #Quests.Guide
	local mode: HudQuestsMode? = nil
	local okService, configService = pcall(function(): any
		return (game :: any):GetService("ConfigService")
	end)
	if okService and configService then
		-- GetConfigAsync never enrolls; GetConfigForPlayerAsync + GetValue does.
		local okSnapshot, snapshot = pcall(function(): any
			if guideFinished then
				return configService:GetConfigAsync()
			end
			return configService:GetConfigForPlayerAsync(player)
		end)
		if okSnapshot and snapshot then
			local raw = readValue(snapshot, HUD_MODE_KEY)
			mode = parseHudMode(raw)
			if raw ~= nil and mode == nil then
				warn(`[LiveConfig] {HUD_MODE_KEY} = {tostring(raw)} is not "Popup" or "Sidebar"; using the default`)
			end
		end
	end
	resolveHudMode(player, mode or HUD_MODE_DEFAULT)
end

-- The player's HUD quests mode, or nil while it is still being assigned.
function LiveConfigService.GetHudQuestsMode(player: Player): HudQuestsMode?
	return hudModes[player]
end

-- Yields until the player's HUD quests mode is assigned (at most HUD_MODE_WAIT seconds), then
-- returns it, or the default if it never arrived or the player left. Call from its own thread.
function LiveConfigService.WaitHudQuestsMode(player: Player): HudQuestsMode
	local known: HudQuestsMode? = hudModes[player]
	if known ~= nil then
		return known
	end
	local thread = coroutine.running()
	local finished = false
	local connection: RBXScriptConnection? = nil
	local function finish(mode: HudQuestsMode?)
		if finished then
			return
		end
		finished = true
		if connection then
			connection:Disconnect()
		end
		task.spawn(thread, mode)
	end
	connection = hudModeResolved.Event:Connect(function(resolvedPlayer: Player, mode: HudQuestsMode)
		if resolvedPlayer == player then
			finish(mode)
		end
	end)
	task.delay(HUD_MODE_WAIT, finish, nil)
	local mode: HudQuestsMode? = coroutine.yield()
	return mode or HUD_MODE_DEFAULT
end

function LiveConfigService.Init()
	refresh()

	-- Assigned as the profile loads (the guide step decides enrollment). The ConfigService call
	-- yields, and profile-loaded callbacks run in sequence, so it gets its own thread.
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		task.spawn(assignHudMode, player, profile)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		hudModes[player] = nil
	end)
end

function LiveConfigService.Start()
	started = true
	refresh()

	-- Re-resolve on a timer: events start and end on the clock, not on config pushes.
	task.spawn(function()
		while true do
			task.wait(LiveEvents.TickSeconds)
			local ok, err = pcall(function(): any
				refresh()
				return nil
			end)
			if not ok then
				warn(`[LiveConfig] refresh failed: {err}`)
			end
		end
	end)

	task.spawn(function()
		local okService, configService = pcall(function(): any
			return (game :: any):GetService("ConfigService")
		end)
		if not okService or not configService then
			return
		end

		local okSnapshot, snapshot = pcall(function(): any
			return configService:GetConfigAsync()
		end)
		if not okSnapshot or not snapshot then
			warn("[LiveConfig] Configs failed to load; using defaults")
			return
		end

		local function reload()
			local ok, err = pcall(function()
				applySnapshot(snapshot)
				refresh()
			end)
			if not ok then
				warn(`[LiveConfig] applying Configs failed: {err}`)
			end
		end
		reload()

		pcall(function()
			snapshot.UpdateAvailable:Connect(function()
				local refreshed = pcall(function()
					snapshot:Refresh()
				end)
				if refreshed then
					reload()
				end
			end)
		end)
	end)
end

return LiveConfigService
