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
local Titles = require(Shared.Config.Titles)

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
-- The worn Config/Titles id (nil = none). Every client draws the overhead tag and chat prefix
-- from it (TitleController).
local EQUIPPED_ATTRIBUTE = "EquippedTitle"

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

-- Publishes the worn title; drops one that is no longer owned or no longer exists.
local function syncEquipped(player: Player, profile: Profile)
	local equipped = profile.titles.equipped
	if equipped ~= "" and (profile.titles.owned[equipped] ~= true or Titles.Get(equipped) == nil) then
		profile.titles.equipped = ""
		equipped = ""
	end
	player:SetAttribute(EQUIPPED_ATTRIBUTE, if equipped ~= "" then equipped else nil)
end

local function titleEarned(profile: Profile, def: Titles.TitleDef, summary: MutationIndex.GridSummary): boolean
	local _, _, earned = Titles.Progress(def, profile.discovered, summary)
	return earned
end

-- Adds an earned title to the player's collection and wears it if nothing is worn or it
-- outranks the worn one (a new title never replaces a better one the player chose). Returns
-- true when it was newly added.
local function grantTitle(player: Player, profile: Profile, def: Titles.TitleDef): boolean
	if profile.titles.owned[def.id] == true then
		return false
	end
	profile.titles.owned[def.id] = true
	local worn = if profile.titles.equipped ~= "" then Titles.Get(profile.titles.equipped) else nil
	if not worn or def.tier >= worn.tier then
		profile.titles.equipped = def.id
	end
	syncEquipped(player, profile)
	DataService.MarkDirty(player)
	return true
end

-- Retention build (Group C): Logbook, Expedition and Challenge titles are paid by their own
-- services (Config/Titles "granted" sources) through this one door, so ownership, auto-wear and
-- the EquippedTitle attribute stay in one place. Returns true when the title was newly added.
function IndexService.GrantTitle(player: Player, titleId: string): boolean
	local profile = DataService.Get(player)
	local def = Titles.Get(titleId)
	if not profile or not def then
		return false
	end
	return grantTitle(player, profile, def)
end

local function titleFor(milestoneId: string): string?
	local def = Titles.ForMilestone(milestoneId)
	return if def then def.id else nil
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
			seen = isDiscovered or profile.seen[species.id] == true,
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
				baits = IndexRewards.BaitGrants(def.reward),
				titleId = titleFor(def.id),
			},
		})
	end

	local titles: { Types.TitleView } = {}
	for _, def in Titles.List do
		local progress, goal, earned = Titles.Progress(def, profile.discovered, summary)
		table.insert(titles, {
			id = def.id,
			progress = progress,
			goal = goal,
			earned = earned,
			owned = profile.titles.owned[def.id] == true,
		})
	end

	return {
		discoveredCount = discoveredCount,
		totalSpecies = #Creatures.List,
		permanentLuck = MutationIndex.TotalLuck(fromMilestones, summary.luck),
		species = speciesViews,
		milestones = milestones,
		grid = grid,
		titles = titles,
		equippedTitle = profile.titles.equipped,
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
	for _, grant in IndexRewards.BaitGrants(reward) do
		local baitDef = Baits.Get(grant.baitId)
		if baitDef then
			profile.baits[grant.baitId] = math.min(MAX_BAIT_STACK, (profile.baits[grant.baitId] or 0) + grant.count)
			if profile.equippedBait == grant.baitId then
				player:SetAttribute("BaitId", grant.baitId)
			end
			table.insert(summaryParts, `{grant.count}x {baitDef.name}`)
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

	-- The milestone's title comes with it (the rule is the same milestone, so it is earned).
	local title = Titles.ForMilestone(def.id)
	local titleAdded = title ~= nil and grantTitle(player, profile, title)
	if title and titleAdded then
		table.insert(summaryParts, `the "{title.name}" title`)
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
		baits = IndexRewards.BaitGrants(reward),
		titleId = if title and titleAdded then title.id else nil,
	}
end

local function handleClaimTitle(player: Player, titleId: any): { [string]: any }
	if not RateLimiter.Check(player, "ClaimTitle", 0.5) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(titleId) ~= "string" then
		return fail("Invalid request.")
	end
	local def = Titles.Get(titleId)
	if not def then
		return fail("Unknown title.")
	end
	if profile.titles.owned[def.id] == true then
		return fail("You already have this title.")
	end
	if not titleEarned(profile, def, MutationIndex.Summarize(profile.indexStats)) then
		return fail(Titles.Requirement(def))
	end
	grantTitle(player, profile, def)
	Net.Event("Notify"):FireClient(player, `Title claimed: {def.name}!`, "good")
	return { ok = true, titleId = def.id, equipped = profile.titles.equipped }
end

