--!strict
-- Shared type definitions. No runtime logic lives here.

-- "Secret" (2026-12-18) sits above Mythic: one meme-nod species per water (reports/Mutation stacking and roster expansion.md).
export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"
-- "Thermal" is the Ember Grotto (volcanic vents; was the Hot Springs), the third biome (plan 3.2), opened by a Tide Reset (3.1).
export type Biome = "Freshwater" | "Saltwater" | "Thermal"
export type MutationId = "Normal" | "Albino" | "Golden" | "Bioluminescent" | "StormCharged" | "VoidTouched"
export type WeatherId = "Clear" | "Rain" | "Storm"

-- One caught creature. `weight` is the source of truth; the weight ratio
-- (weight / species.baseWeight) drives model scale and income.
export type CreatureInstance = {
	uid: string,
	speciesId: string,
	weight: number,
	-- The primary mutation: the highest-multiplier one in `mutations` ("Normal" when none).
	-- Kept so code that shows one badge or one tint still works.
	mutation: MutationId,
	-- Every mutation the creature carries, rarest first, no duplicates, never "Normal"
	-- (stacking, 2026-12-18). nil on saves from before stacking: read it through
	-- Mutations.ListOf(creature), which falls back to { mutation }.
	mutations: { MutationId }?,
	colossal: boolean,
	caughtAt: number,
	locked: boolean?,
	-- Kept through a Tide Reset by the Keepsake Tank (Prestige.Shop): a trophy that stays
	-- locked, earns nothing and can't be placed or sold (it would otherwise carry a run's
	-- income into the next one: tools/sim/prestige.luau). Show Off still works.
	keepsake: boolean?,
	-- Given by an admin or QA command (DevService GrantCreature), not caught. Its sales and pond
	-- income still pay Gold but never count as earned: no Gold Earned board, no Tide Pearls
	-- (2026-12-18 audit, P1-4; DataService.AddGold's countsAsEarned).
	granted: boolean?,
}

export type RodState = {
	stars: number,
	shards: number,
}

-- One active daily quest (definition lives in Config/Quests.luau).
export type QuestProgress = {
	id: string,
	progress: number,
	goal: number,
	baseline: number,
	done: boolean,
}

-- A quest as shown in the HUD.
export type QuestView = {
	id: string,
	kind: string, -- "Guide" | "Daily"
	title: string,
	progress: number,
	goal: number,
	done: boolean,
	reward: string,
}

-- One row of the Server Best Catches board.
export type BestCatch = {
	userId: number,
	name: string,
	speciesId: string,
	weight: number,
	mutation: MutationId,
	mutations: { MutationId }?, -- every mutation, rarest first (Mutations.ListOf)
}

export type DailyState = {
	streak: number,
	lastClaimAt: number,
	ladderVersion: number?, -- Phase 2.6: nil = version 1 (0-7 streak that wrapped and reset)
}

export type DailyRewardPreview = {
	day: number,
	gold: number,
	baitId: string?,
	baitAmount: number?,
	freeRodPull: boolean?,
	label: string,
	-- Phase 2.6: `day` is the ladder day (1, 2, ... never resets)
	week: number?,
	weekDay: number?, -- 1-7
	title: string?, -- e.g. "Captain's Chest" on day 7 of every week
	baits: { { id: string, amount: number } }?,
}

export type DailyView = {
	streak: number,
	canClaim: boolean,
	nextClaimAt: number,
	rewardPreview: { DailyRewardPreview },
	-- Phase 2.6: `streak` = ladder days claimed (never resets); rewardPreview = the next
	-- 7 ladder days, starting with the next claim.
	nextIn: number?, -- seconds until the next claim opens (0 when claimable)
	nextDay: number?, -- the ladder day the next claim pays
	goldMultiplier: number?, -- live Gold multiplier applied on claim (1 = none)
}

export type IndexSpeciesStat = {
	count: number,
	bestWeight: number,
	mutations: { [string]: boolean },
	colossal: boolean?, -- Phase 2.1: a Colossal of this species was caught (nil = never)
}

export type TitleState = { owned: { [string]: boolean }, equipped: string }

export type IndexSpeciesView = {
	discovered: boolean,
	seen: boolean?, -- bit at least once (always true once discovered)
	count: number,
	bestWeight: number,
	mutations: { [string]: boolean },
	-- Phase 2.1 Mutation Index (Config/MutationIndex.luau)
	colossal: boolean?,
	cells: number?, -- filled mutation cells (0..MutationIndex.CellCount)
	tier: number?, -- 0 none, 1 Bronze, 2 Silver, 3 Gold
}

