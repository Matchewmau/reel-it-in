--!strict
-- Creature roster, rarity rolls, and the weight / scale / income formulas
-- (GDD §4).

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)
local Mutations = require(script.Parent.Mutations)
local Weighted = require(script.Parent.Parent.Util.Weighted)
local Seasons = require(script.Parent.Seasons)

type Rarity = Types.Rarity
type Biome = Types.Biome
type CreatureInstance = Types.CreatureInstance

export type Palette = {
	primary: Color3,
	secondary: Color3,
	accent: Color3,
}

export type Species = {
	id: string, -- also the model name under ReplicatedStorage/Assets/Creatures/<Biome>/
	name: string,
	rarity: Rarity,
	biome: Biome,
	baseWeight: number, -- kg at 1.0x
	baseGold: number, -- gold/sec at 1.0x weight, no mutation, no aura
	length: number, -- model length in studs at 1.0x (placeholder rigs + swim margins)
	aura: string?, -- key into PondConfig.Auras (Epic+ only)
	description: string,
	palette: Palette,
}

export type RarityRollContext = {
	luck: number, -- total luck multiplier (rod x buffs x bait)
	rarityMultipliers: { [Rarity]: number }?, -- bait odds multipliers
	rarePlusBonus: number?, -- additive bonus applied to Rare+ weights (Lure Light, storms)
	minRarity: Rarity?, -- bait floor: tiers below it get weight 0 (Phoenix Ember, Starlight Roe)
	floorTilt: number?, -- bait floor: luck exponent for the tiers above the floor tier
}

local Creatures = {}

-- Rarity floor (chase baits). Epic, Legendary and Mythic all scale by luck^1 and all take the
-- Rare+ bonus, so after zeroing the tiers below a floor that factor divides out of the
-- renormalised odds and every rod, weather and Index would see the same split (Epic floor
-- 71.43 / 24.29 / 4.29, Legendary floor 85 / 15; reports/Epic and Legend bait design.md). The tilt
-- puts luck back: every tier above the floor tier is multiplied by clamp(luck ^ floorTilt, 1, TiltCap),
-- so a better rod shifts weight toward the top tiers, but never by more than x2 between adjacent
-- tiers whatever the event, Index and friend stack (the cap is reached at luck 4 for a 0.5 tilt).
Creatures.Floor = {
	TiltCap = 2,
}

-- Species pick within a rolled tier (2026-12-18; was a uniform pick). The tier odds are
-- untouched: after the rarity roll, each in-season species the player has not caught yet
-- counts UndiscoveredWeight times as much as one already in their Index. The roster
-- expansion put 5 species in each tier (4 Mythics) where there were 2, so a uniform pick
-- needs ~n * H(n) tier catches to see them all (Mythic 8.3 where it was 3.0), and the
-- Bestiary median went from 8.6 h (24 species) to 16.8 h (58; `longhorizon.luau --hours 40`).
-- x3 is the weight at which the last Mythic a player is missing (1 uncaught of 4) has the
-- same share of its tier, 3 / (3 + 3) = 1/2, that each Mythic had in the old two-species tier;
-- expected Mythic catches to finish a water fall from 8.3 to n + (n * H(n) - n) / 3 = 5.4, and
-- the Bestiary median to 13.1 h (x5: ~11 h; the floor is n catches, 4 for Mythic, however large
-- the weight). Every caught species still turns up for its Mutation Index cells. The pick is
-- disclosed per species in the catch odds sheet (GetCatchOddsReport -> UI/CatchOdds).
Creatures.Discovery = {
	UndiscoveredWeight = 3,
}

-- F5 Secret bad-luck protection, "the Secret Compass" (retention build plan; Config/Expeditions).
-- Once a water's Expedition is finished, every validated cast there counts; the cast that would be
-- cast number CastsPerWater since the last landed Secret is a guaranteed Secret bite (a lost one
-- keeps the counter, so the next cast is guaranteed again). The plan proposed 2,000 at an assumed
-- 120-150 casts/h in one water. The guided sim (tools/sim/model.luau: a cast every 22 s, split
-- over the two starting waters) casts ~82 times an hour in each, so 2,000 would be ~24 h of play
-- after the chain; 1,000 is ~12 h split, ~6 h focused on one water. Evidence, 30 h runs
-- (`longhorizon.luau --hours 30 --runs 60`): see research_notes/Build/groupC_long_loops.md and
-- CLAUDE.md "Secret pity". The median stays luck-driven; the pity cuts the tail.
Creatures.SecretPity = {
	CastsPerWater = 1000, -- plan: 2000 (sized for 120-150 casts/h in one water)
	RequiresExpedition = true, -- the Compass is the Expedition's final reward
}

