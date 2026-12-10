--!strict
-- Phase 3.1 "Tide Reset" prestige: the reset itself and the Tide Pearl upgrade shop.
-- Tunables and formulas live in Config/Prestige.luau; this service only validates and
-- applies them.
--
-- What a reset does (one profile mutation, no yields in between):
--   * resets  Gold, Gold pond slots (back to PondConfig.FreeSlots), every creature in the
--             pond and the backpack, and the lifetime-Gold counter that priced the reset
--   * keeps   rods (stars, shards), rod pity and Gold pulls bought, baits, the Fish Index
--             and Mutation Index (discoveries, records, milestones, permanent Luck),
--             lifetime stats and leaderboards, quests, the login ladder, settings, Robux
--             purchases and pass slots, referral and notification state
--   * pays    Prestige.PearlsFor(lifetime Gold since the last reset) Tide Pearls and
--             raises the Tide level by one (Tide 1 opens the Thermal springs)
-- Why rods are kept: they are the gacha collection (odds, pity and a Gold price that
-- grows with pulls bought), and the Mythic rod is the ~8-10 h chase. Wiping them every
-- ~2-3 h run would put the Mythic out of reach for anyone who resets and turn every
-- Gold pull into a rental. Baits are small consumables, mostly earned from quests and
-- the login ladder; wiping them would only punish players for saving them.
-- tools/sim/prestige.luau simulates exactly this split.
--
-- Requests (Net.luau): TideReset(confirm, expectedLevel), BuyTideUpgrade(upgradeId).
-- Events (GameEvents): TideReset (amount = Pearls), PrestigeUpgrade (cost in Pearls).
-- Replicates: Player attribute `TideLevel`; `snapshot.prestige` (Types.PrestigeView).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local FishingService = require(script.Parent.FishingService)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type Profile = Types.Profile

local UPGRADE_RATE_SECONDS = 0.25
-- Passive income raises lifetime Gold every second without a StateSync; this often the
-- service checks whether the Pearls a reset would pay changed, and only then syncs.
local PENDING_CHECK_SECONDS = 5

local PrestigeService = {}

local lastPending: { [Player]: number } = {}

local function fail(message: string): { [string]: any }
	return { ok = false, error = message }
end

local function syncAttribute(player: Player, profile: Profile)
	player:SetAttribute("TideLevel", profile.prestige.level)
end

-- Builds the client view (Types.PrestigeView).
local function buildView(profile: Profile): Types.PrestigeView
	local prestige = profile.prestige
	local pending = Prestige.PearlsFor(prestige.lifetimeSinceReset)
	local met, requirement = Prestige.MeetsRequirement(profile.slotsUnlocked)
	return {
		level = prestige.level,
		currency = prestige.currency,
		lifetimeSinceReset = math.floor(prestige.lifetimeSinceReset),
		upgrades = table.clone(prestige.upgrades),
		totalCurrencyEarned = prestige.totalCurrencyEarned,
		pending = pending,
		canReset = met and pending > 0,
		requirement = requirement,
		nextPearlAt = math.ceil(Prestige.GoldForPearls(pending + 1)),
	}
end

local function countCreatures(profile: Profile): number
	local count = 0
	for _ in profile.creatures do
		count += 1
	end
	return count
end

