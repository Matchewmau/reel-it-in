--!strict
-- Client-side world VFX: particle-driven splashes & bursts (zero cube part spam),
-- water ripples, dramatic rare-catch skybeams, blocky catch-reveal voxel bursts,
-- and motion trail helpers.
-- Strictly mobile-budgeted and purely cosmetic.

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

export type TrailHandle = {
	Trail: Trail,
	A0: Attachment,
	A1: Attachment,
}

local Effects = {}

local FOLDER_NAME = "Effects"
local ANCHOR_NAME = "EffectsAnchor"
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local WATER_LIGHT = Color3.fromRGB(238, 250, 255)
local WATER_MID = Color3.fromRGB(150, 214, 255)
local WATER_DEEP = Color3.fromRGB(86, 190, 236)

local DEFAULT_SKYBEAM_DURATION = 4.0
local DEFAULT_TRAIL_LIFETIME = 0.32

-- Line snap (lost fish)
local SNAP_LINE_COLOR = Color3.fromRGB(240, 244, 250)
local SNAP_HOT = Color3.fromRGB(255, 176, 92)
local SNAP_LINE_WIDTH = 0.08
local SNAP_BREAK_AT = 0.62 -- fraction of the way from rod tip to bobber where the line parts
local SNAP_SHARDS = 6

local snapRng = Random.new()
local cachedAnchor: Part? = nil

local function getFolder(): Folder
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = Workspace
	return created
end

-- Single shared invisible anchored Part hosting temporary world-space Attachments
-- so Splash/Burst emit layered ParticleEmitters without spawning physical cube parts.
local function getAnchor(): Part
	if cachedAnchor and cachedAnchor.Parent ~= nil then
		return cachedAnchor
	end
	local root = getFolder()
	local existing = root:FindFirstChild(ANCHOR_NAME)
	if existing and existing:IsA("Part") then
		cachedAnchor = existing
		return existing
	end
	local anchor = Instance.new("Part")
	anchor.Name = ANCHOR_NAME
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.identity
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Parent = root
	cachedAnchor = anchor
	return anchor
end

local function createWorldAttachment(position: Vector3, cleanupAfter: number): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "EffectPoint"
	attachment.WorldPosition = position
	attachment.Parent = getAnchor()
	task.delay(cleanupAfter, function()
		if attachment.Parent ~= nil then
			attachment:Destroy()
		end
	end)
	return attachment
end

