--!strict
-- Movement personalities for the reel minigame (improvement plan 2.2).
--
-- Each species reels in with a recognisable "personality" so the minigame has a
-- mental model to learn (Lost Garden, "Loops and arcs": a loop stays fun while the
-- player keeps updating their model of it). A personality only changes HOW the fish
-- marker moves. Difficulty still scales mainly by rarity:
--   * a profile is a set of modifiers on the rarity's ReelDifficulty, scaled by a
--     per-rarity Strength (Commons get 40% of the personality, Legendary+ all of it);
--   * it never touches zoneSize, gainRate, drainRate or startProgress, so the catch
--     zone, the bar fill and Rarities.MinReelTime (the anti-cheat floor) stay purely
--     rarity + rod driven;
--   * fish speed may move at most `MaxSpeedDeviation` from the rarity's base
--     (checked by tools/sim/economy.luau).
--
-- The server resolves the profile into concrete numbers (Build) and sends them in
-- the Bite payload; the client only animates them (ReelController).

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)

type Rarity = Types.Rarity

export type ReelProfile = {
	id: string,
	name: string, -- shown on the reel meter, e.g. "DARTER"
	blurb: string, -- one-line tell for players (handbook / tooltips)
	speedScale: number, -- x the rarity's fishSpeed (at full strength)
	retargetScale: number, -- x retargetMin / retargetMax (bigger = longer glides)
	dashBonus: number, -- added to dashChance (clamped to 0..MaxDashChance)
	thrashScale: number, -- x the rarity's thrash jitter
	thrashAdd: number, -- bar fraction of jitter added on top (lets Commons thrash a little)
	pauseChance: number, -- chance a retarget is a hold-still pause instead of a move
	pauseMin: number, -- seconds a pause lasts
	pauseMax: number,
	edgeBias: number, -- chance a new target lands in the outer EdgeBand of the bar ("dives")
	zigzag: number, -- chance a new target is on the opposite half of the bar
	swayAmp: number, -- bar fraction of a slow sine sway layered on the movement
	swayFreq: number, -- sway cycles per second
}

-- What the client needs beyond ReelDifficulty to animate the marker. Every field is
-- already scaled by rarity strength.
export type ReelMotion = {
	profile: string,
	name: string,
	pauseChance: number,
	pauseMin: number,
	pauseMax: number,
	edgeBias: number,
	edgeBand: number,
	zigzag: number,
	swayAmp: number,
	swayFreq: number,
}

local ReelProfiles = {}

-- Bar fraction of each end that counts as "the edge" for a diving fish. The marker's
-- own target range is 0.04-0.96, so an edge target is 0.04-0.18 or 0.82-0.96: always
-- coverable by the catch zone, which may sit flush against either end.
ReelProfiles.EdgeBand = 0.14
-- Fish speed after a personality never leaves base x (1 +/- this). Keeps rarity the
-- main difficulty axis (plan 2.2); asserted in tools/sim/economy.luau.
ReelProfiles.MaxSpeedDeviation = 0.2
ReelProfiles.MaxDashChance = 0.6 -- Mythic base is 0.5; a darting Mythic tops out here
ReelProfiles.Default = "Steady"

-- How much of a personality each rarity shows. Commons stay gentle (a new player's
-- first reels are Commons, and Rarities.BeginnerAssist is tuned on the base numbers);
-- the full personality is a high-tier challenge.
local STRENGTH: { [Rarity]: number } = {
	Common = 0.4,
	Uncommon = 0.6,
	Rare = 0.8,
	Epic = 0.9,
	Legendary = 1.0,
	Mythic = 1.0,
	Secret = 1.0, -- the tier's own reel (Rarities) is already harder; the personality stays full
}

-- Neutral values: a profile lists only what makes it different.
local NEUTRAL: { [string]: number } = {
	speedScale = 1,
	retargetScale = 1,
	dashBonus = 0,
	thrashScale = 1,
	thrashAdd = 0,
	pauseChance = 0,
	pauseMin = 0,
	pauseMax = 0,
	edgeBias = 0,
	zigzag = 0,
	swayAmp = 0,
	swayFreq = 0,
}

local function with(id: string, name: string, blurb: string, overrides: { [string]: number }): ReelProfile
	local def = table.clone(NEUTRAL) :: { [string]: any }
	for key, value in overrides do
		assert(NEUTRAL[key] ~= nil, `ReelProfiles: unknown field "{key}" on {id}`)
		def[key] = value
	end
	def.id = id
	def.name = name
	def.blurb = blurb
	return def :: any
end

