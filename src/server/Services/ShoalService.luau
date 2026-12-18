--!strict
-- F4 Shoal Runs (retention build plan, Group A): forecast, zone-local server events with a
-- shared goal. Bites come sooner inside a running shoal; odds never change. Tunables and the
-- reasoning behind them: Config/Shoals.luau (checked by tools/sim/social.luau RunShoals).
--
-- Schedule (server time, Workspace:GetServerTimeNow()):
--   * A shoal starts every Shoals.GapSeconds (start to start; the first one sooner). ShoalNextAt
--     is published as soon as the next start is rolled. Shoals.ForecastSeconds before it, the
--     zone is picked among the zones this server can fish (the Ember Grotto only when someone
--     present has its Tide level) and published as ShoalNext; from then on it is fixed, so the
--     forecast is always what happens.
--   * While it runs (ShoalZone, ShoalEndsAt), BiteDelayScale shortens the bite wait for casts
--     made in that zone. Every Catch there (GameEvents "Catch", context.zone) fills the shared
--     bar (ShoalProgress / ShoalGoal) and the catcher's own count (Player ShoalCatches). A catch
--     that lands up to Shoals.CatchGraceSeconds after the end still counts (its bite came in time).
--   * When the bar fills, everyone with Shoals.MinCatchesForHaul catches gets a Shoal Haul (Rare
--     counter bait for that water + Gold); a player who reaches the minimum later in the same
--     shoal gets theirs then. One haul per player per shoal. Fires GameEvents "ShoalHaul" with
--     `gold` (AnalyticsBridge economy source).
--
-- Replicated (nil = none):
--   Workspace  ShoalZone, ShoalEndsAt, ShoalProgress, ShoalGoal   the running shoal
--   Workspace  ShoalNext (zone id, from the forecast on), ShoalNextAt   the next shoal
--   Player     ShoalCatches   fish this player landed in the running shoal
--   Player     ShoalHauled    true once this player's haul for the running shoal is paid
--
-- Callers (do not change the signatures without changing them):
--   * FishingService (cast): biteDelay *= ShoalService.BiteDelayScale(player, zoneName)
--   * DevService "StartShoal" (Studio DevCommand and `/admin shoal <zone>`): ShoalService.DevStart.
-- Hard rule: this module must never require FishingService (FishingService requires it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Baits = require(Shared.Config.Baits)
local Prestige = require(Shared.Config.Prestige)
local Shoals = require(Shared.Config.Shoals)

local DataService = require(script.Parent.DataService)
local PondService = require(script.Parent.PondService)
local LiveConfigService = require(script.Parent.LiveConfigService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

type ZoneDef = Shoals.ZoneDef

type Running = {
	zone: ZoneDef,
	startedAt: number,
	endsAt: number,
	closesAt: number, -- endsAt + CatchGraceSeconds: catches still count until here
	ended: boolean, -- endsAt passed (attributes cleared, no more bite speed-up)
	goal: number,
	progress: number,
	filled: boolean,
	catches: { [Player]: number },
	participants: number,
	hauled: { [Player]: boolean },
}

local ShoalService = {}

local rng = Random.new()
local running: Running? = nil
local nextStartAt = 0 -- server time of the next scheduled start (0 = not rolled yet)
local nextZone: ZoneDef? = nil -- fixed once published (forecast)

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function zonesFolder(): Instance?
	local map = Workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("FishingZones")
end

local function zonePart(zone: ZoneDef): BasePart?
	local folder = zonesFolder()
	local part = folder and folder:FindFirstChild(zone.id)
	return if part and part:IsA("BasePart") then part else nil
end

local function inZone(part: BasePart, position: Vector3): boolean
	local pad = Shoals.ZonePadding
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(localPos.X) <= half.X + pad
		and math.abs(localPos.Y) <= half.Y + pad
		and math.abs(localPos.Z) <= half.Z + pad
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Zones this server can fish right now: the part exists (when the map has fishing zones at all;
-- an empty test place uses the config list) and the water is open to someone present.
local function eligibleZones(): { [string]: boolean }
	local hasMap = zonesFolder() ~= nil
	local highestTide = 0
	for _, player in Players:GetPlayers() do
		local profile = DataService.Get(player)
		if profile then
			highestTide = math.max(highestTide, Prestige.GetLevel(profile.prestige))
		end
	end
	local eligible: { [string]: boolean } = {}
	for _, zone in Shoals.Zones do
		local exists = not hasMap or zonePart(zone) ~= nil
		if exists and Prestige.IsBiomeUnlocked(highestTide, zone.biome) then
			eligible[zone.id] = true
		end
	end
	return eligible
end

local function publishNext()
	Workspace:SetAttribute("ShoalNextAt", if nextStartAt > 0 then nextStartAt else nil)
	Workspace:SetAttribute("ShoalNext", if nextZone then nextZone.id else nil)
end

local function scheduleAfter(from: number, first: boolean?)
	nextStartAt = from + Shoals.RollGap(rng, first)
	nextZone = nil
	publishNext()
end

local function setPlayerCount(player: Player, count: number?)
	if player.Parent == Players then
		player:SetAttribute("ShoalCatches", count)
	end
end

local function clearRunningAttributes()
	Workspace:SetAttribute("ShoalZone", nil)
	Workspace:SetAttribute("ShoalEndsAt", nil)
	Workspace:SetAttribute("ShoalProgress", nil)
	Workspace:SetAttribute("ShoalGoal", nil)
end

-- "" outside a party. PartyId is a hidden property, so it is read under pcall (as
-- SocialBonusService does): an error here used to kill the haul thread after `hauled` was set,
-- so the player lost the whole haul (tools/test/social.luau).
local function partyIdOf(player: Player): string
	local ok, partyId = pcall(function(): any
		return (player :: any).PartyId
	end)
	return if ok and type(partyId) == "string" then partyId else ""
end

-- Friend or same-Party check for the haul's bonus bait. IsFriendsWithAsync is a web call (pcall'd).
local function isFriendOrParty(a: Player, b: Player): boolean
	local partyA = partyIdOf(a)
	if partyA ~= "" and partyA == partyIdOf(b) then
		return true
	end
	local ok, friends = pcall(function(): boolean
		return a:IsFriendsWithAsync(b.UserId)
	end)
	return ok and friends == true
end

local function payHaul(shoal: Running, player: Player)
	if shoal.hauled[player] then
		return
	end
	shoal.hauled[player] = true -- claimed before the friend lookup yields: never paid twice
	local qualified: { Player } = {}
	for other, count in shoal.catches do
		if other ~= player and count >= Shoals.MinCatchesForHaul and other.Parent == Players then
			table.insert(qualified, other)
		end
	end
	task.spawn(function()
		local withFriend = false
		for _, other in qualified do
			if isFriendOrParty(player, other) then
				withFriend = true
				break
			end
		end
		local profile = DataService.Get(player)
		if not profile or player.Parent ~= Players then
			return
		end
		local gold = LiveConfigService.ScaleGold(Shoals.HaulGold(PondService.GetIncome(player)))
		DataService.AddGold(player, gold)
		local baitId = Shoals.HaulBaitFor(shoal.zone.biome)
		local amount = Shoals.HaulBaitAmount(withFriend)
		local gaveBait = Baits.Get(baitId) ~= nil
		if gaveBait then
			profile.baits[baitId] = math.min(Shoals.Haul.maxBaitStack, (profile.baits[baitId] or 0) + amount)
		end
		DataService.MarkDirty(player)
		if running == shoal then
			player:SetAttribute("ShoalHauled", true) -- endShoal clears it; never set it after that
		end
		GameEvents.Fire(player, "ShoalHaul", 1, {
			gold = gold,
			baitId = if gaveBait then baitId else nil,
			zone = shoal.zone.id,
		})
		local def = Baits.Get(baitId)
		local baitText = if def and gaveBait then ` + {amount}x {def.name}` else ""
		local friendText = if withFriend then " (+1 bait for fishing with a friend)" else ""
		Net.Event("Notify"):FireClient(player, `Shoal Haul! +{Format.Number(gold)} Gold{baitText}{friendText}`, "good")
		Net.Event("Social"):FireClient(player, "ShoalHaul", {
			gold = gold,
			baitId = if gaveBait then baitId else nil,
			baitAmount = if gaveBait then amount else nil,
			zone = shoal.zone.id,
		})
	end)
end

local function onGoalFilled(shoal: Running)
	shoal.filled = true
	for player, count in shoal.catches do
		if player.Parent == Players then
			if count >= Shoals.MinCatchesForHaul then
				payHaul(shoal, player)
			elseif not shoal.ended then
				local missing = Shoals.MinCatchesForHaul - count
				Net.Event("Notify"):FireClient(
					player,
					`The shoal haul is full! Land {missing} more fish at {shoal.zone.name} before it ends to collect yours.`,
					"info"
				)
			end
		end
	end
end

local function endShoal()
	local shoal = running
	if not shoal then
		return
	end
	running = nil
	clearRunningAttributes()
	for player in shoal.catches do
		setPlayerCount(player, nil)
		if player.Parent == Players then
			player:SetAttribute("ShoalHauled", nil)
		end
	end
end

local function startShoal(zone: ZoneDef, now: number)
	endShoal()
	local shoal: Running = {
		zone = zone,
		startedAt = now,
		endsAt = now + Shoals.DurationSeconds,
		closesAt = now + Shoals.DurationSeconds + Shoals.CatchGraceSeconds,
		ended = false,
		goal = Shoals.GoalFor(1),
		progress = 0,
		filled = false,
		catches = {},
		participants = 0,
		hauled = {},
	}
	running = shoal
	Workspace:SetAttribute("ShoalZone", zone.id)
	Workspace:SetAttribute("ShoalEndsAt", shoal.endsAt)
	Workspace:SetAttribute("ShoalProgress", 0)
	Workspace:SetAttribute("ShoalGoal", shoal.goal)
	scheduleAfter(now)

	local part = zonePart(zone)
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if part and root and inZone(part, root.Position) then
			GameEvents.Fire(player, "ShoalStart", 1, { zone = zone.id })
		end
	end
end

local function onCatch(player: Player, context: { [string]: any })
	local shoal = running
	if not shoal or context.zone ~= shoal.zone.id or serverNow() > shoal.closesAt then
		return
	end
	local count = (shoal.catches[player] or 0) + 1
	if count == 1 then
		shoal.participants += 1
		shoal.goal = math.max(shoal.goal, Shoals.GoalFor(shoal.participants))
	end
	shoal.catches[player] = count
	setPlayerCount(player, count)
	GameEvents.Fire(player, "ShoalCatch", 1, { zone = shoal.zone.id, speciesId = context.speciesId })

	if not shoal.filled then
		shoal.progress += 1
		if not shoal.ended then
			Workspace:SetAttribute("ShoalProgress", shoal.progress)
			Workspace:SetAttribute("ShoalGoal", shoal.goal)
		end
		if shoal.progress >= shoal.goal then
			onGoalFilled(shoal)
		end
	elseif count >= Shoals.MinCatchesForHaul then
		payHaul(shoal, player)
	end
end

local function tick()
	local now = serverNow()
	local shoal = running
	if shoal then
		if now >= shoal.closesAt then
			endShoal()
		elseif now >= shoal.endsAt and not shoal.ended then
			shoal.ended = true
			clearRunningAttributes()
		end
	end
	if not Shoals.Enabled then
		return
	end
	if nextStartAt <= 0 then
		scheduleAfter(now, true)
		return
	end
	-- Forecast: pick and publish the zone; from here on it is fixed.
	if not nextZone and now >= nextStartAt - Shoals.ForecastSeconds then
		local zone = Shoals.PickZone(rng, eligibleZones())
		if zone then
			nextZone = zone
			publishNext()
		else
			scheduleAfter(now) -- nowhere to run one (no fishable zone): try again a gap later
			return
		end
	end
	local zone = nextZone
	if zone and now >= nextStartAt then
		startShoal(zone, now)
	end
end

-- Multiplier on the cast's bite delay for `player` casting in `zoneName`. 1 = no shoal.
function ShoalService.BiteDelayScale(_player: Player, zoneName: string?): number
	local shoal = running
	if shoal and not shoal.ended and zoneName ~= nil and zoneName == shoal.zone.id and serverNow() < shoal.endsAt then
		return Shoals.BiteDelayScale
	end
	return 1
end

-- The running shoal's zone id, or nil (read-only, for other services).
function ShoalService.GetRunningZone(): string?
	local shoal = running
	return if shoal and not shoal.ended then shoal.zone.id else nil
end

-- Accepts a zone id ("SaltwaterAbyss"), the end of one ("Abyss", "River") or its display name
-- without "the" ("Ember Grotto"), case-insensitive.
local function findZone(query: string): ZoneDef?
	local wanted = string.lower(query)
	for _, zone in Shoals.Zones do
		local id = string.lower(zone.id)
		local name = string.lower(zone.name)
		if
			id == wanted
			or string.sub(id, -#wanted) == wanted
			or name == wanted
			or string.gsub(name, "^the ", "") == wanted
		then
			return zone
		end
	end
	return nil
end

-- QA: start a shoal in the named fishing zone now. Returns (ok, message for the tester).
function ShoalService.DevStart(zoneName: string): (boolean, string)
	local zone = findZone(zoneName)
	if not zone then
		local ids: { string } = {}
		for _, def in Shoals.Zones do
			table.insert(ids, def.id)
		end
		return false, `Unknown zone. Zones: {table.concat(ids, ", ")}.`
	end
	startShoal(zone, serverNow())
	return true, `Shoal started at {zone.name} ({zone.id}) for {Format.Duration(Shoals.DurationSeconds)}.`
end

function ShoalService.Init()
	GameEvents.On(function(player: Player, name: string, _amount: number, context: { [string]: any })
		if name == "Catch" then
			onCatch(player, context)
		end
	end)
end

function ShoalService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		local shoal = running
		if shoal then
			-- A leaver stops counting toward the friend bonus; their bar contribution stays.
			shoal.catches[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Shoals.TickSeconds)
			tick()
		end
	end)
end

return ShoalService