-- Tweens a part and destroys it when the tween ends.
local function fling(part: Part, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(part, info, goal)
	tween.Completed:Once(function()
		if part.Parent ~= nil then
			part:Destroy()
		end
	end)
	tween:Play()
end

local function makeRing(
	name: string,
	position: Vector3,
	startDiameter: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	startTransparency: number,
	parent: Instance?
): Part
	local ring = Instance.new("Part")
	ring.Name = name
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(thickness, startDiameter, startDiameter)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = color
	ring.Material = material
	ring.Transparency = startTransparency
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = parent or getFolder()
	return ring
end

-- Layered water droplet fountain + seafoam spray + expanding surface ring.
-- `scale` 1 suits a bobber; use 2-3 for a big fish breaking the surface.
function Effects.Splash(position: Vector3, scale: number)
	local s = math.clamp(scale, 0.4, 5)
	local attachment = createWorldAttachment(position + Vector3.new(0, 0.15, 0), 0.9)

	local droplets = Instance.new("ParticleEmitter")
	droplets.Name = "SplashDroplets"
	droplets.EmissionDirection = Enum.NormalId.Top
	droplets.Orientation = Enum.ParticleOrientation.VelocityParallel
	droplets.Squash = NumberSequence.new(0.45)
	droplets.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, WATER_LIGHT),
		ColorSequenceKeypoint.new(0.55, WATER_MID),
		ColorSequenceKeypoint.new(1, WATER_DEEP),
	})
	droplets.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28 * s),
		NumberSequenceKeypoint.new(0.7, 0.2 * s),
		NumberSequenceKeypoint.new(1, 0.04 * s),
	})
	droplets.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.75, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	droplets.Speed = NumberRange.new(10 * s, 20 * s)
	droplets.SpreadAngle = Vector2.new(38, 38)
	droplets.Acceleration = Vector3.new(0, -48, 0)
	droplets.Lifetime = NumberRange.new(0.38, 0.68)
	droplets.LightEmission = 0.2
	droplets.Rate = 0
	droplets.Parent = attachment
	droplets:Emit(math.clamp(math.floor(10 + s * 4), 10, 18))

	local foam = Instance.new("ParticleEmitter")
	foam.Name = "SplashFoam"
	foam.Texture = SMOKE_TEXTURE
	foam.EmissionDirection = Enum.NormalId.Top
	foam.Color = ColorSequence.new(WATER_LIGHT, WATER_MID)
	foam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45 * s),
		NumberSequenceKeypoint.new(1, 1.8 * s),
	})
	foam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.48),
		NumberSequenceKeypoint.new(0.6, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	foam.Speed = NumberRange.new(2.2 * s, 5.2 * s)
	foam.SpreadAngle = Vector2.new(75, 75)
	foam.Drag = 4.5
	foam.RotSpeed = NumberRange.new(-60, 60)
	foam.Lifetime = NumberRange.new(0.3, 0.55)
	foam.LightEmission = 0.15
	foam.Rate = 0
	foam.Parent = attachment
	foam:Emit(math.clamp(math.floor(4 + s * 2), 4, 6))

	local ring = makeRing(
		"SplashRing",
		position + Vector3.new(0, 0.08, 0),
		1.1 * s,
		0.1,
		WATER_LIGHT,
		Enum.Material.SmoothPlastic,
		0.32
	)
	fling(ring, TweenInfo.new(0.58, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.04, 6.2 * s, 6.2 * s),
		Transparency = 1,
	})
end

-- Layered glowing star sparkles + radial streak sparks + crisp neon shockwave ring.
-- Used for catches, rare reveals, and pond blessings.
function Effects.Burst(position: Vector3, color: Color3, scale: number)
	local s = math.clamp(scale, 0.4, 5)
	local attachment = createWorldAttachment(position, 0.95)
	local brightTint = color:Lerp(Color3.new(1, 1, 1), 0.55)

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "BurstSparkles"
	sparkles.Texture = SPARKLE_TEXTURE
	sparkles.Color = ColorSequence.new(brightTint, color)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.48 * s),
		NumberSequenceKeypoint.new(0.45, 0.36 * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Speed = NumberRange.new(7 * s, 16 * s)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Drag = 4.5
	sparkles.RotSpeed = NumberRange.new(-180, 180)
	sparkles.Lifetime = NumberRange.new(0.42, 0.78)
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Rate = 0
	sparkles.Parent = attachment
	sparkles:Emit(math.clamp(math.floor(10 + s * 4), 10, 18))

	local streaks = Instance.new("ParticleEmitter")
	streaks.Name = "BurstStreaks"
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Squash = NumberSequence.new(1.1)
	streaks.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	streaks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2 * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	streaks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	streaks.Speed = NumberRange.new(12 * s, 22 * s)
	streaks.SpreadAngle = Vector2.new(180, 180)
	streaks.Drag = 6
	streaks.Lifetime = NumberRange.new(0.24, 0.46)
	streaks.LightEmission = 1
	streaks.LightInfluence = 0
	streaks.Rate = 0
	streaks.Parent = attachment
	streaks:Emit(math.clamp(math.floor(4 + s * 2), 4, 6))

	local ring = makeRing("BurstRing", position, 0.9 * s, 0.14, color, Enum.Material.Neon, 0.2)
	fling(ring, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, 6.4 * s, 6.4 * s),
		Transparency = 1,
	})
end

-- Lightweight single expanding translucent cylinder ring on the water surface
-- (cheap for ambient rain/pond ripples).
function Effects.Ripple(position: Vector3, scale: number, color: Color3?)
	local ring = makeRing(
		"Ripple",
		position + Vector3.new(0, 0.05, 0),
		0.55 * scale,
		0.08,
		color or WATER_LIGHT,
		Enum.Material.SmoothPlastic,
		0.45
	)
	fling(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.04, 3.4 * scale, 3.4 * scale),
		Transparency = 1,
	})
