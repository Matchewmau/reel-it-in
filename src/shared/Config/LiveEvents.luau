--!strict
-- Weekly live-ops beat (Phase 2.3, reports/Reel It In improvement plan.md).
--
-- Two Configs keys (Creator Hub > Configs, read by LiveConfigService) drive it:
--   EventCalendar   JSON  a list of timed events (see ParseCalendar for the schema)
--   UpdateSchedule  JSON  the fixed weekly update slot (see ParseSchedule)
-- plus the three plain multipliers that already existed (LuckMultiplier,
-- GoldMultiplier, MutationMultiplier). Everything read from Configs is validated and
-- clamped here; a malformed value is ignored (with a reason) and never errors.
--
-- Why a weekly slot: Grow a Garden built its rhythm on a fixed Saturday update, and
-- Roblox's retention guide recommends a 2-4 week update cadence; a known slot gives
-- returning players a real reason to come back (Play days in D8-28). The countdown is
-- truthful only if updates really ship then, so the slot is config-driven and can be
-- turned off (`enabled = false`) in weeks with no update. Whatever the update ships,
-- the boosted weather in the hour before it always happens. No countdown here ever
-- points at a Robux offer.

local Types = require(script.Parent.Parent.Types)
local Weather = require(script.Parent.Weather)
local Creatures = require(script.Parent.Creatures)
local Baits = require(script.Parent.Baits)

type WeatherId = Types.WeatherId

export type Multipliers = {
	luck: number,
	gold: number,
	mutation: number,
}

export type LiveEvent = {
	id: string,
	name: string,
	startsAt: number, -- unix seconds (UTC)
	endsAt: number,
	weather: WeatherId?, -- weather override for the whole window
	featuredSpecies: string?, -- species id (shown on the HUD; a hook for later systems)
	featuredBait: string?, -- bait id (shown on the HUD; a hook for later systems)
	multipliers: Multipliers,
	source: string, -- "LiveEvent" (calendar) | "UpdateBoost" (update eve)
}

export type UpdateSchedule = {
	enabled: boolean,
	weekday: number, -- 0 = Sunday ... 6 = Saturday (UTC)
	hourUtc: number, -- 0-23
	boostMinutes: number, -- boosted weather runs this long before each update
	boostWeather: WeatherId?,
	boostName: string,
	boostMultipliers: Multipliers,
}

export type Resolved = {
	active: LiveEvent?, -- the active event that ends first (what the HUD names)
	activeCount: number,
	next: LiveEvent?, -- the next event to start (calendar or update eve)
	multipliers: Multipliers, -- max of each stat over the active events (1 = none)
	nextUpdateAt: number?, -- the next weekly update slot, nil if disabled
}

local LiveEvents = {}

-- Config keys (Creator Hub > Configs). Key names are case-sensitive.
LiveEvents.Keys = {
	Calendar = "EventCalendar",
	Schedule = "UpdateSchedule",
	Luck = "LuckMultiplier",
	Gold = "GoldMultiplier",
	Mutation = "MutationMultiplier",
}

-- Base multipliers (the three plain keys) keep the range they always had.
LiveEvents.BaseMin = 0.25
LiveEvents.BaseMax = 10
-- One event can boost a stat by up to 3x and never reduce it: events are a treat.
LiveEvents.EventMin = 1
LiveEvents.EventMax = 3
-- Base x event is clamped to this range. 5x Luck is the sim's upper test point
-- (Luck deviation row in CLAUDE.md: Mythic 0.91%, Legendary 5.2%).
LiveEvents.EffectiveMin = 0.25
LiveEvents.EffectiveMax = 5
-- The mutation multiplier has its own, lower ceiling (2026-12-18 audit, P1-2). Mutations stack
-- (every mutation rolls on its own, Mutations.CombinedMultiplier), so the multiplier is close to
-- exponential in what it does: at 5x a Chronos + Starlight Roe cast on a Storm night averaged
-- x39 per catch with 94% of catches x20 or more (x7.25 at 1x). At 1.5x the same cast stays near
-- its 1x value; tools/sim/economy.luau ("live events") checks the bound. Was EffectiveMax (5).
LiveEvents.MutationEffectiveMax = 1.5

LiveEvents.MaxEvents = 32 -- calendar entries read; the rest are ignored
LiveEvents.MinEventSeconds = 5 * 60
LiveEvents.MaxEventSeconds = 14 * 86_400 -- longer windows are cut to two weeks
LiveEvents.MaxNameLength = 32
LiveEvents.LookaheadSeconds = 8 * 86_400 -- how far ahead weather segments are pushed
LiveEvents.TickSeconds = 5 -- LiveConfigService re-resolves this often

