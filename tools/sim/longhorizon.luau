-- Long-horizon economy sim: how long the Gold ladder lasts for a dedicated player.
-- Runs the REAL shared config modules outside Roblox (via Lune).
--
--   lune run tools/sim/longhorizon.luau                 report against the pacing targets
--   lune run tools/sim/longhorizon.luau --strict        exit 1 if any target is missed
--   options: --runs N (200)  --hours H (10)  --reel P (0.85 reel success)  --cycle S (22)  --seed N (1)
--            --perfect P (0.3: share of landed catches that are Perfect; 1 = every catch, max combo)
--            --cheapest   buy the cheaper of next slot / next pull first (default: slots first)
--            --clear      always clear daytime weather (default: the real weather chain + day/night)
--            --noindex    leave out permanent Index Luck (the pre-Phase 2.1 model)
--            --daily H    hours of play per calendar day (1): maps play time onto the UTC
--                         calendar for seasonal species (Config/Seasons.luau); each run
--                         starts at a random point of the two-week rotation
--            --norotate   every species is always in season (the rotation's effect)
--            --uniform    pick species uniformly within a tier (before Creatures.Discovery weighted
--                         uncaught species up); default is the server's discovery-weighted pick
--            chase baits (off by default, so --strict is the no-bait model it always was); they read
--            the real Baits config (rarity floor, tilt, Mythic odds, weight, Void-Touched) and are
--            used greedily, Starlight Roe first, then Phoenix Ember, then Amethyst Lure:
--            --amethyst N  --phoenix N  --roe N   units a player gets per hour of play (a steady
--                         supply, e.g. the Merchant rotation: reports/Epic and Legend bait design.md)
--            --amethyststart N  --phoenixstart N  --roestart N   a lump of units granted at
--            --rewardat M minutes (4): a quest or Index reward, to see what an early reward does
--
-- economy.luau checks the first hour (slot pacing). This one follows a player past
-- slot 8 into rods and fusion, and checks the targets below. The model is greedy
-- and optimistic about spending, and pessimistic about income:
--   * one cast every --cycle seconds; each bite is landed with probability --reel
--   * a landed catch is a Perfect with probability --perfect: it gets the real
--     ReelMastery weight bump at the running combo (a lost fish or a non-Perfect
--     catch resets the combo), so Perfect income is in every number below
--   * the best fish stay in the pond, the rest are sold at the Appraiser
--   * Gold buys, in order: the next pond slot; then rod pulls until every rod is
--     owned (the free welcome pull first, then a 10-pull whenever it is affordable,
--     else a single pull, at the real flat Rods.GetPullCost price); then the cheapest
--     fusion shard (Rods.FuseCost) until every rod is at max stars.
--     --cheapest interleaves slots and pulls, cheapest first, as a player who pulls
--     early would.
--   * weather follows the server chain (Weather.RollNext / RollDuration) from a fresh
--     server, and the clock runs the day/night cycle, so Storm-Charged, the weather
--     mutation multiplier, the Rare+ bonus and night-only Bioluminescent all apply
--   * always fishes with the luckiest owned rod, no bait
--   * permanent Index Luck applies (Phase 2.1): discovery milestones are claimed the
--     moment they complete, and Mutation Index tiers count from the catches, as
--     IndexService.GetPermanentLuckBonus does (--noindex turns this off)
--   * no quests, dailies, Index Gold or bait, blessings, friend bonus or offline pay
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
local Baits = requireNode(shared.Config.Baits)
local PondConfig = requireNode(shared.Config.PondConfig)
local Weather = requireNode(shared.Config.Weather)
local IndexRewards = requireNode(shared.Config.IndexRewards)
local MutationIndex = requireNode(shared.Config.MutationIndex)
local Seasons = requireNode(shared.Config.Seasons)
local ReelMastery = requireNode(shared.Config.ReelMastery)
local Weighted = requireNode(shared.Util.Weighted)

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
	-- Pulls are flat-priced since the tier rework, so a pull counts as the expected Gold to
	-- the next new rod (price / chance of a rod not owned yet), not as one ticket.
	MinItemIncomeSeconds = 60,
	ItemCheckUntilHours = 6,
}

-- Arguments ------------------------------------------------------------------------

