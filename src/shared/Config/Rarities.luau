--!strict
-- Rarity tiers shared by creatures and rods (GDD §4), plus the reeling
-- minigame difficulty each tier produces.

local Types = require(script.Parent.Parent.Types)

type Rarity = Types.Rarity

export type ReelDifficulty = {
	zoneSize: number, -- player catch-zone width as a fraction of the bar
	fishSpeed: number, -- max fish travel speed, bar-lengths per second
	retargetMin: number, -- seconds between fish direction changes
	retargetMax: number,
	dashChance: number, -- chance a retarget is a fast dash
	thrash: number, -- jitter amplitude (bar fraction), 0 = none
	gainRate: number, -- catch progress per second while the fish is in the zone
	drainRate: number, -- catch progress lost per second while it is not
	startProgress: number,
}

export type RarityInfo = {
	id: Rarity,
	order: number,
	dropWeight: number, -- base drop rate in percent
	goldMin: number, -- base gold/sec band for species of this tier (Creatures baseGold, before incomeScale)
	goldMax: number,
	-- Pond income multiplier for every species of this tier (Creatures.BaseIncome), 2026-12-19.
	-- baseGold and the bands keep their design values; this is the one knob for a tier's pay.
	incomeScale: number,
	luckScaling: number, -- weight is multiplied by luck ^ luckScaling
	color: Color3,
	hasAura: boolean,
	announce: boolean, -- server-wide catch announcement
	-- Counts toward the completion goals: the Fish Index milestones that share the roster
	-- (DiscoverHalf / DiscoverMost / CompleteAll / the water Masters) and the Mutation Index
	-- grid Luck and "all species" titles. False for Secret: a 1-in-5,000 fish must never gate
	-- the capstone, so Secrets have their own milestone (IndexRewards "SecretKeeper").
	countsForCompletion: boolean,
	reel: ReelDifficulty,
}

local Rarities = {}

Rarities.MaxZoneSize = 0.72 -- cap after rod barSizeBonus and the beginner assist (was 0.6)

-- Forgiving first reels (improvement plan 1.2). Stardew Valley's designer has said
-- its fishing minigame "starts out too hard", and on Roblox the players who leave
-- in their first 60-180 s are the costliest bounce. A new player's first catches
-- get a wider catch zone while they learn hold / release; the bonus tapers to 0
-- so tier difficulty and rod barSizeBonus still carry the long game. Only landed
-- catches use it up: a player who keeps losing fish keeps the full help.
-- The bonus adds to the rod's barSizeBonus (not multiplied), and the result is
-- still capped by MaxZoneSize. Starter rod: Common 0.38 -> 0.57 on catch 1,
-- Mythic 0.20 -> 0.30, Secret 0.18 -> 0.27. MinReelTime (the anti-cheat floor) does not depend on the
-- zone, so the assist does not loosen validation.
Rarities.BeginnerAssist = {
	Catches = 10, -- lifetime catches the assist covers
	ZoneBonus = 0.5, -- +50% zone width on the first reel, falling linearly to 0 at `Catches`
}

-- Keep the bait on a lost fish (improvement plan 1.2): a Failed / Expired /
-- TimedOut reel refunds the bait unit spent on the cast, so only the fish is lost.
-- Capped by bait rarity because the Bite event reveals the hooked species: if
-- every bait came back, a player could deliberately lose every bite that is not
-- a Mythic and re-use one Starlight Roe (a Legendary-or-better floor) or Glowing Firefly forever.
-- Common baits (Earthworm, Krill Paste: 5 Gold each) carry no such value, and they
-- are what new players fish with. Set to "Mythic" to refund every bait. A cast
-- cancelled before the bite always refunds (nothing has been revealed yet).
-- (A typed local: a union-typed table field would widen to string. Read it
-- through Rarities.RefundsLostFishBait.)
local LOST_FISH_REFUND_MAX_BAIT: Rarity = "Common"

-- Secret (2026-12-18) sits above Mythic. Leave room after it: Fisch (Divine Secret) and
-- Fish It (Forgotten) both later added one more tier on top (reports/Mutation stacking and
-- roster expansion.md). Rods and baits stop at Mythic: code that walks this list must cope
-- with a tier that has no rod or bait (Rods.RollPull and Baits only use tiers they hold).
local ORDER: { Rarity } = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }
Rarities.Order = ORDER