ReelProfiles.Defs = {
	-- The pre-2.2 behaviour: random wandering at the rarity's pace.
	Steady = with("Steady", "STEADY", "Swims a steady line.", {}),
	-- Quick bursts with stops in between: chase the burst, rest on the stop.
	Darter = with("Darter", "DARTER", "Darts, stops, darts again.", {
		speedScale = 1.15,
		retargetScale = 0.7,
		dashBonus = 0.1,
		pauseChance = 0.35,
		pauseMin = 0.25,
		pauseMax = 0.5,
	}),
	-- Slow, long glides with a lazy sway: easy to follow, hard to stay centred on.
	Drifter = with("Drifter", "DRIFTER", "Glides and sways.", {
		speedScale = 0.82,
		retargetScale = 1.35,
		dashBonus = -0.1,
		swayAmp = 0.06,
		swayFreq = 0.35,
	}),
	-- Swaps sides of the bar: hold, release, hold, release.
	Zigzag = with("Zigzag", "ZIGZAG", "Cuts from side to side.", {
		retargetScale = 0.85,
		zigzag = 0.85,
	}),
	-- Sits still, then bolts: patience, then a fast correction.
	Lurker = with("Lurker", "LURKER", "Waits... then bolts.", {
		pauseChance = 0.5,
		pauseMin = 0.6,
		pauseMax = 1.2,
		dashBonus = 0.2,
	}),
	-- Heads for the ends of the bar and holds there.
	Diver = with("Diver", "DIVER", "Dives for the edges.", {
		speedScale = 1.1,
		retargetScale = 1.15,
		edgeBias = 0.55,
	}),
	-- Shakes hard on the line: keep the zone wide of it.
	Thrasher = with("Thrasher", "THRASHER", "Thrashes on the line.", {
		thrashScale = 1.6,
		thrashAdd = 0.01,
		speedScale = 0.95,
	}),
	-- Builds pressure, then erupts to an edge: hold still, then chase a long dash.
	-- A Lurker's patience with a Diver's destination, for the Ember Grotto (plan 3.2).
	Geyser = with("Geyser", "GEYSER", "Simmers... then erupts to the edge.", {
		speedScale = 1.05,
		pauseChance = 0.4,
		pauseMin = 0.5,
		pauseMax = 1.0,
		dashBonus = 0.15,
		edgeBias = 0.45,
	}),
} :: { [string]: ReelProfile }

-- Species id -> profile id. A species missing here reels as Default (Steady).
-- Picked to match each creature's look (see Creatures.luau descriptions).
ReelProfiles.BySpecies = {
	RiverMinnow = "Darter", -- tiny and skittish
	SpottedKoi = "Drifter", -- ornamental glide
	AlligatorGar = "Lurker", -- ambush predator
	CrystalAxolotl = "Drifter", -- floaty
	ThunderheadCatfish = "Thrasher", -- storm-charged whiskers
	JadeRiverDragon = "Zigzag", -- serpentine S-curves
	Clownfish = "Zigzag", -- nervous little zigs
	Pufferfish = "Lurker", -- puffs up and stalls
	GoblinShark = "Darter", -- jaw strike
	AbyssalAngler = "Diver", -- deep-sea dweller
	PhantomMantaRay = "Drifter", -- wide wing glides
	CelestialLeviathan = "Diver", -- sounds into the deep
	-- Plan 3.2 species: each reels differently from its tier sibling.
	ReedLoach = "Diver", -- hugs the bottom
	SunburstPerch = "Darter", -- quick panfish flicks
	BrambleSturgeon = "Thrasher", -- armoured heavyweight rolls on the line
	GlowmossTurtle = "Lurker", -- tucks into its shell, then bolts
	AuricArowana = "Darter", -- leaping surface hunter
	LotusElder = "Drifter", -- ancient and unhurried
	-- Roster expansion, Freshwater (2026-12-18): with five species a tier, each tier spreads
	-- its personalities so no two new tier-mates reel alike where the look allows it.
	PebbleDarter = "Lurker", -- perches on its fins, then zips off
	SilverstreakShiner = "Zigzag", -- flashing side to side
	WhiskeredBullhead = "Thrasher", -- squat and grumpy on the line
	LilypadPumpkinseed = "Zigzag", -- panfish wobble
	FreckledBrookTrout = "Diver", -- dives for cover
	CopperbackCrayfish = "Lurker", -- backs into its burrow, then tail-flicks away
	TigerstripeMuskie = "Darter", -- ambush strikes
	SpoonbillPaddlefish = "Drifter", -- slow filter-feeding sweeps
	GhostglassKnifefish = "Zigzag", -- swims forwards and backwards
	MoonpetalBetta = "Thrasher", -- a fighting fish
	WisplightEel = "Zigzag", -- serpentine S-curves
	MossdrakeNewt = "Diver", -- scrambles for the bottom
	DragongateCarp = "Diver", -- leaps for the edge of the falls
	ElderbarkPike = "Lurker", -- an old ambush predator
	RainveinLungfish = "Drifter", -- slow and heavy until it is not
	MistmaneWaterhorse = "Diver", -- drags riders into the deep
	ThousandYearSalamander = "Lurker", -- a thousand years of patience
	AuraFarmer = "Drifter", -- unbothered sway
	CoralShrimp = "Darter", -- tail-flick escapes
	PlumedLionfish = "Drifter", -- slow hover behind its fans
	IronheadHammerhead = "Zigzag", -- sweeps its head side to side
	AuroraJelly = "Drifter", -- pulsing drift
	StormsailMarlin = "Darter", -- fastest thing in the Abyss
	MaelstromKraken = "Thrasher", -- every arm pulls a different way
	SulfurSprat = "Darter", -- tiny and skittish, like the minnow
	SteamshellTerrapin = "Lurker", -- pulls into its shell, then kicks off
	GeyserEel = "Geyser", -- rides the smoker plumes
	OpalPupfish = "Zigzag", -- territorial pupfish dart side to side
	CinderSturgeon = "Thrasher", -- armoured bulk shaking on the line
	SunforgeCoelacanth = "Geyser", -- molten core, slow build then a surge
	-- Roster expansion, Saltwater (2026-12-18): each reels differently from most of its tier-mates.
	TidepoolSculpin = "Lurker", -- sits on its fans, then bolts
	CandystripeGoby = "Darter", -- perch-hop-perch
	BottlecapHermitCrab = "Zigzag", -- scuttles sideways
	FlamboyantCuttlefish = "Zigzag", -- jets back and forth
	SpeckledMoray = "Lurker", -- ambush from the crevice
	LonghornCowfish = "Drifter", -- a hovering box
	LanterneyeSpookfish = "Drifter", -- hangs still, looking up
	PelicanGulper = "Diver", -- sounds for the trench
	TrenchIsopod = "Thrasher", -- rolls and kicks
	LanternwingGlider = "Darter", -- skips over the swell
	CoralcrownOctopus = "Lurker", -- hides in its coral, then jets
	MirageLeafdragon = "Drifter", -- drifts like kelp
	MonsoonSawshark = "Thrasher", -- slashes its saw
	PearlkingAmmonite = "Diver", -- sinks into the dark under its shell
	LighthouseOarfish = "Drifter", -- slow ribbon undulation
	Aspidochelone = "Drifter", -- an island does not hurry
	BenthicHydra = "Thrasher", -- three heads pull three ways
	JugglingSnapper = "Zigzag", -- side to side, like the pearls
	SideEyeScorchsole = "Lurker", -- unbothered on the basalt, then gone
} :: { [string]: string }

