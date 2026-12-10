--!strict
-- Server weather + day/night cycle. State replicates through Workspace
-- attributes and Lighting.ClockTime, so clients need no remote traffic to render it:
--   Weather        WeatherId   the weather now
--   WeatherEndsAt  number      Workspace:GetServerTimeNow() when it ends
--   WeatherNext    WeatherId   the weather that follows; decided the moment the current
--                              one starts (or a scheduled live event is announced), so a
--                              forecast built from it is always true
--   WeatherEvent   string?     the event source running now ("LiveEvent", "UpdateBoost",
--                              "Summon", "Dev", ...); nil on the natural chain
-- The chain (Clear spell -> one event -> Clear ...) and the event scheduler (priorities,
-- scheduled live-event segments) live in Config/Weather.luau.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Weather = require(Shared.Config.Weather)

type WeatherId = Types.WeatherId
type WeatherSegment = Weather.WeatherSegment

local WeatherService = {}

local rng = Random.new()
local state: Weather.SchedulerState? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function getState(): Weather.SchedulerState
	local existing = state
	if existing then
		return existing
	end
	local created = Weather.NewScheduler(rng, now(), Weather.GetCalm(), Weather.OpeningCalmSeconds)
	state = created
	return created
end

local function publish()
	local s = getState()
	Workspace:SetAttribute("Weather", s.current)
	Workspace:SetAttribute("WeatherNext", s.upcoming)
	Workspace:SetAttribute("WeatherEndsAt", s.endsAt)
	Workspace:SetAttribute("WeatherEvent", s.source)
end

function WeatherService.GetWeather(): WeatherId
	return getState().current
end

-- The weather that will follow the current one (what WeatherNext publishes).
function WeatherService.GetNextWeather(): WeatherId
	return getState().upcoming
end

-- When the current weather ends (what WeatherEndsAt publishes).
function WeatherService.GetEndsAt(): number
	return getState().endsAt
end

-- The source of the running weather event, or nil on the natural chain.
function WeatherService.GetEventSource(): string?
	return getState().source
end

function WeatherService.IsNight(): boolean
	return Weather.IsNight(Lighting.ClockTime)
end

function WeatherService.GetRarePlusBonus(): number
	return Weather.Defs[getState().current].rarePlusBonus
end

--[[
	PUBLIC CONTRACT (Phase 2.3; also called by the co-op storm summon).

	WeatherService.StartEvent(weatherId, durationSeconds, source) -> boolean

	Interrupts the current weather with `weatherId` for `durationSeconds` (clamped to
	Weather.MinEventSeconds..MaxEventSeconds), sets Weather / WeatherEndsAt and re-decides
	WeatherNext so it is what really comes after the event. Returns false, changing
	nothing, if the id or duration is invalid or if a higher-priority event is running.
	Priorities (Weather.EventPriorities): "Dev" 100 > "LiveEvent" = "UpdateBoost" 30 >
	any other source (e.g. "Summon") 10 > the natural chain 0. Equal priority replaces.
	So a summon never cuts a live event short; a live event that starts during a summon
	ends the summon at the live event's start time, and WeatherEndsAt says so from the
	moment the summon begins.
]]
function WeatherService.StartEvent(weatherId: WeatherId, durationSeconds: number, source: string): boolean
	if type(source) ~= "string" or source == "" then
		return false
	end
	local started = Weather.StartEvent(getState(), rng, now(), weatherId, durationSeconds, source)
	if started then
		publish()
	end
	return started
end

-- True if StartEvent(weatherId, ..., source) would be accepted right now (no side effects).
function WeatherService.CanStartEvent(weatherId: WeatherId, source: string): boolean
	if not Weather.IsWeatherId(weatherId) then
		return false
	end
	local s = getState()
	local t = now()
	local priority = Weather.PriorityFor(source)
	if t < s.endsAt and s.priority > priority then
		return false
	end
	for _, seg in s.segments do
		if seg.startsAt <= t and t < seg.endsAt and seg.priority > priority then
			return false
		end
	end
	return true
end

-- Scheduled weather windows known in advance (LiveConfigService: calendar weather
-- overrides and the update-eve boost). Sorted, non-overlapping; see Weather.SetSegments.
function WeatherService.SetScheduledSegments(segments: { WeatherSegment })
	local s = getState()
	local t = now()
	local changed = Weather.SetSegments(s, rng, t, segments)
	if Weather.Step(s, rng, t) or changed then
		publish()
	end
end

-- Studio QA (DevService SetWeather). Always wins; anything it interrupted that is
-- still scheduled (a live event) resumes when it ends.
function WeatherService.Force(id: WeatherId, duration: number)
	WeatherService.StartEvent(id, duration, "Dev")
end

function WeatherService.Init()
	Lighting.ClockTime = Weather.StartClockTime
	getState()
	publish()
end

function WeatherService.Start()
	-- Weather cycle: steps the scheduler (chain, scheduled segments, event ends).
	task.spawn(function()
		while true do
			local s = getState()
			if Weather.Step(s, rng, now()) then
				publish()
			else
				task.wait(math.clamp(s.endsAt - now(), 0.05, Weather.CyclePollSeconds))
			end
		end
	end)

	-- Day/night cycle, stepped once a second (clients tween between steps).
	task.spawn(function()
		local hoursPerSecond = 24 / Weather.DayLengthSeconds
		while true do
			local dt = task.wait(1)
			Lighting.ClockTime = (Lighting.ClockTime + hoursPerSecond * dt) % 24
		end
	end)
end

return WeatherService
