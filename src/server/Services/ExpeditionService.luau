--!strict
-- F5 Expeditions (retention build plan, Group C): one long quest chain per water, ending in a
-- title, a pond decoration and the Secret Compass (Secret bad-luck protection for that water).
-- Tunables, the step list and the pure rules live in Config/Expeditions.luau; the pity size in
-- Creatures.SecretPity.
--
-- Progress moves only on GameEvents the server fired after a validated action, so a client can
-- never advance a step or the pity counter. Rewards are paid automatically (quest convention):
-- Gold (DataService.AddGold, earned; not live-scaled, like the Fish Index), the step's bait, and
-- on the last step the chain's Phoenix Ember, title (IndexService.GrantTitle) and the Compass.
--
-- Secret Compass (Creatures.SecretPity, Expeditions.PityStatus):
--   * counts only once the water's chain is finished; each validated cast there (GameEvents
--     Cast { biome }) adds one to profile.secretPity[biome], capped at the threshold;
--   * SecretPityReady is true when the counter is at threshold - 1 or more, so the cast that would
--     be number `threshold` is a guaranteed Secret bite (FishingService reads it in
--     BuildRollContext before the Cast event fires for that cast);
--   * a landed Secret (ReelResult rarity Secret, outcome Caught) resets the counter to 0; a lost
--     Secret keeps it, so the next cast is guaranteed again and a failed reel never burns it;
--   * a cast that used it fires GameEvents SecretPity { biome } (analytics: how often it fires).
--
-- Callers (signatures fixed by Step 0):
--   * FishingService.BuildRollContext: factors.secretPityReady = ExpeditionService.SecretPityReady
--   * DevService "SetSecretPity" (Studio DevCommand and `/admin secretpity <biome> <n>`):
--     ExpeditionService.DevSetSecretPity
-- Hard rule: this module must never require FishingService (FishingService requires it).
-- Replicates through the snapshot only (DataService sends `expeditions` and `secretPity`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local Creatures = require(Shared.Config.Creatures)
local Expeditions = require(Shared.Config.Expeditions)
local Titles = require(Shared.Config.Titles)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local WeatherService = require(script.Parent.WeatherService)
local IndexService = require(script.Parent.IndexService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Biome = Types.Biome
type Profile = Types.Profile
type ChainDef = Expeditions.ChainDef
type StepDef = Expeditions.StepDef

local MAX_BAIT_STACK = 9999 -- QuestService's cap

local ExpeditionService = {}

local function tideLevel(profile: Profile): number
	return profile.prestige.level
end

local function addBait(profile: Profile, bait: { id: string, amount: number }?)
	if bait and Baits.Get(bait.id) then
		profile.baits[bait.id] = math.min(MAX_BAIT_STACK, (profile.baits[bait.id] or 0) + bait.amount)
	end
end

local function baitText(bait: { id: string, amount: number }?): string?
	local def = if bait then Baits.Get(bait.id) else nil
	if bait and def then
		return `{bait.amount}x {def.name}`
	end
	return nil
end

-- Writable progress entry for a chain (creates it at step 1).
local function entryFor(profile: Profile, chain: ChainDef): Types.ExpeditionProgress
	local entry = profile.expeditions[chain.id]
	if not entry then
		entry = { step = 1, progress = 0 }
		profile.expeditions[chain.id] = entry
	end
	return entry
end

-- Pays a finished step and moves the chain on. Returns true when the chain just finished.
local function completeStep(player: Player, profile: Profile, chain: ChainDef, index: number): boolean
	local step = chain.steps[index]
	local entry = entryFor(profile, chain)
	-- Advance before paying (AddGold and the events below must never see the step as open).
	entry.step = index + 1
	entry.progress = 0
	local gold = Expeditions.StepGold(step, PondService.GetIncome(player))
	DataService.AddGold(player, gold)
	addBait(profile, step.bait)
	local finished = entry.step > Expeditions.StepCount
	local parts = { `{Format.Number(gold)} Gold` }
	local stepBait = baitText(step.bait)
	if stepBait then
		table.insert(parts, stepBait)
	end
	if finished then
		addBait(profile, chain.finalBait)
		local finalBait = baitText(chain.finalBait)
		if finalBait then
			table.insert(parts, finalBait)
		end
		local title = Titles.Get(chain.titleId)
		if title then
			IndexService.GrantTitle(player, title.id)
			table.insert(parts, `the "{title.name}" title`)
		end
		table.insert(parts, chain.decorName)
		table.insert(parts, "the Secret Compass")
		-- The counter starts from zero now (casts before the Compass never counted).
		profile.secretPity[chain.biome] = 0
	end
	GameEvents.Fire(player, "ExpeditionStep", 1, { chainId = chain.id, step = index, gold = gold })
	local headline = if finished
		then `{chain.name} complete!`
		else `{chain.name}, step {index} of {Expeditions.StepCount} done`
	Net.Event("Notify"):FireClient(player, `{headline}\nReward: {table.concat(parts, " + ")}`, "good")
	if finished then
		Net.Event("Notify"):FireClient(
			player,
			`Secret Compass: a Secret is now guaranteed within {Creatures.SecretPity.CastsPerWater} casts in {Expeditions.Place(
				chain
			)}. Check the catch odds for your count.`,
			"good"
		)
	end
	return finished
end

-- Re-reads absolute steps (Mutation Index cells) and pays every step already met, in order.
local function settleChain(player: Player, profile: Profile, chain: ChainDef): boolean
	if not Expeditions.IsOpen(chain, tideLevel(profile)) then
		return false
	end
	local changed = false
	while true do
		local entry = entryFor(profile, chain)
		local step = chain.steps[entry.step]
		if not step then
			break
		end
		if step.kind == "MutationCells" then
			local cells = Expeditions.CellsIn(profile.indexStats, chain.biome)
			if cells ~= entry.progress then
				entry.progress = cells
				changed = true
			end
		end
		if entry.progress < step.goal then
			break
		end
		completeStep(player, profile, chain, entry.step)
		changed = true
	end
	return changed
end

local function onCatch(player: Player, profile: Profile, context: { [string]: any }): boolean
	local chain = Expeditions.ForBiome(context.biome)
	if not chain or not Expeditions.IsOpen(chain, tideLevel(profile)) then
		return false
	end
	local entry = entryFor(profile, chain)
	local step = chain.steps[entry.step]
	if step and step.kind == "Catch" then
		local env: Expeditions.CatchEnv = {
			weather = WeatherService.GetWeather(),
			night = WeatherService.IsNight(),
		}
		if Expeditions.StepMatches(chain, step, context, env) then
			entry.progress = math.min(step.goal, entry.progress + 1)
		end
	end
	-- IndexService's Catch listener (registered earlier) has already updated indexStats.
	settleChain(player, profile, chain)
	return true
end

local function onEvent(player: Player, name: string, _amount: number, context: { [string]: any })
	if name ~= "Catch" and name ~= "Cast" and name ~= "ReelResult" then
		return
	end
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local biome = context.biome
	if type(biome) ~= "string" then
		return
	end
	if name == "Catch" then
		if onCatch(player, profile, context) then
			DataService.MarkDirty(player)
		end
	elseif name == "Cast" then
		local status = Expeditions.PityStatus(profile.expeditions, profile.secretPity, biome :: Biome)
		if status.owned then
			profile.secretPity[biome :: Biome] = math.min(status.threshold, status.casts + 1)
			DataService.MarkDirty(player)
		end
		if context.secretPity == true then
			GameEvents.Fire(player, "SecretPity", 1, { biome = biome })
		end
	elseif name == "ReelResult" then
		if context.rarity == "Secret" and context.outcome == "Caught" and profile.secretPity[biome :: Biome] then
			profile.secretPity[biome :: Biome] = 0
			DataService.MarkDirty(player)
		end
	end
end

-- True when the player's next cast in `biome` is guaranteed a Secret bite (the Secret Compass).
function ExpeditionService.SecretPityReady(player: Player, biome: Biome): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	return Expeditions.PityStatus(profile.expeditions, profile.secretPity, biome).ready
end

-- QA: set the player's pity counter for `biome` (validated casts since the last landed Secret).
-- In Studio, a player without that water's Compass also gets the chain marked finished (no
-- rewards paid) so the guaranteed bite can be tested; on a live server only the counter changes.
function ExpeditionService.DevSetSecretPity(player: Player, biome: Biome, casts: number): (boolean, string)
	local profile = DataService.Get(player)
	if not profile then
		return false, "Profile not loaded."
	end
	local chain = Expeditions.ForBiome(biome)
	local note = ""
	if chain and not Expeditions.IsFinished(profile.expeditions, chain.id) then
		if RunService:IsStudio() then
			profile.expeditions[chain.id] = { step = Expeditions.StepCount + 1, progress = 0 }
			note = ` Studio: {chain.name} marked finished (no rewards) so the Compass counts.`
		else
			note = ` No Secret Compass in {biome} yet ({chain.name} unfinished), so it is not read.`
		end
	end
	local threshold = Creatures.SecretPity.CastsPerWater
	profile.secretPity[biome] = math.min(casts, threshold)
	DataService.MarkDirty(player)
	return true,
		`Secret pity for {biome} set to {profile.secretPity[biome]} of {threshold} (the cast after {threshold - 1} is guaranteed).{note}`
end

function ExpeditionService.Init()
	GameEvents.On(onEvent)
	-- Cells filled before an update (or before the chain reached its cells step) settle on join.
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		local changed = false
		for _, chain in Expeditions.Chains do
			if settleChain(player, profile, chain) then
				changed = true
			end
		end
		if changed then
			DataService.MarkDirty(player)
		end
	end)
end

function ExpeditionService.Start() end

return ExpeditionService
