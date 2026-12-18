-- Robux receipt and game-pass test: runs the REAL MonetizationService + DataService +
-- ProfileSessions under Lune with a fake MarketplaceService / DataStore (audit P0-2, SEC-6/7).
-- GachaService is stubbed (records Robux pulls), everything else is the shipped code.
--
--   lune run tools/test/receipts.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local lunetask = require("@lune/task")
local roblox = require("@lune/roblox")

local Harness = require("./harness")
local check, section = Harness.check, Harness.section
local Enum = (roblox :: any).Enum

local STORE = "PlayerData_v1"
local AD_PRODUCT_ID = 900_001 -- stand-in id for AdOfflineDouble (0 in source until created)

local h = Harness.new({ timeScale = 0.02 })
local robuxPulls: { { player: any, count: number } } = {}
h.Stub("src/server/Services/GachaService.luau", {
	GrantRobuxPulls = function(player: any, count: number, _guaranteeEpic: boolean): any
		table.insert(robuxPulls, { player = player, count = count })
		return {}
	end,
})

local Monetization = h.Require("src/shared/Config/Monetization.luau")
local GameEvents = h.Require("src/server/Util/GameEvents.luau")
local DataService = h.Require("src/server/Services/DataService.luau")
local MonetizationService = h.Require("src/server/Services/MonetizationService.luau")

local adItem = Monetization.Get("AdOfflineDouble")
assert(adItem, "AdOfflineDouble missing")
adItem.id = AD_PRODUCT_ID

local events: { { player: any, name: string, context: any } } = {}
GameEvents.On(function(player: any, name: string, _amount: number, context: any)
	table.insert(events, { player = player, name = name, context = context })
end)
local function countEvents(player: any, name: string): number
	local n = 0
	for _, e in events do
		if e.player == player and e.name == name then
			n += 1
		end
	end
	return n
end

DataService.Init()
MonetizationService.Init()
DataService.Start()
MonetizationService.Start()
local processReceipt = h.MarketplaceService.ProcessReceipt
check("MonetizationService installed ProcessReceipt", type(processReceipt) == "function")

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

local function join(userId: number): (any, any)
	local player = h.newPlayer(userId)
	h.addPlayer(player)
	waitFor(function(): boolean
		return player:GetAttribute("DataLoaded") == true or player.kicked ~= nil
	end, 60)
	h.wait(2) -- let the join-time pass / policy checks finish
	return player, DataService.Get(player)
end

local function leaveAndWait(player: any)
	h.removePlayer(player)
	waitFor(function(): boolean
		local envelope = h.stores[STORE].data["u_" .. player.UserId]
		return envelope ~= nil and envelope.lock == nil
	end, 60)
end

local function receipt(player: any, purchaseId: string, productId: number?, channel: any?): any
	return {
		PlayerId = player.UserId,
		ProductId = productId or AD_PRODUCT_ID,
		PurchaseId = purchaseId,
		CurrencySpent = 0,
		ProductPurchaseChannel = channel or Enum.ProductPurchaseChannel.AdReward,
	}
end

local function decide(r: any): string
	return processReceipt(r).Name
end

local function storedPurchases(userId: number): { string }
	local envelope = h.stores[STORE].data["u_" .. userId]
	return if envelope and envelope.data then envelope.data.purchases else {}
end

local function offerOffline(profile: any, gold: number)
	profile.lastOffline = { gold = gold, at = h.os.time(), doubled = false }
end

-- 1. Grant once per PurchaseId --------------------------------------------------------------------
section("a receipt grants once and is acknowledged only after the save")
local player, profile = join(1001)
check("the buyer's profile is loaded", profile ~= nil)
offerOffline(profile, 1000)
local gold0 = profile.gold
check("first delivery -> PurchaseGranted", decide(receipt(player, "r1")) == "PurchaseGranted")
check("the grant paid the offline Gold once", profile.gold == gold0 + 1000)
check("the PurchaseId is on disk", table.find(storedPurchases(1001), "r1") ~= nil)
check("one AdReward event", countEvents(player, "AdReward") == 1)
check("a retry of the same receipt -> PurchaseGranted", decide(receipt(player, "r1")) == "PurchaseGranted")
check("the retry granted nothing", profile.gold == gold0 + 1000)
check("still one AdReward event", countEvents(player, "AdReward") == 1)

