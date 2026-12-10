--!strict
-- Forgiving daily login ladder (Phase 2.6, reports/Reel It In improvement plan.md).
--
-- One claim per UTC day (matching QuestService). The ladder position is the number of
-- days a player has claimed, and it NEVER resets: a missed day just doesn't advance it
-- (was: the streak reset to Day 1 after a 48-hour grace window, and wrapped after
-- Day 7). Losing a streak is the "having to" play pattern that predicts tension rather
-- than enjoyment (Przybylski et al. 2009), so the ladder pauses instead.
--
-- The ladder is a repeating 7-day week. Week 1 is the old ladder; every later week
-- repeats it with Gold scaled by WeekScale (+10% per week, capped at +50% from week 6
-- on), so loyal players keep climbing gently instead of wrapping back to Day 1.
-- Gold pays max(flatGold, pondIncome x incomeSeconds), both scaled by the week, then the
-- live Gold multiplier (LiveConfigService.ScaleGold).
--
-- Day 7 used to grant a Free Rod Gacha Pull. It now grants a Captain's Chest: one
-- Merchant bundle of each premium bait plus the week's biggest Gold. A pull is a lottery
-- ticket worth one Gold pull price and wrapped the week in gambling; the chest is a
-- known, always-useful reward (no luck boost, nothing Robux-bought).
--
-- Sim (tools/sim/economy.luau, "Daily login ladder"): 28 consecutive claims pay
-- ~10% of the pond income a player earns in 28 median 25-minute sessions (target
-- 5-12%), and a whole week of flat floors stays below the first Gold slot price.

local Baits = require(script.Parent.Baits)

export type BaitGrant = {
	id: string,
	amount: number,
}

export type DayReward = {
	day: number, -- day of the week, 1-7
	flatGold: number,
	incomeSeconds: number,
	baits: { BaitGrant }?,
	title: string?, -- shown on the HUD for special days
}

-- One ladder day resolved for a given ladder position (week scaling applied).
export type LadderReward = {
	ladderDay: number, -- 1, 2, 3, ... (never resets)
	week: number, -- 1, 2, 3, ...
	weekDay: number, -- 1-7
	weekScale: number,
	flatGold: number,
	incomeSeconds: number,
	baits: { BaitGrant },
	title: string?,
}

local DailyRewards = {}

DailyRewards.CooldownSeconds = 86_400 -- 1 UTC day (24h)
-- (was StreakGraceSeconds = 172_800: the 48h grace window before a reset. Removed.)

-- Ladder version stored on the profile (profile.daily.ladderVersion). Version 1 saves
-- (no field) held a 0-7 streak that wrapped; DataService migrates them by keeping their
-- position, so nobody loses progress to the change.
DailyRewards.LadderVersion = 2

-- The repeating week. Flat floors are sized against early-game milestones; income
-- seconds keep claims meaningful later (unchanged from the first pass except Day 7).
DailyRewards.Week = {
	{ day = 1, flatGold = 2_500, incomeSeconds = 45 },
	{ day = 2, flatGold = 4_000, incomeSeconds = 60, baits = { { id = "GlowingFirefly", amount = 3 } } },
	{ day = 3, flatGold = 6_000, incomeSeconds = 90 },
	{ day = 4, flatGold = 8_000, incomeSeconds = 120, baits = { { id = "SquidInkCapsule", amount = 3 } } },
	{ day = 5, flatGold = 12_000, incomeSeconds = 150 },
	{ day = 6, flatGold = 15_000, incomeSeconds = 180, baits = { { id = "StarlightRoe", amount = 1 } } },
	{
		day = 7,
		title = "Captain's Chest",
		flatGold = 20_000,
		incomeSeconds = 300, -- was 240 + a Free Rod Pull
		baits = {
			{ id = "GlowingFirefly", amount = 5 }, -- one Merchant bundle (15k Gold)
			{ id = "SquidInkCapsule", amount = 5 }, -- one Merchant bundle (15k Gold)
		},
	},
} :: { DayReward }
DailyRewards.Days = DailyRewards.Week -- old name, kept for readers of the first pass

-- Gold scale per completed week: week w pays 1 + WeekGrowth x (w - 1), capped.
DailyRewards.WeekGrowth = 0.10
DailyRewards.MaxWeekScale = 1.5 -- reached in week 6 (ladder day 36)

assert(#DailyRewards.Week == 7, "DailyRewards.Week must have exactly 7 days")
for index, def in DailyRewards.Week do
	assert(def.day == index, `DailyRewards day mismatch at index {index}`)
	assert(def.flatGold > 0 and def.incomeSeconds >= 0, `Invalid gold tuning on day {index}`)
	local baits = def.baits
	if baits then
		for _, bait in baits do
			assert(Baits.Get(bait.id) ~= nil, `Unknown bait "{bait.id}" on daily reward day {index}`)
			assert(bait.amount >= 1, `Invalid bait amount on daily reward day {index}`)
		end
	end
end

function DailyRewards.WeekScale(week: number): number
	return math.min(DailyRewards.MaxWeekScale, 1 + DailyRewards.WeekGrowth * (math.max(1, week) - 1))
end

-- The reward for ladder day `ladderDay` (1-based; values below 1 read as 1).
function DailyRewards.GetReward(ladderDay: number): LadderReward
	local day = math.max(1, math.floor(ladderDay))
	local week = (day - 1) // 7 + 1
	local weekDay = (day - 1) % 7 + 1
	local def = DailyRewards.Week[weekDay]
	local scale = DailyRewards.WeekScale(week)
	return {
		ladderDay = day,
		week = week,
		weekDay = weekDay,
		weekScale = scale,
		flatGold = math.floor(def.flatGold * scale),
		incomeSeconds = def.incomeSeconds * scale,
		baits = table.clone(def.baits or {}),
		title = def.title,
	}
end

-- Gold before the live multiplier: max(flat floor, pond income x income seconds).
function DailyRewards.ComputeGold(reward: LadderReward, pondIncome: number): number
	local scaled = math.floor(math.max(0, pondIncome) * reward.incomeSeconds)
	return math.max(reward.flatGold, scaled)
end

-- Returns (canClaim, claimedDays, nextClaimAt). `claimedDays` never drops: a gap of any
-- length only means the next claim is the next ladder day.
function DailyRewards.GetStatus(claimedDays: number, lastClaimAt: number, now: number): (boolean, number, number)
	local days = if claimedDays == claimedDays then math.max(0, math.floor(claimedDays)) else 0
	if lastClaimAt <= 0 then
		return true, days, 0
	end
	local today = now // DailyRewards.CooldownSeconds
	local lastDay = lastClaimAt // DailyRewards.CooldownSeconds
	if today <= lastDay then
		return false, days, (lastDay + 1) * DailyRewards.CooldownSeconds
	end
	return true, days, 0
end

-- Migrates a version-1 streak (0-7, wrapped at 7, reset after 48h) to a ladder
-- position: the player keeps the day they reached, even if the old rules would have
-- reset it. Returns the ladder position.
function DailyRewards.MigrateStreak(oldStreak: any): number
	if type(oldStreak) ~= "number" or oldStreak ~= oldStreak then
		return 0
	end
	return math.clamp(math.floor(oldStreak), 0, #DailyRewards.Week)
end

return DailyRewards
