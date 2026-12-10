--!strict
-- Client-side waterfall and Abyss environmental VFX:
--   Freshwater "TheFalls":
--     - Animated rushing water curtain Beams down each Cascade face + fast
--       whitewater highlight ribbons and downward streak ParticleEmitters.
--     - Multi-layer plunge-pool mist billows, arcing splash droplets, and
--       rhythmic expanding white foam rings.
--   Saltwater "Abyss":
--     - Rushing bioluminescent waterfall curtain Beams + cyan/teal streaks.
--     - Spiraling Abyssal Vortex Beam ribbons rotating around the shaft walls
--       with cyan/violet bioluminescent pulsing.
--     - Rising abyssal energy & bubble stream ParticleEmitters, concentric
--       glowing whirlpool ripples on the water surface, and gentle breathing
--       on the Abyss.Glow PointLight.
--
-- Purely cosmetic and mobile-budgeted: uses precomputed NumberSequence tables
-- (zero per-frame allocations), distance culling, and exports SetLowVfx(low)
-- for the Settings menu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Performance = require(Shared.Config.Performance)

local Effects = require(script.Parent.Parent.Visual.Effects)

type FoamTarget = {
	part: BasePart,
	scaleMin: number,
	scaleMax: number,
	color: Color3,
	chance: number,
}

type ManagedEmitter = {
	emitter: ParticleEmitter,
	baseRate: number,
}

type CurtainBeam = {
	beam: Beam,
	phase: number,
	curveAmp: number,
	waveSpeed: number,
	secondary: boolean,
	origin: Vector3,
}

type VortexRig = {
	pivot: Part,
	baseCFrame: CFrame,
	beams: { { beam: Beam, phase: number, secondary: boolean } },
}

type AbyssLightEntry = {
	light: PointLight,
	baseBrightness: number,
	baseColor: Color3,
	origin: Vector3,
}

local MAP_NAME = "Map"
local VFX_FOLDER_NAME = "WaterfallVFX"

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local RIPPLE_INTERVAL_NORMAL = 0.28 -- rhythmic plunge-pool & whirlpool ripples
local RIPPLE_INTERVAL_LOW = 0.65
local RIPPLE_MAX_DISTANCE = 280 -- studs from camera
local ANIMATE_MAX_DISTANCE = 420 -- studs from camera for PreSimulation beam/light motion
local RESCAN_DELAY = 0.15
local LOW_VFX_RATE_SCALE = 0.32

local VORTEX_SPIN_SPEED = 0.34 -- radians per second around Abyss shaft
local VORTEX_ARMS = 2
local VORTEX_NODES = 6
local VORTEX_ARC_DEGREES = 230
local VORTEX_BASE_RADIUS = 43
local VORTEX_TOP_RADIUS = 39
local VORTEX_MIN_Y = 2
local VORTEX_MAX_Y = 30

local COLOR_FRESH_RIPPLE = Color3.fromRGB(232, 248, 255)
local COLOR_ABYSS_RIPPLE_CYAN = Color3.fromRGB(90, 232, 250)
local COLOR_ABYSS_RIPPLE_VIOLET = Color3.fromRGB(166, 110, 255)
local COLOR_ABYSS_LIGHT_A = Color3.fromRGB(72, 196, 255)
local COLOR_ABYSS_LIGHT_B = Color3.fromRGB(142, 96, 255)

-- Precomputed NumberSequence lookup tables so PreSimulation updates zero-alloc.
local PULSE_STEPS = 16
local CURTAIN_TRANSPARENCIES: { NumberSequence } = {}
local VORTEX_TRANSPARENCIES: { NumberSequence } = {}
for step = 1, PULSE_STEPS do
	local t = (step - 1) / (PULSE_STEPS - 1) -- 0..1
	local midCurtain = 0.18 + t * 0.28
	CURTAIN_TRANSPARENCIES[step] = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(0.18, midCurtain),
		NumberSequenceKeypoint.new(0.82, midCurtain + 0.06),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	local midVortex = 0.26 + t * 0.38
	VORTEX_TRANSPARENCIES[step] = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.25, midVortex),
		NumberSequenceKeypoint.new(0.75, midVortex),
		NumberSequenceKeypoint.new(1, 0.9),
	})
