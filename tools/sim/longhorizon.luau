-- Long-horizon economy sim: how long the Gold ladder lasts for a dedicated player.
-- Runs the REAL shared config modules outside Roblox (via Lune).
--
--   lune run tools/sim/longhorizon.luau                 report against the pacing targets
--   lune run tools/sim/longhorizon.luau --strict        exit 1 if any target is missed
--   options: --runs N (60)  --hours H (10)  --reel P (0.85 reel success)  --cycle S (22)  --seed N (1)
--
-- economy.luau checks the first hour (slot pacing). This one follows a player past
-- slot 8 into rods and fusion, and checks the targets below. The model is greedy
-- and optimistic about spending, and pessimistic about income:
--   * one cast every --cycle seconds; each bite is landed with probability --reel
--   * the best fish stay in the pond, the rest are sold at the Appraiser
--   * Gold buys, in order: the next pond slot; then rod pulls until every rod is
--     owned; then the cheapest fusion shard until every rod is at max stars
--   * always fishes with the luckiest owned rod; clear weather, daytime, no bait
--   * no quests, dailies, Index rewards, blessings, friend bonus or offline pay
--     (all of them add Gold, so real players reach each milestone sooner)
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local process = require("@lune/process")
local Loader = require("./loader")
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local PondConfig = requireNode(shared.Config.PondConfig)

-- Pacing targets ---------------------------------------------------------------------
-- From Phase 1.4 of reports/Reel It In improvement plan.md (a judgement call, to be
-- tuned with live retention data). Roblox's Home ranking (June 2026) rewards play
-- on days 2-7 and 8-28; at a typical 17-35 min of play a day, a Gold ladder that
-- ends in the first hour or two leaves those days with nothing to work toward.
local TARGETS = {
	MythicRodMinHours = 8, -- median time to own the Mythic rod
	Slot8MinHours = 2, -- median time to afford pond slot 8
	-- Before this hour, the cheapest Gold item still worth buying must cost at least
	-- this many seconds of pond income (otherwise purchases stop being decisions).
	MinItemIncomeSeconds = 60,
	ItemCheckUntilHours = 6,
}

-- Arguments ------------------------------------------------------------------------

local options = { runs = 60, hours = 10, reel = 0.85, cycle = 22, seed = 1, strict = false }
do
	local args = process.args
	local index = 1
	while index <= #args do
		local flag = args[index]
		if flag == "--strict" then
			options.strict = true
		else
			local key = string.match(flag, "^%-%-(%a+)$")
			local value = tonumber(args[index + 1])
			if not key or options[key] == nil or type(options[key]) ~= "number" or not value then
				error(`unknown or malformed option "{flag}"; see the header of tools/sim/longhorizon.luau`)
			end
			options[key] = value
			index += 1
		end
		index += 1
	end
	assert(options.reel > 0 and options.reel <= 1, "--reel must be in (0, 1]")
end

math.randomseed(options.seed)
local rng = Loader.Random.new()
local HORIZON = math.floor(options.hours * 3600)
local CHECKPOINTS = { 600, 1800, 3600, 2 * 3600, 4 * 3600, 6 * 3600, 10 * 3600 }

-- Rod roster, ordered by rarity, and the Mythic rod (the end of the rod ladder).
local rodIds: { string } = {}
for id in Rods.Defs do
	table.insert(rodIds, id)
end
table.sort(rodIds, function(a, b)
	return Rarities.Info[Rods.Defs[a].rarity].order < Rarities.Info[Rods.Defs[b].rarity].order
end)
local speciesCount = #Creatures.List

-- One run --------------------------------------------------------------------------

type RunResult = {
	slots: { [number]: number }, -- slot -> second it was bought
	rods: { [string]: number }, -- rod id -> second it was first owned
	allSpecies: number?,
	ladderDone: number?, -- every slot bought, every rod owned and at max stars
	income: { [number]: number }, -- checkpoint -> gold/s
	cheapestItem: { [number]: number? }, -- checkpoint -> seconds of income (nil = nothing left)
	pulls: number,
	casts: number,
	catches: number,
}

