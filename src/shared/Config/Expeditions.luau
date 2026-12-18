--!strict
-- F5 Expeditions (retention build plan, Group C): one long quest chain per water, ending in a
-- title, a pond decoration and the Secret Compass (Secret bad-luck protection in that water).
--
-- Why. The 20-50 min dead zone needs intermediate goals (audit ECO-6), and Secret Keeper took a
-- median 25-28 h with no bad-luck protection (ECO-14). The project rule for anything random is
-- "disclose the odds and give it a pity system". Fish It's top goals are chains like these.
--
-- Shape. Each chain is five steps that use the whole game in that water: volume, weather,
-- night, weight, the Mutation Index, then the water's top tiers. A chain starts by itself once
-- its water is open (the Ember Grotto's at Tide 1) and steps are worked in order; progress on a
-- counted step starts when the step becomes the active one, while the Mutation Index step reads
-- the lifetime cell count (so cells filled early are never wasted, like the guide's lifetime
-- counts). Rewards are paid automatically (the project's quest convention): Gold and the water's
-- Rare counter bait per step; the last step adds one Phoenix Ember, the title, the decoration
-- and the Compass.
--
-- The Secret Compass (Creatures.SecretPity). From the moment a chain is finished, every
-- validated cast in its water adds one to profile.secretPity[biome]; the cast that would be cast
-- number CastsPerWater since the last landed Secret is guaranteed a Secret bite. A lost Secret
-- keeps the counter (the next cast is guaranteed again), so a failed reel never burns the pity.
-- Server-authoritative: ExpeditionService.SecretPityReady -> RollFactors.secretPityReady ->
-- Creatures.ComposeRollContext. Disclosed on the catch odds sheet (UI/CatchOdds).
--
-- Pure module: no Player, no services. Shared by ExpeditionService, the client pages
-- (UI/ExpeditionPage, UI/CatchOdds), Group B's GoalTracker (Expeditions.NextStep) and the sims
-- (tools/sim/model.luau runs the same StepMatches and CellsIn).

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)
local Creatures = require(script.Parent.Creatures)
local MutationIndex = require(script.Parent.MutationIndex)
local Baits = require(script.Parent.Baits)
local Biomes = require(script.Parent.Biomes)
local Prestige = require(script.Parent.Prestige)

type Biome = Types.Biome
type Rarity = Types.Rarity

-- "Catch": a validated catch in the chain's water (GameEvents Catch), filtered.
-- "MutationCells": the player's lifetime Mutation Index cells on the chain's water's species
-- (absolute: the progress IS the count).
export type StepKind = "Catch" | "MutationCells"

export type StepDef = {
	title: string,
	kind: StepKind,
	goal: number,
	minRarity: Rarity?,
	weather: { string }?, -- any of these weather ids (Workspace `Weather`) at the catch
	night: boolean?, -- true = only at night (Weather.IsNight)
	minRatio: number?, -- weight ratio of the catch (Creatures.RollWeightRatio scale)
	incomeSeconds: number, -- Gold = max(flatGold, pond income x incomeSeconds); not live-scaled
	flatGold: number,
	bait: { id: string, amount: number }?,
}

export type ChainDef = {
	id: string,
	biome: Biome,
	name: string, -- "River Expedition"
	titleId: string, -- Config/Titles (source kind "Expedition")
	decorId: string, -- pond decoration (cosmetic; ReplicatedStorage.Assets.PondDecor.<decorId>)
	decorName: string,
	finalBait: { id: string, amount: number }, -- paid once, with the last step
	steps: { StepDef },
}

-- Per-step Gold, re-derived against the retuned economy (plan: 60 / 90 / 120 / 180 / 300 s).
-- At the plan's seconds both starting chains reach step 3 inside the first 2 h and paid ~540 s
-- of income there, pulling the guided sim's slot 8 from 2.26 h to 2.06 h (seed 3, 200 runs; the
-- 2 h floor is a pacing target). The early steps now pay less and the late ones (hours 3-5, past
-- slot 8) keep most of it: 20 / 30 / 45 / 90 / 180 s, 365 s a chain. Flat floors are the plan's
-- 5k-80k (a visible amount for a brand-new pond).
local INCOME_SECONDS = { 20, 30, 45, 90, 180 } -- plan: 60, 90, 120, 180, 300
local FLAT_GOLD = { 5_000, 10_000, 20_000, 40_000, 80_000 }
-- Rare counter bait per step 1-4 (the water's own; never a chase bait, the plan's "Common-Rare
-- bait" rule). The guided player burns ~75 Rare bait an hour, so 15 a chain is a gift, not supply.
local STEP_BAIT_COUNTS = { 3, 3, 4, 5 }
-- The plan's FinalBait: one Phoenix Ember per water, lifetime. economy.luau 7e adds it to the
-- chase-bait supply check.
local FINAL_BAIT = { id = "PhoenixEmber", amount = 1 }

local Expeditions = {}

-- Where a chain's pond decoration is looked up (built by a Studio builder; the handoff in
-- research_notes/Build/groupC_long_loops.md describes the three models). Missing = not drawn.
Expeditions.DecorFolder = "PondDecor"