-- Phase 2.1: the species x mutation grid as a whole.
export type MutationIndexView = {
	cells: number,
	totalCells: number,
	colossal: number, -- species with a Colossal mark
	bronze: number, -- species at Bronze or better
	silver: number,
	gold: number,
	gridLuck: number, -- permanent Luck from tiers (before the cap)
	milestoneLuck: number, -- permanent Luck from the discovery milestones
	luckCap: number,
	title: string?, -- highest title earned
	nextTitle: string?,
	nextTitleDescription: string?,
	nextTitleProgress: number,
	nextTitleGoal: number,
}

export type IndexMilestoneRewardView = {
	gold: number,
	baitId: string?,
	baitCount: number?,
	luckBonus: number,
	freeRodPull: boolean?,
	baits: { { baitId: string, count: number } }?, -- every bait it pays (baitId + bonus baits)
	titleId: string?, -- the title it unlocks (Config/Titles)
}

-- One Config/Titles entry as the owning client sees it.
export type TitleView = {
	id: string,
	progress: number,
	goal: number,
	earned: boolean, -- rule met: claimable if not owned
	owned: boolean,
}

export type IndexMilestoneView = {
	id: string,
	title: string,
	description: string,
	progress: number,
	goal: number,
	completed: boolean,
	claimed: boolean,
	reward: IndexMilestoneRewardView,
}

export type IndexView = {
	discoveredCount: number,
	totalSpecies: number,
	permanentLuck: number,
	species: { [string]: IndexSpeciesView },
	milestones: { IndexMilestoneView },
	grid: MutationIndexView?, -- Phase 2.1
	titles: { TitleView }?, -- Config/Titles order
	equippedTitle: string?, -- "" or nil = none worn
}

export type PlayerSettings = {
	masterVolume: number,
	sfxVolume: number,
	ambienceVolume: number,
	sfxEnabled: boolean,
	ambienceEnabled: boolean,
	reducedMotion: boolean,
	floatingGold: boolean,
	waypointBeam: boolean,
	rareBanners: boolean,
	lowVfx: boolean,
}

-- Phase 2.4: Friend Referral System state (ReferralService).
export type ReferralState = {
	referredBy: number, -- inviter's UserId from GetJoinData().ReferredByPlayerId; 0 = not referred
	inviteeRewarded: boolean, -- this account's one-time invitee reward was paid
	inviterRewards: number, -- referral rewards collected as an inviter (capped, Social.Referral)
	credited: { [string]: boolean }, -- invitee UserIds (as strings) already paid out to this inviter
	-- the inviter's credit for this account was queued in the pending mailbox (or the inviter was
	-- capped); set only after that DataStore write succeeds, so a failure is retried (audit P1-4)
	inviterCredited: boolean,
}

-- Phase 2.5: Experience Notifications opt-in state (NotificationService).
export type NotifyState = {
	promptedAt: number, -- os.time() the opt-in card was last shown; 0 = never
}

