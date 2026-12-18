--!strict
-- F4 Shoal Runs, client side (retention build plan, Group A). Read-only: everything comes from
-- ShoalService's Workspace attributes (ShoalZone, ShoalEndsAt, ShoalProgress, ShoalGoal,
-- ShoalNext, ShoalNextAt) and the player's own ShoalCatches / ShoalHauled.
--
--   * The world marker on the running shoal's zone: a pale ring on the water, a boiling-water
--     bubble emitter (Shoals.Fx.ParticlesPerSecond, halved by Lod.ParticleScale) and a few blocky
--     gulls circling overhead. Low VFX keeps only the ring; Reduced Motion stops the ring's pulse
--     and holds the gulls still. Drawn into a client-only Workspace folder, never replicated.
--   * ChipInfo(): the text and bar LiveEventController shows in its top-centre chip (forecast
--     "Shoal at the Abyss in 2:31", then "SHOAL RUN" with the shared haul bar and the player's
--     own count). LiveEventController drives this controller's Init / Start (it owns the chip),
--     so init.client.luau stays untouched by the parallel retention groups.
--   * IsInRunningZone(position): for SocialController's "fishing a shoal alone" invite card.
--   * "ShoalHaul" on the Social remote: a small burst at the player (the toast is the server's
--     Notify, so it also shows with banners off).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Shoals = require(Shared.Config.Shoals)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Kit = require(script.Parent.Parent.UI.Kit)
local Effects = require(script.Parent.Parent.Visual.Effects)
local Lod = require(script.Parent.Parent.Visual.Lod)

type ZoneDef = Shoals.ZoneDef

export type ChipInfo = {
	title: string,
	detail: string?,
	progress: number?, -- 0..1 for the haul bar; nil = no bar (forecast)
	running: boolean,
}

local C = Kit.Color
local player = Players.LocalPlayer

local BUBBLE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds" -- as WaterfallVisualController
local RING_COLOR = C.Foam -- white water, not a rarity or Gold hue
local GULL_COLOR = Color3.fromRGB(238, 240, 236)
local GULL_WING_COLOR = Color3.fromRGB(196, 204, 210)
local RING_THICKNESS = 0.2
local RING_TRANSPARENCY = 0.55
local RING_PULSE_TRANSPARENCY = 0.8
local RING_RADIUS_SHARE = 0.42 -- of the zone's smaller horizontal side
local RAY_EXTRA = 60 -- studs below the zone volume the water search still looks
local GULL_SCALE = 1.4
local WING_FLAP_DEGREES = 22
local WING_FLAP_SECONDS = 0.9 -- about 1 Hz at most (no fast flicker)

local ShoalController = {}

local fxFolder: Folder? = nil
local shownZone: string? = nil
local ringTween: Tween? = nil
local gulls: { Model } = {}
local gullCenter = Vector3.zero
local gullRadius = 0
local zoneCenter = Vector3.zero
local started = false

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function numberAttr(name: string): number?
	local value = Workspace:GetAttribute(name)
	return if type(value) == "number" and value == value then value else nil
end

local function zonePartFor(zone: ZoneDef): BasePart?
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("FishingZones")
	local part = folder and folder:FindFirstChild(zone.id)
	return if part and part:IsA("BasePart") then part else nil
end

local function runningZone(): ZoneDef?
	local zone = Shoals.GetZone(Workspace:GetAttribute("ShoalZone"))
	local endsAt = numberAttr("ShoalEndsAt")
	if zone and endsAt and endsAt > serverNow() then
		return zone
	end
	return nil
end

-- World marker ------------------------------------------------------------------------------

local function clearFx()
	if ringTween then
		ringTween:Cancel()
		ringTween = nil
	end
	table.clear(gulls)
	local folder = fxFolder
	if folder then
		folder:Destroy()
	end
	fxFolder = nil
	shownZone = nil
end

local function plainPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
	return part
end

-- The water (or ground) under the zone: fishable water is queryable (CLAUDE.md contract), the
-- zone volumes, characters and our own effects are skipped.
local function waterLevel(part: BasePart, folder: Folder): number
	local top = part.Position.Y + part.Size.Y / 2
	local exclude: { Instance } = { folder }
	local zones = part.Parent
	if zones then
		table.insert(exclude, zones)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local origin = Vector3.new(part.Position.X, top + 2, part.Position.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -(part.Size.Y + RAY_EXTRA), 0), params)
	return if hit then hit.Position.Y else part.Position.Y - part.Size.Y / 2
end

