--!strict
-- One place that turns a creature (species + weight + mutations) into a model.
-- Used by the pond, by fish carried in hand, by the catch animation and by UI
-- previews, so a creature looks identical everywhere it appears.
--
-- Weight is reflected in size: ModelScale = (weight / baseWeight) ^ 0.65 (GDD §4), x1.35
-- for a Colossal (Creatures.Weight.ColossalScaleBoost). BuildOptions.maxLength caps the
-- drawn length (a pond can't hold a 60-stud leviathan); Built.trueLength keeps the real one.
--
-- Stacked mutations (2026-12-18) are layered: the body takes the tint / material of the
-- rarest mutation that has one (the primary when it does), the fins take the neon of the
-- rarest mutation that has fin neon, and every mutation adds its aura, rarest first, up to
-- Performance.MutationAuras.MaxAuras, with emitter rates thinned as the stack grows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Rarities = require(Shared.Config.Rarities)
local Performance = require(Shared.Config.Performance)

local Lod = require(script.Parent.Lod)
local PlaceholderRig = require(script.Parent.PlaceholderRig)

-- The particle emitters and lights a creature carries (mutation aura, rarity
-- sparkles), so distance LOD can switch them off and Low VFX can thin them out.
export type Effects = {
	emitters: { ParticleEmitter },
	baseRates: { number }, -- authored Rate per emitter, same index
	lights: { Light },
	enabled: boolean,
	rateScale: number,
}

export type Built = {
	model: Model,
	root: BasePart,
	joints: { [string]: Motor6D },
	species: Creatures.Species,
	scale: number, -- the drawn scale (after any maxLength cap)
	length: number, -- nose-to-tail length in studs as drawn (after any maxLength cap)
	trueLength: number, -- nose-to-tail length at the creature's real scale (uncapped)
	mutations: { Types.MutationId }, -- every mutation drawn, rarest first
	effects: Effects,
}

-- Optional extras for Build. `mutations`: every mutation the creature carries (stacking);
-- nil = just the `mutation` argument. `maxLength`: cap on the drawn length in studs; a
-- creature longer than this at its real scale is drawn scaled down to fit.
export type BuildOptions = {
	mutations: { Types.MutationId }?,
	maxLength: number?,
}

local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local AURA_SCALE_MIN = 0.6
-- Was 3.0: the Colossal size jump draws a 12x fish at scale 6.79, and its aura must not look
-- like a minnow's (reports/Mutation stacking and roster expansion.md asks to raise the clamp).
local AURA_SCALE_MAX = 4.5

local CreatureModel = {}

local function findTemplate(species: Creatures.Species): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local creatures = assets and assets:FindFirstChild("Creatures")
	local biome = creatures and creatures:FindFirstChild(species.biome)
	local template = biome and biome:FindFirstChild(species.id)
	if template and template:IsA("Model") and template.PrimaryPart then
		return template
	end
	return nil
end

-- The rig "bone" a part belongs to: the first-level child of the model it sits under.
local function boneNameOf(model: Model, part: BasePart): string
	local current: Instance = part
	while current.Parent and current.Parent ~= model do
		current = current.Parent
	end
	return current.Name
end

function CreatureModel.AddSparkles(attachment: Attachment, color: Color3, rate: number, size: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Sparkles"
	emitter.Texture = SPARKLE_TEXTURE
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.8
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = attachment
end

-- Distinct, mobile-budgeted (combined Rate <= 14 per creature) multi-layered
-- ParticleEmitter auras for each mutation so every variant reads at a glance.
-- `ownsLight`: only the rarest aura of a stack touches the creature's one MutationLight, so
-- a stacked fish never carries two lights or two tweens fighting over one.
local function addMutationAura(
	attachment: Attachment,
	root: BasePart,
	mutation: Types.MutationId,
	scale: number,
	existingLight: PointLight?,
	ownsLight: boolean
)
	local s = math.clamp(scale, AURA_SCALE_MIN, AURA_SCALE_MAX)

	if mutation == "StormCharged" then
		-- Layer 1: crisp cyan/white electric spark streaks (high speed, short life).
		local arcs = Instance.new("ParticleEmitter")
		arcs.Name = "StormArcs"
		arcs.Orientation = Enum.ParticleOrientation.VelocityParallel
		arcs.Squash = NumberSequence.new(1.2)
		arcs.Color = ColorSequence.new(Color3.fromRGB(240, 252, 255), Color3.fromRGB(70, 225, 255))
		arcs.LightEmission = 1
		arcs.LightInfluence = 0
		arcs.Rate = 9
		arcs.Lifetime = NumberRange.new(0.14, 0.28)
		arcs.Speed = NumberRange.new(5 * s, 11 * s)
		arcs.SpreadAngle = Vector2.new(180, 180)
		arcs.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		arcs.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		arcs.Parent = attachment

		-- Layer 2: sharp electric star flickers.
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "StormSparks"
		sparks.Texture = SPARKLE_TEXTURE
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 252, 185), Color3.fromRGB(110, 235, 255))
		sparks.LightEmission = 1
		sparks.LightInfluence = 0
		sparks.Rate = 5
		sparks.Lifetime = NumberRange.new(0.2, 0.38)
		sparks.Speed = NumberRange.new(2 * s, 5 * s)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.RotSpeed = NumberRange.new(-220, 220)
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparks.Parent = attachment

		-- Bright cyan PointLight override/creation.
		if ownsLight then
			local light = existingLight or Instance.new("PointLight")
			light.Name = "MutationLight"
			light.Color = Color3.fromRGB(110, 232, 255)
			light.Range = 10 * s
			light.Brightness = 2.0
			light.Shadows = false
			light.Parent = root
		end
	elseif mutation == "VoidTouched" then
		-- Layer 1: rising dark-violet/obsidian smoke wisps.
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "VoidSmoke"
		smoke.Texture = SMOKE_TEXTURE
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Color = ColorSequence.new(Color3.fromRGB(24, 10, 42), Color3.fromRGB(88, 22, 136))
		smoke.LightEmission = 0
		smoke.LightInfluence = 0.2
		smoke.Rate = 7
		smoke.Lifetime = NumberRange.new(0.75, 1.3)
		smoke.Speed = NumberRange.new(0.8 * s, 1.8 * s)
		smoke.SpreadAngle = Vector2.new(35, 35)
		smoke.Drag = 1.2
		smoke.RotSpeed = NumberRange.new(-45, 45)
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45 * s),
			NumberSequenceKeypoint.new(1, 1.05 * s),
		})
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.4),
			NumberSequenceKeypoint.new(0.65, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		})
		smoke.Parent = attachment

		-- Layer 2: bright neon magenta orbiting star motes.
		local motes = Instance.new("ParticleEmitter")
		motes.Name = "VoidMotes"
		motes.Texture = SPARKLE_TEXTURE
		motes.Color = ColorSequence.new(Color3.fromRGB(255, 95, 255), Color3.fromRGB(175, 60, 255))
		motes.LightEmission = 1
		motes.LightInfluence = 0
		motes.LockedToPart = true
		motes.Rate = 7
		motes.Lifetime = NumberRange.new(0.55, 1.0)
		motes.Speed = NumberRange.new(1.2 * s, 2.8 * s)
		motes.SpreadAngle = Vector2.new(180, 180)
		motes.Drag = 2.5
		motes.RotSpeed = NumberRange.new(-160, 160)
		motes.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		motes.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.75, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		motes.Parent = attachment

		if ownsLight and existingLight then
			existingLight.Brightness = 1.8
			existingLight.Range = 9.5 * s
		end
	elseif mutation == "Bioluminescent" then
		-- Layer 1: drifting glowing cyan/teal deep-sea plankton spores.
		local spores = Instance.new("ParticleEmitter")
		spores.Name = "BioSpores"
		spores.Color = ColorSequence.new(Color3.fromRGB(90, 255, 238), Color3.fromRGB(0, 195, 225))
		spores.LightEmission = 1
		spores.LightInfluence = 0
		spores.Rate = 8
		spores.Lifetime = NumberRange.new(1.0, 1.8)
		spores.Speed = NumberRange.new(0.4 * s, 1.2 * s)
		spores.SpreadAngle = Vector2.new(180, 180)
		spores.Drag = 1.5
		spores.Acceleration = Vector3.new(0, 0.45, 0)
		spores.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14 * s),
			NumberSequenceKeypoint.new(0.4, 0.22 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		spores.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		spores.Parent = attachment

		-- Layer 2: soft teal bio-glow halo puffs.
		local glow = Instance.new("ParticleEmitter")
		glow.Name = "BioGlow"
		glow.Texture = SMOKE_TEXTURE
		glow.Color = ColorSequence.new(Color3.fromRGB(45, 245, 220), Color3.fromRGB(20, 180, 255))
		glow.LightEmission = 0.9
		glow.LightInfluence = 0
		glow.LockedToPart = true
		glow.Rate = 4
		glow.Lifetime = NumberRange.new(0.9, 1.5)
		glow.Speed = NumberRange.new(0.1, 0.35)
		glow.SpreadAngle = Vector2.new(180, 180)
		glow.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5 * s),
			NumberSequenceKeypoint.new(1, 1.05 * s),
		})
		glow.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		glow.Parent = attachment

		-- Pulsing teal glow light.
		if ownsLight then
			local light = existingLight or Instance.new("PointLight")
			light.Name = "MutationLight"
			light.Color = Color3.fromRGB(50, 240, 230)
			light.Range = 9.5 * s
			light.Brightness = 1.2
			light.Shadows = false
			light.Parent = root

			local pulse = TweenService:Create(
				light,
				TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Brightness = 2.3 }
			)
			pulse:Play()
			light.Destroying:Once(function()
				pulse:Cancel()
			end)
		end
	elseif mutation == "Golden" then
		-- Layer 1: shimmering warm gold star glints hugging the body.
		local glints = Instance.new("ParticleEmitter")
		glints.Name = "GoldGlints"
		glints.Texture = SPARKLE_TEXTURE
		glints.Color = ColorSequence.new(Color3.fromRGB(255, 250, 200), Color3.fromRGB(255, 195, 45))
		glints.LightEmission = 1
		glints.LightInfluence = 0
		glints.LockedToPart = true
		glints.Rate = 6
		glints.Lifetime = NumberRange.new(0.45, 0.85)
		glints.Speed = NumberRange.new(0.3 * s, 1.0 * s)
		glints.SpreadAngle = Vector2.new(180, 180)
		glints.RotSpeed = NumberRange.new(-120, 120)
		glints.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.35, 0.42 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		glints.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.65, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		glints.Parent = attachment

		-- Layer 2: upward golden gleam motes.
		local gleam = Instance.new("ParticleEmitter")
		gleam.Name = "GoldGleam"
		gleam.Texture = SPARKLE_TEXTURE
		gleam.EmissionDirection = Enum.NormalId.Top
		gleam.Color = ColorSequence.new(Color3.fromRGB(255, 226, 105), Color3.fromRGB(255, 175, 25))
		gleam.LightEmission = 0.95
		gleam.LightInfluence = 0
		gleam.Rate = 6
		gleam.Lifetime = NumberRange.new(0.65, 1.15)
		gleam.Speed = NumberRange.new(1.4 * s, 2.8 * s)
		gleam.SpreadAngle = Vector2.new(35, 35)
		gleam.Drag = 1.5
		gleam.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.26 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		gleam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		gleam.Parent = attachment

		if ownsLight and not existingLight then
			local light = Instance.new("PointLight")
			light.Name = "MutationLight"
			light.Color = Color3.fromRGB(255, 212, 85)
			light.Range = 7 * s
			light.Brightness = 1.2
			light.Shadows = false
			light.Parent = root
		end
	elseif mutation == "Albino" then
		-- Layer 1: soft iridescent pearl shimmer mist.
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "PearlMist"
		mist.Texture = SMOKE_TEXTURE
		mist.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(220, 244, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 228, 246)),
		})
		mist.LightEmission = 0.55
		mist.LightInfluence = 0.25
		mist.Rate = 5
		mist.Lifetime = NumberRange.new(0.9, 1.5)
		mist.Speed = NumberRange.new(0.3 * s, 0.9 * s)
		mist.SpreadAngle = Vector2.new(180, 180)
		mist.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45 * s),
			NumberSequenceKeypoint.new(1, 0.95 * s),
		})
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.5, 0.8),
			NumberSequenceKeypoint.new(1, 1),
		})
		mist.Parent = attachment

		-- Layer 2: delicate opalescent glints.
		local glints = Instance.new("ParticleEmitter")
		glints.Name = "PearlSparkles"
		glints.Texture = SPARKLE_TEXTURE
		glints.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(225, 240, 255))
		glints.LightEmission = 0.9
		glints.LightInfluence = 0
		glints.Rate = 5
		glints.Lifetime = NumberRange.new(0.55, 1.0)
		glints.Speed = NumberRange.new(0.5 * s, 1.3 * s)
		glints.SpreadAngle = Vector2.new(180, 180)
		glints.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28 * s),
			NumberSequenceKeypoint.new(1, 0),
		})
		glints.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		glints.Parent = attachment
	end