local function stepBait(index: number, rareBait: string): { id: string, amount: number }?
	local count = STEP_BAIT_COUNTS[index]
	return if count then { id = rareBait, amount = count } else nil
end

local function steps(rareBait: string, cfg: { [string]: any }): { StepDef }
	return {
		{
			title = cfg.volumeTitle,
			kind = "Catch",
			goal = cfg.volume,
			incomeSeconds = INCOME_SECONDS[1],
			flatGold = FLAT_GOLD[1],
			bait = stepBait(1, rareBait),
		},
		{
			title = cfg.weatherTitle,
			kind = "Catch",
			goal = cfg.weatherCount,
			minRarity = "Rare",
			weather = { "Rain", "Storm" },
			incomeSeconds = INCOME_SECONDS[2],
			flatGold = FLAT_GOLD[2],
			bait = stepBait(2, rareBait),
		},
		{
			title = cfg.weightTitle,
			kind = "Catch",
			goal = cfg.weightCount,
			minRatio = cfg.minRatio,
			night = cfg.night,
			incomeSeconds = INCOME_SECONDS[3],
			flatGold = FLAT_GOLD[3],
			bait = stepBait(3, rareBait),
		},
		{
			title = cfg.cellsTitle,
			kind = "MutationCells",
			goal = cfg.cells,
			incomeSeconds = INCOME_SECONDS[4],
			flatGold = FLAT_GOLD[4],
			bait = stepBait(4, rareBait),
		},
		{
			title = cfg.topTitle,
			kind = "Catch",
			goal = cfg.topCount,
			minRarity = "Legendary",
			incomeSeconds = INCOME_SECONDS[5],
			flatGold = FLAT_GOLD[5],
			bait = stepBait(5, rareBait),
		},
	} :: { StepDef }
end