end

-- Dramatic vertical rarity skybeam + expanding surface ring + rising sparkles
-- for Epic+/Mythic/Colossal rare catch server spectacles. Auto-destroyed after `duration`.
function Effects.Skybeam(position: Vector3, color: Color3, duration: number?, scale: number?)
	local dur = math.max(duration or DEFAULT_SKYBEAM_DURATION, 0.8)
	local s = math.clamp(scale or 1, 0.5, 3)
	local beamHeight = 140

	local container = Instance.new("Folder")
	container.Name = "Skybeam"
	container.Parent = getFolder()

	local beamCenter = position + Vector3.new(0, beamHeight * 0.5, 0)

	local outer = Instance.new("Part")
	outer.Name = "OuterBeam"
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(beamHeight, 0.4 * s, 0.4 * s)
	outer.CFrame = CFrame.new(beamCenter) * CFrame.Angles(0, 0, math.rad(90))
	outer.Color = color
	outer.Material = Enum.Material.Neon
	outer.Transparency = 0.3
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false
	outer.CastShadow = false
	outer.Parent = container

	local core = Instance.new("Part")
	core.Name = "InnerBeam"
	core.Shape = Enum.PartType.Cylinder
	core.Size = Vector3.new(beamHeight, 0.2 * s, 0.2 * s)
	core.CFrame = CFrame.new(beamCenter) * CFrame.Angles(0, 0, math.rad(90))
	core.Color = color:Lerp(Color3.new(1, 1, 1), 0.65)
	core.Material = Enum.Material.Neon
	core.Transparency = 0.08
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.Parent = container

	-- Snap-in swell then graceful narrow & fade.
	local swellTime = math.min(0.24, dur * 0.15)
	local holdTime = math.max(0.15, dur * 0.45)
	local fadeTime = math.max(0.3, dur - swellTime - holdTime)

	TweenService:Create(outer, TweenInfo.new(swellTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(beamHeight, 3.6 * s, 3.6 * s),
		Transparency = 0.25,
	}):Play()
	TweenService:Create(core, TweenInfo.new(swellTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(beamHeight, 1.3 * s, 1.3 * s),
		Transparency = 0.06,
	}):Play()

	-- Base anchor for PointLight + rising rarity sparkles.
	local base = Instance.new("Part")
	base.Name = "BeamBase"
	base.Size = Vector3.one
	base.CFrame = CFrame.new(position + Vector3.new(0, 1.5, 0))
	base.Transparency = 1
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.CanTouch = false
	base.CastShadow = false
	base.Parent = container

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 24 * s
	light.Brightness = 2.4
	light.Shadows = false
	light.Parent = base

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "BeamSparkles"
	emitter.Texture = SPARKLE_TEXTURE
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55 * s),
		NumberSequenceKeypoint.new(0.7, 0.35 * s),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Speed = NumberRange.new(12, 24)
	emitter.SpreadAngle = Vector2.new(16, 16)
	emitter.RotSpeed = NumberRange.new(-140, 140)
	emitter.Lifetime = NumberRange.new(0.8, 1.4)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Rate = 18
	emitter.Parent = base
	emitter:Emit(14)

	-- Double expanding ground/water shockwave rings.
	local ring1 = makeRing(
		"BeamRing",
		position + Vector3.new(0, 0.12, 0),
		1.4 * s,
		0.16,
		color,
		Enum.Material.Neon,
		0.15,
		container
	)
	fling(ring1, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, 13 * s, 13 * s),
		Transparency = 1,
	})
	task.delay(0.24, function()
		if container.Parent == nil then
			return
		end
		local ring2 = makeRing(
			"BeamRingEcho",
			position + Vector3.new(0, 0.1, 0),
			1.2 * s,
			0.12,
			color:Lerp(Color3.new(1, 1, 1), 0.4),
			Enum.Material.Neon,
			0.3,
			container
		)
		fling(ring2, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.04, 10 * s, 10 * s),
			Transparency = 1,
		})
	end)

	task.delay(swellTime + holdTime, function()
		if container.Parent == nil then
			return
		end
		emitter.Enabled = false
		local fadeInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(outer, fadeInfo, {
			Size = Vector3.new(beamHeight, 0.15, 0.15),
			Transparency = 1,
		}):Play()
		TweenService:Create(core, fadeInfo, {
			Size = Vector3.new(beamHeight, 0.05, 0.05),
			Transparency = 1,
		}):Play()
		TweenService:Create(light, fadeInfo, { Brightness = 0 }):Play()
	end)

	task.delay(dur, function()
		if container.Parent ~= nil then
			container:Destroy()
		end
	end)
