--!strict
-- Reel mastery (improvement plan 2.2): the "Perfect" catch, the Perfect combo and
-- the reel assist setting, plus the catch-reveal beats by rarity (plan 2.7).
--
-- Perfect = the fish never left the catch zone from bite to landing. Stardew
-- Valley's Perfect catch raises fish quality without gating the collection on skill
-- (stardewvalleywiki.com/Fishing); this does the same with a small weight bump.
-- There is no sourced data on the retention effect of perfect/combo systems, so the
-- reward is kept deliberately small and bounded, and the numbers are [PLACEHOLDER]
-- until live data exists.
--
-- Authority: the minigame runs on the client, so "perfect" is a client claim. The
-- server (FishingService) only honours it when the reel itself was a valid catch and
-- the reel time is what a never-left-the-zone reel takes: gain only happens inside
-- the zone, so such a reel lasts exactly Settle.Seconds + Rarities.MinReelTime on the
-- client (see Settle below), and the server sees that plus the two network legs. A claim faster than that, or much
-- slower (time was lost outside the zone), is refused. A cheat can still claim a
-- Perfect on a reel it played perfectly by timing alone; the bounded reward is what
-- keeps that harmless.

local Types = require(script.Parent.Parent.Types)
local Creatures = require(script.Parent.Creatures)

type Rarity = Types.Rarity

local ReelMastery = {}

ReelMastery.Perfect = {
	-- Weight bump for a Perfect: +3% on the rolled weight (income scales with
	-- ratio^1.5, so +4.5% income on that one fish). Small enough that rarity, rod
	-- Weight and Colossal rolls stay the big levers; big enough to read on the card.
	WeightBonus = 0.03,
	-- Server plausibility window, in multiples / seconds over Rarities.MinReelTime.
	-- MinTimeFactor >= 1: a Perfect can never be faster than the anti-cheat floor
	-- (the plain catch floor is 0.85x for latency; a Perfect gets no such slack,
	-- because its own client reel time is already the full MinReelTime and the
	-- network only adds to it).
	MinTimeFactor = 1.0,
	-- Seconds a Perfect may arrive after MinReelTime: both network legs plus frame
	-- jitter. 2 s covers a ~1 s ping each way; a reel that spent real time outside
	-- the zone (drain + regain) lands later than this.
	MaxLateSeconds = 2.0,
}

-- Settle (owner request, 2026-12-12): for the first SettleSeconds after a bite the
-- fish marker and the player's catch zone are both pinned to the middle of the
-- meter and the catch bar is frozen (no gain, no drain). Every reel therefore starts
-- inside the zone, so a Perfect (and the combo) is decided by play after the start,
-- not by how far the zone happened to sit from the fish on frame one. After the
-- settle the reel runs exactly as before (BITE_GRACE and all), so an honest reel now
-- lasts SettleSeconds + Rarities.MinReelTime on the client. The plain-catch
-- anti-cheat floor (MinReelTime x 0.85 in FishingService) is unchanged; the Perfect
-- window below moves later by SettleSeconds so legitimate Perfects still pass.
-- 0.5 s: long enough to read "ready" and get a thumb on the button, short enough
-- that it never feels like waiting (a Common reel is ~2 s of fill).
ReelMastery.Settle = {
	Seconds = 0.5,
}

-- Server window, in seconds after the bite, for a claimed Perfect on a reel whose
-- Rarities.MinReelTime is `minReelTime`. A never-left-the-zone reel takes exactly
-- Settle + MinReelTime on the client and the network only adds to it, so the floor
-- is MinReelTime x MinTimeFactor + Settle (never under the anti-cheat floor) and the
-- ceiling allows MaxLateSeconds of network and frame slack on top of that.
function ReelMastery.PerfectWindow(minReelTime: number): (number, number)
	local cfg = ReelMastery.Perfect
	local settle = ReelMastery.Settle.Seconds
	return minReelTime * cfg.MinTimeFactor + settle, minReelTime + settle + cfg.MaxLateSeconds
end

ReelMastery.Combo = {
	-- Each consecutive Perfect after the first adds +1% weight, up to 4 steps (the
	-- 5th Perfect in a row), so a Perfect is worth at most +7% weight (+10.7% income
	-- on that fish). Any lost fish, rejected reel or non-Perfect catch resets it;
	-- cancelling a cast before the bite does not (no fish was involved).
	StepBonus = 0.01,
	MaxBonusSteps = 4,
	-- The counter itself stops at 10 ("x10" on screen): a goal to show off, not a
	-- growing reward. Kept in server memory only; it resets when you leave.
	MaxCount = 10,
}

ReelMastery.Assist = {
	-- PlayerSettings.reelAssist (off by default): for players who find the bar
	-- hard (motor or visual difficulty, small phones). Server-applied when the
	-- Bite is built. None of these touch gainRate / startProgress, so MinReelTime
	-- (and every anti-cheat check) is the same with or without the assist.
	ZoneBonus = 0.25, -- +25% zone width, added to rod + beginner bonus (still capped by Rarities.MaxZoneSize)
	FishSpeedScale = 0.75, -- marker moves 25% slower
	DrainScale = 0.75, -- progress drains 25% slower outside the zone
	PersonalityCalm = 0.5, -- species personality shown at half strength
	-- Perfect is still possible with the assist, and still counts for the combo,
	-- but pays half the weight bump: the assist makes staying in the zone easier.
	RewardScale = 0.5,
}