local function handleEquipTitle(player: Player, titleId: any): { [string]: any }
	if not RateLimiter.Check(player, "EquipTitle", 0.5) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(titleId) ~= "string" then
		return fail("Invalid request.")
	end
	if titleId ~= "" then
		if Titles.Get(titleId) == nil then
			return fail("Unknown title.")
		end
		if profile.titles.owned[titleId] ~= true then
			return fail("Claim this title in the Fish Index first.")
		end
	end
	profile.titles.equipped = titleId
	syncEquipped(player, profile)
	DataService.MarkDirty(player)
	return { ok = true, equipped = profile.titles.equipped }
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
	-- Stacking (2026-12-18): every mutation on the catch fills its own cell (one cell per
	-- mutation, never one per combination, so the grid stays 6 wide); none = the Normal cell.
	local present: { string } = {}
	if type(context.mutations) == "table" then
		for _, id in Mutations.ListOf({ mutation = "Normal", mutations = context.mutations }) do
			table.insert(present, id)
		end
	elseif type(context.mutation) == "string" and context.mutation ~= "Normal" then
		table.insert(present, context.mutation)
	end
	if #present == 0 then
		table.insert(present, "Normal")
	end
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
	local newCells: { string } = {}
	for _, id in present do
		if stat.mutations[id] ~= true then
			table.insert(newCells, id)
		end
	end
	local markWasEmpty = stat.colossal ~= true
	local priorRank = MutationIndex.GetTierRank(MutationIndex.CountCells(stat.mutations))

	stat.count += 1
	if weight > stat.bestWeight then
		stat.bestWeight = weight
	end
	for _, id in present do
		stat.mutations[id] = true
	end
	if colossal then
		stat.colossal = true
	end
	DataService.MarkDirty(player)

	local species = Creatures.Get(speciesId)
	if not species then
		return
	end
	local notify = Net.Event("Notify")

	-- First catch of a species: the per-species discovery bonus (IndexRewards.FirstCatch).
	if priorCount == 0 then
		local bonus = IndexRewards.FirstCatchGold(species.rarity, PondService.GetIncome(player))
		if bonus > 0 then
			DataService.AddGold(player, bonus)
			GameEvents.Fire(player, "IndexDiscovery", 1, {
				speciesId = species.id,
				rarity = species.rarity,
				gold = bonus,
			})
			notify:FireClient(player, `New species logged! +{Format.Number(bonus)} Gold discovery bonus`, "good")
		end
	end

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
	-- A stacked catch can fill several cells at once: they share one callout.
	local cells = MutationIndex.CountCells(stat.mutations)
	local rank = MutationIndex.GetTierRank(cells)
	local parts: { string } = {}
	local loggedNames: { string } = {}
	local loggedNormal = false
	for _, id in newCells do
		local cell = MutationIndex.GetCell(id)
		if cell and id == "Normal" then
			loggedNormal = priorCount > 0
		elseif cell then
			table.insert(loggedNames, Mutations.Get(cell.id).name)
		end
	end
	if #loggedNames > 0 then
		local variant = table.concat(loggedNames, " + ")
		table.insert(parts, `Index: {variant} {species.name} logged ({cells}/{MutationIndex.CellCount})`)
	elseif loggedNormal then
		table.insert(parts, `Index: {species.name} logged ({cells}/{MutationIndex.CellCount})`)
	end
	if colossal and markWasEmpty then
		table.insert(parts, `Colossal mark for {species.name}`)
	end
	if rank > priorRank then
		local tier = MutationIndex.GetTier(rank)
		if tier then
			-- Secret species earn no grid Luck (MutationIndex.CountsForLuck): the tier still
			-- shows, without a Luck promise the summary would not keep.
			if MutationIndex.CountsForLuck(speciesId) then
				local gained = MutationIndex.LuckForRank(rank) - MutationIndex.LuckForRank(priorRank)
				table.insert(parts, `{tier.name} tier! +{Format.Percent(gained)} permanent Luck`)
			else
				table.insert(parts, `{tier.name} tier!`)
			end
		end
	end
	if #parts > 0 then
		notify:FireClient(player, table.concat(parts, " · "), "good")
	end

	local after = MutationIndex.Summarize(profile.indexStats)
	local oldTitle = MutationIndex.GetTitles(before)
	local newTitle = MutationIndex.GetTitles(after)
	if newTitle and newTitle ~= oldTitle then
		syncTitle(player, after)
	end
	-- Titles this catch made claimable. FishingService marks the species discovered before
	-- firing "Catch", so `before` judges the discovery milestones without this species.
	local discoveredBefore = profile.discovered
	if priorCount == 0 then
		discoveredBefore = table.clone(profile.discovered)
		discoveredBefore[speciesId] = nil
	end
	for _, def in Titles.List do
		if profile.titles.owned[def.id] ~= true then
			local _, _, earnedNow = Titles.Progress(def, profile.discovered, after)
			local _, _, earnedBefore = Titles.Progress(def, discoveredBefore, before)
			if earnedNow and not earnedBefore then
				notify:FireClient(player, `Title unlocked: {def.name}! Claim it in the Fish Index.`, "good")
			end
		end
	end
end

function IndexService.Init()
	Net.Handle("ClaimIndexReward", handleClaimIndexReward)
	Net.Handle("ClaimTitle", handleClaimTitle)
	Net.Handle("EquipTitle", handleEquipTitle)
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
		syncEquipped(player, profile)
	end)
end

function IndexService.Start() end

return IndexService