local function runOnce(): RunResult
	local result: RunResult = {
		slots = {},
		rods = { [Rods.Starter] = 0 },
		income = {},
		cheapestItem = {},
		pulls = 0,
		casts = 0,
		catches = 0,
	}
	local gold, slots = 0, PondConfig.FreeSlots
	local pond: { any } = {}
	local income = 0
	local discovered, discoveredCount = {}, 0
	local owned: { [string]: { stars: number, shards: number } } = { [Rods.Starter] = { stars = 1, shards = 0 } }
	local pity = 0
	local bestRod = Rods.Starter
	local checkpoint = 1

	local function refreshBestRod()
		local bestLuck = -1
		for id, state in owned do
			local luck = Rods.GetStats(id, state.stars).luck
			if luck > bestLuck then
				bestLuck, bestRod = luck, id
			end
		end
	end

	local function allRodsOwned(): boolean
		for _, id in rodIds do
			if not owned[id] then
				return false
			end
		end
		return true
	end

	-- Cheapest fusion shard still available: (rod id, cost) or nil.
	local function cheapestFusion(): (string?, number)
		local bestId, bestCost = nil, math.huge
		for id, state in owned do
			if state.stars < Rods.Stars.Max then
				local cost = Rods.FuseCost(Rods.Defs[id], state.stars)
				if cost < bestCost then
					bestId, bestCost = id, cost
				end
			end
		end
		return bestId, bestCost
	end

	-- Price of the next thing this player would spend Gold on (nil = ladder done).
	local function nextPurchase(): (string?, number)
		local slotCost = PondConfig.SlotCosts[slots + 1]
		if slotCost then
			return "slot", slotCost
		end
		if not allRodsOwned() then
			return "pull", Rods.Gacha.PullCost
		end
		local fuseId, fuseCost = cheapestFusion()
		if fuseId then
			return "fuse", fuseCost
		end
		return nil, 0
	end

	local nextCast = options.cycle
	for time = 1, HORIZON do
		gold += income

		if time >= nextCast then
			nextCast += options.cycle
			result.casts += 1
			if rng:NextNumber() < options.reel then
				result.catches += 1
				local stats = Rods.GetStats(bestRod, owned[bestRod].stars)
				local rodDef = Rods.Defs[bestRod]
				local biome = if rng:NextNumber() < 0.5 then "Freshwater" else "Saltwater"
				local rarity = Creatures.RollRarity(rng, { luck = stats.luck })
				local species = Creatures.RollSpecies(rng, biome, rarity)
				local ratio, colossal = Creatures.RollWeightRatio(rng, stats.weight)
				local caught = {
					uid = "sim",
					speciesId = species.id,
					weight = species.baseWeight * ratio,
					mutation = Mutations.Roll(rng, {
						mutationBonus = stats.mutationBonus,
						isNight = false,
						weather = "Clear",
						affinity = rodDef.mutationAffinity,
						unlocked = rodDef.unlocksMutations,
					}),
					colossal = colossal,
					caughtAt = 0,
				}
				if not discovered[species.id] then
					discovered[species.id] = true
					discoveredCount += 1
					if discoveredCount == speciesCount then
						result.allSpecies = time
					end
				end
				table.insert(pond, caught)
				table.sort(pond, function(a, b)
					return Creatures.BaseIncome(a) > Creatures.BaseIncome(b)
				end)
				while #pond > slots do
					gold += PondConfig.SellValue(table.remove(pond))
				end
				income = PondConfig.ComputeIncome(pond).total
			end
		end

		-- Spend greedily on the next item in the ladder.
		while true do
			local kind, cost = nextPurchase()
			if not kind or gold < cost then
				break
			end
			gold -= cost
			if kind == "slot" then
				slots += 1
				result.slots[slots] = time
			elseif kind == "pull" then
				result.pulls += 1
				local rodId, newPity = Rods.RollPull(rng, pity)
				pity = newPity
				local state = owned[rodId]
				if state then
					local duplicate = Rods.ApplyDuplicate(state, Rods.Defs[rodId])
					gold += duplicate.refundGold
				else
					owned[rodId] = { stars = 1, shards = 0 }
					result.rods[rodId] = time
				end
				refreshBestRod()
			else
				local fuseId = cheapestFusion()
				assert(fuseId, "fusion purchase with nothing to fuse")
				Rods.ApplyDuplicate(owned[fuseId], Rods.Defs[fuseId])
				refreshBestRod()
			end
		end
		if not result.ladderDone and nextPurchase() == nil then
			result.ladderDone = time
		end

		local mark = CHECKPOINTS[checkpoint]
		if mark and time == mark then
			result.income[mark] = income
			local kind, cost = nextPurchase()
			result.cheapestItem[mark] = if kind and income > 0 then cost / income else nil
			checkpoint += 1
		end
	end
	return result
end

-- Aggregate ------------------------------------------------------------------------