-- Tier income scale (incomeScale, 2026-12-19). The owner fixed the rod pull at a flat 35M with a
-- hard 200-pull Mythic pity, so the Mythic rod costs at most ~7B Gold of pulls. At the old pay a
-- guided player banked that in ~3.6 h (tools/sim/longhorizon.luau, 14-slot ladder, half of income
-- to pulls once the next slot is far). Pond income is what has to give, and it is cut where it
-- grows: the Epic-and-up fish that fill a pond from hour ~1. Common and Uncommon keep their pay, so
-- the first session (the guide, slots 5-8) runs on the same numbers as before; Rare x0.7, Epic
-- x0.37, Legendary / Mythic / Secret x0.16. Each tier still pays more than every fish of the tier
-- below at the same weight (top Rare 43 < bottom Epic 44, top Epic 89 < bottom Legendary 96).
-- Measured (longhorizon.luau --strict, seeds 1-3): research_notes/Build/economy_retune_owner.md.
Rarities.Info = {
	Common = {
		id = "Common",
		order = 1,
		dropWeight = 52.0,
		goldMin = 2,
		goldMax = 5,
		incomeScale = 1, -- 2026-12-19: unchanged
		luckScaling = 0,
		color = Color3.fromRGB(205, 208, 214),
		hasAura = false,
		announce = false,
		countsForCompletion = true,
		reel = {
			zoneSize = 0.38, -- was 0.34
			fishSpeed = 0.35,
			retargetMin = 1.2,
			retargetMax = 2.0,
			dashChance = 0,
			thrash = 0,
			gainRate = 0.30,
			drainRate = 0.12,
			startProgress = 0.35,
		},
	},
	Uncommon = {
		id = "Uncommon",
		order = 2,
		dropWeight = 28.0,
		goldMin = 8,
		goldMax = 18,
		incomeScale = 1, -- 2026-12-19: unchanged
		luckScaling = 0.25,
		color = Color3.fromRGB(88, 212, 96), -- was 64,156,255 (blue): UI redesign restores the green-blue-purple-orange ladder
		hasAura = false,
		announce = false,
		countsForCompletion = true,
		reel = {
			zoneSize = 0.34, -- was 0.30
			fishSpeed = 0.5,
			retargetMin = 1.0,
			retargetMax = 1.8,
			dashChance = 0,
			thrash = 0,
			gainRate = 0.26,
			drainRate = 0.15,
			startProgress = 0.35,
		},
	},
	Rare = {
		id = "Rare",
		order = 3,
		dropWeight = 13.0,
		goldMin = 30,
		goldMax = 65,
		incomeScale = 0.7, -- 2026-12-19: pays 21-43 Gold/s at 1x weight (was 30-62)
		luckScaling = 0.6,
		color = Color3.fromRGB(56, 150, 255), -- was 72,214,104 (green): see Uncommon
		hasAura = false,
		announce = false,
		countsForCompletion = true,
		reel = {
			zoneSize = 0.30, -- was 0.26
			fishSpeed = 0.7,
			retargetMin = 0.8,
			retargetMax = 1.5,
			dashChance = 0.15,
			thrash = 0,
			gainRate = 0.22,
			drainRate = 0.18,
			startProgress = 0.35,
		},
	},
	Epic = {
		id = "Epic",
		order = 4,
		dropWeight = 5.0,
		goldMin = 120,
		goldMax = 250,
		incomeScale = 0.37, -- 2026-12-19: 44-89 (was 120-240)
		luckScaling = 1,
		color = Color3.fromRGB(178, 92, 255),
		hasAura = true,
		announce = false,
		countsForCompletion = true,
		reel = {
			zoneSize = 0.26, -- was 0.22
			fishSpeed = 0.95,
			retargetMin = 0.6,
			retargetMax = 1.2,
			dashChance = 0.3,
			thrash = 0.015,
			gainRate = 0.19,
			drainRate = 0.21,
			startProgress = 0.35,
		},
	},
	Legendary = {
		id = "Legendary",
		order = 5,
		dropWeight = 1.7,
		goldMin = 500,
		goldMax = 1200,
		incomeScale = 0.16, -- 2026-12-19: 96-184 (was 600-1150)
		luckScaling = 1,
		color = Color3.fromRGB(255, 150, 36), -- was 255,176,46: moved toward orange, away from Gold-currency yellow
		hasAura = true,
		announce = true,
		countsForCompletion = true,
		reel = {
			zoneSize = 0.22, -- was 0.18
			fishSpeed = 1.2,
			retargetMin = 0.45,
			retargetMax = 1.0,
			dashChance = 0.4,
			thrash = 0.025,
			gainRate = 0.16,
			drainRate = 0.24,
			startProgress = 0.35,
		},
	},
	Mythic = {
		id = "Mythic",
		order = 6,
		dropWeight = 0.3,
		goldMin = 2500,
		goldMax = 6000,
		incomeScale = 0.16, -- 2026-12-19: 416-832 (was 2600-5200)
		luckScaling = 1,
		color = Color3.fromRGB(255, 70, 170), -- was 255,72,88: red is reserved for alerts (Coral); Mythic is rose-magenta
		hasAura = true,
		announce = true,
		countsForCompletion = true,
		reel = {
			-- Boss-style tug-of-war: long fight, punishing drain.
			zoneSize = 0.20, -- was 0.16
			fishSpeed = 1.4,
			retargetMin = 0.35,
			retargetMax = 0.9,
			dashChance = 0.5,
			thrash = 0.035,
			gainRate = 0.13,
			drainRate = 0.26,
			startProgress = 0.4,
		},
	},
	Secret = {
		-- One condition-flavoured meme-nod species per water (reports/Mutation stacking and roster
		-- expansion.md, research_notes/.../roster_secret_meme.md). Fisch and Fish It run Secrets at
		-- 1 in 10k to 1 in millions, but they are built on fast or AFK casting; Reel It In has a skill
		-- reel and a MinReelTime floor, so the research suggests dropWeight 0.01-0.03 (1 in 3,300 to
		-- 1 in 10,000 base casts, 10-30x rarer than Mythic). 0.02 = about 1 in 5,000 base casts, 15x
		-- rarer than Mythic. [PLACEHOLDER, not sourced: the sims model it, live data must tune it.]
		id = "Secret",
		order = 7,
		dropWeight = 0.02,
		goldMin = 12000,
		goldMax = 30000,
		incomeScale = 0.16, -- 2026-12-19: 2,560-3,520 (was 16k-22k)
		luckScaling = 1,
		-- Spectral aquamarine (hue ~167): off every rarity hue, off red (Coral alerts), the Gold
		-- yellow, Mythic's rose-magenta and its rainbow rim (a rainbow reads as a *mutation* in the
		-- genre), Bioluminescent's glow cyan (62,234,255), Pearl's prestige cyan and Void-Touched's
		-- dark violet. The UI adds a monochrome "glitch" scanline rim (Kit.SecretRim) instead of
		-- Mythic's rotating rainbow; the name and a 7th pip carry the tier too.
		color = Color3.fromRGB(30, 236, 190),
		hasAura = true,
		announce = true,
		countsForCompletion = false, -- own milestone, never part of CompleteAll (see RarityInfo)
		reel = {
			-- One step past Mythic on every axis, as Fisch's Secrets fight harder (research: low
			-- progress speed). gainRate 0.12 makes MinReelTime 5.0 s (Mythic 4.6 s), so the
			-- anti-cheat floor and the Perfect window move with it.
			zoneSize = 0.18,
			fishSpeed = 1.55,
			retargetMin = 0.3,
			retargetMax = 0.8,
			dashChance = 0.55, -- ReelProfiles.MaxDashChance (0.6) still caps a darting Secret
			thrash = 0.04,
			gainRate = 0.12,
			drainRate = 0.28,
			startProgress = 0.4,
		},
	},
} :: { [Rarity]: RarityInfo }