end

local WaterfallVisualController = {}

local rng = Random.new()
local vfxFolder: Folder? = nil
local boundMap: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}

local foamTargets: { FoamTarget } = {}
local managedEmitters: { ManagedEmitter } = {}
local curtainBeams: { CurtainBeam } = {}
local vortexRig: VortexRig? = nil
local abyssWaterTop: Vector3? = nil
local abyssLight: AbyssLightEntry? = nil

local lowVfx = false
local rescanWaiting = false
local whirlpoolTick = 0

-- Hierarchy & Proxy Part Helpers --------------------------------------------------------

local function ensureVfxFolder(): Folder
	if vfxFolder and vfxFolder.Parent ~= nil then
		return vfxFolder
	end
	local existing = Workspace:FindFirstChild(VFX_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		vfxFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = VFX_FOLDER_NAME
	folder.Parent = Workspace
	vfxFolder = folder
	return folder
end

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function registerEmitter(emitter: ParticleEmitter, baseRate: number): ParticleEmitter
	table.insert(managedEmitters, {
		emitter = emitter,
		baseRate = baseRate,
	})
	emitter.Rate = if lowVfx then math.max(2, math.floor(baseRate * LOW_VFX_RATE_SCALE)) else baseRate
	return emitter
end

local function clearVFX()
	if abyssLight and abyssLight.light.Parent ~= nil then
		abyssLight.light.Brightness = abyssLight.baseBrightness
		abyssLight.light.Color = abyssLight.baseColor
	end
	abyssLight = nil
	abyssWaterTop = nil
	vortexRig = nil

	if vfxFolder then
		vfxFolder:ClearAllChildren()
	end
	table.clear(foamTargets)
	table.clear(managedEmitters)
	table.clear(curtainBeams)
end

local function createProxyPart(target: BasePart, name: string): Part
	local folder = ensureVfxFolder()
	local part = Instance.new("Part")
	part.Name = name
	part.Size = target.Size
	part.CFrame = target.CFrame
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = folder
	return part
end

-- Rushing Water Curtain Beams -----------------------------------------------------------

local function attachCurtainBeam(
	proxy: Part,
	xPos: number,
	halfHeight: number,
	faceZ: number,
	width: number,
	speed: number,
	textureLength: number,
	colorSeq: ColorSequence,
	lightEmission: number,
	curveAmp: number,
	phase: number,
	secondary: boolean
)
	local topAtt = Instance.new("Attachment")
	topAtt.Name = "CurtainTop"
	topAtt.Position = Vector3.new(xPos, halfHeight, faceZ)
	topAtt.Parent = proxy

	local botAtt = Instance.new("Attachment")
	botAtt.Name = "CurtainBottom"
	botAtt.Position = Vector3.new(xPos, -halfHeight, faceZ)
	botAtt.Parent = proxy

	local beam = Instance.new("Beam")
	beam.Name = if secondary then "WhitewaterRibbon" else "WaterCurtainRibbon"
	beam.Attachment0 = topAtt
	beam.Attachment1 = botAtt
	beam.FaceCamera = true
	beam.Texture = SMOKE_TEXTURE
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = textureLength
	beam.TextureSpeed = speed
	beam.Width0 = width
	beam.Width1 = width * 1.18
	beam.Segments = 10
	beam.Color = colorSeq
	beam.Transparency = CURTAIN_TRANSPARENCIES[1]
	beam.LightEmission = lightEmission
	beam.LightInfluence = 0.25
	beam.Enabled = not (lowVfx and secondary)
	beam.Parent = proxy

	table.insert(curtainBeams, {
		beam = beam,
		phase = phase,
		curveAmp = curveAmp,
		waveSpeed = 2.4 + (phase % 1.1),
		secondary = secondary,
		origin = proxy.Position,
	})
end

local function attachFallsCascadeBeams(proxy: Part)
	local size = proxy.Size
	local halfH = size.Y * 0.5
	local faceZ = size.Z * 0.5 + 0.35

	local mainColor = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 252, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(132, 224, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 252, 255)),
	})
	local frothColor = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 246, 255)),
	})

	-- Three wide rushing curtain ribbons across the cascade width.
	for idx, frac in { -0.32, 0, 0.32 } do
		attachCurtainBeam(
			proxy,
			frac * size.X,
			halfH,
			faceZ,
			size.X * 0.38,
			3.0 + idx * 0.25,
			7.5,
			mainColor,
			0.45,
			1.2,
			idx * 1.9 + size.Y * 0.1,
			false
		)
	end

	-- Two fast frothy whitewater highlight ribbons for crisp vertical motion read.
	for idx, frac in { -0.17, 0.17 } do
		attachCurtainBeam(
			proxy,
			frac * size.X,
			halfH,
			faceZ + 0.25,
			size.X * 0.17,
			4.6 + idx * 0.3,
			5.5,
			frothColor,
			0.65,
			1.6,
			idx * 2.7 + 0.8,
			true
		)
	end