end

local function linePiece(a: Vector3, b: Vector3, color: Color3, parent: Instance): Part
	local piece = Instance.new("Part")
	piece.Name = "SnappedLine"
	piece.Size = Vector3.new(SNAP_LINE_WIDTH, SNAP_LINE_WIDTH, math.max((b - a).Magnitude, 0.05))
	piece.CFrame = CFrame.lookAt((a + b) / 2, b)
	piece.Color = color
	piece.Material = Enum.Material.Neon
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Parent = parent
	return piece
end

-- A fishing line snapping on a lost fish: a hot flash where it broke, the two
-- loose ends whipping apart (one recoils up to the rod, one sinks to the water)
-- and a handful of blocky shards. `from` is the rod tip, `to` the bobber.
-- Budget: 2 line parts + SNAP_SHARDS cubes + one 8-particle burst, all gone in < 0.6 s.
function Effects.LineSnap(from: Vector3, to: Vector3)
	local folder = getFolder()
	local breakPoint = from:Lerp(to, SNAP_BREAK_AT)

	-- Flash at the break.
	local attachment = createWorldAttachment(breakPoint, 0.6)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "SnapSparks"
	sparks.Texture = SPARKLE_TEXTURE
	sparks.Color = ColorSequence.new(Color3.new(1, 1, 1), SNAP_HOT)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Speed = NumberRange.new(6, 12)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 5
	sparks.Lifetime = NumberRange.new(0.2, 0.38)
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Rate = 0
	sparks.Parent = attachment
	sparks:Emit(8)

	-- Loose ends: the rod half curls back up toward the tip, the water half drops.
	local rodEnd = linePiece(from, breakPoint, SNAP_LINE_COLOR, folder)
	local recoilTo = from:Lerp(breakPoint, 0.2) + Vector3.new(0, 1.4, 0)
	fling(rodEnd, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(SNAP_LINE_WIDTH, SNAP_LINE_WIDTH, math.max((recoilTo - from).Magnitude, 0.05)),
		CFrame = CFrame.lookAt((from + recoilTo) / 2, recoilTo),
		Transparency = 1,
	})
	local waterEnd = linePiece(breakPoint, to, SNAP_LINE_COLOR, folder)
	local sinkTop = to:Lerp(breakPoint, 0.15) - Vector3.new(0, 0.3, 0)
	local sinkBottom = to - Vector3.new(0, 0.6, 0)
	fling(waterEnd, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(SNAP_LINE_WIDTH, SNAP_LINE_WIDTH, math.max((sinkTop - sinkBottom).Magnitude, 0.05)),
		CFrame = CFrame.lookAt((sinkTop + sinkBottom) / 2, sinkBottom),
		Transparency = 1,
	})

	-- Blocky shards spraying out of the break.
	for i = 1, SNAP_SHARDS do
		local shard = Instance.new("Part")
		shard.Name = "SnapShard"
		shard.Size = Vector3.one * snapRng:NextNumber(0.18, 0.3)
		shard.CFrame = CFrame.new(breakPoint)
			* CFrame.Angles(snapRng:NextNumber(0, math.pi), snapRng:NextNumber(0, math.pi), 0)
		shard.Color = if i % 2 == 0 then SNAP_HOT else SNAP_LINE_COLOR
		shard.Material = Enum.Material.Neon
		shard.Anchored = true
		shard.CanCollide = false
		shard.CanQuery = false
		shard.CanTouch = false
		shard.CastShadow = false
		shard.Parent = folder
		local angle = (i / SNAP_SHARDS) * math.pi * 2 + snapRng:NextNumber(-0.4, 0.4)
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle)) * snapRng:NextNumber(1.6, 2.8)
		local drop = Vector3.new(0, snapRng:NextNumber(-2.2, 0.6), 0)
		fling(shard, TweenInfo.new(snapRng:NextNumber(0.4, 0.55), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(breakPoint + outward + drop)
				* CFrame.Angles(snapRng:NextNumber(0, math.pi * 2), snapRng:NextNumber(0, math.pi * 2), 0),
			Size = Vector3.one * 0.05,
			Transparency = 1,
		})
	end