local function handleReset(player: Player, confirm: any, expectedLevel: any): { [string]: any }
	if not RateLimiter.Check(player, "TideReset", Prestige.ResetCooldownSeconds) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	-- The client sends the Tide level it showed in its confirm step, so a stale panel or a
	-- repeated request can never reset twice.
	if confirm ~= true or type(expectedLevel) ~= "number" then
		return fail("Invalid request.")
	end
	local prestige = profile.prestige
	if expectedLevel ~= prestige.level then
		return fail("Your Tide level changed. Check the Tide page and try again.")
	end
	local met, requirement = Prestige.MeetsRequirement(profile.slotsUnlocked)
	if not met then
		return fail(`{requirement} to do a Tide Reset.`)
	end
	local pearls = Prestige.PearlsFor(prestige.lifetimeSinceReset)
	if pearls < 1 then
		return fail("Earn some more Gold first.")
	end
	if FishingService.IsFishing(player) or player:GetAttribute("FishingState") ~= "Idle" then
		return fail("Reel in your line first.")
	end
	if player:GetAttribute("HeldUid") ~= nil then
		return fail("Put away the fish you're holding first.")
	end

	-- The reset: one synchronous block, nothing here yields.
	local lifetimeGold = math.floor(prestige.lifetimeSinceReset)
	local goldWiped = math.floor(profile.gold)
	local creaturesWiped = countCreatures(profile)
	local slotsBefore = profile.slotsUnlocked
	profile.gold = 0
	profile.slotsUnlocked = PondConfig.FreeSlots
	profile.creatures = {}
	profile.pond = {}
	prestige.level += 1
	prestige.currency += pearls
	prestige.totalCurrencyEarned += pearls
	prestige.lifetimeSinceReset = 0
	prestige.lastResetAt = os.time()

	-- Replication and side effects, after the state is consistent.
	player:SetAttribute("Gold", 0)
	syncAttribute(player, profile)
	PondService.Recompute(player)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "TideReset", pearls, {
		level = prestige.level,
		lifetimeGold = lifetimeGold,
		goldWiped = goldWiped,
		creaturesWiped = creaturesWiped,
		slotsBefore = slotsBefore,
	})
	-- A reset is the biggest single change a save can see: write it now rather than at the
	-- next autosave (the request is rate-limited and needs a full slot ladder in between).
	task.spawn(DataService.SaveNow, player)

	local unlocked: { string } = {}
	for biome, level in Prestige.BiomeUnlocks do
		if level == prestige.level then
			table.insert(unlocked, biome)
		end
	end
	table.sort(unlocked)
	local unlockText = if #unlocked > 0 then ` New water unlocked: {table.concat(unlocked, ", ")}!` else ""
	Net.Event("Notify"):FireClient(
		player,
		`The tide turns! Tide level {prestige.level}: +{pearls} {Prestige.CurrencyName}.{unlockText}`,
		"good"
	)
	return { ok = true, pearls = pearls, level = prestige.level, currency = prestige.currency }
end

local function handleBuyUpgrade(player: Player, upgradeId: any): { [string]: any }
	if not RateLimiter.Check(player, "BuyTideUpgrade", UPGRADE_RATE_SECONDS) then
		return fail("Slow down!")
	end
	local profile = DataService.Get(player)
	if not profile then
		return fail("Still loading your data...")
	end
	if type(upgradeId) ~= "string" then
		return fail("Invalid request.")
	end
	local def = Prestige.GetUpgrade(upgradeId)
	if not def then
		return fail("Unknown upgrade.")
	end
	local prestige = profile.prestige
	local level = prestige.upgrades[def.id] or 0
	local cost = Prestige.UpgradeCost(def, level)
	if not cost then
		return fail(`{def.name} is already at max level.`)
	end
	if prestige.currency < cost then
		return fail(`You need {Format.Number(cost)} {Prestige.CurrencyName}.`)
	end

	prestige.currency -= cost
	prestige.upgrades[def.id] = level + 1
	-- Income multipliers show up in GoldPerSec right away.
	PondService.Recompute(player)
	DataService.MarkDirty(player)
	GameEvents.Fire(player, "PrestigeUpgrade", 1, { upgradeId = def.id, level = level + 1, cost = cost })
	return { ok = true, upgradeId = def.id, level = level + 1, currency = prestige.currency }
end

-- DevService (Studio only): set the Tide level and/or grant Pearls for QA.
function PrestigeService.DevSet(player: Player, level: number?, pearls: number?): boolean
	local profile = DataService.Get(player)
	if not profile then
		return false
	end
	if level then
		profile.prestige.level = math.max(0, math.floor(level))
	end
	if pearls then
		profile.prestige.currency += math.max(0, math.floor(pearls))
	end
	syncAttribute(player, profile)
	DataService.MarkDirty(player)
	return true
end

function PrestigeService.Init()
	DataService.OnProfileLoaded(function(player: Player, profile: Profile)
		syncAttribute(player, profile)
	end)
	DataService.RegisterSnapshotExtension(function(player: Player, snapshot: { [string]: any })
		local profile = DataService.Get(player)
		if profile then
			local view = buildView(profile)
			lastPending[player] = view.pending
			snapshot.prestige = view
		end
	end)
	Net.Handle("TideReset", handleReset)
	Net.Handle("BuyTideUpgrade", handleBuyUpgrade)
end

function PrestigeService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastPending[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(PENDING_CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				local profile = DataService.Get(player)
				if profile and Prestige.PearlsFor(profile.prestige.lifetimeSinceReset) ~= lastPending[player] then
					DataService.MarkDirty(player)
				end
			end
		end
	end)
end

return PrestigeService