end

local function attachAbyssWaterfallBeams(proxy: Part)
	local size = proxy.Size
	local halfH = size.Y * 0.5
	local faceZ = size.Z * 0.5 + 0.35

	local abyssColor = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 252, 250)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(38, 174, 225)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(145, 240, 255)),
	})

	for idx, frac in { -0.24, 0.24 } do
		attachCurtainBeam(
			proxy,
			frac * size.X,
			halfH,
			faceZ,
			size.X * 0.52,
			3.8 + idx * 0.3,
			8.0,
			abyssColor,
			0.65,
			1.1,
			idx * 2.1 + proxy.Position.X * 0.05,
			false
		)
	end
end

-- Abyssal Vortex Spiral Beams -----------------------------------------------------------

local function worldTopY(part: BasePart): number
	local cf = part.CFrame
	local size = part.Size
	local a = cf:VectorToWorldSpace(Vector3.new(size.X * 0.5, 0, 0))
	local b = cf:VectorToWorldSpace(Vector3.new(0, size.Y * 0.5, 0))
	local c = cf:VectorToWorldSpace(Vector3.new(0, 0, size.Z * 0.5))
	return cf.Position.Y + math.abs(a.Y) + math.abs(b.Y) + math.abs(c.Y)
end

local function buildAbyssalVortex(waterPart: BasePart)
	local waterTopY = worldTopY(waterPart)
	local center = Vector3.new(waterPart.Position.X, waterTopY, waterPart.Position.Z)
	abyssWaterTop = center

	local pivot = Instance.new("Part")
	pivot.Name = "Abyss_VortexPivot"
	pivot.Size = Vector3.one
	pivot.CFrame = CFrame.new(center)
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.CastShadow = false
	pivot.Transparency = 1
	pivot.Parent = ensureVfxFolder()

	local beams: { { beam: Beam, phase: number, secondary: boolean } } = {}
	local cyanViolet = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 238, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(110, 148, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 86, 255)),
	})
	local violetCyan = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 86, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(70, 238, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(100, 255, 226)),
	})

	for arm = 0, VORTEX_ARMS - 1 do
		local nodes: { Attachment } = {}
		local baseAngle = arm * math.pi
		local arcRad = math.rad(VORTEX_ARC_DEGREES)
		for index = 0, VORTEX_NODES - 1 do
			local frac = index / (VORTEX_NODES - 1)
			local angle = baseAngle + frac * arcRad
			local radius = VORTEX_BASE_RADIUS + (VORTEX_TOP_RADIUS - VORTEX_BASE_RADIUS) * frac
			local y = VORTEX_MIN_Y + (VORTEX_MAX_Y - VORTEX_MIN_Y) * frac

			local att = Instance.new("Attachment")
			att.Name = `VortexNode_{arm}_{index}`
			att.Position = Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
			att.Parent = pivot
			table.insert(nodes, att)
		end

		for index = 1, #nodes - 1 do
			local beam = Instance.new("Beam")
			beam.Name = `AbyssVortexBeam_{arm}_{index}`
			beam.Attachment0 = nodes[index]
			beam.Attachment1 = nodes[index + 1]
			beam.FaceCamera = true
			beam.Texture = SMOKE_TEXTURE
			beam.TextureMode = Enum.TextureMode.Wrap
			beam.TextureLength = 12
			beam.TextureSpeed = 1.9 + arm * 0.35
			beam.Width0 = 3.9 - index * 0.25
			beam.Width1 = 3.6 - index * 0.25
			beam.CurveSize0 = 4.2
			beam.CurveSize1 = -4.2
			beam.Segments = 8
			beam.Color = if arm == 0 then cyanViolet else violetCyan
			beam.Transparency = VORTEX_TRANSPARENCIES[1]
			beam.LightEmission = 0.9
			beam.LightInfluence = 0
			local isSecondary = arm > 0
			beam.Enabled = not (lowVfx and isSecondary)
			beam.Parent = pivot

			table.insert(beams, {
				beam = beam,
				phase = arm * 2.1 + index * 0.75,
				secondary = isSecondary,
			})
		end
	end

	vortexRig = {
		pivot = pivot,
		baseCFrame = pivot.CFrame,
		beams = beams,
	}
