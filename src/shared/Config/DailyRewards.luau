--!strict
-- 7-day escalating Daily Login Streak ladder (Phase 3B retention loop).
--
-- Gold rewards scale as max(flatGold, floor(pondIncome * incomeSeconds)) so
-- Day 1-7 stay exciting from minute 1 through endgame. Cooldown aligns with
-- UTC day boundaries (matching QuestService) with a 48-hour grace window before
-- a streak resets to Day 1.

local Baits = require(script.Parent.Baits)

export type BaitGrant = {
	id: string,
	amount: number,
}

export type DayReward = {
	day: number,
	flatGold: number,
	incomeSeconds: number,
	bait: BaitGrant?,
	freeRodPull: boolean?,
}

local DailyRewards = {}

DailyRewards.CooldownSeconds = 86_400 -- 1 UTC day (24h)
DailyRewards.StreakGraceSeconds = 172_800 -- 48h grace window before streak resets

-- Escalating 7-day ladder: flat floors sized against early-game milestones,
-- pond-income multipliers keep endgame claims rewarding, and Day 7 grants a
-- Free Rod Gacha Pull, worth the player's current Gold pull price (Rods.GetPullCost; free
-- pulls never raise it) plus pity progress.
DailyRewards.Days = {
	{
		day = 1,
		flatGold = 2_500,
		incomeSeconds = 45,
	},
	{
		day = 2,
		flatGold = 4_000,
		incomeSeconds = 60,
		bait = { id = "GlowingFirefly", amount = 3 },
	},
	{
		day = 3,
		flatGold = 6_000,
		incomeSeconds = 90,
	},
	{
		day = 4,
		flatGold = 8_000,
		incomeSeconds = 120,
		bait = { id = "SquidInkCapsule", amount = 3 },
	},
	{
		day = 5,
		flatGold = 12_000,
		incomeSeconds = 150,
	},
	{
		day = 6,
		flatGold = 15_000,
		incomeSeconds = 180,
		bait = { id = "StarlightRoe", amount = 1 },
	},
	{
		day = 7,
		flatGold = 20_000,
		incomeSeconds = 240,
		freeRodPull = true,
	},
} :: { DayReward }

assert(#DailyRewards.Days == 7, "DailyRewards.Days must have exactly 7 days")
for index, def in DailyRewards.Days do
	assert(def.day == index, `DailyRewards day mismatch at index {index}`)
	assert(def.flatGold > 0 and def.incomeSeconds >= 0, `Invalid gold tuning on day {index}`)
	if def.bait then
		assert(Baits.Get(def.bait.id) ~= nil, `Unknown bait "{def.bait.id}" on daily reward day {index}`)
		assert(def.bait.amount >= 1, `Invalid bait amount on daily reward day {index}`)
	end
end

function DailyRewards.GetDay(day: number): DayReward?
	return DailyRewards.Days[day]
end

function DailyRewards.ComputeGold(reward: DayReward, pondIncome: number): number
	local scaled = math.floor(math.max(0, pondIncome) * reward.incomeSeconds)
	return math.max(reward.flatGold, scaled)
end

-- Returns (canClaim, effectiveStreak, nextClaimAt).
-- `effectiveStreak` is 0 if the player has never claimed or missed the 48h grace window.
function DailyRewards.GetStatus(streak: number, lastClaimAt: number, now: number): (boolean, number, number)
	local clampedStreak = math.clamp(math.floor(streak), 0, #DailyRewards.Days)
	if lastClaimAt <= 0 then
		return true, 0, 0
	end

	local today = now // DailyRewards.CooldownSeconds
	local lastDay = lastClaimAt // DailyRewards.CooldownSeconds
	if today <= lastDay then
		return false, clampedStreak, (lastDay + 1) * DailyRewards.CooldownSeconds
	end

	local elapsed = now - lastClaimAt
	if elapsed > DailyRewards.StreakGraceSeconds then
		return true, 0, 0
	end
	return true, clampedStreak, 0
end

return DailyRewards
