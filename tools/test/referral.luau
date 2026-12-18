-- Friend Referral test: runs the REAL ReferralService + DataService + ProfileSessions under Lune
-- with a fake DataStore (profiles and the pending-reward mailbox) and MessagingService. Covers the
-- invitee reward on the first catch, the inviter credit at ServerGuards.Referral.InviterCreditCatches,
-- the mailbox when the inviter is offline / online / leaves mid-claim, failed writes, and that no
-- credit is ever paid twice. PondService is stubbed (GetIncome only).
--
--   lune run tools/test/referral.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local Harness = require("./harness")
local check, section = Harness.check, Harness.section

local PROFILE_STORE = "PlayerData_v1"

local h = Harness.new({ timeScale = 0.02 })
local income: { [number]: number } = {}
h.Stub("src/server/Services/PondService.luau", {
	GetIncome = function(player: any): number
		return income[player.UserId] or 0
	end,
})

local Social = h.Require("src/shared/Config/Social.luau")
local ServerGuards = h.Require("src/shared/Config/ServerGuards.luau")
local GameEvents = h.Require("src/server/Util/GameEvents.luau")
local DataService = h.Require("src/server/Services/DataService.luau")
local ReferralService = h.Require("src/server/Services/ReferralService.luau")
local cfg = Social.Referral
local CREDIT_AT = ServerGuards.Referral.InviterCreditCatches

DataService.Init()
ReferralService.Init()
DataService.Start()
ReferralService.Start()
h.wait(1)

local pending = h.stores[cfg.PendingStoreName]
check("the pending-reward mailbox store is open (persistent mode)", pending ~= nil)
check("subscribed to the referral topic", h.MessagingService.subscribers[cfg.MessagingTopic] ~= nil)

local function waitFor(predicate: () -> boolean, timeout: number): boolean
	local waited = 0
	while not predicate() do
		if waited >= timeout then
			return false
		end
		h.wait(0.25)
		waited += 0.25
	end
	return true
end

local function join(userId: number, referredBy: any?): (any, any)
	local player = h.newPlayer(userId, { joinData = { ReferredByPlayerId = referredBy } })
	h.addPlayer(player)
	waitFor(function(): boolean
		return player:GetAttribute("DataLoaded") == true or player.kicked ~= nil
	end, 60)
	h.wait(3) -- onProfileLoaded's claim / credit work
	return player, DataService.Get(player)
end

local function leave(player: any)
	h.removePlayer(player)
	waitFor(function(): boolean
		local envelope = h.stores[PROFILE_STORE].data["u_" .. player.UserId]
		return envelope ~= nil and envelope.lock == nil
	end, 60)
	h.wait(1)
end

-- Lands `n` catches the way FishingService reports them (stats first, then the event).
local function catches(player: any, profile: any, n: number)
	for _ = 1, n do
		profile.stats.catches += 1
		GameEvents.Fire(player, "Catch", 1, { speciesId = "RiverMinnow", rarity = "Common" })
	end
	h.wait(1)
end

local function mailbox(inviterId: number): { [string]: number }
	return pending.data[tostring(inviterId)] or {}
end

local function mailboxSize(inviterId: number): number
	local n = 0
	for _ in mailbox(inviterId) do
		n += 1
	end
	return n
end

local function storedProfile(userId: number): any
	local envelope = h.stores[PROFILE_STORE].data["u_" .. userId]
	return if envelope then envelope.data else nil
end

local function referralEvents(player: any, role: string): number
	local n = 0
	for _, args in h.firedTo(player, "Social", "Referral") do
		if type(args[2]) == "table" and args[2].role == role then
			n += 1
		end
	end
	return n
end