end

-- Particle Emitter Factories ------------------------------------------------------------

-- Freshwater TheFalls: downward-streaming bright white/sky-cyan water streaks.
local function attachFallsCascadeEmitter(proxy: Part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "CascadeStreaks"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Squash = NumberSequence.new(1.25)
	emitter.Speed = NumberRange.new(18, 28)
	emitter.Lifetime = NumberRange.new(0.6, 1.05)
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(175, 240, 255)),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.78, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	emitter.LightEmission = 0.35
	emitter.LightInfluence = 0.35
	emitter.Parent = proxy
	registerEmitter(emitter, 44)
end

-- Freshwater TheFalls: multi-layer plunge-pool mist billows + leaping splash droplets.
local function attachFallsFoamEmitters(proxy: Part)
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "FoamMistBillow"
	mist.Texture = SMOKE_TEXTURE
	mist.EmissionDirection = Enum.NormalId.Top
	mist.SpreadAngle = Vector2.new(62, 62)
	mist.Speed = NumberRange.new(3.5, 7.5)
	mist.Drag = 1.6
	mist.RotSpeed = NumberRange.new(-35, 35)
	mist.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(0.55, 4.4),
		NumberSequenceKeypoint.new(1, 6.2),
	})
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.52),
		NumberSequenceKeypoint.new(0.6, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Lifetime = NumberRange.new(0.85, 1.5)
	mist.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(250, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 242, 255)),
	})
	mist.LightEmission = 0.25
	mist.LightInfluence = 0.45
	mist.Parent = proxy
	registerEmitter(mist, 26)

	local droplets = Instance.new("ParticleEmitter")
	droplets.Name = "PlungeSplashDroplets"
	droplets.EmissionDirection = Enum.NormalId.Top
	droplets.Orientation = Enum.ParticleOrientation.VelocityParallel
	droplets.Squash = NumberSequence.new(0.55)
	droplets.SpreadAngle = Vector2.new(46, 46)
	droplets.Speed = NumberRange.new(11, 20)
	droplets.Acceleration = Vector3.new(0, -36, 0)
	droplets.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.32),
		NumberSequenceKeypoint.new(0.7, 0.22),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	droplets.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	droplets.Lifetime = NumberRange.new(0.45, 0.85)
	droplets.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 232, 255)),
	})
	droplets.LightEmission = 0.25
	droplets.LightInfluence = 0.35
	droplets.Parent = proxy
	registerEmitter(droplets, 24)
end

-- Saltwater Abyss: dramatic deep-teal / bioluminescent-cyan cascading streaks.
local function attachAbyssWaterfallEmitter(proxy: Part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AbyssWaterfallStreaks"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Squash = NumberSequence.new(1.25)
	emitter.Speed = NumberRange.new(20, 32)
	emitter.Lifetime = NumberRange.new(0.8, 1.25)
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(115, 252, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 144, 196)),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 1.1),
	})
	emitter.LightEmission = 0.55
	emitter.LightInfluence = 0.2
	emitter.Parent = proxy
	registerEmitter(emitter, 34)
end

