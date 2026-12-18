--!strict
-- Pond slots, pricing, Epic+ auras, social tunables and the pond income
-- formula (GDD §3 + §4 auras).
--
-- ComputeIncome / GetFishingModifiers are pure, so the server uses them as the
-- source of truth and the client can reuse them for previews.

local Types = require(script.Parent.Parent.Types)
local Creatures = require(script.Parent.Creatures)

type CreatureInstance = Types.CreatureInstance

export type AuraDef = {
	id: string,
	name: string,
	description: string,
	-- Only the fields an aura uses are set.
	adjacentIncomeBonus: number?, -- Regeneration
	surgeInterval: number?, -- Static Surge
	surgeChance: number?,
	luckBonus: number?, -- Dragon's Hoard
	weightBonus: number?,
	rarePlusBonus: number?, -- Lure Light
	incomePerUniqueSpecies: number?, -- Tidal Harmony
	starfallInterval: number?, -- Cosmic Tide
	starfallDuration: number?,
	starfallMultiplier: number?,
}

export type IncomeModifiers = {
	starfall: boolean?,
	-- Phase 3.1: permanent Tide Reset multiplier (Prestige.GetMultiplier(state, "PondIncome")).
	-- Scales perSlot and total only; pondMultiplier stays the aura multiplier.
	incomeMultiplier: number?,
}

export type IncomeBreakdown = {
	perSlot: { [number]: number }, -- final gold/sec per slot (all aura bonuses applied)
	total: number,
	pondMultiplier: number,
	uniqueSpecies: number,
	activeAuras: { [string]: boolean },
}

export type FishingModifiers = {
	luckBonus: number, -- additive (0.25 = +25% rod luck)
	weightBonus: number, -- additive to weight power
	rarePlusBonus: number, -- additive to Rare+ hook weights
}

local PondConfig = {}

PondConfig.PlotCount = 6 -- one pond plot per player, 6-player servers
PondConfig.BackpackCap = 30 -- unslotted creatures a player can hold

-- Slots ---------------------------------------------------------------------------

PondConfig.FreeSlots = 3
PondConfig.MaxGoldSlots = 8
-- Slot prices exactly as written in the GDD (§3).
local GDD_SLOT_COSTS: { [number]: number } = {
	[4] = 500,
	[5] = 2_500,
	[6] = 12_000,
	[7] = 60_000,
	[8] = 250_000,
}

-- Balance refinement. tools/sim/economy.luau showed that with the GDD's gold/sec
-- bands a new player earned all five Gold slots in under 10 minutes at the GDD
-- prices, while the GDD's own target is ~5-10 minutes for slot 4 alone. Rather
-- than shrink the gold/sec numbers players see on every fish, all slot prices
-- are multiplied by one factor, which preserves the GDD's price ratios.
PondConfig.PriceScale = 300 -- was 150 (GDD: 1)
-- Phase 1.4: slots past LateGrowthFrom also grow by LateGrowth per slot, on top of
-- the GDD's own ~5x steps (Pecorella: costs must outgrow income to make a wall), and the
-- last Gold slot carries one more step, WallGrowth: it is the wall before the rod ladder.
--   cost(slot) = GDD(slot) x PriceScale x LateGrowth ^ max(0, slot - LateGrowthFrom + 1)
--                (x WallGrowth for slot MaxGoldSlots)
-- 2026-12-18 audit (P1-1): the old prices (150x, 1.9, no wall: 75k / 375k / 3.42M / 32.5M /
-- 257M) were tuned on a sim player who used no bait, took the welcome pull after slot 8 and
-- earned no quest, ladder, Index or offline Gold. The guided player in tools/sim/model.luau
-- does all of that and earned ~5x as fast: slot 8 at ~49 min, slot 7 at ~18 min. Now
-- 150k / 750k / 7.92M / 87.1M / 2.08B (longhorizon.luau --strict, guided, seeds 1-3:
-- slot 6 ~13 min, 7 ~35-37 min, 8 2.13-2.19 h; longest gap, slot 6 -> 7, 21-23 min). Re-run
-- tools/sim/economy.luau and tools/sim/longhorizon.luau after changing this or any income value.
PondConfig.LateGrowthFrom = 6
PondConfig.LateGrowth = 2.2 -- was 1.9 (GDD/first pass: 1, no extra growth)
PondConfig.WallGrowth = 2.8 -- was 1 (none); the last Gold slot only

