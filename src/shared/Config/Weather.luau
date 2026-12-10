--!strict
-- Server weather + day/night cycle tunables. Weather gates the Storm-Charged
-- mutation and night gates Bioluminescent (see Mutations.luau).

local Types = require(script.Parent.Parent.Types)
local Weighted = require(script.Parent.Parent.Util.Weighted)

type WeatherId = Types.WeatherId

export type WeatherVisual = {
	brightness: number,
	outdoorAmbient: Color3,
	ambient: Color3,
	fogColor: Color3,
	fogStart: number,
	fogEnd: number,
	atmosphereDensity: number,
	atmosphereOffset: number,
	atmosphereColor: Color3,
	atmosphereDecay: Color3,
	atmosphereHaze: number,
	cloudCover: number,
	cloudDensity: number,
	cloudColor: Color3,
	rainRate: number,
	rainSpeedMin: number,
	rainSpeedMax: number,
	rainWindX: number,
}

export type WeatherDef = {
	id: WeatherId,
	name: string,
	weight: number, -- chance this event follows a Clear spell (unused on the calm weather itself)
	minDuration: number, -- seconds
	maxDuration: number,
	rarePlusBonus: number, -- additive bonus to Rare+ hook weights while active
	mutationMultiplier: number, -- multiplier applied to non-weather mutation chances
	hudNote: string?,
	visual: WeatherVisual,
}

local Weather = {}

Weather.DayLengthSeconds = 720 -- one full in-game day
Weather.StartClockTime = 9
Weather.NightStart = 18.5
Weather.NightEnd = 5.5

-- Client environmental effect tunables (used by WeatherVisualController).
Weather.VisualConfig = {
	TransitionSeconds = 3.5,
	EmitterHeight = 32, -- studs above camera XZ
	EmitterSizeX = 72,
	EmitterSizeZ = 72,
	RainParticleSize = 0.18,
	RainParticleSquash = 2.6,
	RainLifetimeMin = 0.75,
	RainLifetimeMax = 1.05,
	RainLightEmission = 0.25,
	RainColor = Color3.fromRGB(205, 228, 255),
	LightningMinInterval = 8,
	LightningMaxInterval = 15,
	LightningFlashBrightness = 4.6,
	LightningFadeSeconds = 0.28,
	LightningBoltFadeSeconds = 0.25,
	LightningBoltDistanceMin = 210,
	LightningBoltDistanceMax = 290,
	LightningBoltTopY = 175,
	LightningBoltBottomY = 42,
	LightningBoltSegments = 5,
	LightningBoltJitter = 14,
	LightningBoltThickness = 1.6,
	LightningBoltColor = Color3.fromRGB(225, 240, 255),
}

