--!strict
-- World wayfinding visuals:
--   1. Animated glowing arc Beam through every Guide step (Quests.Guide, 7 steps)
--      from the player to that step's landmark: the river for catches, the
--      player's own pond for placing / expanding, the Fish Appraiser for selling
--      and the Abyss for the first saltwater catch (targets in GoalTracker).
--   2. Soft translucent beacon pillar above the player's own Pond<n> when they are
--      more than 55 studs away so they can always spot home across the Basin.
--
-- Streaming (plan 3.5): ponds, TravelPoints and FishingZones are Persistent, vendors
-- stream in and out (Atomic). A landmark that is not streamed in right now falls back
-- to the last position it was seen at, then to the Hub travel point, so the beam
-- never points at a stale or missing instance. Tagged RII.Waypoint in the MicroProfiler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Performance = require(Shared.Config.Performance)

local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local CameraController = require(script.Parent.CameraController)
local Lod = require(script.Parent.Parent.Visual.Lod)

local AUTO_HIDE_DISTANCE = 14 -- studs: hide guide beam once player reaches landmark
local TARGET_RESOLVE_INTERVAL = 1 -- seconds between map lookups for the beam target
local TARGET_Y_OFFSET = 2.6 -- studs above landmark origin
local PLAYER_Y_OFFSET = 0.6 -- studs above HumanoidRootPart
local BEAM_TEAL = Color3.fromRGB(64, 240, 230)
local BEAM_GOLD = Color3.fromRGB(255, 214, 92)
local BEAM_COLOR_INTERVAL = 0.08 -- seconds between ColorSequence pulse updates (~12 Hz)

local POND_BEACON_SHOW_DISTANCE = 55 -- studs: show home beacon when farther than this
local POND_BEACON_FULL_DISTANCE = 85 -- studs: distance where beacon reaches target opacity
local POND_BEACON_HEIGHT = 110 -- studs tall
local POND_BEACON_OUTER_RADIUS = 2.6
local POND_BEACON_INNER_RADIUS = 1.05
local POND_BEACON_COLOR = Color3.fromRGB(255, 218, 106)
local POND_BEACON_INNER_COLOR = Color3.fromRGB(255, 246, 200)

local WaypointController = {}

local localPlayer = Players.LocalPlayer
local container: Folder

-- Guide beam instances
local targetPart: Part
local targetAttachment: Attachment
local playerAttachment: Attachment? = nil
local guideBeam: Beam
local lastColorUpdate = 0

-- Own pond beacon instances
local beaconOuter: Part
local beaconInner: Part
local beaconVisible = false

local activeGuideTarget: GoalTracker.TargetKind? = nil
local cachedTargetKind: GoalTracker.TargetKind? = nil
local cachedTargetPos: Vector3? = nil
local cachedTargetAt = 0
-- Last exact position of each landmark, for while it is streamed out (they never move).
local lastKnownTarget: { [string]: Vector3 } = {}

-- Helpers -------------------------------------------------------------------------------

local function getPlayerPlot(): number?
	local attrPlot = localPlayer:GetAttribute("Plot")
	if type(attrPlot) == "number" and attrPlot > 0 then
		return attrPlot
	end
	local snapshot = ClientState.Snapshot
	if snapshot and snapshot.plot > 0 then
		return snapshot.plot
	end
	return nil
end

local function findOwnPond(plot: number): Model?
	local map = Workspace:FindFirstChild("Map")
	local ponds = map and map:FindFirstChild("Ponds")
	local pond = ponds and ponds:FindFirstChild("Pond" .. plot)
	if pond and pond:IsA("Model") then
		return pond
	end
	return nil
end

local function positionOf(instance: Instance?): Vector3?
	if not instance then
		return nil
	end
	if instance:IsA("BasePart") then
		return instance.Position
	end
	if instance:IsA("Model") then
		if instance.PrimaryPart then
			return instance.PrimaryPart.Position
		end
		return instance:GetPivot().Position
	end
	return nil
end

-- A fishing spot for `biome`: its TravelPoint marker (placed on the shore), else
-- the first FishingZone of that biome.
local function fishingSpot(map: Instance, biome: string): Vector3?
	local travelPoints = map:FindFirstChild("TravelPoints")
	local pos = positionOf(travelPoints and travelPoints:FindFirstChild(biome))
	if pos then
		return pos
	end
	local zones = map:FindFirstChild("FishingZones")
	if zones then
		for _, zone in zones:GetChildren() do
			if zone:IsA("BasePart") and zone:GetAttribute("Biome") == biome then
				return zone.Position
			end
		end
	end
	return nil
end

-- The vendor whose ProximityPrompt opens HUD panel `panel` (contract:
-- Workspace.Map.Vendors.* prompt attribute OpenPanel). Nil while it is streamed out.
local function vendorSpot(map: Instance, panel: string): Vector3?
	local vendors = map:FindFirstChild("Vendors")
	if vendors then
		for _, vendor in vendors:GetChildren() do
			for _, descendant in vendor:GetDescendants() do
				if descendant:IsA("ProximityPrompt") and descendant:GetAttribute("OpenPanel") == panel then
					return positionOf(vendor)
				end
			end
		end
	end
	return nil