local slotCosts: { [number]: number } = {}
for slot, cost in GDD_SLOT_COSTS do
	local lateSteps = math.max(0, slot - PondConfig.LateGrowthFrom + 1)
	local raw = cost * PondConfig.PriceScale * PondConfig.LateGrowth ^ lateSteps
	if slot == PondConfig.MaxGoldSlots then
		raw *= PondConfig.WallGrowth
	end
	-- Three significant figures, so prices read cleanly in the UI.
	local magnitude = 10 ^ math.max(0, math.floor(math.log10(raw)) - 2)
	slotCosts[slot] = math.floor(raw / magnitude + 0.5) * magnitude
end
PondConfig.SlotCosts = slotCosts

-- Robux pond passes (Pond Expansion I, Master Aquarium) live in Config/Monetization
-- with every other paid item; MaxSlots leaves room for both (+2 each).
PondConfig.MaxSlots = PondConfig.MaxGoldSlots + 4

-- Pond growth (presentation only) ---------------------------------------------------
-- Owner request (2026-12-18): "make the pond bigger and deeper for each upgrade". The map
-- digs every pond hole at its largest size (tools/studio/BuildGreybox v6: Water 70 x 16 x 70,
-- surface 1.5 studs under the ground) and PondVisualController shows the owner's tier inside
-- it: a square water body with the same surface, a stone shelf filling the rest of the hole.
-- Research: reports/Mutation stacking and roster expansion.md ("Deepen ponds on every slot").
-- The report kept water volume per slot about constant (46 -> 54 studs, 6.5 -> 12 deep); this
-- grows more because fish are getting bigger (Colossals x1.35) and the old pond was crowded:
-- volume per slot 4,600 at 3 slots, 5,600 at 5, 8,000 at 8, 6,500 at 12. No gameplay value:
-- slot count, income and prices are untouched.
PondConfig.Growth = {
	BaseFootprint = 46, -- studs (square) at FreeSlots: the v5 pond, so nobody's pond shrinks
	BaseDepth = 6.5, -- studs at FreeSlots (v5)
	FullFootprint = 70, -- studs at MaxGoldSlots: the whole dug hole (BuildGreybox WATER_SIZE)
	FullDepth = 13, -- studs at MaxGoldSlots: +1.3 a slot, double the v5 depth
	MaxDepth = 16, -- studs at MaxSlots (BuildGreybox WATER_DEPTH): Robux pond passes add
	-- depth only (+0.75 a slot), so a paid pond is never wider than a Gold one
	TweenSeconds = 1.2, -- growth animation (research: tycoon build-ins tween 1-1.5 s)
	SplashSound = "SplashBig", -- Config/Audio event played at the pond when it grows
	SplashScale = 2.2, -- Effects.Splash scale at the centre of the grown pond
	RippleCount = 8, -- ripples spaced round the new edge
	EffectDistance = 220, -- studs from the camera: growth splash / ripples / sound only nearer
}

-- Footprint (studs, square) and depth of a pond showing `maxSlots` slots. Unclaimed ponds
-- (maxSlots 0) and anything below FreeSlots show the base tier.
function PondConfig.GrowthTier(maxSlots: number): (number, number)
	local growth = PondConfig.Growth
	local slots = math.clamp(maxSlots, PondConfig.FreeSlots, PondConfig.MaxSlots)
	local goldSteps = PondConfig.MaxGoldSlots - PondConfig.FreeSlots
	local gold = math.min(slots - PondConfig.FreeSlots, goldSteps) / goldSteps
	local footprint = growth.BaseFootprint + (growth.FullFootprint - growth.BaseFootprint) * gold
	local depth = growth.BaseDepth + (growth.FullDepth - growth.BaseDepth) * gold
	local paidSteps = PondConfig.MaxSlots - PondConfig.MaxGoldSlots
	if slots > PondConfig.MaxGoldSlots and paidSteps > 0 then
		depth = growth.FullDepth + (growth.MaxDepth - growth.FullDepth) * (slots - PondConfig.MaxGoldSlots) / paidSteps
	end
	return footprint, depth
end

