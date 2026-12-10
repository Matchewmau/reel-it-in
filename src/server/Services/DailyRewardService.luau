--!strict
-- 7-day Daily Login Streak rewards (Phase 3B retention).
--
-- Owns the ClaimDailyReward RemoteFunction and attaches the `daily` view to
-- each player's StateSync snapshot. Gold rewards scale with current pond income
-- (with flat early-game floors); Day 7 awards a Free Rod Gacha Pull.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DailyRewards = require(Shared.Config.DailyRewards)
local Baits = require(Shared.Config.Baits)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local GachaService = require(script.Parent.GachaService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

local MAX_BAIT_STACK = 9999

local DailyRewardService = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

local function buildRewardPreview(pondIncome: number): { Types.DailyRewardPreview }
	local preview: { Types.DailyRewardPreview } = {}
	for _, def in DailyRewards.Days do
		local gold = DailyRewards.ComputeGold(def, pondIncome)
		local parts: { string } = { `{Format.Number(gold)} Gold` }
		local baitId: string? = nil
		local baitAmount: number? = nil
		if def.bait then
			baitId = def.bait.id
			baitAmount = def.bait.amount
			local baitDef = Baits.Get(def.bait.id)
			local baitName = if baitDef then baitDef.name else def.bait.id
			table.insert(parts, `{def.bait.amount}x {baitName}`)
		end
		if def.freeRodPull then
			table.insert(parts, "Free Rod Pull")
		end
		table.insert(preview, {
			day = def.day,
			gold = gold,
			baitId = baitId,
			baitAmount = baitAmount,
			freeRodPull = def.freeRodPull,
			label = table.concat(parts, " + "),
		})
	end
	return preview
end

local function handleClaimDailyReward(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "ClaimDailyReward", 1.0) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end

	local now = os.time()
	local canClaim, effectiveStreak, nextClaimAt =
		DailyRewards.GetStatus(profile.daily.streak, profile.daily.lastClaimAt, now)
	if not canClaim then
		return fail(`Already claimed today! Come back in {Format.Duration(nextClaimAt - now)}.`)
	end

	local newStreak = (effectiveStreak % #DailyRewards.Days) + 1
	local def = DailyRewards.GetDay(newStreak)
	assert(def, "DailyRewards missing day definition")

	-- Commit streak state before granting rewards so re-entrancy cannot double-claim.
	profile.daily.streak = newStreak
	profile.daily.lastClaimAt = now

	local gold = DailyRewards.ComputeGold(def, PondService.GetIncome(player))
	DataService.AddGold(player, gold)

	local summaryParts: { string } = { `{Format.Number(gold)} Gold` }
	if def.bait then
		local baitDef = Baits.Get(def.bait.id)
		if baitDef then
			profile.baits[def.bait.id] = math.min(MAX_BAIT_STACK, (profile.baits[def.bait.id] or 0) + def.bait.amount)
			table.insert(summaryParts, `{def.bait.amount}x {baitDef.name}`)
		end
	end

	local pullResults: { GachaService.PullResult }? = nil
	if def.freeRodPull then
		pullResults = GachaService.GrantFreeRodPull(player)
		table.insert(summaryParts, "Free Rod Pull")
	end

	DataService.MarkDirty(player)
	GameEvents.Fire(player, "DailyClaim", newStreak, {
		gold = gold,
		baitId = if def.bait then def.bait.id else nil,
		freeRodPull = def.freeRodPull == true,
	})
	Net.Event("Notify")
		:FireClient(player, `Day {newStreak} Daily Reward claimed: {table.concat(summaryParts, " + ")}!`, "good")

	return {
		ok = true,
		streak = newStreak,
		gold = gold,
		bait = def.bait,
		freeRodPull = def.freeRodPull == true,
		pullResults = pullResults,
	}
end

function DailyRewardService.Init()
	Net.Handle("ClaimDailyReward", handleClaimDailyReward)

	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if not profile then
			return
		end
		local canClaim, effectiveStreak, nextClaimAt =
			DailyRewards.GetStatus(profile.daily.streak, profile.daily.lastClaimAt, os.time())
		snapshot.daily = {
			streak = effectiveStreak,
			canClaim = canClaim,
			nextClaimAt = nextClaimAt,
			rewardPreview = buildRewardPreview(PondService.GetIncome(player)),
		}
	end)
end

function DailyRewardService.Start() end

return DailyRewardService
