-- Social bonus test: the REAL SocialBonusService (friends + party bonus, cap, ride-along Luck) and
-- the REAL ShoalService haul (friend / party bonus bait) under the harness, with a fake
-- SocialService party list and IsFriendsWithAsync.
--
--   lune run tools/test/social.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local Harness = require("./harness")
local check, section = Harness.check, Harness.section

local h = Harness.new({ timeScale = 0.02 })
h.friendsDelay = 0 -- a full server runs up to 66 lookups per roster change
h.Stub("src/server/Services/PondService.luau", {
	GetIncome = function(): number
		return 0
	end,
})
h.Stub("src/server/Services/LiveConfigService.luau", {
	ScaleGold = function(gold: number): number
		return gold
	end,
})

local Social = h.Require("src/shared/Config/Social.luau")
local Shoals = h.Require("src/shared/Config/Shoals.luau")
local Baits = h.Require("src/shared/Config/Baits.luau")
local GameEvents = h.Require("src/server/Util/GameEvents.luau")
local DataService = h.Require("src/server/Services/DataService.luau")
local SocialBonusService = h.Require("src/server/Services/SocialBonusService.luau")
local ShoalService = h.Require("src/server/Services/ShoalService.luau")

local bonus = Social.Bonus
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- 1. The formula -----------------------------------------------------------------------------------
section("CombinedBonusPct")
check("nobody: 0", Social.CombinedBonusPct(0, 0) == 0)
check(`one friend: {bonus.FriendPct}`, Social.CombinedBonusPct(1, 0) == bonus.FriendPct)
check(`one party member: {bonus.PartyPct}`, Social.CombinedBonusPct(0, 1) == bonus.PartyPct)
check("2 friends + 2 party: 20", Social.CombinedBonusPct(2, 2) == 2 * bonus.FriendPct + 2 * bonus.PartyPct)
check(
	`5 friends (a full 6-player server) + 5 party: capped at {bonus.MaxPct}`,
	Social.CombinedBonusPct(5, 5) == bonus.MaxPct
)
check("negative counts count as 0", Social.CombinedBonusPct(-3, -1) == 0)

-- 2. SocialBonusService ------------------------------------------------------------------------------
section("friends and party in a live server")
DataService.Init()
SocialBonusService.Init()
ShoalService.Init()
DataService.Start()
SocialBonusService.Start()

local function befriend(a: any, b: any)
	a.friends[b.UserId] = true
	b.friends[a.UserId] = true
end

local function join(userId: number, opts: any?): any
	local p = h.newPlayer(userId, opts)
	h.addPlayer(p)
	return p
end

local a = h.newPlayer(7001)
local b = h.newPlayer(7002)
local c = h.newPlayer(7003)
befriend(a, b)
h.addPlayer(a)
h.addPlayer(b)
h.addPlayer(c)
h.wait(3)
check("a: 1 friend, +5%", a:GetAttribute("FriendCount") == 1 and a:GetAttribute("FriendBonusPct") == bonus.FriendPct)
check("b: 1 friend", b:GetAttribute("FriendCount") == 1)
check("c: nobody", c:GetAttribute("FriendCount") == 0 and SocialBonusService.GetBonusPct(c) == 0)
check(
	"Luck and Gold multipliers x1.05 for a",
	near(SocialBonusService.GetLuckMultiplier(a), 1.05) and near(SocialBonusService.GetGoldMultiplier(a), 1.05)
)

-- c and a form a Roblox Party.
a.PartyId = "party-1"
c.PartyId = "party-1"
h.SocialService.parties["party-1"] = { a, c }
h.wait(bonus.PartyRefreshSeconds + 1)
check(
	"party picked up by the periodic re-read: a 1 friend + 1 party = 10%",
	a:GetAttribute("PartyCount") == 1 and a:GetAttribute("FriendBonusPct") == 10
)
check("c: 1 party member = 5%", c:GetAttribute("FriendBonusPct") == bonus.PartyPct)

