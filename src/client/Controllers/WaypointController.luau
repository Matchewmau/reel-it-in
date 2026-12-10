--!strict
-- World wayfinding visuals:
--   1. Animated glowing arc Beam during early onboarding (Guide Steps 1-3) guiding
--      the player from their character to the active objective landmark.
--   2. Soft translucent beacon pillar above the player's own Pond<n> when they are
--      more than 55 studs away so they can always spot home across the Basin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Quests = require(Shared.Config.Quests)

local ClientState = require(script.Parent.Parent.ClientState)
local CameraController = require(script.Parent.CameraController)

local AUTO_HIDE_DISTANCE = 14 -- studs: hide guide beam once player reaches landmark
local MAX_GUIDE_STEP = 3 -- onboarding beam shows for Guide Steps 1-3 only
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

local activeGuideStep: number? = nil

-- Helpers -------------------------------------------------------------------------------

local function getActiveGuideStep(snapshot: Types.Snapshot?): number?
	if not snapshot or not snapshot.quests then
		return nil
	end
	for _, quest in snapshot.quests do
		if quest.kind == "Guide" and not quest.done then
			for index, def in Quests.Guide do
				if def.id == quest.id then
					return index
				end
			end
		end
	end
	return nil
end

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

local function resolveGuideTarget(step: number): Vector3?
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return nil
	end

	if step == 1 then
		-- Step 1: Freshwater TravelPoint or first Freshwater FishingZone.
		local travelPoints = map:FindFirstChild("TravelPoints")
		local freshwater = travelPoints and travelPoints:FindFirstChild("Freshwater")
		local pos = positionOf(freshwater)
		if pos then
			return pos
		end
		local zones = map:FindFirstChild("FishingZones")
		if zones then
			for _, zone in zones:GetChildren() do
				if zone:IsA("BasePart") and zone:GetAttribute("Biome") == "Freshwater" then
					return zone.Position
				end
			end
		end
		return nil
	elseif step == 2 then
		-- Step 2: Player's own Pond Spawn (fallback to pond Water).
		local plot = getPlayerPlot()
		if not plot then
			return nil
		end
		local pond = findOwnPond(plot)
		if not pond then
			return nil
		end
		return positionOf(pond:FindFirstChild("Spawn")) or positionOf(pond:FindFirstChild("Water"))
	elseif step == 3 then
		-- Step 3: Hub Fish Appraiser / Vendor (fallback to Hub TravelPoint).
		local vendors = map:FindFirstChild("Vendors")
		if vendors then
			local appraiser = vendors:FindFirstChild("FishAppraiser")
			local pos = positionOf(appraiser)
			if pos then
				return pos
			end
			local firstVendor = vendors:GetChildren()[1]
			local fallbackPos = positionOf(firstVendor)
			if fallbackPos then
				return fallbackPos
			end
		end
		local travelPoints = map:FindFirstChild("TravelPoints")
		return positionOf(travelPoints and travelPoints:FindFirstChild("Hub"))
	end

	return nil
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
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		guideBeam.Enabled = false
		setBeaconVisible(false)
		return
	end

	local now = os.clock()
	local reducedMotion = CameraController.IsReducedMotion()
	local playerPos = root.Position

	-- 1. Onboarding Guide Beam (Steps 1-3)
	local step = activeGuideStep
	local targetPos = if step and step >= 1 and step <= MAX_GUIDE_STEP then resolveGuideTarget(step) else nil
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
		activeGuideStep = getActiveGuideStep(snapshot)
	end)

	localPlayer.CharacterRemoving:Connect(function()
		guideBeam.Enabled = false
		guideBeam.Attachment0 = nil
		if playerAttachment then
			playerAttachment:Destroy()
			playerAttachment = nil
		end
	end)

	RunService.PreRender:Connect(updateVisuals)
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
