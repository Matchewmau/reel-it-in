--!strict
-- Shared type definitions. No runtime logic lives here.

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
export type Biome = "Freshwater" | "Saltwater"
export type MutationId = "Normal" | "Albino" | "Golden" | "Bioluminescent" | "StormCharged" | "VoidTouched"
export type WeatherId = "Clear" | "Rain" | "Storm"

-- One caught creature. `weight` is the source of truth; the weight ratio
-- (weight / species.baseWeight) drives model scale and income.
export type CreatureInstance = {
	uid: string,
	speciesId: string,
	weight: number,
	mutation: MutationId,
	colossal: boolean,
	caughtAt: number,
	locked: boolean?,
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
}

export type DailyState = {
	streak: number,
	lastClaimAt: number,
}

export type DailyRewardPreview = {
	day: number,
	gold: number,
	baitId: string?,
	baitAmount: number?,
	freeRodPull: boolean?,
	label: string,
}

export type DailyView = {
	streak: number,
	canClaim: boolean,
	nextClaimAt: number,
	rewardPreview: { DailyRewardPreview },
}

export type IndexSpeciesStat = {
	count: number,
	bestWeight: number,
	mutations: { [string]: boolean },
}

export type IndexSpeciesView = {
	discovered: boolean,
	count: number,
	bestWeight: number,
	mutations: { [string]: boolean },
}

export type IndexMilestoneRewardView = {
	gold: number,
	baitId: string?,
	baitCount: number?,
	luckBonus: number,
	freeRodPull: boolean?,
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
}

-- Phase 2.5: Experience Notifications opt-in state (NotificationService).
export type NotifyState = {
	promptedAt: number, -- os.time() the opt-in card was last shown; 0 = never
}

-- Persisted player data (DataStore). Slot maps use string keys because
-- DataStores and remotes both mangle sparse numeric keys.
export type Profile = {
	version: number,
	gold: number,
	slotsUnlocked: number,
	creatures: { [string]: CreatureInstance },
	pond: { [string]: string },
	nextUid: number,
	rods: { [string]: RodState },
	equippedRod: string,
	baits: { [string]: number },
	equippedBait: string,
	pity: { rod: number },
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
	settings: PlayerSettings,
	-- Phase 2.4/2.5
	referral: ReferralState,
	notify: NotifyState,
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
	pity: { rod: number },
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
