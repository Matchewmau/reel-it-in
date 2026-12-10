--!strict
-- Server weather + day/night cycle. State replicates through Workspace
-- attributes and Lighting.ClockTime, so clients need no remote traffic to render it:
--   Weather        WeatherId   the weather now
--   WeatherEndsAt  number      Workspace:GetServerTimeNow() when it ends
--   WeatherNext    WeatherId   the weather that follows; rolled the moment the current
--                              one starts, so a forecast built from it is always true
-- The chain itself (Clear spell -> one event -> Clear ...) lives in Config/Weather.luau.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Weather = require(Shared.Config.Weather)

type WeatherId = Types.WeatherId

local WeatherService = {}

local rng = Random.new()
local current: WeatherId = Weather.GetCalm()
local upcoming: WeatherId = Weather.GetCalm()
local endsAt = 0

function WeatherService.GetWeather(): WeatherId
	return current
end

-- The weather that will follow the current one (what WeatherNext publishes).
function WeatherService.GetNextWeather(): WeatherId
	return upcoming
end

function WeatherService.IsNight(): boolean
	return Weather.IsNight(Lighting.ClockTime)
end

function WeatherService.GetRarePlusBonus(): number
	return Weather.Defs[current].rarePlusBonus
end

-- Starts `id` for `duration` seconds and immediately rolls (and publishes) what
-- comes after it.
local function setWeather(id: WeatherId, duration: number)
	current = id
	upcoming = Weather.RollNext(rng, id)
	endsAt = Workspace:GetServerTimeNow() + duration
	Workspace:SetAttribute("Weather", id)
	Workspace:SetAttribute("WeatherNext", upcoming)
	Workspace:SetAttribute("WeatherEndsAt", endsAt)
end

-- Overrides the current weather (Studio QA via DevService). The forecast is re-rolled
-- from the forced weather, and the cycle carries on from its new end time.
function WeatherService.Force(id: WeatherId, duration: number)
	setWeather(id, duration)
end

function WeatherService.Init()
	Lighting.ClockTime = Weather.StartClockTime
	setWeather(Weather.GetCalm(), Weather.OpeningCalmSeconds)
end

function WeatherService.Start()
	-- Weather cycle: when the current weather ends, the pre-rolled forecast starts.
	task.spawn(function()
		while true do
			local remaining = endsAt - Workspace:GetServerTimeNow()
			if remaining <= 0 then
				setWeather(upcoming, Weather.RollDuration(rng, upcoming))
			else
				task.wait(math.min(remaining, Weather.CyclePollSeconds))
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