local function buildGull(parent: Instance, index: number): Model
	local model = Instance.new("Model")
	model.Name = "ShoalGull" .. index
	local body = plainPart("Body", Vector3.new(0.6, 0.5, 1.6) * GULL_SCALE, GULL_COLOR, model)
	local left = plainPart("LeftWing", Vector3.new(1.6, 0.15, 0.7) * GULL_SCALE, GULL_WING_COLOR, model)
	local right = plainPart("RightWing", Vector3.new(1.6, 0.15, 0.7) * GULL_SCALE, GULL_WING_COLOR, model)
	local beak = plainPart("Beak", Vector3.new(0.2, 0.2, 0.4) * GULL_SCALE, C.Sun:Lerp(C.Coral, 0.3), model)
	model.PrimaryPart = body
	-- Positions are set every frame from the body CFrame (see stepGulls); park them for now.
	left.CFrame = body.CFrame
	right.CFrame = body.CFrame
	beak.CFrame = body.CFrame
	model.Parent = parent
	return model
end

local function placeGull(model: Model, cf: CFrame, flap: number)
	local body = model.PrimaryPart
	local left = model:FindFirstChild("LeftWing") :: BasePart?
	local right = model:FindFirstChild("RightWing") :: BasePart?
	local beak = model:FindFirstChild("Beak") :: BasePart?
	if not body or not left or not right or not beak then
		return
	end
	local half = body.Size.X / 2
	local wing = left.Size.X / 2
	body.CFrame = cf
	left.CFrame = cf * CFrame.new(-half, 0, 0) * CFrame.Angles(0, 0, math.rad(flap)) * CFrame.new(-wing, 0, 0)
	right.CFrame = cf * CFrame.new(half, 0, 0) * CFrame.Angles(0, 0, -math.rad(flap)) * CFrame.new(wing, 0, 0)
	beak.CFrame = cf * CFrame.new(0, 0, -body.Size.Z / 2 - beak.Size.Z / 2)
end

local function gullFrame(index: number, t: number): (CFrame, number)
	local count = math.max(1, #gulls)
	local phase = (index - 1) / count * math.pi * 2
	local angle = phase + t / Shoals.Fx.GullOrbitSeconds * math.pi * 2
	local position = gullCenter
		+ Vector3.new(math.cos(angle) * gullRadius, math.sin(angle * 2) * 1.2, math.sin(angle) * gullRadius)
	-- Facing the direction of travel (counter-clockwise seen from above), banked a little inward.
	local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
	local cf = CFrame.lookAt(position, position + tangent) * CFrame.Angles(0, 0, math.rad(12))
	local flap = math.sin(t / WING_FLAP_SECONDS * math.pi * 2) * WING_FLAP_DEGREES
	return cf, flap
end

local function stepGulls()
	if #gulls == 0 then
		return
	end
	local still = Kit.ReducedMotion()
	if not still and Lod.CameraDistance(zoneCenter) > Shoals.Fx.DrawDistance then
		return
	end
	local t = if still then 0 else os.clock()
	for index, gull in gulls do
		local cf, flap = gullFrame(index, t)
		placeGull(gull, cf, if still then 0 else flap)
	end
end

local function pulseRing(ring: Part)
	if ringTween then
		ringTween:Cancel()
		ringTween = nil
	end
	ring.Transparency = RING_TRANSPARENCY
	if Kit.ReducedMotion() then
		return
	end
	local tween = TweenService:Create(
		ring,
		TweenInfo.new(Shoals.Fx.RingPulseSeconds / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = RING_PULSE_TRANSPARENCY }
	)
	ringTween = tween
	tween:Play()
end

local function buildFx(zone: ZoneDef)
	clearFx()
	local part = zonePartFor(zone)
	if not part then
		return -- no map (empty test place) or the zone was renamed: the chip still shows
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShoalFx"
	folder.Parent = Workspace
	fxFolder = folder
	shownZone = zone.id

	local y = waterLevel(part, folder)
	local radius = math.min(part.Size.X, part.Size.Z) * RING_RADIUS_SHARE
	zoneCenter = Vector3.new(part.Position.X, y, part.Position.Z)

	local ring = plainPart("ShoalRing", Vector3.new(RING_THICKNESS, radius * 2, radius * 2), RING_COLOR, folder)
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.CFrame = CFrame.new(zoneCenter + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pulseRing(ring)

	if Lod.LowVfx() then
		return -- Low VFX: the ring alone
	end

	local boil = plainPart("ShoalBoil", Vector3.new(radius * 1.6, 0.2, radius * 1.6), RING_COLOR, folder)
	boil.Transparency = 1
	boil.CFrame = CFrame.new(zoneCenter)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "ShoalBubbles"
	bubbles.Texture = BUBBLE_TEXTURE
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.SpreadAngle = Vector2.new(20, 20)
	bubbles.Speed = NumberRange.new(2, 5)
	bubbles.Lifetime = NumberRange.new(0.8, 1.6)
	bubbles.LightEmission = 0.4
	bubbles.Color = ColorSequence.new(RING_COLOR)
	bubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1.4),
	})
	bubbles.Rate = Shoals.Fx.ParticlesPerSecond * Lod.ParticleScale()
	bubbles.Parent = boil

	gullCenter = zoneCenter + Vector3.new(0, Shoals.Fx.GullHeight, 0)
	gullRadius = radius * 0.6
	for index = 1, Shoals.Fx.Gulls do
		table.insert(gulls, buildGull(folder, index))
	end
	stepGulls()
