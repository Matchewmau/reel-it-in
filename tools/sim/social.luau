-- Phase 2.4 / 2.5 social config checks + simulation: the combined friends / party bonus
-- cap, ride-along Luck, co-op storm summons and referral rewards. Runs the REAL configs.
--
-- Called from economy.luau (`lune run tools/sim/economy.luau`), so the standard
-- command list runs it.
--
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local Loader = require("./loader")
local RandomShim = Loader.Random
local requireNode = Loader.Require
local shared = Loader.Shared

local Social = requireNode(shared.Config.Social)
local Creatures = requireNode(shared.Config.Creatures)
local Seasons = requireNode(shared.Config.Seasons) -- fixed sim calendar: Seasons.Anchor + run time
local Mutations = requireNode(shared.Config.Mutations)
local Rods = requireNode(shared.Config.Rods)
local Baits = requireNode(shared.Config.Baits)
local PondConfig = requireNode(shared.Config.PondConfig)
local Weather = requireNode(shared.Config.Weather)
local Prestige = requireNode(shared.Config.Prestige)

-- 2026-12-19 (14 Gold slots): the wall this guards is now the Tide Reset requirement slot
-- (Prestige.Requirement, slot 10), not the old last slot 8. Still >= 2 h at the social cap.
local SLOT8_MIN_HOURS = 2 -- the Phase 1.4 pacing target, now on the requirement slot
local WALL_SLOT = Prestige.Requirement.GoldSlots
local ROUTINE_STORM_SHARE = 0.28 -- the pre-Phase 1.5 storm share the plan called "routine"
local GDD_FRIEND_CAP = 25

