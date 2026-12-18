--!strict
-- Robux catalog (improvement plan 3.3, "monetization, policy first").
--
-- Every developer product, pass and subscription the game knows about lives here,
-- with what it grants. MonetizationService is the only code that grants them, and
-- only from a receipt (products), an ownership check (passes) or a subscription
-- status check (the Club). The client only ever sends a purchase *intent*.
--
-- Ids: 0 (or "" for the subscription) = not created in Creator Hub yet. Such items
-- never prompt a purchase; the Store shows them as "Coming soon" in Studio only and
-- hides them on live servers. Prices: `fallbackRobux` is display-only until the price
-- fetch lands (server: GetProductInfoAsync, cached; client: its own personalized
-- fetch, so Price Optimization tests show the right price).
--
-- Policy rules this catalog is held to (tools/sim/economy.luau checks them):
--   * Nothing sold for Robux grants Gold, Luck, rarity odds, mutation odds, travel or
--     backpack space. Any Robux-bought Gold or luck would bring the Gold-priced rod
--     gacha and the Bait Crate under the paid-random-items policy (plan 3.3).
--   * Random items (`isRandom`) are only offered when `SellRandomItems` is true, and
--     then only to players whose PolicyService says paid random items are allowed.
--     They ship disabled: the shrine pulls grant rods, and rods carry Luck, so turning
--     them on is a policy decision (odds, live odds and the region gate are built).
--   * The rewarded-ad reward (`adOnly`) is never listed or prompted for Robux.

local Types = require(script.Parent.Parent.Types)

type Rarity = Types.Rarity

export type ItemKind = "Product" | "GamePass" | "Subscription"
export type Category = "Pond" | "Cosmetic" | "Club" | "Shrine" | "Ad"

-- Only the fields an item uses are set.
export type Grant = {
	rodPulls: number?, -- Rod Gacha Shrine pulls (random; see Rods.GetPullOdds)
	guaranteeEpic: boolean?, -- the first pull of the batch is Epic or better
	pondSlots: number?, -- permanent pond slots on top of the Gold ladder
	goldAura: boolean?, -- cosmetic aura on the owner's pond (PondVisualController)
	rodSkin: string?, -- cosmetic rod finish (Monetization.RodSkins key)
	clubPerks: boolean?, -- Angler's Club perks (Monetization.Club)
	offlineDouble: boolean?, -- rewarded ad: pays the last offline payout once more
}

export type ItemDef = {
	key: string,
	kind: ItemKind,
	category: Category,
	id: number, -- developer product / pass id; 0 = not created yet
	subscriptionId: string, -- "EXP-..." for the subscription; "" = not created yet
	name: string,
	description: string,
	fallbackRobux: number, -- display price until a fetched price arrives
	isRandom: boolean,
	adOnly: boolean, -- granted by a rewarded video ad only; never listed or prompted
	grants: Grant,
	order: number, -- Store sort order
}

export type RodSkinDef = {
	id: string,
	name: string,
	color: Color3, -- tints every non-Neon rod part
	material: Enum.Material,
	accent: Color3, -- Neon parts and the cast trail
	clubOnly: boolean, -- worn only while the Angler's Club is active
	description: string,
}

local Monetization = {}

-- Paid random items ship off. Turning this on offers the shrine pulls below for
-- Robux; they then need their Creator Hub products, the questionnaire update and a
-- Player Emulator test (see CLAUDE.md "Not built yet").
Monetization.SellRandomItems = false

-- PolicyService:GetPolicyInfoForPlayerAsync is a web call: retried, cached per
-- player, and until it answers the player counts as restricted (fail closed).
Monetization.Policy = {
	Attempts = 3,
	RetryBaseSeconds = 1, -- 1 s, 2 s, 4 s between attempts
	RefreshFailedAfter = 60, -- seconds before a failed lookup is tried again
}

-- Game passes bought in this server: PromptGamePassPurchaseFinished's `wasPurchased` is not
-- trusted on its own (a DevForum report says exploit clients can fire it; audit P0-2 /
-- SEC-7). Ownership is re-checked with UserOwnsGamePassAsync before anything is granted,
-- retried after each of these delays (seconds) because its cache can lag a fresh purchase.
-- Not confirmed after the last try: nothing is granted this session, the player is told to
-- rejoin, and the join-time ownership check grants it then.
Monetization.PassVerify = {
	RetryDelays = { 0, 1, 3, 6 },
}