Weather.Defs = {
	Clear = {
		id = "Clear",
		name = "Clear",
		weight = 0, -- unused: Clear always follows an event (was 48; first pass 60)
		minDuration = 540, -- was 150 (first pass 180)
		maxDuration = 780, -- was 240 (first pass 360)
		rarePlusBonus = 0,
		mutationMultiplier = 1.0,
		visual = {
			brightness = 2.2,
			outdoorAmbient = Color3.fromRGB(140, 152, 168),
			ambient = Color3.fromRGB(90, 100, 112),
			fogColor = Color3.fromRGB(192, 214, 232),
			fogStart = 180,
			fogEnd = 1200,
			atmosphereDensity = 0.22,
			atmosphereOffset = 0.25,
			atmosphereColor = Color3.fromRGB(199, 224, 245),
			atmosphereDecay = Color3.fromRGB(106, 130, 160),
			atmosphereHaze = 0.5,
			cloudCover = 0.42,
			cloudDensity = 0.45,
			cloudColor = Color3.fromRGB(242, 246, 255),
			rainRate = 0,
			rainSpeedMin = 48,
			rainSpeedMax = 62,
			rainWindX = -6,
		},
	},
	Rain = {
		id = "Rain",
		name = "Rain",
		weight = 60, -- 60% of events are Rain (was 32 in the no-repeat chain; first pass 28)
		minDuration = 240, -- unchanged (first pass 120)
		maxDuration = 360, -- was 420 (first pass 240)
		rarePlusBonus = 0.12, -- first pass 0.05
		mutationMultiplier = 1.5,
		hudNote = "Storm-Charged & +50% Mutations!",
		visual = {
			brightness = 1.45,
			outdoorAmbient = Color3.fromRGB(98, 114, 134),
			ambient = Color3.fromRGB(68, 78, 92),
			fogColor = Color3.fromRGB(132, 150, 170),
			fogStart = 90,
			fogEnd = 650,
			atmosphereDensity = 0.38,
			atmosphereOffset = 0.12,
			atmosphereColor = Color3.fromRGB(148, 166, 188),
			atmosphereDecay = Color3.fromRGB(76, 90, 112),
			atmosphereHaze = 2.0,
			cloudCover = 0.78,
			cloudDensity = 0.72,
			cloudColor = Color3.fromRGB(168, 178, 194),
			rainRate = 180,
			rainSpeedMin = 56,
			rainSpeedMax = 72,
			rainWindX = -10,
		},
	},
	Storm = {
		id = "Storm",
		name = "Storm",
		weight = 40, -- 40% of events are Storms (was 20 in the no-repeat chain; first pass 12)
		minDuration = 240, -- unchanged (first pass 90)
		maxDuration = 360, -- unchanged (first pass 180)
		-- Storms now fill ~12% of server time (was ~28%), so each one pays more.
		rarePlusBonus = 0.35, -- was 0.25 (first pass 0.10)
		mutationMultiplier = 2.5, -- was 2.0
		hudNote = "Rare+ & 2.5x Mutations!",
		visual = {
			brightness = 0.95,
			outdoorAmbient = Color3.fromRGB(64, 76, 98),
			ambient = Color3.fromRGB(46, 54, 70),
			fogColor = Color3.fromRGB(78, 92, 116),
			fogStart = 55,
			fogEnd = 420,
			atmosphereDensity = 0.48,
			atmosphereOffset = 0.05,
			atmosphereColor = Color3.fromRGB(96, 112, 140),
			atmosphereDecay = Color3.fromRGB(48, 56, 78),
			atmosphereHaze = 3.5,
			cloudCover = 0.95,
			cloudDensity = 0.92,
			cloudColor = Color3.fromRGB(96, 106, 126),
			rainRate = 380,
			rainSpeedMin = 70,
			rainSpeedMax = 92,
			rainWindX = -18,
		},
	},
} :: { [WeatherId]: WeatherDef }

local ORDER: { WeatherId } = { "Clear", "Rain", "Storm" }
Weather.Order = ORDER

-- The weather chain (Phase 1.5, reports/Reel It In improvement plan.md).
-- Was: any weather except the current one, by weight. That kept Rain + Storm on ~71%
-- of server time (Clear ~29 / Rain ~43 / Storm ~28%), so a storm was routine. Now every
-- event clears up before the next one: Clear spell -> one event (Rain 60% / Storm 40%)
-- -> Clear spell -> ... Long-run time share from the durations above (asserted by
-- tools/sim/economy.luau): Clear ~69%, Rain ~19%, Storm ~12%. One cycle averages
-- ~16 min, so a 17-35 min daily session (GameAnalytics 2025 median / p75) usually
-- sees one or two events, and a storm turns up about every 40 min.
local CALM: WeatherId = "Clear"
Weather.Calm = CALM -- read it through Weather.GetCalm() in strict code (union typing)
function Weather.GetCalm(): WeatherId
	return CALM
end
-- A fresh server shows its first event after this long instead of a full Clear spell,
-- so the first players in see weather during their first session.
Weather.OpeningCalmSeconds = 240
-- WeatherService re-checks the end time at least this often (seconds), because a
-- DevCommand SetWeather can move it at any moment.
Weather.CyclePollSeconds = 1