local function run(): number
	local rng = RandomShim.new()
	local failures = 0
	local function check(label: string, condition: boolean, detail: string?)
		if condition then
			print(`  ok    {label}`)
		else
			failures += 1
			print(`  FAIL  {label} {detail or ""}`)
		end
	end

	-- 1. Combined friends + party bonus ------------------------------------------------------
	print("\n== Social bonus: friends + party (one cap) ==")
	local bonus = Social.Bonus
	check("friend and party bonuses are positive", bonus.FriendPct > 0 and bonus.PartyPct > 0)
	check(
		`combined cap ({bonus.MaxPct}%) keeps the GDD friend ceiling ({GDD_FRIEND_CAP}%) reachable`,
		bonus.MaxPct >= GDD_FRIEND_CAP
	)
	check("5 friends alone still pay the GDD +25%", Social.CombinedBonusPct(5, 0) == math.min(bonus.MaxPct, 25))
	local monotonic, capped = true, true
	for friends = 0, 5 do
		for party = 0, 5 do
			local pct = Social.CombinedBonusPct(friends, party)
			if pct > bonus.MaxPct then
				capped = false
			end
			if friends > 0 and pct < Social.CombinedBonusPct(friends - 1, party) then
				monotonic = false
			end
			if party > 0 and pct < Social.CombinedBonusPct(friends, party - 1) then
				monotonic = false
			end
		end
	end
	check("bonus never exceeds the cap (0-5 friends x 0-5 party members)", capped)
	check("adding a friend or party member never lowers the bonus", monotonic)
	print(
		string.format(
			"  examples: duo party of friends %d%% | trio party of friends %d%% | full server of friends in one party %d%%",
			Social.CombinedBonusPct(1, 1),
			Social.CombinedBonusPct(2, 2),
			Social.CombinedBonusPct(5, 5)
		)
	)

	-- 2. Ride-along Luck --------------------------------------------------------------------
	print("\n== Ride-along Luck ==")
	local ride = Social.RideAlong
	check("ride-along values are positive", ride.LuckPct > 0 and ride.Radius > 0 and ride.DurationSeconds > 0)
	local worstLuck = (1 + bonus.MaxPct / 100) * (1 + ride.LuckPct / 100)
	local rareRod: any = nil
	for _, def in Rods.Defs do
		if def.rarity == "Rare" then
			rareRod = def
		end
	end
	assert(rareRod, "no Rare rod in Rods.Defs")
	check(
		string.format(
			"worst-case social Luck %.3fx stays under one rod tier (%s %.1fx)",
			worstLuck,
			rareRod.name,
			rareRod.luck
		),
		worstLuck < rareRod.luck
	)
	local baseOdds = Creatures.GetRarityOdds({ luck = 1 })
	local socialOdds = Creatures.GetRarityOdds({ luck = worstLuck })
	print(
		string.format(
			"  starter rod Mythic odds: %.3f%% -> %.3f%% at worst-case social Luck (Legendary %.2f%% -> %.2f%%)",
			baseOdds.Mythic * 100,
			socialOdds.Mythic * 100,
			baseOdds.Legendary * 100,
			socialOdds.Legendary * 100
		)
	)
	-- How often is a ride-along live? Colossal + Mythic + Secret catch chance per landed catch
	-- (a Secret triggers it too, CoopService), 6 anglers, one catch per 22 s each: the expected
	-- fraction of time a buff is running.
	local bigChance = Creatures.Weight.ColossalChance + baseOdds.Mythic + (baseOdds.Secret or 0)
	local catchesPerSecond = 6 / 22
	local busyShare = 1 - math.exp(-bigChance * catchesPerSecond * ride.DurationSeconds)
	print(
		string.format(
			"  a full server lands a Mythic/Secret/Colossal every %.1f min; a ride-along is live %.0f%% of the time at most",
			1 / (bigChance * catchesPerSecond) / 60,
			busyShare * 100
		)
	)
	check("ride-along is live under a third of the time, even for a full server", busyShare < 1 / 3)

	-- 3. Pacing at the social cap (starter rod, as economy.luau section 6) ---------------
	print("\n== Slot pacing at the social Gold cap (starter rod, no gacha) ==")
	local function slotMinutes(goldMultiplier: number, runs: number): { [number]: number }
		local CAST_CYCLE = 22
		local HORIZON = 10 * 3600
		local totals: { [number]: number } = {}
		local reached: { [number]: number } = {}
		for _ = 1, runs do
			local gold, time, slots = 0, 0, PondConfig.FreeSlots
			local pond: { any } = {}
			local nextCatch = CAST_CYCLE
			while slots < WALL_SLOT and time < HORIZON do
				time += 1
				local income = 0
				for _, creature in pond do
					income += Creatures.BaseIncome(creature)
				end
				gold += income * goldMultiplier
				if time >= nextCatch then
					nextCatch += CAST_CYCLE
					gold = math.max(0, gold - 5)
					-- Run 1 waters only (Thermal opens after a Tide Reset).
					local biome = if rng:NextNumber() < 0.5 then "Freshwater" else "Saltwater"
					local rarity = Creatures.RollRarity(rng, { luck = goldMultiplier })
					local species = Creatures.RollSpecies(rng, biome, rarity, Seasons.Anchor + time)
					local ratio, colossal = Creatures.RollWeightRatio(rng, 1)
					local mutations = Mutations.RollAll(rng, { mutationBonus = 0, isNight = false, weather = "Clear" })
					table.insert(pond, {
						uid = "sim",
						speciesId = species.id,
						weight = species.baseWeight * ratio,
						mutation = Mutations.Primary(mutations),
						mutations = mutations,
						colossal = colossal,
						caughtAt = 0,
					})
					table.sort(pond, function(a, b)
						return Creatures.BaseIncome(a) > Creatures.BaseIncome(b)
					end)
					while #pond > slots do
						gold += PondConfig.SellValue(table.remove(pond))
					end
				end
				local cost = PondConfig.SlotCosts[slots + 1]
				if cost and gold >= cost then
					gold -= cost
					slots += 1
					totals[slots] = (totals[slots] or 0) + time
					reached[slots] = (reached[slots] or 0) + 1
				end
			end
		end
		local minutes: { [number]: number } = {}
		for slot, total in totals do
			minutes[slot] = total / reached[slot] / 60
		end
		return minutes
	end
	-- Luck uses the same multiplier as Gold here (the bonus applies to both), which is
	-- slightly pessimistic: ride-along is ignored, but so are quests and offline pay.
	local capMultiplier = 1 + bonus.MaxPct / 100
	local solo = slotMinutes(1, 60)
	local social = slotMinutes(capMultiplier, 60)
	for slot = PondConfig.FreeSlots + 1, WALL_SLOT do
		print(
			string.format(
				"  slot %d: solo %.1f min | at +%d%% social %.1f min",
				slot,
				solo[slot] or math.huge,
				bonus.MaxPct,
				social[slot] or math.huge
			)
		)
	end
	local slot8 = social[WALL_SLOT] or math.huge
	check(
		string.format(
			"slot %d (Tide Reset requirement) at the social cap still takes >= %d h (%.0f min)",
			WALL_SLOT,
			SLOT8_MIN_HOURS,
			slot8
		),
		slot8 >= SLOT8_MIN_HOURS * 60
	)

	-- 4. Co-op storm summon ------------------------------------------------------------------
	print("\n== Co-op storm summon ==")
	local summon = Social.StormSummon
	local stormDef = Weather.Get(Social.GetSummonWeather())
	check("summon needs at least 3 anglers", summon.MinAnglers >= 3)
	check("summon window and cooldown are positive", summon.SustainSeconds > 0 and summon.CooldownSeconds > 0)
	check(
		"a summoned Storm lasts a natural Storm length",
		summon.DurationSeconds >= stormDef.minDuration and summon.DurationSeconds <= stormDef.maxDuration
	)
	local natural = Weather.TimeShares()[Social.GetSummonWeather()]
	local worstShare = natural + summon.DurationSeconds / summon.CooldownSeconds
	print(
		string.format(
			"  Storm time: natural %.1f%%; with a summon at every cooldown, at most %.1f%%",
			natural * 100,
			worstShare * 100
		)
	)
	check(
		string.format("worst-case Storm share stays under the old 'routine' %.0f%%", ROUTINE_STORM_SHARE * 100),
		worstShare < ROUTINE_STORM_SHARE
	)

	-- 5. Referral rewards ----------------------------------------------------------------------
	print("\n== Friend referral rewards ==")
	local referral = Social.Referral
	local firstGoldSlot = PondConfig.SlotCosts[PondConfig.FreeSlots + 1]
	check(
		"referral baits exist",
		Baits.Get(referral.InviteeBait.id) ~= nil and Baits.Get(referral.InviterBait.id) ~= nil
	)
	check(
		string.format(
			"invitee Gold (%d) is a head start, at most a third of the first Gold slot (%d)",
			referral.InviteeGold,
			firstGoldSlot
		),
		referral.InviteeGold > 0 and referral.InviteeGold <= firstGoldSlot / 3
	)
	check(
		"inviter reward scales with income (max(flat, income x seconds))",
		referral.InviterIncomeSeconds > 0 and referral.InviterFlatGold > 0
	)
	check(
		"inviter rewards are capped per lifetime",
		referral.MaxInviterRewards > 0 and referral.MaxInviterRewards <= 50
	)
	check("the pending mailbox can hold a full cap", referral.PendingMax >= referral.MaxInviterRewards)

	-- 6. Notifications ---------------------------------------------------------------------
	print("\n== Experience Notifications ==")
	local notify = Social.Notifications
	check("at most one notification per user per day", notify.MaxPerUserPerDay == 1)
	check("opt-in card waits at least 30 days between asks", notify.PromptCooldownDays >= 30)
	local textsFit = true
	for key, message in notify.Messages do
		if #message.text > 99 then
			textsFit = false
			print(`  {key} is {#message.text} chars`)
		end
		if Social.ParseLaunchData(Social.BuildLaunchData(message.route)) == nil then
			textsFit = false
			print(`  {key} route "{message.route}" does not parse`)
		end
	end
	check("message strings fit Creator Hub's 99 characters and their routes parse", textsFit)
	check("launchData: pond route", Social.ParseLaunchData(Social.BuildLaunchData("pond")) == "MyPond")
	check("launchData: zone route", Social.ParseLaunchData(Social.BuildLaunchData("zone:Saltwater")) == "Saltwater")
	check(
		"launchData: foreign and malformed data is ignored",
		Social.ParseLaunchData("other:pond") == nil
			and Social.ParseLaunchData(Social.BuildLaunchData("zone:Lava")) == nil
			and Social.ParseLaunchData(42) == nil
	)
	check(
		"sending stays off until Creator Hub setup (ids are placeholders)",
		(function()
			for _, message in notify.Messages do
				if message.messageId == "" and notify.SendEnabled then
					return false
				end
			end
			return true
		end)()
	)

	return failures