local function median(values: { number }): number?
	if #values == 0 then
		return nil
	end
	table.sort(values)
	local mid = (#values + 1) / 2
	local lo, hi = values[math.floor(mid)], values[math.ceil(mid)]
	return (lo + hi) / 2
end

local function formatTime(seconds: number?): string
	if not seconds then
		return "never"
	end
	if seconds >= 3600 then
		return string.format("%.1f h", seconds / 3600)
	end
	return string.format("%.1f min", seconds / 60)
end

local function formatNumber(n: number): string
	if n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fk", n / 1e3)
	end
	return string.format("%.0f", n)
end

local results: { RunResult } = {}
for _ = 1, options.runs do
	table.insert(results, runOnce())
end

-- Median of a per-run time; runs that never reach it count as "after the horizon".
local function milestone(pick: (RunResult) -> number?): (number?, number)
	local values, reached = {}, 0
	for _, run in results do
		local value = pick(run)
		if value then
			reached += 1
			table.insert(values, value)
		else
			table.insert(values, math.huge)
		end
	end
	local m = median(values)
	return if m and m ~= math.huge then m else nil, reached
end

print(
	string.format(
		"\n== Long-horizon economy: %d runs x %.0f h, %.0f%% reel success, a cast every %ds, seed %d ==",
		options.runs,
		options.hours,
		options.reel * 100,
		options.cycle,
		options.seed
	)
)

print("\n  Median time to (runs that got there):")
local function row(label: string, pick: (RunResult) -> number?): number?
	local value, reached = milestone(pick)
	print(string.format("    %-34s %10s   (%d/%d)", label, formatTime(value), reached, options.runs))
	return value
end
for slot = PondConfig.FreeSlots + 1, PondConfig.MaxGoldSlots do
	row(`pond slot {slot} ({formatNumber(PondConfig.SlotCosts[slot])} Gold)`, function(run)
		return run.slots[slot]
	end)
end
local mythicRodTime: number? = nil
for _, id in rodIds do
	local def = Rods.Defs[id]
	if id ~= Rods.Starter then
		local value = row(`{def.name} ({def.rarity})`, function(run)
			return run.rods[id]
		end)
		if def.rarity == "Mythic" then
			mythicRodTime = value
		end
	end
end
row(`all {speciesCount} species discovered`, function(run)
	return run.allSpecies
end)
row("Gold ladder finished (all bought)", function(run)
	return run.ladderDone
end)

print("\n  At each checkpoint (median): pond income, and the cheapest Gold item still to buy")
local itemFailures: { string } = {}
for _, mark in CHECKPOINTS do
	if mark <= HORIZON then
		local incomes, items, finished = {}, {}, 0
		for _, run in results do
			table.insert(incomes, run.income[mark] or 0)
			local item = run.cheapestItem[mark]
			if item then
				table.insert(items, item)
			else
				finished += 1
			end
		end
		local medianItem = median(items)
		local itemText = if medianItem then string.format("%.1f s of income", medianItem) else "nothing left"
		print(
			string.format(
				"    %8s   %12s Gold/s   next item %s   (%d/%d runs had nothing left to buy)",
				formatTime(mark),
				formatNumber(median(incomes) or 0),
				itemText,
				finished,
				options.runs
			)
		)
		if mark < TARGETS.ItemCheckUntilHours * 3600 then
			-- A finished ladder is a miss too: nothing left to spend on.
			if finished * 2 >= options.runs or (medianItem and medianItem < TARGETS.MinItemIncomeSeconds) then
				table.insert(itemFailures, formatTime(mark))
			end
		end
	end
end

local pullsTotal = 0
for _, run in results do
	pullsTotal += run.pulls
end
print(string.format("\n  Rod pulls per run: mean %s", formatNumber(pullsTotal / options.runs)))

-- Targets --------------------------------------------------------------------------

print("\n  Pacing targets (Phase 1.4, reports/Reel It In improvement plan.md):")
local missed = 0
local function target(label: string, ok: boolean, detail: string)
	if not ok then
		missed += 1
	end
	print(string.format("    %s  %s  %s", if ok then "ok  " else "MISS", label, detail))
end
local slot8Time = milestone(function(run)
	return run.slots[PondConfig.MaxGoldSlots]
end)
target(
	`Mythic rod takes at least {TARGETS.MythicRodMinHours} h`,
	mythicRodTime == nil or mythicRodTime >= TARGETS.MythicRodMinHours * 3600,
	`(median {formatTime(mythicRodTime)})`
)
target(
	`pond slot {PondConfig.MaxGoldSlots} takes at least {TARGETS.Slot8MinHours} h`,
	slot8Time == nil or slot8Time >= TARGETS.Slot8MinHours * 3600,
	`(median {formatTime(slot8Time)})`
)
target(
	`before hour {TARGETS.ItemCheckUntilHours}, the next Gold item costs at least {TARGETS.MinItemIncomeSeconds} s of income`,
	#itemFailures == 0,
	if #itemFailures == 0 then "" else `(missed at {table.concat(itemFailures, ", ")})`
)

if missed == 0 then
	print("\nAll pacing targets met.")
elseif options.strict then
	print(`\n{missed} pacing target(s) missed.`)
	process.exit(1)
else
	print(`\n{missed} pacing target(s) missed (report only; pass --strict to fail on a miss).`)
end
