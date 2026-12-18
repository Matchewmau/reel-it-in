--!strict
-- Robux Store page (improvement plan 3.3), rendered as ManagementPanel rows inside the
-- HUD panel. Kept apart from every Gold item and labelled "Robux" on every price.
--
-- What is listed comes from the server (GetStore): items without a Creator Hub id
-- appear as "Coming soon" in Studio only, random items only where policy allows.
-- Ownership comes from the live snapshot (snapshot.store). Prices: the client's own
-- GetProductInfoAsync / GetSubscriptionProductInfoAsync (personalized, so Price
-- Optimization works), then the server's cached price, then the config fallback.
-- Buying: PurchaseIntent (server validates) -> Roblox's purchase prompt. Grants only
-- ever happen on the server, from the receipt or the ownership check.
--
-- Colour (UI/Tokens.luau): every Robux purchase button uses the Robux role (inverted white
-- face, Robux-green text) and nothing else does; Sun (Gold) never touches a Robux item.
-- Owned states are pills, never buttons. Secondary actions (Odds, Remove finish, Go to the
-- Rod Shrine) are Lagoon; Wear (equip) is Kelp.

local AdService = game:GetService("AdService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Monetization = require(Shared.Config.Monetization)

local Kit = require(script.Parent.Kit)
local Tokens = require(script.Parent.Tokens)
local ManagementPanel = require(script.Parent.ManagementPanel)
local OddsModal = require(script.Parent.OddsModal)

type Snapshot = Types.Snapshot
type Row = ManagementPanel.Row
type Action = ManagementPanel.Action

export type Handlers = {
	toast: (text: string, kind: string?) -> (),
	refresh: () -> (), -- re-render the panel if the Store is open
	openTab: (tabName: string) -> (),
	openOdds: (build: () -> OddsModal.OddsSheet) -> (),
}

type StoreItem = {
	key: string,
	kind: string,
	category: string,
	name: string,
	description: string,
	id: number,
	subscriptionId: string,
	robux: number,
	priceKnown: boolean,
	comingSoon: boolean,
	isRandom: boolean,
	rodSkin: string?,
	order: number,
}

local C = Kit.Color
local player = Players.LocalPlayer

local StorePage = {}

local PRICE_REFRESH_SECONDS = 600
local ROBUX_INK = C.RobuxText -- card ink for paid items (was 0,176,111); never Sun

local handlers: Handlers? = nil
local items: { StoreItem } = {}
local loaded = false
local fetching = false
local paidRandomRestricted = false
local randomOffered = false
local clubPerks: { string } = {}
-- forSale: Roblox says the item is on sale. Only the client can read a subscription's
-- status (GetSubscriptionProductInfoAsync is client-only), so an inactive Club is
-- caught here; the server already hides off-sale passes and products.
local clientPrices: { [string]: { robux: number?, display: string?, period: string?, forSale: boolean } } = {}
local pricesFetchedAt = -math.huge
local adAvailable = false
local adChecking = false
local watchingAd = false
local snapshotAt = os.clock()

local function toast(text: string, kind: string?)
	if handlers then
		handlers.toast(text, kind)
	end
end

local function refresh()
	if handlers then
		handlers.refresh()
	end
end

function StorePage.SetHandlers(newHandlers: Handlers)
	handlers = newHandlers
end

local function fetchClientPrices()
	if os.clock() - pricesFetchedAt < PRICE_REFRESH_SECONDS then
		return
	end
	pricesFetchedAt = os.clock()
	for _, item in items do
		if item.comingSoon then
			continue
		end
		task.spawn(function()
			if item.kind == "Subscription" then
				local ok, info = pcall(function(): { [string]: any }
					return MarketplaceService:GetSubscriptionProductInfoAsync(item.subscriptionId)
				end)
				if ok and type(info) == "table" then
					clientPrices[item.key] = {
						robux = if type(info.PriceInRobux) == "number" then info.PriceInRobux else nil,
						display = if type(info.DisplayPrice) == "string" then info.DisplayPrice else nil,
						period = if type(info.DisplaySubscriptionPeriod) == "string"
							then info.DisplaySubscriptionPeriod
							else nil,
						forSale = info.IsForSale ~= false,
					}
					refresh()
				end
			else
				local infoType = if item.kind == "GamePass" then Enum.InfoType.GamePass else Enum.InfoType.Product
				local ok, info = pcall(function(): { [string]: any }
					return MarketplaceService:GetProductInfoAsync(item.id, infoType)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					clientPrices[item.key] = { robux = info.PriceInRobux, forSale = info.IsForSale ~= false }
					refresh()
				end
			end
		end)
	end
end

-- Rewarded video availability (client-only API). Eligibility (13+, device, region,
-- creator setup) is decided by Roblox; the button only shows when an ad is ready.
local function checkAd(snapshot: Snapshot?)
	local view = if snapshot then snapshot.store else nil
	if adChecking or not view or view.offlineDoubleGold <= 0 then
		return
	end
	adChecking = true
	task.spawn(function()
		local ok, result = pcall(function(): { [string]: any }
			return AdService:GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
		end)
		adChecking = false
		local available = ok
			and type(result) == "table"
			and result.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
		if available ~= adAvailable then
			adAvailable = available
			refresh()
		end
	end)
end

-- Called when the Store tab opens (and after purchases).
function StorePage.Fetch(snapshot: Snapshot?)
	checkAd(snapshot)
	if fetching then
		return
	end
	fetching = true
	task.spawn(function()
		local response = Net.Invoke("GetStore")
		fetching = false
		if not response.ok then
			if not loaded then
				toast(tostring(response.error or "The store couldn't load."), "bad")
			end
			return
		end
		local list: { StoreItem } = {}
		if type(response.items) == "table" then
			for _, raw in response.items do
				if type(raw) == "table" and type(raw.key) == "string" then
					table.insert(list, raw :: any)
				end
			end
		end
		items = list
		paidRandomRestricted = response.paidRandomRestricted == true
		randomOffered = response.randomOffered == true
		clubPerks = if type(response.clubPerks) == "table" then response.clubPerks else {}
		loaded = true
		fetchClientPrices()
		refresh()
	end)
end

function StorePage.OnSnapshot(_snapshot: Snapshot)
	snapshotAt = os.clock()
end

local function priceOf(item: StoreItem): number
	local client = clientPrices[item.key]
	if client and client.robux then
		return client.robux
	end
	return item.robux
end

local function priceText(item: StoreItem): string
	local client = clientPrices[item.key]
	if item.kind == "Subscription" then
		-- DisplaySubscriptionPeriod already carries its slash ("/month"); strip it so the label
		-- reads "50 Robux / month" rather than "50 Robux / /month".
		local period = if client and client.period
			then (string.gsub(string.lower(client.period), "^%s*/%s*", ""))
			else "month"
		if period == "" then
			period = "month"
		end
		if client and client.robux then
			return `{Format.Number(client.robux)} Robux / {period}`
		elseif client and client.display then
			return `{client.display} / {period}`
		end
		return `{Format.Number(item.robux)} Robux / month`
	end
	return `{Format.Number(priceOf(item))} Robux`
end

local function buyKey(key: string)
	task.spawn(function()
		local response = Net.Invoke("PurchaseIntent", key)
		if not response.ok then
			toast(tostring(response.error or "That can't be bought right now."), "bad")
			return
		end
		local ok, err = pcall(function()
			if response.kind == "Product" and type(response.id) == "number" then
				MarketplaceService:PromptProductPurchase(player, response.id)
			elseif response.kind == "GamePass" and type(response.id) == "number" then
				MarketplaceService:PromptGamePassPurchase(player, response.id)
			elseif response.kind == "Subscription" and type(response.subscriptionId) == "string" then
				MarketplaceService:PromptSubscriptionPurchase(player, response.subscriptionId)
			end
		end)
		if not ok then
			warn(`[Store] purchase prompt failed: {err}`)
			toast("The purchase window couldn't open. Try again.", "bad")
		end
	end)
end

local function buy(item: StoreItem)
	buyKey(item.key)
end

-- Buys a catalog item by its Monetization key from outside the Store page (the Pond Full
-- pop-up offers the pond passes). Same path: PurchaseIntent, then Roblox's own prompt.
function StorePage.Buy(key: string)
	buyKey(key)
end

-- The Robux price the player's own region sees, once the Store has loaded; nil before.
function StorePage.PriceFor(key: string): number?
	local client = clientPrices[key]
	if client and client.robux then
		return client.robux
	end
	for _, item in items do
		if item.key == key and item.priceKnown then
			return item.robux
		end
	end
	return nil
end

local function equipSkin(skinId: string)
	task.spawn(function()
		local response = Net.Invoke("EquipRodSkin", skinId)
		if not response.ok then
			toast(tostring(response.error or "That didn't work."), "bad")
		elseif skinId == "" then
			toast("Rod finish removed.", "info")
		else
			local skin = Monetization.GetRodSkin(skinId)
			toast(`Wearing {if skin then skin.name else skinId}.`, "good")
		end
	end)
end

-- An action painted in a Kit role. `color` carries the role's face colour (what the panel
-- paints today); `role` rides along so the panel can paint the full role (Kit.SetRole:
-- lip, text colour, the Robux white face) once ManagementPanel.Action accepts it.
local function roleAction(role: Tokens.Role, action: Action): Action
	action.color = Tokens.Role(role).face;
	(action :: any).role = role
	return action
end

local function noop() end

local function buyButton(item: StoreItem): Action
	if item.comingSoon then
		return roleAction("Disabled", { text = "Coming soon", disabled = true, onClick = noop })
	end
	local client = clientPrices[item.key]
	if client and not client.forSale then
		return roleAction("Disabled", { text = "Not on sale", disabled = true, onClick = noop })
	end
	return roleAction("Robux", {
		text = priceText(item),
		onClick = function()
			buy(item)
		end,
	})
end

local function itemRow(item: StoreItem, view: Types.StoreView?, pity: number): Row
	local owned = view ~= nil and view.ownedKeys[item.key] == true
	local buttons: { Action } = {}
	local pills: { ManagementPanel.Pill } = {}
	local subtitle = item.description
	-- Long item text (up to 400 characters for the Club) lives behind WHAT YOU GET; the card
	-- keeps a one-line summary plus anything that must stay in view (renewal, random-item odds).
	local details: ManagementPanel.RowDetails? = nil
	local quality = if item.kind == "Subscription"
		then "Robux · monthly"
		elseif item.kind == "GamePass" then "Robux · one-time"
		else "Robux"

	if item.comingSoon then
		table.insert(pills, { text = "COMING SOON (STUDIO ONLY)", color = C.Disabled })
	end

	if item.kind == "Subscription" then
		local whatYouGet = { item.description }
		for _, perk in clubPerks do
			table.insert(whatYouGet, perk)
		end
		details = {
			label = "WHAT YOU GET",
			title = item.name,
			sections = {
				{ lines = whatYouGet },
				{ heading = "Billing", lines = { "Renews monthly until you cancel in your Roblox subscriptions." } },
			},
		}
		subtitle =
			"Club tag, the Aurora Spire rod and daily bait. No Gold, Luck or odds.\nRenews monthly until you cancel."
		if owned then
			table.insert(pills, { text = "MEMBER", color = C.Kelp })
		else
			table.insert(buttons, buyButton(item))
		end
	elseif item.kind == "GamePass" then
		if owned then
			table.insert(pills, { text = "OWNED", color = C.Kelp })
		else
			table.insert(buttons, buyButton(item))
		end
	else
		table.insert(buttons, buyButton(item))
	end

	-- Rod finishes: wear / remove once owned (passes and the Club's own finish).
	local skinId = item.rodSkin
	local finishDef = if skinId and item.kind ~= "Subscription" then Monetization.GetRodSkin(skinId) else nil
	if finishDef then
		details = { label = "WHAT YOU GET", title = item.name, sections = { { lines = { item.description } } } }
		subtitle = `{finishDef.description} Cosmetic only: no stat changes.`
	end
	if skinId and view and view.ownedSkins[skinId] then
		local skin = Monetization.GetRodSkin(skinId)
		if view.rodSkin == skinId then
			table.insert(
				buttons,
				roleAction("Lagoon", {
					text = "Remove finish",
					onClick = function()
						equipSkin("")
					end,
				})
			)
		else
			table.insert(
				buttons,
				roleAction("Kelp", {
					text = `Wear {if skin then skin.name else "finish"}`,
					onClick = function()
						equipSkin(skinId)
					end,
				})
			)
		end
	end

	if item.isRandom then
		local pulls = 1
		local def = Monetization.Get(item.key)
		if def and def.grants.rodPulls then
			pulls = def.grants.rodPulls
		end
		table.insert(
			buttons,
			1,
			roleAction("Lagoon", {
				text = "Odds",
				onClick = function()
					if handlers then
						handlers.openOdds(function()
							return OddsModal.BlessingSheet(item.name, pulls, pity)
						end)
					end
				end,
			})
		)
		subtitle ..= "\nRandom item: tap Odds for every outcome and its chance before buying."
	end

	return {
		title = item.name,
		subtitle = subtitle,
		quality = quality,
		-- The Club used to wear Gold here; a paid item never does (Sun is earned Gold only).
		color = ROBUX_INK,
		pills = if #pills > 0 then pills else nil,
		buttons = buttons,
		details = details,
		-- Rod finishes show their own signature rod (each finish is a different rod, not a tint).
		preview = if item.rodSkin then { kind = "RodFinish", id = item.rodSkin } else nil,
		spinPreview = if item.rodSkin then true else nil,
	}
end

local CATEGORY_TITLES: { [string]: string } = {
	Club = "Membership",
	Pond = "Pond passes",
	Cosmetic = "Rod finishes (cosmetic only)",
	Shrine = "Shrine Blessings (random)",
}
local CATEGORY_ORDER = { "Club", "Pond", "Cosmetic", "Shrine" }

function StorePage.Rows(snapshot: Snapshot): ({ Row }, string)
	local view = snapshot.store
	local rows: { Row } = {}

	-- Rewarded ad: optional, shown only while an undoubled offline payout is fresh and
	-- Roblox says an ad is ready for this player (13+, eligible device and region).
	if view and view.offlineDoubleGold > 0 then
		local endsIn = view.offlineDoubleEndsIn - (os.clock() - snapshotAt)
		if adAvailable and endsIn > 0 then
			local gold = view.offlineDoubleGold
			table.insert(rows, {
				title = "Offline Bonus • optional",
				quality = "Free · video ad",
				-- Free and pays Gold, so Sun is right here: nothing is bought with Robux.
				color = C.Sun,
				subtitle = `Watch a short video ad to collect your last offline earnings again: +{Format.Number(gold)} Gold. Free; skip it any time. Offer ends in {Format.Duration(
					endsIn
				)}.`,
				buttons = {
					roleAction(if watchingAd then "Disabled" else "Sun", {
						text = `Watch Ad: +{Format.Number(gold)} Gold`,
						disabled = watchingAd,
						onClick = function()
							if watchingAd then
								return
							end
							watchingAd = true
							refresh()
							task.spawn(function()
								local response = Net.Invoke("WatchOfflineAd")
								watchingAd = false
								adAvailable = false
								if not response.ok then
									toast(tostring(response.error or "The ad couldn't play."), "bad")
								elseif response.result ~= "ShowCompleted" then
									toast("The ad didn't finish, so no bonus this time.", "info")
								end
								refresh()
							end)
						end,
					}),
				},
			})
		end
	end

	if not loaded then
		table.insert(rows, {
			title = "Loading the store...",
			color = C.Shoal,
			subtitle = "Fetching items and prices.",
		})
		return rows, "Robux items are cosmetic or convenience only."
	end

	local byCategory: { [string]: { StoreItem } } = {}
	for _, item in items do
		local list = byCategory[item.category]
		if not list then
			list = {}
			byCategory[item.category] = list
		end
		table.insert(list, item)
	end

	for _, category in CATEGORY_ORDER do
		local list = byCategory[category]
		if list and #list > 0 then
			table.sort(list, function(a: StoreItem, b: StoreItem): boolean
				return a.order < b.order
			end)
			table.insert(rows, {
				title = CATEGORY_TITLES[category] or category,
				color = C.Brass,
			})
			for _, item in list do
				-- Robux shrine pulls keep their own pity counter (audit P0-4), never the Gold pulls' `rod`.
				table.insert(rows, itemRow(item, view, snapshot.pity.robuxRod or 0))
			end
		end
	end

	-- Paid random items restricted here: say so and point to the earnable Gold path.
	if randomOffered and paidRandomRestricted then
		table.insert(rows, {
			title = "Shrine Blessings unavailable",
			color = C.Shoal,
			subtitle = "Shrine Blessings aren't offered in your region. Rod Shrine pulls with Gold work as usual.",
			buttons = {
				-- Navigation (Lagoon), not a Gold spend, so no Sun on a Robux page.
				roleAction("Lagoon", {
					text = "Go to the Rod Shrine",
					onClick = function()
						if handlers then
							handlers.openTab("Shop")
						end
					end,
				}),
			},
		})
	end

	if #items == 0 then
		table.insert(rows, {
			title = "Nothing for sale yet",
			color = C.Shoal,
			subtitle = "Check back after the next update.",
		})
	end

	return rows, "Robux never buys Gold, Luck or better odds. Everything here is cosmetic or convenience."
end

return StorePage
