--!strict
-- Rod Gacha Shrine, Bait Merchant and Bait Crates.
--
-- All pulls roll on the server. Odds are published in the shared config so the
-- shop UI can disclose them, and rod pulls carry a pity counter.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)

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
local MERCHANT_MAX_BUNDLES = Baits.Merchant.MaxBundles

type MerchantOffer = {
	baitId: string,
	basePrice: number,
	salePrice: number,
}

local MERCHANT_POOL: { MerchantOffer } = {}
for _, entry in Baits.Merchant.Pool do
	table.insert(MERCHANT_POOL, {
		baitId = entry.baitId,
		basePrice = entry.basePrice,
		salePrice = Baits.MerchantSalePrice(entry.basePrice),
	})
end

local GachaService = {}

local rng = Random.new()
local merchantPurchases: { [Player]: { rotationId: number, bought: number } } = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Rods ------------------------------------------------------------------------------

local function grantRodPulls(player: Player, profile: Profile, count: number, guaranteeEpic: boolean): { PullResult }
	local results: { PullResult } = {}
	for index = 1, count do
		-- A guarantee applies to the first pull of the batch only.
		local rodId, pity = Rods.RollPull(rng, profile.pity.rod, guaranteeEpic and index == 1)
		profile.pity.rod = pity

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
			result.refundGold = duplicate.refundGold
			result.stars = state.stars
			if duplicate.refundGold > 0 then
				DataService.AddGold(player, duplicate.refundGold)
				GameEvents.Fire(player, "RodRefund", 1, { rodId = rodId, gold = duplicate.refundGold })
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
	local results = grantRodPulls(player, profile, 1, false)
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
	-- The price depends on how many Gold pulls this player has bought (Rods.Gacha).
	local cost = Rods.GetPullBatchCost(profile.rodPullsBought, count)
	if not cost then
		return fail("Invalid request.")
	end
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end
	-- Count the pulls before granting so the next price is set even if a grant errors.
	profile.rodPullsBought += count

	local results = grantRodPulls(player, profile, count, false)
	GameEvents.Fire(player, "RodPull", count, { cost = cost })
	return {
		ok = true,
		results = results,
		pity = profile.pity.rod,
		cost = cost,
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

local function getCurrentMerchantDeal(): (number, number, MerchantOffer)
	local rotationId = os.time() // MERCHANT_ROTATION_SECONDS
	local resetsAt = (rotationId + 1) * MERCHANT_ROTATION_SECONDS
	local offer = MERCHANT_POOL[(rotationId % #MERCHANT_POOL) + 1]
	return rotationId, resetsAt, offer
end

local function getMerchantBought(player: Player, rotationId: number): number
	local record = merchantPurchases[player]
	if record and record.rotationId == rotationId then
		return record.bought
	end
	return 0
end

local function handleGetMerchantStock(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "GetMerchantStock", 0.25) then
		return fail("Slow down!")
	end
	if not DataService.Get(player) then
		return fail("Still loading your data...")
	end
	local rotationId, resetsAt, offer = getCurrentMerchantDeal()
	local def = Baits.Get(offer.baitId)
	assert(def, "Merchant pool contains an unknown bait id")
	local bought = getMerchantBought(player, rotationId)

	return {
		ok = true,
		rotationId = rotationId,
		resetsAt = resetsAt,
		baitId = offer.baitId,
		bundle = def.bundle,
		originalPrice = offer.basePrice,
		price = offer.salePrice,
		discountPct = math.floor(MERCHANT_DISCOUNT * 100 + 0.5),
		maxBundles = MERCHANT_MAX_BUNDLES,
		bought = bought,
		remaining = math.max(0, MERCHANT_MAX_BUNDLES - bought),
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
	local quantity = if bundles == nil then 1 else bundles
	if
		type(quantity) ~= "number"
		or quantity ~= math.floor(quantity)
		or quantity < 1
		or quantity > MERCHANT_MAX_BUNDLES
	then
		return fail("Invalid request.")
	end

	local rotationId, resetsAt, offer = getCurrentMerchantDeal()
	local def = Baits.Get(offer.baitId)
	assert(def, "Merchant pool contains an unknown bait id")
	local bought = getMerchantBought(player, rotationId)
	if bought + quantity > MERCHANT_MAX_BUNDLES then
		return fail("Sold out until the next merchant rotation.")
	end

	local cost = offer.salePrice * quantity
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	local newBought = bought + quantity
	merchantPurchases[player] = { rotationId = rotationId, bought = newBought }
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
		remaining = MERCHANT_MAX_BUNDLES - newBought,
		resetsAt = resetsAt,
	}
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
	if type(quantity) ~= "number" or quantity ~= math.floor(quantity) or quantity < 1 or quantity > 10 then
		return fail("Invalid request.")
	end
	local cost = Baits.Crate.Cost * quantity
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	local results: { { baitId: string, amount: number } } = {}
	for _ = 1, quantity do
		local entry = Baits.RollCrate(rng)
		addBait(profile, entry.baitId, entry.amount)
		table.insert(results, { baitId = entry.baitId, amount = entry.amount })
	end
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "BaitCrate", quantity, { cost = cost })
	return { ok = true, results = results }
end

-- Robux products ----------------------------------------------------------------------

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = if player then DataService.Get(player) else nil
	if not player or not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receipt.PurchaseId)
	if DataService.HasPurchase(player, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	for _, product: Rods.ProductDef in Rods.Gacha.Products do
		if product.id ~= 0 and product.id == receipt.ProductId then
			DataService.RecordPurchase(player, purchaseId)
			local results = grantRodPulls(player, profile, product.pulls, product.guaranteeEpic)
			-- Only confirm once the grant is safely stored; otherwise Roblox retries later
			-- and the recorded purchase id stops a double grant.
			if not DataService.SaveNow(player) then
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			local best = results[1]
			for _, result in results do
				local def = Rods.Get(result.rodId)
				local bestDef = Rods.Get(best.rodId)
				if def and bestDef and Rarities.Info[def.rarity].order > Rarities.Info[bestDef.rarity].order then
					best = result
				end
			end
			local bestDef = Rods.Get(best.rodId)
			if bestDef then
				Net.Event("Notify"):FireClient(player, `Shrine blessing received: {bestDef.name}!`, "good")
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function GachaService.Init()
	Net.Handle("RodPull", handleRodPull)
	Net.Handle("FuseRod", handleFuseRod)
	Net.Handle("BuyBait", handleBuyBait)
	Net.Handle("GetMerchantStock", handleGetMerchantStock)
	Net.Handle("BuyMerchantBait", handleBuyMerchantBait)
	Net.Handle("BaitCrate", handleBaitCrate)
end

function GachaService.Start()
	MarketplaceService.ProcessReceipt = processReceipt :: any
	Players.PlayerRemoving:Connect(function(player: Player)
		merchantPurchases[player] = nil
	end)
end

return GachaService
