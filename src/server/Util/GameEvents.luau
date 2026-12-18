--!strict
-- Server-side gameplay event bus.
--
-- Gameplay services announce what happened ("Catch", "Sell", "RodPull"...);
-- systems that react to play (quests, leaderboards, later analytics) listen.
-- This keeps FishingService and friends from depending on every system that
-- cares about them, and avoids require cycles.
--
-- Events fired today (amount, context):
--   Cast         1      { biome, zone?, secretPity }   zone = the FishingZones part's name (nil with no
--                                     map); secretPity = the cast used the Secret bad-luck protection
--   Catch        1      { uid, speciesId, rarity, biome, mutation, mutations, ratio, weight, colossal, zone? }
--                                     mutation = the primary; mutations = every one, rarest first
--   SaltwaterCatch 1    { uid, speciesId, rarity, zone? }   a validated catch in Saltwater (the Abyss);
--                                     fires after its Catch (guide step "Catch a fish in the Abyss")
--   PondSlotted  count  {}            amount = creatures now slotted (absolute)
--   Sell         1      { gold }
--   BuySlot      1      { slot, cost }
--   Bless        1      {}
--   RodPull      pulls  { cost?, free? }
--   BuyBait      1      { baitId, cost? }
--   BaitCrate    crates { cost? }
--   DailyClaim   weekDay { gold, baitId?, ladderDay, week }   login ladder claim (1-7 within the repeating week)
--   MerchantBuy  1      { baitId, bundles, cost }
--   RodFuse      1      { rodId, cost, stars, starsGained }
--   IndexClaim   1      { milestoneId, gold, baitId?, luckBonus, freeRodPull? }
--   IndexDiscovery 1    { speciesId, rarity, gold }  first catch of a species paid its
--                                     IndexRewards.FirstCatch bonus
--   EquipBest    count  {}            amount = creatures slotted by EquipBestPond
--   PondIncome   1      { gold }      passive income since the last report (batched, see
--                                     PondConfig.IncomeReportSeconds) so analytics stays under its rate limit
--   OfflineEarnings 1   { gold, awaySeconds }
--   QuestReward  1      { questId, kind, gold }   kind = "Guide" | "Daily"
--   RodRefund    1      { rodId, gold }           gold paid back for a duplicate rod past max stars
--   ReelResult   1      { speciesId, rarity, rodId, outcome, biome, zone? }
--                                     outcome = "Caught" | "Failed" | "Expired" | "Rejected" | "TimedOut"
--   CastBlocked  1      { reason }    reason = "BackpackFull" | "BaitMismatch" | "NoZone" | "BiomeLocked"
--                                     | "ChallengeRule"
--   AutoSell     1      { gold, speciesId }  a catch overflowed the backpack and the cheapest
--                                     unlocked creature was sold. Deliberately not "Sell":
--                                     quests and the FirstSell funnel step count player choices only
--   PerfectCatch 1      { speciesId, rarity, combo }  a validated Perfect reel (the fish never left
--                                     the zone; see Config/ReelMastery). Fires after the Catch it belongs to
--   ReferralReward 1    { role, gold, baitId?, inviteeId?, inviterId? }   role = "Inviter" | "Invitee";
--                                     Friend Referral System payout (Phase 2.4): the Invitee on their first
--                                     catch, the Inviter once the invitee has landed
--                                     ServerGuards.Referral.InviterCreditCatches (25) fish (anti alt-farming)
--   StormSummon  anglers { biome }    3+ anglers in one zone summoned a Storm (fired for each of them)
--   RideAlong    1      { rarity, colossal, catcherId }   a nearby Mythic/Colossal catch lent Luck
--   NotifyPrompt 1      { action }    notification opt-in card: "Shown" | "Accepted" | "Declined" (Phase 2.5)
--   NotificationJoin 1  { route }     joined from an Experience Notification's launchData
--   TideReset    pearls { level, lifetimeGold, goldWiped, creaturesWiped, slotsBefore }   a Tide Reset
--                                     (Phase 3.1): amount = Tide Pearls paid, level = the new Tide level
--   PrestigeUpgrade 1   { upgradeId, level, cost }   a Tide Pearl upgrade; cost is in Pearls, not Gold
--   PurchasePrompt 1    { key, kind, category }  a validated PurchaseIntent: the client is about to
--                                     show Roblox's purchase prompt (Phase 3.3)
--   RobuxPurchase 1     { key, kind, category, robux }  a Robux purchase was granted: a product receipt
--                                     (robux = CurrencySpent), a pass bought in this server or the Club
--                                     starting in this server (robux = cached price, 0 if unknown)
--   AdReward     1      { key, gold }  a rewarded video ad paid out (AdOfflineDouble: gold = the repeat
--                                     of the last offline payout)
--   AdminGrant   1      { gold, command, adminId }  an admin command added Gold (AdminService /
--                                     DevService); its own SKU so the Economy dashboard can leave it out
--
-- Retention build (2026-12-19). Names declared in Step 0; each feature group fires its own:
--   SocialAction 1      { kind, result, context? }   F1: a social prompt shown or answered
--                                     (SocialAction remote, Social.Actions); never rewarded
--   ShoalStart   1      { zone }       F4: a Shoal Run started in a zone the player is in (Group A)
--   ShoalCatch   1      { zone, speciesId }   F4: a catch inside the running Shoal (Group A)
--   ShoalHaul    1      { gold, baitId, zone }   F4: the Shoal goal filled; carries its Gold (Group A)
--   WeeklyGoal   1      { goalId, stamps }   F3: a Logbook weekly goal completed (Group C)
--   LogbookPage  1      { season, page, gold }   F3: a Logbook page paid out; carries its Gold (Group C)
--   ExpeditionStep 1    { chainId, step, gold }   F5: an Expedition step paid out (Group C)
--   SecretPity   1      { biome }      F5: the Secret bad-luck protection fired (Group C)
--   ChallengeTideStart 1 { ruleId }   F6: a Challenge Tide rule chosen (Group C)
--   ChallengeTideComplete 1 { ruleId, level }   F6: a Tide Reset completed under a rule (Group C)