-- Saltwater Abyss: misty cyan-white plunge spray + bioluminescent droplets.
local function attachAbyssFoamEmitters(proxy: Part)
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "AbyssFoamSpray"
	mist.Texture = SMOKE_TEXTURE
	mist.EmissionDirection = Enum.NormalId.Top
	mist.SpreadAngle = Vector2.new(54, 54)
	mist.Speed = NumberRange.new(4, 9)
	mist.Drag = 1.4
	mist.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(1, 5.2),
	})
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Lifetime = NumberRange.new(0.85, 1.45)
	mist.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(95, 224, 242)),
	})
	mist.LightEmission = 0.35
	mist.LightInfluence = 0.35
	mist.Parent = proxy
	registerEmitter(mist, 22)
end

-- Saltwater Abyss Glow & Surface: rising bioluminescent energy sparks + bubble streams.
local function attachAbyssEnergyEmitters(proxy: Part)
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "AbyssalEnergyStream"
	motes.Texture = SPARKLE_TEXTURE
	motes.EmissionDirection = Enum.NormalId.Top
	motes.SpreadAngle = Vector2.new(22, 22)
	motes.Speed = NumberRange.new(5, 11)
	motes.Lifetime = NumberRange.new(2.4, 4.0)
	motes.RotSpeed = NumberRange.new(-90, 90)
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(64, 240, 255)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(112, 148, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(172, 84, 255)),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, 0.12),
		NumberSequenceKeypoint.new(0.8, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(0.5, 1.25),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	motes.Parent = proxy
	registerEmitter(motes, 18)

	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "AbyssalBubbleStream"
	bubbles.Texture = SMOKE_TEXTURE
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.SpreadAngle = Vector2.new(30, 30)
	bubbles.Speed = NumberRange.new(3, 6.5)
	bubbles.Lifetime = NumberRange.new(2.5, 4.4)
	bubbles.LightEmission = 0.75
	bubbles.LightInfluence = 0.1
	bubbles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 220, 245)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(132, 72, 238)),
	})
	bubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.22, 0.55),
		NumberSequenceKeypoint.new(0.8, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(0.5, 3.0),
		NumberSequenceKeypoint.new(1, 4.4),
	})
	bubbles.Parent = proxy
	registerEmitter(bubbles, 14)
end

-- Map Scanning & Binding ----------------------------------------------------------------

local function scanMap(map: Instance)
	clearVFX()

	-- Freshwater TheFalls (Workspace.Map.Cliffs.TheFalls)
	local theFalls: Instance? = nil
	local cliffs = map:FindFirstChild("Cliffs")
	if cliffs then
		theFalls = cliffs:FindFirstChild("TheFalls")
	end
	if not theFalls then
		theFalls = map:FindFirstChild("TheFalls")
	end

	if theFalls then
		local children: { Instance } = theFalls:GetChildren()
		for _, child in children do
			if child:IsA("BasePart") then
				if child.Name == "Cascade" then
					local proxy = createProxyPart(child, "TheFalls_CascadeVFX")
					attachFallsCascadeBeams(proxy)
					attachFallsCascadeEmitter(proxy)
				elseif child.Name == "Foam" then
					local proxy = createProxyPart(child, "TheFalls_FoamVFX")
					attachFallsFoamEmitters(proxy)
					table.insert(foamTargets, {
						part = child,
						scaleMin = 1.6,
						scaleMax = 2.9,
						color = COLOR_FRESH_RIPPLE,
						chance = 0.88,
					})
				end
			end
		end
	end

	-- Saltwater Abyss (Workspace.Map.Abyss)
	local abyss = map:FindFirstChild("Abyss")
	if abyss then
		local children: { Instance } = abyss:GetChildren()
		for _, child in children do
			if child:IsA("BasePart") then
				if child.Name == "Waterfall" then
					local proxy = createProxyPart(child, "Abyss_WaterfallVFX")
					attachAbyssWaterfallBeams(proxy)
					attachAbyssWaterfallEmitter(proxy)
				elseif child.Name == "Foam" then
					local proxy = createProxyPart(child, "Abyss_FoamVFX")
					attachAbyssFoamEmitters(proxy)
					table.insert(foamTargets, {
						part = child,
						scaleMin = 1.8,
						scaleMax = 3.0,
						color = COLOR_ABYSS_RIPPLE_CYAN,
						chance = 0.72,
					})
				elseif child.Name == "Water" then
					buildAbyssalVortex(child)
					local surfaceProxy = Instance.new("Part")
					surfaceProxy.Name = "Abyss_SurfaceEnergyVFX"
					surfaceProxy.Size = Vector3.new(58, 1, 58)
					surfaceProxy.CFrame = CFrame.new(child.Position.X, worldTopY(child) + 0.5, child.Position.Z)
					surfaceProxy.Anchored = true
					surfaceProxy.CanCollide = false
					surfaceProxy.CanQuery = false
					surfaceProxy.CanTouch = false
					surfaceProxy.CastShadow = false
					surfaceProxy.Transparency = 1
					surfaceProxy.Parent = ensureVfxFolder()
					attachAbyssEnergyEmitters(surfaceProxy)
				elseif child.Name == "Glow" then
					local light = child:FindFirstChildOfClass("PointLight")
					if light then
						abyssLight = {
							light = light,
							baseBrightness = light.Brightness,
							baseColor = light.Color,
							origin = child.Position,
						}
					end
				end
			end
		end
	end
