--!strict
-- Pure client-side reading of "what should I do next?" from ClientState data.
--
--   * Guide chain: which step is active, its one-tap action, its world target
--     and the hint the guide NPC says (Phase 1.1).
--   * Goals after the guide: short goals reachable within minutes (the free welcome
--     rod pull, then Group C's weekly Logbook goal and Expedition step when those
--     configs exist, then today's daily quests), a medium-horizon Gold goal (next
--     pond slot, else a rod pull, else the cheapest fusion star) and a long-horizon
--     Fish Index milestone (Phase 1.3; retention plan F2 added the short goals so the
--     30-minute stretch between slots 6 and 7 always shows something reachable,
--     audit ECO-6). Display only: no goal grants anything.
--
-- Nothing here predicts state: it reads the snapshot and the replicated `Gold` /
-- `GoldPerSec` attributes, and every price comes from `GoalTracker.LookupPrice`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local IndexRewards = require(Shared.Config.IndexRewards)
local PondConfig = require(Shared.Config.PondConfig)
local Quests = require(Shared.Config.Quests)
local Rods = require(Shared.Config.Rods)
local Glossary = require(Shared.Config.Glossary)

type Snapshot = Types.Snapshot
type QuestView = Types.QuestView
type Biome = Types.Biome

-- "Travel" -> Net "Teleport" with `target` (a Travel.luau id, or "Fishing" = the
-- water the equipped bait works in); with `bait`, that bait is equipped first (if owned).
-- "Tab" -> HUDController.OpenTab(target). "WelcomePull" -> the free welcome rod pull with its
-- reveal (HUDController). "Quests" / "Logbook" / "Expedition" -> the Quests pop-up and Group C's
-- pages (SidebarController handles these three).
export type ActionKind = "Travel" | "Tab" | "WelcomePull" | "Quests" | "Logbook" | "Expedition"
export type Action = {
	kind: ActionKind,
	target: string,
	label: string,
	bait: string?,
}

-- World target for the waypoint beam: a fishing spot, the player's own pond,
-- or the vendor whose prompt opens HUD panel `Vendor:<OpenPanel>`.
export type TargetKind =
	"FreshwaterSpot"
	| "SaltwaterSpot"
	| "FishingSpot"
	| "OwnPond"
	| "VendorBackpack"
	| "VendorShop"

export type GuideStepInfo = {
	index: number,
	count: number,
	quest: QuestView,
	action: Action?,
	target: TargetKind?,
	hint: string,
}

export type GoalHorizon = "Short" | "Medium" | "Long"
export type Goal = {
	id: string,
	horizon: GoalHorizon,
	title: string,
	detail: string,
	progress: number, -- 0..1, how close the player is (goals are sorted by this)
	action: Action?,
}

type StepSpec = { action: Action?, target: TargetKind?, hint: string }

local GoalTracker = {}

-- Guide steps by Quests.Guide id (so reordering the chain keeps the right action).
local GUIDE_STEPS: { [string]: StepSpec } = {
	FirstCatch = {
		action = { kind = "Travel", target = "Freshwater", label = "GO FISH" },
		target = "FreshwaterSpot",
		hint = "Tap GO FISH and I'll send you straight to the river!",
	},
	FirstPlace = {
		action = { kind = "Tab", target = "Backpack", label = "PLACE IT" },
		target = "OwnPond",
		hint = "Nice catch! Place it in your pond to earn Gold every second.",
	},
	CatchFive = {
		action = { kind = "Travel", target = "Fishing", label = "GO FISH" },
		target = "FishingSpot",
		hint = "Keep fishing! Heavier catches earn more Gold.",
	},
	FillPond = {
		action = { kind = "Tab", target = "Pond", label = "MY POND" },
		target = "OwnPond",
		hint = "Fill 3 pond slots. EQUIP BEST in My Pond does it in one tap.",
	},
	FirstSale = {
		action = { kind = "Tab", target = "Backpack", label = "SELL" },
		target = "VendorBackpack",
		hint = "Sell a spare catch from your Backpack for quick Gold.",
	},
	-- F2: teaches bait-for-the-water before a refused cast does (audit UX-10). Step 5 paid the
	-- Krill Paste; the one-tap equips it and travels.
	FirstAbyss = {
		action = { kind = "Travel", target = "Saltwater", label = "GO TO ABYSS", bait = "KrillPaste" },
		target = "SaltwaterSpot",
		hint = "Saltwater fish want saltwater bait. Tap GO TO ABYSS and I'll hook on your Krill Paste.",
	},
	ExpandPond = {
		action = { kind = "Tab", target = "Pond", label = "MY POND" },
		target = "OwnPond",
		hint = `Unlock a new pond slot in My Pond. Then your free {Glossary.WelcomePull} is waiting!`,
	},
}