-- A friend who is also in your party counts once as a friend and once as party (the formula's
-- design: two separate social signals). b joins the party too.
b.PartyId = "party-1"
h.SocialService.parties["party-1"] = { a, b, c }
h.wait(bonus.PartyRefreshSeconds + 1)
check("b: friend a also in the party -> 1 friend + 2 party = 15%", b:GetAttribute("FriendBonusPct") == 15)

-- A friends lookup that errors counts as "not friends" and does not break the others.
local d = h.newPlayer(7004)
befriend(d, a)
d.friendsError = true -- d's own lookups throw; a's lookup of d still works
h.addPlayer(d)
h.wait(3)
check("a's lookup of d works even though d's own lookups fail", a:GetAttribute("FriendCount") == 2)
local e = h.newPlayer(7005)
h.addPlayer(e)
h.wait(3)
check("a web error on one pair leaves the rest intact (b still 1 friend)", b:GetAttribute("FriendCount") == 1)

-- Cap: six friends of one player.
for i = 1, 6 do
	local f = h.newPlayer(7100 + i)
	befriend(e, f)
	h.addPlayer(f)
end
h.wait(6)
check(
	`e with 6 friends: capped at {bonus.MaxPct}%`,
	e:GetAttribute("FriendCount") == 6 and e:GetAttribute("FriendBonusPct") == bonus.MaxPct
)
check("Luck multiplier at the cap x1.30", near(SocialBonusService.GetLuckMultiplier(e), 1 + bonus.MaxPct / 100))

-- Leaving recomputes.
h.removePlayer(b)
h.wait(3)
check("b left: a back to 1 friend (d)", a:GetAttribute("FriendCount") == 1)
check("b's bonus forgotten", SocialBonusService.GetBonusPct(b) == 0)

section("ride-along Luck")
do
	local base = SocialBonusService.GetLuckMultiplier(c)
	local endsAt = SocialBonusService.GrantRideAlong(c)
	check(
		"attributes set",
		c:GetAttribute("RideAlongLuckPct") == Social.RideAlong.LuckPct
			and c:GetAttribute("RideAlongLuckUntil") == endsAt
	)
	check(
		"Luck multiplied by 1.15 on top of the social bonus",
		near(SocialBonusService.GetLuckMultiplier(c), base * (1 + Social.RideAlong.LuckPct / 100))
	)
	check(
		"Gold is not affected",
		near(SocialBonusService.GetGoldMultiplier(c), 1 + SocialBonusService.GetBonusPct(c) / 100)
	)
	h.wait(Social.RideAlong.DurationSeconds - 20)
	local refreshed = SocialBonusService.GrantRideAlong(c) -- a second Mythic nearby
	local social = 1 + SocialBonusService.GetBonusPct(c) / 100
	check(
		"a refresh extends it, never stacks",
		near(SocialBonusService.GetLuckMultiplier(c), social * (1 + Social.RideAlong.LuckPct / 100))
	)
	h.wait(25) -- past the first grant's end
	check(
		"the first grant's timer does not clear the refreshed buff",
		c:GetAttribute("RideAlongLuckUntil") == refreshed
	)
	h.wait(Social.RideAlong.DurationSeconds)
	check(
		"expired: attributes cleared",
		c:GetAttribute("RideAlongLuckPct") == nil and c:GetAttribute("RideAlongLuckUntil") == nil
	)
	check(
		"expired: Luck back to the social bonus",
		near(SocialBonusService.GetLuckMultiplier(c), 1 + SocialBonusService.GetBonusPct(c) / 100)
	)
end

-- 3. Shoal haul bonus bait ---------------------------------------------------------------------------
section("Shoal haul: friend / party bonus bait")
local function waitLoaded(p: any)
	local waited = 0
	while p:GetAttribute("DataLoaded") ~= true and waited < 60 do
		h.wait(0.25)
		waited += 0.25
	end
end