end

local function scheduleRescan()
	if rescanWaiting then
		return
	end
	rescanWaiting = true
	task.delay(RESCAN_DELAY, function()
		rescanWaiting = false
		if boundMap and boundMap.Parent ~= nil then
			scanMap(boundMap)
		end
	end)
end

-- Streaming: parts all over the map stream in and out as the player moves. Only the
-- landmarks this controller dresses (TheFalls, the Abyss and their direct children)
-- trigger a rebuild, so walking around never tears the VFX down and rebuilds it.
local function isLandmarkChange(instance: Instance): boolean
	local name = instance.Name
	if name == "TheFalls" or name == "Abyss" or name == "Cliffs" then
		return true
	end
	local parent = instance.Parent
	return parent ~= nil and (parent.Name == "TheFalls" or parent.Name == "Abyss")
end

local function onMapDescendantChanged(instance: Instance)
	if isLandmarkChange(instance) then
		scheduleRescan()
	end
end

local function refreshBinding()
	local map = Workspace:FindFirstChild(MAP_NAME)
	if map ~= boundMap then
		disconnectAll(mapConnections)
		boundMap = map
		if map then
			table.insert(mapConnections, map.ChildAdded:Connect(scheduleRescan))
			table.insert(mapConnections, map.ChildRemoved:Connect(scheduleRescan))
			table.insert(mapConnections, map.DescendantAdded:Connect(onMapDescendantChanged))
			table.insert(mapConnections, map.DescendantRemoving:Connect(onMapDescendantChanged))
			scanMap(map)
		else
			clearVFX()
		end
	end
end

-- PreSimulation Animation ---------------------------------------------------------------

local function pulseIndex(wave: number): number
	local norm = wave * 0.5 + 0.5
	return math.clamp(math.floor(norm * (PULSE_STEPS - 1) + 1.5), 1, PULSE_STEPS)
end

