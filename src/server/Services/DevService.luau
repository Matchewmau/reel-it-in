--!strict
-- QA commands (spawn a specific creature, grant gold, force weather).
--
-- Two entry points share the handlers in DevService.Run:
--   * The DevCommand remote (any command). It is only created, and its handler only
--     registered, when RunService:IsStudio() is true on the SERVER. That check cannot be
--     spoofed by a client, so the remote does not exist in a live game.
--   * AdminService's owner-only chat commands (`/admin ...`), which work in live servers.
--     They call Run with live = true: only Admin.LiveCommands are accepted (no faked Robux
--     purchases, passes or policy answers), and granted Gold does not count as earned
--     (no Gold Earned leaderboard, no Tide Pearls).
--
-- Used by playtests driven through Studio MCP, e.g. from the client datamodel:
--   Net.Invoke("DevCommand", "GrantCreature", { speciesId = "AbyssalAngler", ratio = 1.5, mutation = "VoidTouched", slot = 2 })
--   Net.Invoke("DevCommand", "GrantCreature", { speciesId = "SpottedKoi", mutations = { "Golden", "Albino" } })
--     (stacked mutations: an array, or one string "Golden+Albino"; any unknown id refuses the grant)
--   Net.Invoke("DevCommand", "GrantBait", { baitId = "PhoenixEmber", amount = 5 })   -- any bait id in Config/Baits
--   Net.Invoke("DevCommand", "SetTide", { level = 1, pearls = 50 })   -- Phase 3.1: Tide level and/or Pearls
-- Phase 3.3 monetization QA (real ids are 0 until Creator Hub setup, so these stand in):
--   Net.Invoke("DevCommand", "SetPolicy", { restricted = true })        -- PolicyService answer
--   Net.Invoke("DevCommand", "SetEntitlement", { key = "MasterAquarium", owned = true })
--   Net.Invoke("DevCommand", "SetEntitlement", { key = "AnglersClub", owned = true })
--   Net.Invoke("DevCommand", "Receipt", { key = "GuaranteedEpicPull", purchaseId = "qa-1" })  -- twice = idempotency
--   Net.Invoke("DevCommand", "SetOffline", { gold = 5000 }) then
--   Net.Invoke("DevCommand", "Receipt", { key = "AdOfflineDouble", purchaseId = "qa-ad", viaAd = true })
-- Retention build QA (Step 0, 2026-12-19; see runRetention):
--   Net.Invoke("DevCommand", "StartShoal", { zone = "Abyss" })          -- F4: ShoalService.DevStart
--   Net.Invoke("DevCommand", "SetSecretPity", { biome = "Saltwater", casts = 1999 })  -- F5
--   Net.Invoke("DevCommand", "CompleteGuide")                            -- guide done, no rewards paid
--   Net.Invoke("DevCommand", "ResetPrompts")                             -- F1: profile.prompts back to new
--   Net.Invoke("DevCommand", "SetWeekOffset", { weeks = 1 })             -- F3: DevService.GetWeekOffset (Studio only)
--   Net.Invoke("DevCommand", "SetAway", { seconds = 5 * 3600, gold = 12345 })  -- F2 welcome-back card (Studio only)
--   Net.Invoke("DevCommand", "GrantStyle", { styleId = "OneWaterTrim" })  -- gear style ownership (Studio only)

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Admin = require(Shared.Config.Admin)
local Net = require(Shared.Net)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)
local PondConfig = require(Shared.Config.PondConfig)
local Mutations = require(Shared.Config.Mutations)
local Biomes = require(Shared.Config.Biomes) -- retention QA: SetSecretPity
local Quests = require(Shared.Config.Quests) -- retention QA: CompleteGuide
local Onboarding = require(Shared.Config.Onboarding) -- retention QA: SetAway
local GearStyles = require(Shared.Config.GearStyles) -- retention QA: GrantStyle

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local WeatherService = require(script.Parent.WeatherService)
local PrestigeService = require(script.Parent.PrestigeService)
local MonetizationService = require(script.Parent.MonetizationService)
local ShoalService = require(script.Parent.ShoalService) -- retention QA: StartShoal
local ExpeditionService = require(script.Parent.ExpeditionService) -- retention QA: SetSecretPity
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type MutationId = Types.MutationId
type WeatherId = Types.WeatherId
type Biome = Types.Biome
type Profile = Types.Profile