-- Chance of each weather coming next after `current` (sums to 1).
function Weather.TransitionChances(current: WeatherId): { [WeatherId]: number }
	local chances: { [WeatherId]: number } = {}
	if current ~= CALM then
		chances[CALM] = 1
		return chances
	end
	local total = 0
	for _, id: WeatherId in ORDER do
		if id ~= CALM then
			total += Weather.Defs[id].weight
		end
	end
	for _, id: WeatherId in ORDER do
		if id ~= CALM then
			chances[id] = Weather.Defs[id].weight / total
		end
	end
	return chances
end

-- Rolls the weather that follows `current`. WeatherService rolls it the moment
-- `current` starts and publishes it, so the forecast is always what really comes next.
function Weather.RollNext(rng: Random, current: WeatherId): WeatherId
	local chances = Weather.TransitionChances(current)
	local options: { WeatherId } = {}
	local weights: { number } = {}
	for _, id: WeatherId in ORDER do
		local chance = chances[id]
		if chance and chance > 0 then
			table.insert(options, id)
			table.insert(weights, chance)
		end
	end
	return options[Weighted.PickIndex(rng, weights)]
end

function Weather.RollDuration(rng: Random, id: WeatherId): number
	local def = Weather.Defs[id]
	return rng:NextNumber(def.minDuration, def.maxDuration)
end

-- Long-run share of server time spent in each weather: the chain's stationary
-- distribution (damped power iteration, so a strict alternation converges too)
-- weighted by each weather's mean duration. Sums to 1.
function Weather.TimeShares(): { [WeatherId]: number }
	local visits: { [WeatherId]: number } = {}
	for _, id: WeatherId in ORDER do
		visits[id] = 1 / #ORDER
	end
	for _ = 1, 200 do
		local stepped: { [WeatherId]: number } = {}
		for _, from: WeatherId in ORDER do
			for to: WeatherId, chance in Weather.TransitionChances(from) do
				stepped[to] = (stepped[to] or 0) + visits[from] * chance
			end
		end
		for _, id: WeatherId in ORDER do
			visits[id] = 0.5 * visits[id] + 0.5 * (stepped[id] or 0)
		end
	end
	local shares: { [WeatherId]: number } = {}
	local total = 0
	for _, id: WeatherId in ORDER do
		local def = Weather.Defs[id]
		shares[id] = visits[id] * (def.minDuration + def.maxDuration) / 2
		total += shares[id]
	end
	for _, id: WeatherId in ORDER do
		shares[id] /= total
	end
	return shares
end

-- Weather events and the scheduler (Phase 2.3) ----------------------------------------
--
-- On top of the chain, the weather can be overridden by events:
--   * scheduled segments: live-event weather from the Configs calendar and the boosted
--     weather in the hour before each weekly update (LiveConfigService pushes them in
--     advance, so the forecast can name them before they start);
--   * WeatherService.StartEvent calls (co-op storm summon, DevCommand SetWeather).
-- An event of LOWER priority never interrupts a higher one (a summon cannot cut a
-- live event short), and a running event is cut short only by a higher one: a live
-- event that starts during a summon ends the summon at the live event's start, and
-- that end time is published up front. `upcoming` is always what really follows
-- `current` unless something with no advance notice (a summon, a Dev command, a
-- config change) interrupts it.
--
-- The scheduler is plain data + functions so tools/sim/economy.luau can walk it and
-- assert that the forecast is truthful. WeatherService owns one and publishes it.

-- Priority of each event source. Anything not listed (a summon, other gameplay) gets
-- DefaultEventPriority. The natural chain is ChainPriority.
Weather.ChainPriority = 0
Weather.DefaultEventPriority = 10
Weather.EventPriorities = {
	LiveEvent = 30, -- calendar weather override (Configs EventCalendar)
	UpdateBoost = 30, -- boosted weather in the hour before each weekly update
	Dev = 100, -- Studio DevCommand SetWeather: always wins (QA)
} :: { [string]: number }
-- StartEvent clamps its duration to this range (seconds); <= 0 or NaN is refused.
Weather.MinEventSeconds = 5
Weather.MaxEventSeconds = 14 * 86_400