end

-- Blocky catch-reveal fountain (plan 2.7): `count` neon voxel cubes pop up and out of
-- `position` in `color` (every third one white-hot), tumble and shrink away, plus a
-- flat rarity ring on the ground. Matches the VoxelMorph look of the creatures.
-- Budget: at most VOXEL_BURST_MAX cubes + 1 ring per call, all gone in < 0.9 s.
local VOXEL_BURST_MAX = 24
local voxelRng = Random.new()

function Effects.VoxelBurst(position: Vector3, color: Color3, count: number, scale: number?)
	local s = math.clamp(scale or 1, 0.4, 3)
	local total = math.clamp(math.floor(count), 0, VOXEL_BURST_MAX)
	if total <= 0 then
		return
	end
	local folder = getFolder()
	local hot = color:Lerp(Color3.new(1, 1, 1), 0.65)
	for i = 1, total do
		local cube = Instance.new("Part")
		cube.Name = "RevealVoxel"
		local size = voxelRng:NextNumber(0.22, 0.42) * s
		cube.Size = Vector3.one * size
		cube.CFrame = CFrame.new(position)
			* CFrame.Angles(voxelRng:NextNumber(0, math.pi), voxelRng:NextNumber(0, math.pi), 0)
		cube.Color = if i % 3 == 0 then hot else color
		cube.Material = Enum.Material.Neon
		cube.Anchored = true
		cube.CanCollide = false
		cube.CanQuery = false
		cube.CanTouch = false
		cube.CastShadow = false
		cube.Parent = folder
		local angle = (i / total) * math.pi * 2 + voxelRng:NextNumber(-0.3, 0.3)
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle)) * voxelRng:NextNumber(1.8, 3.6) * s
		local rise = Vector3.new(0, voxelRng:NextNumber(1.2, 3.8) * s, 0)
		fling(cube, TweenInfo.new(voxelRng:NextNumber(0.55, 0.85), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(position + outward + rise)
				* CFrame.Angles(voxelRng:NextNumber(0, math.pi * 2), voxelRng:NextNumber(0, math.pi * 2), 0),
			Size = Vector3.one * 0.04,
			Transparency = 1,
		})
	end
	local ring = makeRing("RevealRing", position, 1.2 * s, 0.12, color, Enum.Material.Neon, 0.15)
	fling(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.04, 9 * s, 9 * s),
		Transparency = 1,
	})
end

-- Attaches a crisp glowing Trail + Attachment pair to any BasePart (rod tips,
-- leaping fish, starfall comets). Caller owns destruction of the returned instances.
function Effects.AttachTrail(
	parent: BasePart,
	offsetA: Vector3,
	offsetB: Vector3,
	color: Color3,
	lifetime: number?
): TrailHandle
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA0"
	a0.Position = offsetA
	a0.Parent = parent

	local a1 = Instance.new("Attachment")
	a1.Name = "TrailA1"
	a1.Position = offsetB
	a1.Parent = parent

	local trail = Instance.new("Trail")
	trail.Name = "EffectTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.65, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	trail.LightEmission = 0.85
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Lifetime = lifetime or DEFAULT_TRAIL_LIFETIME
	trail.MinLength = 0.1
	trail.Parent = parent

	return {
		Trail = trail,
		A0 = a0,
		A1 = a1,
	}
end

return Effects