-- perfect: no live data yet; 0.3 assumes a practised player keeps ~1 reel in 3 clean
-- (Commons are most catches and the easiest to keep in the zone). Run --perfect 1 for
-- the ceiling.
-- 200 runs: the Mythic rod is a ~0.2%-per-pull roll (Rods.luau GACHA_WEIGHTS) and about half
-- of all runs own it by hour 10, so with 60 runs the median jumped between ~7 h and "never" by seed (Phase 2
-- merge); 200 runs (~30 s) keeps --strict stable across seeds 1-5.
-- daily: a dedicated player at 1 h a day (the plan's typical day is 17-35 min), so 10 h
-- of play spans 10 calendar days and crosses at least one season change.
local options = {
	runs = 200,
	hours = 10,
	reel = 0.85,
	cycle = 22,
	seed = 1,
	perfect = 0.3,
	daily = 1,
	amethyst = 0,
	phoenix = 0,
	roe = 0,
	amethyststart = 0,
	phoenixstart = 0,
	roestart = 0,
	rewardat = 4,
}
local flags = { strict = false, cheapest = false, clear = false, noindex = false, norotate = false, uniform = false }
do
	local args = process.args
	local index = 1
	while index <= #args do
		local flag = args[index]
		local name = string.match(flag, "^%-%-(%a+)$")
		if name and flags[name] ~= nil then
			flags[name] = true
		else
			local value = tonumber(args[index + 1])
			if not name or options[name] == nil or not value then
				error(`unknown or malformed option "{flag}"; see the header of tools/sim/longhorizon.luau`)
			end
			options[name] = value
			index += 1
		end
		index += 1
	end
	assert(options.reel > 0 and options.reel <= 1, "--reel must be in (0, 1]")
	assert(options.perfect >= 0 and options.perfect <= 1, "--perfect must be in [0, 1]")
	assert(options.daily > 0 and options.daily <= 24, "--daily must be in (0, 24]")
end

math.randomseed(options.seed)
local rng = Loader.Random.new()
local HORIZON = math.floor(options.hours * 3600)
local CHECKPOINTS = { 600, 1800, 3600, 2 * 3600, 4 * 3600, 6 * 3600, 10 * 3600 }
local CLOCK_HOURS_PER_SECOND = 24 / Weather.DayLengthSeconds

-- Rod roster, ordered by rarity, and the Mythic rod (the end of the rod ladder).
local rodIds: { string } = {}
for id in Rods.Defs do
	table.insert(rodIds, id)
end
table.sort(rodIds, function(a, b)
	return Rarities.Info[Rods.Defs[a].rarity].order < Rarities.Info[Rods.Defs[b].rarity].order
end)
-- Run 1 fishes the two starting waters only: the Ember Grotto (Thermal, plan 3.2) opens
-- after a Tide Reset, so this sim never casts there and "all species" means these.
local RUN1_BIOMES = { "Freshwater", "Saltwater" }
-- "All species" is the Basin Bestiary (CompleteAll): Secret species (about 1 in 5,000 casts)
-- are out of it and have their own milestone (Secret Keeper), timed separately below.
local speciesCount, secretCount = 0, 0
for _, species in Creatures.List do
	if table.find(RUN1_BIOMES, species.biome) then
		if Rarities.CountsForCompletion(species.rarity) then
			speciesCount += 1
		else
			secretCount += 1
		end
	end
end

-- One run --------------------------------------------------------------------------

type RunResult = {
	slots: { [number]: number }, -- slot -> second it was bought
	rods: { [string]: number }, -- rod id -> second it was first owned
	allSpecies: number?,
	firstSecret: number?, -- first Secret catch (either water)
	allSecrets: number?, -- both starting-water Secrets (Secret Keeper)
	secretsFound: number?,
	ladderDone: number?, -- every slot bought, every rod owned and at max stars
	income: { [number]: number }, -- checkpoint -> gold/s
	indexLuck: { [number]: number }, -- checkpoint -> permanent Index Luck
	cells: { [number]: number }, -- checkpoint -> Mutation Index cells filled
	cheapestItem: { [number]: number? }, -- checkpoint -> seconds of income (nil = nothing left)
	pulls: number,
	casts: number,
	catches: number,
	perfects: number,
	weatherSeconds: { [string]: number },
	baitsUsed: { [string]: number },
}

-- The chase baits, from the real config. Order = priority when several are in stock.
local CHASE_BAITS = { "StarlightRoe", "PhoenixEmber", "AmethystLure" }
local CHASE_RATE: { [string]: number } = {
	StarlightRoe = options.roe,
	PhoenixEmber = options.phoenix,
	AmethystLure = options.amethyst,
}
local CHASE_LUMP: { [string]: number } = {
	StarlightRoe = options.roestart,
	PhoenixEmber = options.phoenixstart,
	AmethystLure = options.amethyststart,
}

-- Rod map x bait map (affinity multiplies; unlocks OR together), as FishingService.mergeAffinity.
local function mergeMap(a: any, b: any, multiply: boolean): any
	local merged = {}
	for _, source in { a, b } do
		if source then
			for key, value in source do
				if multiply then
					merged[key] = (merged[key] or 1) * value
				else
					merged[key] = merged[key] or value
				end
			end
		end
	end
	return merged
end

local function runOnce(): RunResult
	local result: RunResult = {
		slots = {},
		rods = { [Rods.Starter] = 0 },
		income = {},
		indexLuck = {},
		cells = {},
		cheapestItem = {},
		pulls = 0,
		casts = 0,
		catches = 0,
		perfects = 0,
		weatherSeconds = {},
		baitsUsed = {},
	}
	local baitStock: { [string]: number } = { StarlightRoe = 0, PhoenixEmber = 0, AmethystLure = 0 }
	local gold, slots = 0, PondConfig.FreeSlots
	local pond: { any } = {}
	local income = 0
	local discovered, discoveredCount = {}, 0
	local indexStats: { [string]: any } = {}
	local indexLuck = 0
	local owned: { [string]: { stars: number, shards: number } } = { [Rods.Starter] = { stars = 1, shards = 0 } }
	local pity = 0
	local pullsBought = 0
	local bestRod = Rods.Starter
	local checkpoint = 1
	local combo = 0 -- consecutive Perfects (ReelMastery.Combo)

	-- Seasonal species: play time maps onto the UTC calendar at --daily hours a day,
	-- from a random point of the longest rotation cycle.
	local longestCycle = 1
	for _, rotation in Seasons.List do
		longestCycle = math.max(longestCycle, rotation.periodSeconds)
	end
	local calendarStart = Seasons.Anchor + rng:NextNumber() * longestCycle
	local calendarPerPlaySecond = 24 / options.daily
	-- The server's pick: species not caught yet weigh Creatures.Discovery.UndiscoveredWeight
	-- (FishingService passes profile.discovered); --uniform drops the weighting.
	local function rollSpecies(biome: any, rarity: any, time: number): any
		local index = if flags.uniform then nil else discovered
		if flags.norotate then
			-- Every species always in its pool (the roster without the rotation).
			for order = Rarities.Info[rarity].order, 1, -1 do
				local pool = Creatures.GetPool(biome, Rarities.Order[order])
				if #pool > 0 then
					if index == nil then
						return pool[rng:NextInteger(1, #pool)]
					end
					return pool[Weighted.PickIndex(rng, Creatures.SpeciesWeights(pool, index))]
				end
			end
		end
		return Creatures.RollSpecies(rng, biome, rarity, calendarStart + time * calendarPerPlaySecond, index)
	end

	-- Server weather and clock, as WeatherService runs them on a fresh server.
	local weather = Weather.Calm
	local weatherEnds = if flags.clear then math.huge else Weather.OpeningCalmSeconds
	local clock = Weather.StartClockTime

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

	-- Next thing this player would spend Gold on (nil = ladder done) and its price.
	-- A pull is priced as a single pull; the spend loop upgrades it to a 10-pull
	-- whenever that is affordable too.
	local function nextPurchase(): (string?, number)
		local slotCost = PondConfig.SlotCosts[slots + 1]
		local pulling = not allRodsOwned()
		local pullCost = if pulling then Rods.GetPullCost(pullsBought) else math.huge
		if slotCost and (not flags.cheapest or slotCost <= pullCost) then
			return "slot", slotCost
		end
		if pulling then
			return "pull", pullCost
		end
		local fuseId, fuseCost = cheapestFusion()
		if fuseId then
			return "fuse", fuseCost
		end
		return nil, 0
	end

	local function pullOnce(time: number, welcome: boolean?)
		result.pulls += 1
		local rodId, newPity = Rods.RollPull(rng, pity, nil, if welcome then Rods.WelcomeMinRarity() else nil)
		pity = newPity
		local state = owned[rodId]
		if state then
			local duplicate = Rods.ApplyDuplicate(state, Rods.Defs[rodId])
			gold += duplicate.refundGold
		else
			owned[rodId] = { stars = 1, shards = 0 }
			result.rods[rodId] = time
		end
	end

	local nextCast = options.cycle
	for time = 1, HORIZON do
		gold += income
		for _, baitId in CHASE_BAITS do
			baitStock[baitId] += CHASE_RATE[baitId] / 3600
		end
		if time == math.floor(options.rewardat * 60) then
			for _, baitId in CHASE_BAITS do
				baitStock[baitId] += CHASE_LUMP[baitId]
			end
		end
		result.weatherSeconds[weather] = (result.weatherSeconds[weather] or 0) + 1
		if time >= weatherEnds then
			weather = Weather.RollNext(rng, weather)
			weatherEnds = time + Weather.RollDuration(rng, weather)
		end
		clock = (clock + CLOCK_HOURS_PER_SECOND) % 24

		if time >= nextCast then
			nextCast += options.cycle
			result.casts += 1
			-- A chase bait is spent on the cast and never refunded after a lost fish (the bite
			-- reveals the rarity), so a failed reel costs the unit too.
			local bait: any = nil
			for _, baitId in CHASE_BAITS do
				if baitStock[baitId] >= 1 then
					baitStock[baitId] -= 1
					bait = Baits.Defs[baitId]
					result.baitsUsed[baitId] = (result.baitsUsed[baitId] or 0) + 1
					break
				end
			end
			local landed = rng:NextNumber() < options.reel
			if not landed then
				combo = 0 -- a lost fish breaks the streak
			end
			if landed then
				result.catches += 1
				local stats = Rods.GetStats(bestRod, owned[bestRod].stars)
				local rodDef = Rods.Defs[bestRod]
				local weatherDef = Weather.Get(weather)
				local biome = RUN1_BIOMES[if rng:NextNumber() < 0.5 then 1 else 2] -- same draw as before Thermal
				local rarity = Creatures.RollRarity(rng, {
					luck = stats.luck * (1 + indexLuck),
					rarePlusBonus = weatherDef.rarePlusBonus,
					rarityMultipliers = if bait then bait.rarityMultipliers else nil,
					minRarity = if bait then bait.minRarity else nil,
					floorTilt = if bait then bait.floorTilt else nil,
				})
				local species = rollSpecies(biome, rarity, time)
				local ratio, colossal = Creatures.RollWeightRatio(
					rng,
					stats.weight * (if bait and bait.weightPowerMult then bait.weightPowerMult else 1),
					if bait then bait.minWeightRatio else nil
				)
				if rng:NextNumber() < options.perfect then
					combo = ReelMastery.NextCombo(combo)
					result.perfects += 1
					ratio = ReelMastery.ApplyPerfectRatio(ratio, colossal, ReelMastery.PerfectBonus(combo))
				else
					combo = 0
				end
				-- Stacking (2026-12-18): the server's RollAll, valued by CombinedMultiplier in BaseIncome.
				local mutations = Mutations.RollAll(rng, {
					mutationBonus = stats.mutationBonus,
					isNight = not flags.clear and Weather.IsNight(clock),
					weather = weather,
					affinity = mergeMap(rodDef.mutationAffinity, if bait then bait.mutationAffinity else nil, true),
					unlocked = mergeMap(rodDef.unlocksMutations, if bait then bait.unlocksMutations else nil, false),
				})
				local caught = {
					uid = "sim",
					speciesId = species.id,
					weight = species.baseWeight * ratio,
					mutation = Mutations.Primary(mutations),
					mutations = mutations,
					colossal = colossal,
					caughtAt = 0,
				}
				if not discovered[species.id] then
					discovered[species.id] = true
					if Rarities.CountsForCompletion(species.rarity) then
						discoveredCount += 1
						if discoveredCount == speciesCount then
							result.allSpecies = time
						end
					else
						result.secretsFound = (result.secretsFound or 0) + 1
						result.firstSecret = result.firstSecret or time
						if result.secretsFound == secretCount then
							result.allSecrets = time
						end
					end
				end
				local stat = indexStats[species.id]
				if not stat then
					stat = { count = 0, bestWeight = 0, mutations = {} }
					indexStats[species.id] = stat
				end
				-- One Mutation Index cell per mutation on the catch (IndexService); none = Normal.
				if #mutations == 0 then
					stat.mutations.Normal = true
				end
				for _, id in mutations do
					stat.mutations[id] = true
				end
				if colossal then
					stat.colossal = true
				end
				if not flags.noindex then
					local fromMilestones = 0
					for _, def in IndexRewards.Milestones do
						local _, _, done = IndexRewards.GetProgress(def, discovered)
						if done then
							fromMilestones += def.reward.luckBonus
						end
					end
					indexLuck = MutationIndex.TotalLuck(fromMilestones, MutationIndex.Summarize(indexStats).luck)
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
			if kind == "slot" then
				gold -= cost
				slots += 1
				result.slots[slots] = time
			elseif kind == "pull" then
				-- The first pull is the free welcome pull (Rods.IsWelcomePull), always a single.
				local welcome = Rods.IsWelcomePull(pullsBought, 1)
				local multiCost = Rods.GetMultiCost(pullsBought)
				local count = if not welcome and gold >= multiCost then Rods.Gacha.MultiCount else 1
				gold -= if count == 1 then cost else multiCost
				pullsBought += count
				for index = 1, count do
					pullOnce(time, welcome and index == 1)
				end
				refreshBestRod()
			else
				gold -= cost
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
			result.indexLuck[mark] = indexLuck
			result.cells[mark] = MutationIndex.Summarize(indexStats).cells
			local kind, cost = nextPurchase()
			if kind == "pull" then
				-- Pulls are flat-priced tickets: the decision is the next NEW rod, so price it as
				-- the expected Gold to one (pull price / chance a pull is a rod not yet owned).
				local newChance = 0
				for _, entry in Rods.GetPullOdds(pity) do
					if not owned[entry.rodId] then
						newChance += entry.pct / 100
					end
				end
				cost = if newChance > 0 then cost / newChance else math.huge
			end
			result.cheapestItem[mark] = if kind and income > 0 then cost / income else nil
			checkpoint += 1
		end
	end
	return result
end

-- Aggregate ------------------------------------------------------------------------

local function percentile(values: { number }, p: number): number?
	if #values == 0 then
		return nil
	end
	table.sort(values)
	local position = 1 + (#values - 1) * p
	local lo, hi = values[math.floor(position)], values[math.ceil(position)]
	if lo == math.huge or hi == math.huge then
		return if position - math.floor(position) == 0 then lo else math.huge
	end
	return lo + (hi - lo) * (position - math.floor(position))
end

local function median(values: { number }): number?
	return percentile(values, 0.5)
end

local function formatTime(seconds: number?): string
	if not seconds or seconds == math.huge then
		return "never"
	end
	if seconds >= 3600 then
		return string.format("%.1f h", seconds / 3600)
	end
	return string.format("%.1f min", seconds / 60)
end

local function formatNumber(n: number): string
	if n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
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

-- Per-run times for a milestone; runs that never reach it count as "after the horizon".
local function milestoneTimes(pick: (RunResult) -> number?): ({ number }, number)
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
	return values, reached
end

local function milestone(pick: (RunResult) -> number?): (number?, number)
	local values, reached = milestoneTimes(pick)
	local m = median(values)
	return if m and m ~= math.huge then m else nil, reached
end

print(
	string.format(
		"\n== Long-horizon economy: %d runs x %.0f h, %.0f%% reel success (%.0f%% Perfect), a cast every %ds, seed %d, %s, %s, %s, %s, %s ==",
		options.runs,
		options.hours,
		options.reel * 100,
		options.perfect * 100,
		options.cycle,
		options.seed,
		if flags.cheapest then "cheapest-first buying" else "slots-first buying",
		if flags.clear then "always clear daytime" else "real weather + day/night",
		if flags.noindex then "no Index Luck" else "Index Luck on",
		if flags.norotate then "no seasons" else `seasons at {options.daily} h of play a day`,
		if flags.uniform then "uniform species pick" else `uncaught species x{Creatures.Discovery.UndiscoveredWeight}`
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
local mythicRodId: string? = nil
for _, id in rodIds do
	local def = Rods.Defs[id]
	if id ~= Rods.Starter then
		local value = row(`{def.name} ({def.rarity})`, function(run)
			return run.rods[id]
		end)
		if def.rarity == "Mythic" then
			mythicRodTime = value
			mythicRodId = id
		end
	end
end
row(`all {speciesCount} species discovered (Secrets aside)`, function(run)
	return run.allSpecies
end)
row("first Secret caught", function(run)
	return run.firstSecret
end)
row(`both {secretCount} Secrets caught (Secret Keeper)`, function(run)
	return run.allSecrets
end)
row("Gold ladder finished (all bought)", function(run)
	return run.ladderDone
end)
if mythicRodId then
	local values = milestoneTimes(function(run)
		return run.rods[mythicRodId :: string]
	end)
	print(
		string.format(
			"    Mythic rod spread: p25 %s / p50 %s / p75 %s / p90 %s",
			formatTime(percentile(table.clone(values), 0.25)),
			formatTime(percentile(table.clone(values), 0.5)),
			formatTime(percentile(table.clone(values), 0.75)),
			formatTime(percentile(table.clone(values), 0.9))
		)
	)
end
if mythicRodId then
	-- Bait supply should not move this: the rod is a ~0.2%-per-pull roll, not a bait outcome.
	local by8, by10 = 0, 0
	for _, run in results do
		local reached = run.rods[mythicRodId :: string]
		if reached and reached <= 8 * 3600 then
			by8 += 1
		end
		if reached and reached <= 10 * 3600 then
			by10 += 1
		end
	end
	print(string.format("    Mythic rod owned by 8 h: %d/%d, by 10 h: %d/%d", by8, options.runs, by10, options.runs))
end

print("\n  At each checkpoint (median): pond income, and the cheapest Gold item still to buy")
local itemFailures: { string } = {}
for _, mark in CHECKPOINTS do
	if mark <= HORIZON then
		local incomes, items, finished = {}, {}, 0
		local lucks, cellCounts = {}, {}
		for _, run in results do
			table.insert(incomes, run.income[mark] or 0)
			table.insert(lucks, run.indexLuck[mark] or 0)
			table.insert(cellCounts, run.cells[mark] or 0)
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
				"    %8s   %12s Gold/s   next item %s   (%d/%d runs had nothing left to buy)   Index +%.1f%% Luck, %d/%d cells",
				formatTime(mark),
				formatNumber(median(incomes) or 0),
				itemText,
				finished,
				options.runs,
				(median(lucks) or 0) * 100,
				median(cellCounts) or 0,
				MutationIndex.TotalCells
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
local weatherTotals: { [string]: number } = {}
for _, run in results do
	pullsTotal += run.pulls
	for id, seconds in run.weatherSeconds do
		weatherTotals[id] = (weatherTotals[id] or 0) + seconds
	end
end
print(string.format("\n  Rod pulls per run: mean %s", formatNumber(pullsTotal / options.runs)))
do
	local totals: { [string]: number } = {}
	for _, run in results do
		for baitId, used in run.baitsUsed do
			totals[baitId] = (totals[baitId] or 0) + used
		end
	end
	if next(totals) ~= nil then
		local parts = {}
		for _, baitId in CHASE_BAITS do
			table.insert(parts, string.format("%s %.1f", baitId, (totals[baitId] or 0) / options.runs))
		end
		print("  Chase baits used per run (mean): " .. table.concat(parts, " | "))
	end
end
do
	local parts = {}
	for _, id in Weather.Order do
		table.insert(parts, string.format("%s %.1f%%", id, (weatherTotals[id] or 0) / (HORIZON * options.runs) * 100))
	end
	print("  Weather time share (sampled): " .. table.concat(parts, " | "))
end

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
elseif flags.strict then
	print(`\n{missed} pacing target(s) missed.`)
	process.exit(1)
else
	print(`\n{missed} pacing target(s) missed (report only; pass --strict to fail on a miss).`)
end
