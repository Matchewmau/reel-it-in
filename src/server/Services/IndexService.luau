--!strict
-- Fish Index (Bestiary) tracking, completion milestone claims, and permanent luck bonuses.
--
-- Subscribes to server GameEvents ("Catch") to record per-species catch count,
-- personal best weight, and discovered mutations. Exposes `ClaimIndexReward`
-- and appends `snapshot.index` to every player's StateSync snapshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)
local IndexRewards = require(Shared.Config.IndexRewards)

local DataService = require(script.Parent.DataService)
local GachaService = require(script.Parent.GachaService)
local PondService = require(script.Parent.PondService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

local MAX_BAIT_STACK = 9999

local IndexService = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Sum of permanent luck bonuses from all claimed Fish Index milestones (up to +0.20).
function IndexService.GetPermanentLuckBonus(player: Player): number
	local profile = DataService.Get(player)
	if not profile then
		return 0
	end
	local bonus = 0
	for _, def in IndexRewards.Milestones do
		if profile.claimedIndexRewards[def.id] == true then
			bonus += def.reward.luckBonus
		end
	end
	return bonus
end

local function buildIndexView(player: Player, profile: Profile): Types.IndexView
	local discoveredCount = 0
	local speciesViews: { [string]: Types.IndexSpeciesView } = {}
	for _, species in Creatures.List do
		local isDiscovered = profile.discovered[species.id] == true
		if isDiscovered then
			discoveredCount += 1
		end
		local stat = profile.indexStats[species.id]
		local mutations: { [string]: boolean } = {}
		if stat and type(stat.mutations) == "table" then
			for mutationId, seen in stat.mutations do
				if seen then
					mutations[mutationId] = true
				end
			end
		end
		speciesViews[species.id] = {
			discovered = isDiscovered,
			count = if stat then stat.count elseif isDiscovered then 1 else 0,
			bestWeight = if stat then stat.bestWeight else 0,
			mutations = mutations,
		}
	end

	local milestones: { Types.IndexMilestoneView } = {}
	for _, def in IndexRewards.Milestones do
		local progress, goal, completed = IndexRewards.GetProgress(def, profile.discovered)
		table.insert(milestones, {
			id = def.id,
			title = def.title,
			description = def.description,
			progress = progress,
			goal = goal,
			completed = completed,
			claimed = profile.claimedIndexRewards[def.id] == true,
			reward = {
				gold = IndexRewards.ComputeGold(def.reward, PondService.GetIncome(player)),
				baitId = def.reward.baitId,
				baitCount = def.reward.baitCount,
				luckBonus = def.reward.luckBonus,
				freeRodPull = def.reward.freeRodPull,
			},
		})
	end

	return {
		discoveredCount = discoveredCount,
		totalSpecies = #Creatures.List,
		permanentLuck = IndexService.GetPermanentLuckBonus(player),
		species = speciesViews,
		milestones = milestones,
	}
end

local function handleClaimIndexReward(player: Player, milestoneId: any): { [string]: any }
	if not RateLimiter.Check(player, "ClaimIndexReward", 0.5) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(milestoneId) ~= "string" then
		return fail("Invalid request.")
	end

	local def = IndexRewards.Get(milestoneId)
	if not def then
		return fail("Unknown milestone.")
	end
	if profile.claimedIndexRewards[def.id] == true then
		return fail("You already claimed this milestone reward.")
	end

	local _, _, completed = IndexRewards.GetProgress(def, profile.discovered)
	if not completed then
		return fail("Discover more species to unlock this reward.")
	end

	-- Commit claim state before granting rewards so re-entrancy cannot double-claim.
	profile.claimedIndexRewards[def.id] = true

	local reward = def.reward
	local gold = IndexRewards.ComputeGold(reward, PondService.GetIncome(player))
	DataService.AddGold(player, gold)

	local summaryParts: { string } = { `{Format.Number(gold)} Gold` }
	local baitId = reward.baitId
	local baitCount = reward.baitCount
	if baitId and baitCount then
		local baitDef = Baits.Get(baitId)
		if baitDef then
			profile.baits[baitId] = math.min(MAX_BAIT_STACK, (profile.baits[baitId] or 0) + baitCount)
			if profile.equippedBait == baitId then
				player:SetAttribute("BaitId", baitId)
			end
			table.insert(summaryParts, `{baitCount}x {baitDef.name}`)
		end
	end

	if reward.luckBonus > 0 then
		local pct = math.floor(reward.luckBonus * 100 + 0.5)
		table.insert(summaryParts, `+{pct}% Permanent Luck`)
	end

	local pullResults: { GachaService.PullResult }? = nil
	if reward.freeRodPull then
		pullResults = GachaService.GrantFreeRodPull(player)
		table.insert(summaryParts, "Free Rod Pull")
	end

	DataService.MarkDirty(player)
	GameEvents.Fire(player, "IndexClaim", 1, {
		milestoneId = def.id,
		gold = gold,
		baitId = reward.baitId,
		luckBonus = reward.luckBonus,
		freeRodPull = reward.freeRodPull == true,
	})
	Net.Event("Notify"):FireClient(player, `{def.title} claimed: {table.concat(summaryParts, " + ")}!`, "good")

	return {
		ok = true,
		milestoneId = def.id,
		gold = gold,
		baitId = reward.baitId,
		baitCount = reward.baitCount,
		luckBonus = reward.luckBonus,
		freeRodPull = reward.freeRodPull == true,
		pullResults = pullResults,
	}
end

local function onCatch(player: Player, name: string, _amount: number, context: { [string]: any })
	if name ~= "Catch" then
		return
	end
	local profile = DataService.Get(player)
	if not profile then
		return
	end
	local speciesId = context.speciesId
	if type(speciesId) ~= "string" then
		return
	end
	local weight = if type(context.weight) == "number" then context.weight else 0
	local mutation = if type(context.mutation) == "string" then context.mutation else "Normal"

	local stat = profile.indexStats[speciesId]
	if not stat then
		stat = {
			count = 0,
			bestWeight = 0,
			mutations = {},
		}
		profile.indexStats[speciesId] = stat
	end
	stat.count += 1
	if weight > stat.bestWeight then
		stat.bestWeight = weight
	end
	stat.mutations[mutation] = true
	DataService.MarkDirty(player)
end

function IndexService.Init()
	Net.Handle("ClaimIndexReward", handleClaimIndexReward)
	GameEvents.On(onCatch)

	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if not profile then
			return
		end
		snapshot.index = buildIndexView(player, profile)
	end)
end

function IndexService.Start() end

return IndexService
