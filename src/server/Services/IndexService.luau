--!strict
-- Fish Index (Bestiary) tracking, completion milestone claims, and permanent luck bonuses.
--
-- Subscribes to server GameEvents ("Catch") to record per-species catch count,
-- personal best weight, and discovered mutations. Exposes `ClaimIndexReward`
-- and appends `snapshot.index` to every player's StateSync snapshot.
--
-- Phase 2.1 Mutation Index (Config/MutationIndex.luau): the discovered mutations form a
-- species x mutation grid with a Colossal mark per species. Tiers add permanent Luck
-- (folded into GetPermanentLuckBonus, which FishingService reads per cast), titles are
-- published as the Player attribute "IndexTitle", and catches that beat a species' best
-- weight or fill a new cell get a short callout.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)
local IndexRewards = require(Shared.Config.IndexRewards)
local MutationIndex = require(Shared.Config.MutationIndex)
local Mutations = require(Shared.Config.Mutations)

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

local TITLE_ATTRIBUTE = "IndexTitle"

-- Permanent luck from claimed Fish Index milestones (up to +0.20).
local function milestoneLuck(profile: Profile): number
	local bonus = 0
	for _, def in IndexRewards.Milestones do
		if profile.claimedIndexRewards[def.id] == true then
			bonus += def.reward.luckBonus
		end
	end
	return bonus
end

-- Milestone Luck plus Mutation Index tier Luck, capped at MutationIndex.PermanentLuckCap.
function IndexService.GetPermanentLuckBonus(player: Player): number
	local profile = DataService.Get(player)
	if not profile then
		return 0
	end
	return MutationIndex.TotalLuck(milestoneLuck(profile), MutationIndex.Summarize(profile.indexStats).luck)
end

local function syncTitle(player: Player, summary: MutationIndex.GridSummary)
	local title = MutationIndex.GetTitles(summary)
	player:SetAttribute(TITLE_ATTRIBUTE, if title then title.name else nil)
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
		local cells = MutationIndex.CountCells(mutations)
		speciesViews[species.id] = {
			discovered = isDiscovered,
			count = if stat then stat.count elseif isDiscovered then 1 else 0,
			bestWeight = if stat then stat.bestWeight else 0,
			mutations = mutations,
			colossal = stat ~= nil and stat.colossal == true,
			cells = cells,
			tier = MutationIndex.GetTierRank(cells),
		}
	end

	local summary = MutationIndex.Summarize(profile.indexStats)
	local title, nextTitle = MutationIndex.GetTitles(summary)
	local fromMilestones = milestoneLuck(profile)
	local grid: Types.MutationIndexView = {
		cells = summary.cells,
		totalCells = summary.totalCells,
		colossal = summary.colossal,
		bronze = summary.atLeast[1] or 0,
		silver = summary.atLeast[2] or 0,
		gold = summary.atLeast[3] or 0,
		gridLuck = summary.luck,
		milestoneLuck = fromMilestones,
		luckCap = MutationIndex.PermanentLuckCap,
		title = if title then title.name else nil,
		nextTitle = if nextTitle then nextTitle.name else nil,
		nextTitleDescription = if nextTitle then nextTitle.description else nil,
		nextTitleProgress = if nextTitle then MutationIndex.TitleProgress(nextTitle, summary) else 0,
		nextTitleGoal = if nextTitle then nextTitle.goal else 0,
	}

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
		permanentLuck = MutationIndex.TotalLuck(fromMilestones, summary.luck),
		species = speciesViews,
		milestones = milestones,
		grid = grid,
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
	local colossal = context.colossal == true

	local before = MutationIndex.Summarize(profile.indexStats)
	local stat = profile.indexStats[speciesId]
	if not stat then
		stat = {
			count = 0,
			bestWeight = 0,
			mutations = {},
		}
		profile.indexStats[speciesId] = stat
	end
	local priorCount = stat.count
	local priorBest = stat.bestWeight
	local cellWasEmpty = stat.mutations[mutation] ~= true
	local markWasEmpty = stat.colossal ~= true
	local priorRank = MutationIndex.GetTierRank(MutationIndex.CountCells(stat.mutations))

	stat.count += 1
	if weight > stat.bestWeight then
		stat.bestWeight = weight
	end
	stat.mutations[mutation] = true
	if colossal then
		stat.colossal = true
	end
	DataService.MarkDirty(player)

	local species = Creatures.Get(speciesId)
	if not species then
		return
	end
	local notify = Net.Event("Notify")

	-- "New personal best!" only on a repeat catch that beats a recorded weight.
	if priorCount > 0 and priorBest > 0 and weight > priorBest then
		notify:FireClient(
			player,
			`New personal best! {species.name} {Format.Weight(weight)} (was {Format.Weight(priorBest)})`,
			"good"
		)
	end

	-- One short Index callout per catch. A species' very first catch already gets the
	-- "new species" celebration, so its Normal cell is not announced again.
	local cell = MutationIndex.GetCell(mutation)
	local cells = MutationIndex.CountCells(stat.mutations)
	local rank = MutationIndex.GetTierRank(cells)
	local parts: { string } = {}
	if cell and cellWasEmpty and (priorCount > 0 or mutation ~= "Normal") then
		local variant = if mutation == "Normal" then "" else Mutations.Get(cell.id).name .. " "
		table.insert(parts, `Index: {variant}{species.name} logged ({cells}/{MutationIndex.CellCount})`)
	end
	if colossal and markWasEmpty then
		table.insert(parts, `Colossal mark for {species.name}`)
	end
	if rank > priorRank then
		local tier = MutationIndex.GetTier(rank)
		if tier then
			local gained = MutationIndex.LuckForRank(rank) - MutationIndex.LuckForRank(priorRank)
			table.insert(parts, `{tier.name} tier! +{Format.Percent(gained)} permanent Luck`)
		end
	end
	if #parts > 0 then
		notify:FireClient(player, table.concat(parts, " · "), "good")
	end

	local after = MutationIndex.Summarize(profile.indexStats)
	local oldTitle = MutationIndex.GetTitles(before)
	local newTitle = MutationIndex.GetTitles(after)
	if newTitle and newTitle ~= oldTitle then
		notify:FireClient(player, `New title: {newTitle.name}!`, "good")
		syncTitle(player, after)
	end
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

	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		syncTitle(player, MutationIndex.Summarize(profile.indexStats))
	end)
end

function IndexService.Start() end

return IndexService