-- Server-side price cache (GetProductInfoAsync). Refreshed so a price change or a
-- Price Optimization test reaches new Store opens without a server restart.
Monetization.PriceCacheSeconds = 600

-- Minimum seconds between requests, per player (RateLimiter).
Monetization.RateLimits = {
	GetStore = 0.5,
	PurchaseIntent = 1,
	EquipRodSkin = 0.3,
	WatchOfflineAd = 2,
}

-- A Club status change counts as a purchase made here (RobuxPurchase event) only if
-- the player asked to join through the Store within this many seconds.
Monetization.ClubIntentWindowSeconds = 600

Monetization.Items = {
	-- Pond (deterministic) ---------------------------------------------------------
	{
		key = "PondExpansionI",
		kind = "GamePass",
		category = "Pond",
		id = 2118163425,
		subscriptionId = "",
		name = "Pond Expansion I",
		description = "+2 permanent pond slots, on top of every slot you buy with Gold. They stay through a Tide Reset.",
		fallbackRobux = 99,
		isRandom = false,
		adOnly = false,
		grants = { pondSlots = 2 },
		order = 10,
	},
	{
		key = "MasterAquarium",
		kind = "GamePass",
		category = "Pond",
		id = 2118247434,
		subscriptionId = "",
		name = "Master Aquarium",
		description = "+2 permanent pond slots and a Gold Aura shimmering around your pond for everyone to see. The slots stay through a Tide Reset.",
		fallbackRobux = 199,
		isRandom = false,
		adOnly = false,
		grants = { pondSlots = 2, goldAura = true },
		order = 20,
	},
	-- Cosmetic rod finishes (deterministic, no stats) --------------------------------
	{
		key = "SkinTidalGlass",
		kind = "GamePass",
		category = "Cosmetic",
		id = 2116435439,
		subscriptionId = "",
		name = "Tidal Glass Rod Finish",
		description = "A sea-glass rod of its own with a breaking-wave tip: droplets, a tide ribbon on every cast and bubbles rising around you. Worn on any rod you equip (a gem keeps its tier). Cosmetic only: no stat changes.",
		fallbackRobux = 99,
		isRandom = false,
		adOnly = false,
		grants = { rodSkin = "TidalGlass" },
		order = 30,
	},
	{
		key = "SkinEmberForge",
		kind = "GamePass",
		category = "Cosmetic",
		id = 2117941487,
		subscriptionId = "",
		name = "Ember Forge Rod Finish",
		description = "A smith's rod with an anvil guard and a white-hot hook: embers rise around you in a warm forge glow, and every catch throws a shower of sparks. Worn on any rod you equip. Cosmetic only: no stat changes.",
		fallbackRobux = 149,
		isRandom = false,
		adOnly = false,
		grants = { rodSkin = "EmberForge" },
		order = 40,
	},
	{
		key = "SkinRoyalGold",
		kind = "GamePass",
		category = "Cosmetic",
		id = 2117521370,
		subscriptionId = "",
		name = "Royal Gold Rod Finish",
		description = "A golden sceptre rod with a crown pommel: gold dust at your feet, sparkles around you, a gem crown over your head and a gold burst on every catch. Worn on any rod you equip. Cosmetic only: no stat changes.",
		fallbackRobux = 199,
		isRandom = false,
		adOnly = false,
		grants = { rodSkin = "RoyalGold" },
		order = 50,
	},
	-- Subscription ---------------------------------------------------------------------
	{
		key = "AnglersClub",
		kind = "Subscription",
		category = "Club",
		id = 0,
		subscriptionId = "EXP-2057832500794884605",
		name = "Angler's Club",
		description = "Monthly. A CLUB tag on your pond sign, the members-only Aurora Spire rod (aurora curtains swirl around you), and a free bundle of everyday bait (10 Earthworm + 10 Krill Paste) each day. No Gold, Luck or odds.",
		fallbackRobux = 120,
		isRandom = false,
		adOnly = false,
		grants = { clubPerks = true, rodSkin = "ClubAurora" },
		order = 5,
	},
	-- Shrine pulls (random; off unless SellRandomItems) -------------------------------
	{
		key = "GuaranteedEpicPull",
		kind = "Product",
		category = "Shrine",
		-- Created in Creator Hub as 3742762423. Zeroed (audit P0-4 / SEC-15) so nothing in
		-- the game can prompt or grant it while SellRandomItems is false; restore the id
		-- when turning paid random items on. Deactivate the product in Creator Hub too: an
		-- exploit client can still prompt a live product id directly.
		id = 0,
		subscriptionId = "",
		name = "Shrine Blessing",
		description = "1 Rod Shrine pull, guaranteed Epic or better. See Odds before buying.",
		fallbackRobux = 99,
		isRandom = true,
		adOnly = false,
		grants = { rodPulls = 1, guaranteeEpic = true },
		order = 60,
	},
	{
		key = "LuckyMultiPull",
		kind = "Product",
		category = "Shrine",
		-- Created in Creator Hub as 3742762883; zeroed while SellRandomItems is false (see
		-- GuaranteedEpicPull above).
		id = 0,
		subscriptionId = "",
		name = "Shrine Blessing x10",
		description = "10 Rod Shrine pulls; the first is guaranteed Epic or better. See Odds before buying.",
		fallbackRobux = 449,
		isRandom = true,
		adOnly = false,
		grants = { rodPulls = 10, guaranteeEpic = true },
		order = 70,
	},
	-- Rewarded video ad reward (never sold) ---------------------------------------------
	{
		key = "AdOfflineDouble",
		kind = "Product",
		category = "Ad",
		id = 0,
		subscriptionId = "",
		name = "Offline Bonus",
		description = "Watch an ad to collect your last offline earnings a second time.",
		fallbackRobux = 0,
		isRandom = false,
		adOnly = true,
		grants = { offlineDouble = true },
		order = 0,
	},
} :: { ItemDef }

