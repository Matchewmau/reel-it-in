-- Old-save migration test: runs the REAL DataService (and ProfileSessions) under Lune against a
-- fake DataStore holding saves written by the pre-retune build (3 free + up to 5 Gold slots, one
-- `pity.rod` counter, the renamed Fish Index milestone ids, creatures with only `mutation`, no
-- retention fields). Asserts the migrated profile, that a second load changes nothing, and what an
-- OLD server build (git archive of OLD_BUILD, run in the same harness) does to a migrated save.
--
--   lune run tools/test/migration.luau            (from the repository root)
--   lune run tools/test/migration.luau --no-old   (skip the old-build section: no git needed)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local fs = require("@lune/fs")
local process = require("@lune/process")

local Harness = require("./harness")
local check, section = Harness.check, Harness.section

-- The last build on the 3-free / 8-Gold ladder (main before feat/audit-fixes-retention).
local OLD_BUILD = "926a59c"
local STORE = "PlayerData_v1"
local LOAD_TIMEOUT = 120 -- game seconds

local function keyFor(userId: number): string
	return "u_" .. userId
end

local function boot(root: string?): (any, any)
	local h = Harness.new({ timeScale = 0.02, root = root })
	local DataService = h.Require("src/server/Services/DataService.luau")
	DataService.Init()
	DataService.Start()
	return h, DataService
end

local function waitFor(h: any, predicate: () -> boolean, timeout: number): boolean
	local waited = 0
	while not predicate() do
		if waited >= timeout then
			return false
		end
		h.wait(0.5)
		waited += 0.5
	end
	return true
end

local function join(h: any, DataService: any, userId: number): (any, any)
	local player = h.newPlayer(userId)
	h.addPlayer(player)
	waitFor(h, function(): boolean
		return player:GetAttribute("DataLoaded") == true or player.kicked ~= nil
	end, LOAD_TIMEOUT)
	return player, DataService.Get(player)
end

local function leave(h: any, player: any)
	local store = h.stores[STORE]
	h.removePlayer(player)
	waitFor(h, function(): boolean
		local envelope = store.data[keyFor(player.UserId)]
		return envelope ~= nil and envelope.lock == nil
	end, LOAD_TIMEOUT)
end

local function stored(h: any, userId: number): any
	local envelope = h.stores[STORE].data[keyFor(userId)]
	return if envelope then envelope.data else nil
end

local function put(h: any, userId: number, data: any)
	local store = h.stores[STORE] or h.DataStoreService:GetDataStore(STORE)
	store.data[keyFor(userId)] = { data = Harness.deepCopy(data) }
end

-- `patch` value that removes the field from the save.
local NONE = newproxy()

-- A save as the pre-retune build (OLD_BUILD) wrote it. `patch` overrides top-level fields.
local function oldSave(patch: { [string]: any }?): { [string]: any }
	local now = os.time()
	local save: { [string]: any } = {
		version = 1,
		gold = 4_321_000,
		slotsUnlocked = 8,
		creatures = {
			c1 = {
				uid = "c1",
				speciesId = "SpottedKoi",
				weight = 3.2,
				mutation = "Golden",
				colossal = false,
				caughtAt = now - 9000,
				locked = true,
			},
			c2 = {
				uid = "c2",
				speciesId = "RiverMinnow",
				weight = 0.4,
				mutation = "Normal",
				colossal = false,
				caughtAt = now - 8000,
			},
			c3 = {
				uid = "c3",
				speciesId = "AlligatorGar",
				weight = 40,
				mutation = "Albino",
				mutations = { "Albino" },
				colossal = true,
				caughtAt = now - 7000,
			},
		},
		-- Slot 9 was a Robux pass slot on the old ladder (8 Gold + 4 pass).
		pond = { ["1"] = "c1", ["2"] = "c2", ["9"] = "c3" },
		nextUid = 4,
		rods = { DriftwoodRod = { stars = 1, shards = 0 } },
		equippedRod = "DriftwoodRod",
		baits = { Earthworm = 7 },
		equippedBait = "Earthworm",
		pity = { rod = 37, bait = 4 }, -- one Epic+ counter (old threshold 40), no robuxRod
		rodPullsBought = 12,
		stats = { catches = 140, heaviestKg = 120, goldEarned = 9_000_000, mythicsCaught = 1 },
		discovered = { SpottedKoi = true, RiverMinnow = true, AlligatorGar = true },
		lastBlessAt = 0,
		lastSeen = now - 86400,
		purchases = { "receipt-old-1" },
		quests = { day = 0, daily = {}, step = 8, counts = { RodPull = 12 } },
		daily = { streak = 5, lastClaimAt = now - 90000, ladderVersion = 2 },
		indexStats = {},
		claimedIndexRewards = { Discover3 = true, Discover9 = true, CompleteAll12 = true },
		seen = {},
		titles = { owned = {}, equipped = "" },
		settings = {
			masterVolume = 0.5,
			sfxVolume = 0.7,
			ambienceVolume = 0.4,
			sfxEnabled = true,
			ambienceEnabled = true,
			reducedMotion = false,
			floatingGold = true,
			waypointBeam = true,
			rareBanners = true,
			lowVfx = true,
		},
		referral = { referredBy = 77, inviteeRewarded = true, inviterRewards = 0, credited = {} },
		notify = { promptedAt = 0 },
		cosmetics = { rodSkin = "" },
		club = { lastBaitDay = 0 },
		lastOffline = { gold = 0, at = 0, doubled = false },
		merchant = { rotationId = 0, bought = 0 },
		crate = { rotationId = 0, opened = 0 },
	}
	for key, value in patch or {} do
		save[key] = if value == NONE then nil else value
	end
	return save
