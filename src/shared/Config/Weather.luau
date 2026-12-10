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

function Weather.Get(id: WeatherId): WeatherDef
	return Weather.Defs[id]
end

function Weather.IsNight(clockTime: number): boolean
	return clockTime >= Weather.NightStart or clockTime < Weather.NightEnd
end

return Weather