local DevService = {}

-- Retention QA (F3): whole weeks added to the Logbook's week number on this server. Studio only
-- (not an Admin.LiveCommands entry); LogbookService reads it through DevService.GetWeekOffset.
local weekOffset = 0

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

-- GrantCreature's mutations (stacking, 2026-12-18): `mutation` and/or `mutations`, each an id,
-- an array of ids or ids joined by "+" ("Golden+VoidTouched"); merged and validated (any
-- unknown id refuses the grant). Returns the normalized list, or nil and an error.
local function grantMutations(options: { [string]: any }): ({ MutationId }?, string?)
	local merged: { MutationId } = {}
	for _, key in { "mutation", "mutations" } do
		local list, bad = Mutations.ParseList(options[key])
		if not list then
			return nil, `Unknown mutation "{bad or "?"}".`
		end
		for _, id in list do
			table.insert(merged, id)
		end
	end
	return Mutations.Normalize(merged), nil
end

-- True when any option is NaN or infinite. Every comparison with NaN is false, so the range
-- checks below would let it through (integrated playtest 2026-12-19: GrantCreature ratio NaN
-- saved a NaN-weight fish, SetTide level NaN set the Tide level to 0).
local function hasNonFiniteNumber(options: { [string]: any }): boolean
	for _, value in options do
		if type(value) == "number" and (value ~= value or math.abs(value) == math.huge) then
			return true
		end
	end
	return false
end

local function toWeather(value: any): WeatherId?
	if value == "Clear" then
		return "Clear"
	elseif value == "Rain" then
		return "Rain"
	elseif value == "Storm" then
		return "Storm"
	end
	return nil
end