end

-- Deep equality that ignores the fields a load or save always rewrites.
local VOLATILE = { lastSeen = true }
local function sameData(a: any, b: any, path: string?): (boolean, string?)
	if type(a) ~= type(b) then
		return false, path
	end
	if type(a) ~= "table" then
		if a ~= b then
			return false, path
		end
		return true, nil
	end
	for key, value in a do
		if not (path == nil and VOLATILE[key]) then
			local ok, where = sameData(value, b[key], `{path or ""}.{tostring(key)}`)
			if not ok then
				return false, where
			end
		end
	end
	for key in b do
		if a[key] == nil and not (path == nil and VOLATILE[key]) then
			return false, `{path or ""}.{tostring(key)} (extra)`
		end
	end
	return true, nil
end

-- 1. The full old save --------------------------------------------------------------------------
local h, DataService = boot(nil)
local PondConfig = h.Require("src/shared/Config/PondConfig.luau")
local Rods = h.Require("src/shared/Config/Rods.luau")
local Titles = h.Require("src/shared/Config/Titles.luau")

section("old save (8 slots, one pity counter, renamed milestones, single mutations)")
put(h, 101, oldSave())
local player, profile = join(h, DataService, 101)
check("the old save loads", profile ~= nil and player.kicked == nil)
if profile then
	check("8 old slots (3 free + 5 Gold) become 9 (4 free + 5 Gold)", profile.slotsUnlocked == 9)
	check("slotLadder is stamped with the current version", profile.slotLadder == PondConfig.SlotLadderVersion)
	check("Robux pass slots stay out of slotsUnlocked (9 + 4 pass = 13 <= MaxSlots)", 9 + 4 <= PondConfig.MaxSlots)
	check("the old pass-slot fish (slot 9) is still slotted", profile.pond["9"] == "c3")
	check("Gold is not rescaled", profile.gold == 4_321_000)
	check("Epic+ pity keeps its old count", profile.pity.rod == 37)
	check("Legendary+ pity seeded from the Epic+ count (a lower bound)", profile.pity.rodLegendary == 37)
	check("Mythic pity seeded from the Epic+ count (a lower bound)", profile.pity.rodMythic == 37)
	check("Robux shrine pity starts at 0", profile.pity.robuxRod == 0)
	check("bait pity kept", profile.pity.bait == 4)
	check("Discover9 claim became DiscoverHalf", profile.claimedIndexRewards.DiscoverHalf == true)
	check("CompleteAll12 claim became CompleteAll", profile.claimedIndexRewards.CompleteAll == true)
	check(
		"old milestone keys are gone",
		profile.claimedIndexRewards.Discover9 == nil and profile.claimedIndexRewards.CompleteAll12 == nil
	)
	check("Discover3 claim untouched", profile.claimedIndexRewards.Discover3 == true)
	local half = Titles.ForMilestone("DiscoverHalf")
	local all = Titles.ForMilestone("CompleteAll")
	check(
		"the renamed milestones' titles are owned (not worn)",
		half ~= nil
			and all ~= nil
			and profile.titles.owned[half.id] == true
			and profile.titles.owned[all.id] == true
			and profile.titles.equipped == ""
	)
	local c1, c2, c3 = profile.creatures.c1, profile.creatures.c2, profile.creatures.c3
	check(
		"`mutation` only -> `mutations` list (Golden)",
		c1.mutations ~= nil and #c1.mutations == 1 and c1.mutations[1] == "Golden" and c1.mutation == "Golden"
	)
	check(
		"Normal -> empty list, primary Normal",
		c2.mutations ~= nil and #c2.mutations == 0 and c2.mutation == "Normal"
	)
	check("an existing list is kept", #c3.mutations == 1 and c3.mutations[1] == "Albino")
	check("lock state kept (c1 locked, c2 unlocked)", c1.locked == true and c2.locked == nil)
	check(
		"Fish Index stats seeded from owned fish (+ Colossal mark)",
		profile.indexStats.SpottedKoi ~= nil
			and profile.indexStats.SpottedKoi.mutations.Golden == true
			and profile.indexStats.AlligatorGar.colossal == true
	)
	check("referral: inviterCredited defaults to inviteeRewarded", profile.referral.inviterCredited == true)
	check(
		"prompts defaulted",
		profile.prompts.favoriteAskedAt == 0
			and profile.prompts.favoriteResult == ""
			and profile.prompts.shareCount == 0
	)
	check(
		"logbook defaulted",
		profile.logbook.season == 0
			and profile.logbook.stamps == 0
			and profile.logbook.pagesClaimed == 0
			and type(profile.logbook.weekly) == "table"
	)
	check("expeditions defaulted", type(profile.expeditions) == "table" and next(profile.expeditions) == nil)
	check("secretPity defaulted", type(profile.secretPity) == "table" and next(profile.secretPity) == nil)
	check("challenge defaulted", profile.challenge.ruleId == "" and profile.challenge.startedAt == 0)
	check("prestige defaulted from lifetime Gold", type(profile.prestige) == "table" and profile.prestige.level == 0)
	check("settings kept (lowVfx true)", profile.settings.lowVfx == true and profile.settings.masterVolume == 0.5)
	check("purchases kept", profile.purchases[1] == "receipt-old-1")
	check("rodPullsBought kept", profile.rodPullsBought == 12)
	check("daily streak kept (ladder version already current)", profile.daily.streak == 5)
end

section("second load is idempotent")
local firstMigrated = Harness.deepCopy(profile)
leave(h, player)
local written = stored(h, 101)
check("the release save wrote slotLadder", written ~= nil and written.slotLadder == PondConfig.SlotLadderVersion)
check("the release save wrote 9 slots", written ~= nil and written.slotsUnlocked == 9)
local player2, profile2 = join(h, DataService, 101)
check("reloads", profile2 ~= nil)
if profile2 then
	check("not migrated again: still 9 slots", profile2.slotsUnlocked == 9)
	local same, where = sameData(firstMigrated, profile2)
	check(`the whole profile is unchanged by a second load{if same then "" else ` (differs at {where})`}`, same)
end
leave(h, player2)

-- 2. Slot rule table ---------------------------------------------------------------------------
section("slot rule: 4 + (old - 3), never fewer, capped")
local cases: { { old: any, want: number } } = {
	{ old = 3, want = 4 },
	{ old = 4, want = 5 },
	{ old = 5, want = 6 },
	{ old = 7, want = 8 },
	{ old = 8, want = 9 },
	{ old = "eight", want = 4 },
	{ old = -2, want = 4 },
	{ old = 60, want = PondConfig.MaxGoldSlots },
}
for index, case in cases do
	local userId = 200 + index
	put(h, userId, oldSave({ slotsUnlocked = case.old, pond = {} }))
	local p, prof = join(h, DataService, userId)
	local got = if prof then prof.slotsUnlocked else nil
	check(`old {tostring(case.old)} -> {case.want} (got {tostring(got)})`, got == case.want)
	if type(case.old) == "number" and case.old >= 3 and case.old <= 8 then
		check(`  never fewer total Gold slots than before ({case.old - 3} bought)`, (got or 0) - 4 >= case.old - 3)
	end
	leave(h, p)
end

section("an already-migrated save (slotLadder = 2) is never migrated again")
put(h, 301, oldSave({ slotsUnlocked = 9, slotLadder = PondConfig.SlotLadderVersion, pond = {} }))
do
	local p, prof = join(h, DataService, 301)
	check("9 stays 9", prof ~= nil and prof.slotsUnlocked == 9)
	leave(h, p)
end
put(h, 302, oldSave({ slotsUnlocked = 4, slotLadder = PondConfig.SlotLadderVersion, pond = {} }))
do
	local p, prof = join(h, DataService, 302)
	check("a migrated 4 (new free tier) stays 4", prof ~= nil and prof.slotsUnlocked == 4)
	leave(h, p)
end

section("mixed-version mirror (slotsUnlockedV2): restores an old server's clamp only")
local mirrorCases: { { label: string, slots: number, mirror: number?, want: number } } = {
	{ label = "clamped to the old cap 8 with mirror 12 -> 12", slots = 8, mirror = 12, want = 12 },
	{ label = "a real 8 on the new ladder (mirror 8) stays 8", slots = 8, mirror = 8, want = 8 },
	{ label = "below the old cap (an old-server Tide Reset) is never raised", slots = 4, mirror = 11, want = 4 },
	{ label = "no mirror (first save of the new ladder) -> unchanged", slots = 8, mirror = nil, want = 8 },
	{
		label = "a corrupt huge mirror is capped at MaxGoldSlots",
		slots = 8,
		mirror = 99,
		want = PondConfig.MaxGoldSlots,
	},
}
for index, case in mirrorCases do
	local userId = 350 + index
	put(
		h,
		userId,
		oldSave({
			slotsUnlocked = case.slots,
			slotLadder = PondConfig.SlotLadderVersion,
			slotsUnlockedV2 = if case.mirror == nil then NONE else case.mirror,
			pond = {},
		})
	)
	local p, prof = join(h, DataService, userId)
	check(case.label, prof ~= nil and prof.slotsUnlocked == case.want)
	leave(h, p)
	local saved = stored(h, userId)
	check("  the next save writes the mirror = slotsUnlocked", saved ~= nil and saved.slotsUnlockedV2 == case.want)
end

-- 3. Pity edge cases ----------------------------------------------------------------------------
section("pity edge cases")
local thresholds: { [string]: number } = {}
for _, tier in Rods.PityTiers do
	thresholds[tier.key] = tier.threshold
end
put(h, 401, oldSave({ pity = { rod = 39 }, pond = {} }))
do
	local p, prof = join(h, DataService, 401)
	check(
		"old 39 (one short of the old 40 pity) -> every Gold counter 39",
		prof ~= nil and prof.pity.rod == 39 and prof.pity.rodLegendary == 39 and prof.pity.rodMythic == 39
	)
	leave(h, p)
end
put(h, 402, oldSave({ pity = { rod = 500, bait = 2 }, pond = {} }))
do
	local p, prof = join(h, DataService, 402)
	check(
		"a corrupt huge count is clamped under each threshold",
		prof ~= nil
			and prof.pity.rod == thresholds.epic - 1
			and prof.pity.rodLegendary == thresholds.legendary - 1
			and prof.pity.rodMythic == thresholds.mythic - 1
	)
	leave(h, p)
end
put(h, 403, oldSave({ pity = NONE, pond = {} }))
do
	local p, prof = join(h, DataService, 403)
	check(
		"no pity table -> all zero",
		prof ~= nil and prof.pity.rod == 0 and prof.pity.rodLegendary == 0 and prof.pity.rodMythic == 0
	)
	leave(h, p)
end
put(h, 404, oldSave({ pity = { rod = "x", robuxRod = 12 }, pond = {} }))
do
	local p, prof = join(h, DataService, 404)
	check(
		"a non-number Epic+ count -> 0 everywhere; robuxRod kept separate",
		prof ~= nil
			and prof.pity.rod == 0
			and prof.pity.rodLegendary == 0
			and prof.pity.rodMythic == 0
			and prof.pity.robuxRod == 12
	)
	leave(h, p)
end

-- 4. Malformed retention fields ------------------------------------------------------------------
section("malformed retention fields are repaired, never trusted")
put(
	h,
	501,
	oldSave({
		pond = {},
		prompts = "junk",
		logbook = { season = -3, stamps = "lots", weekly = { { id = 5 }, { id = "CatchTen", progress = 2, goal = 0 } } },
		expeditions = { River = { step = 0, progress = -1 }, [7] = { step = 2 } },
		secretPity = { Freshwater = 12, Lava = 99 },
		challenge = { ruleId = string.rep("x", 40), startedAt = 99 },
	})
)
do
	local p, prof = join(h, DataService, 501)
	check("loads (not kicked)", prof ~= nil and p.kicked == nil)
	if prof then
		check("prompts rebuilt", type(prof.prompts) == "table" and prof.prompts.shareCount == 0)
		check("logbook numbers sanitized", prof.logbook.season == 0 and prof.logbook.stamps == 0)
		check(
			"weekly: bad entry dropped, goal floored at 1",
			#prof.logbook.weekly == 1 and prof.logbook.weekly[1].goal == 1
		)
		check(
			"expeditions: step >= 1, progress >= 0, non-string chain dropped",
			prof.expeditions.River ~= nil
				and prof.expeditions.River.step == 1
				and prof.expeditions.River.progress == 0
				and prof.expeditions[7 :: any] == nil
		)
		check("secretPity: unknown biome dropped", prof.secretPity.Freshwater == 12 and prof.secretPity.Lava == nil)
		check("challenge: over-long rule id cleared", prof.challenge.ruleId == "" and prof.challenge.startedAt == 0)
	end
	leave(h, p)
end

-- 5. A save that cannot be reconciled is abandoned, not overwritten --------------------------------
section("unreadable save: abandoned and kicked, disk untouched")
put(h, 601, oldSave({ creatures = { bad = { uid = "bad", speciesId = "SpottedKoi", weight = "heavy" } } }))
do
	local before = Harness.deepCopy(stored(h, 601))
	local p, prof = join(h, DataService, 601)
	check("the player is kicked", p.kicked ~= nil and prof == nil)
	waitFor(h, function(): boolean
		local envelope = h.stores[STORE].data[keyFor(601)]
		return envelope ~= nil and envelope.lock == nil
	end, LOAD_TIMEOUT)
	local after = stored(h, 601)
	local same = sameData(before, after)
	check("the stored data is exactly what was there before", same)
	check("the lock was given back", h.stores[STORE].data[keyFor(601)].lock == nil)
end

-- 6. What an OLD server build does with a migrated save -----------------------------------------
local function extractOldBuild(): string?
	local tempRoot = process.env.TEMP or process.env.TMPDIR or "/tmp"
	local dir = `{string.gsub(tempRoot, "\\", "/")}/reel-it-in-oldbuild-{OLD_BUILD}`
	if fs.isDir(dir .. "/src") then
		return dir .. "/"
	end
	if not fs.isDir(dir) then
		fs.writeDir(dir)
	end
	local tar = dir .. "/src.tar"
	local archive = process.exec("git", { "archive", "--format=tar", "-o", tar, OLD_BUILD, "src" })
	if not archive.ok then
		print(`    (git archive failed: {archive.stderr})`)
		return nil
	end
	local untar = process.exec("tar", { "-xf", tar, "-C", dir })
	if not untar.ok then
		print(`    (tar failed: {untar.stderr})`)
		return nil
	end
	return dir .. "/"
end

local skipOld = table.find(process.args, "--no-old") ~= nil
if skipOld then
	print("== old build section skipped (--no-old) ==")
else
	section(`an OLD server build ({OLD_BUILD}) loading a migrated save`)
	local root = extractOldBuild()
	check("the old build was extracted with git archive", root ~= nil)
	if root then
		-- New build migrates an old 8-slot save to 9 and writes it.
		put(h, 701, oldSave({ pond = {} }))
		local p, _prof = join(h, DataService, 701)
		leave(h, p)
		local migrated = Harness.deepCopy(stored(h, 701))
		check("new build wrote 9 slots + slotLadder 2", migrated.slotsUnlocked == 9 and migrated.slotLadder == 2)

		-- The same save loaded and saved by the old build.
		local oldH, OldDataService = boot(root)
		put(oldH, 701, migrated)
		local op, oprof = join(oldH, OldDataService, 701)
		check("the old build loads a migrated save without kicking", oprof ~= nil and op.kicked == nil)
		if oprof then
			check("the old build clamps 9 -> 8 (its MaxGoldSlots)", oprof.slotsUnlocked == 8)
			check(
				"the old build keeps unknown fields (slotLadder, rodLegendary, logbook)",
				oprof.slotLadder == 2 and oprof.pity.rodLegendary ~= nil and oprof.logbook ~= nil
			)
		end
		leave(oldH, op)
		local afterOld = Harness.deepCopy(stored(oldH, 701))

		-- Back on the new build.
		put(h, 702, afterOld)
		local np, nprof = join(h, DataService, 702)
		local got = if nprof then nprof.slotsUnlocked else nil
		check(`back on the new build the player has 9 slots again (got {tostring(got)})`, got == 9)
		leave(h, np)
	end
end

Harness.finish("migration")
