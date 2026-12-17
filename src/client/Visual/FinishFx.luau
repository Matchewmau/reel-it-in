--!strict
-- Runtime for the rod-finish element effects (Config/FinishFx). Local and cosmetic: every client
-- builds these for every player from the replicated `RodSkin` attribute; the server never
-- creates them. FishingVisualController owns the lifetime (one RodFx per rod model, one Aura per
-- player visual) and calls Update each frame.
--
-- Emitter properties are set once; per frame only anchored part CFrames, trail attachment
-- positions and the occasional Rate change (when the intensity step changes) are written, as
-- the engine docs advise. `Emit()` bursts are scaled here because the engine does not scale them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Config = require(Shared.Config.FinishFx)

local Lod = require(script.Parent.Lod)

type Def = Config.Def
type EmitterDef = Config.Emitter

export type RodFx = {
	def: Def,
	emitters: { ParticleEmitter },
	tipEmitter: ParticleEmitter?,
	trail: Trail?,
	rateStep: number, -- last applied intensity (0 = off)
}

export type Aura = {
	def: Def,
	folder: Folder,
	ground: BasePart?,
	groundEmitter: ParticleEmitter?,
	body: BasePart?,
	bodyEmitter: ParticleEmitter?,
	light: PointLight?,
	crown: { BasePart },
	curtainParts: { BasePart },
	phase: number, -- random start so six players never pulse together
	rateStep: number,
}

local FinishFx = {}

local rng = Random.new()

