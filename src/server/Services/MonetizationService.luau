--!strict
-- Robux store, policy first (improvement plan 3.3). Catalog: Config/Monetization.
--
--   * One ProcessReceipt for every developer product. Idempotent: the receipt's
--     PurchaseId is recorded in the (session-locked) profile together with the grant,
--     and PurchaseGranted is returned only once that id is in data a save actually
--     wrote (DataService.IsPurchaseSaved). A retry, or a concurrent duplicate call, that
--     finds the id granted but not yet saved never grants again: it saves and is
--     acknowledged only if that save lands. The analytics event fires once, on the call
--     that acknowledges. No profile loaded -> NotProcessedYet, so Roblox redelivers it on
--     the player's next join.
--   * Passes: UserOwnsGamePassAsync (pcall, retried, cached per session) at join, and for a
--     purchase made in this server PromptGamePassPurchaseFinished followed by a fresh
--     ownership check (Monetization.PassVerify) before anything is granted.
--   * The Angler's Club subscription: GetUserSubscriptionStatusAsync on join and on
--     Players.UserSubscriptionStatusChanged. A failed lookup never revokes perks.
--   * PolicyService: ArePaidRandomItemsRestricted per player (pcall, retried, cached;
--     restricted until it answers). Random items are hidden from, refused to and never
--     granted to restricted players.
--   * Prices: GetProductInfoAsync, cached and refreshed (the client also fetches its
--     own personalized price, so Price Optimization works).
--   * The client sends intents only (PurchaseIntent). Grants happen only here, from
--     receipts, ownership and subscription status.
--   * Rewarded video ad (AdService) that pays the last offline payout once more; the
--     reward is granted from the receipt, never from the ad result.