function Weather.PriorityFor(source: string): number
	return Weather.EventPriorities[source] or Weather.DefaultEventPriority
end

function Weather.IsWeatherId(value: any): boolean
	return type(value) == "string" and (Weather.Defs :: any)[value] ~= nil
end

-- A weather window known in advance (calendar or update boost). Segments handed to
-- the scheduler are sorted by start and never overlap (LiveEvents.WeatherSegments).
export type WeatherSegment = {
	key: string, -- stable id, so re-pushing the same calendar is a no-op
	weather: WeatherId,
	startsAt: number, -- server time (unix seconds)
	endsAt: number,
	source: string, -- "LiveEvent" | "UpdateBoost"
	priority: number,
}

export type SchedulerState = {
	current: WeatherId,
	upcoming: WeatherId, -- what follows `current` (published as WeatherNext)
	endsAt: number, -- when `current` ends (published as WeatherEndsAt)
	plannedEnd: number, -- `endsAt` before any cut for a scheduled segment
	priority: number, -- priority of what is running (ChainPriority = natural chain)
	source: string?, -- event source, nil on the natural chain
	key: string?, -- segment key / event id of what is running
	fromSegment: boolean, -- what is running is a scheduled segment
	upcomingFromSegment: boolean, -- `upcoming` was set by a segment, not rolled
	segments: { WeatherSegment },
}

-- Plans what follows `id` running from `startT` to `endT` at `priority`. Returns the
-- (possibly earlier) end, and the following weather if a segment decides it (nil =
-- the chain decides it).
local function planAfter(
	state: SchedulerState,
	startT: number,
	endT: number,
	priority: number,
	selfKey: string?
): (number, WeatherId?)
	for _, seg in state.segments do
		if seg.key == selfKey or seg.endsAt <= startT then
			continue
		end
		if seg.startsAt > startT and seg.startsAt < endT then
			if seg.priority >= priority then
				return seg.startsAt, seg.weather -- the segment cuts this weather short
			elseif seg.endsAt > endT then
				return endT, seg.weather -- we outrank it; it takes over when we end
			end
			-- It starts and ends inside us (and we outrank it): it never shows.
		elseif seg.startsAt <= startT then
			-- Running now but we interrupted it (a Dev command): it resumes after us.
			if seg.endsAt > endT then
				return endT, seg.weather
			end
		else
			if seg.startsAt == endT then
				return endT, seg.weather
			end
			break -- starts after we end; the chain decides what comes first
		end
	end
	return endT, nil
end

local function begin(
	state: SchedulerState,
	rng: Random,
	now: number,
	id: WeatherId,
	endT: number,
	priority: number,
	source: string?,
	key: string?,
	fromSegment: boolean
)
	local endsAt: number, following: WeatherId? = planAfter(state, now, endT, priority, key)
	state.current = id
	state.endsAt = endsAt
	state.plannedEnd = endT
	state.priority = priority
	state.source = source
	state.key = key
	state.fromSegment = fromSegment
	state.upcomingFromSegment = following ~= nil
	state.upcoming = following or Weather.RollNext(rng, id)
end

local function segmentAt(state: SchedulerState, now: number): WeatherSegment?
	for _, seg in state.segments do
		if seg.startsAt <= now and now < seg.endsAt then
			return seg
		end
	end
	return nil
end

-- A fresh scheduler: `first` runs on the chain for `duration` seconds.
function Weather.NewScheduler(rng: Random, now: number, first: WeatherId, duration: number): SchedulerState
	local state: SchedulerState = {
		current = first,
		upcoming = first,
		endsAt = now,
		plannedEnd = now,
		priority = Weather.ChainPriority,
		source = nil,
		key = nil,
		fromSegment = false,
		upcomingFromSegment = false,
		segments = {},
	}
	begin(state, rng, now, first, now + duration, Weather.ChainPriority, nil, nil, false)
	return state
end

