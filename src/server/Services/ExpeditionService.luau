--!strict
-- F5 Expeditions (retention build plan, Group C): one long quest chain per water, ending in a
-- title and the Secret Compass (Secret bad-luck protection for that water).
--
-- Step 0 stub (2026-12-19): every hook returns its neutral value, so the game plays exactly as
-- before. Group C fills this file (chains from Config/Expeditions, GameEvents listeners, the
-- pity counter in profile.secretPity) without touching its callers.
--
-- Callers (do not change the signatures without changing them):
--   * FishingService.BuildRollContext (every cast and GetCatchOdds):
--     factors.secretPityReady = ExpeditionService.SecretPityReady(player, biome)
--     Creatures.ComposeRollContext reads the flag (Group C wires it there).
--   * DevService "SetSecretPity" (Studio DevCommand and `/admin secretpity <biome> <n>`):
--     ExpeditionService.DevSetSecretPity.
-- Events FishingService already fires for the counter: Cast { biome, secretPity } for every
-- validated cast, and ReelResult { rarity, outcome, biome } once per bite (a Secret bite included).
-- Hard rule: this module must never require FishingService (FishingService requires it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local DataService = require(script.Parent.DataService)

type Biome = Types.Biome

local ExpeditionService = {}

-- True when the player's next cast in `biome` is guaranteed a Secret bite (the Secret Compass).
function ExpeditionService.SecretPityReady(_player: Player, _biome: Biome): boolean
	return false
end

-- QA: set the player's pity counter for `biome` (validated casts since the last Secret bite).
-- Returns (ok, message for the tester). The stub only writes the saved counter; nothing reads it
-- until Group C builds the pity.
function ExpeditionService.DevSetSecretPity(player: Player, biome: Biome, casts: number): (boolean, string)
	local profile = DataService.Get(player)
	if not profile then
		return false, "Profile not loaded."
	end
	profile.secretPity[biome] = casts
	DataService.MarkDirty(player)
	return true, `Secret pity for {biome} set to {casts} (not read until Expeditions are built).`
end

function ExpeditionService.Init() end

function ExpeditionService.Start() end

return ExpeditionService