function ReelProfiles.Get(profileId: string): ReelProfile
	return ReelProfiles.Defs[profileId] or ReelProfiles.Defs[ReelProfiles.Default]
end

function ReelProfiles.ForSpecies(speciesId: string): ReelProfile
	return ReelProfiles.Get(ReelProfiles.BySpecies[speciesId] or ReelProfiles.Default)
end

-- Share of a personality a rarity shows (0..1).
function ReelProfiles.Strength(rarity: Rarity): number
	return STRENGTH[rarity] or 1
end

local function towards(neutral: number, value: number, k: number): number
	return neutral + (value - neutral) * k
end

-- Applies a species' personality to its rarity's (already rod/beginner adjusted)
-- reel.
-- Returns a new ReelDifficulty and the motion block for the Bite payload.
-- gainRate, drainRate, startProgress and zoneSize are copied unchanged.
function ReelProfiles.Build(
	speciesId: string,
	rarity: Rarity,
	reel: Rarities.ReelDifficulty
): (Rarities.ReelDifficulty, ReelMotion)
	local def = ReelProfiles.ForSpecies(speciesId)
	local k = ReelProfiles.Strength(rarity)
	local dev = ReelProfiles.MaxSpeedDeviation

	local out = table.clone(reel)
	out.fishSpeed = reel.fishSpeed * math.clamp(towards(1, def.speedScale, k), 1 - dev, 1 + dev)
	local retarget = towards(1, def.retargetScale, k)
	out.retargetMin = reel.retargetMin * retarget
	out.retargetMax = reel.retargetMax * retarget
	out.dashChance = math.clamp(reel.dashChance + def.dashBonus * k, 0, ReelProfiles.MaxDashChance)
	out.thrash = reel.thrash * towards(1, def.thrashScale, k) + def.thrashAdd * k

	local motion: ReelMotion = {
		profile = def.id,
		name = def.name,
		pauseChance = def.pauseChance * k,
		pauseMin = def.pauseMin,
		pauseMax = math.max(def.pauseMin, def.pauseMax),
		edgeBias = def.edgeBias * k,
		edgeBand = ReelProfiles.EdgeBand,
		zigzag = def.zigzag * k,
		swayAmp = def.swayAmp * k,
		swayFreq = def.swayFreq,
	}
	return out, motion
end

return ReelProfiles