-- Step sizes (guided sim, tools/sim/longhorizon.luau: ~70 landed catches an hour in each starting
-- water, Rare counter bait from minute ~4, chase bait from the crate): step 1 ~30 min, step 2
-- ~45 min (Rain + Storm are ~31% of the time), step 3 ~1 h (night is a third of the clock), step 4
-- is a lifetime count that most players pass around hour 2-3, step 5 ~2 h. A chain is ~5-7 h of
-- play, both starting chains run side by side; the measured medians are in
-- research_notes/Build/groupC_long_loops.md. (A first draft at 25 catches / 3 / 1 / 6 cells / 2
-- finished in 51-57 min: an evening, not the multi-day goal the dead zone needs.)
-- Grotto numbers are smaller: 7 species (42 cells), and it opens only after a reset.
Expeditions.Chains = {
	{
		id = "River",
		biome = "Freshwater",
		name = "River Expedition",
		titleId = "RiverPathfinder",
		decorId = "ReedLantern",
		decorName = "Reed Lantern",
		finalBait = FINAL_BAIT,
		steps = steps("GlowingFirefly", {
			volumeTitle = "Catch 80 fish in the River",
			volume = 80,
			weatherTitle = "Catch 12 Rare+ River fish in Rain or a Storm",
			weatherCount = 12,
			weightTitle = "Land 5 River fish at 4x weight or more at night",
			weightCount = 5,
			minRatio = 4,
			night = true,
			cellsTitle = "Fill 60 Freshwater Mutation Index cells",
			cells = 60,
			topTitle = "Catch 8 Legendary+ fish in the River",
			topCount = 8,
		}),
	},
	{
		id = "Abyss",
		biome = "Saltwater",
		name = "Abyss Expedition",
		titleId = "AbyssExpeditioner",
		decorId = "AbyssAnchor",
		decorName = "Abyss Anchor",
		finalBait = FINAL_BAIT,
		steps = steps("SquidInkCapsule", {
			volumeTitle = "Catch 80 fish in the Abyss",
			volume = 80,
			weatherTitle = "Catch 12 Rare+ Abyss fish in Rain or a Storm",
			weatherCount = 12,
			weightTitle = "Land 5 Abyss fish at 4x weight or more at night",
			weightCount = 5,
			minRatio = 4,
			night = true,
			cellsTitle = "Fill 60 Saltwater Mutation Index cells",
			cells = 60,
			topTitle = "Catch 8 Legendary+ fish in the Abyss",
			topCount = 8,
		}),
	},
	{
		id = "Grotto",
		biome = "Thermal",
		name = "Grotto Expedition",
		titleId = "GrottoDelver",
		decorId = "EmberBrazier",
		decorName = "Ember Brazier",
		finalBait = FINAL_BAIT,
		steps = steps("MineralGeode", {
			volumeTitle = "Catch 30 fish in the Ember Grotto",
			volume = 30,
			weatherTitle = "Catch 6 Rare+ Grotto fish in Rain or a Storm",
			weatherCount = 6,
			-- The cave has no night sky: weight alone (the vents' Mineral Geode lifts it).
			weightTitle = "Land 3 Grotto fish at 4x weight or more",
			weightCount = 3,
			minRatio = 4,
			night = nil,
			cellsTitle = "Fill 15 Volcanic Mutation Index cells",
			cells = 15,
			topTitle = "Catch 3 Legendary+ fish in the Ember Grotto",
			topCount = 3,
		}),
	},
} :: { ChainDef }

Expeditions.StepCount = 5

local byId: { [string]: ChainDef } = {}
local byBiome: { [string]: ChainDef } = {}
for _, chain in Expeditions.Chains do
	assert(byId[chain.id] == nil, `Expeditions: duplicate chain {chain.id}`)
	assert(byBiome[chain.biome] == nil, `Expeditions: two chains in {chain.biome}`)
	assert(#chain.steps == Expeditions.StepCount, `Expeditions: {chain.id} needs {Expeditions.StepCount} steps`)
	assert(Baits.Get(chain.finalBait.id) ~= nil, `Expeditions: {chain.id} final bait is unknown`)
	for _, step in chain.steps do
		assert(step.goal >= 1, `Expeditions: {chain.id} step "{step.title}" needs a goal`)
		local bait = step.bait
		if bait then
			local def = Baits.Get(bait.id)
			assert(def ~= nil, `Expeditions: {chain.id} step bait {bait.id} is unknown`)
			assert(
				def.biome == chain.biome or def.biome == nil,
				`Expeditions: {chain.id} step bait {bait.id} does not fit the water`
			)
		end
	end
	byId[chain.id] = chain
	byBiome[chain.biome] = chain
end

function Expeditions.Get(chainId: string): ChainDef?
	return byId[chainId]
end

function Expeditions.ForBiome(biome: string): ChainDef?
	return byBiome[biome]
end

-- Is the chain's water open at this Tide level (Prestige.BiomeUnlocks)?
function Expeditions.IsOpen(chain: ChainDef, tideLevel: number): boolean
	return Prestige.IsBiomeUnlocked(tideLevel, chain.biome)
end

-- Progress helpers ----------------------------------------------------------------------------

export type Progress = { step: number, progress: number }

-- The saved progress of a chain, or the start (step 1, progress 0).
function Expeditions.ProgressOf(state: { [string]: Progress }?, chainId: string): Progress
	local entry = if state then state[chainId] else nil
	if type(entry) == "table" and type(entry.step) == "number" and type(entry.progress) == "number" then
		return entry
	end
	return { step = 1, progress = 0 }
end

function Expeditions.IsFinished(state: { [string]: Progress }?, chainId: string): boolean
	return Expeditions.ProgressOf(state, chainId).step > Expeditions.StepCount
end

-- Owns the Secret Compass for this water (its chain is finished).
function Expeditions.HasCompass(state: { [string]: Progress }?, biome: string): boolean
	local chain = byBiome[biome]
	return chain ~= nil and Expeditions.IsFinished(state, chain.id)
end

-- Gold a step pays at `income` Gold/s (never live-scaled: a milestone, like the Fish Index).
function Expeditions.StepGold(step: StepDef, income: number): number
	return math.max(step.flatGold, math.floor(math.max(0, income) * step.incomeSeconds))
end

local function rarityOrder(value: any): number
	for _, rarity: Rarity in Rarities.Order do
		if rarity == value then
			return Rarities.Info[rarity].order
		end
	end
	return 0
end

export type CatchEnv = {
	weather: string, -- the server's weather at the catch
	night: boolean,
}

-- Does a Catch event (GameEvents context: biome, rarity, ratio, ...) count for this Catch step
-- of `chain`? Context comes from the server's own events, never from a client.
function Expeditions.StepMatches(chain: ChainDef, step: StepDef, context: { [string]: any }, env: CatchEnv): boolean
	if step.kind ~= "Catch" or context.biome ~= chain.biome then
		return false
	end
	if step.minRarity and rarityOrder(context.rarity) < Rarities.Get(step.minRarity).order then
		return false
	end
	if step.weather and not table.find(step.weather, env.weather) then
		return false
	end
	if step.night == true and not env.night then
		return false
	end
	if step.minRatio and (type(context.ratio) ~= "number" or context.ratio < step.minRatio) then
		return false
	end
	return true
end

-- Lifetime Mutation Index cells on `biome`'s species (MutationIndex.CountCells per species).
function Expeditions.CellsIn(indexStats: { [string]: any }, biome: string): number
	local total = 0
	for _, species in Creatures.List do
		if species.biome == biome then
			local stat = indexStats[species.id]
			if type(stat) == "table" and type(stat.mutations) == "table" then
				total += MutationIndex.CountCells(stat.mutations)
			end
		end
	end
	return total
end

-- Secret Compass ------------------------------------------------------------------------------

export type PityStatus = {
	biome: Biome,
	owned: boolean, -- the Compass for this water (its Expedition is finished)
	casts: number, -- validated casts here since the last landed Secret (counted once owned)
	threshold: number, -- Creatures.SecretPity.CastsPerWater
	left: number, -- casts until the guaranteed one, counting it (1 = the next cast)
	ready: boolean, -- the next cast here is a guaranteed Secret bite
}

-- Pure: the same rule ExpeditionService.SecretPityReady applies on the server.
function Expeditions.PityStatus(state: { [string]: Progress }?, counters: any, biome: Biome): PityStatus
	local threshold = Creatures.SecretPity.CastsPerWater
	local owned = (not Creatures.SecretPity.RequiresExpedition) or Expeditions.HasCompass(state, biome)
	local raw = if type(counters) == "table" then counters[biome] else nil
	local casts = if type(raw) == "number" and raw == raw and raw >= 0 then math.floor(raw) else 0
	local left = math.max(1, threshold - casts)
	return {
		biome = biome,
		owned = owned,
		casts = casts,
		threshold = threshold,
		left = left,
		ready = owned and casts >= threshold - 1,
	}
end

-- Next goal for the HUD (Group B's GoalTracker) ----------------------------------------------

-- The shape Group B's GoalTracker reads (title, detail?, progress 0..1), plus the raw fields.
export type NextStepView = {
	title: string,
	detail: string, -- "3 / 12 · River Expedition, step 2 of 5"
	progress: number, -- 0..1
	chainId: string,
	chainName: string,
	biome: Biome,
	step: number, -- 1-based
	count: number,
	goal: number,
}

-- The open, unfinished chain step nearest to done (ties: chain order), or nil when every open
-- chain is finished. Reads only the snapshot: `expeditions` (saved progress) and the Tide level.
function Expeditions.NextStep(snapshot: { [string]: any }?): NextStepView?
	if type(snapshot) ~= "table" then
		return nil
	end
	local prestige = snapshot.prestige
	local tide = if type(prestige) == "table" and type(prestige.level) == "number" then prestige.level else 0
	local state = if type(snapshot.expeditions) == "table" then snapshot.expeditions else nil
	local best: NextStepView? = nil
	local bestShare = -1
	for _, chain in Expeditions.Chains do
		if Expeditions.IsOpen(chain, tide) then
			local progress = Expeditions.ProgressOf(state, chain.id)
			local step = chain.steps[progress.step]
			if step then
				local share = math.clamp(progress.progress / step.goal, 0, 1)
				if share > bestShare then
					bestShare = share
					local count = math.min(progress.progress, step.goal)
					best = {
						title = step.title,
						detail = `{count} / {step.goal} · {chain.name}, step {progress.step} of {Expeditions.StepCount}`,
						progress = count / step.goal,
						chainId = chain.id,
						chainName = chain.name,
						biome = chain.biome,
						step = progress.step,
						count = count,
						goal = step.goal,
					}
				end
			end
		end
	end
	return best
end

-- "the River, Falls and Lagoon" for a chain (display).
function Expeditions.Place(chain: ChainDef): string
	return Biomes.Get(chain.biome).place
end

return Expeditions
