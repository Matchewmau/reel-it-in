--!strict
-- F4 Shoal Runs (retention build plan, Group A, 2026-12-19): a forecast, zone-local server event.
--
--   * Every 18-26 min (start to start) a shoal runs for 180 s in one fishing zone. The zone is
--     announced ForecastSeconds before it starts (Workspace ShoalNext / ShoalNextAt) and the
--     forecast is always what happens: the zone is fixed the moment it is published.
--   * Inside the running shoal, bites come sooner (the cast's bite delay x BiteDelayScale).
--     Odds, weights, mutations and GetCatchOdds are untouched: the event is speed, not Luck.
--   * Every catch in the zone fills one shared server bar ("Shoal haul 9/16"). When it fills,
--     everyone who landed MinCatchesForHaul fish there gets a Shoal Haul: Rare counter bait for
--     that water plus Gold (max(flat, income x seconds)). The bar grows a little with each extra
--     participant, so a crowd fills it with fewer fish each.
--
-- Rationale and checks: tools/sim/social.luau RunShoals (run from economy.luau section 7d):
-- time share 12-15%, catch-rate uplift for an always-present player <= 10%, Haul Gold <= 3% of
-- pond income per hour, Storm overlap, zone shares. Never sold, never skippable with Robux, no
-- Robux offer during a shoal, nothing is lost by missing one.

local Types = require(script.Parent.Parent.Types)

type Biome = Types.Biome

export type ZoneDef = {
	id: string, -- the Workspace.Map.FishingZones part name (FishingService reports it as `zone`)
	name: string, -- player-facing, used mid-sentence ("Shoal at the Abyss in 2:31")
	biome: Biome,
	weight: number, -- relative chance of being picked among the eligible zones
}

local Shoals = {}

Shoals.Enabled = true -- kill switch: false = no shoals are scheduled (DevStart still works)

-- Start-to-start gap: a ~22 min cycle (plan), so a 17-35 min session sees about one.
-- 180 / 1,320 s = 13.6% of server time.
Shoals.GapSeconds = { min = 18 * 60, max = 26 * 60 }
-- The first shoal after a server starts: sooner than a full gap, so short servers see one too
-- (still at least a full forecast away).
Shoals.FirstGapSeconds = { min = 6 * 60, max = 12 * 60 }
Shoals.ForecastSeconds = 180 -- the zone is published (and fixed) this long before the start
Shoals.DurationSeconds = 180
-- A reel that is still on the line when the shoal ends still counts toward the bar for this
-- long (the bite came during the shoal); the bite speed-up stops exactly at the end.
Shoals.CatchGraceSeconds = 8
Shoals.TickSeconds = 1

-- Bites 40% sooner (plan). Only the wait before the bite; the reel itself is unchanged.
Shoals.BiteDelayScale = 0.6

-- Shared goal: base + perExtraAngler for each participant past the first, capped. A participant
-- is anyone who has landed a fish in this shoal. Plan: base 12. Implemented 8: at the sims'
-- 22 s cast cycle with the 40% faster bite (~20.6 s), one angler fishing the whole 180 s lands
-- ~8.7 fish, so a base of 12 could never be filled alone and the haul would need company, which
-- reads as pressure to invite (plan section 3). With 8: 1 angler 8, 2 -> 12 (6 each), 3 -> 16
-- (~5.3 each), 6 -> 28 (~4.7 each). Checked in social.luau RunShoals.
Shoals.Goal = { base = 8, perExtraAngler = 4, max = 32 } -- plan: base 12
Shoals.MinCatchesForHaul = 3

-- The haul. GDD/plan: incomeSeconds = 45. Implemented 35: at the plan's ~2.73 shoals an hour a
-- player who hauled every one would get 45 x 2.73 = 123 s of income an hour (3.4%), over the
-- plan's own "Haul Gold <= 3% of pond income per hour" check; 35 s gives 2.65%.
-- flatGold is the floor for new ponds (5k is 1/15 of the first Gold slot, 75k).
Shoals.Haul = {
	incomeSeconds = 35, -- plan: 45 (see above)
	flatGold = 5_000,
	baitAmount = 3, -- Rare counter bait of the shoal's water (Shoals.HaulBaitFor), never chase bait
	withFriendBonusBait = 1, -- +1 if a friend or party member also qualified in this shoal
	maxBaitStack = 9999, -- the stack cap every shop and reward uses (GachaService, Admin)
}

-- Fishing zones a shoal can run in. Zone weights (plan: River 1, Lagoon 1, Abyss 1, Grotto 0.5,
-- no Falls): the map also has FreshwaterFalls, so with the plan's weights Freshwater would get
-- two thirds of all shoals. These keep the two starting waters close to even (Freshwater 2.5,
-- Saltwater 2.0) and the Ember Grotto a rare treat that only runs when someone present has
-- reached its Tide level (Prestige.BiomeUnlocks).
Shoals.Zones = {
	{ id = "FreshwaterFalls", name = "the Falls", biome = "Freshwater", weight = 0.5 },
	{ id = "FreshwaterRiver", name = "the River", biome = "Freshwater", weight = 1 },
	{ id = "FreshwaterLagoon", name = "the Lagoon", biome = "Freshwater", weight = 1 },
	{ id = "SaltwaterAbyss", name = "the Abyss", biome = "Saltwater", weight = 2 },
	{ id = "ThermalGrotto", name = "the Ember Grotto", biome = "Thermal", weight = 0.5 },
} :: { ZoneDef }

Shoals.ZonePadding = 6 -- studs of slack around a zone volume (FishingService ZONE_PADDING)

-- Client effects (ShoalController). One emitter per running shoal, well under the 100/s
-- per-emitter mobile cap; halved under Low VFX by Lod.ParticleScale, and Low VFX also drops the
-- gulls (a single ring stays). Reduced Motion: the ring does not pulse and the gulls hold still.
Shoals.Fx = {
	ParticlesPerSecond = 30, -- plan: Particles.perZone = 30
	Gulls = 3,
	GullHeight = 18, -- studs above the water
	GullOrbitSeconds = 14, -- one lap; slow, well under 1 Hz
	RingPulseSeconds = 2.4,
	DrawDistance = 400, -- studs; past this the gulls stop animating (the ring stays)
}

local ZONES_BY_ID: { [string]: ZoneDef } = {}
for _, zone in Shoals.Zones do
	ZONES_BY_ID[zone.id] = zone
end

function Shoals.GetZone(id: any): ZoneDef?
	return if type(id) == "string" then ZONES_BY_ID[id] else nil
end

-- Rare counter bait for the shoal's water (a bait that works there, so the haul is usable on the
-- spot): Glowing Firefly, Squid Ink Capsule, Mineral Geode.
function Shoals.HaulBaitFor(biome: Biome): string
	if biome == "Saltwater" then
		return "SquidInkCapsule"
	elseif biome == "Thermal" then
		return "MineralGeode"
	end
	return "GlowingFirefly"