-- Rod finishes. Applied by every client from the Player attribute `RodSkin`
-- (FishingVisualController); the server sets it only while the player is entitled. The four
-- Robux finishes (RodSkinOrder) each swap in their own signature rod (Assets/RodFinishes,
-- tools/studio/BuildGear) and carry element effects on the rod and the player (Config/FinishFx);
-- `color` / `material` / `accent` tint a rod only when no signature model is present.
Monetization.RodSkins = {
	TidalGlass = {
		id = "TidalGlass",
		name = "Tidal Glass",
		color = Color3.fromRGB(120, 214, 230),
		material = Enum.Material.Glass,
		accent = Color3.fromRGB(170, 245, 255),
		clubOnly = false,
		description = "Sea-glass rod, bubbles and droplets.",
	},
	EmberForge = {
		id = "EmberForge",
		name = "Ember Forge",
		color = Color3.fromRGB(58, 44, 40),
		material = Enum.Material.Slate,
		accent = Color3.fromRGB(255, 120, 48),
		clubOnly = false,
		description = "Smith's rod, embers and forge glow.",
	},
	RoyalGold = {
		id = "RoyalGold",
		name = "Royal Gold",
		color = Color3.fromRGB(232, 184, 72),
		material = Enum.Material.Foil,
		accent = Color3.fromRGB(255, 230, 140),
		clubOnly = false,
		description = "Gold sceptre rod, gold dust and a crown.",
	},
	ClubAurora = {
		id = "ClubAurora",
		name = "Club Aurora",
		color = Color3.fromRGB(92, 70, 168),
		material = Enum.Material.SmoothPlastic,
		accent = Color3.fromRGB(120, 255, 214),
		clubOnly = true,
		description = "Aurora Spire rod and aurora curtains. Angler's Club members only.",
	},
	-- Earned, never sold: unlocked with Tide Pearls in the Tidekeeper's Exchange
	-- (Prestige.Shop PearlescentFinish), worn from the Tide page. No Robux item grants it.
	Pearlescent = {
		id = "Pearlescent",
		name = "Pearlescent",
		color = Color3.fromRGB(236, 232, 226),
		material = Enum.Material.SmoothPlastic,
		accent = Color3.fromRGB(150, 236, 220),
		clubOnly = false,
		description = "Earned with Tide Pearls.",
	},
} :: { [string]: RodSkinDef }

Monetization.RodSkinOrder = { "TidalGlass", "EmberForge", "RoyalGold", "ClubAurora" }

-- Gold Aura (Master Aquarium pass): drawn by every client around the owner's pond
-- water from PondSnapshot.goldAura (PondVisualController). Purely cosmetic.
Monetization.GoldAura = {
	Color = Color3.fromRGB(255, 204, 72),
	RimThickness = 0.35, -- studs
	RimHeight = 0.5, -- studs above the waterline
	RimTransparency = 0.25,
	PulseTransparency = 0.6, -- the rim breathes between the two
	PulseSeconds = 1.6,
	SparkleRate = 6, -- particles per second
	SparkleRateLowVfx = 0, -- "Low VFX" setting: rim only
	SparkleLifetime = NumberRange.new(1.6, 2.6),
	SparkleSpeed = NumberRange.new(1.5, 3),
}

