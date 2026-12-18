--!strict
-- The cast -> bite -> reel -> catch loop.
--
-- Authority model:
--   * Every roll (rarity, species, weight, mutation) happens here, at cast time,
--     on the server's RNG. The client is never asked what it caught.
--   * The reeling minigame runs on the client for responsiveness. The server
--     owns the session and validates the reported result: the cast must exist,
--     be in the Biting state, be reported once, and a "success" can't arrive
--     faster than a perfect player could physically fill the bar.
--   * A "Perfect" (the fish never left the zone, plan 2.2) is a client claim too:
--     it is honoured only on a valid catch whose reel time fits a never-left-the-
--     zone reel, settle included (Config/ReelMastery.PerfectWindow), and it pays a small, capped weight
--     bump. The combo of consecutive Perfects lives in server memory.
--
-- Retention build hooks (Step 0, 2026-12-19). Each returns a neutral value until its group
-- fills it, so feature groups never edit this file:
--   * ShoalService.BiteDelayScale(player, zoneName) scales the bite delay (F4, Group A)
--   * ExpeditionService.SecretPityReady(player, biome) -> RollFactors.secretPityReady (F5, Group C)
--   * the Challenge Tide gate (F6, Group C): PrestigeService registers its ChallengeAllows with
--     FishingService.SetChallengeGate (PrestigeService requires this module, so the call cannot
--     go the other way); checked for the water, the rod and the bait at cast, and on rod equip
--   * GameEvents "SaltwaterCatch" after a validated catch in Saltwater (F2 guide step, Group B)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)
local PondConfig = require(Shared.Config.PondConfig)
local ReelProfiles = require(Shared.Config.ReelProfiles)
local ReelMastery = require(Shared.Config.ReelMastery)
local Prestige = require(Shared.Config.Prestige)
local Biomes = require(Shared.Config.Biomes)
local WeatherConfig = require(Shared.Config.Weather)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local IndexService = require(script.Parent.IndexService)
local WeatherService = require(script.Parent.WeatherService)
local SocialBonusService = require(script.Parent.SocialBonusService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local ShoalService = require(script.Parent.ShoalService) -- F4 bite-delay hook
local ExpeditionService = require(script.Parent.ExpeditionService) -- F5 Secret pity hook
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile
type Biome = Types.Biome
type MutationId = Types.MutationId
type CreatureInstance = Types.CreatureInstance
type WeatherId = Types.WeatherId
type ChallengeKind = Types.ChallengeKind

-- F6: (player, kind, id) -> (allowed, message?). PrestigeService.ChallengeAllows, once registered.
export type ChallengeGate = (player: Player, kind: ChallengeKind, id: string) -> (boolean, string?)

type Session = {
	id: number,
	state: "Waiting" | "Biting",
	creature: CreatureInstance,
	rarity: Types.Rarity, -- the hooked species' rarity, for analytics
	rodId: string, -- the rod that cast, for analytics
	biome: Biome, -- the water the cast was in
	zone: string?, -- the FishingZones part the cast was in (nil with no map)
	baitId: string?, -- the bait unit spent on this cast; cleared once it is refunded
	reel: Rarities.ReelDifficulty,
	motion: ReelProfiles.ReelMotion, -- the species' movement personality, as sent to the client
	biteAt: number, -- os.clock() when the bite fired
	expiresAt: number,
}

local BITE_DELAY_MIN = 2.0
local BITE_DELAY_MAX = 5.0
local FIRST_CATCH_BITE_MIN = 2.0 -- snappy first-60s hook for brand-new players
local FIRST_CATCH_BITE_MAX = 3.0
local MAX_REEL_TIME = 75 -- seconds a bite stays valid
local MIN_TIME_TOLERANCE = 0.85 -- latency allowance on the minimum reel time
local ZONE_PADDING = 6 -- studs of slack around fishing zone volumes
-- Seconds between ResetLine requests per player. Death and respawn reset without a request.
local RESET_LINE_RATE = 1
-- Shown when a Challenge Tide refuses something and its gate gave no message of its own.
local CHALLENGE_DEFAULT_MESSAGE = "Your Challenge Tide doesn't allow that."

local FishingService = {}

local rng = Random.new()
local sessions: { [Player]: Session } = {}
local combos: { [Player]: number } = {} -- consecutive validated Perfects (ReelMastery.Combo)
local nextSessionId = 0
-- F6 Challenge Tide gate; allows everything until PrestigeService registers ChallengeAllows.
local challengeGate: ChallengeGate = function(_player: Player, _kind: ChallengeKind, _id: string): (boolean, string?)
	return true, nil
end

-- Replicated to every client for rod / line / bobber visuals (FishingVisualController).
local function setFishingState(player: Player, state: "Idle" | "Waiting" | "Biting")
	player:SetAttribute("FishingState", state)
end

local function syncBaitAttribute(player: Player, profile: Profile)
	local equipped = profile.equippedBait
	player:SetAttribute("BaitId", if (profile.baits[equipped] or 0) > 0 then equipped else "")
end

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- Cast refusals carry a machine-readable `reason` (plus fix-it hints) so the
-- client can offer a one-tap fix instead of a dead end.
type CastBlockReason =
	"RateLimited"
	| "Loading"
	| "LineOut"
	| "BackpackFull"
	| "CantFish"
	| "NoZone"
	| "BaitMismatch"
	| "BiomeLocked"
	| "ChallengeRule"

local function castFail(reason: CastBlockReason, message: string, extra: { [string]: any }?): { [string]: any }
	local response: { [string]: any } = { ok = false, error = message, reason = reason }
	if extra then
		for key, value in extra do
			response[key] = value
		end
	end
	return response
end

-- Zones -----------------------------------------------------------------------------

-- Returns (biome, zonesExist, zoneName). Fishing zones are parts under
-- Workspace.Map.FishingZones carrying a "Biome" attribute; zoneName is that part's name.
local function getBiomeAt(position: Vector3): (Biome?, boolean, string?)
	local map = Workspace:FindFirstChild("Map")
	local zones = map and map:FindFirstChild("FishingZones")
	if not zones then
		return nil, false
	end
	local pad = Vector3.new(ZONE_PADDING, ZONE_PADDING, ZONE_PADDING)
	for _, zone in zones:GetChildren() do
		if zone:IsA("BasePart") then
			local localPos = zone.CFrame:PointToObjectSpace(position)
			local half = zone.Size / 2 + pad
			local inside = math.abs(localPos.X) <= half.X
				and math.abs(localPos.Y) <= half.Y
				and math.abs(localPos.Z) <= half.Z
			if inside then
				local biome: Biome? = Biomes.FromValue(zone:GetAttribute("Biome"))
				if biome then
					return biome, true, zone.Name
				end
			end
		end
	end
	return nil, true, nil
end

-- Bait ------------------------------------------------------------------------------

-- True when `a` is a better suggestion than `b`: a bait made for this biome beats
-- an any-water bait, then higher rarity, then more luck. (Chase baits are never
-- suggested at all: see suggestBait.)
local function isBetterSuggestion(a: Baits.BaitDef, b: Baits.BaitDef): boolean
	local aSpecific = a.biome ~= nil
	local bSpecific = b.biome ~= nil
	if aSpecific ~= bSpecific then
		return aSpecific
	end
	local aOrder = Rarities.Get(a.rarity).order
	local bOrder = Rarities.Get(b.rarity).order
	if aOrder ~= bOrder then
		return aOrder > bOrder
	end
	return a.luck > b.luck
end

-- The best owned bait that works in `biome`, or "" (bare hook) when none does. Chase baits
-- (Amethyst Lure, Phoenix Ember, Starlight Roe) are a deliberate choice, not a fix-it tap, so
-- they are never suggested: a player holding only those is offered the bare hook.
local function suggestBait(profile: Profile, biome: Biome): string
	local bestId = ""
	local bestDef: Baits.BaitDef? = nil
	for _, baitId in Baits.DisplayOrder do
		local def = Baits.Get(baitId)
		if
			def
			and not Baits.IsChaseBait(def)
			and (profile.baits[baitId] or 0) > 0
			and Baits.IsCompatible(baitId, biome)
		then
			if not bestDef or isBetterSuggestion(def, bestDef) then
				bestId = baitId
				bestDef = def
			end
		end
	end
	return bestId
end

-- Gives back the bait unit a cast spent (at most once per session). `anyRarity`
-- is for casts cancelled before the bite; a lost fish only refunds baits up to
-- the Rarities.RefundsLostFishBait ceiling (see the rationale there). Returns the refunded id.
local function refundBait(player: Player, session: Session, anyRarity: boolean): string?
	local baitId = session.baitId
	local def = if baitId then Baits.Get(baitId) else nil
	if not baitId or not def then
		return nil
	end
	if not anyRarity and not Rarities.RefundsLostFishBait(def.rarity) then
		return nil
	end
	local profile = DataService.Get(player)
	if not profile then
		return nil
	end
	session.baitId = nil
	profile.baits[baitId] = (profile.baits[baitId] or 0) + 1
	syncBaitAttribute(player, profile)
	DataService.MarkDirty(player)
	return baitId
end

-- Every bite ends in exactly one ReelResult, so reel success rates can be read per
-- rarity and rod (Caught / Failed / Expired / Rejected / TimedOut).
local function reportReel(player: Player, session: Session, outcome: string)
	GameEvents.Fire(player, "ReelResult", 1, {
		speciesId = session.creature.speciesId,
		rarity = session.rarity,
		rodId = session.rodId,
		outcome = outcome,
		biome = session.biome,
		zone = session.zone,
	})
end

-- A lost fish (Failed / Expired / TimedOut): report it and keep the bait.
-- Rejected (an impossible reel time) is reported directly and refunds nothing.
local function loseFish(player: Player, session: Session, outcome: "Failed" | "Expired" | "TimedOut"): string?
	combos[player] = nil -- a lost fish breaks the Perfect combo
	reportReel(player, session, outcome)
	return refundBait(player, session, false)
end

local function baitMismatchMessage(baitDef: Baits.BaitDef, biome: Biome, suggested: string): string
	local baitBiome = baitDef.biome or "matching water"
	local hint = if suggested == "" then ` You have no {biome} bait.` else ""
	return `{baitDef.name} only works in {baitBiome}!{hint}`
end

-- Waters and loadout ----------------------------------------------------------------

-- Phase 3.1: waters behind a Tide level (Prestige.BiomeUnlocks: the Ember Grotto at Tide 1).
local function isBiomeOpen(profile: Profile, biome: Biome): boolean
	return Prestige.IsBiomeUnlocked(Prestige.GetLevel(profile.prestige), biome)
end

local function biomeLockedMessage(biome: Biome): string
	return `This water opens at Tide level {Prestige.BiomeLevel(biome)}. Own {Prestige.Requirement.GoldSlots} pond slots, then do a Tide Reset.`
end

-- The rod a cast uses: the equipped one, or the starter if that is missing or unknown.
local function resolveRod(profile: Profile): (string, Rods.RodDef, Rods.RodStats, number)
	local rodId = profile.equippedRod
	local rodState = profile.rods[rodId]
	local rodDef = Rods.Get(rodId)
	if not rodState or not rodDef then
		rodId = Rods.Starter
		rodState = profile.rods[rodId]
		rodDef = Rods.Get(rodId)
	end
	assert(rodState and rodDef, "player has no usable rod")
	return rodId, rodDef, Rods.GetStats(rodId, rodState.stars), rodState.stars
end

-- The rarity roll context for a cast by `player` with `baitDef` (nil = bare hook): rod,
-- pond aura + Blessing, Index Luck, friends / party / ride-along Luck, the live-event
-- multiplier, the bait and the weather's Rare+ bonus. Used by Cast and by GetCatchOdds,
-- so the disclosed odds are the odds the roll uses. `biome` feeds the Secret bad-luck
-- protection (F5: ExpeditionService.SecretPityReady). Returns the context, the resolved
-- factors and the pond bonuses (the cast also needs their Weight bonus).
function FishingService.BuildRollContext(
	player: Player,
	profile: Profile,
	biome: Biome,
	baitDef: Baits.BaitDef?
): (
	Creatures.RarityRollContext,
	Creatures.RollFactors,
	PondService.FishingBonuses
)
	local _, _, rodStats = resolveRod(profile)
	local bonuses = PondService.GetFishingBonuses(player)
	local factors: Creatures.RollFactors = {
		rodLuck = rodStats.luck,
		pondLuckBonus = bonuses.luckBonus,
		indexLuckBonus = IndexService.GetPermanentLuckBonus(player),
		baitLuck = if baitDef then baitDef.luck else Baits.NoBaitLuck,
		rarityMultipliers = if baitDef then baitDef.rarityMultipliers else nil,
		minRarity = if baitDef then baitDef.minRarity else nil,
		floorTilt = if baitDef then baitDef.floorTilt else nil,
		socialLuck = SocialBonusService.GetLuckMultiplier(player),
		liveLuck = LiveConfigService.GetLuckMultiplier(),
		pondRarePlusBonus = bonuses.rarePlusBonus,
		weatherRarePlusBonus = WeatherService.GetRarePlusBonus(),
		secretPityReady = ExpeditionService.SecretPityReady(player, biome),
	}
	return Creatures.ComposeRollContext(factors), factors, bonuses
end

-- Catch odds disclosure -------------------------------------------------------------

-- "1.25" / "2" / "0.75": a multiplier without trailing zeros.
local function trimNumber(value: number): string
	local text = string.format("%.2f", value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text
end

local function percentText(fraction: number): string
	return trimNumber(fraction * 100) .. "%"
end

-- The named factors behind the odds, as display lines. Rod, bait and weather are always
-- listed; the others only while they change something.
local function describeModifiers(
	profile: Profile,
	factors: Creatures.RollFactors,
	baitDef: Baits.BaitDef?
): { { label: string, value: string } }
	local _, rodDef, _, stars = resolveRod(profile)
	local modifiers: { { label: string, value: string } } = {}
	table.insert(modifiers, { label = `Rod: {rodDef.name} ★{stars}`, value = `Luck ×{trimNumber(factors.rodLuck)}` })

	local baitParts = { `Luck ×{trimNumber(factors.baitLuck)}` }
	if factors.minRarity then
		table.insert(baitParts, `only {factors.minRarity} or better can bite`)
		if factors.floorTilt and factors.floorTilt > 0 then
			table.insert(baitParts, `rod Luck lifts the higher tiers (up to ×{trimNumber(Creatures.Floor.TiltCap)})`)
		end
	end
	if baitDef and baitDef.weightPowerMult and baitDef.weightPowerMult ~= 1 then
		table.insert(baitParts, `weight ×{trimNumber(baitDef.weightPowerMult)}`)
	end
	if baitDef and baitDef.mutationBonus and baitDef.mutationBonus > 0 then
		table.insert(baitParts, `mutations +{percentText(baitDef.mutationBonus)}`)
	end
	if baitDef and baitDef.fishSlow and baitDef.fishSlow > 0 then
		table.insert(baitParts, `fish {percentText(baitDef.fishSlow)} slower`)
	end
	if baitDef and baitDef.minWeightRatio then
		table.insert(baitParts, `minimum size ×{trimNumber(baitDef.minWeightRatio)}`)
	end
	if baitDef then
		-- Mutations the bait boosts or opens (the cast merges these with the rod's own).
		for _, mutationId: MutationId in Mutations.RollOrder do
			local factor = if baitDef.mutationAffinity then baitDef.mutationAffinity[mutationId] else nil
			local opens = baitDef.unlocksMutations ~= nil and baitDef.unlocksMutations[mutationId] == true
			local name = Mutations.Get(mutationId).name
			if factor and opens then
				table.insert(baitParts, `{name} ×{trimNumber(factor)} and open in any conditions`)
			elseif factor then
				table.insert(baitParts, `{name} ×{trimNumber(factor)}`)
			elseif opens then
				table.insert(baitParts, `{name} open in any conditions`)
			end
		end
	end
	if factors.rarityMultipliers then
		for _, rarity: Types.Rarity in Rarities.Order do
			local multiplier = factors.rarityMultipliers[rarity]
			if multiplier and multiplier ~= 1 then
				table.insert(baitParts, `{rarity} ×{trimNumber(multiplier)}`)
			end
		end
	end
	table.insert(modifiers, {
		label = if baitDef then `Bait: {baitDef.name}` else "Bait: bare hook",
		value = table.concat(baitParts, ", "),
	})

	local weatherId: WeatherId = WeatherService.GetWeather()
	table.insert(modifiers, {
		label = `Weather: {WeatherConfig.Get(weatherId).name}`,
		value = if factors.weatherRarePlusBonus ~= 0
			then `Rare+ +{percentText(factors.weatherRarePlusBonus)}`
			else "No change",
	})

	local pondParts: { string } = {}
	if factors.pondLuckBonus ~= 0 then
		table.insert(pondParts, `Luck +{percentText(factors.pondLuckBonus)}`)
	end
	if factors.pondRarePlusBonus ~= 0 then
		table.insert(pondParts, `Rare+ +{percentText(factors.pondRarePlusBonus)}`)
	end
	if #pondParts > 0 then
		table.insert(modifiers, { label = "Pond aura and Blessing", value = table.concat(pondParts, ", ") })
	end
	if factors.indexLuckBonus ~= 0 then
		table.insert(modifiers, { label = "Fish Index", value = `Luck +{percentText(factors.indexLuckBonus)}` })
	end
	if factors.socialLuck ~= 1 then
		table.insert(modifiers, { label = "Friends and party", value = `Luck ×{trimNumber(factors.socialLuck)}` })
	end
	if factors.liveLuck ~= 1 then
		table.insert(modifiers, { label = "Live event", value = `Luck ×{trimNumber(factors.liveLuck)}` })
	end
	return modifiers
end

-- GetCatchOdds(biome: string, baitId: string?)
-- -> { ok, biome, baitId, weather, odds, baseOdds, species, modifiers } (see Net.luau)
-- Read-only: nothing is spent or rolled. Bait rules are the cast's: an omitted baitId
-- means the equipped bait (a bare hook when none is left); "" asks for a bare hook; any
-- other id must be owned and fit the water.
local function handleGetCatchOdds(player: Player, rawBiome: any, rawBaitId: any): { [string]: any }
	if not RateLimiter.Check(player, "GetCatchOdds", 1) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(rawBiome) ~= "string" or (rawBaitId ~= nil and type(rawBaitId) ~= "string") then
		return fail("Invalid request.")
	end
	local biome: Biome? = Biomes.FromValue(rawBiome)
	if not biome then
		return fail("Unknown water.")
	end
	if not isBiomeOpen(profile, biome) then
		return { ok = false, error = biomeLockedMessage(biome), reason = "BiomeLocked", biome = biome }
	end

	local baitDef: Baits.BaitDef? = nil
	if rawBaitId == nil then
		local equippedId = profile.equippedBait
		local equippedDef = Baits.Get(equippedId)
		if equippedDef and (profile.baits[equippedId] or 0) > 0 then
			baitDef = equippedDef
		end
	elseif rawBaitId ~= "" then
		local def = Baits.Get(rawBaitId)
		if not def or (profile.baits[rawBaitId] or 0) <= 0 then
			return fail("You don't own that bait.")
		end
		baitDef = def
	end
	if baitDef and not Baits.IsCompatible(baitDef.id, biome) then
		local suggested = suggestBait(profile, biome)
		return {
			ok = false,
			error = baitMismatchMessage(baitDef, biome, suggested),
			reason = "BaitMismatch",
			suggestedBait = suggested,
			biome = biome,
		}
	end

	local context, factors = FishingService.BuildRollContext(player, profile, biome, baitDef)
	local report = Creatures.GetCatchOddsReport(context, biome, os.time(), profile.discovered)
	return {
		ok = true,
		biome = biome,
		baitId = if baitDef then baitDef.id else "",
		weather = WeatherService.GetWeather(),
		odds = report.odds,
		baseOdds = report.baseOdds,
		species = report.species,
		modifiers = describeModifiers(profile, factors, baitDef),
	}
end

-- Requests --------------------------------------------------------------------------

local function handleCast(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "Cast", 0.75) then
		return castFail("RateLimited", "Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return castFail("Loading", "Still loading your data...")
	end

	local now = os.clock()
	local existing = sessions[player]
	if existing and now < existing.expiresAt then
		return castFail("LineOut", "Your line is already in the water.")
	end
	sessions[player] = nil
	if existing and existing.state == "Biting" then
		-- Its release timer can no longer see it once it is replaced; end it here.
		loseFish(player, existing, "TimedOut")
	end

	-- A full backpack no longer blocks fishing: the catch auto-sells the cheapest
	-- unprotected creature (PondService.AutoSellOverflow). Only when every creature
	-- in it is locked would the catch have to sell itself, so that stays blocked.
	local backpackFull = PondService.GetBackpackCount(player) >= PondConfig.BackpackCap
	if backpackFull and not PondService.CanTakeCatch(player) then
		GameEvents.Fire(player, "CastBlocked", 1, { reason = "BackpackFull" })
		return castFail(
			"BackpackFull",
			"Backpack full and every fish in it is locked! Unlock, sell or place one to keep fishing."
		)
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return castFail("CantFish", "You can't fish right now.")
	end

	-- Locals holding string-literal unions are annotated explicitly: the analyzer
	-- widens un-annotated call results to plain `string`.
	local zoneBiome: Biome?, zonesExist: boolean, zoneName: string? = getBiomeAt(root.Position)
	local biome: Biome = "Freshwater"
	if zoneBiome then
		biome = zoneBiome
	elseif zonesExist then
		GameEvents.Fire(player, "CastBlocked", 1, { reason = "NoZone" })
		-- Suggest the water the equipped bait works in (Travel ids match biome names).
		local equipped = if (profile.baits[profile.equippedBait] or 0) > 0 then Baits.Get(profile.equippedBait) else nil
		local travelTo: Biome = if equipped and equipped.biome then equipped.biome else "Freshwater"
		return castFail(
			"NoZone",
			`No fishing water here. Your bait works in {Biomes.Get(travelTo).place}.`,
			{ suggestedTravel = travelTo }
		)
	else
		-- No map built yet: let the equipped bait pick the pool so the loop is testable.
		local equipped = Baits.Get(profile.equippedBait)
		local equippedBiome: Biome? = if equipped then equipped.biome else nil
		if equippedBiome then
			biome = equippedBiome
		end
	end

	-- Phase 3.1: waters behind a Tide level (Prestige.BiomeUnlocks: the Ember Grotto at
	-- Tide 1). Checked before any bait is spent.
	if not isBiomeOpen(profile, biome) then
		GameEvents.Fire(player, "CastBlocked", 1, { reason = "BiomeLocked" })
		return castFail(
			"BiomeLocked",
			biomeLockedMessage(biome),
			{ biome = biome, tideLevel = Prestige.BiomeLevel(biome) }
		)
	end

	-- F6 Challenge Tide rules (PrestigeService.ChallengeAllows): the water, then the rod, then
	-- the bait about to be spent. Checked before any bait is spent.
	local waterAllowed, waterMessage = challengeGate(player, "Biome", biome)
	if not waterAllowed then
		GameEvents.Fire(player, "CastBlocked", 1, { reason = "ChallengeRule" })
		-- One Water: the rule's water is a Travel id (Freshwater / Saltwater / Thermal), so the
		-- client offers the same one-tap "Go fish" as a NoZone refusal.
		local rule = Prestige.ActiveChallenge(profile.challenge)
		local water: string? = if rule then rule.water else nil
		return castFail(
			"ChallengeRule",
			waterMessage or CHALLENGE_DEFAULT_MESSAGE,
			{ biome = biome, suggestedTravel = water }
		)
	end

	-- Loadout
	local rodId, rodDef, rodStats = resolveRod(profile)
	local rodAllowed, rodMessage = challengeGate(player, "Rod", rodId)
	if not rodAllowed then
		GameEvents.Fire(player, "CastBlocked", 1, { reason = "ChallengeRule" })
		return castFail("ChallengeRule", rodMessage or CHALLENGE_DEFAULT_MESSAGE, { rodId = rodId })
	end

	local baitId: string? = nil
	local baitDef: Baits.BaitDef? = nil
	local equippedId = profile.equippedBait
	local equippedDef = Baits.Get(equippedId)
	if equippedDef and (profile.baits[equippedId] or 0) > 0 then
		if not Baits.IsCompatible(equippedId, biome) then
			-- Strict biome baits stay (see CLAUDE.md "Bait biome"); the response names
			-- the one-tap fix: the best owned bait for this water, or "" for a bare hook.
			local suggested = suggestBait(profile, biome)
			GameEvents.Fire(player, "CastBlocked", 1, { reason = "BaitMismatch" })
			return castFail(
				"BaitMismatch",
				baitMismatchMessage(equippedDef, biome, suggested),
				{ suggestedBait = suggested, biome = biome }
			)
		end
		local baitAllowed, baitMessage = challengeGate(player, "Bait", equippedId)
		if not baitAllowed then
			GameEvents.Fire(player, "CastBlocked", 1, { reason = "ChallengeRule" })
			-- suggestedBait "" offers the one-tap bare hook (Equip("Bait", "")).
			return castFail(
				"ChallengeRule",
				baitMessage or CHALLENGE_DEFAULT_MESSAGE,
				{ suggestedBait = "", biome = biome }
			)
		end
		baitId = equippedId
		baitDef = equippedDef
		profile.baits[equippedId] -= 1
		if profile.baits[equippedId] <= 0 then
			profile.baits[equippedId] = nil
		end
	end
	syncBaitAttribute(player, profile)

	-- Modifiers (the same context GetCatchOdds discloses)
	local rollContext, rollFactors, bonuses = FishingService.BuildRollContext(player, profile, biome, baitDef)
	-- Rod and bait tiers both add weight, mutation chance and (rod) Colossal chance: the bait's
	-- tier perks are on its def (Config/Baits TierPerks), the rod's in Rods.GetStats.
	local baitWeightMult = if baitDef and baitDef.weightPowerMult then baitDef.weightPowerMult else 1
	local baitMutationBonus = if baitDef and baitDef.mutationBonus then baitDef.mutationBonus else 0
	local weightPower = rodStats.weight * (1 + bonuses.weightBonus) * baitWeightMult
	local mutationBonus =
		Mutations.CombineBonus(rodStats.mutationBonus, baitMutationBonus, LiveConfigService.GetMutationMultiplier())

	-- Rolls (all server-side)
	local rarity: Types.Rarity = Creatures.RollRarity(rng, rollContext)
	-- Seasonal species (Config/Seasons.luau) roll only in their published UTC window; species
	-- not in the player's Index yet are weighted up within the tier (Creatures.Discovery).
	local species = Creatures.RollSpecies(rng, biome, rarity, os.time(), profile.discovered)
	local ratio, colossal = Creatures.RollWeightRatio(
		rng,
		weightPower,
		if baitDef then baitDef.minWeightRatio else nil,
		1 + rodStats.colossalBonus
	)
	-- Stacking (2026-12-18): every mutation rolls on its own, so a catch can carry several
	-- (Golden + Albino and Colossals included); value combines in Mutations.CombinedMultiplier.
	local mutations: { MutationId } = Mutations.Normalize(Mutations.RollAll(rng, {
		mutationBonus = mutationBonus,
		isNight = WeatherService.IsNight(),
		weather = WeatherService.GetWeather(),
		affinity = Mutations.MergeAffinity(rodDef.mutationAffinity, if baitDef then baitDef.mutationAffinity else nil),
		unlocked = Mutations.MergeUnlocks(rodDef.unlocksMutations, if baitDef then baitDef.unlocksMutations else nil),
	}))

	local uid = "c" .. profile.nextUid
	profile.nextUid += 1
	local creature: CreatureInstance = {
		uid = uid,
		speciesId = species.id,
		weight = species.baseWeight * ratio,
		mutation = Mutations.Primary(mutations),
		mutations = mutations,
		colossal = colossal,
		caughtAt = os.time(),
	}

	-- Reel difficulty comes from the species' real rarity (after any pool fallback).
	local base = Rarities.Info[species.rarity].reel
	-- New players get a wider zone for their first catches (Rarities.BeginnerAssist).
	-- It does not touch gainRate / startProgress, so MinReelTime is unchanged.
	-- (The Reel Assist setting that also widened it was removed on 2026-12-15.)
	local reel = table.clone(base)
	local zoneBonus = rodStats.barSizeBonus
		+ Rarities.BeginnerZoneBonus(profile.stats.catches)
		+ (Prestige.GetMultiplier(profile.prestige, "ReelZone") - 1) -- Phase 3.1 Steady Hands
	reel.zoneSize = math.min(Rarities.MaxZoneSize, base.zoneSize * (1 + zoneBonus))
	-- The species' movement personality (Config/ReelProfiles), scaled by rarity.
	-- Rod Resilience: less progress lost while the fish is outside the zone (drain only, so
	-- MinReelTime and the Perfect window are unchanged).
	reel.drainRate = base.drainRate * (1 - rodStats.resilience)
	local motion: ReelProfiles.ReelMotion
	reel, motion = ReelProfiles.Build(species.id, species.rarity, reel)
	-- Bait tier: a calmer fish (slower and fewer dashes). Movement only, so validation is unchanged.
	local fishSlow = if baitDef and baitDef.fishSlow then baitDef.fishSlow else 0
	reel.fishSpeed *= 1 - fishSlow
	reel.dashChance *= 1 - fishSlow

	nextSessionId += 1
	local sessionId = nextSessionId
	local biteMin = if profile.stats.catches == 0 then FIRST_CATCH_BITE_MIN else BITE_DELAY_MIN
	local biteMax = if profile.stats.catches == 0 then FIRST_CATCH_BITE_MAX else BITE_DELAY_MAX
	local biteDelay = rng:NextNumber(biteMin, biteMax) * rodStats.hookSpeed
	-- F4 Shoal Runs: bites come sooner inside a running shoal (odds unchanged).
	local shoalScale = ShoalService.BiteDelayScale(player, zoneName)
	if type(shoalScale) == "number" and shoalScale > 0 and shoalScale < math.huge then
		biteDelay *= shoalScale
	end
	local session: Session = {
		id = sessionId,
		state = "Waiting",
		creature = creature,
		rarity = species.rarity,
		rodId = rodId,
		biome = biome,
		zone = zoneName,
		baitId = baitId,
		reel = reel,
		motion = motion,
		biteAt = 0,
		expiresAt = now + biteDelay + MAX_REEL_TIME,
	}
	sessions[player] = session
	setFishingState(player, "Waiting")
	DataService.MarkDirty(player)
	GameEvents.Fire(
		player,
		"Cast",
		1,
		{ biome = biome, zone = zoneName, secretPity = rollFactors.secretPityReady == true }
	)

	task.delay(biteDelay, function()
		if sessions[player] ~= session then
			return
		end
		session.state = "Biting"
		session.biteAt = os.clock()
		setFishingState(player, "Biting")
		-- Fish Index "Seen" (Pokémon-style): a species that bit counts as seen even if it gets
		-- away, so its Index slot shows the silhouette and its catch conditions. The name stays
		-- hidden ("???") until the first one is landed.
		local biteProfile = DataService.Get(player)
		local known = biteProfile ~= nil and biteProfile.discovered[species.id] == true
		if biteProfile and not known and biteProfile.seen[species.id] ~= true then
			biteProfile.seen[species.id] = true
			DataService.MarkDirty(player)
		end
		-- If the client never reports back, release the line when the bite expires.
		task.delay(MAX_REEL_TIME, function()
			if sessions[player] == session then
				sessions[player] = nil
				setFishingState(player, "Idle")
				if loseFish(player, session, "TimedOut") then
					Net.Event("Notify"):FireClient(player, "The fish got away. Your bait was saved.", "info")
				end
			end
		end)
		-- `speciesId` only for a species the player has landed: an undiscovered fish stays a
		-- mystery to the client until the catch result names it (CLAUDE.md Bite contract).
		-- The reel itself needs only the rarity, the reel numbers, the motion and the combo.
		Net.Event("Bite"):FireClient(player, {
			castId = sessionId,
			speciesId = if known then species.id else nil,
			rarity = species.rarity,
			reel = reel,
			motion = motion,
			combo = combos[player] or 0, -- current Perfect streak, for the reel meter
			known = known, -- false: never landed, so the reel shows "???" instead of the name
		})
	end)

	return {
		ok = true,
		castId = sessionId,
		biome = biome,
		baitId = baitId,
		biteDelay = biteDelay,
		backpackFull = backpackFull, -- this catch will auto-sell the cheapest unlocked fish
	}
end

-- CancelCast() -> { ok, baitRefunded, lostBite? }
-- Reels the line in. Before the bite nothing has been revealed, so every bait comes back.
-- A cancel that crosses the bite on the network (the player tapped as the bobber dipped)
-- lands on a Biting session: it ends as a lost fish (TimedOut, the same refund rule as
-- ResetLine), so the line can never stay out behind a client that already went Idle, and a
-- cancel can never re-roll a bite whose rarity was sent.
local function handleCancelCast(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "CancelCast", 0.2) then
		return fail("Slow down!")
	end
	local session = sessions[player]
	if not session then
		return fail("Nothing to cancel.")
	end
	sessions[player] = nil
	setFishingState(player, "Idle")
	if session.state == "Biting" then
		local refunded = loseFish(player, session, "TimedOut")
		return { ok = true, baitRefunded = refunded ~= nil, lostBite = true }
	end
	local refunded = refundBait(player, session, true)
	return { ok = true, baitRefunded = refunded ~= nil }
end

-- Ends the line whatever state it is in: death, respawn, or the client's ResetLine after a
-- request that never answered (a stuck cast that a respawn used to leave in place). Before the
-- bite nothing has been revealed, so the bait comes back like a cancel; after it, the bite
-- counts as a lost fish (TimedOut, the same refund rule as letting it expire), so a reset can
-- never re-roll a bite whose rarity the player has seen. Returns whether a line was out.
local function resetLine(player: Player): (boolean, string?)
	local session = sessions[player]
	sessions[player] = nil
	-- Never sets the attribute before the profile has (FishingService.Init sets it on load).
	if player:GetAttribute("FishingState") ~= nil then
		setFishingState(player, "Idle")
	end
	if not session then
		return false, nil
	end
	if session.state == "Waiting" then
		return true, refundBait(player, session, true)
	end
	return true, loseFish(player, session, "TimedOut")
end

local function handleResetLine(player: Player): { [string]: any }
	if not RateLimiter.Check(player, "ResetLine", RESET_LINE_RATE) then
		return fail("Slow down!")
	end
	local cleared, refunded = resetLine(player)
	return { ok = true, cleared = cleared, baitRefunded = refunded ~= nil }
end

-- Death (the Reset Character button included) and every new character end the line.
local function watchCharacter(player: Player, character: Model)
	resetLine(player)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			if player.Character == character then
				resetLine(player)
			end
		end)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		watchCharacter(player, character)
	end)
	local character = player.Character
	if character then
		task.spawn(watchCharacter, player, character)
	end
end

-- True when a claimed Perfect fits the reel time of a reel that never left the
-- zone: the reel opens with ReelMastery.Settle (bar frozen, zone and fish centred),
-- then progress only grows inside the zone, so the client reel lasts Settle +
-- MinReelTime and the server sees that plus both network legs (ReelMastery.PerfectWindow).
local function isPlausiblePerfect(session: Session, elapsed: number): boolean
	local earliest, latest = ReelMastery.PerfectWindow(Rarities.MinReelTime(session.reel))
	return elapsed >= earliest and elapsed <= latest
end

-- ReelFinish(castId: number, success: boolean, perfect: boolean?)
-- -> { ok, caught, outcome?, baitRefunded?, perfect, combo, perfectBonus?, creature?, ... }
local function handleReelFinish(player: Player, castId: any, success: any, perfect: any): { [string]: any }
	if not RateLimiter.Check(player, "ReelFinish", 0.25) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	local session = sessions[player]
	if not profile or not session then
		return fail("No fish on the line.")
	end
	if perfect ~= nil and type(perfect) ~= "boolean" then
		return fail("Invalid request.")
	end
	if type(castId) ~= "number" or castId ~= session.id or session.state ~= "Biting" then
		return fail("No fish on the line.")
	end

	-- One report per cast, whatever the outcome.
	sessions[player] = nil
	setFishingState(player, "Idle")

	local now = os.clock()
	if success ~= true or now > session.expiresAt then
		if perfect == true and success ~= true then
			warn(`[FishingService] {player.Name} claimed a Perfect on a lost fish`)
		end
		local outcome: "Failed" | "Expired" = if success ~= true then "Failed" else "Expired"
		local refunded = loseFish(player, session, outcome)
		return {
			ok = true,
			caught = false,
			outcome = outcome,
			baitRefunded = refunded ~= nil,
			perfect = false,
			combo = 0,
		}
	end

	local elapsed = now - session.biteAt
	if elapsed < Rarities.MinReelTime(session.reel) * MIN_TIME_TOLERANCE then
		warn(`[FishingService] {player.Name} reported an impossible reel time ({string.format("%.2f", elapsed)}s)`)
		combos[player] = nil
		reportReel(player, session, "Rejected")
		return { ok = true, caught = false, outcome = "Rejected", baitRefunded = false, perfect = false, combo = 0 }
	end
	reportReel(player, session, "Caught")

	local creature = session.creature
	local species = Creatures.Get(creature.speciesId)
	assert(species, "session creature has an unknown species")

	-- Perfect: a plausible claim bumps the weight (capped under the Colossal range)
	-- and extends the combo; anything else resets the combo. The catch stands either way.
	local isPerfect = false
	if perfect == true then
		isPerfect = isPlausiblePerfect(session, elapsed)
		if not isPerfect then
			warn(`[FishingService] {player.Name} claimed an implausible Perfect ({string.format("%.2f", elapsed)}s)`)
		end
	end
	local combo = 0
	local perfectBonus = 0
	if isPerfect then
		combo = ReelMastery.NextCombo(combos[player] or 0)
		local bonus = ReelMastery.PerfectBonus(combo)
		local ratio = creature.weight / species.baseWeight
		local bumped = ReelMastery.ApplyPerfectRatio(ratio, creature.colossal, bonus)
		creature.weight = species.baseWeight * bumped
		perfectBonus = bumped / ratio - 1
	end
	if combo > 0 then
		combos[player] = combo
	else
		combos[player] = nil
	end

	local isNew = profile.discovered[species.id] ~= true
	-- Epic+ and Colossal catches lock themselves (Rarities.AutoLock) before the overflow check
	-- below, so a full backpack sells a cheaper fish instead of the rare one just landed.
	local autoLocked = Rarities.AutoLocks(species.rarity, creature.colossal)
	if autoLocked then
		creature.locked = true
	end
	profile.creatures[creature.uid] = creature
	profile.discovered[species.id] = true
	profile.stats.catches += 1
	profile.stats.heaviestKg = math.max(profile.stats.heaviestKg, creature.weight)
	-- Mythic or rarer (the Secret tier above it counts too) feeds the Mythics board.
	if Rarities.IsAtLeast(species.rarity, "Mythic") then
		profile.stats.mythicsCaught += 1
	end
	-- Over the backpack cap: sell the cheapest unprotected creature (possibly this
	-- one) before Catch fires, so the showcase only picks up a fish that still exists.
	local autoSold = PondService.AutoSellOverflow(player, creature.uid)
	-- Tidekeeper's Exchange Auto-Appraiser: a plain repeat Common / Uncommon sells on landing.
	if not autoSold then
		autoSold = PondService.AutoAppraise(player, creature, isNew)
	end
	GameEvents.Fire(player, "Catch", 1, {
		uid = creature.uid,
		speciesId = species.id,
		rarity = species.rarity,
		biome = species.biome,
		mutation = creature.mutation,
		mutations = Mutations.ListOf(creature),
		ratio = creature.weight / species.baseWeight,
		weight = creature.weight,
		colossal = creature.colossal,
		zone = session.zone,
	})
	-- F2 guide step "Catch a fish in the Abyss" (and anything else that counts Saltwater catches).
	if session.biome == "Saltwater" then
		GameEvents.Fire(player, "SaltwaterCatch", 1, {
			uid = creature.uid,
			speciesId = species.id,
			rarity = species.rarity,
			zone = session.zone,
		})
	end
	if isPerfect then
		GameEvents.Fire(player, "PerfectCatch", 1, {
			speciesId = species.id,
			rarity = species.rarity,
			combo = combo,
		})
	end
	DataService.MarkDirty(player)

	local info = Rarities.Info[species.rarity]
	-- Mythic and anything rarer (Secret) always announce, whatever a tier's flag says.
	if info.announce or Rarities.IsAtLeast(species.rarity, "Mythic") or creature.colossal then
		local fullName = Mutations.WithPrefix(Mutations.ListOf(creature), species.name)
		local sizeTag = if creature.colossal then "COLOSSAL " else ""
		Net.Event("Announce"):FireAllClients(
			`{player.DisplayName} reeled in a {sizeTag}{fullName} ({Format.Weight(creature.weight)})!`,
			species.rarity,
			player.UserId
		)
	end

	return {
		ok = true,
		caught = true,
		creature = creature,
		goldPerSec = Creatures.BaseIncome(creature),
		isNew = isNew,
		autoSold = autoSold, -- { uid, speciesId, gold } when the backpack overflowed
		perfect = isPerfect,
		combo = combo, -- consecutive Perfects including this one (0 = none)
		perfectBonus = perfectBonus, -- weight fraction the Perfect added (after the cap)
		autoLocked = autoLocked, -- Epic+ / Colossal: locked on landing (Rarities.AutoLock)
	}
end

local function handleEquip(player: Player, kind: any, id: any): { [string]: any }
	if not RateLimiter.Check(player, "Equip", 0.15) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(kind) ~= "string" or type(id) ~= "string" then
		return fail("Invalid request.")
	end

	if kind == "Rod" then
		if not profile.rods[id] or not Rods.Get(id) then
			return fail("You don't own that rod.")
		end
		-- F6 Challenge Tide rules may refuse other rods (PrestigeService.ChallengeAllows).
		local allowed, message = challengeGate(player, "Rod", id)
		if not allowed then
			return { ok = false, error = message or CHALLENGE_DEFAULT_MESSAGE, reason = "ChallengeRule" }
		end
		profile.equippedRod = id
		player:SetAttribute("RodId", id)
	elseif kind == "Bait" then
		-- "" unequips: the next cast uses a bare hook (Baits.NoBaitLuck). DataService
		-- restores the default bait on the next load.
		if id ~= "" and not Baits.Get(id) then
			return fail("Unknown bait.")
		end
		profile.equippedBait = id
		syncBaitAttribute(player, profile)
	else
		return fail("Invalid request.")
	end

	DataService.MarkDirty(player)
	return { ok = true }
end

-- True while the player has a line in the water or a fish on it.
function FishingService.IsFishing(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and os.clock() < session.expiresAt
end

function FishingService.Init()
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		player:SetAttribute("RodId", profile.equippedRod)
		syncBaitAttribute(player, profile)
		setFishingState(player, "Idle")
	end)
	-- Leaving with a line out (a disconnect included) ends it like a reset before the profile
	-- is saved: a Waiting cast gives its bait back, a Biting one is a lost fish (TimedOut).
	DataService.OnProfileReleasing(function(player: Player)
		resetLine(player)
	end)
	Net.Handle("Cast", handleCast)
	Net.Handle("CancelCast", handleCancelCast)
	Net.Handle("ReelFinish", handleReelFinish)
	Net.Handle("ResetLine", handleResetLine)
	Net.Handle("Equip", handleEquip)
	Net.Handle("GetCatchOdds", handleGetCatchOdds)
end

-- F6: PrestigeService registers PrestigeService.ChallengeAllows here during its Init (it requires
-- this module, so FishingService cannot require it back).
function FishingService.SetChallengeGate(gate: ChallengeGate)
	challengeGate = gate
end

-- Public for other services (and DevService): ends the player's line; see resetLine.
function FishingService.ResetLine(player: Player): boolean
	local cleared = resetLine(player)
	return cleared
end

function FishingService.Start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
		combos[player] = nil
	end)
end

return FishingService
