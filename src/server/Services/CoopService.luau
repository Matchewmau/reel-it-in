--!strict
-- Co-play moments (improvement plan Phase 2.4).
--
--   * Storm summon: when Social.StormSummon.MinAnglers players have a line out
--     (Player attribute FishingState ~= "Idle") inside the same fishing zone
--     (Workspace.Map.FishingZones.*, by character position) for SustainSeconds, the
--     server summons a Storm through WeatherService.StartEvent. One summon per
--     CooldownSeconds per server; announced to everyone. A running Shoal (F4, ShoalService)
--     counts like any zone: three anglers fishing a shoal start the same summon, with no
--     rule change (plan F4), so a shoal is where a summon most often happens.
--   * Big-catch spectacle + ride-along: a Mythic or Colossal catch (GameEvents "Catch")
--     sends every client a "Spectacle" (SocialController draws the ride-along ring on
--     top of the existing Announce banner + skybeam), and players within
--     Social.RideAlong.Radius of the catcher get a timed Luck buff from SocialBonusService.
--
-- Replicated attributes:
--   Player     CoopAnglers          anglers fishing the zone this player is fishing (nil if not)
--   Player     CoopSummonProgress   0..1 toward a summon in that zone (nil when none is building)
--   Workspace  StormSummonReadyAt   Workspace:GetServerTimeNow() when the next summon is allowed

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Social = require(Shared.Config.Social)
local Rarities = require(Shared.Config.Rarities)

local WeatherService = require(script.Parent.WeatherService)
local SocialBonusService = require(script.Parent.SocialBonusService)
local GameEvents = require(script.Parent.Parent.Util.GameEvents)

local CoopService = {}