end

local function hubSpot(map: Instance): Vector3?
	local travelPoints = map:FindFirstChild("TravelPoints")
	return positionOf(travelPoints and travelPoints:FindFirstChild("Hub"))
end

-- The exact landmark position if it is in the world now, else nil.
local function exactGuideTarget(map: Instance, target: GoalTracker.TargetKind): Vector3?
	if target == "FreshwaterSpot" then
		return fishingSpot(map, "Freshwater")
	elseif target == "SaltwaterSpot" then
		-- F2 guide step "Catch a fish in the Abyss": the Abyss whatever bait is equipped.
		return fishingSpot(map, "Saltwater")
	elseif target == "FishingSpot" then
		return fishingSpot(map, GoalTracker.FishingBiome(ClientState.Snapshot))
	elseif target == "OwnPond" then
		local plot = getPlayerPlot()
		local pond = if plot then findOwnPond(plot) else nil
		if not pond then
			return nil
		end
		return positionOf(pond:FindFirstChild("Spawn")) or positionOf(pond:FindFirstChild("Water"))
	elseif target == "VendorBackpack" then
		return vendorSpot(map, "Backpack")
	elseif target == "VendorShop" then
		return vendorSpot(map, "Shop")
	end
	return nil
end

local function resolveGuideTarget(target: GoalTracker.TargetKind): Vector3?
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return nil
	end
	local exact = exactGuideTarget(map, target)
	if exact then
		lastKnownTarget[target] = exact
		return exact
	end
	-- Streamed out (or not built): where it was last seen, else the Hub.
	return lastKnownTarget[target] or hubSpot(map)
end

-- The world targets never move, so resolve at most once per TARGET_RESOLVE_INTERVAL
-- (or when the guide step changes) instead of scanning the map every frame.
local function currentGuideTarget(now: number): Vector3?
	local target: GoalTracker.TargetKind? = activeGuideTarget
	if not target then
		return nil
	end
	if target ~= cachedTargetKind or now - cachedTargetAt >= TARGET_RESOLVE_INTERVAL then
		cachedTargetKind = target
		cachedTargetAt = now
		cachedTargetPos = resolveGuideTarget(target)
	end
	return cachedTargetPos
end

local function ensurePlayerAttachment(root: BasePart): Attachment
	if playerAttachment and playerAttachment.Parent == root then
		return playerAttachment
	end
	if playerAttachment then
		playerAttachment:Destroy()
		playerAttachment = nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "WaypointOrigin"
	attachment.Position = Vector3.new(0, PLAYER_Y_OFFSET, 0)
	attachment.Parent = root
	playerAttachment = attachment
	guideBeam.Attachment0 = attachment
	return attachment
end

local function setBeaconVisible(visible: boolean)
	if beaconVisible == visible then
		return
	end
	beaconVisible = visible
	local parent: Instance? = if visible then container else nil
	beaconOuter.Parent = parent
	beaconInner.Parent = parent
end

local function makeBeaconCylinder(name: string, radius: number, color: Color3): Part
	local pillar = Instance.new("Part")
	pillar.Name = name
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Size = Vector3.new(POND_BEACON_HEIGHT, radius * 2, radius * 2)
	pillar.Color = color
	pillar.Material = Enum.Material.Neon
	pillar.Transparency = 1
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.CastShadow = false
	return pillar
end

-- Per-frame visual update ---------------------------------------------------------------

local waypointEnabled = true

