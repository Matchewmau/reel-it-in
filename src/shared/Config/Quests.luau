--!strict
-- Quest definitions (not in the GDD text; the "Active Quests" tracker comes from
-- reference/UIUX.jpeg).
--
-- Two kinds run side by side:
--   * Guide    - a one-time ordered chain that walks a new player through the
--                core loop: catch -> place -> sell -> fish the Abyss -> expand, ending on
--                the free welcome rod pull (F2).
--   * Daily    - DailyCount quests drawn at random each UTC day.
--
-- A quest listens for one gameplay event (see server/Util/GameEvents.luau) and
-- optionally filters on its context.
--
-- Rewards. Flat gold stops mattering within minutes in this economy, so a
-- reward pays the larger of `rewardGold` and `rewardIncomeSeconds` of the
-- player's current pond income, and the better quests add premium bait.

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)

export type Filter = {
	biome: Types.Biome?,
	minRarity: Types.Rarity?,
	mutated: boolean?,
	minRatio: number?,
}

export type BaitReward = { id: string, amount: number }

export type QuestDef = {
	id: string,
	title: string,
	event: string,
	goal: number,
	absolute: boolean?, -- the event's amount IS the progress (state quests) rather than adding to it
	filter: Filter?,
	goalIncomeSeconds: number?, -- EarnGold only: goal = max(goal, income * seconds) when rolled
	rewardGold: number,
	rewardIncomeSeconds: number?,
	rewardBait: BaitReward?,
	-- Guide only (F2): finishing the step hands the player their free welcome rod pull
	-- (Rods.IsWelcomePull: the first Gold pull, Uncommon or better). The pull itself stays the
	-- Rod Shrine's; the client plays it as the guide's finale, so there is never a second free pull.
	rewardWelcomePull: boolean?,
}

local Quests = {}

Quests.DailyCount = 3

-- New-player guide, in order. Guide steps are lifetime milestones: progress is
-- the player's all-time total for the step's event, so they cannot use filters.
-- Guide Gold was flat (rewardGold only). It now also takes rewardIncomeSeconds
-- (Phase 1.4), like the dailies: a new player still gets the flat amount (their
-- income is tiny), while a step finished late (e.g. the first rod pull after an hour)
-- is no longer worth less than a second of income.
Quests.Guide = {
	{
		id = "FirstCatch",
		title = "Catch your first fish", -- was "Catch your first creature (Travel > Freshwater River)"
		event = "Catch",
		goal = 1,
		rewardGold = 2_500,
		rewardIncomeSeconds = 30, -- was flat only
	},
	{
		id = "FirstPlace",
		title = "Place a fish in your pond", -- was "... (Backpack > Place)"
		event = "PondSlotted",
		goal = 1,
		rewardGold = 2_500,
		rewardIncomeSeconds = 30, -- was flat only
	},
	{
		id = "CatchFive",
		title = "Catch 5 fish",
		event = "Catch",
		goal = 5,
		rewardGold = 7_500,
		rewardIncomeSeconds = 45, -- was flat only
		rewardBait = { id = "GlowingFirefly", amount = 5 },
	},
	{
		id = "FillPond",
		title = "Fill 3 pond slots",
		event = "PondSlotted",
		goal = 3,
		rewardGold = 7_500,
		rewardIncomeSeconds = 45, -- was flat only
	},
	{
		id = "FirstSale",
		title = "Sell a fish", -- was "... (Backpack > Sell)"
		event = "Sell",
		goal = 1,
		rewardGold = 5_000,
		rewardIncomeSeconds = 45, -- was flat only
		-- F2: the saltwater bait for the next step, so the Abyss is never a refused cast
		-- (audit UX-10). Was no bait. Krill Paste is the 25-per-start Common counter bait.
		rewardBait = { id = "KrillPaste", amount = 10 },
	},
	-- F2 (2026-12-19): was "FirstWish: Pull a rod at the Shrine" (event RodPull), which taught a
	-- flat 25M pull at minute ~4 (audit UX-9). The welcome pull is now the finale of the last
	-- step (ExpandPond.rewardWelcomePull). Same Gold and bait; old saves on step 6 continue here.
	{
		id = "FirstAbyss",
		title = "Catch a fish in the Abyss",
		event = "SaltwaterCatch", -- FishingService fires it after a validated Saltwater catch
		goal = 1,
		rewardGold = 10_000, -- FirstWish's
		rewardIncomeSeconds = 60, -- FirstWish's
		rewardBait = { id = "SquidInkCapsule", amount = 5 }, -- moved from FirstWish
	},
	{
		id = "ExpandPond",
		title = "Unlock a pond slot", -- was "... (My Pond)"
		event = "BuySlot",
		goal = 1,
		rewardGold = 15_000,
		rewardIncomeSeconds = 90, -- was flat only
		-- was 1 Starlight Roe. A Roe now forces Legendary+ and one at minute 4 pulled slot 6 from ~19 to
		-- ~11 min in longhorizon (reports/Epic and Legend bait design.md); Amethyst Lures do not move pacing.
		rewardBait = { id = "AmethystLure", amount = 3 },
		-- F2: the guide ends on the welcome rod pull, the onboarding's "moment of joy" (was taught
		-- as step 6). Granted by the Rod Shrine's existing free first pull, played as the finale.
		rewardWelcomePull = true,
	},
} :: { QuestDef }

