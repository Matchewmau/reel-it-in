--!strict
-- Pond ownership, slotting, passive income, auras and social blessing.
--
-- The server owns every number here. Clients only receive PondSync snapshots
-- (for swimming visuals and inspection cards) and PondEvent VFX cues.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Rarities = require(Shared.Config.Rarities)
local Mutations = require(Shared.Config.Mutations)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)

local DataService = require(script.Parent.DataService)
local SocialBonusService = require(script.Parent.SocialBonusService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local MonetizationService = require(script.Parent.MonetizationService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile
type CreatureInstance = Types.CreatureInstance

type State = {
	plot: number,
	passSlots: number, -- from MonetizationService.GetPondGrants (Robux passes)
	goldAura: boolean,
	income: PondConfig.IncomeBreakdown,
	fishing: PondConfig.FishingModifiers,
	auraCounts: { [string]: number },
	starfallUntil: number, -- os.clock() deadline, 0 = inactive
	nextStarfall: number, -- 0 = no Leviathan timer running
	nextSurge: number,
	luckBuffUntil: number,
	-- The part of income.total that counts as earned (Gold Earned board, Tide Pearls): the
	-- `slotsUnlocked` best-earning slots holding caught fish. Robux pass slots and admin-granted
	-- fish still pay, but not as earned (2026-12-18 audit, P1-3 / P1-4).
	earnedIncome: number,
	offlineAway: number?, -- seconds away at load, paid once the pass check answers (nil = done)
	pendingIncome: number, -- passive gold paid since the last PondIncome report
	nextIncomeReport: number, -- os.clock() deadline for the next report
}

local PondService = {}

local rng = Random.new()
local states: { [Player]: State } = {}
local plotOwners: { [number]: Player } = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Pond resolution -----------------------------------------------------------------

function PondService.GetMaxSlots(player: Player): number
	local profile = DataService.Get(player)
	local state = states[player]
	if not profile or not state then
		return PondConfig.FreeSlots
	end
	return profile.slotsUnlocked + state.passSlots
end

-- slot number -> creature, for the slots the player can currently use.
local function resolvePond(profile: Profile, maxSlots: number): { [number]: CreatureInstance }
	local pond: { [number]: CreatureInstance } = {}
	for slotKey, uid in profile.pond do
		local slot = tonumber(slotKey)
		local creature = profile.creatures[uid]
		if slot and creature and slot >= 1 and slot <= maxSlots then
			pond[slot] = creature
		end
	end
	return pond
end

local function countBackpack(profile: Profile): number
	local total = 0
	for _ in profile.creatures do
		total += 1
	end
	local slotted = 0
	for _ in profile.pond do
		slotted += 1
	end
	return total - slotted
end

-- Plot number (1..PlotCount) the player owns, or 0 if they have none.
function PondService.GetPlot(player: Player): number
	local state = states[player]
	return if state then state.plot else 0
end

-- Current pond gold/sec (used to scale quest rewards).
function PondService.GetIncome(player: Player): number
	local state = states[player]
	return if state then state.income.total else 0
end

function PondService.GetPlotOwner(plot: number): Player?
	return plotOwners[plot]
end

function PondService.GetBackpackCount(player: Player): number
	local profile = DataService.Get(player)
	return if profile then countBackpack(profile) else 0
end

local function findSlotOf(profile: Profile, uid: string): string?
	for slotKey, slottedUid in profile.pond do
		if slottedUid == uid then
			return slotKey
		end
	end
	return nil
end

-- Replication ---------------------------------------------------------------------

local function buildPondSnapshot(player: Player): Types.PondSnapshot?
	local profile = DataService.Get(player)
	local state = states[player]
	if not profile or not state then
		return nil
	end
	local maxSlots = PondService.GetMaxSlots(player)
	local fish: { Types.PondFish } = {}
	for slot, creature in resolvePond(profile, maxSlots) do
		table.insert(fish, {
			slot = slot,
			uid = creature.uid,
			speciesId = creature.speciesId,
			weight = creature.weight,
			mutation = creature.mutation,
			mutations = Mutations.ListOf(creature),
			colossal = creature.colossal,
			goldPerSec = state.income.perSlot[slot] or 0,
		})
	end
	return {
		plot = state.plot,
		ownerUserId = player.UserId,
		ownerName = player.DisplayName,
		maxSlots = maxSlots,
		total = state.income.total,
		starfallRemaining = math.max(0, state.starfallUntil - os.clock()),
		goldAura = state.goldAura,
		fish = fish,
	}
end

local function getPlotModel(plot: number): Instance?
	local map = Workspace:FindFirstChild("Map")
	local ponds = map and map:FindFirstChild("Ponds")
	return ponds and ponds:FindFirstChild("Pond" .. plot)
end

-- Gold from a creature counts as earned unless an admin or QA command granted it.
local function isEarnedCreature(creature: CreatureInstance): boolean
	return creature.granted ~= true
end

-- Pays `amount` split into its earned and not-earned parts by `earnedShare` (0..1).
local function addSplitGold(player: Player, amount: number, earnedShare: number)
	local earned = amount * math.clamp(earnedShare, 0, 1)
	if earned > 0 then
		DataService.AddGold(player, earned, true)
	end
	if amount - earned > 0 then
		DataService.AddGold(player, amount - earned, false)
	end
end

-- The earned part of a pond's income: the best `goldSlots` slots holding caught (not granted)
-- fish. Pass slots add slots beyond the Gold ones, so their share is never earned, whichever
-- physical slot they are.
local function computeEarnedIncome(
	pond: { [number]: CreatureInstance },
	income: PondConfig.IncomeBreakdown,
	goldSlots: number
): number
	local values: { number } = {}
	for slot, value in income.perSlot do
		local creature = pond[slot]
		if creature and isEarnedCreature(creature) then
			table.insert(values, value)
		end
	end
	table.sort(values, function(a, b)
		return a > b
	end)
	local earned = 0
	for index = 1, math.min(goldSlots, #values) do
		earned += values[index]
	end
	return math.min(earned, income.total)
end

-- Recomputes income + aura state after any pond change and replicates it.
function PondService.Recompute(player: Player)
	local profile = DataService.Get(player)
	local state = states[player]
	if not profile or not state then
		return
	end
	local now = os.clock()
	local pond = resolvePond(profile, PondService.GetMaxSlots(player))

	state.auraCounts = PondConfig.GetActiveAuras(pond)
	state.fishing = PondConfig.GetFishingModifiers(pond)
	state.income = PondConfig.ComputeIncome(pond, {
		starfall = state.starfallUntil > now,
		-- Phase 3.1: Rising Tide. Scales the displayed rate, passive pay, offline pay and
		-- every reward paid in "seconds of income" alike.
		incomeMultiplier = Prestige.GetMultiplier(profile.prestige, "PondIncome"),
	})
	state.earnedIncome = computeEarnedIncome(pond, state.income, profile.slotsUnlocked)

	-- Aura timers start when the aura first appears. They are not reset by
	-- re-slotting, so swapping a fish in and out can't fast-forward them.
	if state.auraCounts.CosmicTide and state.nextStarfall == 0 then
		state.nextStarfall = now + (PondConfig.Auras.CosmicTide.starfallInterval :: number)
	end
	if state.auraCounts.StaticSurge and state.nextSurge == 0 then
		state.nextSurge = now + (PondConfig.Auras.StaticSurge.surgeInterval :: number)
	end

	player:SetAttribute("GoldPerSec", state.income.total)
	DataService.MarkDirty(player)

	local snapshot = buildPondSnapshot(player)
	if snapshot then
		Net.Event("PondSync"):FireAllClients(snapshot)
	end
end

-- Fishing hooks (used by FishingService) --------------------------------------------

export type FishingBonuses = {
	luckBonus: number,
	weightBonus: number,
	rarePlusBonus: number,
}

function PondService.GetFishingBonuses(player: Player): FishingBonuses
	local state = states[player]
	if not state then
		return { luckBonus = 0, weightBonus = 0, rarePlusBonus = 0 }
	end
	local blessed = state.luckBuffUntil > os.clock()
	return {
		luckBonus = state.fishing.luckBonus + (if blessed then PondConfig.Blessing.LuckBonus else 0),
		weightBonus = state.fishing.weightBonus,
		rarePlusBonus = state.fishing.rarePlusBonus,
	}
end

-- Backpack overflow (used by FishingService) ------------------------------------------
-- A full backpack never blocks fishing (improvement plan 1.7): when a catch takes
-- the backpack past PondConfig.BackpackCap, the cheapest creature the player has
-- not protected is sold for them at the Appraiser's price. Protected = locked
-- (ToggleLock), slotted in the pond, or currently held / shown off.

export type AutoSale = {
	uid: string,
	speciesId: string,
	gold: number,
}

local function slottedSet(profile: Profile): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, uid in profile.pond do
		set[uid] = true
	end
	return set
end

-- False only when the backpack is full and every unslotted creature in it is
-- locked: then a catch could only ever sell itself, so the cast stays blocked.
function PondService.CanTakeCatch(player: Player): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	if countBackpack(profile) < PondConfig.BackpackCap then
		return true
	end
	local slotted = slottedSet(profile)
	for uid, creature in profile.creatures do
		if not slotted[uid] and creature.locked ~= true then
			return true
		end
	end
	return false
end

-- Call right after a catch (`newUid`) is added to the profile. If the backpack is
-- now over the cap, sells one creature (the fresh catch included) and returns what
-- was sold; nil when nothing needed selling. One sale per catch at most, so a
-- backpack that was already over the cap never loses several fish at once.
function PondService.AutoSellOverflow(player: Player, newUid: string): AutoSale?
	local profile = DataService.Get(player)
	if not profile or countBackpack(profile) <= PondConfig.BackpackCap then
		return nil
	end

	local slotted = slottedSet(profile)
	local heldUid = player:GetAttribute("HeldUid")
	local pick: CreatureInstance? = nil
	local pickValue = 0
	for uid, creature in profile.creatures do
		if slotted[uid] or creature.locked == true or uid == heldUid then
			continue
		end
		local value = PondConfig.SellValue(creature)
		local better = false
		if not pick then
			better = true
		elseif value ~= pickValue then
			better = value < pickValue
		elseif (uid == newUid) ~= (pick.uid == newUid) then
			-- On a tie, keep the fish that was just caught.
			better = pick.uid == newUid
		elseif creature.caughtAt ~= pick.caughtAt then
			better = creature.caughtAt < pick.caughtAt
		else
			better = uid < pick.uid
		end
		if better then
			pick = creature
			pickValue = value
		end
	end
	if not pick then
		return nil
	end

	profile.creatures[pick.uid] = nil
	-- The cheapest fish is picked on its base price; the payout takes the Tide Reset sell
	-- upgrade and the live Gold multiplier like every other sale.
	local paid = LiveConfigService.ScaleGold(Prestige.SellValue(profile.prestige, pick))
	DataService.AddGold(player, paid, isEarnedCreature(pick))
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "AutoSell", 1, { gold = paid, speciesId = pick.speciesId })

	local species = Creatures.Get(pick.speciesId)
	local name = Mutations.WithPrefix(Mutations.ListOf(pick), if species then species.name else "fish")
	Net.Event("Notify"):FireClient(player, `Backpack full: sold {name} for {Format.Number(paid)} Gold`, "info")

	return { uid = pick.uid, speciesId = pick.speciesId, gold = paid }
end

-- Tidekeeper's Exchange Auto-Appraiser: sells a fresh catch on landing when it is a plain
-- repeat of a low tier (Prestige.AutoAppraiseTier: Common, or Common + Uncommon). Never a
-- new species, a mutation, a Colossal or a locked fish. Called by FishingService before the
-- Catch event (like AutoSellOverflow), and paid like a sale at the Appraiser. Returns the
-- same shape as AutoSellOverflow, or nil when it kept the fish.
function PondService.AutoAppraise(player: Player, creature: Types.CreatureInstance, isNew: boolean): { [string]: any }?
	local profile = DataService.Get(player)
	if not profile or isNew or creature.locked == true or creature.colossal or #Mutations.ListOf(creature) > 0 then
		return nil
	end
	local tier = Prestige.AutoAppraiseTier(profile.prestige)
	local species = Creatures.Get(creature.speciesId)
	if tier <= 0 or not species or Rarities.Info[species.rarity].order > tier then
		return nil
	end
	if not profile.creatures[creature.uid] or findSlotOf(profile, creature.uid) then
		return nil
	end
	profile.creatures[creature.uid] = nil
	local paid = LiveConfigService.ScaleGold(Prestige.SellValue(profile.prestige, creature))
	DataService.AddGold(player, paid, isEarnedCreature(creature))
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "AutoSell", 1, { gold = paid, speciesId = creature.speciesId, source = "AutoAppraiser" })
	return { uid = creature.uid, speciesId = creature.speciesId, gold = paid, appraiser = true }
end

-- Aura ticks ----------------------------------------------------------------------

local function tickAuras(player: Player, state: State, profile: Profile, now: number)
	-- Cosmic Tide: Starfall doubles income for a short window.
	if state.starfallUntil > 0 and now >= state.starfallUntil then
		state.starfallUntil = 0
		PondService.Recompute(player)
	end
	if state.auraCounts.CosmicTide and state.nextStarfall > 0 and now >= state.nextStarfall then
		local aura = PondConfig.Auras.CosmicTide
		local duration = aura.starfallDuration :: number
		state.starfallUntil = now + duration
		state.nextStarfall = now + (aura.starfallInterval :: number)
		Net.Event("PondEvent"):FireAllClients(state.plot, "Starfall", { duration = duration })
		Net.Event("Notify"):FireClient(player, "Starfall! Your pond income is doubled for 30 seconds.", "good")
		PondService.Recompute(player)
	end

	-- Static Surge: shock a random fish, small chance to make it Storm-Charged.
	if state.auraCounts.StaticSurge and state.nextSurge > 0 and now >= state.nextSurge then
		local aura = PondConfig.Auras.StaticSurge
		state.nextSurge = now + (aura.surgeInterval :: number)

		local slots: { number } = {}
		local pond = resolvePond(profile, PondService.GetMaxSlots(player))
		for slot in pond do
			table.insert(slots, slot)
		end
		if #slots > 0 then
			table.sort(slots)
			local slot = slots[rng:NextInteger(1, #slots)]
			local target = pond[slot]
			-- Stacking (2026-12-18): the surge ADDS Storm-Charged to whatever the fish already
			-- carries (it used to replace a lower mutation and skip Void-Touched). A fish can only
			-- gain it once, so this in-pond route adds at most one mutation per fish (the per-fish
			-- cap reports/Mutation stacking and roster expansion.md asks for).
			local current = Mutations.ListOf(target)
			local applied = not Mutations.Has(current, "StormCharged")
				and rng:NextNumber() < (aura.surgeChance :: number)
			if applied then
				table.insert(current, "StormCharged")
				local merged = Mutations.Normalize(current)
				target.mutations = merged
				target.mutation = Mutations.Primary(merged)
				local species = Creatures.Get(target.speciesId)
				local name = if species then species.name else "fish"
				Net.Event("Notify"):FireClient(player, `Static Surge! Your {name} is now Storm-Charged!`, "good")
				PondService.Recompute(player)
			end
			Net.Event("PondEvent"):FireAllClients(state.plot, "StaticSurge", { slot = slot, applied = applied })
		end
	end
end

-- Request handlers ----------------------------------------------------------------

local function handlePlace(player: Player, uid: any, slot: any): { [string]: any }
	if not RateLimiter.Check(player, "PondEdit", 0.15) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile or not states[player] then
		return fail("Still loading your data...")
	end
	if type(uid) ~= "string" or type(slot) ~= "number" or slot ~= math.floor(slot) then
		return fail("Invalid request.")
	end
	if not profile.creatures[uid] then
		return fail("You don't own that creature.")
	end
	if profile.creatures[uid].keepsake == true then
		return fail("Keepsakes are trophies: show them off, they don't go in the pond.")
	end
	if slot < 1 or slot > PondService.GetMaxSlots(player) then
		return fail("That slot is locked.")
	end

	-- Moving a creature that is already slotted swaps the two slots; placing from
	-- the backpack returns the previous occupant to the backpack (count unchanged).
	local slotKey = tostring(slot)
	local fromKey = findSlotOf(profile, uid)
	local previous = profile.pond[slotKey]
	if fromKey == slotKey then
		return { ok = true }
	end
	profile.pond[slotKey] = uid
	if fromKey then
		profile.pond[fromKey] = previous
	end

	PondService.Recompute(player)
	local slotted = 0
	for _ in profile.pond do
		slotted += 1
	end
	GameEvents.Fire(player, "PondSlotted", slotted)
	return { ok = true }
end

local function handleRemove(player: Player, slot: any): { [string]: any }
	if not RateLimiter.Check(player, "PondEdit", 0.15) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile or not states[player] then
		return fail("Still loading your data...")
	end
	if type(slot) ~= "number" or slot ~= math.floor(slot) then
		return fail("Invalid request.")
	end
	local slotKey = tostring(slot)
	if not profile.pond[slotKey] then
		return fail("That slot is empty.")
	end
	if countBackpack(profile) >= PondConfig.BackpackCap then
		return fail("Your backpack is full. Sell a fish first.")
	end

	profile.pond[slotKey] = nil
	PondService.Recompute(player)
	return { ok = true }
end

local function handleEquipBestPond(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "EquipBestPond", 0.5) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	local state = states[player]
	if not profile or not state then
		return fail("Still loading your data...")
	end

	local maxSlots = PondService.GetMaxSlots(player)
	local all: { CreatureInstance } = {}
	for _, creature in profile.creatures do
		if creature.keepsake ~= true then
			table.insert(all, creature)
		end
	end

	table.sort(all, function(a: CreatureInstance, b: CreatureInstance): boolean
		local incomeA = Creatures.BaseIncome(a)
		local incomeB = Creatures.BaseIncome(b)
		if incomeA ~= incomeB then
			return incomeA > incomeB
		end
		if a.weight ~= b.weight then
			return a.weight > b.weight
		end
		return a.uid < b.uid
	end)

	table.clear(profile.pond)
	local placedCount = math.min(maxSlots, #all)
	for slot = 1, placedCount do
		profile.pond[tostring(slot)] = all[slot].uid
	end

	PondService.Recompute(player)
	-- Firing PondSlotted also notifies ShowcaseService to stow a held fish if it was slotted.
	GameEvents.Fire(player, "PondSlotted", placedCount)
	GameEvents.Fire(player, "EquipBest", placedCount)
	return {
		ok = true,
		placed = placedCount,
		totalIncome = state.income.total,
	}
end

local function handleBuySlot(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "BuySlot", 0.5) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile or not states[player] then
		return fail("Still loading your data...")
	end
	local nextSlot = profile.slotsUnlocked + 1
	local cost = PondConfig.GetSlotCost(nextSlot)
	if nextSlot > PondConfig.MaxGoldSlots or not cost then
		return fail("All Gold slots are unlocked.")
	end
	if not DataService.TrySpendGold(player, cost) then
		return fail(`You need {Format.Number(cost)} Gold.`)
	end

	profile.slotsUnlocked = nextSlot
	PondService.Recompute(player)
	GameEvents.Fire(player, "BuySlot", 1, { slot = nextSlot, cost = cost })
	return { ok = true, slotsUnlocked = nextSlot }
end

local function handleSell(player: Player, uid: any): { [string]: any }
	if not RateLimiter.Check(player, "Sell", 0.1) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(uid) ~= "string" then
		return fail("Invalid request.")
	end
	local creature = profile.creatures[uid]
	if not creature then
		return fail("You don't own that creature.")
	end
	if creature.locked == true then
		return fail("Unlock this creature before selling it.")
	end
	if findSlotOf(profile, uid) then
		return fail("Remove it from your pond before selling.")
	end

	local value = LiveConfigService.ScaleGold(Prestige.SellValue(profile.prestige, creature))
	profile.creatures[uid] = nil
	DataService.AddGold(player, value, isEarnedCreature(creature))
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "Sell", 1, { gold = value })
	return { ok = true, gold = value }
end

local function handleToggleLock(player: Player, uid: any): { [string]: any }
	if not RateLimiter.Check(player, "ToggleLock", 0.15) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(uid) ~= "string" then
		return fail("Invalid request.")
	end
	local creature = profile.creatures[uid]
	if not creature then
		return fail("You don't own that creature.")
	end

	if creature.keepsake == true then
		return fail("Keepsakes stay locked.")
	end
	local nextLocked = not (creature.locked == true)
	creature.locked = if nextLocked then true else nil
	DataService.MarkDirty(player)
	return { ok = true, uid = uid, locked = nextLocked }
end

local function handleSellBulk(player: Player, uids: any): { [string]: any }
	if not RateLimiter.Check(player, "SellBulk", 0.35) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(uids) ~= "table" then
		return fail("Invalid request.")
	end

	local maxEntries = PondConfig.BackpackCap
	local seen: { [string]: boolean } = {}
	local soldUids: { string } = {}
	local processed = 0
	local skippedLocked = 0
	local totalGold = 0
	local grantedGold = 0 -- the part from admin-granted fish (not earned)

	for _, rawUid in uids do
		processed += 1
		if processed > maxEntries then
			break
		end
		if type(rawUid) ~= "string" or seen[rawUid] then
			continue
		end
		seen[rawUid] = true
		local creature = profile.creatures[rawUid]
		if not creature then
			continue
		end
		if findSlotOf(profile, rawUid) then
			continue
		end
		if creature.locked == true then
			skippedLocked += 1
			continue
		end
		local value = Prestige.SellValue(profile.prestige, creature)
		totalGold += value
		if not isEarnedCreature(creature) then
			grantedGold += value
		end
		table.insert(soldUids, rawUid)
	end

	local soldCount = #soldUids
	if soldCount == 0 then
		if skippedLocked > 0 then
			return fail("All selected creatures are locked.")
		end
		return fail("No sellable creatures selected.")
	end

	for _, uid in soldUids do
		profile.creatures[uid] = nil
	end
	local earnedShare = if totalGold > 0 then 1 - grantedGold / totalGold else 1
	totalGold = LiveConfigService.ScaleGold(totalGold)
	addSplitGold(player, totalGold, earnedShare)
	DataService.MarkDirty(player)
	-- ShowcaseService listens for "Sell" and stows the held creature if it was sold.
	GameEvents.Fire(player, "Sell", soldCount, { gold = totalGold })
	return { ok = true, count = soldCount, gold = totalGold, skippedLocked = skippedLocked }
end

local function handleBless(player: Player, targetUserId: any): { [string]: any }
	if not RateLimiter.Check(player, "Bless", 1) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	local state = states[player]
	if not profile or not state then
		return fail("Still loading your data...")
	end
	if type(targetUserId) ~= "number" then
		return fail("Invalid request.")
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	local targetState = if target then states[target] else nil
	if not target or not targetState then
		return fail("That pond has no owner right now.")
	end
	if target == player then
		return fail("Visit a neighbour's pond to share a blessing.")
	end

	local cfg = PondConfig.Blessing
	local remaining = cfg.Cooldown - (os.time() - profile.lastBlessAt)
	if remaining > 0 then
		return fail(`You can feed again in {Format.Duration(remaining)}.`)
	end

	-- Must actually be standing at the neighbour's pond (when the map exists).
	local plotModel = getPlotModel(targetState.plot)
	local water = plotModel and plotModel:FindFirstChild("Water")
	if water and water:IsA("BasePart") then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return fail("You need to be at the pond.")
		end
		if (root.Position - water.Position).Magnitude > cfg.MaxDistance then
			return fail("Walk up to the pond to feed it.")
		end
	end

	profile.lastBlessAt = os.time()
	local buffUntil = os.clock() + cfg.Duration
	state.luckBuffUntil = math.max(state.luckBuffUntil, buffUntil)
	targetState.luckBuffUntil = math.max(targetState.luckBuffUntil, buffUntil)

	local pct = math.floor(cfg.LuckBonus * 100 + 0.5)
	local notify = Net.Event("Notify")
	notify:FireClient(player, `You fed {target.DisplayName}'s pond: +{pct}% Luck for you both!`, "good")
	notify:FireClient(target, `{player.DisplayName} fed your pond: +{pct}% Luck for you both!`, "good")
	Net.Event("PondEvent"):FireAllClients(targetState.plot, "Blessing", { by = player.UserId })

	DataService.MarkDirty(player)
	DataService.MarkDirty(target)
	GameEvents.Fire(player, "Bless", 1)
	return { ok = true }
end

-- Lifecycle -----------------------------------------------------------------------

-- Pass slots and the Gold Aura come from MonetizationService (Config/Monetization).
local function applyPasses(player: Player, state: State)
	local slots, aura = MonetizationService.GetPondGrants(player)
	state.passSlots = slots
	state.goldAura = aura
end

local function claimPlot(player: Player): number
	for plot = 1, PondConfig.PlotCount do
		if not plotOwners[plot] then
			plotOwners[plot] = player
			return plot
		end
	end
	return 0 -- server over capacity; the pond still works, it just has no physical plot
end

local function setPlotOwner(plot: number, player: Player?)
	local model = getPlotModel(plot)
	if model then
		model:SetAttribute("OwnerUserId", if player then player.UserId else 0)
		model:SetAttribute("OwnerName", if player then player.DisplayName else "")
	end
end

-- Pays the offline earnings captured at load (state.offlineAway), once. Called when the Robux
-- pass check answers (so pass slots count) or after Offline.EntitlementWaitSeconds.
-- 2026-12-18 audit: paid at 1x live Gold (P1-4; a Gold event must not multiply time away), and
-- split like passive income: pass slots and granted fish are paid but not earned (P1-3).
local function grantOfflineEarnings(player: Player, profile: Profile, state: State)
	local away = state.offlineAway
	state.offlineAway = nil
	if away == nil then
		return
	end
	local cfg = PondConfig.Offline
	-- Phase 3.1: Still Waters raises the rate and the cap (Config/Prestige.luau keeps the
	-- maxed rate at half of active income, so idling never beats playing).
	local maxSeconds = cfg.MaxSeconds * Prestige.GetMultiplier(profile.prestige, "OfflineCap")
	local rate = cfg.Rate * Prestige.GetMultiplier(profile.prestige, "OfflineRate")
	local seconds = math.min(away, maxSeconds) * rate
	local earned = math.floor(state.income.total * seconds)
	if earned > 0 then
		local earnedShare = if state.income.total > 0 then state.earnedIncome / state.income.total else 1
		addSplitGold(player, earned, earnedShare)
		-- `earnedGold`: the part that counts as earned (a repeat of this payout, such as the
		-- rewarded ad, should keep the same split).
		GameEvents.Fire(player, "OfflineEarnings", 1, {
			gold = earned,
			earnedGold = math.floor(earned * math.clamp(earnedShare, 0, 1)),
			awaySeconds = away,
		})
		Net.Event("Notify")
			:FireClient(
				player,
				`Welcome back! Your pond earned {Format.Number(earned)} Gold while you were away.`,
				"good"
			)
	end
end

local function onProfileLoaded(player: Player, profile: Profile)
	local state: State = {
		plot = claimPlot(player),
		passSlots = 0,
		goldAura = false,
		income = PondConfig.ComputeIncome({}),
		fishing = { luckBonus = 0, weightBonus = 0, rarePlusBonus = 0 },
		auraCounts = {},
		starfallUntil = 0,
		nextStarfall = 0,
		nextSurge = 0,
		luckBuffUntil = 0,
		earnedIncome = 0,
		offlineAway = nil,
		pendingIncome = 0,
		nextIncomeReport = os.clock() + PondConfig.IncomeReportSeconds,
	}
	states[player] = state
	player:SetAttribute("Plot", state.plot)
	setPlotOwner(state.plot, player)

	applyPasses(player, state)
	PondService.Recompute(player)
	-- Pass ownership is checked by MonetizationService (web calls, off the load path);
	-- OnEntitlementsChanged below applies it when it lands and then pays the offline earnings,
	-- so pass slots count. A fallback pays them if the check never answers.
	local cfg = PondConfig.Offline
	if cfg.Enabled and profile.lastSeen > 0 then
		local away = os.time() - profile.lastSeen
		if away >= cfg.MinSeconds then
			state.offlineAway = away
			task.delay(cfg.EntitlementWaitSeconds, function()
				local current = DataService.Get(player)
				if states[player] == state and current then
					grantOfflineEarnings(player, current, state)
				end
			end)
		end
	end
end

-- Reports the passive income paid since the last report (see PondConfig.IncomeReportSeconds).
local function flushIncomeReport(player: Player, state: State)
	local gold = math.floor(state.pendingIncome)
	state.pendingIncome -= gold
	state.nextIncomeReport = os.clock() + PondConfig.IncomeReportSeconds
	if gold > 0 then
		GameEvents.Fire(player, "PondIncome", 1, { gold = gold })
	end
end

local function onProfileReleasing(player: Player, _profile: Profile)
	local state = states[player]
	if not state then
		return
	end
	flushIncomeReport(player, state)
	states[player] = nil
	if plotOwners[state.plot] == player then
		plotOwners[state.plot] = nil
		setPlotOwner(state.plot, nil)
		local empty: Types.PondSnapshot = {
			plot = state.plot,
			ownerUserId = 0,
			ownerName = "",
			maxSlots = 0,
			total = 0,
			starfallRemaining = 0,
			goldAura = false,
			fish = {},
		}
		Net.Event("PondSync"):FireAllClients(empty)
	end
end

function PondService.Init()
	DataService.OnProfileLoaded(onProfileLoaded)
	DataService.OnProfileReleasing(onProfileReleasing)

	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		local state = states[player]
		if not profile or not state then
			return
		end
		local perSlot: { [string]: number } = {}
		for slot, income in state.income.perSlot do
			perSlot[tostring(slot)] = income
		end
		local now = os.clock()
		snapshot.plot = state.plot
		snapshot.maxSlots = PondService.GetMaxSlots(player)
		snapshot.backpackCap = PondConfig.BackpackCap
		snapshot.incomeTotal = state.income.total
		snapshot.incomePerSlot = perSlot
		snapshot.luckBuffRemaining = math.max(0, state.luckBuffUntil - now)
		snapshot.blessCooldownRemaining = math.max(0, PondConfig.Blessing.Cooldown - (os.time() - profile.lastBlessAt))
		snapshot.starfallRemaining = math.max(0, state.starfallUntil - now)
	end)

	Net.Handle("PondPlace", handlePlace)
	Net.Handle("PondRemove", handleRemove)
	Net.Handle("EquipBestPond", handleEquipBestPond)
	Net.Handle("BuySlot", handleBuySlot)
	Net.Handle("SellCreature", handleSell)
	Net.Handle("SellBulk", handleSellBulk)
	Net.Handle("ToggleLock", handleToggleLock)
	Net.Handle("Bless", handleBless)
	Net.Handle("GetPonds", function(_player: Player): { [string]: any }
		local ponds: { Types.PondSnapshot } = {}
		for owner in states do
			local snapshot = buildPondSnapshot(owner)
			if snapshot then
				table.insert(ponds, snapshot)
			end
		end
		return { ok = true, ponds = ponds }
	end)
end

function PondService.Start()
	-- Passive income + aura timers, once a second.
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			local now = os.clock()
			for player, state in states do
				local profile = DataService.Get(player)
				if profile then
					tickAuras(player, state, profile, now)
					if state.income.total > 0 then
						local mult = SocialBonusService.GetGoldMultiplier(player)
							* LiveConfigService.GetGoldMultiplier()
						local earned = state.income.total * mult * dt
						addSplitGold(player, earned, state.earnedIncome / state.income.total)
						state.pendingIncome += earned
					end
					if now >= state.nextIncomeReport then
						flushIncomeReport(player, state)
					end
				end
			end
		end
	end)

	MonetizationService.OnEntitlementsChanged(function(player: Player)
		local state = states[player]
		if state then
			applyPasses(player, state)
			PondService.Recompute(player)
			local profile = DataService.Get(player)
			if profile and state.offlineAway ~= nil then
				grantOfflineEarnings(player, profile, state)
			end
		end
	end)
end

return PondService
