-- Long-horizon economy sim: how long the Gold ladder lasts.
-- Runs the REAL shared config modules outside Roblox (via Lune); the player model is
-- tools/sim/model.luau (shared with prestige.luau).
--
--   lune run tools/sim/longhorizon.luau                 report against the pacing targets
--   lune run tools/sim/longhorizon.luau --strict        exit 1 if any target is missed
--
-- Archetypes (model.luau has the full description of each):
--   (default)    guided: plays the way the game teaches it: the 7-step guide (welcome pull at
--                step 6, minute ~3-4), Rare counter bait at its real price, the Bait Crate at its
--                real price and stock, guide / daily quests, the login ladder, first-catch and
--                Index milestone Gold and bait, offline pay for one session a day, the rod's
--                Colossal bonus and pond fishing auras. --strict judges this archetype.
--   --payer      guided plus both Robux pond passes (+4 slots from minute 0); their income is
--                paid but not earned (P1-3). Report only (pacing targets are for free players).
--   --baseline   the pre-audit model, unchanged: pond income and sales only, no bait (unless the
--                chase flags below give it free), the welcome pull when the ladder reaches it
--
-- options: --runs N (200)  --hours H (20)  --reel P (0.85 reel success)  --cycle S (22)  --seed N (1)
--          --perfect P (0.3: share of landed catches that are Perfect; 1 = every catch, max combo)
--          --daily H    hours of play per calendar day (1): one session a day; maps play time onto
--                       the UTC calendar for seasonal species, and (guided) paces the login ladder,
--                       daily quests and offline pay
--          --baitseconds S (60)  guided: buy a Rare counter bundle when it costs <= S s of income
--          --crateshare F (0.1)  guided: spend up to F of each rotation's pond income on crates
--          --nooffline  guided without offline pay (a player who never leaves the game)
--          --cheapest   buy the cheaper of next slot / next pull first (default: slots first, with
--                       the split below)
--          --pullshare F (0.5)  guided: once the next Gold slot costs more than --splitminutes M (30)
--                       of pond income, F of every Gold income goes to rod pulls and the rest saves
--                       for the slot (0 = slots only: no paid pull before the last Gold slot)
--          --clear      always clear daytime weather (default: the real weather chain + day/night)
--          --noindex    leave out permanent Index Luck (the pre-Phase 2.1 model)
--          --norotate   every species is always in season (the rotation's effect)
--          --uniform    pick species uniformly within a tier (default: the server's discovery weighting)
--          --noretention  guided without the retention build's long loops (Logbook, Expeditions, the
--                       Secret Compass); --nopity keeps the Logbook and Expeditions but drops the Compass
--          free chase bait (baseline: its only chase bait; guided / payer: extra supply on top of the
--          crate and rewards, for the supply-ceiling sweep behind economy.luau's SUPPLY_CEILING):
--          --amethyst N  --phoenix N  --roe N   units per hour of play
--          --amethyststart N  --phoenixstart N  --roestart N   a lump at --rewardat M minutes (4)
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local process = require("@lune/process")
local Loader = require("./loader")
local Model = require("./model")
local requireNode = Loader.Require
local shared = Loader.Shared

local Rarities = requireNode(shared.Config.Rarities)
local Creatures = requireNode(shared.Config.Creatures)
local Rods = requireNode(shared.Config.Rods)
local PondConfig = requireNode(shared.Config.PondConfig)
local Weather = requireNode(shared.Config.Weather)
local MutationIndex = requireNode(shared.Config.MutationIndex)

-- Pacing targets ---------------------------------------------------------------------
-- From Phase 1.4 of reports/Reel It In improvement plan.md (a judgement call, to be
-- tuned with live retention data). Roblox's Home ranking (June 2026) rewards play
-- on days 2-7 and 8-28; at a typical 17-35 min of play a day, a Gold ladder that
-- ends in the first hour or two leaves those days with nothing to work toward.
-- Since the 2026-12-18 audit (P1-1) the targets are judged on the guided archetype.
-- 2026-12-19 (owner: 4 free slots, Gold slots to 14, a flat 35M pull, pity 50 / 100 / 200): the
-- slot-8 marker (>= 2 h) described the old 8-slot wall. The 14-slot ladder is judged on its two
-- ends instead: the first hour stays a slot every few minutes (EarlySlots), and the last Gold
-- slot is a long-horizon goal (LastSlot*), with no dead stretch between the late slots
-- (LateSlotGapMaxHours). The Mythic rod keeps its 8 h floor, now with a hard 200-pull pity:
-- its median is the time the pull budget reaches ~7B Gold (200 x 35M), so this is a check on
-- income, not on luck.
local TARGETS = {
	MythicRodMinHours = 8, -- median time to own the Mythic rod (unchanged)
	-- The last Gold slot (PondConfig.MaxGoldSlots, 14) takes 12-20 h of guided play (was: slot 8
	-- >= 2 h). The upper bound is judged only on runs of at least LastSlotMaxHours.
	LastSlotMinHours = 12,
	LastSlotMaxHours = 20,
	-- Early ladder: the median wait between consecutive Gold slots up to EarlySlots stays under
	-- MaxSlotGapMinutes (ECO-6: was slots 4-7 of the old ladder). Slot 9 is the old slot 8 after
	-- the save migration (PondConfig.LegacyFreeSlots).
	EarlySlots = 9,
	-- Late ladder: the median wait between consecutive slots after EarlySlots stays under this, so
	-- a 1-h-a-day player sees a new slot at least every five days.
	LateSlotGapMaxHours = 5,
	-- Before this hour, the cheapest Gold item still worth buying must cost at least
	-- this many seconds of pond income (otherwise purchases stop being decisions).
	-- Pulls are flat-priced since the tier rework, so a pull counts as the expected Gold to
	-- the next new rod (price / chance of a rod not owned yet), not as one ticket.
	MinItemIncomeSeconds = 60,
	ItemCheckUntilHours = 6,
	-- ECO-6 (audit): no long dead zone in the first hour. The median wait from one Gold slot to
	-- the next stays under this up to EarlySlots (a median first session is 17-35 min).
	MaxSlotGapMinutes = 25,
	-- F5 (retention build, Group C): the Secret Compass exists to cut the Secret Keeper tail. Judged
	-- only on runs of at least SecretKeeperHorizonHours (the 10 h --strict run cannot see it).
	SecretKeeperP90MaxHours = 20,
	SecretKeeperHorizonHours = 20,
}

-- Arguments ------------------------------------------------------------------------

-- perfect: no live data yet; 0.3 assumes a practised player keeps ~1 reel in 3 clean.
-- 200 runs: the Mythic rod is a ~0.2%-per-pull roll and about half of all runs own it by hour
-- 10, so with 60 runs the median jumped between ~7 h and "never" by seed; 200 runs keeps
-- --strict stable across seeds.
-- daily: a dedicated player at 1 h a day (the plan's typical day is 17-35 min), so 10 h
-- of play spans 10 calendar days and crosses at least one season change.
local defaults = Model.DefaultSettings()
local options = {
	runs = 200,
	hours = 20, -- was 10: the 14-slot ladder's last slot is a 12-20 h goal (TARGETS.LastSlot*)
	reel = defaults.reel,
	cycle = defaults.cycle,
	seed = 1,
	perfect = defaults.perfect,
	daily = defaults.daily,
	baitseconds = defaults.baitSeconds,
	crateshare = defaults.crateShare,
	amethyst = 0,
	phoenix = 0,
	roe = 0,
	amethyststart = 0,
	phoenixstart = 0,
	roestart = 0,
	rewardat = 4,
	pullshare = defaults.pullShare,
	splitminutes = defaults.splitMinutes,
}
local flags = {
	strict = false,
	cheapest = false,
	clear = false,
	noindex = false,
	norotate = false,
	uniform = false,
	baseline = false,
	payer = false,
	nooffline = false,
	noretention = false,
	nopity = false,
}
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
	assert(not (flags.baseline and flags.payer), "--baseline and --payer are different archetypes")
end

local settings = Model.DefaultSettings()
settings.archetype = if flags.baseline then "baseline" elseif flags.payer then "payer" else "guided"
settings.reel = options.reel
settings.cycle = options.cycle
settings.perfect = options.perfect
settings.daily = options.daily
settings.baitSeconds = options.baitseconds
settings.crateShare = options.crateshare
settings.offline = not flags.nooffline
settings.cheapest = flags.cheapest
settings.clear = flags.clear
settings.noindex = flags.noindex
settings.norotate = flags.norotate
settings.uniform = flags.uniform
settings.retention = not flags.noretention
settings.pity = not flags.nopity
settings.chaseRate = { StarlightRoe = options.roe, PhoenixEmber = options.phoenix, AmethystLure = options.amethyst }
settings.chaseLump =
	{ StarlightRoe = options.roestart, PhoenixEmber = options.phoenixstart, AmethystLure = options.amethyststart }
settings.rewardAt = options.rewardat
settings.pullShare = options.pullshare
settings.splitMinutes = options.splitminutes

math.randomseed(options.seed)
local rng = Loader.Random.new()
local HORIZON = math.floor(options.hours * 3600)
local CHECKPOINTS = { 600, 1800, 3600, 2 * 3600, 4 * 3600, 6 * 3600, 10 * 3600, 15 * 3600, 20 * 3600 }
local rodIds = Model.RodIds
local speciesCount, secretCount = Model.SpeciesCount, Model.SecretCount

type RunResult = Model.RunResult

local function runOnce(): RunResult
	local carry = Model.NewCarry(rng, settings)
	return Model.Run(rng, settings, carry, { horizon = HORIZON, checkpoints = CHECKPOINTS })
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
		-- Two decimals (36 s): slot 8's margin over the 2 h floor is minutes, not tenths.
		return string.format("%.2f h", seconds / 3600)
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
		"\n== Long-horizon economy (%s player): %d runs x %.0f h, %.0f%% reel success (%.0f%% Perfect), a cast every %ds, seed %d, %s, %s, %s, %s, %s ==",
		settings.archetype,
		options.runs,
		options.hours,
		options.reel * 100,
		options.perfect * 100,
		options.cycle,
		options.seed,
		if flags.cheapest
			then "cheapest-first buying"
			elseif settings.pullShare > 0 then string.format(
				"slots first, %.0f%% to pulls while the next slot is > %d min of income",
				settings.pullShare * 100,
				settings.splitMinutes
			)
			else "slots-first buying",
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
local secretKeeperP90: number? = nil
if settings.archetype ~= "baseline" and settings.retention then
	-- Retention build (Group C): Expeditions and the Secret Compass.
	for _, chainId in { "River", "Abyss" } do
		row(`{chainId} Expedition finished (Compass)`, function(run)
			return run.expeditionDone[chainId]
		end)
	end
	local values = milestoneTimes(function(run)
		return run.allSecrets
	end)
	secretKeeperP90 = percentile(table.clone(values), 0.9)
	print(
		string.format(
			"    Secret Keeper spread: p25 %s / p50 %s / p75 %s / p90 %s",
			formatTime(percentile(table.clone(values), 0.25)),
			formatTime(percentile(table.clone(values), 0.5)),
			formatTime(percentile(table.clone(values), 0.75)),
			formatTime(secretKeeperP90)
		)
	)
	local fired, pitySecrets, pages, weeklyDone, weeklyRolled = 0, 0, 0, 0, 0
	for _, run in results do
		fired += run.pityFired
		pitySecrets += run.pitySecrets
		pages += run.logbookPages
		weeklyDone += run.weeklyDone
		weeklyRolled += run.weeklyRolled
	end
	print(
		string.format(
			"    Secret Compass: %.2f guaranteed casts a run (%.2f landed); Logbook: %.1f pages a run, %d/%d weekly goals done",
			fired / options.runs,
			pitySecrets / options.runs,
			pages / options.runs,
			weeklyDone,
			weeklyRolled
		)
	)
end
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
		local lucks, cellCounts, pullSeconds = {}, {}, {}
		for _, run in results do
			table.insert(incomes, run.income[mark] or 0)
			table.insert(pullSeconds, run.pullSeconds[mark] or math.huge)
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
				"    %8s   %12s Gold/s   next item %s   (%d/%d runs had nothing left to buy)   one pull %.0f s   Index +%.1f%% Luck, %d/%d cells",
				formatTime(mark),
				formatNumber(median(incomes) or 0),
				itemText,
				finished,
				options.runs,
				math.min(median(pullSeconds) or math.huge, 99_999),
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
		local ids = {}
		for baitId in totals do
			table.insert(ids, baitId)
		end
		table.sort(ids, function(a, b)
			return totals[a] > totals[b]
		end)
		local parts = {}
		for _, baitId in ids do
			table.insert(parts, string.format("%s %.1f", baitId, totals[baitId] / options.runs))
		end
		print("  Bait used per run (mean): " .. table.concat(parts, " | "))
	end
	if settings.archetype ~= "baseline" then
		local crates, earned, unearned = 0, 0, 0
		local by: { [string]: number } = {}
		local spent: { [string]: number } = {}
		for _, run in results do
			crates += run.crates
			earned += run.earned
			unearned += run.unearned
			for source, gold in run.goldBy do
				by[source] = (by[source] or 0) + gold
			end
			for sink, gold in run.spentBy do
				spent[sink] = (spent[sink] or 0) + gold
			end
		end
		local function shares(map: { [string]: number }): string
			local total = 0
			local ids = {}
			for id, value in map do
				total += value
				table.insert(ids, id)
			end
			table.sort(ids, function(a, b)
				return map[a] > map[b]
			end)
			local parts = {}
			for _, id in ids do
				table.insert(parts, string.format("%s %.1f%%", id, map[id] / math.max(total, 1) * 100))
			end
			return table.concat(parts, " | ")
		end
		print(string.format("  Bait Crates opened per run (mean): %.0f", crates / options.runs))
		print("  Gold by source: " .. shares(by))
		print("  Gold by sink:   " .. shares(spent))
		print(
			string.format(
				"  Earned (board, Pearls) %.1f%% / paid but not earned %.1f%%",
				earned / math.max(earned + unearned, 1) * 100,
				unearned / math.max(earned + unearned, 1) * 100
			)
		)
		local welcome = milestone(function(run)
			return run.welcomePullAt
		end)
		local guide = milestone(function(run)
			return run.guideDoneAt
		end)
		print(`  Welcome pull at {formatTime(welcome)}, guide finished at {formatTime(guide)} (medians)`)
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

print(`\n  Pacing targets (Phase 1.4, reports/Reel It In improvement plan.md), {settings.archetype} player:`)
local missed = 0
local function target(label: string, ok: boolean, detail: string)
	if not ok then
		missed += 1
	end
	print(string.format("    %s  %s  %s", if ok then "ok  " else "MISS", label, detail))
end
local lastSlotTime = milestone(function(run)
	return run.slots[PondConfig.MaxGoldSlots]
end)
target(
	`Mythic rod takes at least {TARGETS.MythicRodMinHours} h`,
	mythicRodTime == nil or mythicRodTime >= TARGETS.MythicRodMinHours * 3600,
	`(median {formatTime(mythicRodTime)})`
)
target(
	`the last Gold slot ({PondConfig.MaxGoldSlots}) takes at least {TARGETS.LastSlotMinHours} h`,
	(lastSlotTime == nil and options.hours >= TARGETS.LastSlotMinHours)
		or (lastSlotTime ~= nil and lastSlotTime >= TARGETS.LastSlotMinHours * 3600),
	`(median {formatTime(lastSlotTime)})`
)
if options.hours >= TARGETS.LastSlotMaxHours then
	target(
		`the last Gold slot ({PondConfig.MaxGoldSlots}) comes within {TARGETS.LastSlotMaxHours} h`,
		lastSlotTime ~= nil and lastSlotTime <= TARGETS.LastSlotMaxHours * 3600,
		`(median {formatTime(lastSlotTime)})`
	)
end
-- ECO-6: the longest median wait between consecutive early Gold slots, and between late ones.
local function worstGapBetween(first: number, last: number): (number, string)
	local worst, label = 0, ""
	for slot = first, last do
		local gap = milestone(function(run)
			local a, b = run.slots[slot - 1], run.slots[slot]
			return if a and b then b - a else nil
		end)
		if gap and gap > worst then
			worst, label = gap, `slot {slot - 1} -> {slot}`
		end
	end
	return worst, label
end
local earlyGap, earlyLabel = worstGapBetween(PondConfig.FreeSlots + 2, TARGETS.EarlySlots)
target(
	`the wait between Gold slots {PondConfig.FreeSlots + 1}-{TARGETS.EarlySlots} stays under {TARGETS.MaxSlotGapMinutes} min`,
	earlyGap <= TARGETS.MaxSlotGapMinutes * 60,
	`(longest median gap {formatTime(earlyGap)}, {earlyLabel})`
)
local lateGap, lateLabel = worstGapBetween(TARGETS.EarlySlots + 1, PondConfig.MaxGoldSlots)
target(
	`the wait between Gold slots {TARGETS.EarlySlots}-{PondConfig.MaxGoldSlots} stays under {TARGETS.LateSlotGapMaxHours} h`,
	lateGap <= TARGETS.LateSlotGapMaxHours * 3600,
	`(longest median gap {formatTime(lateGap)}, {lateLabel})`
)
target(
	`before hour {TARGETS.ItemCheckUntilHours}, the next Gold item costs at least {TARGETS.MinItemIncomeSeconds} s of income`,
	#itemFailures == 0,
	if #itemFailures == 0 then "" else `(missed at {table.concat(itemFailures, ", ")})`
)
if secretKeeperP90 ~= nil and options.hours >= TARGETS.SecretKeeperHorizonHours and settings.pity then
	target(
		`Secret Keeper p90 under {TARGETS.SecretKeeperP90MaxHours} h (the Secret Compass cuts the tail)`,
		secretKeeperP90 <= TARGETS.SecretKeeperP90MaxHours * 3600,
		`(p90 {formatTime(secretKeeperP90)})`
	)
end

if missed == 0 then
	print("\nAll pacing targets met.")
elseif flags.strict and settings.archetype == "payer" then
	-- The targets are for free players; a payer run is a report (P1-3: pass slots are not earned).
	print(`\n{missed} pacing target(s) missed by the payer (report only).`)
elseif flags.strict then
	print(`\n{missed} pacing target(s) missed.`)
	process.exit(1)
else
	print(`\n{missed} pacing target(s) missed (report only; pass --strict to fail on a miss).`)
end
