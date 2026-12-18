--!strict
-- Rod Gacha Shrine, Bait Merchant and Bait Crates.
--
-- All pulls roll on the server. Odds are published in the shared config so the
-- shop UI can disclose them, and rod pulls carry pity. Gold pulls (free pulls included) have three
-- counters (owner decision 2026-12-19, Rods.PityTiers): Epic+ by pull 50 (`pity.rod`), Legendary+
-- by pull 100 (`pity.rodLegendary`) and the Mythic rod by pull 200 (`pity.rodMythic`). Robux shrine
-- pulls keep one Epic+ counter of their own (`pity.robuxRod`), so paying Robux never spends or
-- builds the Gold pity (audit P0-4).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)
local Prestige = require(Shared.Config.Prestige)

local DataService = require(script.Parent.DataService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

export type PullResult = {
	rodId: string,
	isNew: boolean,
	starsGained: number,
	stars: number,
	refundGold: number,
}

local MAX_BAIT_STACK = 9999
local MERCHANT_ROTATION_SECONDS = Baits.Merchant.RotationSeconds
local MERCHANT_DISCOUNT = Baits.Merchant.Discount

local GachaService = {}

local rng = Random.new()

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Rods ------------------------------------------------------------------------------

local function grantRodPulls(
	player: Player,
	profile: Profile,
	count: number,
	guaranteeEpic: boolean,
	paidWithRobux: boolean,
	minRarity: Types.Rarity?
): { PullResult }
	local results: { PullResult } = {}
	for index = 1, count do
		-- A guarantee (and the welcome pull's floor) applies to the first pull of the batch only.
		local current: Rods.RodPity = if paidWithRobux
			then { epic = profile.pity.robuxRod }
			else Rods.PityFromSave(profile.pity)
		local rodId, pity =
			Rods.RollPull(rng, current, guaranteeEpic and index == 1, if index == 1 then minRarity else nil)
		if paidWithRobux then
			profile.pity.robuxRod = pity.epic
		else
			Rods.WritePity(profile.pity, pity)
		end

		local def = Rods.Get(rodId)
		assert(def, "RollPull returned an unknown rod id")
		local state = profile.rods[rodId]
		local result: PullResult = { rodId = rodId, isNew = false, starsGained = 0, stars = 1, refundGold = 0 }
		if not state then
			profile.rods[rodId] = { stars = 1, shards = 0 }
			result.isNew = true
		else
			local duplicate = Rods.ApplyDuplicate(state, def)
			result.starsGained = duplicate.starsGained
			-- Robux never turns into Gold: a duplicate past max stars from a Robux pull pays nothing.
			result.refundGold = if paidWithRobux then 0 else duplicate.refundGold
			result.stars = state.stars
			if result.refundGold > 0 then
				DataService.AddGold(player, result.refundGold)
				GameEvents.Fire(player, "RodRefund", 1, { rodId = rodId, gold = result.refundGold })
			end
		end
		table.insert(results, result)

		if result.isNew and Rarities.Info[def.rarity].announce then
			Net.Event("Announce")
				:FireAllClients(`{player.DisplayName} pulled the {def.name}!`, def.rarity, player.UserId)
		end
	end
	DataService.MarkDirty(player)
	return results
end

-- Server-side free rod pull (Day 7 Daily Login Streak, Index completion). Free pulls
-- don't advance `rodPullsBought`, so each one is worth the player's current pull price.
function GachaService.GrantFreeRodPull(player: Player): { PullResult }?
	local profile = DataService.Get(player)
	if not profile then
		return nil
	end
	local results = grantRodPulls(player, profile, 1, false, false)
	GameEvents.Fire(player, "RodPull", 1, { cost = 0, free = true })
	return results
end

local function handleRodPull(player: Player, count: any): { [string]: any }
	if not RateLimiter.Check(player, "RodPull", 0.4) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(count) ~= "number" then
		return fail("Invalid request.")
	end
	-- One flat price (Rods.Gacha); a player's very first Gold pull is the free welcome pull.
	local cost = Rods.GetPullBatchCost(profile.rodPullsBought, count)
	if not cost then
		return fail("Invalid request.")
	end
	local welcome = Rods.IsWelcomePull(profile.rodPullsBought, count)
	if cost > 0 and not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end
	-- Count the pulls before granting, so the welcome pull can never be taken twice.
	profile.rodPullsBought += count

	local results =
		grantRodPulls(player, profile, count, false, false, if welcome then Rods.WelcomeMinRarity() else nil)
	GameEvents.Fire(player, "RodPull", count, { cost = cost, free = welcome })
	return {
		ok = true,
		results = results,
		pity = profile.pity.rod,
		pityLegendary = profile.pity.rodLegendary,
		pityMythic = profile.pity.rodMythic,
		cost = cost,
		welcome = welcome,
		nextPullCost = Rods.GetPullCost(profile.rodPullsBought),
		nextMultiCost = Rods.GetMultiCost(profile.rodPullsBought),
	}
end

local function fuseCostFor(rodDef: Rods.RodDef, stars: number): number
	return Rods.FuseCost(rodDef, stars)
end

-- Deterministic rod shard progression: lets a player fuse +1 shard onto an
-- owned rod (or inspect cost/progress when inspectOnly == true), capped at ★5.
local function handleFuseRod(player: Player, rodId: any, inspectOnly: any): { [string]: any }
	if not RateLimiter.Check(player, "FuseRod", 0.25) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(rodId) ~= "string" then
		return fail("Invalid request.")
	end
	local rodDef = Rods.Get(rodId)
	local rodState = profile.rods[rodId]
	if not rodDef or not rodState then
		return fail("You don't own that rod.")
	end

	local maxed = rodState.stars >= Rods.Stars.Max
	local needed = if maxed then 0 else (Rods.Stars.ShardsToNext[rodState.stars] or 0)
	local cost = if maxed then 0 else fuseCostFor(rodDef, rodState.stars)

	if inspectOnly == true then
		return {
			ok = true,
			rodId = rodId,
			stars = rodState.stars,
			shards = rodState.shards,
			shardsNeeded = needed,
			cost = cost,
			maxed = maxed,
		}
	end

	if maxed then
		return fail("This rod is already at max stars!")
	end
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold to fuse a shard.`)
	end

	local applied = Rods.ApplyDuplicate(rodState, rodDef)
	local nowMaxed = rodState.stars >= Rods.Stars.Max
	local nextNeeded = if nowMaxed then 0 else (Rods.Stars.ShardsToNext[rodState.stars] or 0)
	local nextCost = if nowMaxed then 0 else fuseCostFor(rodDef, rodState.stars)

	DataService.MarkDirty(player)
	GameEvents.Fire(player, "RodFuse", 1, {
		rodId = rodId,
		cost = cost,
		stars = rodState.stars,
		starsGained = applied.starsGained,
	})
	if applied.starsGained > 0 then
		Net.Event("Notify"):FireClient(player, `{rodDef.name} ascended to ★{rodState.stars}!`, "good")
	end

	return {
		ok = true,
		rodId = rodId,
		stars = rodState.stars,
		shards = rodState.shards,
		shardsNeeded = nextNeeded,
		starsGained = applied.starsGained,
		cost = cost,
		nextCost = nextCost,
		maxed = nowMaxed,
	}
end

-- Bait ------------------------------------------------------------------------------

local function addBait(profile: Profile, baitId: string, amount: number)
	profile.baits[baitId] = math.min(MAX_BAIT_STACK, (profile.baits[baitId] or 0) + amount)
end

local function handleBuyBait(player: Player, baitId: any, bundles: any): { [string]: any }
	if not RateLimiter.Check(player, "BuyBait", 0.15) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(baitId) ~= "string" then
		return fail("Invalid request.")
	end
	local quantity = if bundles == nil then 1 else bundles
	if type(quantity) ~= "number" or quantity ~= math.floor(quantity) or quantity < 1 or quantity > 100 then
		return fail("Invalid request.")
	end
	local def = Baits.Get(baitId)
	if not def or not def.price then
		return fail("The merchant doesn't sell that.")
	end
	local cost = def.price * quantity
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	addBait(profile, baitId, def.bundle * quantity)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "BuyBait", 1, { baitId = baitId, cost = cost })
	return { ok = true, baitId = baitId, amount = def.bundle * quantity }
end

local function currentRotation(): (number, number)
	local rotationId = os.time() // MERCHANT_ROTATION_SECONDS
	return rotationId, (rotationId + 1) * MERCHANT_ROTATION_SECONDS
end

-- This rotation's random deal for `profile` (Baits.GetMerchantDeal: the same for every player,
-- except that the Ember Grotto's bait is swapped for another water's before the Tide unlocks it).
local function getCurrentMerchantDeal(profile: Profile): (number, number, Baits.MerchantDeal)
	local rotationId, resetsAt = currentRotation()
	local thermalOpen = Prestige.IsBiomeUnlocked(Prestige.GetLevel(profile.prestige), "Thermal")
	return rotationId, resetsAt, Baits.GetMerchantDeal(rotationId, thermalOpen)
end

-- Bundles `profile` bought in this rotation. The record lives in the profile (not server memory),
-- so hopping servers cannot reset the per-rotation cap.
local function getMerchantBought(profile: Profile, rotationId: number): number
	if profile.merchant.rotationId == rotationId then
		return profile.merchant.bought
	end
	return 0
end

local function handleGetMerchantStock(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "GetMerchantStock", 0.25) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	local rotationId, resetsAt, offer = getCurrentMerchantDeal(profile)
	local def = Baits.Get(offer.baitId)
	assert(def, "Merchant deal is an unknown bait id")
	local bought = getMerchantBought(profile, rotationId)

	return {
		ok = true,
		rotationId = rotationId,
		resetsAt = resetsAt,
		baitId = offer.baitId,
		bundle = def.bundle,
		originalPrice = offer.basePrice,
		price = offer.salePrice,
		discountPct = math.floor(MERCHANT_DISCOUNT * 100 + 0.5),
		maxBundles = offer.maxBundles,
		bought = bought,
		remaining = math.max(0, offer.maxBundles - bought),
	}
end

local function handleBuyMerchantBait(player: Player, bundles: any): { [string]: any }
	if not RateLimiter.Check(player, "BuyMerchantBait", 0.25) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	local rotationId, resetsAt, offer = getCurrentMerchantDeal(profile)
	local quantity = if bundles == nil then 1 else bundles
	if
		type(quantity) ~= "number"
		or quantity ~= math.floor(quantity)
		or quantity < 1
		or quantity > offer.maxBundles
	then
		return fail("Invalid request.")
	end

	local def = Baits.Get(offer.baitId)
	assert(def, "Merchant deal is an unknown bait id")
	local bought = getMerchantBought(profile, rotationId)
	if bought + quantity > offer.maxBundles then
		return fail("Sold out until the next merchant rotation.")
	end

	local cost = offer.salePrice * quantity
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	local newBought = bought + quantity
	profile.merchant = { rotationId = rotationId, bought = newBought }
	addBait(profile, offer.baitId, def.bundle * quantity)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "MerchantBuy", 1, {
		baitId = offer.baitId,
		bundles = quantity,
		cost = cost,
	})

	return {
		ok = true,
		baitId = offer.baitId,
		amount = def.bundle * quantity,
		cost = cost,
		remaining = offer.maxBundles - newBought,
		resetsAt = resetsAt,
	}
end

-- Crates `profile` opened in this rotation (Baits.Crate.StockPerRotation is the cap).
local function getCratesOpened(profile: Profile, rotationId: number): number
	if profile.crate.rotationId == rotationId then
		return profile.crate.opened
	end
	return 0
end

local function handleBaitCrate(player: Player, count: any): { [string]: any }
	if not RateLimiter.Check(player, "BaitCrate", 0.3) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	local quantity = if count == nil then 1 else count
	if
		type(quantity) ~= "number"
		or quantity ~= math.floor(quantity)
		or quantity < 1
		or quantity > Baits.Crate.MultiCount
	then
		return fail("Invalid request.")
	end
	local rotationId, resetsAt = currentRotation()
	local opened = getCratesOpened(profile, rotationId)
	local left = Baits.Crate.StockPerRotation - opened
	if quantity > left then
		local wait = Format.Duration(math.max(0, resetsAt - os.time()))
		if left <= 0 then
			return fail(`The crates are sold out. New stock in {wait}.`)
		end
		return fail(`Only {left} crates left this rotation. New stock in {wait}.`)
	end
	local cost = Baits.Crate.Cost * quantity
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	profile.crate = { rotationId = rotationId, opened = opened + quantity }
	local results: { { baitId: string, amount: number } } = {}
	for _ = 1, quantity do
		local entry, pity = Baits.RollCrate(rng, profile.pity.bait)
		profile.pity.bait = pity
		addBait(profile, entry.baitId, entry.amount)
		table.insert(results, { baitId = entry.baitId, amount = entry.amount })
	end
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "BaitCrate", quantity, { cost = cost })
	return {
		ok = true,
		results = results,
		pity = profile.pity.bait,
		stockLeft = Baits.Crate.StockPerRotation - profile.crate.opened,
		resetsAt = resetsAt,
	}
end

-- Robux products ----------------------------------------------------------------------

-- Called only by MonetizationService from a validated, policy-checked receipt (the
-- single ProcessReceipt lives there). Robux pulls don't advance `rodPullsBought`.
function GachaService.GrantRobuxPulls(player: Player, count: number, guaranteeEpic: boolean): { PullResult }?
	local profile = DataService.Get(player)
	if not profile or count < 1 then
		return nil
	end
	local results = grantRodPulls(player, profile, count, guaranteeEpic, true)
	local best = results[1]
	for _, result in results do
		local def = Rods.Get(result.rodId)
		local bestDef = Rods.Get(best.rodId)
		if def and bestDef and Rarities.Info[def.rarity].order > Rarities.Info[bestDef.rarity].order then
			best = result
		end
	end
	local bestDef = if best then Rods.Get(best.rodId) else nil
	if bestDef then
		Net.Event("Notify"):FireClient(player, `Shrine blessing received: {bestDef.name}!`, "good")
	end
	-- Deliberately no "RodPull" event: quests pay Gold for pulls, and Robux must never
	-- turn into Gold. MonetizationService fires "RobuxPurchase" instead.
	return results
end

function GachaService.Init()
	Net.Handle("RodPull", handleRodPull)
	Net.Handle("FuseRod", handleFuseRod)
	Net.Handle("BuyBait", handleBuyBait)
	Net.Handle("GetMerchantStock", handleGetMerchantStock)
	Net.Handle("BuyMerchantBait", handleBuyMerchantBait)
	Net.Handle("BaitCrate", handleBaitCrate)
end

function GachaService.Start() end

return GachaService