-- Pond swimming (presentation only) -------------------------------------------------
-- Owner report (2026-12-18): "sometimes the fish are stuck in the middle". Uniform random
-- targets in a box (the "random waypoint" model) pile density in the centre, and the old
-- length-based inset left big fish a fraction of a stud to move in. Research:
-- research_notes/Mutation stacking and roster expansion/pond_swimming_growth.md. No game
-- publishes its fish AI numbers, so these are starting values to tune in a playtest.
export type SwimHabit = "Bottom" | "Mid" | "Surface"
PondConfig.Swim = {
	-- Targets: this share lands on a ring at EdgeRing of the half-extent ("random border
	-- point", which moves density outward); the rest uniformly in the box.
	EdgeChance = 0.4,
	EdgeRing = { 0.7, 0.95 },
	-- A target must be at least this share of the box's mean width away, or the fish dithers.
	MinTravel = 0.35,
	Candidates = 4, -- targets drawn per segment; the one farthest from other fish wins
	-- Roam box per fish: never smaller than this share of the tier's half-extent (X / Z) ...
	MinRoamFraction = 0.35,
	-- ... or this many studs of vertical travel (or this share of the tier depth, if more).
	MinRoamDepth = 1.5,
	MinRoamDepthFraction = 0.3,
	BodyInset = 0.6, -- horizontal inset in fish lengths (half the body plus its turning sweep)
	EdgeMargin = 0.5, -- studs between a fish's body and a wall, the bed or the surface
	-- Displayed length cap in the pond (fraction of the tier footprint): a fish always has
	-- about 3 body lengths of room (aquarium guidance); Colossals may fill half the pond.
	-- The true size still shows in hand, on the catch card and in every menu.
	LengthCap = 1 / 3,
	ColossalLengthCap = 1 / 2,
	-- ... and the drawn height (measured from the built model, so an upright fish such as the
	-- Aura Farmer counts its real height) at most this share of the tier depth, which leaves
	-- every fish at least ~40% of the depth to rise and dive in.
	MaxHeightFraction = 0.55,
	-- Path shape. Handles: the Bezier handle as a share of the segment length (wider for the
	-- manta's banking glide). EaseMix: share of smoothstep in each segment's timing (1 = a
	-- full stop at every waypoint, 0 = constant speed); 0.5 keeps a gentle surge without the
	-- stop-start of the old full ease. TurnRate: how fast the body swings to its new heading
	-- (1/s, exponential), so a short handle at a wall never snaps the fish round.
	HandleScale = 0.35,
	MantaHandleScale = 0.48,
	EaseMix = 0.5,
	TurnRate = 5,
	-- Speed: small fish dart, giants cruise (studs/s = SpeedScale / sqrt(length), clamped),
	-- then a fixed +/- FishJitter per fish and a fresh +/- SegmentJitter per segment.
	SpeedScale = 7,
	SpeedMin = 1.6,
	SpeedMax = 6.5,
	FishJitter = 0.15,
	SegmentJitter = 0.25,
	-- Idle: after this share of arrivals a short hover and turn (drift studs, seconds) with a
	-- slow tail. 15-25% is the research's guess; pauses at edge-biased targets keep the
	-- density off the centre.
	IdleChance = 0.2,
	IdleDrift = { 0.4, 1.4 },
	IdleSeconds = { 0.7, 1.8 },
	IdleIntensity = 0.45,
	-- Preferred depth, as a range of the fish's own vertical roam (0 = bed, 1 = surface).
	DepthBands = {
		Bottom = { 0, 0.3 },
		Mid = { 0.2, 0.8 },
		Surface = { 0.65, 1 },
	} :: { [SwimHabit]: { number } },
	-- Habit by species id: the first rule whose word is in the lower-cased id wins, else Mid.
	-- Words, not ids, so a new "...Crab" or "...Eel" swims right without an entry here.
	HabitRules = {
		{ "crab", "Bottom" },
		{ "crayfish", "Bottom" },
		{ "shrimp", "Bottom" },
		{ "isopod", "Bottom" },
		{ "sculpin", "Bottom" },
		{ "loach", "Bottom" },
		{ "bullhead", "Bottom" },
		{ "catfish", "Bottom" },
		{ "sturgeon", "Bottom" },
		{ "angler", "Bottom" },
		{ "scorchsole", "Bottom" },
		{ "hydra", "Bottom" },
		{ "moray", "Bottom" },
		{ "goby", "Bottom" },
		{ "octopus", "Bottom" },
		{ "axolotl", "Bottom" },
		{ "salamander", "Bottom" },
		{ "newt", "Bottom" },
		{ "lungfish", "Bottom" },
		{ "coelacanth", "Bottom" },
		{ "darter", "Bottom" },
		{ "gulper", "Bottom" },
		{ "spookfish", "Bottom" },
		{ "turtle", "Bottom" },
		{ "terrapin", "Bottom" },
		{ "minnow", "Surface" },
		{ "shiner", "Surface" },
		{ "pumpkinseed", "Surface" },
		{ "betta", "Surface" },
		{ "glider", "Surface" },
		{ "jelly", "Surface" },
		{ "sprat", "Surface" },
		{ "arowana", "Surface" },
		{ "pupfish", "Surface" },
		{ "koi", "Surface" },
		{ "lotus", "Surface" },
	} :: { { string } },
}

-- The depth habit for a species id (Swim.HabitRules).
function PondConfig.SwimHabit(speciesId: string): SwimHabit
	local lower = string.lower(speciesId)
	for _, rule in PondConfig.Swim.HabitRules do
		if string.find(lower, rule[1], 1, true) then
			local habit: SwimHabit = if rule[2] == "Bottom"
				then "Bottom"
				elseif rule[2] == "Surface" then "Surface"
				else "Mid"
			return habit
		end
	end
	return "Mid"
end

-- Selling -------------------------------------------------------------------------

-- The Fish Appraiser pays this many seconds of a creature's un-aura'd income.
PondConfig.SellSeconds = 40

-- Offline earnings (retention refinement): on return, the pond pays a reduced
-- rate for the time away, capped so idling never beats playing.
PondConfig.Offline = {
	Enabled = true,
	MaxSeconds = 2 * 3600,
	Rate = 0.25,
	MinSeconds = 120,
	-- Offline pay waits for the Robux pass check (MonetizationService.OnEntitlementsChanged), so
	-- pass slots are counted; if the check has not answered after this many seconds it pays on the
	-- slots known then (2026-12-18 audit, P1-3: it used to pay at load, before the passes landed).
	EntitlementWaitSeconds = 15,
}

-- Passive income is paid every second but reported to GameEvents (and from there to
-- AnalyticsService) in batches: AnalyticsService allows 120 + 20 x CCU calls a minute
-- for the whole server, so one call per player per minute keeps the largest gold
-- source visible on the Economy dashboard without crowding out other events.
PondConfig.IncomeReportSeconds = 60

-- Social --------------------------------------------------------------------------

PondConfig.Blessing = {
	Cooldown = 600, -- one feed every 10 minutes
	LuckBonus = 0.15,
	Duration = 300,
	MaxDistance = 70, -- studs from the neighbour's pond water
}

-- Poaching is designed but disabled until it can be playtested. The safe design
-- from the GDD: a successful net never removes the victim's fish. The poacher is
-- paid SiphonSeconds of the target fish's income (minted, not taken), the victim
-- is notified, and a Pond Lock blocks it entirely.
PondConfig.Poaching = {
	Enabled = false,
	NetCost = 5_000,
	Cooldown = 900,
	SiphonSeconds = 30 * 60,
	LockCost = 2_000,
	LockDuration = 20 * 60,
}

-- Auras ---------------------------------------------------------------------------
-- Only Epic, Legendary and Mythic creatures carry an aura, and only while slotted.
-- Regeneration stacks per Axolotl; every other aura applies once per pond.

PondConfig.Auras = {
	Regeneration = {
		id = "Regeneration",
		name = "Regeneration",
		description = "+15% Gold/sec to adjacent pond slots.",
		adjacentIncomeBonus = 0.15,
	},
	StaticSurge = {
		id = "StaticSurge",
		name = "Static Surge",
		description = "Every 60s, shocks a random fish: 5% chance to make it Storm-Charged.",
		surgeInterval = 60,
		surgeChance = 0.05,
	},
	DragonsHoard = {
		id = "DragonsHoard",
		name = "Dragon's Hoard",
		description = "+25% Rod Luck and +10% Weight Boost while you fish.",
		luckBonus = 0.25,
		weightBonus = 0.10,
	},
	LureLight = {
		id = "LureLight",
		name = "Lure Light",
		description = "+12% chance to hook Rare+ creatures.",
		rarePlusBonus = 0.12,
	},
	TidalHarmony = {
		id = "TidalHarmony",
		name = "Tidal Harmony",
		description = "+8% total pond Gold/sec for every unique species slotted.",
		incomePerUniqueSpecies = 0.08,
	},
	CosmicTide = {
		id = "CosmicTide",
		name = "Cosmic Tide",
		description = "Every 5 minutes a Starfall doubles pond income for 30 seconds.",
		starfallInterval = 300,
		starfallDuration = 30,
		starfallMultiplier = 2,
	},
} :: { [string]: AuraDef }

-- Helpers -------------------------------------------------------------------------

function PondConfig.GetSlotCost(slot: number): number?
	return PondConfig.SlotCosts[slot]
end

function PondConfig.GetAuraOf(creature: CreatureInstance): AuraDef?
	local species = Creatures.ById[creature.speciesId]
	if species and species.aura then
		return PondConfig.Auras[species.aura]
	end
	return nil
end

function PondConfig.SellValue(creature: CreatureInstance): number
	return math.max(1, math.floor(Creatures.BaseIncome(creature) * PondConfig.SellSeconds))
end

-- Auras present in a pond, keyed by aura id -> number of carriers.
function PondConfig.GetActiveAuras(pond: { [number]: CreatureInstance }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, creature in pond do
		local aura = PondConfig.GetAuraOf(creature)
		if aura then
			counts[aura.id] = (counts[aura.id] or 0) + 1
		end
	end
	return counts
end

-- GoldPerSec = BaseGold * (Weight/BaseWeight)^1.5 * MutationMultiplier * AuraBonus
-- where AuraBonus = (1 + adjacent Regeneration bonuses) * pond-wide multiplier.
function PondConfig.ComputeIncome(pond: { [number]: CreatureInstance }, modifiers: IncomeModifiers?): IncomeBreakdown
	local adjacency: { [number]: number } = {}
	local species: { [string]: boolean } = {}
	local uniqueSpecies = 0
	local activeAuras: { [string]: boolean } = {}

	for slot, creature in pond do
		if not species[creature.speciesId] then
			species[creature.speciesId] = true
			uniqueSpecies += 1
		end

		local aura = PondConfig.GetAuraOf(creature)
		if aura then
			activeAuras[aura.id] = true
			if aura.adjacentIncomeBonus then
				adjacency[slot - 1] = (adjacency[slot - 1] or 0) + aura.adjacentIncomeBonus
				adjacency[slot + 1] = (adjacency[slot + 1] or 0) + aura.adjacentIncomeBonus
			end
		end
	end

	local pondMultiplier = 1
	if activeAuras.TidalHarmony then
		pondMultiplier *= 1 + (PondConfig.Auras.TidalHarmony.incomePerUniqueSpecies :: number) * uniqueSpecies
	end
	if modifiers and modifiers.starfall then
		pondMultiplier *= PondConfig.Auras.CosmicTide.starfallMultiplier :: number
	end

	local prestigeMultiplier = if modifiers and modifiers.incomeMultiplier then modifiers.incomeMultiplier else 1
	local perSlot: { [number]: number } = {}
	local total = 0
	for slot, creature in pond do
		local income = Creatures.BaseIncome(creature)
			* (1 + (adjacency[slot] or 0))
			* pondMultiplier
			* prestigeMultiplier
		perSlot[slot] = income
		total += income
	end

	return {
		perSlot = perSlot,
		total = total,
		pondMultiplier = pondMultiplier,
		uniqueSpecies = uniqueSpecies,
		activeAuras = activeAuras,
	}
end

-- Fishing bonuses the pond grants its owner (Dragon's Hoard, Lure Light).
function PondConfig.GetFishingModifiers(pond: { [number]: CreatureInstance }): FishingModifiers
	local auras = PondConfig.GetActiveAuras(pond)
	local modifiers: FishingModifiers = { luckBonus = 0, weightBonus = 0, rarePlusBonus = 0 }
	if auras.DragonsHoard then
		modifiers.luckBonus += PondConfig.Auras.DragonsHoard.luckBonus :: number
		modifiers.weightBonus += PondConfig.Auras.DragonsHoard.weightBonus :: number
	end
	if auras.LureLight then
		modifiers.rarePlusBonus += PondConfig.Auras.LureLight.rarePlusBonus :: number
	end
	return modifiers
end

return PondConfig
