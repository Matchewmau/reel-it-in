--!strict
-- Forgiving daily login ladder (Phase 2.6; tunables and rationale in
-- Config/DailyRewards.luau).
--
-- Owns the ClaimDailyReward RemoteFunction and attaches the `daily` view to each
-- player's StateSync snapshot. One claim per UTC day; the ladder position never resets
-- (a missed day just pauses it) and keeps climbing past Day 7 in repeating weeks.
-- Gold scales with pond income (flat early-game floors) and the live Gold multiplier;
-- Day 7 of every week is a Captain's Chest of premium bait.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DailyRewards = require(Shared.Config.DailyRewards)
local Baits = require(Shared.Config.Baits)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

local MAX_BAIT_STACK = 9999
local PREVIEW_DAYS = 7

local DailyRewardService = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

local function baitText(bait: DailyRewards.BaitGrant): string
	local baitDef = Baits.Get(bait.id)
	return `{bait.amount}x {if baitDef then baitDef.name else bait.id}`
end

-- Gold shown in the preview is before the live multiplier (which may change before
-- the day is claimed); the view carries the multiplier separately.
local function previewFor(ladderDay: number, pondIncome: number): Types.DailyRewardPreview
	local reward = DailyRewards.GetReward(ladderDay)
	local gold = DailyRewards.ComputeGold(reward, pondIncome)
	local parts: { string } = { `{Format.Number(gold)} Gold` }
	local baits: { { id: string, amount: number } } = {}
	for _, bait in reward.baits do
		table.insert(parts, baitText(bait))
		table.insert(baits, { id = bait.id, amount = bait.amount })
	end
	local first = reward.baits[1]
	return {
		day = reward.ladderDay,
		gold = gold,
		baitId = if first then first.id else nil,
		baitAmount = if first then first.amount else nil,
		freeRodPull = nil,
		label = table.concat(parts, " + "),
		week = reward.week,
		weekDay = reward.weekDay,
		title = reward.title,
		baits = baits,
	}
end

local function buildRewardPreview(claimedDays: number, pondIncome: number): { Types.DailyRewardPreview }
	local preview: { Types.DailyRewardPreview } = {}
	for offset = 1, PREVIEW_DAYS do
		table.insert(preview, previewFor(claimedDays + offset, pondIncome))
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
	local canClaim, claimedDays, nextClaimAt =
		DailyRewards.GetStatus(profile.daily.streak, profile.daily.lastClaimAt, now)
	if not canClaim then
		return fail(`Already claimed today! Come back in {Format.Duration(nextClaimAt - now)}.`)
	end

	local ladderDay = claimedDays + 1
	local reward = DailyRewards.GetReward(ladderDay)

	-- Commit ladder state before granting rewards so re-entrancy cannot double-claim.
	profile.daily.streak = ladderDay
	profile.daily.lastClaimAt = now
	profile.daily.ladderVersion = DailyRewards.LadderVersion

	local gold = LiveConfigService.ScaleGold(DailyRewards.ComputeGold(reward, PondService.GetIncome(player)))
	DataService.AddGold(player, gold)

	local summaryParts: { string } = { `{Format.Number(gold)} Gold` }
	local granted: { { id: string, amount: number } } = {}
	for _, bait in reward.baits do
		if Baits.Get(bait.id) then
			profile.baits[bait.id] = math.min(MAX_BAIT_STACK, (profile.baits[bait.id] or 0) + bait.amount)
			table.insert(summaryParts, baitText(bait))
			table.insert(granted, { id = bait.id, amount = bait.amount })
		end
	end

	DataService.MarkDirty(player)
	local first = granted[1]
	-- Amount = day of the week (1-7), so AnalyticsBridge's "DailyDay_<n>" SKUs stay a
	-- fixed set of seven now that the ladder no longer wraps; the ladder day rides in
	-- the context.
	GameEvents.Fire(player, "DailyClaim", reward.weekDay, {
		gold = gold,
		baitId = if first then first.id else nil,
		ladderDay = ladderDay,
		week = reward.week,
	})
	local title = if reward.title then ` {reward.title}` else ""
	Net.Event("Notify")
		:FireClient(player, `Day {ladderDay}{title} claimed: {table.concat(summaryParts, " + ")}!`, "good")

	return {
		ok = true,
		streak = ladderDay,
		day = ladderDay,
		week = reward.week,
		weekDay = reward.weekDay,
		weekScale = reward.weekScale,
		title = reward.title,
		gold = gold,
		bait = first,
		baits = granted,
		freeRodPull = false,
	}
end

function DailyRewardService.Init()
	Net.Handle("ClaimDailyReward", handleClaimDailyReward)

	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if not profile then
			return
		end
		local now = os.time()
		local canClaim, claimedDays, nextClaimAt =
			DailyRewards.GetStatus(profile.daily.streak, profile.daily.lastClaimAt, now)
		local view: Types.DailyView = {
			streak = claimedDays,
			canClaim = canClaim,
			nextClaimAt = nextClaimAt,
			rewardPreview = buildRewardPreview(claimedDays, PondService.GetIncome(player)),
			nextIn = if canClaim then 0 else math.max(0, nextClaimAt - now),
			nextDay = claimedDays + 1,
			goldMultiplier = LiveConfigService.GetGoldMultiplier(),
		}
		snapshot.daily = view
	end)
end

function DailyRewardService.Start() end

return DailyRewardService