-- Daily pool. Every quest here must be completable alone in one session.
Quests.Daily = {
	{
		id = "DailyCatch",
		title = "Catch 10 creatures",
		event = "Catch",
		goal = 10,
		rewardGold = 5_000,
		rewardIncomeSeconds = 60,
	},
	{
		id = "DailyFreshwater",
		title = "Catch 6 freshwater creatures",
		event = "Catch",
		goal = 6,
		filter = { biome = "Freshwater" },
		rewardGold = 4_000,
		rewardIncomeSeconds = 45,
	},
	{
		id = "DailySaltwater",
		title = "Catch 6 saltwater creatures",
		event = "Catch",
		goal = 6,
		filter = { biome = "Saltwater" },
		rewardGold = 4_000,
		rewardIncomeSeconds = 45,
	},
	{
		id = "DailyUncommon",
		title = "Catch 5 Uncommon or better",
		event = "Catch",
		goal = 5,
		filter = { minRarity = "Uncommon" },
		rewardGold = 6_000,
		rewardIncomeSeconds = 60,
	},
	{
		id = "DailyRare",
		title = "Catch 2 Rare or better",
		event = "Catch",
		goal = 2,
		filter = { minRarity = "Rare" },
		rewardGold = 8_000,
		rewardIncomeSeconds = 90,
		rewardBait = { id = "GlowingFirefly", amount = 3 },
	},
	{
		id = "DailyMutation",
		title = "Catch a mutated creature",
		event = "Catch",
		goal = 1,
		filter = { mutated = true },
		rewardGold = 8_000,
		rewardIncomeSeconds = 90,
		rewardBait = { id = "SquidInkCapsule", amount = 3 },
	},
	{
		id = "DailyHeavy",
		title = "Catch 2 creatures at 2x weight or more",
		event = "Catch",
		goal = 2,
		filter = { minRatio = 2 },
		rewardGold = 8_000,
		rewardIncomeSeconds = 90,
	},
	{
		id = "DailySell",
		title = "Sell 5 creatures",
		event = "Sell",
		goal = 5,
		rewardGold = 4_000,
		rewardIncomeSeconds = 45,
	},
	{
		id = "DailyEarn",
		title = "Earn Gold from any source",
		event = "EarnGold",
		goal = 20_000,
		goalIncomeSeconds = 300,
		rewardGold = 5_000,
		rewardIncomeSeconds = 60,
		rewardBait = { id = "AmethystLure", amount = 3 }, -- was 1 Starlight Roe (see ExpandPond)
	},
	-- Was "DailyWish: pull a rod at the Rod Gacha Shrine". A Gold pull is a flat 125M (was 25M) since
	-- 2026-12-18, which a new player cannot pay for days, so the daily slot asks for the Merchant's
	-- random deal instead (40 Gold when it is a Common bait, 32k when it is a Rare one).
	{
		id = "DailyMerchant",
		title = "Buy the Bait Merchant's special",
		event = "MerchantBuy",
		goal = 1,
		rewardGold = 5_000,
		rewardIncomeSeconds = 60,
	},
} :: { QuestDef }

for index, def in Quests.Guide do
	assert(def.filter == nil, `Guide quest {def.id} cannot use a filter`)
	assert(
		not def.rewardWelcomePull or index == #Quests.Guide,
		`Only the last guide step can hand out the welcome pull ({def.id})`
	)
end

local dailyById: { [string]: QuestDef } = {}
for _, def in Quests.Daily do
	assert(dailyById[def.id] == nil, `Duplicate daily quest id {def.id}`)
	dailyById[def.id] = def
end
assert(#Quests.Daily >= Quests.DailyCount, "Daily pool is smaller than DailyCount")

function Quests.GetDaily(id: string): QuestDef?
	return dailyById[id]
end

-- Does an event's context satisfy the quest's filter? Context comes from the
-- server's own GameEvents, never from a client.
function Quests.Matches(def: QuestDef, context: { [string]: any }): boolean
	local filter = def.filter
	if not filter then
		return true
	end
	if filter.biome and context.biome ~= filter.biome then
		return false
	end
	if filter.minRarity then
		local order = 0
		for _, rarity: Types.Rarity in Rarities.Order do
			if rarity == context.rarity then
				order = Rarities.Info[rarity].order
			end
		end
		if order < Rarities.Get(filter.minRarity).order then
			return false
		end
	end
	if filter.mutated and (context.mutation == nil or context.mutation == "Normal") then
		return false
	end
	if filter.minRatio and (type(context.ratio) ~= "number" or context.ratio < filter.minRatio) then
		return false
	end
	return true
end

return Quests