end

-- Seconds from one shoal's start to the next.
function Shoals.RollGap(rng: Random, first: boolean?): number
	local range = if first then Shoals.FirstGapSeconds else Shoals.GapSeconds
	return rng:NextNumber(range.min, range.max)
end

-- A weighted pick among `eligible` zone ids (nil = every zone). Returns nil when none is left.
function Shoals.PickZone(rng: Random, eligible: { [string]: boolean }?): ZoneDef?
	local candidates: { ZoneDef } = {}
	local weights: { number } = {}
	local total = 0
	for _, zone in Shoals.Zones do
		if zone.weight > 0 and (eligible == nil or eligible[zone.id] == true) then
			table.insert(candidates, zone)
			table.insert(weights, zone.weight)
			total += zone.weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for index, weight in weights do
		roll -= weight
		if roll <= 0 then
			return candidates[index]
		end
	end
	return candidates[#candidates]
end

-- The shared bar's target for `participants` anglers (at least one).
function Shoals.GoalFor(participants: number): number
	local goal = Shoals.Goal
	return math.min(goal.max, goal.base + goal.perExtraAngler * math.max(0, participants - 1))
end

-- Gold for one Shoal Haul at `incomePerSecond` (before the live Gold event multiplier).
function Shoals.HaulGold(incomePerSecond: number): number
	local haul = Shoals.Haul
	return math.max(haul.flatGold, math.floor(math.max(0, incomePerSecond) * haul.incomeSeconds))
end

function Shoals.HaulBaitAmount(withFriend: boolean): number
	return Shoals.Haul.baitAmount + (if withFriend then Shoals.Haul.withFriendBonusBait else 0)
end

-- Expected share of server time with a shoal running (duration / mean start-to-start gap).
function Shoals.TimeShare(): number
	local gap = Shoals.GapSeconds
	return Shoals.DurationSeconds / ((gap.min + gap.max) / 2)
end

return Shoals