local function evenSequence(values: { number }): NumberSequence
	if #values == 1 then
		return NumberSequence.new(values[1])
	end
	local points = {}
	for index, value in values do
		table.insert(points, NumberSequenceKeypoint.new((index - 1) / (#values - 1), value))
	end
	return NumberSequence.new(points)
end

local function evenColors(values: { Color3 }): ColorSequence
	if #values == 1 then
		return ColorSequence.new(values[1])
	end
	local points = {}
	for index, value in values do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#values - 1), value))
	end
	return ColorSequence.new(points)
end

local function makeEmitter(spec: EmitterDef, parent: Instance, name: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = spec.texture
	emitter.Color = evenColors(spec.colors)
	emitter.Size = evenSequence(spec.size)
	emitter.Transparency = evenSequence(spec.transparency)
	emitter.Lifetime = spec.lifetime
	emitter.Rate = 0 -- set by setRate once the intensity is known
	emitter.Speed = spec.speed
	emitter.SpreadAngle = Vector2.new(spec.spread, spec.spread)
	emitter.Acceleration = spec.acceleration
	emitter.Drag = spec.drag
	emitter.LightEmission = spec.lightEmission
	emitter.LightInfluence = 0
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = spec.rotSpeed or NumberRange.new(0)
	emitter.EmissionDirection = spec.direction or Enum.NormalId.Top
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter:SetAttribute("BaseRate", spec.rate)
	emitter.Parent = parent
	return emitter
end

local function setRate(emitter: ParticleEmitter, scale: number)
	local base = emitter:GetAttribute("BaseRate")
	emitter.Rate = if type(base) == "number" then base * scale else 0
end

local function burstCount(count: number): number
	if Lod.LowVfx() then
		return math.floor(count * Config.LowVfxBurstScale)
	end
	return count
end

local function localPart(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Parent = parent
	return part
end

-- Rod -----------------------------------------------------------------------------------------

-- Adds the finish's rod effects to a rod model (signature model or tinted base rod). nil when
-- the finish has no rod effects.
function FinishFx.AttachRod(rod: Model, tip: Attachment, skinId: string): RodFx?
	local def = Config.Get(skinId)
	if not def then
		return nil
	end
	local emitters: { ParticleEmitter } = {}
	local shaft = rod:FindFirstChild("Shaft")
	if def.rodShaft and shaft and shaft:IsA("BasePart") then
		table.insert(emitters, makeEmitter(def.rodShaft, shaft, "FinishShaftFx"))
	end
	local tipEmitter: ParticleEmitter? = nil
	if def.rodTip then
		local made = makeEmitter(def.rodTip, tip, "FinishTipFx")
		table.insert(emitters, made)
		tipEmitter = made
	end
	local trail: Trail? = nil
	local carrier = tip.Parent
	local ribbon = def.ribbon
	if ribbon and carrier and carrier:IsA("BasePart") then
		local top = Instance.new("Attachment")
		top.Name = "FinishRibbonTop"
		top.Position = tip.Position + Vector3.new(0, ribbon.width / 2, 0)
		top.Parent = carrier
		local bottom = Instance.new("Attachment")
		bottom.Name = "FinishRibbonBottom"
		bottom.Position = tip.Position - Vector3.new(0, ribbon.width / 2, 0)
		bottom.Parent = carrier
		local made = Instance.new("Trail")
		made.Name = "FinishRibbon"
		made.Attachment0 = top
		made.Attachment1 = bottom
		made.Color = evenColors(ribbon.colors)
		made.Transparency = evenSequence(ribbon.transparency)
		made.Lifetime = ribbon.lifetime
		made.LightEmission = 1
		made.LightInfluence = 0
		made.FaceCamera = true
		made.MinLength = 0.05
		made.Enabled = false
		made.Parent = carrier
		trail = made
	end
	if #emitters == 0 and not trail then
		return nil
	end
	return { def = def, emitters = emitters, tipEmitter = tipEmitter, trail = trail, rateStep = -1 }
end

-- `intensity` 0..1: 0 stops emission (out of range), Low VFX scales it further.
function FinishFx.UpdateRod(fx: RodFx, intensity: number)
	local scale = intensity * Lod.ParticleScale()
	local step = math.floor(scale * 20 + 0.5) / 20
	if step == fx.rateStep then
		return
	end
	fx.rateStep = step
	for _, emitter in fx.emitters do
		setRate(emitter, step)
	end
	if fx.trail then
		fx.trail.Enabled = step > 0
	end
end

function FinishFx.CastBurst(fx: RodFx)
	local emitter = fx.tipEmitter
	if emitter and fx.rateStep > 0 then
		emitter:Emit(burstCount(fx.def.castBurst))
	end
end

-- Player aura -------------------------------------------------------------------------------------

-- Builds the finish's player aura (local parts under `parent`). nil when the finish has none.
function FinishFx.CreateAura(skinId: string, parent: Instance): Aura?
	local def = Config.Get(skinId)
	if not def or not (def.ground or def.body or def.crown or def.curtains or def.light) then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "FinishAura"
	folder.Parent = parent

	local ground: BasePart? = nil
	local groundEmitter: ParticleEmitter? = nil
	if def.ground then
		local part = localPart("AuraGround", Config.GroundSize, folder)
		groundEmitter = makeEmitter(def.ground, part, "AuraGroundFx")
		ground = part
	end

	local body: BasePart? = nil
	local bodyEmitter: ParticleEmitter? = nil
	local light: PointLight? = nil
	if def.body or def.light or def.curtains then
		local part = localPart("AuraBody", Config.BodySize, folder)
		if def.body then
			bodyEmitter = makeEmitter(def.body, part, "AuraBodyFx")
		end
		local lightDef = def.light
		if lightDef then
			local made = Instance.new("PointLight")
			made.Name = "AuraLight"
			made.Color = lightDef.color
			made.Range = lightDef.range
			made.Brightness = lightDef.brightness
			made.Shadows = false
			made.Parent = part
			light = made
		end
		body = part
	end

	local crown: { BasePart } = {}
	local crownDef = def.crown
	if crownDef then
		for index = 1, crownDef.count do
			local gem = localPart(`CrownGem{index}`, Vector3.one * crownDef.gemSize, folder)
			gem.Transparency = 0.1
			gem.Material = Enum.Material.Neon
			gem.Color = crownDef.color
			table.insert(crown, gem)
		end
	end

	-- Aurora curtains: a small invisible carrier per curtain orbits the player; a Trail between
	-- two attachments on it (one low, one high) leaves the curtain of light behind it.
	local curtainParts: { BasePart } = {}
	local curtains = def.curtains
	if curtains then
		for index = 1, curtains.count do
			local carrier = localPart(`Curtain{index}`, Vector3.one * 0.2, folder)
			local low = Instance.new("Attachment")
			low.Position = Vector3.new(0, -curtains.height / 2, 0)
			low.Parent = carrier
			local high = Instance.new("Attachment")
			high.Position = Vector3.new(0, curtains.height / 2, 0)
			high.Parent = carrier
			local trail = Instance.new("Trail")
			trail.Attachment0 = low
			trail.Attachment1 = high
			trail.Color = evenColors(curtains.colors)
			trail.Transparency = evenSequence(curtains.transparency)
			trail.Lifetime = curtains.lifetime
			trail.LightEmission = 1
			trail.LightInfluence = 0
			trail.FaceCamera = false
			trail.Parent = carrier
			table.insert(curtainParts, carrier)
		end
	end

	return {
		def = def,
		folder = folder,
		ground = ground,
		groundEmitter = groundEmitter,
		body = body,
		bodyEmitter = bodyEmitter,
		light = light,
		crown = crown,
		curtainParts = curtainParts,
		phase = rng:NextNumber(0, math.pi * 2),
		rateStep = -1,
	}
end

-- How far the feet are below the root part.
local function groundDrop(root: BasePart): number
	local character = root.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return Config.DefaultGroundDrop
end

-- Positions and scales the aura. `root` nil (streamed out, dead) or `intensity` 0 hides it.
-- `fishing`: the line is out, so the aura steps back (Config.FishingAuraScale).
function FinishFx.UpdateAura(aura: Aura, root: BasePart?, now: number, intensity: number, fishing: boolean)
	if not root or intensity <= 0 then
		if aura.rateStep ~= 0 then
			aura.rateStep = 0
			for _, emitter in { aura.groundEmitter, aura.bodyEmitter } :: { ParticleEmitter? } do
				if emitter then
					setRate(emitter, 0)
				end
			end
		end
		for _, part in aura.crown do
			part.Transparency = 1
		end
		for _, part in aura.curtainParts do
			part.Parent = nil
		end
		if aura.light then
			aura.light.Enabled = false
		end
		return
	end

	local scale = intensity * Lod.ParticleScale() * (if fishing then Config.FishingAuraScale else 1)
	local step = math.floor(scale * 20 + 0.5) / 20
	if step ~= aura.rateStep then
		aura.rateStep = step
		for _, emitter in { aura.groundEmitter, aura.bodyEmitter } :: { ParticleEmitter? } do
			if emitter then
				setRate(emitter, step)
			end
		end
	end

	local rootCFrame = root.CFrame
	local position = rootCFrame.Position
	local flat = CFrame.new(position)
	local feet = position.Y - groundDrop(root)
	if aura.ground then
		aura.ground.CFrame = CFrame.new(position.X, feet + Config.GroundSize.Y / 2, position.Z)
	end
	if aura.body then
		aura.body.CFrame = flat
	end
	local t = now + aura.phase

	local light = aura.light
	local lightDef = aura.def.light
	if light and lightDef then
		light.Enabled = not Lod.LowVfx()
		if light.Enabled and lightDef.pulseHz > 0 then
			local breathe = 0.85 + 0.15 * math.sin(t * lightDef.pulseHz * math.pi * 2)
			light.Brightness = lightDef.brightness * breathe * (if fishing then 0.6 else 1)
		end
	end

	-- Crown: gems turning in a ring over the head, gently bobbing; hidden while fishing.
	local crownDef = aura.def.crown
	if crownDef and #aura.crown > 0 then
		-- Sit on the real head (scaled avatars too); the fallback is a standard R15 head top.
		local character = root.Parent
		local head = character and character:FindFirstChild("Head")
		local headTop = if head and head:IsA("BasePart")
			then head.Position.Y + head.Size.Y / 2 + crownDef.height
			else position.Y + Config.DefaultHeadTop + crownDef.height
		local bob = math.sin(t * crownDef.bobHz * math.pi * 2) * crownDef.bobAmplitude
		local spin = t * crownDef.spinSpeed
		for index, gem in aura.crown do
			local angle = spin + (index - 1) / #aura.crown * math.pi * 2
			local offset = Vector3.new(math.cos(angle) * crownDef.radius, bob, math.sin(angle) * crownDef.radius)
			gem.CFrame = CFrame.new(position.X + offset.X, headTop + offset.Y, position.Z + offset.Z)
				* CFrame.Angles(math.rad(45), angle, math.rad(45))
			gem.Transparency = if fishing then 0.75 else 0.1
		end
	end

	-- Curtains: orbit the player; hidden while fishing so the reel stays clear.
	local curtains = aura.def.curtains
	if curtains then
		for index, carrier in aura.curtainParts do
			if fishing then
				carrier.Parent = nil
			else
				carrier.Parent = aura.folder
				local angle = t * curtains.spinSpeed + (index - 1) / #aura.curtainParts * math.pi * 2
				local rise = math.sin(t * 0.8 + index) * curtains.riseAmplitude
				carrier.CFrame = CFrame.new(
					position.X + math.cos(angle) * curtains.radius,
					feet + curtains.height / 2 + 0.3 + rise,
					position.Z + math.sin(angle) * curtains.radius
				)
			end
		end
	end
end

function FinishFx.CatchBurst(aura: Aura)
	local emitter = aura.bodyEmitter or aura.groundEmitter
	if emitter and aura.rateStep > 0 then
		emitter:Emit(burstCount(aura.def.catchBurst))
	end
end

function FinishFx.DestroyAura(aura: Aura)
	aura.folder:Destroy()
end

-- Intensity for a player's effects from the camera distance: 1 near, 0 beyond `limit` (times
-- the device's LOD distance scale). Other players' auras are off entirely under Low VFX.
function FinishFx.Intensity(distance: number, limit: number, isLocal: boolean, isAura: boolean): number
	if isLocal then
		return 1
	end
	if isAura and Lod.LowVfx() then
		return 0
	end
	return if distance <= limit * Lod.DistanceScale() then 1 else 0
end

return FinishFx
