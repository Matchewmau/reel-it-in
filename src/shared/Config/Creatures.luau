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
}

-- The rarity roll context for one cast. The multiplication order is the one the
-- cast has always used (FishingService), so the floats are identical.
function Creatures.ComposeRollContext(factors: RollFactors): RarityRollContext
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

export type CatchOddsReport = {
	odds: { [Rarity]: number }, -- percent, from GetRarityOdds(ctx): what the roll uses
	baseOdds: { [Rarity]: number }, -- percent, from GetRarityOdds(BaseRollContext)
	species: { [Rarity]: { string } }, -- in-season species ids per tier (equal split)
}

local function toPercent(odds: { [Rarity]: number }): { [Rarity]: number }
	local pct: { [Rarity]: number } = {}
	for _, rarity: Rarity in Rarities.Order do
		pct[rarity] = odds[rarity] * 100
	end
	return pct
end

-- What GetCatchOdds discloses for `ctx` in `biome` at `now` (UTC epoch seconds).
-- `odds` comes from the same GetRarityOdds -> GetRarityWeights path RollRarity uses,
-- and `species` from the same in-season pools RollSpecies picks from uniformly.
-- Every biome has a resident species at every tier (tools/sim/economy.luau checks it;
-- rotating species always share a tier with one), so RollSpecies never steps a tier
-- down and the tier odds are the catch odds.
function Creatures.GetCatchOddsReport(ctx: RarityRollContext, biome: Biome, now: number): CatchOddsReport
	local species: { [Rarity]: { string } } = {}
	for _, rarity: Rarity in Rarities.Order do
		local ids: { string } = {}
		for _, def in Creatures.GetAvailablePool(biome, rarity, now) do
			table.insert(ids, def.id)
		end
		species[rarity] = ids
	end
	return {
		odds = toPercent(Creatures.GetRarityOdds(ctx)),
		baseOdds = toPercent(Creatures.GetRarityOdds(Creatures.BaseRollContext)),
		species = species,
	}
end

-- Picks a species of the rolled rarity, uniformly among those in season at `now`
-- (UTC epoch seconds; defaults to the server clock). If the biome has none at that
-- tier, steps down a tier at a time until it finds one. Out-of-season species are
-- never rolled: their tier falls back to its resident species (Config/Seasons.luau).
function Creatures.RollSpecies(rng: Random, biome: Biome, rarity: Rarity, now: number?): Species
	local time = now or os.time()
	local order = Rarities.Info[rarity].order
	for index = order, 1, -1 do
		local pool = Creatures.GetAvailablePool(biome, Rarities.Order[index], time)
		if #pool > 0 then
			return pool[rng:NextInteger(1, #pool)]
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

-- ModelScale = (RolledWeight / BaseWeight) ^ 0.65
function Creatures.ModelScale(ratio: number): number
	return math.pow(math.max(ratio, 0.01), Creatures.Weight.ScaleExponent)
end

-- BaseGold * (RolledWeight / BaseWeight) ^ 1.5 * MutationMultiplier.
-- The AuraBonus term of the GDD formula is applied in PondConfig.ComputeIncome,
-- because it depends on what else is in the pond.
function Creatures.BaseIncome(creature: CreatureInstance): number
	local species = Creatures.ById[creature.speciesId]
	if not species then
		return 0
	end
	local ratio = creature.weight / species.baseWeight
	return species.baseGold
		* math.pow(ratio, Creatures.Weight.IncomeExponent)
		* Mutations.GetMultiplier(creature.mutation)
end

return Creatures