-- Phase 3.1: "Tide Reset" prestige (Config/Prestige.luau, PrestigeService).
export type PrestigeState = {
	level: number, -- Tide level = resets done
	currency: number, -- unspent Tide Pearls
	lifetimeSinceReset: number, -- Gold earned (every source) since the last reset; prices the next one
	upgrades: { [string]: number }, -- Prestige.Upgrades id -> level bought
	shop: { [string]: number }, -- Prestige.Shop (Tidekeeper's Exchange) id -> level / times bought
	toggles: { [string]: boolean }, -- Prestige.Shop toggle items switched off (false) or on
	totalCurrencyEarned: number, -- every Pearl ever awarded (spent or not)
	lastResetAt: number, -- os.time() of the last reset; 0 = never
}

-- What the owning client receives as `snapshot.prestige` (state + derived values).
export type PrestigeView = {
	level: number,
	currency: number,
	lifetimeSinceReset: number,
	upgrades: { [string]: number },
	shop: { [string]: number },
	toggles: { [string]: boolean },
	totalCurrencyEarned: number,
	pending: number, -- Pearls a reset would pay right now
	canReset: boolean, -- the requirement is met (the server re-checks on the request)
	requirement: string, -- plain-words requirement
	nextPearlAt: number, -- lifetimeSinceReset at which `pending` goes up by one
	challenge: ChallengeState?, -- F6 Challenge Tide of the current run (ruleId "" = none)
}

-- Phase 3.3: cosmetic choices. The rod skin is only worn while the player is
-- entitled to it (pass owned / Club active); the choice itself persists.
export type CosmeticsState = {
	rodSkin: string, -- Monetization.RodSkins key; "" = none
}

-- Phase 3.3: Angler's Club bookkeeping.
export type ClubState = {
	lastBaitDay: number, -- UTC day number (os.time() // 86400) of the last daily bait; 0 = never
}

-- Bait Merchant bundles bought in rotation `rotationId` (os.time() // rotation seconds).
export type MerchantState = { rotationId: number, bought: number }
-- Bait Crate stock: crates opened in Merchant rotation `rotationId` (Baits.Crate.StockPerRotation).
export type CrateState = { rotationId: number, opened: number }

-- Phase 3.3: the last offline payout, so a rewarded ad can pay it once more.
export type LastOfflineState = {
	gold: number,
	at: number, -- os.time() of the payout; 0 = none
	doubled: boolean,
}

-- Retention build (2026-12-19, research_notes "Reel It In retention build plan" section 2).
-- Step 0 lands these shapes with neutral defaults; each feature group fills its own service.

-- F1 (Group A): social prompts the player answered (SocialAction remote). Never rewarded.
export type PromptState = {
	favoriteAskedAt: number, -- os.time() the favorite card was answered; 0 = never asked
	favoriteResult: string, -- last favorite answer ("" = none): card answer, then Roblox's prompt result
	shareCount: number, -- captures shared (ShareResult "Shared"), lifetime
}

-- F3 (Group C): Angler's Logbook, a free weekly goal board on a 4-week season.
export type LogbookState = {
	season: number, -- season number the stamps belong to (0 = none yet)
	stamps: number, -- stamps earned this season
	pagesClaimed: number, -- pages already paid out this season
	week: number, -- week number the `weekly` goals were rolled for (0 = none yet)
	weekly: { QuestProgress }, -- this week's goals
	-- Season cosmetic pieces earned on Logbook pages (Config/Logbook Cosmetics ids), kept across
	-- seasons. Group C, optional so Step 0 saves load; LogbookService repairs it on load.
	cosmetics: { [string]: boolean }?,
	-- Worn gear style per kind (Config/GearStyles: "Bobber" | "Line" | "PondTrim" -> style id);
	-- missing = the default look. Optional (integration 2026-12-19); LogbookService repairs it.
	equipped: { [string]: string }?,
}

-- What the owning client receives as `snapshot.logbook`. DataService sends the state with an
-- empty `weekly`; LogbookService (Group C) replaces it with the full view.
export type LogbookView = {
	season: number,
	seasonEndsAt: number?, -- os.time() the season ends
	week: number,
	weekEndsAt: number?, -- os.time() the week's goals reroll
	stamps: number,
	pagesClaimed: number,
	weekly: { QuestView },
	cosmetics: { string }?, -- owned season cosmetic ids, sorted (Group C)
	equipped: { [string]: string }?, -- worn gear style per kind (Config/GearStyles)
}

-- F5 (Group C): one Expedition chain's progress.
export type ExpeditionProgress = {
	step: number, -- the step being worked on (1-based); past the last step = finished
	progress: number, -- progress on that step
}
export type ExpeditionState = { [string]: ExpeditionProgress } -- chainId -> progress

-- F5 (Group C): Secret bad-luck protection, validated casts per water since the last Secret bite.
export type SecretPityState = { [Biome]: number }

-- F6 (Group C): the Challenge Tide rule the current run is under.
export type ChallengeState = {
	ruleId: string, -- Prestige.ChallengeTides rule id; "" = no challenge
	startedAt: number, -- os.time() the rule was chosen; 0 = none
}

-- What a Challenge Tide rule can refuse (PrestigeService.ChallengeAllows): a bait, a rod or a water.
export type ChallengeKind = "Bait" | "Rod" | "Biome"

-- What the Store needs from the snapshot (MonetizationService). Prices and items
-- come from the GetStore remote; this is the small, frequently-changing part.
export type StoreView = {
	rodSkin: string, -- worn now ("" = none)
	ownedSkins: { [string]: boolean },
	ownedKeys: { [string]: boolean }, -- passes owned + "AnglersClub" while subscribed
	club: boolean,
	offlineDoubleGold: number, -- > 0 while an ad can double the last offline payout
	offlineDoubleEndsIn: number, -- seconds left on that offer
}

-- Persisted player data (DataStore). Slot maps use string keys because
-- DataStores and remotes both mangle sparse numeric keys.
export type Profile = {
	version: number,
	gold: number,
	slotsUnlocked: number,
	-- PondConfig.SlotLadderVersion the slot count was written for (nil = the 3-to-8 ladder; DataService
	-- migrates it, 2026-12-19)
	slotLadder: number?,
	creatures: { [string]: CreatureInstance },
	pond: { [string]: string },
	nextUid: number,
	rods: { [string]: RodState },
	equippedRod: string,
	baits: { [string]: number },
	equippedBait: string,
	-- rod / rodLegendary / rodMythic = Gold rod pulls (free pulls too) since the last Epic+ /
	-- Legendary+ / Mythic (Rods.PityTiers, 2026-12-19); robuxRod = Robux shrine pulls since the last
	-- Epic+, its own counter so the two never share pity (audit P0-4); bait = crates since the last
	-- Epic-or-better bait
	pity: { rod: number, rodLegendary: number, rodMythic: number, bait: number, robuxRod: number },
	-- Rod pulls paid for with Gold; prices the next pull (Rods.GetPullCost). Free and
	-- Robux pulls don't count.
	rodPullsBought: number,
	stats: { catches: number, heaviestKg: number, goldEarned: number, mythicsCaught: number },
	discovered: { [string]: boolean },
	lastBlessAt: number,
	lastSeen: number,
	purchases: { string },
	-- `counts` = lifetime totals per gameplay event; the guide chain reads them, so
	-- anything a player did before a guide step unlocked still counts toward it.
	quests: { day: number, daily: { QuestProgress }, step: number, counts: { [string]: number } },
	daily: DailyState,
	indexStats: { [string]: IndexSpeciesStat },
	claimedIndexRewards: { [string]: boolean },
	-- Species that bit at least once but were never landed (Fish Index "Seen" state).
	seen: { [string]: boolean },
	-- Index titles (Config/Titles): claimed ids and the one worn ("" = none).
	titles: TitleState,
	settings: PlayerSettings,
	-- Phase 2.4/2.5
	referral: ReferralState,
	notify: NotifyState,
	-- Phase 3.1
	prestige: PrestigeState,
	-- Phase 3.3 (MonetizationService)
	cosmetics: CosmeticsState,
	club: ClubState,
	lastOffline: LastOfflineState,
	-- Bait Merchant stock bought in the current rotation (GachaService). Persisted, not kept in
	-- server memory, so changing server cannot reset the per-rotation cap that is the real
	-- throttle on the chase baits.
	merchant: MerchantState,
	crate: CrateState,
	-- Retention build (2026-12-19); reconciled field by field in DataService
	prompts: PromptState, -- F1
	logbook: LogbookState, -- F3
	expeditions: ExpeditionState, -- F5
	secretPity: SecretPityState, -- F5
	challenge: ChallengeState, -- F6 (sent to the client as snapshot.prestige.challenge)
}

-- What the owning client receives over StateSync (profile + derived values).
export type Snapshot = {
	gold: number,
	slotsUnlocked: number,
	creatures: { [string]: CreatureInstance },
	pond: { [string]: string },
	rods: { [string]: RodState },
	equippedRod: string,
	baits: { [string]: number },
	equippedBait: string,
	pity: { rod: number, rodLegendary: number?, rodMythic: number?, bait: number, robuxRod: number? },
	crate: CrateState, -- crate stock left this rotation: Baits.Crate.StockPerRotation - opened
	rodPullsBought: number, -- price the shop shows: Rods.GetPullCost / Rods.GetMultiCost of this
	stats: { catches: number, heaviestKg: number, goldEarned: number, mythicsCaught: number },
	discovered: { [string]: boolean },
	settings: PlayerSettings,
	-- Added by PondService
	plot: number,
	maxSlots: number,
	backpackCap: number,
	incomeTotal: number,
	incomePerSlot: { [string]: number },
	luckBuffRemaining: number,
	blessCooldownRemaining: number,
	starfallRemaining: number,
	-- Added by QuestService
	quests: { QuestView },
	questResetIn: number,
	-- Added by DailyRewardService
	daily: DailyView?,
	-- Added by IndexService
	index: IndexView?,
	-- Added by PrestigeService (Phase 3.1)
	prestige: PrestigeView?,
	-- Added by MonetizationService (Phase 3.3)
	store: StoreView?,
	-- Retention build (2026-12-19): sent by DataService; nil only from an older server
	prompts: PromptState?, -- F1
	logbook: LogbookView?, -- F3 (LogbookService replaces DataService's state-only view)
	expeditions: ExpeditionState?, -- F5
	secretPity: SecretPityState?, -- F5
}

-- All-time leaderboards (LeaderboardService). `value` is in display units:
-- kg for "heaviest", Gold for "richest", a count for "mythics".
export type LeaderboardBoardKey = "heaviest" | "richest" | "mythics"

export type LeaderboardEntry = {
	rank: number,
	userId: number,
	name: string,
	value: number,
}

export type PondFish = {
	slot: number,
	uid: string,
	speciesId: string,
	weight: number,
	mutation: MutationId,
	mutations: { MutationId }?, -- every mutation, rarest first (Mutations.ListOf)
	colossal: boolean,
	goldPerSec: number,
}

-- Public pond state replicated to every client for visuals + inspection cards.
export type PondSnapshot = {
	plot: number,
	ownerUserId: number,
	ownerName: string,
	maxSlots: number,
	total: number,
	starfallRemaining: number,
	goldAura: boolean,
	fish: { PondFish },
}

return {}