end

-- Recolours a rig for its mutation. `effects` adds the light and particle trail
-- (skipped for UI previews, where ViewportFrames cannot draw them anyway).
-- `list` is rarest first (Mutations.Normalize); empty = Normal, nothing changes.
local function applyMutations(model: Model, root: BasePart, list: { Types.MutationId }, scale: number, effects: boolean)
	if #list == 0 then
		return
	end
	-- Body: the rarest mutation with a tint or material (the primary whenever it has one, so a
	-- Bioluminescent Golden fish still reads gold); fins: the rarest one with fin neon.
	local bodyVisual: Mutations.MutationVisual? = nil
	local finNeon: Color3? = nil
	for _, id: Types.MutationId in list do
		local visual = Mutations.Get(id).visual
		if bodyVisual == nil and ((visual.tint ~= nil and visual.tintStrength > 0) or visual.material ~= nil) then
			bodyVisual = visual
		end
		if finNeon == nil and visual.finNeon ~= nil then
			finNeon = visual.finNeon
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root then
			local bone = boneNameOf(model, descendant)
			local isGlowPart = string.find(bone, "Fin") ~= nil or bone == "Lure"
			if finNeon and isGlowPart then
				descendant.Material = Enum.Material.Neon
				descendant.Color = finNeon
			elseif descendant.Material ~= Enum.Material.Neon and bodyVisual then
				-- Authored glow details (eyes, lure bulbs) keep their own colour.
				if bodyVisual.tint and bodyVisual.tintStrength > 0 then
					descendant.Color = descendant.Color:Lerp(bodyVisual.tint, bodyVisual.tintStrength)
				end
				if bodyVisual.material then
					descendant.Material = bodyVisual.material
				end
			end
		end
	end
	if not effects then
		return
	end

	-- One MutationLight per creature, from the rarest mutation that has a light colour.
	local light: PointLight? = nil
	for _, id: Types.MutationId in list do
		local color = Mutations.Get(id).visual.light
		if color then
			local created = Instance.new("PointLight")
			created.Name = "MutationLight"
			created.Color = color
			created.Range = 8 * scale
			created.Brightness = 1.5
			created.Shadows = false
			created.Parent = root
			light = created
			break
		end
	end
	local aura = root:FindFirstChild("AuraAttachment")
	if not (aura and aura:IsA("Attachment")) then
		return
	end
	-- Every mutation adds its aura, rarest first, capped for the mobile particle budget; the
	-- rates thin out as the stack grows so a 3-aura fish costs well under 3 auras.
	local budget = Performance.MutationAuras
	local count = math.min(#list, budget.MaxAuras)
	local authored: { [Instance]: boolean } = {}
	for _, child in aura:GetChildren() do
		authored[child] = true
	end
	for index = 1, count do
		addMutationAura(aura, root, list[index], scale, light, index == 1)
	end
	local rateScale = budget.StackRateScale[count] or budget.StackRateScale[#budget.StackRateScale]
	if count > 1 and rateScale ~= 1 then
		for _, child in aura:GetChildren() do
			if not authored[child] and child:IsA("ParticleEmitter") then
				child.Rate *= rateScale
			end
		end
	end
end

-- Builds an unparented, non-colliding creature model with an anchored RootPart.
-- Move it by setting `root.CFrame`; animate it with CreatureModel.AnimateSwim.
-- `mutation` is the primary mutation; `opts.mutations` lists every one (stacking), and
-- `opts.maxLength` caps the drawn length in studs (see BuildOptions).
function CreatureModel.Build(
	speciesId: string,
	weight: number,
	mutation: Types.MutationId,
	effects: boolean,
	opts: BuildOptions?
): Built?
	local species = Creatures.Get(speciesId)
	if not species then
		return nil
	end
	local options: BuildOptions = opts or {}
	local list = Mutations.ListOf({ mutation = mutation, mutations = options.mutations })
	if mutation ~= "Normal" and not Mutations.Has(list, mutation) then
		table.insert(list, mutation)
		list = Mutations.Normalize(list)
	end
	local trueScale = Creatures.ModelScale(weight / species.baseWeight)
	local trueLength = species.length * trueScale
	local scale = trueScale
	local maxLength = options.maxLength
	if maxLength and maxLength > 0 and trueLength > maxLength then
		scale = trueScale * maxLength / trueLength
	end

	local template = findTemplate(species)
	local model = if template then template:Clone() else PlaceholderRig.Build(species)
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return nil
	end

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Anchored = descendant == root
		end
	end
	model:ScaleTo(scale)
	applyMutations(model, root, list, scale, effects)

	local info = Rarities.Get(species.rarity)
	local aura = root:FindFirstChild("AuraAttachment")
	if effects and info.hasAura and aura and aura:IsA("Attachment") then
		CreatureModel.AddSparkles(aura, info.color, 4, 0.35 * scale)
	end

	local joints: { [string]: Motor6D } = {}
	local fx: Effects = { emitters = {}, baseRates = {}, lights = {}, enabled = true, rateScale = 1 }
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") then
			joints[descendant.Name] = descendant
		elseif descendant:IsA("ParticleEmitter") then
			table.insert(fx.emitters, descendant)
			table.insert(fx.baseRates, descendant.Rate)
		elseif descendant:IsA("Light") then
			table.insert(fx.lights, descendant)
		end
	end
	CreatureModel.SetEffects(fx, true, Lod.ParticleScale())

	return {
		model = model,
		root = root,
		joints = joints,
		species = species,
		scale = scale,
		length = species.length * scale,
		trueLength = trueLength,
		mutations = list,
		effects = fx,
	}
end

-- Switches a creature's particles and lights on or off and scales emitter rates
-- (Config/Performance). Only writes when something changed, so it is safe per frame.
function CreatureModel.SetEffects(effects: Effects, enabled: boolean, rateScale: number)
	if effects.enabled == enabled and effects.rateScale == rateScale then
		return
	end
	local rescale = effects.rateScale ~= rateScale
	effects.enabled = enabled
	effects.rateScale = rateScale
	for index, emitter in effects.emitters do
		emitter.Enabled = enabled
		if rescale then
			emitter.Rate = effects.baseRates[index] * rateScale
		end
	end
	for _, light in effects.lights do
		light.Enabled = enabled
	end
end

local function setJoint(joints: { [string]: Motor6D }, name: string, transform: CFrame)
	local motor = joints[name]
	if motor then
		motor.Transform = transform
	end
end

-- Procedural sine-wave swim through the Motor6D chain (head -> tail lag).
-- `beat` drives the tail (radians), `now` drives slow idle motions, `intensity`
-- scales the amplitude (1 = cruising, higher = thrashing on the line / in hand).
-- Call during RunService.PreSimulation, where Motor6D.Transform writes are picked up.
function CreatureModel.AnimateSwim(
	joints: { [string]: Motor6D },
	beat: number,
	now: number,
	phase: number,
	intensity: number
)
	local k = intensity
	setJoint(joints, "Body", CFrame.Angles(0, math.sin(beat + 1.2) * 0.06 * k, 0))
	setJoint(joints, "Head", CFrame.Angles(0, math.sin(beat + 2.0) * -0.08 * k, 0))
	setJoint(joints, "Tail", CFrame.Angles(0, math.sin(beat) * 0.32 * k, 0))
	-- Extra tail segments (serpentine creatures) carry the wave further back.
	setJoint(joints, "Tail2", CFrame.Angles(0, math.sin(beat - 0.7) * 0.34 * k, 0))
	setJoint(joints, "Tail3", CFrame.Angles(0, math.sin(beat - 1.4) * 0.36 * k, 0))
	setJoint(joints, "TailFin", CFrame.Angles(0, math.sin(beat - 0.9) * 0.42 * k, 0))
	local flap = math.sin(beat * 0.5) * 0.28 * k
	setJoint(joints, "LeftFin", CFrame.Angles(0, 0, flap))
	setJoint(joints, "RightFin", CFrame.Angles(0, 0, -flap))
	setJoint(joints, "DorsalFin", CFrame.Angles(0, 0, math.sin(beat * 0.5 + 0.6) * 0.05 * k))
	setJoint(joints, "Jaw", CFrame.Angles((math.sin(now * 0.9 + phase) * 0.5 + 0.5) * -0.22, 0, 0))
	setJoint(joints, "Lure", CFrame.Angles(math.sin(now * 1.4 + phase) * 0.12, 0, math.sin(beat * 0.3) * 0.1))
end

return CreatureModel
