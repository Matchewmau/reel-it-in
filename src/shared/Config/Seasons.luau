--!strict
-- Seasonal species: a published, repeating UTC schedule (improvement plan 3.2).
--
-- A rotating species can be hooked only while it is "in season". The schedule is a pure
-- function of UTC time, so the server roll (Creatures.RollSpecies, os.time()) and the
-- Index countdown on the client (workspace:GetServerTimeNow()) always agree, and the
-- return date the Index shows is exactly when the species comes back.
--
-- Rules (plan 3.2: "never permanently unobtainable"):
--   * every rotation repeats forever with a fixed period; nothing is ever retired;
--   * a rotating species is never out for longer than `MaxOffSeconds` (one week), so
--     every Fish Index milestone stays reachable within a week of play;
--   * a rotating species always has a non-rotating species in its biome + rarity pool,
--     so a roll of its tier never comes up empty (asserted in Creatures.luau).
--
-- The two current rotations are offset by one week, so exactly one seasonal species is
-- in the water at any time, and the week boundary is the weekly update slot
-- (LiveEvents.DefaultSchedule: Saturday 14:00 UTC), so "a new seasonal arrives"
-- lands with the update beat instead of at a random hour.

local Seasons = {}

export type Rotation = {
	speciesId: string,
	season: string, -- shown in the Index, e.g. "Spawning Run"
	periodSeconds: number, -- one full cycle (in + out)
	inSeasonSeconds: number, -- how long each visit lasts
	offsetSeconds: number, -- shifts the cycle relative to Seasons.Anchor
}

export type Status = {
	inSeason: boolean,
	changesAt: number, -- UTC epoch seconds when it leaves (in season) or returns (out)
	season: string,
}

local DAY = 24 * 60 * 60
local WEEK = 7 * DAY

-- 2026-01-03 14:00:00 UTC, a Saturday at the weekly update slot. Every cycle is counted
-- from here; changing it moves every published date, so treat it as fixed.
Seasons.Anchor = 1_767_448_800

-- Longest a rotating species may be out of the water (checked below).
Seasons.MaxOffSeconds = WEEK

local ROTATIONS: { Rotation } = {
	{
		-- Freshwater Rare. In on even weeks from the anchor.
		speciesId = "BrambleSturgeon",
		season = "Spawning Run",
		periodSeconds = 2 * WEEK,
		inSeasonSeconds = WEEK,
		offsetSeconds = 0,
	},
	{
		-- Saltwater Epic. In on odd weeks, so one seasonal is always in.
		speciesId = "AuroraJelly",
		season = "Aurora Bloom",
		periodSeconds = 2 * WEEK,
		inSeasonSeconds = WEEK,
		offsetSeconds = WEEK,
	},
}

Seasons.List = ROTATIONS
local bySpecies: { [string]: Rotation } = {}
for _, rotation in ROTATIONS do
	assert(bySpecies[rotation.speciesId] == nil, `Duplicate rotation for {rotation.speciesId}`)
	assert(
		rotation.inSeasonSeconds > 0 and rotation.inSeasonSeconds < rotation.periodSeconds,
		`{rotation.speciesId}: in-season time must be inside the period`
	)
	assert(
		rotation.periodSeconds - rotation.inSeasonSeconds <= Seasons.MaxOffSeconds,
		`{rotation.speciesId}: out of season longer than Seasons.MaxOffSeconds`
	)
	bySpecies[rotation.speciesId] = rotation
end

function Seasons.Get(speciesId: string): Rotation?
	return bySpecies[speciesId]
end

function Seasons.IsRotating(speciesId: string): boolean
	return bySpecies[speciesId] ~= nil
end

-- Where `now` falls in the rotation's cycle (0 <= phase < period).
local function phaseOf(rotation: Rotation, now: number): number
	return (now - Seasons.Anchor - rotation.offsetSeconds) % rotation.periodSeconds
end

-- True for every non-rotating species; for a rotating one, whether it is in the water now.
function Seasons.IsInSeason(speciesId: string, now: number): boolean
	local rotation = bySpecies[speciesId]
	if not rotation then
		return true
	end
	return phaseOf(rotation, now) < rotation.inSeasonSeconds
end

-- Nil for non-rotating species.
function Seasons.GetStatus(speciesId: string, now: number): Status?
	local rotation = bySpecies[speciesId]
	if not rotation then
		return nil
	end
	local phase = phaseOf(rotation, now)
	local inSeason = phase < rotation.inSeasonSeconds
	local remaining = if inSeason then rotation.inSeasonSeconds - phase else rotation.periodSeconds - phase
	return { inSeason = inSeason, changesAt = now + remaining, season = rotation.season }
end

-- "3d 4h", "5h 12m", "12m" (rounded up so it never reads 0 before the change).
function Seasons.FormatRemaining(seconds: number): string
	local minutes = math.max(1, math.ceil(seconds / 60))
	local days = minutes // (24 * 60)
	local hours = (minutes // 60) % 24
	local mins = minutes % 60
	if days > 0 then
		return `{days}d {hours}h`
	elseif hours > 0 then
		return `{hours}h {mins}m`
	end
	return `{mins}m`
end

-- Short status for the Index, e.g. "In season · leaves in 3d 4h" / "Returns in 5d 2h".
-- Empty for non-rotating species.
function Seasons.Describe(speciesId: string, now: number): string
	local status = Seasons.GetStatus(speciesId, now)
	if not status then
		return ""
	end
	local left = Seasons.FormatRemaining(status.changesAt - now)
	return if status.inSeason then `In season · leaves in {left}` else `Returns in {left}`
end

return Seasons