local function onPreSimulation(_dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local now = os.clock()

	-- Animate waterfall curtain wave billowing & transparency pulses.
	for _, entry in curtainBeams do
		if entry.beam.Parent ~= nil and entry.beam.Enabled then
			if (entry.origin - camPos).Magnitude <= ANIMATE_MAX_DISTANCE then
				local wave = math.sin(now * entry.waveSpeed + entry.phase)
				local sway = math.cos(now * (entry.waveSpeed * 0.72) + entry.phase)
				entry.beam.CurveSize0 = wave * entry.curveAmp
				entry.beam.CurveSize1 = -sway * entry.curveAmp
				entry.beam.Transparency = CURTAIN_TRANSPARENCIES[pulseIndex(wave)]
			end
		end
	end

	-- Rotate and pulse the spiraling Abyssal Vortex ribbons.
	local rig = vortexRig
	if rig and rig.pivot.Parent ~= nil then
		if (rig.baseCFrame.Position - camPos).Magnitude <= ANIMATE_MAX_DISTANCE then
			rig.pivot.CFrame = rig.baseCFrame * CFrame.Angles(0, now * VORTEX_SPIN_SPEED, 0)
			for _, seg in rig.beams do
				if seg.beam.Parent ~= nil and seg.beam.Enabled then
					local pulse = math.sin(now * 1.85 + seg.phase)
					seg.beam.Transparency = VORTEX_TRANSPARENCIES[pulseIndex(pulse)]
				end
			end
		end
	end

	-- Gentle bioluminescent breathing on the Abyss.Glow PointLight.
	local glow = abyssLight
	if glow and glow.light.Parent ~= nil then
		if (glow.origin - camPos).Magnitude <= ANIMATE_MAX_DISTANCE then
			local breath = math.sin(now * 1.45) * 0.5 + 0.5 -- 0..1
			glow.light.Brightness = glow.baseBrightness * (0.78 + breath * 0.48)
			glow.light.Color = COLOR_ABYSS_LIGHT_A:Lerp(COLOR_ABYSS_LIGHT_B, breath * 0.55)
		end
	end
end

-- Plunge Pool & Abyss Whirlpool Surface Ripples -----------------------------------------

local function startRippleLoop()
	task.spawn(function()
		while true do
			task.wait(if lowVfx then RIPPLE_INTERVAL_LOW else RIPPLE_INTERVAL_NORMAL)
			local camera = Workspace.CurrentCamera
			if not camera then
				continue
			end
			local cameraPosition = camera.CFrame.Position

			for _, foam in foamTargets do
				if foam.part.Parent ~= nil then
					local dist = (foam.part.Position - cameraPosition).Magnitude
					if dist <= RIPPLE_MAX_DISTANCE then
						if rng:NextNumber() < foam.chance then
							local xOffset = rng:NextNumber(-0.38, 0.38) * foam.part.Size.X
							local zOffset = rng:NextNumber(-0.38, 0.38) * foam.part.Size.Z
							local localPos = Vector3.new(xOffset, foam.part.Size.Y * 0.5, zOffset)
							local worldPos = foam.part.CFrame:PointToWorldSpace(localPos)
							local scale = rng:NextNumber(foam.scaleMin, foam.scaleMax)
							Effects.Ripple(worldPos, scale, foam.color)
						end
					end
				end
			end

			-- Concentric glowing whirlpool ripples on the Abyss water surface.
			local abyssSurface = abyssWaterTop
			if abyssSurface and (abyssSurface - cameraPosition).Magnitude <= RIPPLE_MAX_DISTANCE then
				whirlpoolTick += 1
				if whirlpoolTick % 2 == 0 then
					local jitter = Vector3.new(rng:NextNumber(-6, 6), 0.12, rng:NextNumber(-6, 6))
					local ringColor = if math.floor(whirlpoolTick / 2) % 2 == 0
						then COLOR_ABYSS_RIPPLE_CYAN
						else COLOR_ABYSS_RIPPLE_VIOLET
					local scale = rng:NextNumber(3.4, 5.8)
					Effects.Ripple(abyssSurface + jitter, scale, ringColor)
				end
			end
		end
	end)
end

-- Public API & Lifecycle ----------------------------------------------------------------

function WaterfallVisualController.SetLowVfx(low: boolean)
	if lowVfx == low then
		return
	end
	lowVfx = low
	for _, entry in managedEmitters do
		if entry.emitter.Parent ~= nil then
			entry.emitter.Rate = if low
				then math.max(2, math.floor(entry.baseRate * LOW_VFX_RATE_SCALE))
				else entry.baseRate
		end
	end
	for _, entry in curtainBeams do
		if entry.beam.Parent ~= nil and entry.secondary then
			entry.beam.Enabled = not low
		end
	end
	local rig = vortexRig
	if rig then
		for _, seg in rig.beams do
			if seg.beam.Parent ~= nil and seg.secondary then
				seg.beam.Enabled = not low
			end
		end
	end
end

function WaterfallVisualController.Init()
	vfxFolder = ensureVfxFolder()
end

function WaterfallVisualController.Start()
	Workspace.ChildAdded:Connect(refreshBinding)
	Workspace.ChildRemoved:Connect(refreshBinding)
	refreshBinding()

	local tag = Performance.ProfilerTags.Waterfall
	RunService.PreSimulation:Connect(function(dt: number)
		debug.profilebegin(tag)
		onPreSimulation(dt)
		debug.profileend()
	end)
	startRippleLoop()
end

return WaterfallVisualController