-- The default weekly slot: Saturday 14:00 UTC (morning in the Americas, afternoon in
-- Europe), with a Storm hour before it. Storm (+35% Rare+, 2.5x mutations) is the
-- game's best weather, so the hour before each update is the best hour of the week.
-- Off by default (2026-12-18 audit, was true): the HUD counts down to "the next update", which is
-- only honest in a week that has one ("no fake urgency"). Turn it on in Configs (UpdateSchedule)
-- for weeks that ship an update.
LiveEvents.DefaultSchedule = {
	enabled = false,
	weekday = 6,
	hourUtc = 14,
	boostMinutes = 60,
	boostWeather = "Storm",
	boostName = "Update Eve Storm",
	boostMultipliers = { luck = 1, gold = 1, mutation = 1 },
} :: UpdateSchedule

-- No dated events ship in code: an event is a promise to players, so only the
-- calendar in Configs (which the team controls live) can make one.
LiveEvents.DefaultCalendar = {} :: { LiveEvent }

-- Paste-able example for Creator Hub (JSON value of EventCalendar). Also parsed by
-- tools/sim/economy.luau so the schema stays honest.
LiveEvents.ExampleCalendarJson = [[
{"events":[
 {"id":"winter-storm","name":"Winter Storm Weekend","start":"2026-12-18T18:00:00Z","end":"2026-12-21T06:00:00Z",
  "weather":"Storm","featuredSpecies":"AbyssalAngler","luck":1.5,"mutation":1.25},
 {"id":"golden-hour","name":"Golden Hour","start":"2026-12-24T17:00:00Z","end":"2026-12-24T19:00:00Z",
  "gold":2,"featuredBait":"StarlightRoe"}
]}
]]

-- UTC calendar maths ---------------------------------------------------------------------

local SECONDS_PER_DAY = 86_400