export type Context = { [string]: any }
export type Listener = (player: Player, name: string, amount: number, context: Context) -> ()

local GameEvents = {}

GameEvents.NAMES = {
	Cast = true,
	Catch = true,
	PondSlotted = true,
	Sell = true,
	BuySlot = true,
	Bless = true,
	RodPull = true,
	BuyBait = true,
	BaitCrate = true,
	DailyClaim = true,
	MerchantBuy = true,
	RodFuse = true,
	IndexClaim = true,
	IndexDiscovery = true,
	EquipBest = true,
	PondIncome = true,
	OfflineEarnings = true,
	QuestReward = true,
	RodRefund = true,
	ReelResult = true,
	CastBlocked = true,
	AutoSell = true,
	PerfectCatch = true,
	ReferralReward = true,
	StormSummon = true,
	RideAlong = true,
	NotifyPrompt = true,
	NotificationJoin = true,
	TideReset = true,
	PrestigeUpgrade = true,
	-- Phase 3.3
	PurchasePrompt = true,
	RobuxPurchase = true,
	AdReward = true,
	AdminGrant = true,
	-- Retention build (2026-12-19)
	SaltwaterCatch = true,
	SocialAction = true,
	ShoalStart = true,
	ShoalCatch = true,
	ShoalHaul = true,
	WeeklyGoal = true,
	LogbookPage = true,
	ExpeditionStep = true,
	SecretPity = true,
	ChallengeTideStart = true,
	ChallengeTideComplete = true,
} :: { [string]: boolean }

local listeners: { Listener } = {}

function GameEvents.On(listener: Listener)
	table.insert(listeners, listener)
end

function GameEvents.Fire(player: Player, name: string, amount: number, context: Context?)
	local payload: Context = context or {}
	for _, listener in listeners do
		local ok, err = pcall(function()
			listener(player, name, amount, payload)
		end)
		if not ok then
			warn(`[GameEvents] listener failed on "{name}": {err}`)
		end
	end
end

return GameEvents