end

local function refreshFx()
	local zone = runningZone()
	if not zone then
		if shownZone then
			clearFx()
		end
		return
	end
	if shownZone ~= zone.id then
		buildFx(zone)
	end
end

-- Chip ------------------------------------------------------------------------------------------

-- What LiveEventController's chip shows for shoals right now, or nil (nothing to say).
function ShoalController.ChipInfo(): ChipInfo?
	local now = serverNow()
	local zone = runningZone()
	if zone then
		local endsAt = numberAttr("ShoalEndsAt") or now
		local progress = numberAttr("ShoalProgress") or 0
		local goal = math.max(1, numberAttr("ShoalGoal") or Shoals.GoalFor(1))
		local mine = player:GetAttribute("ShoalCatches")
		local count = if type(mine) == "number" then mine else 0
		local need = Shoals.MinCatchesForHaul
		local personal: string
		if player:GetAttribute("ShoalHauled") == true then
			personal = "Haul collected!"
		elseif progress >= goal then
			personal = if count >= need then "Haul full!" else `Haul full: land {need - count} more to collect`
		elseif count > 0 then
			personal = `You {math.min(count, need)}/{need} fish`
		else
			personal = "Bites come sooner there"
		end
		return {
			title = `SHOAL RUN at {zone.name} · {Format.Duration(endsAt - now)}`,
			detail = `Haul {math.min(progress, goal)}/{goal} · {personal}`,
			progress = math.clamp(progress / goal, 0, 1),
			running = true,
		}
	end
	local nextZone = Shoals.GetZone(Workspace:GetAttribute("ShoalNext"))
	local nextAt = numberAttr("ShoalNextAt")
	if nextZone and nextAt and nextAt > now and nextAt - now <= Shoals.ForecastSeconds + 1 then
		return {
			title = `Shoal at {nextZone.name} in {Format.Duration(nextAt - now)}`,
			detail = nil,
			progress = nil,
			running = false,
		}
	end
	return nil
end

-- True when `position` is inside the running shoal's zone volume (padding included).
function ShoalController.IsInRunningZone(position: Vector3): boolean
	local zone = runningZone()
	local part = if zone then zonePartFor(zone) else nil
	if not part then
		return false
	end
	local pad = Shoals.ZonePadding
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(localPos.X) <= half.X + pad
		and math.abs(localPos.Y) <= half.Y + pad
		and math.abs(localPos.Z) <= half.Z + pad
end

-- The running shoal's display name ("the Abyss"), or nil.
function ShoalController.RunningZoneName(): string?
	local zone = runningZone()
	return if zone then zone.name else nil
end

function ShoalController.Init() end

function ShoalController.Start()
	if started then
		return
	end
	started = true
	for _, name in { "ShoalZone", "ShoalEndsAt" } do
		Workspace:GetAttributeChangedSignal(name):Connect(refreshFx)
	end
	-- Low VFX or Reduced Motion changed: rebuild the marker at the new level.
	local function rebuild()
		if shownZone then
			local zone = runningZone()
			clearFx()
			if zone then
				buildFx(zone)
			end
		end
	end
	Lod.OnChanged(rebuild)
	local lastMotion = ClientSettings.ReducesMotion()
	ClientSettings.OnChanged(function(settings: ClientSettings.Settings)
		local motion = ClientSettings.ReducesMotion(settings)
		if motion ~= lastMotion then -- volume sliders and other settings leave the marker alone
			lastMotion = motion
			task.defer(rebuild)
		end
	end)
	RunService.Heartbeat:Connect(stepGulls)
	task.spawn(function()
		while true do
			task.wait(1)
			refreshFx() -- also clears the marker when ShoalEndsAt passes between attribute changes
		end
	end)
	refreshFx()

	Net.Event("Social").OnClientEvent:Connect(function(kind: any, _data: any)
		if kind ~= "ShoalHaul" or Lod.LowVfx() then
			return
		end
		local root = Lod.LocalRoot()
		if root then
			Effects.Burst(root.Position + Vector3.new(0, 2, 0), C.Kelp, 1.4)
		end
	end)
end

return ShoalController