-- Use Get("Epic") rather than Info.Epic: the analyzer rejects literal/dot access
-- on maps keyed by a string-literal union.
function Rarities.Get(rarity: Rarity): RarityInfo
	return Rarities.Info[rarity]
end

function Rarities.IsAtLeast(rarity: Rarity, minimum: Rarity): boolean
	return Rarities.Info[rarity].order >= Rarities.Info[minimum].order
end

-- True when species of this rarity count toward the roster-wide completion goals (see
-- RarityInfo.countsForCompletion).
function Rarities.CountsForCompletion(rarity: Rarity): boolean
	local info: RarityInfo? = Rarities.Info[rarity]
	return info ~= nil and info.countsForCompletion
end

-- Extra catch-zone width (fraction, added to the rod's barSizeBonus) for a player
-- with `catches` lifetime catches. See BeginnerAssist.
function Rarities.BeginnerZoneBonus(catches: number): number
	local cfg = Rarities.BeginnerAssist
	if catches >= cfg.Catches then
		return 0
	end
	return cfg.ZoneBonus * (1 - math.max(catches, 0) / cfg.Catches)
end

-- Catches that lock themselves on landing, so a bulk sell, an auto-sell on a full backpack or
-- a mis-tap never throws away a rare fish (2026-12-15, owner request; not in the GDD). The
-- player can still unlock any of them by hand (Backpack > Unlock). Only new catches: fish
-- already in a backpack keep their lock state.
Rarities.AutoLock = {
	MinRarity = "Epic" :: Rarity, -- Epic, Legendary, Mythic, Secret
	Colossal = true, -- every Colossal catch, whatever its rarity
}

-- True when a fresh catch of this rarity / size locks itself (see AutoLock).
function Rarities.AutoLocks(rarity: Rarity, colossal: boolean?): boolean
	return Rarities.IsAtLeast(rarity, Rarities.AutoLock.MinRarity) or (Rarities.AutoLock.Colossal and colossal == true)
end

-- True when a bait of this rarity is given back after a lost fish.
function Rarities.RefundsLostFishBait(baitRarity: Rarity): boolean
	return Rarities.IsAtLeast(LOST_FISH_REFUND_MAX_BAIT, baitRarity)
end

-- Shortest time a perfect player could land a fish of this difficulty.
-- The server uses this to reject impossible "instant win" reports (with a 0.85x
-- latency allowance), and as the floor for a Perfect claim with no allowance
-- (Config/ReelMastery.Perfect). Movement personalities (Config/ReelProfiles) never
-- change gainRate or startProgress, so they never move it.
function Rarities.MinReelTime(reel: ReelDifficulty): number
	return (1 - reel.startProgress) / reel.gainRate
end

return Rarities