local AdService = game:GetService("AdService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local Monetization = require(Shared.Config.Monetization)
local Prestige = require(Shared.Config.Prestige)

local DataService = require(script.Parent.DataService)
local GachaService = require(script.Parent.GachaService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile
type ItemDef = Monetization.ItemDef

type PolicyState = {
	known: boolean, -- PolicyService answered
	restricted: boolean, -- ArePaidRandomItemsRestricted (true until known)
	fetchedAt: number, -- os.clock() of the last attempt
	fetching: boolean,
}

type Entitlements = {
	passes: { [string]: boolean }, -- item key -> owned (only ever set to true in a session)
	club: boolean,
	loaded: boolean, -- ownership + subscription checks have run once
	clubIntentAt: number, -- os.clock() of the last Club PurchaseIntent; 0 = none
}

type PriceEntry = {
	robux: number?,
	forSale: boolean,
	fetchedAt: number,
}

local MonetizationService = {}

local policies: { [Player]: PolicyState } = {}
local entitlements: { [Player]: Entitlements } = {}
local prices: { [string]: PriceEntry } = {}
local adInFlight: { [Player]: boolean } = {}
local changedCallbacks: { (Player) -> () } = {}
-- Analytics for a receipt granted in this session but not acknowledged yet (its save had not
-- landed): fired by whichever call acknowledges it, so retries are counted exactly once.
local pendingReceiptEvents: { [Player]: { [string]: { name: string, context: { [string]: any } } } } = {}
local passVerifying: { [Player]: { [string]: boolean } } = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Policy ------------------------------------------------------------------------------

local function fetchPolicy(player: Player)
	local state = policies[player]
	if not state or state.fetching then
		return
	end
	state.fetching = true
	local cfg = Monetization.Policy
	for attempt = 1, cfg.Attempts do
		local ok, info = pcall(function(): { [string]: any }
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and type(info) == "table" then
			state.known = true
			state.restricted = info.ArePaidRandomItemsRestricted == true
			break
		end
		warn(`[Monetization] Policy lookup {attempt} failed for {player.Name}: {info}`)
		if attempt < cfg.Attempts and player:IsDescendantOf(Players) then
			task.wait(cfg.RetryBaseSeconds * 2 ^ (attempt - 1))
		end
	end
	state.fetchedAt = os.clock()
	state.fetching = false
end

-- True only when PolicyService has answered and paid random items are allowed.
function MonetizationService.IsPaidRandomAllowed(player: Player): boolean
	local state = policies[player]
	if not state then
		return false
	end
	if
		not state.known
		and not state.fetching
		and os.clock() - state.fetchedAt >= Monetization.Policy.RefreshFailedAfter
	then
		task.spawn(fetchPolicy, player)
	end
	return state.known and not state.restricted
end

-- Prices ------------------------------------------------------------------------------

local function infoTypeFor(item: ItemDef): Enum.InfoType?
	if item.kind == "Product" then
		return Enum.InfoType.Product
	elseif item.kind == "GamePass" then
		return Enum.InfoType.GamePass
	end
	return nil -- subscription prices are localized and client-only (GetSubscriptionProductInfoAsync)
end

local function refreshPrice(item: ItemDef)
	local infoType = infoTypeFor(item)
	if not infoType or not Monetization.IsConfigured(item) or item.adOnly then
		return
	end
	local ok, info = pcall(function(): { [string]: any }
		return MarketplaceService:GetProductInfoAsync(item.id, infoType)
	end)
	if ok and type(info) == "table" then
		local robux = info.PriceInRobux
		prices[item.key] = {
			robux = if type(robux) == "number" then robux else nil,
			-- Developer products may not report IsForSale; only an explicit false hides one.
			forSale = info.IsForSale ~= false,
			fetchedAt = os.clock(),
		}
	else
		warn(`[Monetization] Price lookup failed for {item.key}: {info}`)
	end
end

local function priceOf(item: ItemDef): (number, boolean)
	local entry = prices[item.key]
	if entry and entry.robux then
		return entry.robux, true
	end
	return item.fallbackRobux, false
end

-- Entitlements ------------------------------------------------------------------------

local function ownsPass(player: Player, passId: number): boolean?
	for attempt = 1, 2 do
		local ok, owns = pcall(function(): boolean
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok then
			return owns == true
		end
		warn(`[Monetization] Pass check {attempt} failed for {player.Name}: {owns}`)
		task.wait(1)
	end
	return nil
end

-- nil = the lookup failed (keep whatever was known).
local function fetchClubStatus(player: Player): boolean?
	local item = Monetization.Get("AnglersClub")
	if not item or not Monetization.IsConfigured(item) then
		return false
	end
	local ok, status = pcall(function(): { [string]: any }
		return MarketplaceService:GetUserSubscriptionStatusAsync(player, item.subscriptionId)
	end)
	if ok and type(status) == "table" then
		return status.IsSubscribed == true
	end
	warn(`[Monetization] Subscription check failed for {player.Name}: {status}`)
	return nil
end

local function isSkinEntitled(player: Player, skinId: string): boolean
	local ent = entitlements[player]
	if not ent or not Monetization.GetRodSkin(skinId) then
		return false
	end
	-- Earned finishes (Tide Pearls), never sold for Robux.
	local profile = DataService.Get(player)
	if profile and Prestige.OwnsRodSkin(profile.prestige, skinId) then
		return true
	end
	for _, item in Monetization.Items do
		if item.grants.rodSkin == skinId then
			if item.kind == "GamePass" and ent.passes[item.key] then
				return true
			elseif item.kind == "Subscription" and ent.club then
				return true
			end
		end
	end
	return false
end

-- Pond extras from owned passes: (extra slots, gold aura). Used by PondService.
function MonetizationService.GetPondGrants(player: Player): (number, boolean)
	local ent = entitlements[player]
	if not ent then
		return 0, false
	end
	local slots, aura = 0, false
	for _, item in Monetization.Items do
		if item.kind == "GamePass" and ent.passes[item.key] then
			slots += item.grants.pondSlots or 0
			aura = aura or item.grants.goldAura == true
		end
	end
	return slots, aura
end

function MonetizationService.IsClubMember(player: Player): boolean
	local ent = entitlements[player]
	return ent ~= nil and ent.club
end

-- Called with the player whenever passes or Club status change (PondService recomputes).
function MonetizationService.OnEntitlementsChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

local function applyCosmetics(player: Player)
	local profile = DataService.Get(player)
	local ent = entitlements[player]
	if not profile or not ent then
		return
	end
	local skin = profile.cosmetics.rodSkin
	player:SetAttribute("RodSkin", if skin ~= "" and isSkinEntitled(player, skin) then skin else nil)
	player:SetAttribute("AnglersClub", if ent.club then true else nil)
end

-- Re-applies the worn finish after an entitlement outside this service changes (a finish
-- bought with Tide Pearls in PrestigeService).
function MonetizationService.RefreshCosmetics(player: Player)
	applyCosmetics(player)
	DataService.MarkDirty(player)
end

local function grantClubBait(player: Player)
	local ent = entitlements[player]
	local profile = DataService.Get(player)
	if not ent or not ent.club or not profile then
		return
	end
	local today = os.time() // 86400
	if profile.club.lastBaitDay == today then
		return
	end
	profile.club.lastBaitDay = today
	local parts: { string } = {}
	for baitId, amount in Monetization.Club.DailyBait do
		profile.baits[baitId] = math.min(Monetization.Club.MaxBaitStack, (profile.baits[baitId] or 0) + amount)
		local def = Baits.Get(baitId)
		table.insert(parts, `{amount} {if def then def.name else baitId}`)
	end
	table.sort(parts)
	DataService.MarkDirty(player)
	Net.Event("Notify"):FireClient(player, `Angler's Club: +{table.concat(parts, ", ")} for today.`, "good")
end

local function notifyChanged(player: Player)
	applyCosmetics(player)
	DataService.MarkDirty(player)
	for _, callback in changedCallbacks do
		local ok, err = pcall(function()
			callback(player)
		end)
		if not ok then
			warn(`[Monetization] entitlement callback failed: {err}`)
		end
	end
end

local function refreshClub(player: Player)
	local ent = entitlements[player]
	if not ent then
		return
	end
	local status = fetchClubStatus(player)
	if status == nil or not entitlements[player] then
		return
	end
	local was = ent.club
	ent.club = status
	if status and not was then
		local item = Monetization.Get("AnglersClub")
		if item and ent.clubIntentAt > 0 and os.clock() - ent.clubIntentAt <= Monetization.ClubIntentWindowSeconds then
			ent.clubIntentAt = 0
			local robux = priceOf(item)
			GameEvents.Fire(
				player,
				"RobuxPurchase",
				1,
				{ key = item.key, kind = item.kind, category = item.category, robux = robux }
			)
			Net.Event("Notify"):FireClient(player, "Welcome to the Angler's Club!", "good")
		end
		grantClubBait(player)
	end
	if status ~= was then
		notifyChanged(player)
	end
end

-- A join-time ownership lookup that failed (web error, not "not owned") is tried again on the
-- PassVerify schedule, so a pass owner is not left without their slots for the whole session
-- by one bad request. Granted silently: the pass was bought before this session.
local function recheckFailedPass(player: Player, item: ItemDef)
	for _, delay in Monetization.PassVerify.RetryDelays do
		if delay > 0 then
			task.wait(delay)
		end
		local ent = entitlements[player]
		if not ent or not player:IsDescendantOf(Players) then
			return
		end
		if ent.passes[item.key] then
			return -- granted meanwhile (bought here, or a DevCommand)
		end
		local owns = ownsPass(player, item.id)
		if owns == true then
			if entitlements[player] == ent then
				ent.passes[item.key] = true
				notifyChanged(player)
			end
			return
		elseif owns == false then
			return
		end
	end
	warn(`[Monetization] Pass {item.key} for {player.Name}: ownership could not be checked this session`)
end

local function loadEntitlements(player: Player)
	local ent = entitlements[player]
	if not ent then
		return
	end
	for _, item in Monetization.Items do
		if item.kind == "GamePass" and Monetization.IsConfigured(item) and not ent.passes[item.key] then
			local owns = ownsPass(player, item.id)
			if owns == true then
				ent.passes[item.key] = true
			elseif owns == nil then
				task.spawn(recheckFailedPass, player, item)
			end
		end
	end
	if not entitlements[player] then
		return
	end
	local club = fetchClubStatus(player)
	if club ~= nil then
		ent.club = club
	end
	ent.loaded = true
	grantClubBait(player)
	notifyChanged(player)
end

-- Receipts ----------------------------------------------------------------------------

-- Applies a developer product's grant. Returns (granted, gold paid by the grant).
local function grantProduct(player: Player, profile: Profile, item: ItemDef): (boolean, number)
	local grants = item.grants
	if grants.rodPulls then
		local results = GachaService.GrantRobuxPulls(player, grants.rodPulls, grants.guaranteeEpic == true)
		return results ~= nil, 0
	elseif grants.offlineDouble then
		local last = profile.lastOffline
		if last.gold > 0 and not last.doubled then
			local gold = last.gold
			last.doubled = true
			DataService.AddGold(player, gold)
			DataService.MarkDirty(player)
			Net.Event("Notify")
				:FireClient(player, `Offline bonus: +{Format.Number(gold)} Gold. Thanks for watching!`, "good")
			return true, gold
		end
		-- Nothing left to double (already doubled): the ad was free, so acknowledge it.
		return true, 0
	end
	warn(`[Monetization] Product {item.key} has no grant handler`)
	return false, 0
end

-- Fires the analytics event remembered for this receipt, if this server granted it and has
-- not reported it yet.
local function fireReceiptEvent(player: Player, purchaseId: string)
	local pending = pendingReceiptEvents[player]
	local entry = if pending then pending[purchaseId] else nil
	if pending and entry then
		pending[purchaseId] = nil
		GameEvents.Fire(player, entry.name, 1, entry.context)
	end
end

-- Saves the profile and reports whether `purchaseId` is now on disk.
local function saveAndConfirm(player: Player, purchaseId: string): boolean
	if DataService.IsPurchaseSaved(player, purchaseId) then
		return true
	end
	return DataService.SaveNow(player) and DataService.IsPurchaseSaved(player, purchaseId)
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local productId = receipt.ProductId
	local item = if type(productId) == "number" then Monetization.GetProduct(productId) else nil
	if not item then
		warn(`[Monetization] Receipt for unknown product {tostring(productId)}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = if player then DataService.Get(player) else nil
	if not player or not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receipt.PurchaseId)
	if DataService.HasPurchase(player, purchaseId) then
		-- Already granted: never twice. Acknowledge only once the grant is on disk (a retry
		-- after a failed save, or a duplicate call arriving while the first one saves).
		if saveAndConfirm(player, purchaseId) then
			fireReceiptEvent(player, purchaseId)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if item.isRandom then
		local policy = policies[player]
		if not policy or not policy.known then
			-- Ask again once PolicyService has answered; Roblox redelivers the receipt.
			MonetizationService.IsPaidRandomAllowed(player)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if policy.restricted or not Monetization.SellRandomItems then
			-- Never grant a paid random item where it is restricted (or while sales are
			-- off). Only reachable by bypassing PurchaseIntent; keep these products Unlisted.
			warn(`[Monetization] Refused {item.key} for {player.Name}: paid random items not allowed`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end

	local channel = receipt.ProductPurchaseChannel
	local viaAd = channel == Enum.ProductPurchaseChannel.AdReward
	if item.adOnly and not viaAd then
		-- The ad reward is never prompted for Robux. Grant it so a buyer is never
		-- shortchanged, but flag it: it means the product was listed or prompted.
		warn(`[Monetization] {item.key} was bought with Robux, not earned from an ad. Keep it Unlisted.`)
	end

	local ok, granted, gold = pcall(grantProduct, player, profile, item)
	if not ok then
		warn(`[Monetization] Grant failed for {item.key} ({player.Name}): {granted}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not granted then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Record the id with the grant, then save both together. If the save fails the
	-- receipt stays open; the retry finds the id (the grant is still in this session's
	-- profile), never grants again, and is acknowledged only once a save has written it.
	DataService.RecordPurchase(player, purchaseId)
	DataService.MarkDirty(player)
	local pending = pendingReceiptEvents[player]
	if not pending then
		pending = {}
		pendingReceiptEvents[player] = pending
	end
	if item.adOnly and viaAd then
		pending[purchaseId] = { name = "AdReward", context = { key = item.key, gold = gold } }
	else
		local spent = receipt.CurrencySpent
		pending[purchaseId] = {
			name = "RobuxPurchase",
			context = {
				key = item.key,
				kind = item.kind,
				category = item.category,
				robux = if type(spent) == "number" then spent else priceOf(item),
				gold = if gold > 0 then gold else nil,
			},
		}
	end
	if not saveAndConfirm(player, purchaseId) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	fireReceiptEvent(player, purchaseId)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function safeProcessReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local ok, decision = pcall(processReceipt, receipt)
	if ok then
		return decision
	end
	warn(`[Monetization] ProcessReceipt error: {decision}`)
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Requests ----------------------------------------------------------------------------

local function offlineOffer(profile: Profile): (number, number)
	local item = Monetization.Get(Monetization.Ads.OfflineDoubleKey)
	local last = profile.lastOffline
	if not item or not Monetization.IsConfigured(item) or last.gold <= 0 or last.doubled then
		return 0, 0
	end
	local endsIn = Monetization.Ads.WindowSeconds - (os.time() - last.at)
	if endsIn <= 0 then
		return 0, 0
	end
	return last.gold, endsIn
end

local function storeItem(player: Player, item: ItemDef, ent: Entitlements): { [string]: any }?
	if item.adOnly then
		return nil
	end
	if item.isRandom and not (Monetization.SellRandomItems and MonetizationService.IsPaidRandomAllowed(player)) then
		return nil
	end
	local configured = Monetization.IsConfigured(item)
	if not configured and not RunService:IsStudio() then
		return nil -- live servers never show an item that can't be bought
	end
	local owned = if item.kind == "GamePass"
		then ent.passes[item.key] == true
		elseif item.kind == "Subscription" then ent.club
		else false
	local entry = prices[item.key]
	if configured and entry and not entry.forSale and not owned then
		return nil
	end
	local robux, priceKnown = priceOf(item)
	return {
		key = item.key,
		kind = item.kind,
		category = item.category,
		name = item.name,
		description = item.description,
		id = item.id,
		subscriptionId = item.subscriptionId,
		robux = robux,
		priceKnown = priceKnown,
		owned = owned,
		comingSoon = not configured,
		isRandom = item.isRandom,
		rodSkin = item.grants.rodSkin,
		order = item.order,
	}
end

local function handleGetStore(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "GetStore", Monetization.RateLimits.GetStore) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	local ent = entitlements[player]
	if not profile or not ent then
		return fail("Still loading your data...")
	end
	local items: { { [string]: any } } = {}
	for _, item in Monetization.Items do
		local entry = storeItem(player, item, ent)
		if entry then
			table.insert(items, entry)
		end
	end
	table.sort(items, function(a: { [string]: any }, b: { [string]: any }): boolean
		return a.order < b.order
	end)
	local gold, endsIn = offlineOffer(profile)
	return {
		ok = true,
		items = items,
		loaded = ent.loaded,
		randomOffered = Monetization.SellRandomItems,
		paidRandomRestricted = Monetization.SellRandomItems and not MonetizationService.IsPaidRandomAllowed(player),
		clubPerks = Monetization.Club.Perks,
		offlineDouble = { gold = gold, endsIn = endsIn },
	}
end

local function handlePurchaseIntent(player: Player, key: any): { [string]: any }
	if not RateLimiter.Check(player, "PurchaseIntent", Monetization.RateLimits.PurchaseIntent) then
		return fail("Slow down!")
	end
	local ent = entitlements[player]
	if not DataService.Get(player) or not ent then
		return fail("Still loading your data...")
	end
	if type(key) ~= "string" or #key > 40 then
		return fail("Invalid request.")
	end
	local item = Monetization.Get(key)
	if not item or item.adOnly then
		return fail("That item isn't sold here.")
	end
	if not Monetization.IsConfigured(item) then
		return fail("Coming soon!")
	end
	if item.isRandom then
		if not Monetization.SellRandomItems then
			return fail("That item isn't sold here.")
		end
		if not MonetizationService.IsPaidRandomAllowed(player) then
			return fail("Shrine Blessings aren't available in your region. Gold pulls at the Shrine work as usual.")
		end
	end
	if item.kind == "GamePass" and ent.passes[item.key] then
		return fail("You already own this.")
	end
	if item.kind == "Subscription" then
		if ent.club then
			return fail("You're already in the Angler's Club.")
		end
		ent.clubIntentAt = os.clock()
	end
	GameEvents.Fire(player, "PurchasePrompt", 1, { key = item.key, kind = item.kind, category = item.category })
	return { ok = true, kind = item.kind, id = item.id, subscriptionId = item.subscriptionId }
end

local function handleEquipRodSkin(player: Player, skinId: any): { [string]: any }
	if not RateLimiter.Check(player, "EquipRodSkin", Monetization.RateLimits.EquipRodSkin) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile or not entitlements[player] then
		return fail("Still loading your data...")
	end
	if type(skinId) ~= "string" or #skinId > 32 then
		return fail("Invalid request.")
	end
	if skinId ~= "" then
		if not Monetization.GetRodSkin(skinId) then
			return fail("Unknown finish.")
		end
		if not isSkinEntitled(player, skinId) then
			return fail("You don't own that finish.")
		end
	end
	profile.cosmetics.rodSkin = skinId
	applyCosmetics(player)
	DataService.MarkDirty(player)
	return { ok = true, rodSkin = skinId }
end

local function handleWatchOfflineAd(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "WatchOfflineAd", Monetization.RateLimits.WatchOfflineAd) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if adInFlight[player] then
		return fail("An ad is already playing.")
	end
	local gold = offlineOffer(profile)
	local item = Monetization.Get(Monetization.Ads.OfflineDoubleKey)
	if gold <= 0 or not item then
		return fail("There's no offline bonus to collect right now.")
	end
	adInFlight[player] = true
	local placement = Monetization.Ads.PlacementId
	local ok, result = pcall(function(): Enum.ShowAdResult
		local reward = AdService:CreateAdRewardFromDevProductId(item.id)
		return AdService:ShowRewardedVideoAdAsync(player, reward, if placement ~= 0 then placement else nil)
	end)
	adInFlight[player] = nil
	if not ok then
		warn(`[Monetization] Rewarded ad failed for {player.Name}: {result}`)
		return fail("The ad couldn't play. Try again later.")
	end
	-- The reward arrives as a receipt (ProcessReceipt); this result is display-only.
	return { ok = true, result = result.Name }
end

-- Lifecycle ---------------------------------------------------------------------------

local function onProfileLoaded(player: Player, _profile: Profile)
	policies[player] = { known = false, restricted = true, fetchedAt = 0, fetching = false }
	entitlements[player] = { passes = {}, club = false, loaded = false, clubIntentAt = 0 }
	task.spawn(fetchPolicy, player)
	task.spawn(loadEntitlements, player)
end

-- True once UserOwnsGamePassAsync confirms the pass, retried after each PassVerify delay.
local function confirmPassOwnership(player: Player, passId: number): boolean
	for attempt, delay in Monetization.PassVerify.RetryDelays do
		if delay > 0 then
			task.wait(delay)
		end
		if not player:IsDescendantOf(Players) then
			return false
		end
		local ok, owns = pcall(function(): boolean
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok and owns == true then
			return true
		end
		if not ok then
			warn(`[Monetization] Pass re-check {attempt} failed for {player.Name}: {owns}`)
		end
	end
	return false
end

local function grantPurchasedPass(player: Player, item: ItemDef)
	local ent = entitlements[player]
	if not ent or ent.passes[item.key] then
		return
	end
	ent.passes[item.key] = true
	local profile = DataService.Get(player)
	local skin = item.grants.rodSkin
	if profile and skin and profile.cosmetics.rodSkin == "" then
		profile.cosmetics.rodSkin = skin -- wear a new finish straight away
	end
	GameEvents.Fire(player, "RobuxPurchase", 1, {
		key = item.key,
		kind = item.kind,
		category = item.category,
		robux = priceOf(item),
	})
	Net.Event("Notify"):FireClient(player, `{item.name} is yours. Thank you!`, "good")
	notifyChanged(player)
end

local function onPassPurchaseFinished(player: Player, passId: any, purchased: any)
	if purchased ~= true or type(passId) ~= "number" then
		return
	end
	local ent = entitlements[player]
	local item = Monetization.GetPass(passId)
	if not ent or not item or ent.passes[item.key] then
		return
	end
	-- Never grant on the event alone (it can be faked): re-check ownership first.
	local verifying = passVerifying[player]
	if not verifying then
		verifying = {}
		passVerifying[player] = verifying
	end
	if verifying[item.key] then
		return
	end
	verifying[item.key] = true
	task.spawn(function()
		local owned = confirmPassOwnership(player, passId)
		local current = passVerifying[player]
		if current then
			current[item.key] = nil
		end
		if not player:IsDescendantOf(Players) then
			return
		end
		if owned then
			grantPurchasedPass(player, item)
			return
		end
		warn(`[Monetization] {player.Name}: purchase-finished for {item.key}, but ownership was not confirmed`)
		Net.Event("Notify")
			:FireClient(
				player,
				`We couldn't confirm your {item.name} purchase yet. Rejoin and it will be applied.`,
				"info"
			)
	end)
end

-- Studio QA hooks (DevService only; DevCommand does not exist on live servers) ----------

function MonetizationService.DevSetPolicy(player: Player, restricted: boolean)
	local state = policies[player]
	if state then
		state.known = true
		state.restricted = restricted
	end
end

function MonetizationService.DevSetEntitlement(player: Player, key: string, owned: boolean): boolean
	local ent = entitlements[player]
	local item = Monetization.Get(key)
	if not ent or not item then
		return false
	end
	if item.kind == "GamePass" then
		if owned then
			ent.passes[key] = true
		else
			ent.passes[key] = nil
		end
	elseif item.kind == "Subscription" then
		ent.club = owned
		if owned then
			grantClubBait(player)
		end
	else
		return false
	end
	ent.loaded = true
	notifyChanged(player)
	return true
end

-- Runs the real receipt path for `key` with a made-up receipt (product ids are 0 in
-- source, so the item is looked up by key and its id stands in). Returns the decision.
function MonetizationService.DevReceipt(player: Player, key: string, purchaseId: string, viaAd: boolean): string
	local item = Monetization.Get(key)
	if not item or item.kind ~= "Product" then
		return "UnknownProduct"
	end
	local saved = item.id
	if item.id == 0 then
		item.id = -1 -- a stand-in id that no real product can have
	end
	local decision = safeProcessReceipt({
		PlayerId = player.UserId,
		ProductId = item.id,
		PurchaseId = purchaseId,
		CurrencySpent = item.fallbackRobux,
		ProductPurchaseChannel = if viaAd
			then Enum.ProductPurchaseChannel.AdReward
			else Enum.ProductPurchaseChannel.InExperience,
	})
	item.id = saved
	return decision.Name
end

function MonetizationService.Init()
	DataService.OnProfileLoaded(onProfileLoaded)

	-- Remember the last offline payout so a rewarded ad can pay it once more.
	GameEvents.On(function(player: Player, name: string, _amount: number, context: GameEvents.Context)
		if name ~= "OfflineEarnings" then
			return
		end
		local profile = DataService.Get(player)
		local gold = context.gold
		if profile and type(gold) == "number" and gold > 0 then
			profile.lastOffline = { gold = math.floor(gold), at = os.time(), doubled = false }
			DataService.MarkDirty(player)
		end
	end)

	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		local ent = entitlements[player]
		if not profile or not ent then
			return
		end
		local ownedSkins: { [string]: boolean } = {}
		for skinId in Monetization.RodSkins do
			if isSkinEntitled(player, skinId) then
				ownedSkins[skinId] = true
			end
		end
		local ownedKeys: { [string]: boolean } = {}
		for key in ent.passes do
			ownedKeys[key] = true
		end
		if ent.club then
			ownedKeys.AnglersClub = true
		end
		local gold, endsIn = offlineOffer(profile)
		local worn = player:GetAttribute("RodSkin")
		local view: Types.StoreView = {
			rodSkin = if type(worn) == "string" then worn else "",
			ownedSkins = ownedSkins,
			ownedKeys = ownedKeys,
			club = ent.club,
			offlineDoubleGold = gold,
			offlineDoubleEndsIn = endsIn,
		}
		snapshot.store = view
	end)

	Net.Handle("GetStore", handleGetStore)
	Net.Handle("PurchaseIntent", handlePurchaseIntent)
	Net.Handle("EquipRodSkin", handleEquipRodSkin)
	Net.Handle("WatchOfflineAd", handleWatchOfflineAd)
end

function MonetizationService.Start()
	-- The only ProcessReceipt in the game: every developer product goes through here.
	MarketplaceService.ProcessReceipt = safeProcessReceipt :: any

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPurchaseFinished)
	Players.UserSubscriptionStatusChanged:Connect(function(player: Player, subscriptionId: string)
		if Monetization.GetSubscription(subscriptionId) then
			task.spawn(refreshClub, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		policies[player] = nil
		entitlements[player] = nil
		adInFlight[player] = nil
		pendingReceiptEvents[player] = nil
		passVerifying[player] = nil
	end)

	-- Price cache: fetched concurrently (the engine batches GetProductInfoAsync).
	task.spawn(function()
		while true do
			for _, item in Monetization.Items do
				task.spawn(refreshPrice, item)
			end
			task.wait(Monetization.PriceCacheSeconds)
		end
	end)

	-- Club daily bait for members who play across a UTC midnight.
	task.spawn(function()
		while true do
			task.wait(Monetization.Club.CheckSeconds)
			for player, ent in entitlements do
				if ent.club then
					grantClubBait(player)
				end
			end
		end
	end)
end

return MonetizationService