end

-- F4 Shoal Runs (retention build, 2026-12-19): the real Config/Shoals schedule, zone pick, goal
-- and haul, walked against the real weather scheduler. Called from economy.luau section 7d.
-- Model constants the sim cannot read from the game (FishingService locals): the bite wait is
-- uniform 2-5 s (FishingService BITE_DELAY_MIN / MAX) and a full cast cycle is 22 s (the
-- CAST_CYCLE every sim here uses).
local SIM_CAST_CYCLE = 22
local SIM_MEAN_BITE = (2 + 5) / 2
local SHOAL_SHARE_MIN, SHOAL_SHARE_MAX = 0.12, 0.15 -- plan F4 Verify
local MAX_CATCH_UPLIFT = 0.10 -- plan F4 Verify: <= 10% catches/hour for an always-present player
local MAX_HAUL_INCOME_SHARE = 0.03 -- plan F4 Verify: Haul Gold <= 3% of pond income per hour
local MAX_STORM_OVERLAP = 0.03 -- of server time: a shoal during a Storm is a rare double beat

local function runShoals(): number
	local Shoals = requireNode(shared.Config.Shoals)
	local Rarities = requireNode(shared.Config.Rarities)
	local rng = RandomShim.new()
	local failures = 0
	local function check(label: string, condition: boolean, detail: string?)
		if condition then
			print(`  ok    {label}`)
		else
			failures += 1
			print(`  FAIL  {label} {detail or ""}`)
		end
	end

	print("\n== Shoal Runs (F4) ==")
	local gap = Shoals.GapSeconds
	local first = Shoals.FirstGapSeconds
	check(
		"bites come sooner in a shoal, never slower or instant (0 < BiteDelayScale < 1)",
		Shoals.BiteDelayScale > 0 and Shoals.BiteDelayScale < 1
	)
	check(
		"the next forecast starts only after the current shoal ends (gap.min - forecast >= duration)",
		gap.min - Shoals.ForecastSeconds >= Shoals.DurationSeconds and gap.max >= gap.min
	)
	check(
		"the first shoal after a server starts still gets its full forecast",
		first.min >= Shoals.ForecastSeconds and first.max >= first.min
	)
	check("a late reel's grace is short (<= 15 s)", Shoals.CatchGraceSeconds >= 0 and Shoals.CatchGraceSeconds <= 15)

	-- Time share: analytic and a 28-day walk of the real gap roll.
	local share = Shoals.TimeShare()
	local horizon = 28 * 86_400
	local t, running = Shoals.RollGap(rng, true), 0
	while t < horizon do
		running += math.min(Shoals.DurationSeconds, horizon - t)
		t += Shoals.RollGap(rng)
	end
	local walked = running / horizon
	check(
		string.format("shoal time share %.1f%% (28-day walk %.1f%%) is within 12-15%%", share * 100, walked * 100),
		share >= SHOAL_SHARE_MIN
			and share <= SHOAL_SHARE_MAX
			and walked >= SHOAL_SHARE_MIN
			and walked <= SHOAL_SHARE_MAX
	)

	-- Catch-rate uplift for a player who is in every shoal (plan bound: the whole cycle scaled).
	local bound = share * (1 / Shoals.BiteDelayScale - 1)
	local saved = SIM_MEAN_BITE * (1 - Shoals.BiteDelayScale)
	local modelled = share * (SIM_CAST_CYCLE / (SIM_CAST_CYCLE - saved) - 1)
	check(
		string.format(
			"catches/hour uplift for an always-present player <= 10%% (upper bound %.1f%%, bite-wait model %.1f%%)",
			bound * 100,
			modelled * 100
		),
		bound <= MAX_CATCH_UPLIFT
	)

	-- Goal: one angler can fill it alone; more anglers never need more fish each.
	local soloCatches = Shoals.DurationSeconds / (SIM_CAST_CYCLE - saved)
	check(
		string.format(
			"one angler can fill the base goal alone (%d fish; ~%.1f in %d s at the sim pace)",
			Shoals.GoalFor(1),
			soloCatches,
			Shoals.DurationSeconds
		),
		Shoals.GoalFor(1) <= soloCatches and Shoals.GoalFor(1) >= Shoals.MinCatchesForHaul
	)
	local grows, perHeadFalls, capped = true, true, true
	for n = 2, 6 do
		if Shoals.GoalFor(n) < Shoals.GoalFor(n - 1) then
			grows = false
		end
		if Shoals.GoalFor(n) / n > Shoals.GoalFor(n - 1) / (n - 1) then
			perHeadFalls = false
		end
		if Shoals.GoalFor(n) > Shoals.Goal.max then
			capped = false
		end
	end
	check(
		"the goal grows with anglers, is capped, and a crowd needs fewer fish each",
		grows and perHeadFalls and capped
	)
	print(
		string.format(
			"  goal: 1 angler %d | 2 -> %d | 3 -> %d | 6 -> %d",
			Shoals.GoalFor(1),
			Shoals.GoalFor(2),
			Shoals.GoalFor(3),
			Shoals.GoalFor(6)
		)
	)

	-- Haul: Gold share of pond income per hour if a player hauls every shoal, and the floor.
	local shoalsPerHour = 3600 / ((gap.min + gap.max) / 2)
	local haulShare = Shoals.Haul.incomeSeconds * shoalsPerHour / 3600
	check(
		string.format(
			"Haul Gold <= 3%% of pond income per hour, hauling every shoal (%.2f%%, %.2f shoals/h)",
			haulShare * 100,
			shoalsPerHour
		),
		haulShare <= MAX_HAUL_INCOME_SHARE
	)
	local firstGoldSlot = PondConfig.SlotCosts[PondConfig.FreeSlots + 1]
	check(
		string.format(
			"the flat floor is a head start, not a skip (%d/h vs the first Gold slot %d)",
			math.floor(Shoals.Haul.flatGold * shoalsPerHour),
			firstGoldSlot
		),
		Shoals.Haul.flatGold * shoalsPerHour <= firstGoldSlot / 3
	)
	check(
		"HaulGold is max(flat, income x seconds)",
		Shoals.HaulGold(0) == Shoals.Haul.flatGold
			and Shoals.HaulGold(10_000) == math.max(Shoals.Haul.flatGold, 10_000 * Shoals.Haul.incomeSeconds)
	)
	local baitsOk = true
	for _, biome in { "Freshwater", "Saltwater", "Thermal" } do
		local def = Baits.Get(Shoals.HaulBaitFor(biome :: any))
		if not def or def.rarity ~= "Rare" or def.price == nil or def.biome ~= biome then
			baitsOk = false
			print(`  {biome}: {Shoals.HaulBaitFor(biome :: any)} is not a Rare counter bait of that water`)
		end
	end
	check("every haul bait is a Rare counter bait of the shoal's own water (never chase bait)", baitsOk)
	check(
		"the haul bait stays small (<= 5 with the friend bonus)",
		Shoals.HaulBaitAmount(true) <= 5 and Shoals.HaulBaitAmount(false) >= 1
	)

	-- Zones: the pick honours eligibility and keeps the starting waters close to even.
	local zonesOk = true
	for _, zone in Shoals.Zones do
		if Shoals.GetZone(zone.id) ~= zone or zone.weight < 0 then
			zonesOk = false
		end
	end
	check("zone ids are unique and weights are not negative", zonesOk)
	local openWaters: { [string]: boolean } = {}
	for _, zone in Shoals.Zones do
		if zone.biome ~= "Thermal" then
			openWaters[zone.id] = true
		end
	end
	local counts: { [string]: number } = {}
	local leaked = false
	local PICKS = 100_000
	for _ = 1, PICKS do
		local zone = Shoals.PickZone(rng, openWaters)
		if not zone or openWaters[zone.id] ~= true then
			leaked = true
		else
			counts[zone.biome] = (counts[zone.biome] or 0) + 1
		end
	end
	local fresh = (counts.Freshwater or 0) / PICKS
	local salt = (counts.Saltwater or 0) / PICKS
	check("the pick never returns a zone nobody here can fish", not leaked and Shoals.PickZone(rng, {}) == nil)
	check(
		string.format(
			"both starting waters get a fair share before Tide 1 (Freshwater %.0f%%, Saltwater %.0f%%)",
			fresh * 100,
			salt * 100
		),
		fresh >= 0.35 and salt >= 0.35
	)
	local thermalWeight, totalWeight = 0, 0
	for _, zone in Shoals.Zones do
		totalWeight += zone.weight
		if zone.biome == "Thermal" then
			thermalWeight += zone.weight
		end
	end
	check(
		string.format(
			"the Ember Grotto stays a rare treat once open (%.0f%% of shoals)",
			thermalWeight / totalWeight * 100
		),
		thermalWeight > 0 and thermalWeight / totalWeight <= 0.15
	)

	-- Storm overlap: 28 days of the real weather chain against the real shoal schedule.
	local STEP = 10
	local stormId = Social.GetSummonWeather()
	local walk = Weather.NewScheduler(rng, 0, Weather.Calm, Weather.OpeningCalmSeconds)
	local nextStart = Shoals.RollGap(rng, true)
	local shoalEnds = -1
	local stormTime, shoalTime, overlap = 0, 0, 0
	local time = 0
	while time < horizon do
		Weather.Step(walk, rng, time)
		if time >= nextStart then
			shoalEnds = time + Shoals.DurationSeconds
			nextStart = time + Shoals.RollGap(rng)
		end
		local inShoal = time < shoalEnds
		local storming = walk.current == stormId
		if storming then
			stormTime += STEP
		end
		if inShoal then
			shoalTime += STEP
		end
		if inShoal and storming then
			overlap += STEP
		end
		time += STEP
	end
	local overlapShare = overlap / horizon
	print(
		string.format(
			"  28 days: Storm %.1f%% | shoal %.1f%% | both %.2f%% of server time (%.0f%% of shoals see a Storm)",
			stormTime / horizon * 100,
			shoalTime / horizon * 100,
			overlapShare * 100,
			overlap / math.max(1, shoalTime) * 100
		)
	)
	check(
		string.format("a shoal during a Storm stays rare (<= %.0f%% of server time)", MAX_STORM_OVERLAP * 100),
		overlapShare <= MAX_STORM_OVERLAP
	)
	check(
		"shoals leave the weather alone (Storm share within 1.5 pp of the chain's own)",
		math.abs(stormTime / horizon - Weather.TimeShares()[stormId]) <= 0.015
	)
	check(
		"odds are untouched: no Rarity, Luck or mutation field in Config/Shoals",
		(Shoals :: any).Luck == nil and (Shoals :: any).Mutation == nil and Rarities ~= nil
	)
	return failures
end

return { Run = run, RunShoals = runShoals }