-- 2. Concurrent duplicates ------------------------------------------------------------------------
section("concurrent duplicate deliveries")
offerOffline(profile, 500)
local gold1 = profile.gold
local decisions: { string } = {}
for _ = 1, 3 do
	lunetask.spawn(function()
		table.insert(decisions, decide(receipt(player, "r2")))
	end)
end
waitFor(function(): boolean
	return #decisions == 3
end, 60)
check("all three answered", #decisions == 3)
local granted = 0
for _, d in decisions do
	if d == "PurchaseGranted" then
		granted += 1
	end
end
check(`every answer is PurchaseGranted ({table.concat(decisions, ", ")})`, granted == 3)
check("the Gold was granted exactly once", profile.gold == gold1 + 500)
check("exactly one AdReward event for r2", countEvents(player, "AdReward") == 2)

-- 3. Save failure -----------------------------------------------------------------------------------
section("save failure: NotProcessedYet, then Granted only after a save lands")
offerOffline(profile, 250)
local gold2 = profile.gold
local store = h.stores[STORE]
store.failWhen = function(key: string): boolean
	return key == "u_1001"
end
check("delivery while every save fails -> NotProcessedYet", decide(receipt(player, "r3")) == "NotProcessedYet")
check("the grant is in memory (paid once)", profile.gold == gold2 + 250)
check("not on disk", table.find(storedPurchases(1001), "r3") == nil)
check("no analytics event yet", countEvents(player, "AdReward") == 2)
check("a retry while saves still fail -> NotProcessedYet", decide(receipt(player, "r3")) == "NotProcessedYet")
check("the retry did not grant again", profile.gold == gold2 + 250)
store.failWhen = nil
check("a retry once saves work -> PurchaseGranted", decide(receipt(player, "r3")) == "PurchaseGranted")
check("still granted exactly once", profile.gold == gold2 + 250)
check("now on disk", table.find(storedPurchases(1001), "r3") ~= nil)
check("the event fired once, on the acknowledging call", countEvents(player, "AdReward") == 3)

section("save failure, then the player leaves: the release save carries the grant")
offerOffline(profile, 300)
store.failWhen = function(key: string): boolean
	return key == "u_1001"
end
check("delivery with failing saves -> NotProcessedYet", decide(receipt(player, "r4")) == "NotProcessedYet")
store.failWhen = nil
leaveAndWait(player)
check("the release save wrote r4", table.find(storedPurchases(1001), "r4") ~= nil)
local goldOnDisk = store.data["u_1001"].data.gold
local player2, profile2 = join(1001)
check("rejoined", profile2 ~= nil)
check("redelivery on the next join -> PurchaseGranted", decide(receipt(player2, "r4")) == "PurchaseGranted")
check("no second grant", profile2 ~= nil and profile2.gold == goldOnDisk)

section("save failure and the release save fails too: the redelivery grants (one grant on disk)")
offerOffline(profile2, 400)
local goldBefore = profile2.gold
store.failWhen = function(key: string): boolean
	return key == "u_1001"
end
check("delivery -> NotProcessedYet", decide(receipt(player2, "r5")) == "NotProcessedYet")
h.removePlayer(player2)
h.wait(40) -- three release attempts fail
store.failWhen = nil
check("nothing about r5 reached disk", table.find(storedPurchases(1001), "r5") == nil)
local player3, profile3 = join(1001)
check("rejoined (the stale lock of this server was taken over)", profile3 ~= nil and player3.kicked == nil)
if profile3 then
	check("the lost session's Gold is not on disk", profile3.gold == goldBefore)
	profile3.lastOffline = { gold = 400, at = h.os.time(), doubled = false } -- the payout it came with
	check("redelivery -> PurchaseGranted", decide(receipt(player3, "r5")) == "PurchaseGranted")
	check("granted exactly once overall", profile3.gold == goldBefore + 400)
end

-- 4. Refusals ---------------------------------------------------------------------------------------
section("refusals")
local absent = h.newPlayer(4040)
check("buyer not in the server -> NotProcessedYet", decide(receipt(absent, "r6")) == "NotProcessedYet")

store.latency = 6 -- the next load is slow
local loadingPlayer = h.newPlayer(4041)
h.addPlayer(loadingPlayer)
h.wait(1)
check(
	"buyer present but profile still loading -> NotProcessedYet",
	DataService.Get(loadingPlayer) == nil and decide(receipt(loadingPlayer, "r7")) == "NotProcessedYet"
)
store.latency = 0.5
waitFor(function(): boolean
	return loadingPlayer:GetAttribute("DataLoaded") == true
end, 60)
check("...and the redelivery after the load grants", decide(receipt(loadingPlayer, "r7")) == "PurchaseGranted")

check("unknown product id -> NotProcessedYet", decide(receipt(player3, "r8", 424242)) == "NotProcessedYet")
check("...with a warning", h.warnedWith("Receipt for unknown product 424242"))
local pullsBefore = #robuxPulls
check("product id 0 never matches an item", Monetization.GetProduct(0) == nil)
check("a receipt with product id 0 -> NotProcessedYet", decide(receipt(player3, "r9", 0)) == "NotProcessedYet")
-- The real Creator Hub ids of the two zeroed random products (comments in Config/Monetization).
for _, liveId in { 3742762423, 3742762883 } do
	check(
		`zeroed random product {liveId} -> NotProcessedYet (never granted while SellRandomItems is off)`,
		decide(receipt(player3, `r-live-{liveId}`, liveId, Enum.ProductPurchaseChannel.InExperience))
			== "NotProcessedYet"
	)
end
check("no Robux pull was granted", #robuxPulls == pullsBefore)
for _, key in { "GuaranteedEpicPull", "LuckyMultiPull" } do
	local item = Monetization.Get(key)
	check(`{key} has id 0 in source`, item ~= nil and item.id == 0)
	h.wait(1.1) -- PurchaseIntent rate limit
	local answer = h.invoke(player3, "PurchaseIntent", key)
	check(`PurchaseIntent {key} is refused ({tostring(answer.error)})`, answer.ok == false)
end

section("an ad-only product bought with Robux is still granted (and flagged)")
if profile3 then
	offerOffline(profile3, 50)
	local g = profile3.gold
	check(
		"InExperience channel -> PurchaseGranted",
		decide(receipt(player3, "r10", AD_PRODUCT_ID, Enum.ProductPurchaseChannel.InExperience)) == "PurchaseGranted"
	)
	check("paid once", profile3.gold == g + 50)
	check("warned to keep it Unlisted", h.warnedWith("bought with Robux, not earned from an ad"))
end

-- 5. Game passes ------------------------------------------------------------------------------------
section("game pass bought in this server: granted only after UserOwnsGamePassAsync confirms")
local market = h.MarketplaceService
local passItem = Monetization.Get("PondExpansionI")
assert(passItem and passItem.id ~= 0, "PondExpansionI needs its live id")
local passId = passItem.id

local function passCase(
	userId: number,
	label: string,
	answers: any,
	purchased: any,
	expectGrant: boolean,
	wait: number?
)
	local p = join(userId)
	market.ownership[userId] = { [passId] = answers }
	local callsBefore = market.ownsCalls
	local grantsBefore = countEvents(p, "RobuxPurchase")
	market.PromptGamePassPurchaseFinished:Fire(p, passId, purchased)
	h.wait(wait or 14)
	local slots = MonetizationService.GetPondGrants(p)
	local grantedNow = slots == (passItem.grants.pondSlots or 0) and slots > 0
	check(`{label}: {if expectGrant then "granted" else "not granted"}`, grantedNow == expectGrant)
	check(
		`  {label}: RobuxPurchase events = {if expectGrant then 1 else 0}`,
		countEvents(p, "RobuxPurchase") - grantsBefore == (if expectGrant then 1 else 0)
	)
	return p, market.ownsCalls - callsBefore
end

passCase(2001, "owned at once", { true }, true, true)
local _, calls2002 = passCase(2002, "error, then owned", { "error", true }, true, true)
check("  error then owned: two ownership calls", calls2002 == 2)
local _, calls2003 = passCase(2003, "cache lag: false, false, true", { false, false, true }, true, true)
check("  cache lag: three calls", calls2003 == 3)
local p2004, calls2004 = passCase(2004, "faked event, never owned", { false }, true, false)
check("  never owned: every PassVerify delay tried", calls2004 == #Monetization.PassVerify.RetryDelays)
check(
	"  never owned: the player is told to rejoin",
	#h.firedTo(p2004, "Notify") > 0
		and string.find(h.firedTo(p2004, "Notify")[#h.firedTo(p2004, "Notify")][1], "Rejoin", 1, true) ~= nil
)
local _, calls2005 = passCase(2005, "always errors", { "error" }, true, false)
check("  always errors: gives up after the schedule", calls2005 == #Monetization.PassVerify.RetryDelays)
local _, calls2006 = passCase(2006, "purchased = false", { true }, false, false, 2)
check("  purchased = false: no ownership call at all", calls2006 == 0)
local _, calls2007 = passCase(2007, 'purchased = "true" (wrong type)', { true }, "true", false, 2)
check("  wrong-type purchased: no call", calls2007 == 0)

section("duplicate purchase-finished events while verifying")
do
	local p = join(2008)
	market.ownership[2008] = { [passId] = { false, true } }
	local before = market.ownsCalls
	for _ = 1, 4 do
		market.PromptGamePassPurchaseFinished:Fire(p, passId, true)
	end
	h.wait(14)
	check("one verification run (2 calls), not four", market.ownsCalls - before == 2)
	check("granted once", countEvents(p, "RobuxPurchase") == 1)
	market.PromptGamePassPurchaseFinished:Fire(p, passId, true)
	h.wait(3)
	check("an event after the grant is ignored", countEvents(p, "RobuxPurchase") == 1)
end

section("pass owned before joining: granted by the join-time check")
do
	market.ownership[2009] = { [passId] = { true } }
	local p = join(2009)
	check("join-time ownership grants the slots", MonetizationService.GetPondGrants(p) == passItem.grants.pondSlots)
	check("no RobuxPurchase event for a pass bought elsewhere", countEvents(p, "RobuxPurchase") == 0)
	-- Two errors fail ownsPass's own two tries at join; the session recheck then answers true.
	market.ownership[2010] = { [passId] = { "error", "error", true } }
	local q = join(2010)
	h.wait(14)
	check(
		"join-time lookup failing (web error): rechecked this session and granted",
		MonetizationService.GetPondGrants(q) == passItem.grants.pondSlots
	)
	check("  granted silently (no RobuxPurchase: bought before this session)", countEvents(q, "RobuxPurchase") == 0)
	market.ownership[2011] = { [passId] = { "error" } }
	local r = join(2011)
	h.wait(40)
	check("a lookup that never answers: not granted, no crash", MonetizationService.GetPondGrants(r) == 0)
	check("  ...and it says so in the log", h.warnedWith("ownership could not be checked this session"))
	market.ownership[2012] = { [passId] = { false } }
	h.wait(30)
	local before = market.ownsCallsByPass[passId] or 0
	local t = join(2012)
	h.wait(20)
	check(
		"not owned at join: that pass checked once, no recheck",
		(market.ownsCallsByPass[passId] or 0) - before == 1 and MonetizationService.GetPondGrants(t) == 0
	)
end

Harness.finish("receipts")