-- Fractional weight bump for a Perfect at this combo count (1 = first Perfect).
function ReelMastery.PerfectBonus(combo: number, assisted: boolean): number
	local steps = math.clamp(math.floor(combo) - 1, 0, ReelMastery.Combo.MaxBonusSteps)
	local bonus = ReelMastery.Perfect.WeightBonus + steps * ReelMastery.Combo.StepBonus
	return if assisted then bonus * ReelMastery.Assist.RewardScale else bonus
end

-- Largest bonus any Perfect can pay (for tests and the sims).
function ReelMastery.MaxPerfectBonus(): number
	return ReelMastery.PerfectBonus(ReelMastery.Combo.MaxBonusSteps + 1, false)
end

-- Weight ratio after a Perfect bump. A normal fish never crosses Creatures.Weight.
-- MaxRatio (6.0x), so a Perfect can't make it look Colossal (7.0x+); a Colossal stays
-- under ColossalMaxRatio.
function ReelMastery.ApplyPerfectRatio(ratio: number, colossal: boolean, bonus: number): number
	local cfg = Creatures.Weight
	local cap = if colossal then cfg.ColossalMaxRatio else cfg.MaxRatio
	return math.min(ratio * (1 + math.max(bonus, 0)), math.max(ratio, cap))
end

-- Next combo count after a Perfect.
function ReelMastery.NextCombo(combo: number): number
	return math.min(math.max(combo, 0) + 1, ReelMastery.Combo.MaxCount)
end

-- Catch reveal (plan 2.7) -----------------------------------------------------------
-- Commons stay quick (the card is up at the end of the 0.8 s leap and casting again
-- dismisses it at once); each tier above adds a beat. Sounds are existing
-- Config/Audio.luau events, picked so the sting never repeats the sound id of the
-- rarity's own catch sound (several events share ids). `pause` is extra seconds before the card slides in;
-- `flash` is the screen flash alpha (0 = none); `bursts` is how many blocky VFX
-- bursts fire around the player; `confetti` is card confetti flecks; `hold` is how
-- long an unattended card stays up.

export type RevealBeat = {
	pause: number,
	flash: number,
	fovPunch: number,
	trauma: number,
	bursts: number,
	cubes: number, -- voxel shards per burst (Effects.VoxelBurst); halved on Low VFX
	confetti: number,
	glowPulse: boolean, -- rarity glow pulses behind the specimen while the card is up
	buildup: string?, -- sound under the pause
	sting: string?, -- extra sting as the card lands (on top of the rarity catch sound)
	stingVolume: number,
	stingPitch: number,
	hold: number,
}

local function beat(def: RevealBeat): RevealBeat
	return def
end

local REVEAL: { [Rarity]: RevealBeat } = {
	Common = beat({
		pause = 0,
		flash = 0,
		fovPunch = 0,
		trauma = 0,
		bursts = 0,
		cubes = 0,
		confetti = 0,
		glowPulse = false,
		buildup = nil,
		sting = nil,
		stingVolume = 0,
		stingPitch = 1,
		hold = 4,
	}),
	Uncommon = beat({
		pause = 0,
		flash = 0,
		fovPunch = 0,
		trauma = 0,
		bursts = 0,
		cubes = 0,
		confetti = 6,
		glowPulse = false,
		buildup = nil,
		sting = nil,
		stingVolume = 0,
		stingPitch = 1,
		hold = 5,
	}),
	Rare = beat({
		pause = 0.15,
		flash = 0.12,
		fovPunch = 3,
		trauma = 0.12,
		bursts = 1,
		cubes = 10,
		confetti = 20,
		glowPulse = false,
		buildup = nil,
		sting = "CoinGain",
		stingVolume = 0.7,
		stingPitch = 1,
		hold = 6,
	}),
	Epic = beat({
		pause = 0.3,
		flash = 0.22,
		fovPunch = 6,
		trauma = 0.2,
		bursts = 2,
		cubes = 12,
		confetti = 24,
		glowPulse = true,
		buildup = nil, -- GachaTease would repeat CatchEpic's sound id
		sting = "GachaBurst",
		stingVolume = 0.6,
		stingPitch = 1,
		hold = 7,
	}),
	Legendary = beat({
		pause = 0.45,
		flash = 0.3,
		fovPunch = 8,
		trauma = 0.28,
		bursts = 3,
		cubes = 14,
		confetti = 30,
		glowPulse = true,
		buildup = "GachaBuildup",
		sting = "GachaBurst",
		stingVolume = 0.85,
		stingPitch = 1,
		hold = 8,
	}),
	Mythic = beat({
		pause = 0.7,
		flash = 0.4,
		fovPunch = 10,
		trauma = 0.38,
		bursts = 4,
		cubes = 16,
		confetti = 40,
		glowPulse = true,
		buildup = "GachaBuildup",
		sting = "GachaBurst", -- GachaReveal shares CatchCommon's sound id: too small for a Mythic
		stingVolume = 1,
		stingPitch = 0.88, -- a deeper, heavier hit than the Legendary sting
		hold = 10,
	}),
}

-- A Colossal of any rarity reveals at least like this tier. (A typed local: a
-- union-typed table field would widen to string.)
local COLOSSAL_FLOOR: Rarity = "Legendary"

function ReelMastery.Reveal(rarity: Rarity, colossal: boolean): RevealBeat
	local own = REVEAL[rarity]
	if not colossal then
		return own
	end
	local floorBeat = REVEAL[COLOSSAL_FLOOR]
	return if own.pause >= floorBeat.pause then own else floorBeat
end

-- "PERFECT!" stamp timing (client).
ReelMastery.PerfectStamp = {
	Time = 0.9, -- seconds on screen; short so the next cast is one tap away
	Sound = "QuestComplete",
	Volume = 0.55,
	ComboPitchStep = 0.04, -- each combo step raises the stamp's pitch a little
}

return ReelMastery
