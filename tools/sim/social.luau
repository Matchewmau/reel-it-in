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

local SLOT8_MIN_HOURS = 2 -- the Phase 1.4 pacing target (longhorizon.luau TARGETS.Slot8MinHours)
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
			while slots < PondConfig.MaxGoldSlots and time < HORIZON do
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
	for slot = PondConfig.FreeSlots + 1, PondConfig.MaxGoldSlots do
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
	local slot8 = social[PondConfig.MaxGoldSlots] or math.huge
	check(
		string.format("slot 8 at the social cap still takes >= %d h (%.0f min)", SLOT8_MIN_HOURS, slot8),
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

return { Run = run }