-- Days since 1970-01-01 for a proleptic Gregorian date (Howard Hinnant's algorithm).
local function daysFromCivil(year: number, month: number, day: number): number
	local y = if month <= 2 then year - 1 else year
	local era = y // 400
	local yoe = y - era * 400
	local mp = (month + 9) % 12
	local doy = (153 * mp + 2) // 5 + day - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	return era * 146_097 + doe - 719_468
end

-- 0 = Sunday ... 6 = Saturday. 1970-01-01 was a Thursday.
function LiveEvents.Weekday(unix: number): number
	return (unix // SECONDS_PER_DAY + 4) % 7
end

-- Accepts unix seconds (number) or ISO-8601 UTC text: "2026-12-19T14:00:00Z",
-- "2026-12-19T14:00Z", "2026-12-19" (midnight), or an explicit "+hh:mm"/"-hh:mm" offset.
function LiveEvents.ParseTime(value: any): number?
	if type(value) == "number" then
		if value ~= value or value < 0 or value > 4e9 then
			return nil
		end
		return math.floor(value)
	end
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(value, "^%s*(.-)%s*$", "%1")
	local text = string.upper(trimmed)
	local y, mo, d, rest = string.match(text, "^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
	if not y or not mo or not d or not rest then
		return nil
	end
	local year, month, day = tonumber(y) :: number, tonumber(mo) :: number, tonumber(d) :: number
	local hour, minute, second, offset = 0, 0, 0, 0
	if rest ~= "" then
		local h, mi, tail = string.match(rest, "^[T ](%d%d):(%d%d)(.*)$")
		if not h or not mi or not tail then
			return nil
		end
		hour, minute = tonumber(h) :: number, tonumber(mi) :: number
		local s, afterSeconds = string.match(tail, "^:(%d%d)(.*)$")
		if s and afterSeconds then
			second = tonumber(s) :: number
			tail = afterSeconds
		end
		tail = string.gsub(tail, "^%.%d+", "") -- ignore fractional seconds
		if tail ~= "" and tail ~= "Z" then
			local sign, oh, om = string.match(tail, "^([%+%-])(%d%d):?(%d%d)$")
			if not sign or not oh or not om then
				return nil
			end
			local minutes = (tonumber(oh) :: number) * 60 + (tonumber(om) :: number)
			if minutes > 14 * 60 then
				return nil
			end
			offset = (if sign == "+" then 1 else -1) * minutes * 60
		end
	end
	if month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 59 then
		return nil
	end
	local days = daysFromCivil(year, month, day)
	-- Reject dates that roll over into the next month (Feb 30 -> Mar 2).
	if month < 12 and days >= daysFromCivil(year, month + 1, 1) then
		return nil
	end
	local unix = days * SECONDS_PER_DAY + hour * 3600 + minute * 60 + second - offset
	if unix < 0 or unix > 4e9 then
		return nil
	end
	return unix
end

-- Validation -----------------------------------------------------------------------------

local function eventMultiplier(value: any): number
	if type(value) ~= "number" or value ~= value then
		return 1
	end
	return math.clamp(value, LiveEvents.EventMin, LiveEvents.EventMax)
end

function LiveEvents.BaseMultiplier(value: any): number
	if type(value) ~= "number" or value ~= value then
		return 1
	end
	return math.clamp(value, LiveEvents.BaseMin, LiveEvents.BaseMax)
end

local function cleanName(value: any, fallback: string): string
	if type(value) ~= "string" then
		return fallback
	end
	local name = string.gsub(string.gsub(value, "[%c]", ""), "^%s*(.-)%s*$", "%1")
	if name == "" then
		return fallback
	end
	if utf8.len(name) == nil then
		return fallback
	end
	if (utf8.len(name) :: number) > LiveEvents.MaxNameLength then
		name = string.sub(name, 1, (utf8.offset(name, LiveEvents.MaxNameLength + 1) :: number) - 1)
	end
	return name
end

local function readMultipliers(entry: { [string]: any }): Multipliers
	return {
		luck = eventMultiplier(entry.luck),
		gold = eventMultiplier(entry.gold),
		mutation = eventMultiplier(entry.mutation),
	}
end

-- One calendar entry. Schema (all keys optional except start/end):
--   id               string   stable id (default "event<n>")
--   name             string   shown on the HUD, max 32 chars (default "Live Event")
--   start, end       number (unix seconds) or ISO-8601 UTC text
--   weather          "Clear" | "Rain" | "Storm"   weather override for the window
--   featuredSpecies  species id (Creatures.luau)
--   featuredBait     bait id (Baits.luau)
--   luck, gold, mutation   number, clamped to 1-3 (default 1)
-- Returns (event, nil) or (nil, reason).
function LiveEvents.ParseEvent(raw: any, index: number): (LiveEvent?, string?)
	if type(raw) ~= "table" then
		return nil, `entry {index} is not an object`
	end
	local entry = raw :: { [string]: any }
	local startsAt = LiveEvents.ParseTime(entry.start or entry.startsAt)
	local endsAt = LiveEvents.ParseTime(entry["end"] or entry.endsAt)
	if not startsAt or not endsAt then
		return nil, `entry {index} has a missing or unreadable start/end`
	end
	if endsAt - startsAt < LiveEvents.MinEventSeconds then
		return nil, `entry {index} is shorter than {LiveEvents.MinEventSeconds} s`
	end
	endsAt = math.min(endsAt, startsAt + LiveEvents.MaxEventSeconds)

	local weather: WeatherId? = nil
	if entry.weather ~= nil then
		if not Weather.IsWeatherId(entry.weather) then
			return nil, `entry {index} has an unknown weather`
		end
		weather = entry.weather :: WeatherId
	end
	local featuredSpecies: string? = nil
	if type(entry.featuredSpecies) == "string" and Creatures.Get(entry.featuredSpecies) then
		featuredSpecies = entry.featuredSpecies
	end
	local featuredBait: string? = nil
	if type(entry.featuredBait) == "string" and Baits.Get(entry.featuredBait) then
		featuredBait = entry.featuredBait
	end

	local id = `event{index}`
	if type(entry.id) == "string" and entry.id ~= "" and #entry.id <= 64 then
		id = entry.id
	end
	return {
		id = id,
		name = cleanName(entry.name, "Live Event"),
		startsAt = startsAt,
		endsAt = endsAt,
		weather = weather,
		featuredSpecies = featuredSpecies,
		featuredBait = featuredBait,
		multipliers = readMultipliers(entry),
		source = "LiveEvent",
	},
		nil
end

-- EventCalendar value: either a JSON array of entries or { "events": [ ... ] }.
-- Returns the valid events sorted by start, plus the reasons any entry was skipped.
function LiveEvents.ParseCalendar(raw: any): ({ LiveEvent }, { string })
	local events: { LiveEvent } = {}
	local problems: { string } = {}
	if raw == nil then
		return events, problems
	end
	if type(raw) ~= "table" then
		table.insert(problems, "EventCalendar is not a JSON object or array")
		return events, problems
	end
	local list: any = raw
	if type((raw :: any).events) == "table" then
		list = (raw :: any).events
	end
	local seen: { [string]: boolean } = {}
	for index = 1, math.min(#list, LiveEvents.MaxEvents) do
		local event, problem = LiveEvents.ParseEvent(list[index], index)
		if event then
			if seen[event.id] then
				event.id = `{event.id}#{index}`
			end
			seen[event.id] = true
			table.insert(events, event)
		elseif problem then
			table.insert(problems, problem)
		end
	end
	if #list > LiveEvents.MaxEvents then
		table.insert(problems, `only the first {LiveEvents.MaxEvents} calendar entries are read`)
	end
	table.sort(events, function(a, b)
		return a.startsAt < b.startsAt
	end)
	return events, problems
end

-- UpdateSchedule value: { "enabled": true, "weekday": 6, "hourUtc": 14,
--   "boostMinutes": 60, "boostWeather": "Storm", "boostName": "Update Eve Storm",
--   "luck": 1, "gold": 1, "mutation": 1 }. Missing or invalid fields keep the default.
function LiveEvents.ParseSchedule(raw: any): (UpdateSchedule, { string })
	local default = LiveEvents.DefaultSchedule
	local problems: { string } = {}
	local schedule: UpdateSchedule = {
		enabled = default.enabled,
		weekday = default.weekday,
		hourUtc = default.hourUtc,
		boostMinutes = default.boostMinutes,
		boostWeather = default.boostWeather,
		boostName = default.boostName,
		boostMultipliers = table.clone(default.boostMultipliers),
	}
	if raw == nil then
		return schedule, problems
	end
	if type(raw) ~= "table" then
		table.insert(problems, "UpdateSchedule is not a JSON object")
		return schedule, problems
	end
	local entry = raw :: { [string]: any }
	if type(entry.enabled) == "boolean" then
		schedule.enabled = entry.enabled
	end
	if type(entry.weekday) == "number" and entry.weekday == entry.weekday then
		schedule.weekday = math.clamp(math.floor(entry.weekday), 0, 6)
	end
	if type(entry.hourUtc) == "number" and entry.hourUtc == entry.hourUtc then
		schedule.hourUtc = math.clamp(math.floor(entry.hourUtc), 0, 23)
	end
	if type(entry.boostMinutes) == "number" and entry.boostMinutes == entry.boostMinutes then
		schedule.boostMinutes = math.clamp(math.floor(entry.boostMinutes), 0, 180)
	end
	if entry.boostWeather ~= nil then
		if Weather.IsWeatherId(entry.boostWeather) then
			schedule.boostWeather = entry.boostWeather :: WeatherId
		elseif entry.boostWeather == false or entry.boostWeather == "" then
			schedule.boostWeather = nil -- an update eve with multipliers but no weather
		else
			table.insert(problems, "UpdateSchedule.boostWeather is not a weather id")
		end
	end
	schedule.boostName = cleanName(entry.boostName, default.boostName)
	schedule.boostMultipliers = readMultipliers(entry)
	return schedule, problems
end

-- Resolution -----------------------------------------------------------------------------

-- The first weekly update slot strictly after `now`, or nil if the slot is disabled.
function LiveEvents.NextUpdateAt(schedule: UpdateSchedule, now: number): number?
	if not schedule.enabled then
		return nil
	end
	local dayStart = (now // SECONDS_PER_DAY) * SECONDS_PER_DAY
	local daysAhead = (schedule.weekday - LiveEvents.Weekday(now)) % 7
	local candidate = dayStart + daysAhead * SECONDS_PER_DAY + schedule.hourUtc * 3600
	if candidate <= now then
		candidate += 7 * SECONDS_PER_DAY
	end
	return candidate
end

-- The update-eve windows that end after `now` and start within `horizon` seconds.
local function boostEvents(schedule: UpdateSchedule, now: number, horizon: number): { LiveEvent }
	local out: { LiveEvent } = {}
	local updateAt = LiveEvents.NextUpdateAt(schedule, now)
	if not updateAt or schedule.boostMinutes <= 0 then
		return out
	end
	local length = schedule.boostMinutes * 60
	while updateAt - length <= now + horizon do
		table.insert(out, {
			id = `update-eve-{updateAt}`,
			name = schedule.boostName,
			startsAt = updateAt - length,
			endsAt = updateAt,
			weather = schedule.boostWeather,
			featuredSpecies = nil,
			featuredBait = nil,
			multipliers = table.clone(schedule.boostMultipliers),
			source = "UpdateBoost",
		})
		updateAt += 7 * SECONDS_PER_DAY
	end
	return out
end

-- Every event (calendar + update eves) that ends after `now` and starts within `horizon`.
function LiveEvents.Upcoming(
	calendar: { LiveEvent },
	schedule: UpdateSchedule,
	now: number,
	horizon: number
): { LiveEvent }
	local all: { LiveEvent } = {}
	for _, event in calendar do
		if event.endsAt > now and event.startsAt <= now + horizon then
			table.insert(all, event)
		end
	end
	for _, event in boostEvents(schedule, now, horizon) do
		table.insert(all, event)
	end
	table.sort(all, function(a, b)
		if a.startsAt ~= b.startsAt then
			return a.startsAt < b.startsAt
		end
		return a.id < b.id
	end)
	return all
end

function LiveEvents.Resolve(calendar: { LiveEvent }, schedule: UpdateSchedule, now: number): Resolved
	local multipliers: Multipliers = { luck = 1, gold = 1, mutation = 1 }
	local active: LiveEvent? = nil
	local activeCount = 0
	local nextEvent: LiveEvent? = nil
	for _, event in LiveEvents.Upcoming(calendar, schedule, now, LiveEvents.LookaheadSeconds) do
		if event.startsAt <= now then
			activeCount += 1
			-- Overlapping events take the best of each stat instead of stacking.
			multipliers.luck = math.max(multipliers.luck, event.multipliers.luck)
			multipliers.gold = math.max(multipliers.gold, event.multipliers.gold)
			multipliers.mutation = math.max(multipliers.mutation, event.multipliers.mutation)
			if not active or event.endsAt < active.endsAt then
				active = event
			end
		elseif not nextEvent then
			nextEvent = event
		end
	end
	return {
		active = active,
		activeCount = activeCount,
		next = nextEvent,
		multipliers = multipliers,
		nextUpdateAt = LiveEvents.NextUpdateAt(schedule, now),
	}
end

-- base x event, clamped to the effective range (mutation: its own lower ceiling).
function LiveEvents.Effective(base: Multipliers, event: Multipliers): Multipliers
	return {
		luck = math.clamp(base.luck * event.luck, LiveEvents.EffectiveMin, LiveEvents.EffectiveMax),
		gold = math.clamp(base.gold * event.gold, LiveEvents.EffectiveMin, LiveEvents.EffectiveMax),
		mutation = math.clamp(base.mutation * event.mutation, LiveEvents.EffectiveMin, LiveEvents.MutationEffectiveMax),
	}
end

-- Weather windows for WeatherService (Weather.SetSegments): sorted and never
-- overlapping. Where two weather windows overlap, the calendar beats the update eve
-- and then the earlier start wins; the loser's weather is dropped (its multipliers
-- still apply through Resolve).
function LiveEvents.WeatherSegments(
	calendar: { LiveEvent },
	schedule: UpdateSchedule,
	now: number
): { Weather.WeatherSegment }
	local candidates: { LiveEvent } = {}
	for _, event in LiveEvents.Upcoming(calendar, schedule, now, LiveEvents.LookaheadSeconds) do
		if event.weather then
			table.insert(candidates, event)
		end
	end
	table.sort(candidates, function(a, b)
		local aCal = a.source == "LiveEvent"
		local bCal = b.source == "LiveEvent"
		if aCal ~= bCal then
			return aCal
		end
		if a.startsAt ~= b.startsAt then
			return a.startsAt < b.startsAt
		end
		return a.id < b.id
	end)
	local segments: { Weather.WeatherSegment } = {}
	for _, event in candidates do
		local overlaps = false
		for _, seg in segments do
			if event.startsAt < seg.endsAt and seg.startsAt < event.endsAt then
				overlaps = true
				break
			end
		end
		local weather: WeatherId? = event.weather
		if not overlaps and weather then
			local segment: Weather.WeatherSegment = {
				key = `{event.source}:{event.id}:{event.startsAt}`,
				weather = weather,
				startsAt = event.startsAt,
				endsAt = event.endsAt,
				source = event.source,
				priority = Weather.PriorityFor(event.source),
			}
			table.insert(segments, segment)
		end
	end
	table.sort(segments, function(a, b)
		return a.startsAt < b.startsAt
	end)
	return segments
end

-- Short display text for a multiplier set ("2x Gold · 1.5x Luck"); "" when all are 1.
function LiveEvents.Describe(multipliers: Multipliers): string
	local parts: { string } = {}
	local function add(value: number, label: string)
		if value > 1.001 or value < 0.999 then
			local text = string.format("%.2f", value)
			text = string.gsub(text, "0+$", "")
			text = string.gsub(text, "%.$", "")
			table.insert(parts, `{text}x {label}`)
		end
	end
	add(multipliers.gold, "Gold")
	add(multipliers.luck, "Luck")
	add(multipliers.mutation, "Mutations")
	return table.concat(parts, " · ")
end

return LiveEvents