local zone = Shoals.Zones[1]
local baitId = Shoals.HaulBaitFor(zone.biome)
local function baitOf(p: any): number
	local profile = DataService.Get(p)
	return if profile then profile.baits[baitId] or 0 else -1
end

local function runShoal(players: { any })
	local ok = ShoalService.DevStart(zone.id)
	assert(ok, "DevStart failed")
	local goal = Shoals.GoalFor(#players)
	local fired = 0
	while fired < math.max(goal, Shoals.MinCatchesForHaul * #players) do
		for _, p in players do
			GameEvents.Fire(p, "Catch", 1, { zone = zone.id, speciesId = "RiverMinnow" })
			fired += 1
		end
	end
	h.wait(3)
end

for _, p in { a, c, d, e } do
	waitLoaded(p)
end
check("haul bait exists", Baits.Get(baitId) ~= nil)

do
	d.friendsError = false -- (one-sided web errors are covered above)
	local before = { a = baitOf(a), d = baitOf(d) }
	runShoal({ a, d }) -- friends
	check(
		`friends: both get {Shoals.HaulBaitAmount(true)} bait`,
		baitOf(a) - before.a == Shoals.HaulBaitAmount(true) and baitOf(d) - before.d == Shoals.HaulBaitAmount(true)
	)
end

do
	local p1 = join(7201)
	local p2 = join(7202)
	waitLoaded(p1)
	waitLoaded(p2)
	local before1, before2 = baitOf(p1), baitOf(p2)
	runShoal({ p1, p2 }) -- strangers, both outside any party (PartyId "")
	check(
		`strangers outside a party: {Shoals.HaulBaitAmount(false)} bait each ("" party ids never match)`,
		baitOf(p1) - before1 == Shoals.HaulBaitAmount(false) and baitOf(p2) - before2 == Shoals.HaulBaitAmount(false)
	)
end

do
	local before = baitOf(c)
	local beforeA = baitOf(a)
	runShoal({ a, c }) -- same party, not friends
	check(
		"same party (not friends): the bonus",
		baitOf(c) - before == Shoals.HaulBaitAmount(true) and baitOf(a) - beforeA == Shoals.HaulBaitAmount(true)
	)
end

do
	-- An engine where reading PartyId throws (it is a hidden property; SocialBonusService already
	-- reads it under pcall). Before the fix, the haul's spawned thread died on the read, after the
	-- haul was marked paid: the player got no Gold and no bait at all.
	local q1 = h.newPlayer(7301)
	local q2 = h.newPlayer(7302)
	for _, q in { q1, q2 } do
		q.PartyId = nil
		setmetatable(q, {
			__index = function(_, key: string): any
				if key == "PartyId" then
					error("PartyId is not a valid member of Player")
				end
				return nil
			end,
		})
		h.addPlayer(q)
		waitLoaded(q)
	end
	local gold1 = DataService.Get(q1).gold
	local before1 = baitOf(q1)
	runShoal({ q1, q2 })
	check(
		"PartyId unreadable: the haul is still paid (Gold)",
		DataService.Get(q1).gold > gold1 or Shoals.HaulGold(0) == 0
	)
	check("PartyId unreadable: the haul bait is paid", baitOf(q1) - before1 == Shoals.HaulBaitAmount(false))
	check("ShoalHauled set", q1:GetAttribute("ShoalHauled") == true)
end

do
	-- PartyId missing on both (nil): must not count as "the same party".
	local r1 = h.newPlayer(7401)
	local r2 = h.newPlayer(7402)
	r1.PartyId = nil
	r2.PartyId = nil
	h.addPlayer(r1)
	h.addPlayer(r2)
	waitLoaded(r1)
	waitLoaded(r2)
	local before = baitOf(r1)
	runShoal({ r1, r2 })
	check("no PartyId on either player: no party bonus", baitOf(r1) - before == Shoals.HaulBaitAmount(false))
end

Harness.finish("social")
