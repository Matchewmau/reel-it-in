--!strict
-- F4 Shoal Runs (retention build plan, Group A): forecast, zone-local server events with a
-- shared goal. Bites come sooner inside a running shoal; odds never change.
--
-- Step 0 stub (2026-12-19): every hook returns its neutral value, so the game plays exactly as
-- before. Group A fills this file (schedule, Workspace attributes ShoalZone / ShoalEndsAt /
-- ShoalNext / ShoalNextAt / ShoalProgress / ShoalGoal, payout) without touching its callers.
--
-- Callers (do not change the signatures without changing them):
--   * FishingService (cast): biteDelay *= ShoalService.BiteDelayScale(player, zoneName)
--     zoneName = the Workspace.Map.FishingZones part the player cast from (nil with no map).
--     The result must be a finite number > 0; anything else is treated as 1.
--   * DevService "StartShoal" (Studio DevCommand and `/admin shoal <zone>`): ShoalService.DevStart.
-- Hard rule: this module must never require FishingService (FishingService requires it).

local ShoalService = {}

-- Multiplier on the cast's bite delay for `player` casting in `zoneName`. 1 = no shoal.
function ShoalService.BiteDelayScale(_player: Player, _zoneName: string?): number
	return 1
end

-- QA: start a shoal in the named fishing zone now. Returns (ok, message for the tester).
function ShoalService.DevStart(_zoneName: string): (boolean, string)
	return false, "Shoal Runs are not built yet."
end

function ShoalService.Init() end

function ShoalService.Start() end

return ShoalService