local GOAL_READY_TEXT = "Ready to buy!"
local GOAL_NO_INCOME_TEXT = "Fish and fill your pond to earn Gold"

-- Prices -----------------------------------------------------------------------------

export type PriceItem = "PondSlot" | "RodPull" | "RodFuse"
export type PriceArgs = {
	slot: number?, -- PondSlot: the slot number being bought
	rodId: string?, -- RodFuse: the owned rod
	stars: number?, -- RodFuse: its current stars
	-- RodPull: pulls the player has made so far, for a pull price that rises with
	-- use. Pass it from the snapshot once the economy pass publishes that field.
	rodPullsMade: number?,
}

-- THE single place client UI reads Gold prices. Phase 1 reprices the economy:
-- prefer Rods.GetPullCost / Rods.FuseCost when they exist and fall back to the
-- flat Rods.Gacha.PullCost. Returns nil when the item cannot be bought with Gold.
function GoalTracker.LookupPrice(item: PriceItem, args: PriceArgs): number?
	local rodsApi = Rods :: any
	if item == "PondSlot" then
		local slot = args.slot
		if not slot then
			return nil
		end
		return PondConfig.GetSlotCost(slot)
	elseif item == "RodPull" then
		local getPullCost = rodsApi.GetPullCost
		if type(getPullCost) == "function" then
			local ok, cost = pcall(getPullCost, args.rodPullsMade or 0)
			if ok and type(cost) == "number" then
				return cost
			end
		end
		return Rods.Gacha.PullCost
	elseif item == "RodFuse" then
		local def = if args.rodId then Rods.Get(args.rodId) else nil
		local stars = args.stars
		local fuseCost = rodsApi.FuseCost
		if not def or not stars or type(fuseCost) ~= "function" then
			return nil
		end
		local ok, cost = pcall(fuseCost, def, stars)
		if ok and type(cost) == "number" then
			return cost
		end
		return nil
	end
	return nil
end

-- Gold pulls bought so far; the server prices the next pull from this
-- (Rods.GetPullCost, Phase 1.4).
local function rodPullsMade(snapshot: Snapshot): number?
	return snapshot.rodPullsBought
end

-- Formatting -------------------------------------------------------------------------

-- "<1 min", "~4 min", "~1.5 h", "~3 days": estimates, never countdown pressure.
function GoalTracker.ApproxDuration(seconds: number): string
	if seconds < 60 then
		return "<1 min"
	elseif seconds < 3600 then
		return `~{math.max(1, math.round(seconds / 60))} min`
	elseif seconds < 36_000 then
		return string.format("~%.1f h", seconds / 3600)
	elseif seconds < 172_800 then
		return `~{math.round(seconds / 3600)} h`
	end
	return `~{math.round(seconds / 86_400)} days`
end

local function goldAndRate(player: Player): (number, number)
	local gold = player:GetAttribute("Gold")
	local rate = player:GetAttribute("GoldPerSec")
	return if type(gold) == "number" then gold else 0, if type(rate) == "number" then rate else 0
end

-- Guide ------------------------------------------------------------------------------