-- Advances the scheduler to `now`. Returns true if the published state changed.
function Weather.Step(state: SchedulerState, rng: Random, now: number): boolean
	if now >= state.endsAt and state.priority ~= Weather.ChainPriority then
		state.priority = Weather.ChainPriority
		state.source = nil
		state.key = nil
		state.fromSegment = false
	end
	local seg = segmentAt(state, now)
	if seg and state.key ~= seg.key and state.priority <= seg.priority then
		begin(state, rng, now, seg.weather, seg.endsAt, seg.priority, seg.source, seg.key, true)
		return true
	end
	if now >= state.endsAt then
		local nextId: WeatherId = state.upcoming
		begin(state, rng, now, nextId, now + Weather.RollDuration(rng, nextId), Weather.ChainPriority, nil, nil, false)
		return true
	end
	return false
end

-- Starts an event now. Returns false (and changes nothing) if `id` or the duration
-- is invalid, or if something of higher priority is running.
function Weather.StartEvent(
	state: SchedulerState,
	rng: Random,
	now: number,
	id: any,
	durationSeconds: any,
	source: string
): boolean
	if not Weather.IsWeatherId(id) then
		return false
	end
	if type(durationSeconds) ~= "number" or durationSeconds ~= durationSeconds or durationSeconds <= 0 then
		return false
	end
	local priority = Weather.PriorityFor(source)
	if now < state.endsAt and state.priority > priority then
		return false
	end
	-- A live segment running right now is still "running" even if a Dev command ended
	-- it early, so a summon cannot slip in between.
	local seg = segmentAt(state, now)
	if seg and seg.priority > priority then
		return false
	end
	local duration = math.clamp(durationSeconds, Weather.MinEventSeconds, Weather.MaxEventSeconds)
	local weatherId: WeatherId = id
	begin(state, rng, now, weatherId, now + duration, priority, source, `{source}@{now}`, false)
	return true
end

local function sameSegments(a: { WeatherSegment }, b: { WeatherSegment }): boolean
	if #a ~= #b then
		return false
	end
	for index, seg in a do
		local other = b[index]
		if
			seg.key ~= other.key
			or seg.weather ~= other.weather
			or seg.startsAt ~= other.startsAt
			or seg.endsAt ~= other.endsAt
			or seg.priority ~= other.priority
		then
			return false
		end
	end
	return true
end

-- Replaces the scheduled segments (sorted by start, non-overlapping). Re-plans what
-- is running so its end time and forecast account for them. Returns true if the
-- published state may have changed.
function Weather.SetSegments(state: SchedulerState, rng: Random, now: number, segments: { WeatherSegment }): boolean
	local sorted = table.clone(segments)
	table.sort(sorted, function(a, b)
		return a.startsAt < b.startsAt
	end)
	if sameSegments(state.segments, sorted) then
		return false
	end
	state.segments = sorted

	if state.fromSegment then
		local still: WeatherSegment? = nil
		for _, seg in sorted do
			if seg.key == state.key then
				still = seg
			end
		end
		if still then
			state.plannedEnd = still.endsAt
		elseif now < state.plannedEnd then
			-- The live event was removed from the calendar before its end: end it now
			-- and let the forecast (or the next segment) take over on the next step.
			-- (A segment that simply finished also drops out of the list; that is not
			-- a removal and must not touch the forecast.)
			state.endsAt = now
			state.plannedEnd = now
		end
	end

	local endsAt: number, following: WeatherId? =
		planAfter(state, now, math.max(now, state.plannedEnd), state.priority, state.key)
	state.endsAt = endsAt
	if following then
		state.upcoming = following
		state.upcomingFromSegment = true
	elseif state.upcomingFromSegment then
		-- The segment that decided the forecast is gone: roll it from the chain.
		state.upcoming = Weather.RollNext(rng, state.current)
		state.upcomingFromSegment = false
	end
	return true
end

function Weather.Get(id: WeatherId): WeatherDef
	return Weather.Defs[id]
end

function Weather.IsNight(clockTime: number): boolean
	return clockTime >= Weather.NightStart or clockTime < Weather.NightEnd
end

return Weather