-- 1. Join data rules ----------------------------------------------------------------------------
section("who counts as referred")
do
	local _, prof = join(3900, 3900)
	check("referring yourself is ignored", prof.referral.referredBy == 0)
	local _, p2 = join(3901, "3000")
	check("a non-number referrer is ignored", p2.referral.referredBy == 0)
	local _, p3 = join(3902, 12.5)
	check("a fractional referrer is ignored", p3.referral.referredBy == 0)
	local _, p4 = join(3903, -7)
	check("a negative referrer is ignored", p4.referral.referredBy == 0)
	-- An existing player (has catches) arriving through someone's invite link.
	local veteranSave = { stats = { catches = 12, heaviestKg = 0, goldEarned = 0, mythicsCaught = 0 } }
	h.DataStoreService:GetDataStore(PROFILE_STORE).data["u_3904"] = { data = veteranSave }
	local _, p5 = join(3904, 3000)
	check("an account that already has catches is never recorded as referred", p5.referral.referredBy == 0)
end

-- 2. Offline inviter ----------------------------------------------------------------------------------
section("invitee reward on the first catch; inviter credit at the catch gate (inviter offline)")
local invitee, inviteeProfile = join(3001, 3000)
check("referredBy recorded for a brand-new account", inviteeProfile.referral.referredBy == 3000)
check("a Welcome banner names the inviter's gate", referralEvents(invitee, "Welcome") == 1)
local goldBefore = inviteeProfile.gold
catches(invitee, inviteeProfile, 1)
check(`invitee paid {cfg.InviteeGold} Gold on the first catch`, inviteeProfile.gold == goldBefore + cfg.InviteeGold)
check("invitee paid the bait", (inviteeProfile.baits[cfg.InviteeBait.id] or 0) >= cfg.InviteeBait.amount)
check("inviteeRewarded set", inviteeProfile.referral.inviteeRewarded == true)
check("no inviter credit yet", mailboxSize(3000) == 0 and inviteeProfile.referral.inviterCredited == false)
catches(invitee, inviteeProfile, CREDIT_AT - 2)
check(`still nothing at {CREDIT_AT - 1} catches`, mailboxSize(3000) == 0)
check("the invitee reward did not pay twice", inviteeProfile.gold == goldBefore + cfg.InviteeGold)
local publishedBefore = #h.MessagingService.published
catches(invitee, inviteeProfile, 1)
waitFor(function(): boolean
	return inviteeProfile.referral.inviterCredited == true
end, 30)
check(`credited at catch {CREDIT_AT}: one mailbox entry`, mailboxSize(3000) == 1 and mailbox(3000)["3001"] ~= nil)
check("inviterCredited set after the write", inviteeProfile.referral.inviterCredited == true)
check("the inviter's servers were told (MessagingService)", #h.MessagingService.published == publishedBefore + 1)
catches(invitee, inviteeProfile, 10)
check(
	"more catches: still one entry, no new publish",
	mailboxSize(3000) == 1 and #h.MessagingService.published == publishedBefore + 1
)
leave(invitee)
local invitee2, invitee2Profile = join(3001, 3000)
catches(invitee2, invitee2Profile, 2)
check("invitee rejoin: no second credit", mailboxSize(3000) == 1 and invitee2Profile.referral.inviterCredited == true)
leave(invitee2)

section("the offline inviter collects on join, once")
income[3000] = 100
local inviter, inviterProfile = join(3000)
local expectedGold = math.max(cfg.InviterFlatGold, 100 * cfg.InviterIncomeSeconds)
waitFor(function(): boolean
	return mailboxSize(3000) == 0
end, 30)
check("paid once on join", referralEvents(inviter, "Inviter") == 1)
check(`paid max(flat, income x seconds) = {expectedGold}`, inviterProfile.gold == expectedGold)
check(
	"credited mark + lifetime count",
	inviterProfile.referral.credited["3001"] == true and inviterProfile.referral.inviterRewards == 1
)
check("the payout was saved before the entry left the mailbox", storedProfile(3000).referral.credited["3001"] == true)
check("the mailbox is empty", mailboxSize(3000) == 0)
leave(inviter)
local inviterAgain, inviterAgainProfile = join(3000)
check(
	"inviter rejoin: no second payout",
	referralEvents(inviterAgain, "Inviter") == 0 and inviterAgainProfile.gold == expectedGold
)
leave(inviterAgain)

-- 3. Online inviter -------------------------------------------------------------------------------------
section("inviter online in the same server")
do
	local inv, invProfile = join(3100)
	local guest, guestProfile = join(3101, 3100)
	catches(guest, guestProfile, CREDIT_AT)
	waitFor(function(): boolean
		return referralEvents(inv, "Inviter") >= 1 and mailboxSize(3100) == 0
	end, 30)
	check("paid straight away", referralEvents(inv, "Inviter") == 1 and invProfile.referral.credited["3101"] == true)
	check("mailbox emptied", mailboxSize(3100) == 0)
	catches(guest, guestProfile, 5)
	h.wait(3)
	check("no second payout", referralEvents(inv, "Inviter") == 1)
	leave(guest)
	leave(inv)
end

-- 4. Inviter leaves mid-claim ------------------------------------------------------------------------
section("inviter leaves while the mailbox read is in flight")
do
	pending.data["3200"] = { ["3201"] = h.os.time() }
	pending.latency = 4
	local inv = h.newPlayer(3200)
	h.addPlayer(inv)
	waitFor(function(): boolean
		return inv:GetAttribute("DataLoaded") == true
	end, 60)
	h.wait(1) -- the claim's read is now in flight
	leave(inv)
	pending.latency = 0.5
	h.wait(10)
	check("nothing paid", referralEvents(inv, "Inviter") == 0)
	local saved = storedProfile(3200)
	check("nothing marked on disk", saved.referral.credited["3201"] == nil and saved.gold == 0)
	check("the entry is still in the mailbox", mailbox(3200)["3201"] ~= nil)
	local back, backProfile = join(3200)
	waitFor(function(): boolean
		return mailboxSize(3200) == 0
	end, 30)
	check(
		"paid once on the next join",
		referralEvents(back, "Inviter") == 1 and backProfile.referral.inviterRewards == 1
	)
	check("mailbox emptied", mailboxSize(3200) == 0)
	leave(back)
end

section("inviter leaves after the payout, before the claim's save")
do
	pending.data["3300"] = { ["3301"] = h.os.time() }
	h.Players.nameDelay = 6 -- the payout's name lookup yields long enough to leave during it
	local inv = h.newPlayer(3300)
	h.addPlayer(inv)
	waitFor(function(): boolean
		return inv:GetAttribute("DataLoaded") == true
	end, 60)
	h.wait(2.5) -- read done; inside payInviter's name lookup
	leave(inv)
	h.Players.nameDelay = 0.05
	h.wait(10)
	local saved = storedProfile(3300)
	check(
		"the release save carried the payout and its mark",
		saved.referral.credited["3301"] == true and saved.gold > 0
	)
	local paidGold = saved.gold
	check("the entry stayed (the claim's save was refused after the release began)", mailbox(3300)["3301"] ~= nil)
	local back, backProfile = join(3300)
	waitFor(function(): boolean
		return mailboxSize(3300) == 0
	end, 30)
	check(
		"rejoin pays nothing more (credited)",
		backProfile.gold == paidGold and backProfile.referral.inviterRewards == 1
	)
	check("and clears the stale entry", mailboxSize(3300) == 0)
	leave(back)
end

-- 5. Failed writes ----------------------------------------------------------------------------------------
section("claim save fails: the entry stays and is never paid twice")
do
	pending.data["3400"] = { ["3401"] = h.os.time() }
	local profiles = h.stores[PROFILE_STORE]
	local inv = h.newPlayer(3400)
	h.addPlayer(inv)
	waitFor(function(): boolean
		return inv:GetAttribute("DataLoaded") == true
	end, 60)
	profiles.failWhen = function(key: string): boolean
		return key == "u_3400"
	end
	h.wait(30)
	local prof = DataService.Get(inv)
	check("paid in memory once", prof ~= nil and prof.referral.inviterRewards == 1)
	check("the entry stays while the save fails", mailbox(3400)["3401"] ~= nil)
	profiles.failWhen = nil
	leave(inv)
	local back, backProfile = join(3400)
	waitFor(function(): boolean
		return mailboxSize(3400) == 0
	end, 30)
	check("after the release save: rejoin pays nothing more", backProfile.referral.inviterRewards == 1)
	check("entry cleared", mailboxSize(3400) == 0)
	leave(back)
end

section("mailbox write fails: inviterCredited stays false, retried after the back-off")
do
	local guest, guestProfile = join(3501, 3500)
	catches(guest, guestProfile, CREDIT_AT - 1)
	pending.failWhen = function(key: string): boolean
		return key == "3500"
	end
	catches(guest, guestProfile, 1)
	h.wait(12) -- three failed attempts (2 s + 4 s back-off)
	check(
		"not credited after the failed write",
		guestProfile.referral.inviterCredited == false and mailboxSize(3500) == 0
	)
	pending.failWhen = nil
	local callsBefore = pending.calls
	catches(guest, guestProfile, 1)
	h.wait(3)
	check("a catch inside the back-off does not retry", pending.calls == callsBefore and mailboxSize(3500) == 0)
	h.wait(ServerGuards.Referral.CreditRetrySeconds)
	catches(guest, guestProfile, 1)
	waitFor(function(): boolean
		return guestProfile.referral.inviterCredited == true
	end, 30)
	check(
		"a catch after the back-off credits",
		mailboxSize(3500) == 1 and guestProfile.referral.inviterCredited == true
	)
	leave(guest)
end

section("credit failed in an earlier session: retried on the next join")
do
	local guest, guestProfile = join(3601, 3600)
	pending.failWhen = function(key: string): boolean
		return key == "3600"
	end
	catches(guest, guestProfile, CREDIT_AT)
	h.wait(12)
	check("failed this session", guestProfile.referral.inviterCredited == false)
	leave(guest)
	pending.failWhen = nil
	local back, backProfile = join(3601, 3600)
	waitFor(function(): boolean
		return backProfile.referral.inviterCredited == true
	end, 30)
	check("credited on rejoin", mailboxSize(3600) == 1 and backProfile.referral.inviterCredited == true)
	leave(back)
end

section("invitee leaves while the credit write is in flight: never paid twice")
do
	local guest, guestProfile = join(3801, 3800)
	catches(guest, guestProfile, CREDIT_AT - 1)
	pending.latency = 4
	guestProfile.stats.catches += 1
	GameEvents.Fire(guest, "Catch", 1, {})
	h.wait(1) -- the mailbox write is in flight
	leave(guest)
	pending.latency = 0.5
	h.wait(10)
	check("the write landed", mailbox(3800)["3801"] ~= nil)
	check("but inviterCredited never reached disk", storedProfile(3801).referral.inviterCredited == false)
	local inv, invProfile = join(3800)
	waitFor(function(): boolean
		return mailboxSize(3800) == 0
	end, 30)
	check("the inviter is paid once", referralEvents(inv, "Inviter") == 1)
	leave(inv)
	local back, backProfile = join(3801, 3800)
	waitFor(function(): boolean
		return backProfile.referral.inviterCredited == true
	end, 30)
	check("the invitee's next session credits again (a new mailbox entry)", mailboxSize(3800) == 1)
	leave(back)
	local inv2, inv2Profile = join(3800)
	waitFor(function(): boolean
		return mailboxSize(3800) == 0
	end, 30)
	check(
		"the repeat entry pays nothing (credited) and is cleared",
		referralEvents(inv2, "Inviter") == 0 and inv2Profile.referral.inviterRewards == 1 and mailboxSize(3800) == 0
	)
	leave(inv2)
end

-- 6. Caps -------------------------------------------------------------------------------------------------
section("lifetime cap")
do
	local capped = {
		referral = {
			referredBy = 0,
			inviteeRewarded = false,
			inviterRewards = cfg.MaxInviterRewards,
			credited = {},
			inviterCredited = false,
		},
	}
	h.DataStoreService:GetDataStore(PROFILE_STORE).data["u_3700"] = { data = capped }
	pending.data["3700"] = { ["3701"] = h.os.time() }
	local inv, invProfile = join(3700)
	waitFor(function(): boolean
		return mailboxSize(3700) == 0
	end, 30)
	check("a capped inviter is paid nothing", referralEvents(inv, "Inviter") == 0 and invProfile.gold == 0)
	check("and the entry is cleared", mailboxSize(3700) == 0)
	leave(inv)
end

Harness.finish("referral")