-- Weight roll tunables (GDD: 0.5x-4.0x, 0.5% Colossal 5.0x-8.0x).
Creatures.Weight = {
	MinRatio = 0.75, -- GDD: 0.5
	MaxRatio = 6.0, -- GDD: 4.0
	ColossalChance = 0.015, -- GDD: 0.005 (1.5% so players regularly hit Colossal)
	ColossalMinRatio = 7.0, -- GDD: 5.0
	ColossalMaxRatio = 12.0, -- GDD: 8.0
	-- Design refinement: rolls are skewed toward the low end (ratio = min + range * u^Skew)
	-- so big rolls stay exciting. A rod's Weight stat divides the exponent,
	-- which shifts the whole curve upward without ever exceeding MaxRatio.
	SkewExponent = 1.9, -- was 2.5
	ScaleExponent = 0.65, -- ModelScale = ratio ^ 0.65
	-- Colossal size jump (2026-12-18; was none: a Colossal used the plain ratio ^ 0.65). A Colossal
	-- draws x1.35 bigger, so 7x reads at 4.78 (was 3.54) and 12x at 6.79 (was 5.03), 2.9-4.1x the
	-- median fish (reports/Mutation stacking and roster expansion.md, "Colossals need a size
	-- jump": no exponent over the whole curve does it; the genre's answer is a named jump).
	-- Visual only: income uses IncomeExponent, so no sim moves.
	ColossalScaleBoost = 1.35,
	IncomeExponent = 1.5, -- GoldPerSec scales with ratio ^ 1.5
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local SPECIES: { Species } = {
	-- Freshwater (River & Waterfall) ------------------------------------------------
	{
		id = "RiverMinnow",
		name = "River Minnow",
		rarity = "Common",
		biome = "Freshwater",
		baseWeight = 0.2,
		baseGold = 2,
		length = 1.6,
		description = "Small, fast-swimming starter fish.",
		palette = { primary = rgb(160, 178, 190), secondary = rgb(226, 232, 236), accent = rgb(90, 120, 140) },
	},
	{
		id = "SpottedKoi",
		name = "Spotted Koi",
		rarity = "Uncommon",
		biome = "Freshwater",
		baseWeight = 3,
		baseGold = 10,
		length = 2.6,
		description = "Vibrant orange and white voxel scales.",
		palette = { primary = rgb(255, 132, 38), secondary = rgb(250, 246, 240), accent = rgb(30, 30, 34) },
	},
	{
		id = "AlligatorGar",
		name = "Alligator Gar",
		rarity = "Rare",
		biome = "Freshwater",
		baseWeight = 30,
		baseGold = 36,
		length = 5.2,
		description = "Long armored snout and a heavy weight roll.",
		palette = { primary = rgb(92, 110, 72), secondary = rgb(196, 190, 150), accent = rgb(52, 62, 44) },
	},
	{
		id = "CrystalAxolotl",
		name = "Crystal Axolotl",
		rarity = "Epic",
		biome = "Freshwater",
		baseWeight = 1.5,
		baseGold = 140,
		length = 2.8,
		aura = "Regeneration",
		description = "A translucent pink healer that energises its neighbours.",
		palette = { primary = rgb(255, 170, 210), secondary = rgb(255, 224, 240), accent = rgb(120, 230, 255) },
	},
	{
		id = "ThunderheadCatfish",
		name = "Thunderhead Catfish",
		rarity = "Legendary",
		biome = "Freshwater",
		baseWeight = 45,
		baseGold = 600,
		length = 6.0,
		aura = "StaticSurge",
		description = "Storm-grey bruiser whose whiskers arc with static.",
		palette = { primary = rgb(70, 78, 96), secondary = rgb(150, 160, 180), accent = rgb(255, 240, 110) },
	},
	{
		id = "JadeRiverDragon",
		name = "Jade River Dragon",
		rarity = "Mythic",
		biome = "Freshwater",
		baseWeight = 180,
		baseGold = 3000,
		length = 8.0,
		aura = "DragonsHoard",
		description = "Serpentine guardian of the waterfall. Luck follows its owner.",
		palette = { primary = rgb(40, 170, 120), secondary = rgb(190, 240, 200), accent = rgb(255, 208, 70) },
	},

	-- Second species per Freshwater tier (plan 3.2). Each differs from its tier sibling
	-- in silhouette and in what it pays: income (baseGold), bragging weight (baseWeight)
	-- or its aura, so catching both is a real collection goal rather than a reskin.
	-- A rarity roll picks uniformly between the in-season species of its tier.
	{
		id = "ReedLoach",
		name = "Reed Loach",
		rarity = "Common",
		biome = "Freshwater",
		baseWeight = 0.15,
		baseGold = 3, -- Minnow 2
		length = 1.9,
		description = "Whiskered bottom-wriggler that hides in the reeds.",
		palette = { primary = rgb(132, 112, 70), secondary = rgb(214, 196, 150), accent = rgb(70, 58, 36) },
	},
	{
		id = "SunburstPerch",
		name = "Sunburst Perch",
		rarity = "Uncommon",
		biome = "Freshwater",
		baseWeight = 1.2,
		baseGold = 14, -- Koi 10
		length = 2.2,
		description = "Tall golden disc with a crest of fiery spines.",
		palette = { primary = rgb(240, 196, 60), secondary = rgb(255, 236, 170), accent = rgb(222, 84, 40) },
	},
	{
		-- Seasonal: in the water every other week (Config/Seasons.luau).
		id = "BrambleSturgeon",
		name = "Bramble Sturgeon",
		rarity = "Rare",
		biome = "Freshwater",
		baseWeight = 90, -- Gar 30: the heavyweight of the tier (Heaviest board flex)
		baseGold = 30, -- Gar 36: pays a little less, weighs three times as much
		length = 6.2,
		description = "Ancient armoured giant. Runs upriver to spawn every other week.",
		palette = { primary = rgb(96, 90, 80), secondary = rgb(214, 204, 180), accent = rgb(236, 226, 196) },
	},
	{
		id = "GlowmossTurtle",
		name = "Glowmoss Turtle",
		rarity = "Epic",
		biome = "Freshwater",
		baseWeight = 25,
		baseGold = 120, -- Axolotl 140; carries Lure Light where the Axolotl has Regeneration
		length = 3.4,
		aura = "LureLight",
		description = "Its mossy shell sprouts glowing mushrooms that draw rare fish close.",
		palette = { primary = rgb(88, 120, 72), secondary = rgb(206, 196, 140), accent = rgb(150, 255, 170) },
	},
	{
		id = "AuricArowana",
		name = "Auric Arowana",
		rarity = "Legendary",
		biome = "Freshwater",
		baseWeight = 14,
		baseGold = 900, -- Catfish 600: the earner of the Freshwater Legendaries
		length = 6.4,
		aura = "TidalHarmony",
		description = "Gold-plated leaper with an upturned jaw. Thrives in a varied pond.",
		palette = { primary = rgb(232, 180, 60), secondary = rgb(255, 232, 150), accent = rgb(200, 60, 40) },
	},
	{
		id = "LotusElder",
		name = "Lotus Elder",
		rarity = "Mythic",
		biome = "Freshwater",
		baseWeight = 320,
		baseGold = 2600, -- Dragon 3000; its Cosmic Tide starfall doubles the whole pond
		length = 8.5,
		aura = "CosmicTide",
		description = "A giant river salamander older than the falls, with a lotus garden on its brow.",
		palette = { primary = rgb(84, 92, 104), secondary = rgb(150, 150, 140), accent = rgb(255, 150, 210) },
	},

	-- Roster expansion, Freshwater (2026-12-18; reports/Mutation stacking and roster
	-- expansion.md, section "Thirty-six species"). Three more species per tier (two more
	-- Mythics) and one Secret, conflict-checked against Fisch and Fish It in
	-- research_notes/.../roster_secret_meme.md (the report's rename Ghostglass Catfish ->
	-- Ghostglass Knifefish is taken, since Thunderhead Catfish exists). Each differs from its
	-- tier-mates in silhouette (the Index shows uncaught fish as solid silhouettes) and in what
	-- it pays: income (baseGold), bragging weight (baseWeight) or aura. baseGold stays inside
	-- the rarity band and keeps each tier's Freshwater mean within ~5% of the original pair
	-- (Common 2.5 -> 2.6, Uncommon 12 -> 12, Rare 33 -> 34, Epic 130 -> 130, Legendary
	-- 750 -> 744, Mythic 2800 -> 2850), so a tier roll pays the same on average. The pond keeps
	-- the best fish, though, so what it pays is the top of each tier plus Tidal Harmony's variety
	-- (more species = more unique slots), not the mean: see the Saltwater note below and the
	-- Rods.luau GACHA_WEIGHTS note for what that did to pacing (tools/sim/longhorizon.luau).
	{
		id = "PebbleDarter",
		name = "Pebble Darter",
		rarity = "Common",
		biome = "Freshwater",
		baseWeight = 0.05, -- the lightest fish in the Basin
		baseGold = 2,
		length = 1.3,
		description = "Perches on its fins between the pebbles, then zips off when you look away.",
		palette = { primary = rgb(206, 178, 128), secondary = rgb(242, 228, 198), accent = rgb(64, 112, 196) },
	},
	{
		id = "SilverstreakShiner",
		name = "Silverstreak Shiner",
		rarity = "Common",
		biome = "Freshwater",
		baseWeight = 0.1,
		baseGold = 3,
		length = 1.8,
		description = "A mirror stripe down each flank flashes in the sun as it cuts side to side.",
		palette = { primary = rgb(196, 204, 196), secondary = rgb(244, 246, 240), accent = rgb(96, 120, 84) },
	},
	{
		id = "WhiskeredBullhead",
		name = "Whiskered Bullhead",
		rarity = "Common",
		biome = "Freshwater",
		baseWeight = 0.6, -- heaviest Common: a squat little bruiser
		baseGold = 3,
		length = 1.8,
		description = "Squat, muddy and grumpy. Feels its way along the bottom with eight long whiskers.",
		palette = { primary = rgb(110, 88, 60), secondary = rgb(206, 186, 140), accent = rgb(52, 40, 30) },
	},
	{
		id = "LilypadPumpkinseed",
		name = "Lilypad Pumpkinseed",
		rarity = "Uncommon",
		biome = "Freshwater",
		baseWeight = 0.6,
		baseGold = 13, -- the earner of the new Uncommons
		length = 2.0,
		description = "A round little sunfish that never leaves home without its lily pad hat.",
		palette = { primary = rgb(96, 150, 80), secondary = rgb(240, 140, 50), accent = rgb(40, 62, 40) },
	},
	{
		id = "FreckledBrookTrout",
		name = "Freckled Brook Trout",
		rarity = "Uncommon",
		biome = "Freshwater",
		baseWeight = 1.8,
		baseGold = 11,
		length = 2.6,
		description = "Red-and-blue freckles, white-tipped fins and a habit of diving for cover.",
		palette = { primary = rgb(92, 112, 70), secondary = rgb(236, 140, 80), accent = rgb(60, 74, 46) },
	},
	{
		id = "CopperbackCrayfish",
		name = "Copperback Crayfish",
		rarity = "Uncommon",
		biome = "Freshwater",
		baseWeight = 0.3,
		baseGold = 12,
		length = 2.0,
		description = "Claws up, tail tucked. Backs into its burrow and dares you to follow.",
		palette = { primary = rgb(196, 104, 52), secondary = rgb(236, 190, 140), accent = rgb(110, 56, 30) },
	},
	{
		id = "TigerstripeMuskie",
		name = "Tigerstripe Muskie",
		rarity = "Rare",
		biome = "Freshwater",
		baseWeight = 18,
		baseGold = 38, -- the earner of the Freshwater Rares
		length = 5.6,
		description = "The fish of ten thousand casts. A striped torpedo with a duckbill full of teeth.",
		palette = { primary = rgb(150, 160, 110), secondary = rgb(230, 228, 200), accent = rgb(60, 70, 44) },
	},
	{
		id = "SpoonbillPaddlefish",
		name = "Spoonbill Paddlefish",
		rarity = "Rare",
		biome = "Freshwater",
		baseWeight = 45,
		baseGold = 32,
		length = 5.8,
		description = "Sweeps the river with a snout as long as its body. Older than the dinosaurs, and calm about it.",
		palette = { primary = rgb(100, 118, 140), secondary = rgb(210, 218, 226), accent = rgb(60, 72, 90) },
	},
	{
		id = "GhostglassKnifefish",
		name = "Ghostglass Knifefish",
		rarity = "Rare",
		biome = "Freshwater",
		baseWeight = 0.4, -- feather-light for a Rare: you catch it for the look
		baseGold = 34,
		length = 3.4,
		description = "So clear you can count its bones. Swims backwards as easily as forwards.",
		palette = { primary = rgb(220, 232, 238), secondary = rgb(200, 214, 224), accent = rgb(150, 240, 255) },
	},
	{
		id = "MoonpetalBetta",
		name = "Moonpetal Betta",
		rarity = "Epic",
		biome = "Freshwater",
		baseWeight = 0.3,
		baseGold = 135,
		length = 2.6,
		aura = "Regeneration",
		description = "Trails pearl petals like a gown. Fights like a champion, then soothes its neighbours.",
		palette = { primary = rgb(200, 170, 230), secondary = rgb(245, 235, 255), accent = rgb(150, 110, 210) },
	},
	{
		id = "WisplightEel",
		name = "Wisplight Eel",
		rarity = "Epic",
		biome = "Freshwater",
		baseWeight = 4,
		baseGold = 125,
		length = 5.0,
		aura = "LureLight",
		description = "Carries a ghost-light on the tip of its tail. Rare fish follow it in the dark.",
		palette = { primary = rgb(40, 50, 90), secondary = rgb(120, 140, 200), accent = rgb(170, 255, 220) },
	},
	{
		id = "MossdrakeNewt",
		name = "Mossdrake Newt",
		rarity = "Epic",
		biome = "Freshwater",
		baseWeight = 2.2,
		baseGold = 130,
		length = 3.4,
		aura = "Regeneration",
		description = "A newt that thinks it is a dragon, crested in living moss. Everything near it grows back.",
		palette = { primary = rgb(90, 130, 70), secondary = rgb(240, 150, 60), accent = rgb(255, 200, 90) },
	},
	{
		id = "DragongateCarp",
		name = "Dragongate Carp",
		rarity = "Legendary",
		biome = "Freshwater",
		baseWeight = 60,
		baseGold = 820,
		length = 6.4,
		aura = "TidalHarmony",
		description = "A golden carp training to leap the falls and become a dragon. It already has the whiskers.",
		palette = { primary = rgb(236, 176, 52), secondary = rgb(255, 226, 140), accent = rgb(210, 64, 40) },
	},
	{
		id = "ElderbarkPike",
		name = "Elderbark Pike",
		rarity = "Legendary",
		biome = "Freshwater",
		baseWeight = 35,
		baseGold = 680,
		length = 6.8,
		aura = "LureLight",
		description = "So old a tree took root on its back. Amber sap glows between its bark plates.",
		palette = { primary = rgb(96, 118, 72), secondary = rgb(220, 214, 170), accent = rgb(70, 90, 50) },
	},
	{
		id = "RainveinLungfish",
		name = "Rainvein Lungfish",
		rarity = "Legendary",
		biome = "Freshwater",
		baseWeight = 22,
		baseGold = 720,
		length = 6.0,
		aura = "StaticSurge",
		description = "Sleeps through dry spells in the mud. When rain comes, its veins light up like storm clouds.",
		palette = { primary = rgb(70, 96, 100), secondary = rgb(176, 190, 170), accent = rgb(150, 220, 255) },
	},
	{
		id = "MistmaneWaterhorse",
		name = "Mistmane Waterhorse",
		rarity = "Mythic",
		biome = "Freshwater",
		baseWeight = 400,
		baseGold = 3100, -- Dragon 3000, Lotus 2600
		length = 9.0,
		aura = "CosmicTide",
		description = "A horse-headed serpent with a mane of river mist. On still nights it calls the stars down.",
		palette = { primary = rgb(110, 140, 170), secondary = rgb(226, 236, 244), accent = rgb(140, 220, 230) },
	},
	{
		id = "ThousandYearSalamander",
		name = "Thousand-Year Salamander",
		rarity = "Mythic",
		biome = "Freshwater",
		baseWeight = 260,
		baseGold = 2700,
		length = 8.0,
		aura = "DragonsHoard",
		description = "Lantern-eyed and crowned in embers that never go out. A thousand years of patience, and luck.",
		palette = { primary = rgb(40, 36, 48), secondary = rgb(90, 76, 70), accent = rgb(255, 190, 70) },
	},
	{
		-- Secret: a nod to "aura farming" (a Dictionary.com 2025 Word of the Year finalist)
		-- through the design only: an original koi standing on its tail, swaying, unbothered,
		-- with an aura ring and crown. No character, image, audio or person is copied. Id
		-- stable so the name can change in a weekly update without touching saves.
		id = "AuraFarmer",
		name = "Aura Farmer",
		rarity = "Secret",
		biome = "Freshwater",
		baseWeight = 9,
		baseGold = 16000, -- Secret band 12k-30k; ~5x the Freshwater Mythics, under the Saltwater Secret (18k) as Freshwater Mythics sit under Saltwater's [PLACEHOLDER]
		length = 3.6, -- the aura ring's width; the upright rig stands ~5.3 studs tall at 1.0x
		aura = "DragonsHoard", -- effortless luck
		description = "Stands on its tail and sways, completely unbothered. Nobody has ever seen it try.",
		palette = { primary = rgb(250, 246, 240), secondary = rgb(255, 150, 60), accent = rgb(150, 255, 225) },
	},

	-- Saltwater (Ocean Pier) --------------------------------------------------------
	{
		id = "Clownfish",
		name = "Clownfish",
		rarity = "Common",
		biome = "Saltwater",
		baseWeight = 0.25,
		baseGold = 3,
		length = 1.6,
		description = "Classic blocky reef swimmer.",
		palette = { primary = rgb(255, 120, 30), secondary = rgb(255, 255, 255), accent = rgb(24, 24, 28) },
	},
	{
		id = "Pufferfish",
		name = "Pufferfish",
		rarity = "Uncommon",
		biome = "Saltwater",
		baseWeight = 2,
		baseGold = 12,
		length = 2.2,
		description = "Inflates when other players come to inspect it.",
		palette = { primary = rgb(236, 210, 110), secondary = rgb(255, 248, 220), accent = rgb(120, 92, 40) },
	},
	{
		id = "GoblinShark",
		name = "Goblin Shark",
		rarity = "Rare",
		biome = "Saltwater",
		baseWeight = 150,
		baseGold = 45,
		length = 6.5,
		description = "Extended-jaw voxel rig with a high base weight.",
		palette = { primary = rgb(226, 164, 170), secondary = rgb(244, 214, 216), accent = rgb(110, 70, 84) },
	},
	{
		id = "AbyssalAngler",
		name = "Abyssal Angler",
		rarity = "Epic",
		biome = "Saltwater",
		baseWeight = 12,
		baseGold = 180,
		length = 8.0, -- matches the authored rig (tools/studio/BuildAbyssalAngler.luau)
		aura = "LureLight",
		description = "Deep-sea ambusher. Its lure draws rarer catches to your line.",
		palette = { primary = rgb(44, 34, 78), secondary = rgb(96, 70, 150), accent = rgb(120, 230, 255) },
	},
	{
		id = "PhantomMantaRay",
		name = "Phantom Manta Ray",
		rarity = "Legendary",
		biome = "Saltwater",
		baseWeight = 220,
		baseGold = 750,
		length = 7.0,
		aura = "TidalHarmony",
		description = "Ghostly glider that thrives in a diverse pond.",
		palette = { primary = rgb(56, 66, 120), secondary = rgb(170, 190, 255), accent = rgb(120, 255, 240) },
	},
	{
		id = "CelestialLeviathan",
		name = "Celestial Leviathan",
		rarity = "Mythic",
		biome = "Saltwater",
		baseWeight = 2000,
		baseGold = 3600,
		length = 9.0,
		aura = "CosmicTide",
		description = "A star-flecked titan that calls down Starfall on its pond.",
		palette = { primary = rgb(24, 26, 70), secondary = rgb(110, 90, 220), accent = rgb(255, 236, 160) },
	},

	-- Second species per Saltwater tier (plan 3.2).
	{
		id = "CoralShrimp",
		name = "Coral Shrimp",
		rarity = "Common",
		biome = "Saltwater",
		baseWeight = 0.08,
		baseGold = 2, -- Clownfish 3
		length = 1.5,
		description = "Candy-striped reef cleaner with whip-long antennae.",
		palette = { primary = rgb(232, 70, 60), secondary = rgb(255, 196, 176), accent = rgb(255, 250, 245) },
	},
	{
		id = "PlumedLionfish",
		name = "Plumed Lionfish",
		rarity = "Uncommon",
		biome = "Saltwater",
		baseWeight = 1.1,
		baseGold = 9, -- Pufferfish 12
		length = 2.4,
		description = "Hovers behind a fan of striped, feathery spines.",
		palette = { primary = rgb(176, 58, 52), secondary = rgb(250, 236, 220), accent = rgb(255, 214, 170) },
	},
	{
		id = "IronheadHammerhead",
		name = "Ironhead Hammerhead",
		rarity = "Rare",
		biome = "Saltwater",
		baseWeight = 120,
		baseGold = 58, -- Goblin Shark 45
		length = 6.6,
		description = "Steel-blue shark that sweeps the Abyss with its hammer-wide head.",
		palette = { primary = rgb(92, 112, 140), secondary = rgb(226, 232, 240), accent = rgb(60, 74, 96) },
	},
	{
		-- Seasonal: in the water every other week, alternating with the Bramble Sturgeon.
		id = "AuroraJelly",
		name = "Aurora Jelly",
		rarity = "Epic",
		biome = "Saltwater",
		baseWeight = 3,
		baseGold = 220, -- Angler 180; carries Regeneration where the Angler has Lure Light
		length = 4.2,
		aura = "Regeneration",
		description = "A drifting bell of living light. Blooms in the Abyss every other week.",
		palette = { primary = rgb(150, 110, 230), secondary = rgb(220, 200, 255), accent = rgb(120, 255, 230) },
	},
	{
		id = "StormsailMarlin",
		name = "Stormsail Marlin",
		rarity = "Legendary",
		biome = "Saltwater",
		baseWeight = 380,
		baseGold = 620, -- Manta 750; its Static Surge turns pondmates Storm-Charged
		length = 8.0,
		aura = "StaticSurge",
		description = "Cobalt speedster with a lightning-streaked sail and a spear for a bill.",
		palette = { primary = rgb(36, 70, 140), secondary = rgb(210, 226, 245), accent = rgb(90, 200, 255) },
	},
	{
		id = "MaelstromKraken",
		name = "Maelstrom Kraken",
		rarity = "Mythic",
		biome = "Saltwater",
		baseWeight = 1500,
		baseGold = 4400, -- Leviathan 3600: the top earner in the Basin
		length = 9.0,
		aura = "DragonsHoard",
		description = "Crimson terror of the deep, guarding a hoard of sunken luck.",
		palette = { primary = rgb(150, 30, 48), secondary = rgb(240, 170, 150), accent = rgb(90, 255, 220) },
	},

	-- Roster expansion, Saltwater (2026-12-18; reports/Mutation stacking and roster
	-- expansion.md, section "Thirty-six species"). Three more species per tier (two more
	-- Mythics) and one Secret. Names were conflict-checked against Fisch and Fish It in
	-- research_notes/.../roster_secret_meme.md (the report's rename Mirage Seadragon ->
	-- Mirage Leafdragon is taken). Each new species differs from its tier-mates in
	-- silhouette (the Index shows uncaught fish as solid silhouettes) and in what it pays:
	-- income (baseGold), bragging weight (baseWeight) or aura. baseGold stays inside the
	-- rarity band and around the existing Saltwater pair. Measured (2026-12-18), the tier means
	-- did move (Common 2.5 -> 2.8, Uncommon 10.5 -> 12.6, Legendary 685 -> 804; Rare, Epic and
	-- Mythic within 2%), and the earners raise the top of their tier, which is what a keep-the-best
	-- pond pays: Legendary 750 -> 1150, Mythic 4400 -> 5200. Kept as designed (an earner to chase
	-- in each tier); with the variety it adds under Tidal Harmony it lifts late pond income ~16%
	-- (longhorizon, Secret and stacking off), offset in Rods.luau GACHA_WEIGHTS (Mythic rod rarer).
	{
		id = "TidepoolSculpin",
		name = "Tidepool Sculpin",
		rarity = "Common",
		biome = "Saltwater",
		baseWeight = 0.4,
		baseGold = 3, -- Clownfish 3, Coral Shrimp 2
		length = 1.8,
		description = "Big-headed rockpool lurker with fan-wide pectorals and a mottled hide.",
		palette = { primary = rgb(176, 84, 62), secondary = rgb(236, 200, 172), accent = rgb(92, 42, 34) },
	},
	{
		id = "CandystripeGoby",
		name = "Candystripe Goby",
		rarity = "Common",
		biome = "Saltwater",
		baseWeight = 0.06, -- the lightest catch in the Abyss
		baseGold = 2,
		length = 1.4,
		description = "A peppermint-striped pocket goby that perches on coral heads.",
		palette = { primary = rgb(250, 246, 240), secondary = rgb(255, 222, 222), accent = rgb(226, 56, 76) },
	},
	{
		id = "BottlecapHermitCrab",
		name = "Bottlecap Hermit Crab",
		rarity = "Common",
		biome = "Saltwater",
		baseWeight = 0.15,
		baseGold = 4, -- the earner of the Saltwater Commons
		length = 1.5,
		description = "Couldn't find a shell, so it moved into a bottle cap. Wears it proudly.",
		palette = { primary = rgb(236, 108, 72), secondary = rgb(64, 128, 212), accent = rgb(226, 228, 234) },
	},
	{
		id = "FlamboyantCuttlefish",
		name = "Flamboyant Cuttlefish",
		rarity = "Uncommon",
		biome = "Saltwater",
		baseWeight = 1.6,
		baseGold = 15, -- Pufferfish 12, Lionfish 9
		length = 2.4,
		description = "Ripples purple and gold along its skirt fin to warn off anything that looks too long.",
		palette = { primary = rgb(150, 70, 170), secondary = rgb(255, 214, 90), accent = rgb(244, 240, 236) },
	},
	{
		id = "SpeckledMoray",
		name = "Speckled Moray",
		rarity = "Uncommon",
		biome = "Saltwater",
		baseWeight = 5, -- the heavyweight of the tier; pays the least
		baseGold = 10,
		length = 3.2,
		description = "Gapes from its crevice all day. The gaping is breathing, not a threat. Mostly.",
		palette = { primary = rgb(196, 172, 74), secondary = rgb(240, 228, 172), accent = rgb(52, 46, 30) },
	},
	{
		id = "LonghornCowfish",
		name = "Longhorn Cowfish",
		rarity = "Uncommon",
		biome = "Saltwater",
		baseWeight = 0.5,
		baseGold = 17, -- light box, top earner of the tier
		length = 1.9,
		description = "A swimming yellow box with horns at both ends. Hovers more than it swims.",
		palette = { primary = rgb(250, 210, 60), secondary = rgb(255, 240, 182), accent = rgb(44, 96, 168) },
	},
	{
		id = "LanterneyeSpookfish",
		name = "Lanterneye Spookfish",
		rarity = "Rare",
		biome = "Saltwater",
		baseWeight = 2.5,
		baseGold = 54, -- Goblin Shark 45, Hammerhead 58
		length = 3.0,
		description = "Looks up through a clear dome on its head with tube eyes that glow green.",
		palette = { primary = rgb(58, 64, 98), secondary = rgb(212, 228, 240), accent = rgb(140, 255, 170) },
	},
	{
		id = "PelicanGulper",
		name = "Pelican Gulper",
		rarity = "Rare",
		biome = "Saltwater",
		baseWeight = 18,
		baseGold = 38,
		length = 5.0,
		description = "Mostly mouth. Its whip tail ends in a pink light that does the hunting for it.",
		palette = { primary = rgb(30, 30, 42), secondary = rgb(74, 66, 94), accent = rgb(255, 120, 160) },
	},
	{
		id = "TrenchIsopod",
		name = "Trench Isopod",
		rarity = "Rare",
		biome = "Saltwater",
		baseWeight = 9,
		baseGold = 62,
		length = 2.6,
		description = "A dinner-plate pill bug from the bottom of the Abyss. Rolls up when reeled.",
		palette = { primary = rgb(204, 194, 212), secondary = rgb(150, 140, 162), accent = rgb(118, 108, 132) },
	},
	{
		id = "LanternwingGlider",
		name = "Lanternwing Glider",
		rarity = "Epic",
		biome = "Saltwater",
		baseWeight = 1.4,
		baseGold = 150, -- Angler 180, Jelly 220
		length = 3.2,
		aura = "LureLight",
		description = "Spreads lantern-lit wings and glides over the swell. The lanterns draw rarer fish close.",
		palette = { primary = rgb(42, 92, 172), secondary = rgb(222, 236, 250), accent = rgb(255, 226, 120) },
	},
	{
		id = "CoralcrownOctopus",
		name = "Coralcrown Octopus",
		rarity = "Epic",
		biome = "Saltwater",
		baseWeight = 15,
		baseGold = 205,
		length = 3.6,
		aura = "Regeneration",
		description = "Wears a crown of living coral that feeds every fish beside it.",
		palette = { primary = rgb(222, 104, 82), secondary = rgb(255, 202, 182), accent = rgb(255, 128, 200) },
	},
	{
		id = "MirageLeafdragon",
		name = "Mirage Leafdragon",
		rarity = "Epic",
		biome = "Saltwater",
		baseWeight = 0.4,
		baseGold = 240, -- featherweight earner of the tier
		length = 3.4,
		aura = "LureLight",
		description = "A seadragon of drifting leaves. You see it, then you see kelp, then you see it again.",
		palette = { primary = rgb(222, 172, 72), secondary = rgb(250, 232, 172), accent = rgb(150, 212, 110) },
	},
	{
		id = "MonsoonSawshark",
		name = "Monsoon Sawshark",
		rarity = "Legendary",
		biome = "Saltwater",
		baseWeight = 90,
		baseGold = 820, -- Manta 750, Marlin 620
		length = 6.8,
		aura = "StaticSurge",
		description = "Its saw is lined with teeth of lightning. Rides in on the monsoon storms.",
		palette = { primary = rgb(84, 96, 112), secondary = rgb(222, 228, 234), accent = rgb(150, 232, 255) },
	},
	{
		id = "PearlkingAmmonite",
		name = "Pearlking Ammonite",
		rarity = "Legendary",
		biome = "Saltwater",
		baseWeight = 45,
		baseGold = 1150, -- the earner of the Saltwater Legendaries
		length = 4.2,
		aura = "TidalHarmony",
		description = "A living fossil with pearl-lit sutures and a crown pearl it has kept for an age.",
		palette = { primary = rgb(238, 208, 172), secondary = rgb(196, 130, 92), accent = rgb(255, 250, 236) },
	},
	{
		id = "LighthouseOarfish",
		name = "Lighthouse Oarfish",
		rarity = "Legendary",
		biome = "Saltwater",
		baseWeight = 260, -- the heavyweight of the tier
		baseGold = 680,
		length = 8.6,
		aura = "LureLight",
		description = "A silver ribbon as long as a pier, with a beacon on its brow that calls fish to it.",
		palette = { primary = rgb(202, 212, 228), secondary = rgb(242, 246, 252), accent = rgb(255, 232, 150) },
	},
	{
		id = "Aspidochelone",
		name = "Aspidochelone",
		rarity = "Mythic",
		biome = "Saltwater",
		baseWeight = 3200, -- the heaviest species in the game (Leviathan 2000)
		baseGold = 3100, -- weight flex rather than income (Kraken 4400)
		length = 9.4,
		aura = "DragonsHoard",
		description = "The island-turtle of the old bestiaries. Sailors moored on its back. It still has their treasure.",
		palette = { primary = rgb(70, 112, 102), secondary = rgb(150, 132, 98), accent = rgb(255, 226, 120) },
	},
	{
		id = "BenthicHydra",
		name = "Benthic Hydra",
		rarity = "Mythic",
		biome = "Saltwater",
		baseWeight = 1700,
		baseGold = 5200, -- the top earner in the Basin (Kraken 4400)
		length = 9.2,
		aura = "CosmicTide",
		description = "Three heads, one appetite. When all three howl at once, Starfall comes down on its pond.",
		palette = { primary = rgb(34, 82, 92), secondary = rgb(122, 192, 182), accent = rgb(170, 255, 230) },
	},
	{
		-- Secret: a nod to "6-7" (Dictionary.com's 2025 Word of the Year) through the design only:
		-- six fins on one flank, seven on the other, and three pearls in a juggling arc. The
		-- display name is the report's fallback because "6 7" has pending US trademark
		-- applications; keep "67" out of every name and Robux product. Id stable so the name
		-- can change in a weekly update without touching saves (as GeyserEel did).
		id = "JugglingSnapper",
		name = "Juggling Snapper",
		rarity = "Secret",
		biome = "Saltwater",
		baseWeight = 12,
		baseGold = 18000, -- Secret band 12k-30k; ~4x the Saltwater Mythics [PLACEHOLDER]
		length = 5.4,
		aura = "TidalHarmony", -- keeps a crowd in the air: pays per unique species
		description = "Six fins on one side, seven on the other, three pearls always in the air. Nobody knows why.",
		palette = { primary = rgb(236, 88, 92), secondary = rgb(255, 216, 202), accent = rgb(255, 236, 150) },
	},

	-- Thermal (the Ember Grotto, plan 3.2; "Volcanic" to players) -----------------------
	-- The third biome, opened by a Tide Reset, so these are run-2+ catches. baseGold sits
	-- in the upper half of each rarity band (never above it): a reason to fish the new
	-- water without out-earning the band a rod or slot price was balanced against.
	-- Themed on real hydrothermal-vent life (eelpouts on the smokers, the iron-scaled
	-- scaly-foot snail). Epic+ reuse existing auras, matched to the look (mineral-rich
	-- vent water = Regeneration). Ids are unchanged from the Hot Springs pass (saves).
	{
		id = "SulfurSprat",
		name = "Sulfur Sprat",
		rarity = "Common",
		biome = "Thermal",
		baseWeight = 0.3,
		baseGold = 4, -- band 2-5 (Freshwater 2, Saltwater 3)
		length = 1.7,
		description = "A tiny yellow sprat that only thrives in sulfur-rich vent pools.",
		palette = { primary = rgb(232, 206, 84), secondary = rgb(252, 244, 206), accent = rgb(150, 112, 40) },
	},
	{
		id = "SteamshellTerrapin",
		name = "Steamshell Terrapin",
		rarity = "Uncommon",
		biome = "Thermal",
		baseWeight = 5,
		baseGold = 14, -- band 8-18
		length = 2.4,
		description = "Basks on warm basalt and vents steam through the ridges of its shell.",
		palette = { primary = rgb(186, 104, 64), secondary = rgb(238, 222, 190), accent = rgb(64, 190, 176) },
	},
	{
		id = "GeyserEel",
		name = "Smokestack Eelpout", -- id GeyserEel kept for saves
		rarity = "Rare",
		biome = "Thermal",
		baseWeight = 16,
		baseGold = 52, -- band 30-65
		length = 5.6,
		description = "A pale vent eelpout that patrols the black smokers for limpets and rides their plumes.",
		palette = { primary = rgb(226, 170, 162), secondary = rgb(248, 230, 224), accent = rgb(255, 128, 48) },
	},
	{
		id = "OpalPupfish",
		name = "Ironscale Pupfish", -- id OpalPupfish kept for saves
		rarity = "Epic",
		biome = "Thermal",
		baseWeight = 0.8,
		baseGold = 200, -- band 120-250
		length = 2.2,
		aura = "Regeneration",
		description = "Armoured in iron-sulfide scales like the vent snails. The mineral water around it lifts its neighbours.",
		palette = { primary = rgb(58, 62, 74), secondary = rgb(150, 140, 120), accent = rgb(206, 176, 98) },
	},
	{
		id = "CinderSturgeon",
		name = "Cinder Sturgeon",
		rarity = "Legendary",
		biome = "Thermal",
		baseWeight = 140,
		baseGold = 900, -- band 500-1200
		length = 7.0,
		aura = "LureLight",
		description = "An armoured giant whose scutes glow like the magma cracks, drawing rarer catches.",
		palette = { primary = rgb(52, 48, 54), secondary = rgb(120, 110, 112), accent = rgb(255, 112, 36) },
	},
	{
		id = "SunforgeCoelacanth",
		name = "Sunforge Coelacanth",
		rarity = "Mythic",
		biome = "Thermal",
		baseWeight = 320,
		baseGold = 4200, -- band 2500-6000
		length = 8.5,
		aura = "CosmicTide",
		description = "An ancient lobe-finned titan with a molten core. Its glow calls down Starfall.",
		palette = { primary = rgb(120, 54, 36), secondary = rgb(236, 168, 92), accent = rgb(255, 226, 120) },
	},
	{
		-- Secret (2026-12-18), so the Ember Grotto keeps a species at every tier. A nod to the
		-- "side-eye" / "Gen Z stare" slang through real biology: a flatfish's eyes migrate to
		-- one side of its head, so this one is permanently side-eyeing you, half-lidded, one
		-- brow up, crooked mouth. No character, image or name is copied (none of the names
		-- other fishing games use for their volcanic areas). Id stable so the name can change.
		id = "SideEyeScorchsole",
		name = "Side-Eye Scorchsole",
		rarity = "Secret",
		biome = "Thermal",
		baseWeight = 22,
		-- Secret band 12k-30k. Thermal sits in the upper half of each band (see above) and its
		-- Mythic earns ~1.17x the Saltwater Leviathan, so ~1.2x the Saltwater Secret (18k).
		baseGold = 22000, -- [PLACEHOLDER]
		length = 5.6,
		aura = "DragonsHoard",
		description = "Both eyes drifted to one side of its head ages ago. It has been giving the vents the side-eye ever since.",
		palette = { primary = rgb(70, 66, 72), secondary = rgb(196, 186, 178), accent = rgb(255, 150, 60) },
	},
}

Creatures.List = SPECIES
Creatures.ById = {} :: { [string]: Species }

local pools: { [string]: { Species } } = {}

for _, species in SPECIES do
	assert(Creatures.ById[species.id] == nil, `Duplicate species id {species.id}`)
	local info = Rarities.Info[species.rarity]
	assert(
		species.baseGold >= info.goldMin and species.baseGold <= info.goldMax,
		`{species.id} baseGold is outside its rarity band`
	)
	assert(species.aura == nil or info.hasAura, `{species.id} has an aura but its rarity cannot carry one`)
	Creatures.ById[species.id] = species

	local key = species.biome .. "/" .. species.rarity
	pools[key] = pools[key] or {}
	table.insert(pools[key], species)
end

-- Seasonal species (Config/Seasons.luau) must share their pool with at least one
-- species that never rotates out, so a roll of that tier is never empty.
for _, rotation in Seasons.List do
	local species = Creatures.ById[rotation.speciesId]
	assert(species ~= nil, `Seasons: unknown species {rotation.speciesId}`)
	local hasResident = false
	for _, other in pools[species.biome .. "/" .. species.rarity] do
		if not Seasons.IsRotating(other.id) then
			hasResident = true
		end
	end
	assert(hasResident, `Seasons: {species.id} needs a non-rotating species in its biome and rarity`)
end

function Creatures.Get(speciesId: string): Species?
	return Creatures.ById[speciesId]
end

-- Every species of a biome + rarity, in season or not (the Index, odds disclosure).
function Creatures.GetPool(biome: Biome, rarity: Rarity): { Species }
	return pools[biome .. "/" .. rarity] or {}
end

-- The species of a biome + rarity that can be hooked at `now` (UTC epoch seconds).
function Creatures.GetAvailablePool(biome: Biome, rarity: Rarity, now: number): { Species }
	local available: { Species } = {}
	for _, species in Creatures.GetPool(biome, rarity) do
		if Seasons.IsInSeason(species.id, now) then
			table.insert(available, species)
		end
	end
	return available
end

-- Rarity ----------------------------------------------------------------------------

-- Effective (unnormalised) drop weights.
--   weight = base * luck ^ luckScaling * baitMultiplier * (1 + rarePlusBonus for Rare+)
--   with a bait floor: 0 below the floor tier, x clamp(luck ^ floorTilt, 1, Floor.TiltCap) above it
-- Luck never touches Common, lightly lifts Uncommon/Rare and fully scales Epic+,
-- so a 5x luck rod turns a 0.3% Mythic into ~0.9% rather than breaking the table.
function Creatures.GetRarityWeights(ctx: RarityRollContext): { [Rarity]: number }
	local luck = math.max(ctx.luck, 0.1)
	local floorOrder = if ctx.minRarity then Rarities.Get(ctx.minRarity).order else 0
	local tilt = 1
	if ctx.floorTilt and ctx.floorTilt > 0 then
		tilt = math.clamp(math.pow(luck, ctx.floorTilt), 1, Creatures.Floor.TiltCap)
	end
	local weights: { [Rarity]: number } = {}
	for _, rarity: Rarity in Rarities.Order do
		local info = Rarities.Info[rarity]
		local weight = 0
		if info.order >= floorOrder then
			weight = info.dropWeight * math.pow(luck, info.luckScaling)
			if ctx.rarityMultipliers and ctx.rarityMultipliers[rarity] then
				weight *= ctx.rarityMultipliers[rarity]
			end
			if ctx.rarePlusBonus and Rarities.IsAtLeast(rarity, "Rare") then
				weight *= 1 + ctx.rarePlusBonus
			end
			if info.order > floorOrder then
				weight *= tilt
			end
		end
		weights[rarity] = weight
	end
	return weights
end

-- Normalised odds (sum to 1) for UI disclosure.
function Creatures.GetRarityOdds(ctx: RarityRollContext): { [Rarity]: number }
	local weights = Creatures.GetRarityWeights(ctx)
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local odds: { [Rarity]: number } = {}
	for _, rarity: Rarity in Rarities.Order do
		odds[rarity] = weights[rarity] / total
	end
	return odds
end

function Creatures.RollRarity(rng: Random, ctx: RarityRollContext): Rarity
	local weights = Creatures.GetRarityWeights(ctx)
	local ordered: { number } = {}
	for index, rarity: Rarity in Rarities.Order do
		ordered[index] = weights[rarity]
	end
	return Rarities.Order[Weighted.PickIndex(rng, ordered)]
end

-- Catch odds (HUD plan step 4) -----------------------------------------------------
-- The factors the server reads for one cast, already resolved to numbers. Keeping the
-- composition here (pure, no Player) lets the cast, the GetCatchOdds disclosure and
-- tools/sim/economy.luau build the context the same way, so the sheet cannot drift
-- from the roll.
export type RollFactors = {
	rodLuck: number, -- Rods.GetStats(...).luck
	pondLuckBonus: number, -- PondService.GetFishingBonuses: aura + Blessing (additive)
	indexLuckBonus: number, -- IndexService.GetPermanentLuckBonus (additive)
	baitLuck: number, -- the bait's luck, or Baits.NoBaitLuck on a bare hook
	rarityMultipliers: { [Rarity]: number }?, -- the bait's per-tier multipliers
	minRarity: Rarity?, -- the bait's rarity floor
	floorTilt: number?, -- the bait's luck tilt above that floor
	socialLuck: number, -- SocialBonusService.GetLuckMultiplier
	liveLuck: number, -- LiveConfigService.GetLuckMultiplier
	pondRarePlusBonus: number, -- pond aura Rare+ bonus (additive)
	weatherRarePlusBonus: number, -- WeatherService.GetRarePlusBonus (additive)
	-- F5 Secret bad-luck protection (ExpeditionService.SecretPityReady): true = this cast is the
	-- guaranteed one, so the whole roll is the Secret tier (see Creatures.SecretPity).
	secretPityReady: boolean?,
}

-- The rarity roll context for one cast. The multiplication order is the one the
-- cast has always used (FishingService), so the floats are identical.
-- With `secretPityReady` the context floors at Secret (no tilt): GetRarityWeights zeroes every
-- other tier, so RollRarity returns Secret and GetCatchOddsReport (the GetCatchOdds sheet) shows
-- Secret 100% for that cast, through the same path as every other roll.
function Creatures.ComposeRollContext(factors: RollFactors): RarityRollContext
	if factors.secretPityReady == true then
		return {
			luck = factors.rodLuck
				* (1 + factors.pondLuckBonus + factors.indexLuckBonus)
				* factors.baitLuck
				* factors.socialLuck
				* factors.liveLuck,
			rarityMultipliers = factors.rarityMultipliers,
			rarePlusBonus = factors.pondRarePlusBonus + factors.weatherRarePlusBonus,
			minRarity = "Secret",
			floorTilt = nil,
		}
	end
	return {
		luck = factors.rodLuck
			* (1 + factors.pondLuckBonus + factors.indexLuckBonus)
			* factors.baitLuck
			* factors.socialLuck
			* factors.liveLuck,
		rarityMultipliers = factors.rarityMultipliers,
		rarePlusBonus = factors.pondRarePlusBonus + factors.weatherRarePlusBonus,
		minRarity = factors.minRarity,
		floorTilt = factors.floorTilt,
	}
end

-- The table with no modifiers at all (Luck x1, no bait, no weather): the "Base" column.
Creatures.BaseRollContext = { luck = 1 } :: RarityRollContext

-- One in-season species of a tier in the catch odds. `id` is nil for a species the player
-- has not caught yet (the Index mystery: the sheet shows "???", as the Index and the reel
-- do); `pct` is its chance on one cast, percent: the tier's odds x its share of the tier.
export type SpeciesOdds = {
	id: string?,
	known: boolean,
	pct: number,
}

export type CatchOddsReport = {
	odds: { [Rarity]: number }, -- percent, from GetRarityOdds(ctx): what the roll uses
	baseOdds: { [Rarity]: number }, -- percent, from GetRarityOdds(BaseRollContext)
	-- In-season species per tier with their per-cast chance, from the same SpeciesWeights the
	-- roll picks with (undiscovered species weighted by Discovery.UndiscoveredWeight).
	species: { [Rarity]: { SpeciesOdds } },
}

local function toPercent(odds: { [Rarity]: number }): { [Rarity]: number }
	local pct: { [Rarity]: number } = {}
	for _, rarity: Rarity in Rarities.Order do
		pct[rarity] = odds[rarity] * 100
	end
	return pct
end

-- The pick weight of each species in `pool` for a player whose Index is `discovered`
-- (nil = no player: every species weighs 1, the uniform pick). See Discovery.
function Creatures.SpeciesWeights(pool: { Species }, discovered: { [string]: boolean }?): { number }
	local weights: { number } = table.create(#pool)
	for index, species in pool do
		weights[index] = if discovered and not discovered[species.id] then Creatures.Discovery.UndiscoveredWeight else 1
	end
	return weights
end

-- What GetCatchOdds discloses for `ctx` in `biome` at `now` (UTC epoch seconds) to a
-- player whose Index is `discovered`. `odds` comes from the same GetRarityOdds ->
-- GetRarityWeights path RollRarity uses, and `species` from the same in-season pools and
-- SpeciesWeights RollSpecies picks with. Every biome has a resident species at every tier
-- (tools/sim/economy.luau checks it; rotating species always share a tier with one), so
-- RollSpecies never steps a tier down and the tier odds are the catch odds.
function Creatures.GetCatchOddsReport(
	ctx: RarityRollContext,
	biome: Biome,
	now: number,
	discovered: { [string]: boolean }?
): CatchOddsReport
	local odds = toPercent(Creatures.GetRarityOdds(ctx))
	local species: { [Rarity]: { SpeciesOdds } } = {}
	for _, rarity: Rarity in Rarities.Order do
		local pool = Creatures.GetAvailablePool(biome, rarity, now)
		local weights = Creatures.SpeciesWeights(pool, discovered)
		local total = 0
		for _, weight in weights do
			total += weight
		end
		local entries: { SpeciesOdds } = {}
		for index, def in pool do
			local known = discovered == nil or discovered[def.id] == true
			table.insert(entries, {
				id = if known then def.id else nil,
				known = known,
				pct = odds[rarity] * weights[index] / total,
			})
		end
		species[rarity] = entries
	end
	return {
		odds = odds,
		baseOdds = toPercent(Creatures.GetRarityOdds(Creatures.BaseRollContext)),
		species = species,
	}
end

-- Picks a species of the rolled rarity among those in season at `now` (UTC epoch
-- seconds; defaults to the server clock): uniformly when `discovered` is nil, else by
-- SpeciesWeights (species not in `discovered` count Discovery.UndiscoveredWeight). If the
-- biome has none at that tier, steps down a tier at a time until it finds one.
-- Out-of-season species are never rolled: their tier falls back to its resident species
-- (Config/Seasons.luau).
function Creatures.RollSpecies(
	rng: Random,
	biome: Biome,
	rarity: Rarity,
	now: number?,
	discovered: { [string]: boolean }?
): Species
	local time = now or os.time()
	local order = Rarities.Info[rarity].order
	for index = order, 1, -1 do
		local pool = Creatures.GetAvailablePool(biome, Rarities.Order[index], time)
		if #pool > 0 then
			if discovered == nil then
				return pool[rng:NextInteger(1, #pool)]
			end
			return pool[Weighted.PickIndex(rng, Creatures.SpeciesWeights(pool, discovered))]
		end
	end
	error(`No species available for biome {biome}`)
end

-- Weight / scale / income -----------------------------------------------------------

-- Returns (ratio, isColossal). `weightPower` is the combined rod/aura/bait Weight stat;
-- `colossalMult` multiplies ColossalChance (the rod's Colossal boost; nil = x1).
function Creatures.RollWeightRatio(
	rng: Random,
	weightPower: number,
	minRatio: number?,
	colossalMult: number?
): (number, boolean)
	local cfg = Creatures.Weight
	if rng:NextNumber() < cfg.ColossalChance * math.max(colossalMult or 1, 0) then
		return rng:NextNumber(cfg.ColossalMinRatio, cfg.ColossalMaxRatio), true
	end

	local exponent = cfg.SkewExponent / math.max(weightPower, 0.25)
	local ratio = cfg.MinRatio + (cfg.MaxRatio - cfg.MinRatio) * math.pow(rng:NextNumber(), exponent)
	if minRatio then
		ratio = math.max(ratio, minRatio)
	end
	return ratio, false
end

function Creatures.GetWeightRatio(creature: CreatureInstance): number
	local species = Creatures.ById[creature.speciesId]
	if not species then
		return 1
	end
	return creature.weight / species.baseWeight
end

-- ModelScale = (RolledWeight / BaseWeight) ^ 0.65, x ColossalScaleBoost for a Colossal.
-- `colossal` nil = judged from the ratio: a non-Colossal never passes MaxRatio (the Perfect
-- bonus is capped there) and a Colossal starts at ColossalMinRatio, so their midpoint splits
-- the two with room for weight rounding.
function Creatures.ModelScale(ratio: number, colossal: boolean?): number
	local cfg = Creatures.Weight
	local isColossal = if colossal ~= nil then colossal else ratio >= (cfg.MaxRatio + cfg.ColossalMinRatio) / 2
	local scale = math.pow(math.max(ratio, 0.01), cfg.ScaleExponent)
	return if isColossal then scale * cfg.ColossalScaleBoost else scale
end

-- BaseGold * (RolledWeight / BaseWeight) ^ 1.5 * MutationMultiplier. The mutation term is every
-- mutation the creature carries, combined by Mutations.CombinedMultiplier (stacking, 2026-12-18;
-- was the one mutation's GetMultiplier). Saves without `mutations` fall back to `mutation`
-- through Mutations.ListOf, so they pay exactly what they did.
-- The AuraBonus term of the GDD formula is applied in PondConfig.ComputeIncome,
-- because it depends on what else is in the pond.
Creatures.IncomeTierScale = { Common = 1, Uncommon = 0.8, Rare = 0.5, Epic = 0.25, Legendary = 0.2, Mythic = 0.2, Secret = 0.2 } :: { [string]: number }
function Creatures.BaseIncome(creature: CreatureInstance): number
	local species = Creatures.ById[creature.speciesId]
	if not species then
		return 0
	end
	local ratio = creature.weight / species.baseWeight
	return species.baseGold
		* (Creatures.IncomeTierScale[species.rarity] or 1)
		* math.pow(ratio, Creatures.Weight.IncomeExponent)
		* Mutations.CombinedMultiplier(Mutations.ListOf(creature))
end

return Creatures