-- Angler's Club perks: status and convenience, never power. The daily bait is the
-- everyday Common bait (luck 1, no rarity or mutation effect, 50 Gold per 10 at the
-- merchant), so it saves a trip, not a roll. Granted once per UTC day while active.
Monetization.Club = {
	DailyBait = { Earthworm = 10, KrillPaste = 10 } :: { [string]: number },
	CheckSeconds = 60, -- how often active members are checked for a new UTC day
	MaxBaitStack = 9999, -- same cap as the Bait Merchant (GachaService)
	Perks = {
		"CLUB tag on your pond sign",
		"Aurora Spire rod finish (aurora curtains around you)",
		"10 Earthworm + 10 Krill Paste every day",
	},
}

-- Rewarded video ad (AdService) that pays the last offline payout once more. Only
-- offered while that payout is fresh and not yet doubled; the reward is granted from
-- the receipt (ProductPurchaseChannel.AdReward), never from the ad result.
Monetization.Ads = {
	OfflineDoubleKey = "AdOfflineDouble",
	WindowSeconds = 30 * 60, -- the offer lasts this long after the offline payout
	PlacementId = 0, -- Creator Hub ad placement id; 0 = default placement
}

-- Lookups -------------------------------------------------------------------------------

local byKey: { [string]: ItemDef } = {}
for _, item in Monetization.Items do
	assert(byKey[item.key] == nil, `duplicate monetization key {item.key}`)
	byKey[item.key] = item
end

function Monetization.Get(key: string): ItemDef?
	return byKey[key]
end

-- True once the item has a real id (or subscription id) from Creator Hub.
function Monetization.IsConfigured(item: ItemDef): boolean
	if item.kind == "Subscription" then
		return item.subscriptionId ~= ""
	end
	return item.id ~= 0
end

function Monetization.GetProduct(productId: number): ItemDef?
	if productId == 0 then
		return nil
	end
	for _, item in Monetization.Items do
		if item.kind == "Product" and item.id == productId then
			return item
		end
	end
	return nil
end

function Monetization.GetPass(passId: number): ItemDef?
	if passId == 0 then
		return nil
	end
	for _, item in Monetization.Items do
		if item.kind == "GamePass" and item.id == passId then
			return item
		end
	end
	return nil
end

function Monetization.GetSubscription(subscriptionId: string): ItemDef?
	if subscriptionId == "" then
		return nil
	end
	for _, item in Monetization.Items do
		if item.kind == "Subscription" and item.subscriptionId == subscriptionId then
			return item
		end
	end
	return nil
end

function Monetization.GetRodSkin(skinId: string): RodSkinDef?
	return Monetization.RodSkins[skinId]
end

-- Policy audit (used by tools/sim/economy.luau). Returns a reason when the item
-- grants something Robux must never buy; nil when it is clean.
local ALLOWED_GRANTS: { [string]: boolean } = {
	rodPulls = true,
	guaranteeEpic = true,
	pondSlots = true,
	goldAura = true,
	rodSkin = true,
	clubPerks = true,
	offlineDouble = true,
}

-- A call, not a comparison, so the analyzer doesn't narrow item.kind between checks.
local function kindIs(item: ItemDef, kind: string): boolean
	return (item :: any).kind == kind
end

function Monetization.AuditItem(item: ItemDef): string?
	local grants: { [string]: any } = item.grants :: any
	for grantKey in grants do
		if not ALLOWED_GRANTS[grantKey] then
			return `grants unknown "{grantKey}"`
		end
	end
	if (item.grants.rodPulls or item.grants.guaranteeEpic) and not item.isRandom then
		return "shrine pulls must be flagged isRandom"
	end
	if item.isRandom and item.adOnly then
		return "an ad reward may not be random"
	end
	if item.grants.offlineDouble and not item.adOnly then
		return "offlineDouble pays Gold, so it may only be an ad reward"
	end
	if item.subscriptionId ~= "" and not kindIs(item, "Subscription") then
		return "only the subscription uses subscriptionId"
	end
	if item.adOnly and not kindIs(item, "Product") then
		return "ad rewards must be developer products"
	end
	if item.grants.rodSkin and not Monetization.RodSkins[item.grants.rodSkin] then
		return `unknown rod skin "{item.grants.rodSkin}"`
	end
	return nil
end

return Monetization