local function updateVisuals()
	if not waypointEnabled then
		guideBeam.Enabled = false
		setBeaconVisible(false)
		return
	end
	local root = Lod.LocalRoot()
	if not root then
		guideBeam.Enabled = false
		setBeaconVisible(false)
		return
	end

	local now = os.clock()
	local reducedMotion = CameraController.IsReducedMotion()
	local playerPos = root.Position

	-- 1. Onboarding Guide Beam (every guide step)
	local targetPos = currentGuideTarget(now)
	if targetPos then
		local distance = (targetPos - playerPos).Magnitude
		if distance > AUTO_HIDE_DISTANCE then
			local origin = ensurePlayerAttachment(root)
			targetPart.CFrame = CFrame.new(targetPos + Vector3.new(0, TARGET_Y_OFFSET, 0))

			-- Orient Attachment0 +X straight up and Attachment1 -X straight up so the
			-- Beam curves gracefully upward into an elevated guide arc.
			origin.WorldAxis = Vector3.yAxis
			targetAttachment.WorldAxis = -Vector3.yAxis

			local pulse = if reducedMotion then 0.5 else (math.sin(now * 3.4) * 0.5 + 0.5)
			local arcSway = if reducedMotion then 0 else math.sin(now * 2.2) * 0.8
			local arcHeight = math.clamp(distance * 0.18, 4, 22) + arcSway
			guideBeam.CurveSize0 = arcHeight
			guideBeam.CurveSize1 = arcHeight
			guideBeam.Width0 = 0.45 + pulse * 0.2
			guideBeam.Width1 = 0.7 + pulse * 0.3

			if now - lastColorUpdate >= BEAM_COLOR_INTERVAL then
				lastColorUpdate = now
				local c0 = BEAM_TEAL:Lerp(BEAM_GOLD, pulse)
				local c1 = BEAM_GOLD:Lerp(BEAM_TEAL, pulse * 0.65)
				guideBeam.Color = ColorSequence.new(c0, c1)
			end

			guideBeam.Enabled = true
		else
			guideBeam.Enabled = false
		end
	else
		guideBeam.Enabled = false
	end

	-- 2. Subtle Own-Pond Beacon Pillar (> 55 studs away)
	local plot = getPlayerPlot()
	local pond = if plot then findOwnPond(plot) else nil
	local water = if pond then pond:FindFirstChild("Water") else nil
	if water and water:IsA("BasePart") then
		local waterPos = water.Position
		local pondDist = (waterPos - playerPos).Magnitude
		if pondDist > POND_BEACON_SHOW_DISTANCE then
			local fade = math.clamp(
				(pondDist - POND_BEACON_SHOW_DISTANCE) / (POND_BEACON_FULL_DISTANCE - POND_BEACON_SHOW_DISTANCE),
				0,
				1
			)
			local breath = if reducedMotion then 0 else math.sin(now * 1.9) * 0.04
			local centerY = waterPos.Y + water.Size.Y * 0.5 + POND_BEACON_HEIGHT * 0.5 + 2
			local center = Vector3.new(waterPos.X, centerY, waterPos.Z)
			local cf = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
			beaconOuter.CFrame = cf
			beaconInner.CFrame = cf
			beaconOuter.Transparency = math.clamp(1 - (0.20 + breath) * fade, 0.72, 1)
			beaconInner.Transparency = math.clamp(1 - (0.34 + breath) * fade, 0.58, 1)
			setBeaconVisible(true)
		else
			setBeaconVisible(false)
		end
	else
		setBeaconVisible(false)
	end
end

-- Lifecycle -----------------------------------------------------------------------------

function WaypointController.Init()
	container = Instance.new("Folder")
	container.Name = "WaypointVisuals"
	container.Parent = Workspace

	targetPart = Instance.new("Part")
	targetPart.Name = "WaypointTarget"
	targetPart.Size = Vector3.one
	targetPart.CFrame = CFrame.new(0, -500, 0)
	targetPart.Transparency = 1
	targetPart.Anchored = true
	targetPart.CanCollide = false
	targetPart.CanQuery = false
	targetPart.CanTouch = false
	targetPart.CastShadow = false
	targetPart.Parent = container

	targetAttachment = Instance.new("Attachment")
	targetAttachment.Name = "TargetAttachment"
	targetAttachment.Parent = targetPart

	guideBeam = Instance.new("Beam")
	guideBeam.Name = "OnboardingGuideBeam"
	guideBeam.Attachment1 = targetAttachment
	guideBeam.Texture = ""
	guideBeam.FaceCamera = true
	guideBeam.Segments = 20
	guideBeam.LightEmission = 1
	guideBeam.LightInfluence = 0
	guideBeam.Color = ColorSequence.new(BEAM_TEAL, BEAM_GOLD)
	guideBeam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.18, 0.14),
		NumberSequenceKeypoint.new(0.82, 0.14),
		NumberSequenceKeypoint.new(1, 0.55),
	})
	guideBeam.Width0 = 0.55
	guideBeam.Width1 = 0.85
	guideBeam.Enabled = false
	guideBeam.Parent = targetPart

	beaconOuter = makeBeaconCylinder("OwnPondBeaconOuter", POND_BEACON_OUTER_RADIUS, POND_BEACON_COLOR)
	beaconInner = makeBeaconCylinder("OwnPondBeaconInner", POND_BEACON_INNER_RADIUS, POND_BEACON_INNER_COLOR)
end

function WaypointController.Start()
	ClientState.OnState(function(snapshot: Types.Snapshot)
		local step = GoalTracker.GuideStep(snapshot)
		activeGuideTarget = if step and not step.quest.done then step.target else nil
	end)

	localPlayer.CharacterRemoving:Connect(function()
		guideBeam.Enabled = false
		guideBeam.Attachment0 = nil
		if playerAttachment then
			playerAttachment:Destroy()
			playerAttachment = nil
		end
	end)

	RunService.PreRender:Connect(function()
		debug.profilebegin(Performance.ProfilerTags.Waypoint)
		updateVisuals()
		debug.profileend()
	end)
end

function WaypointController.SetEnabled(enabled: boolean)
	waypointEnabled = enabled
	if not enabled then
		if guideBeam then
			guideBeam.Enabled = false
		end
		setBeaconVisible(false)
	end
end

return WaypointController