-- The one-tap action for a guide step by Quests.Guide id (the handbook's do-it button).
function GoalTracker.GuideAction(questId: string): Action?
	local spec = GUIDE_STEPS[questId]
	return if spec then spec.action else nil
end

-- The active guide step, or nil when the chain is complete (or no snapshot yet).
function GoalTracker.GuideStep(snapshot: Snapshot?): GuideStepInfo?
	if not snapshot or not snapshot.quests then
		return nil
	end
	for _, quest in snapshot.quests do
		if quest.kind == "Guide" then
			for index, def in Quests.Guide do
				if def.id == quest.id then
					local spec = GUIDE_STEPS[def.id]
					return {
						index = index,
						count = #Quests.Guide,
						quest = quest,
						action = if spec then spec.action else nil,
						target = if spec then spec.target else nil,
						hint = if spec then spec.hint else quest.title,
					}
				end
			end
		end
	end
	return nil
end

-- True once the snapshot shows no guide quest (the chain is finished).
function GoalTracker.GuideComplete(snapshot: Snapshot?): boolean
	if not snapshot or not snapshot.quests then
		return false
	end
	return GoalTracker.GuideStep(snapshot) == nil
end

-- The water the equipped bait works in (Starlight Roe / no bait: Freshwater, the
-- closer and easier river).
function GoalTracker.FishingBiome(snapshot: Snapshot?): Biome
	if snapshot then
		local count = snapshot.baits[snapshot.equippedBait] or 0
		local def = Baits.Get(snapshot.equippedBait)
		if count > 0 and def and def.biome then
			return def.biome
		end
	end
	return "Freshwater"
end

-- Resolves an action's travel target to a Travel.luau id.
function GoalTracker.ResolveTravelTarget(snapshot: Snapshot?, target: string): string
	if target == "Fishing" then
		return GoalTracker.FishingBiome(snapshot)
	end
	return target
end

-- Goals ------------------------------------------------------------------------------

local function goldGoal(id: string, title: string, cost: number, gold: number, rate: number, action: Action): Goal
	local missing = math.max(0, cost - gold)
	local detail: string
	if missing <= 0 then
		detail = GOAL_READY_TEXT
	elseif rate > 0 then
		detail = `{Format.Number(missing)} Gold to go · {GoalTracker.ApproxDuration(missing / rate)}`
	else
		detail = `{Format.Number(missing)} Gold to go · {GOAL_NO_INCOME_TEXT}`
	end
	return {
		id = id,
		horizon = "Medium",
		title = `{title} ({Format.Number(cost)})`,
		detail = detail,
		progress = if cost > 0 then math.clamp(gold / cost, 0, 1) else 1,
		action = action,
	}
end

local function ownsEveryRod(snapshot: Snapshot): boolean
	for rodId in Rods.Defs do
		if not snapshot.rods[rodId] then
			return false
		end
	end
	return true
end

-- Next thing to buy with Gold: pond slot, else a rod pull, else a fusion star.
local function mediumGoal(snapshot: Snapshot, gold: number, rate: number): Goal?
	local nextSlot = snapshot.slotsUnlocked + 1
	local slotCost = GoalTracker.LookupPrice("PondSlot", { slot = nextSlot })
	if slotCost then
		return goldGoal(
			"PondSlot",
			`Pond slot {nextSlot}`,
			slotCost,
			gold,
			rate,
			{ kind = "Tab", target = "Pond", label = "MY POND" }
		)
	end

	-- While the welcome pull is waiting, the short goal offers it (shortGoals).
	if not ownsEveryRod(snapshot) and not Rods.IsWelcomePull(snapshot.rodPullsBought or 0, 1) then
		local pullCost = GoalTracker.LookupPrice("RodPull", { rodPullsMade = rodPullsMade(snapshot) })
		if pullCost then
			return goldGoal(
				"RodPull",
				"Rod pull",
				pullCost,
				gold,
				rate,
				{ kind = "Tab", target = "Shop", label = "SHOP" }
			)
		end
	end

	-- Cheapest next star across owned rods: remaining shards x per-shard fuse cost.
	local bestId: string? = nil
	local bestCost = math.huge
	local bestStars = 0
	for rodId, state in snapshot.rods do
		if state.stars < Rods.Stars.Max then
			local perShard = GoalTracker.LookupPrice("RodFuse", { rodId = rodId, stars = state.stars })
			local needed = (Rods.Stars.ShardsToNext[state.stars] or 0) - state.shards
			if perShard and needed > 0 then
				local total = perShard * needed
				if total < bestCost or (total == bestCost and bestId ~= nil and rodId < bestId) then
					bestId = rodId
					bestCost = total
					bestStars = state.stars
				end
			end
		end
	end
	local bestDef = if bestId then Rods.Get(bestId) else nil
	if bestDef then
		return goldGoal(
			"RodFuse",
			`{bestDef.name} ★{bestStars + 1}`,
			bestCost,
			gold,
			rate,
			{ kind = "Tab", target = "Rods", label = "RODS" }
		)
	end
	return nil
end

type MilestoneProgress = {
	title: string,
	biome: Biome?,
	progress: number,
	goal: number,
	completed: boolean,
	claimed: boolean,
	secret: boolean, -- a Secret-species milestone: luck, so never offered as the next goal
}

local function milestoneProgress(snapshot: Snapshot): { MilestoneProgress }
	local list: { MilestoneProgress } = {}
	local views: { [string]: Types.IndexMilestoneView } = {}
	if snapshot.index then
		for _, view in snapshot.index.milestones do
			views[view.id] = view
		end
	end
	for _, def in IndexRewards.Milestones do
		local view = views[def.id]
		local progress, goal, completed = IndexRewards.GetProgress(def, snapshot.discovered)
		table.insert(list, {
			title = def.title,
			biome = def.biome,
			progress = if view then view.progress else progress,
			goal = if view then view.goal else goal,
			completed = if view then view.completed else completed,
			claimed = if view then view.claimed else false,
			secret = def.secret == true,
		})
	end
	return list
end

-- Nearest Fish Index milestone ("2 species left in Freshwater").
local function longGoal(snapshot: Snapshot): Goal?
	local action: Action = { kind = "Tab", target = "Index", label = "INDEX" }
	local best: MilestoneProgress? = nil
	for _, entry in milestoneProgress(snapshot) do
		if entry.completed and not entry.claimed then
			return {
				id = "IndexClaim",
				horizon = "Long",
				title = `Index: {entry.title}`,
				detail = "Reward ready to claim in the Fish Index",
				progress = 1,
				action = action,
			}
		end
		-- A Secret milestone (about 1 in 5,000 casts per fish) is a chase, not a goal to steer
		-- toward: it only shows here once it is ready to claim (above).
		if not entry.completed and not entry.secret then
			local left = entry.goal - entry.progress
			local current = best
			if
				not current
				or left < current.goal - current.progress
				or (left == current.goal - current.progress and entry.goal < current.goal)
			then
				best = entry
			end
		end
	end
	if not best then
		return nil
	end
	local left = best.goal - best.progress
	local detail = if best.biome then `{left} species left in {best.biome}` else `{left} more species to discover`
	return {
		id = "Index",
		horizon = "Long",
		title = `Index: {best.title}`,
		detail = detail,
		progress = if best.goal > 0 then best.progress / best.goal else 0,
		action = action,
	}
end

-- Short goals (F2) ---------------------------------------------------------------------

-- Group C's configs (Config/Logbook, Config/Expeditions) export pure next-goal helpers. They
-- land on another branch, so they are looked up by name and every call is guarded: a missing
-- module, a missing function or an error just means "no goal from it".
type Helper = (Snapshot) -> any
local helperCache: { [string]: Helper | false } = {}
local function optionalHelper(moduleName: string, functionName: string): Helper?
	local key = `{moduleName}.{functionName}`
	local cached = helperCache[key]
	if cached == false then
		return nil
	elseif cached ~= nil then
		return cached :: Helper
	end
	local found: Helper? = nil
	local module = Shared.Config:FindFirstChild(moduleName)
	if module and module:IsA("ModuleScript") then
		local ok, loaded = pcall(require, module)
		if ok and type(loaded) == "table" and type((loaded :: any)[functionName]) == "function" then
			found = (loaded :: any)[functionName]
		end
	end
	helperCache[key] = found or false
	return found
end

-- A goal from a Group C helper: it may return nil or { title, detail?, progress? (0..1) }.
local function helperGoal(id: string, helper: Helper?, snapshot: Snapshot, action: Action): Goal?
	if not helper then
		return nil
	end
	local ok, result = pcall(helper, snapshot)
	if not ok or type(result) ~= "table" or type(result.title) ~= "string" or result.title == "" then
		return nil
	end
	return {
		id = id,
		horizon = "Short",
		title = result.title,
		detail = if type(result.detail) == "string" then result.detail else "",
		progress = if type(result.progress) == "number" then math.clamp(result.progress, 0, 1) else 0,
		action = action,
	}
end

-- Reachable within minutes: the welcome pull, the next Logbook / Expedition goal, today's quests.
local function shortGoals(snapshot: Snapshot): { Goal }
	local goals: { Goal } = {}
	if Rods.IsWelcomePull(snapshot.rodPullsBought or 0, 1) then
		table.insert(goals, {
			id = "WelcomePull",
			horizon = "Short",
			title = `Your free {Glossary.WelcomePull}`,
			detail = `{Rods.WelcomeMinRarity()} or better, on the house`,
			progress = 1,
			action = { kind = "WelcomePull", target = "", label = "PULL!" },
		})
	end
	local logbook = helperGoal(
		"Logbook",
		optionalHelper("Logbook", "NextGoal"),
		snapshot,
		{ kind = "Logbook", target = "", label = "LOGBOOK" }
	)
	if logbook then
		table.insert(goals, logbook)
	end
	local expedition = helperGoal(
		"Expedition",
		optionalHelper("Expeditions", "NextStep"),
		snapshot,
		{ kind = "Expedition", target = "", label = "GO" }
	)
	if expedition then
		table.insert(goals, expedition)
	end
	local done, total = 0, 0
	for _, quest in snapshot.quests do
		if quest.kind == "Daily" then
			total += 1
			if quest.done then
				done += 1
			end
		end
	end
	if total > 0 and done < total then
		table.insert(goals, {
			id = "Dailies",
			horizon = "Short",
			title = `Today's quests ({done}/{total})`,
			detail = "Quick Gold and bait, new ones every day",
			progress = done / total,
			action = { kind = "Quests", target = "", label = "QUESTS" },
		})
	end
	return goals
end

-- Ready-to-buy goals first, then the short ones (in the order shortGoals lists them), then the
-- rest by how close they are.
local function goalRank(goal: Goal): number
	if goal.horizon ~= "Short" and goal.progress >= 1 then
		return 0
	elseif goal.horizon == "Short" then
		return 1
	end
	return 2
end

-- Post-guide goals, closest first. Empty while the guide is still running.
function GoalTracker.Goals(snapshot: Snapshot?, player: Player): { Goal }
	if not snapshot or not GoalTracker.GuideComplete(snapshot) then
		return {}
	end
	local gold, rate = goldAndRate(player)
	local goals: { Goal } = {}
	local shortOrder: { [string]: number } = {}
	for index, goal in shortGoals(snapshot) do
		table.insert(goals, goal)
		shortOrder[goal.id] = index
	end
	local medium = mediumGoal(snapshot, gold, rate)
	if medium then
		table.insert(goals, medium)
	end
	local long = longGoal(snapshot)
	if long then
		table.insert(goals, long)
	end
	table.sort(goals, function(a: Goal, b: Goal): boolean
		local rankA, rankB = goalRank(a), goalRank(b)
		if rankA ~= rankB then
			return rankA < rankB
		end
		if rankA == 1 then
			return (shortOrder[a.id] or 0) < (shortOrder[b.id] or 0)
		end
		if a.progress == b.progress then
			return a.horizon == "Medium" and b.horizon ~= "Medium"
		end
		return a.progress > b.progress
	end)
	return goals
end

return GoalTracker