local SUMMON_SOURCE = "CoopSummon"
local RETRY_AFTER_REFUSAL = 15 -- seconds; WeatherService refused (e.g. an event it won't override)

local sustain: { [BasePart]: number } = {}
local readyAt = 0 -- server time the next summon is allowed
local warnedMissingStartEvent = false

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function getZones(): { BasePart }
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("FishingZones")
	local zones: { BasePart } = {}
	if folder then
		for _, zone in folder:GetChildren() do
			if zone:IsA("BasePart") and zone:GetAttribute("Biome") ~= nil then
				table.insert(zones, zone)
			end
		end
	end
	return zones
end

local function zoneAt(zones: { BasePart }, position: Vector3): BasePart?
	local pad = Social.StormSummon.ZonePadding
	for _, zone in zones do
		local localPos = zone.CFrame:PointToObjectSpace(position)
		local half = zone.Size / 2
		if
			math.abs(localPos.X) <= half.X + pad
			and math.abs(localPos.Y) <= half.Y + pad
			and math.abs(localPos.Z) <= half.Z + pad
		then
			return zone
		end
	end
	return nil
end

local function isFishing(player: Player): boolean
	local state = player:GetAttribute("FishingState")
	return type(state) == "string" and state ~= "Idle"
end

local function setReadyAt(serverTime: number)
	readyAt = serverTime
	Workspace:SetAttribute("StormSummonReadyAt", serverTime)
end

local function trySummon(zone: BasePart, anglers: { Player }): boolean
	local startEvent = (WeatherService :: any).StartEvent
	if type(startEvent) ~= "function" then
		if not warnedMissingStartEvent then
			warnedMissingStartEvent = true
			warn("[CoopService] WeatherService.StartEvent is not available; storm summons are off.")
		end
		return false
	end
	local cfg = Social.StormSummon
	local ok, started = pcall(startEvent, Social.GetSummonWeather(), cfg.DurationSeconds, SUMMON_SOURCE)
	if not ok then
		warn(`[CoopService] StartEvent failed: {started}`)
	end
	local now = Workspace:GetServerTimeNow()
	if not ok or started ~= true then
		setReadyAt(now + RETRY_AFTER_REFUSAL)
		return false
	end

	setReadyAt(now + cfg.CooldownSeconds)
	local biome = zone:GetAttribute("Biome")
	local biomeName = if type(biome) == "string" then biome else ""
	local names: { string } = {}
	for _, angler in anglers do
		table.insert(names, angler.DisplayName)
		GameEvents.Fire(angler, "StormSummon", #anglers, { biome = biomeName })
	end
	Net.Event("Social"):FireAllClients("StormSummoned", {
		names = names,
		biome = biomeName,
		duration = cfg.DurationSeconds,
	})
	return true
end

local function roundProgress(progress: number): number
	local step = Social.StormSummon.ProgressStep
	return math.clamp(math.floor(progress / step) * step, 0, 1)
end

local function tick(dt: number)
	local cfg = Social.StormSummon
	local zones = getZones()
	local byZone: { [BasePart]: { Player } } = {}
	local zoneOf: { [Player]: BasePart } = {}

	for _, player in Players:GetPlayers() do
		if isFishing(player) then
			local root = getAliveRoot(player)
			local zone = if root then zoneAt(zones, root.Position) else nil
			if zone then
				zoneOf[player] = zone
				local list = byZone[zone]
				if not list then
					list = {}
					byZone[zone] = list
				end
				table.insert(list, player)
			end
		end
	end

	local now = Workspace:GetServerTimeNow()
	local stormNow = WeatherService.GetWeather() == Social.GetSummonWeather()
	local canBuild = not stormNow and now >= readyAt

	for zone in sustain do
		local list = byZone[zone]
		if not canBuild or not list or #list < cfg.MinAnglers then
			sustain[zone] = nil
		end
	end
	if canBuild then
		for zone, list in byZone do
			if #list >= cfg.MinAnglers then
				sustain[zone] = (sustain[zone] or 0) + dt
				if sustain[zone] >= cfg.SustainSeconds then
					table.clear(sustain)
					trySummon(zone, list)
					break
				end
			end
		end
	end

	for _, player in Players:GetPlayers() do
		local zone = zoneOf[player]
		if zone then
			local list = byZone[zone]
			player:SetAttribute("CoopAnglers", #list)
			local built = sustain[zone]
			player:SetAttribute("CoopSummonProgress", if built then roundProgress(built / cfg.SustainSeconds) else nil)
		else
			player:SetAttribute("CoopAnglers", nil)
			player:SetAttribute("CoopSummonProgress", nil)
		end
	end
end

-- Mythic / Colossal catch: spectacle for everyone, ride-along Luck for those nearby.
local function onCatch(player: Player, context: { [string]: any })
	-- Mythic or rarer: the Secret tier above Mythic gives the same spectacle and ride-along.
	local rarity = context.rarity
	local mythic = type(rarity) == "string"
		and Rarities.Info[rarity :: any] ~= nil
		and Rarities.IsAtLeast(rarity :: any, "Mythic")
	local colossal = context.colossal == true
	if not mythic and not colossal then
		return
	end
	local cfg = Social.RideAlong
	local catcherRoot = getAliveRoot(player)
	local riders: { number } = {}
	if catcherRoot then
		local origin = catcherRoot.Position
		local tierName = if mythic then tostring(rarity) else ""
		local label = if mythic and colossal then `Colossal {tierName}` elseif mythic then tierName else "Colossal"
		for _, other in Players:GetPlayers() do
			local root = if other ~= player then getAliveRoot(other) else nil
			if root and (root.Position - origin).Magnitude <= cfg.Radius then
				SocialBonusService.GrantRideAlong(other)
				table.insert(riders, other.UserId)
				GameEvents.Fire(other, "RideAlong", 1, {
					rarity = context.rarity,
					colossal = colossal,
					catcherId = player.UserId,
				})
				Net.Event("Notify"):FireClient(
					other,
					`Ride-along! {player.DisplayName}'s {label} catch gives you +{cfg.LuckPct}% Luck for {Format.Duration(
						cfg.DurationSeconds
					)}.`,
					"good"
				)
			end
		end
	end
	Net.Event("Social"):FireAllClients("Spectacle", {
		userId = player.UserId,
		rarity = context.rarity,
		colossal = colossal,
		radius = cfg.Radius,
		riders = riders,
	})
end

function CoopService.Init()
	GameEvents.On(function(player: Player, name: string, _amount: number, context: { [string]: any })
		if name == "Catch" then
			onCatch(player, context)
		end
	end)
end

function CoopService.Start()
	setReadyAt(0)
	task.spawn(function()
		while true do
			local dt = task.wait(Social.StormSummon.CheckSeconds)
			tick(dt)
		end
	end)
end

return CoopService