-- Retention build QA commands (Step 0, 2026-12-19). Returns nil when `command` is not one of
-- them. StartShoal and SetSecretPity call the feature services, whose Step 0 stubs answer for
-- them until Groups A and C build Shoals and Expeditions.
local function runRetention(
	player: Player,
	profile: Profile,
	command: string,
	options: { [string]: any }
): { [string]: any }?
	if command == "StartShoal" then
		local zone = options.zone
		if type(zone) ~= "string" or #zone == 0 or #zone > Admin.MaxZoneNameLength then
			return fail("zone must be a fishing zone name.")
		end
		local ok, message = ShoalService.DevStart(zone)
		return if ok then { ok = true, message = message } else fail(message)
	elseif command == "SetSecretPity" then
		local biome: Biome? = Biomes.FromValue(options.biome)
		if not biome then
			return fail("Unknown biome.")
		end
		local casts = options.casts
		if type(casts) ~= "number" or casts ~= math.floor(casts) or casts < 0 or casts > Admin.MaxSecretPityCasts then
			return fail(`casts must be a whole number from 0 to {Admin.MaxSecretPityCasts}.`)
		end
		local ok, message = ExpeditionService.DevSetSecretPity(player, biome, casts)
		return if ok then { ok = true, biome = biome, casts = casts, message = message } else fail(message)
	elseif command == "CompleteGuide" then
		-- Marks the guide finished without paying its rewards (no QuestReward fires): features
		-- that wait for the guide read profile.quests.step > #Quests.Guide.
		profile.quests.step = math.max(profile.quests.step, #Quests.Guide + 1)
		DataService.MarkDirty(player)
		return { ok = true, step = profile.quests.step }
	elseif command == "ResetPrompts" then
		profile.prompts.favoriteAskedAt = 0
		profile.prompts.favoriteResult = ""
		profile.prompts.shareCount = 0
		DataService.MarkDirty(player)
		return { ok = true }
	elseif command == "SetWeekOffset" then
		local weeks = options.weeks
		if type(weeks) ~= "number" or weeks ~= math.floor(weeks) or math.abs(weeks) > Admin.MaxWeekOffset then
			return fail(`weeks must be a whole number from -{Admin.MaxWeekOffset} to {Admin.MaxWeekOffset}.`)
		end
		weekOffset = weeks
		return { ok = true, weeks = weekOffset }
	elseif command == "SetAway" then
		-- The welcome-back card's data path (TravelService sets these on join): time away, then
		-- the offline Gold banked on this join (nil = none). Display only: no Gold is paid.
		local seconds = options.seconds
		if
			type(seconds) ~= "number"
			or seconds ~= math.floor(seconds)
			or seconds < 0
			or seconds > Admin.MaxAwaySeconds
		then
			return fail(`seconds must be a whole number from 0 to {Admin.MaxAwaySeconds}.`)
		end
		local gold = options.gold
		if gold ~= nil and (type(gold) ~= "number" or gold ~= gold or gold < 0 or gold > Admin.MaxAwayGold) then
			return fail("gold must be a non-negative number.")
		end
		player:SetAttribute(Onboarding.Attributes.OfflineGold, if gold then math.floor(gold) else nil)
		player:SetAttribute(Onboarding.Attributes.AwaySeconds, seconds)
		return { ok = true, seconds = seconds, gold = if gold then math.floor(gold) else nil }
	elseif command == "GrantStyle" then
		-- Gear style ownership for QA (studio pass 2): a Logbook piece goes into the Logbook's
		-- cosmetics, a Challenge trim grants the title that owns it (GearStyles.Owns). Studio only
		-- (not in Admin.LiveCommands): it skips the Logbook page or the Challenge Tide that pays it.
		local def = if type(options.styleId) == "string" then GearStyles.Get(options.styleId) else nil
		if not def then
			return fail("Unknown styleId.")
		end
		if def.source == "Logbook" then
			local cosmetics = profile.logbook.cosmetics or {}
			cosmetics[def.id] = true
			profile.logbook.cosmetics = cosmetics
		elseif def.titleId then
			profile.titles.owned[def.titleId] = true
		else
			return fail("That style has no owner path.")
		end
		DataService.MarkDirty(player)
		return { ok = true, styleId = def.id, kind = def.kind }
	end
	return nil
end

-- Retention QA (F3): whole weeks LogbookService adds to the current week (0 outside QA).
function DevService.GetWeekOffset(): number
	return weekOffset
end

-- Runs one command on `player`'s save. `live` = called from an admin chat command, which
-- may run on a published server: see the header for what that restricts. `adminId` is the
-- UserId of whoever issued it, for the AdminGrant event (nil = the player themself).
function DevService.Run(player: Player, command: any, args: any, live: boolean, adminId: number?): { [string]: any }
	local profile = DataService.Get(player)
	if not profile then
		return fail("Profile not loaded.")
	end
	if type(command) ~= "string" then
		return fail("Invalid command.")
	end
	if live and not Admin.LiveCommands[command] then
		return fail("That command only works in Studio.")
	end
	local options: { [string]: any } = if type(args) == "table" then args else {}
	if hasNonFiniteNumber(options) then
		return fail("Numbers must be finite.")
	end

	if command == "GrantCreature" then
		local species = if type(options.speciesId) == "string" then Creatures.Get(options.speciesId) else nil
		if not species then
			return fail("Unknown speciesId.")
		end
		local ratio = if type(options.ratio) == "number"
			then math.clamp(options.ratio, Creatures.Weight.MinRatio, Creatures.Weight.ColossalMaxRatio)
			else 1
		local mutations, mutationError = grantMutations(options)
		if not mutations then
			return fail(mutationError or "Unknown mutation.")
		end

		local uid = "c" .. profile.nextUid
		profile.nextUid += 1
		profile.creatures[uid] = {
			uid = uid,
			speciesId = species.id,
			weight = species.baseWeight * ratio,
			mutation = Mutations.Primary(mutations),
			mutations = mutations,
			colossal = ratio >= Creatures.Weight.ColossalMinRatio,
			caughtAt = os.time(),
			-- Not caught: its sales and pond income never count as earned (Gold Earned board, Tide
			-- Pearls), in Studio and live alike (2026-12-18 audit, P1-4).
			granted = true,
		}
		profile.discovered[species.id] = true

		local slot = options.slot
		if
			type(slot) == "number"
			and slot == math.floor(slot)
			and slot >= 1
			and slot <= PondService.GetMaxSlots(player)
		then
			profile.pond[tostring(slot)] = uid
		end
		PondService.Recompute(player)
		return { ok = true, uid = uid }
	elseif command == "GrantBait" then
		local baitId = options.baitId
		local amount = options.amount
		if type(baitId) ~= "string" or not Baits.Get(baitId) then
			return fail("Unknown baitId.")
		end
		if type(amount) ~= "number" or amount ~= math.floor(amount) or amount < 1 or amount > Admin.MaxBaitGrant then
			return fail(`amount must be a whole number from 1 to {Admin.MaxBaitGrant}.`)
		end
		profile.baits[baitId] = math.min(Admin.MaxBaitStack, (profile.baits[baitId] or 0) + amount)
		DataService.MarkDirty(player)
		return { ok = true, baitId = baitId, count = profile.baits[baitId] }
	elseif command == "GrantGold" then
		local amount = options.amount
		if type(amount) ~= "number" or amount <= 0 or amount > 1e12 then
			return fail("amount must be a positive number.")
		end
		-- Live grants are not earned Gold: they stay off the Gold Earned board and out of the
		-- Tide Pearl payout. Studio keeps counting them, so QA can reach a Tide Reset quickly.
		DataService.AddGold(player, amount, not live)
		DataService.MarkDirty(player)
		-- Every Gold source fires an event that carries its Gold (AnalyticsBridgeService).
		GameEvents.Fire(
			player,
			"AdminGrant",
			1,
			{ gold = amount, command = command, adminId = adminId or player.UserId }
		)
		return { ok = true, gold = profile.gold }
	elseif command == "SetSlots" then
		local slots = options.slots
		if type(slots) ~= "number" or slots ~= math.floor(slots) then
			return fail("slots must be an integer.")
		end
		profile.slotsUnlocked = math.clamp(slots, PondConfig.FreeSlots, PondConfig.MaxGoldSlots)
		PondService.Recompute(player)
		return { ok = true, slotsUnlocked = profile.slotsUnlocked }
	elseif command == "ClearPond" then
		table.clear(profile.pond)
		PondService.Recompute(player)
		return { ok = true }
	elseif command == "SetWeather" then
		local id: WeatherId? = toWeather(options.weather)
		if not id then
			return fail("Unknown weather.")
		end
		WeatherService.Force(
			id,
			if type(options.duration) == "number" then math.clamp(options.duration, 5, 3600) else 120
		)
		return { ok = true }
	elseif command == "SetTide" then
		local level = options.level
		local pearls = options.pearls
		if level ~= nil and (type(level) ~= "number" or level < 0 or level > 1000) then
			return fail("level must be a number from 0 to 1000.")
		end
		if pearls ~= nil and (type(pearls) ~= "number" or pearls < 0 or pearls > 1e6) then
			return fail("pearls must be a number from 0 to 1e6.")
		end
		PrestigeService.DevSet(player, level, pearls)
		PondService.Recompute(player)
		return { ok = true, level = profile.prestige.level, pearls = profile.prestige.currency }
	elseif command == "SetClock" then
		local hours = options.hours
		if type(hours) ~= "number" then
			return fail("hours must be a number.")
		end
		Lighting.ClockTime = hours % 24
		return { ok = true }
	elseif command == "SetPolicy" then
		MonetizationService.DevSetPolicy(player, options.restricted == true)
		return { ok = true }
	elseif command == "SetEntitlement" then
		if type(options.key) ~= "string" then
			return fail("key must be a string.")
		end
		if not MonetizationService.DevSetEntitlement(player, options.key, options.owned ~= false) then
			return fail("Unknown pass or subscription key.")
		end
		return { ok = true }
	elseif command == "Receipt" then
		if type(options.key) ~= "string" or type(options.purchaseId) ~= "string" then
			return fail("key and purchaseId must be strings.")
		end
		local decision =
			MonetizationService.DevReceipt(player, options.key, "dev-" .. options.purchaseId, options.viaAd == true)
		return { ok = true, decision = decision, gold = profile.gold }
	elseif command == "SetOffline" then
		local gold = options.gold
		if type(gold) ~= "number" or gold < 0 or gold > 1e12 then
			return fail("gold must be a non-negative number.")
		end
		profile.lastOffline = { gold = math.floor(gold), at = os.time(), doubled = false }
		DataService.MarkDirty(player)
		return { ok = true }
	end

	local retention = runRetention(player, profile, command, options)
	if retention then
		return retention
	end
	return fail("Unknown command.")
end

function DevService.Init()
	if RunService:IsStudio() then
		Net.Handle(Net.StudioFunction, function(player: Player, command: any, args: any): { [string]: any }
			return DevService.Run(player, command, args, false)
		end)
	end
end

function DevService.Start() end

return DevService
