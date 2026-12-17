--!strict
-- The one Index-title widget (Config/Titles): the overhead tag every client draws above a player
-- (Controllers/TitleController) and the preview chip in the Fish Index use the same builder, so a
-- title looks the same everywhere. Sized entirely in scale, so it fills whatever holds it: a
-- studs-sized BillboardGui overhead or a pixel row in a panel.
--
-- Effects follow the Titles ladder (see Config/Titles): plate, gradient, sweep, breathing rim,
-- themed particles, halo, prismatic. One shared Heartbeat loop at Titles.Fx.UpdateHz animates
-- every live tag; a tag set inactive (far away, off-screen) or any tag under Low VFX or Reduced
-- Motion holds still with no particles. Nothing flashes: every loop is a slow sine.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Titles = require(Shared.Config.Titles)

local Kit = require(script.Parent.Kit)
local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Lod = require(script.Parent.Parent.Visual.Lod)

local C = Kit.Color
local Fx = Titles.Fx
local TAU = math.pi * 2
local WHITE = Color3.new(1, 1, 1)

-- Prismatic stops (tier 7): a pastel spectrum that skips saturated red.
local PRISM = {
	Color3.fromRGB(255, 170, 230),
	Color3.fromRGB(255, 214, 150),
	Color3.fromRGB(190, 250, 170),
	Color3.fromRGB(140, 230, 255),
	Color3.fromRGB(190, 170, 255),
	Color3.fromRGB(255, 170, 230),
}

type Particle = { frame: Frame, age: number, life: number, x: number, y: number, vx: number, vy: number }
type Tag = {
	root: Frame,
	def: Titles.TitleDef,
	gradient: UIGradient?,
	rim: UIStroke?,
	halo: Frame?,
	layer: Frame?,
	particles: { Particle },
	maxParticles: number,
	active: boolean,
	phase: number,
}

local TitleTag = {}

local tags: { Tag } = {}
local clock = 0
local accumulator = 0
local loop: RBXScriptConnection? = nil
local rng = Random.new()

local function sequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local points = {}
	for index, color in colors do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(points)
end

local function still(): boolean
	local settings = ClientSettings.Get()
	return settings.reducedMotion or settings.lowVfx or Lod.LowVfx()
end

-- Particle look and motion per theme (positions and speeds in tag-relative scale units).
local function spawnParticle(tag: Tag, particle: Particle?)
	local layer = tag.layer
	if not layer then
		return
	end
	local style = tag.def.particle or "Sparkles"
	local colors = tag.def.colors
	local color = colors[rng:NextInteger(1, #colors)]:Lerp(WHITE, 0.25)
	local frame: Frame = if particle
		then particle.frame
		else Kit.Frame({
			Name = "Particle",
			BorderSizePixel = 0,
			Active = false,
			AnchorPoint = Vector2.new(0.5, 0.5),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			ZIndex = 1,
			Parent = layer,
		})
	local corner = frame:FindFirstChildOfClass("UICorner")
	local round = style == "Bubbles" or style == "Motes" or style == "Embers" or style == "Droplets"
	if round and not corner then
		local created = Instance.new("UICorner")
		created.CornerRadius = UDim.new(0.5, 0)
		created.Parent = frame
	elseif not round and corner then
		corner:Destroy()
	end
	local x, y, vx, vy = rng:NextNumber(0.08, 0.92), 0.5, 0, 0
	local size = 0.12
	if style == "Bubbles" then
		y, vy, vx, size = rng:NextNumber(0.6, 1.0), -rng:NextNumber(0.35, 0.6), rng:NextNumber(-0.02, 0.02), 0.14
		frame.BackgroundTransparency = 0.45
	elseif style == "Embers" then
		y, vy, vx, size = rng:NextNumber(0.5, 0.9), -rng:NextNumber(0.4, 0.7), rng:NextNumber(-0.04, 0.04), 0.1
		frame.BackgroundTransparency = 0.1
	elseif style == "Droplets" then
		y, vy, size = rng:NextNumber(0.1, 0.4), rng:NextNumber(0.35, 0.55), 0.1
		frame.BackgroundTransparency = 0.25
	elseif style == "Leaves" then
		y, vy, vx, size = rng:NextNumber(-0.1, 0.3), rng:NextNumber(0.2, 0.35), rng:NextNumber(-0.08, 0.08), 0.14
		frame.BackgroundTransparency = 0.15
		frame.Rotation = rng:NextNumber(0, 90)
	elseif style == "Motes" then
		y = rng:NextNumber(0.1, 0.9)
		vx, vy, size = rng:NextNumber(-0.06, 0.06), rng:NextNumber(-0.25, -0.1), 0.1
		frame.BackgroundTransparency = 0.3
	else -- Sparkles: a diamond that twinkles in place
		y, size = rng:NextNumber(0.0, 1.0), 0.16
		frame.Rotation = 45
		frame.BackgroundTransparency = 0
	end
	frame.BackgroundColor3 = color
	frame.Size = UDim2.fromScale(size, size)
	frame.Position = UDim2.fromScale(x, y)
	frame.Visible = true
	local life = Fx.ParticleLife * rng:NextNumber(0.75, 1.25)
	if particle then
		particle.age, particle.life, particle.x, particle.y, particle.vx, particle.vy = 0, life, x, y, vx, vy
	else
		table.insert(tag.particles, { frame = frame, age = 0, life = life, x = x, y = y, vx = vx, vy = vy })
	end
end

local function hideParticles(tag: Tag)
	for _, particle in tag.particles do
		particle.frame.Visible = false
	end
end

local function stepTag(tag: Tag, dt: number, frozen: boolean)
	local def = tag.def
	local t = clock + tag.phase
	if frozen or not tag.active then
		if tag.gradient then
			tag.gradient.Offset = Vector2.zero
		end
		if tag.rim then
			tag.rim.Transparency = 0.15
		end
		hideParticles(tag)
		return
	end
	local gradient = tag.gradient
	if gradient and def.tier >= 4 then
		local period = if def.tier >= 7 then Fx.PrismaticPeriod else Fx.SweepPeriod
		gradient.Offset = Vector2.new(math.sin(t * TAU / period) * 0.45, 0)
	end
	local rim = tag.rim
	if rim and def.tier >= 5 then
		rim.Transparency = 0.15 + 0.45 * (0.5 + 0.5 * math.sin(t * TAU / Fx.GlowPeriod))
	end
	local halo = tag.halo
	if halo then
		halo.BackgroundTransparency = 0.72 + 0.12 * math.sin(t * TAU / Fx.GlowPeriod)
	end
	if tag.maxParticles > 0 then
		while #tag.particles < tag.maxParticles do
			spawnParticle(tag, nil)
		end
		local style = def.particle or "Sparkles"
		for _, particle in tag.particles do
			particle.age += dt
			if particle.age >= particle.life then
				spawnParticle(tag, particle)
				continue
			end
			local k = particle.age / particle.life
			particle.x += particle.vx * dt
			particle.y += particle.vy * dt
			if style == "Embers" or style == "Leaves" then
				particle.x += math.sin((t + particle.life) * 3) * 0.01 * dt * 10
			end
			particle.frame.Position = UDim2.fromScale(particle.x, particle.y)
			-- Fade in and out over the particle's life (a slow sine, never a flash).
			local alpha = math.sin(k * math.pi)
			if style == "Sparkles" then
				local side = 0.05 + 0.13 * alpha
				particle.frame.Size = UDim2.fromScale(side, side)
				particle.frame.BackgroundTransparency = 1 - alpha
			else
				particle.frame.BackgroundTransparency = 1 - alpha * 0.8
			end
		end
	end
end

local function ensureLoop()
	if loop then
		return
	end
	loop = RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		local step = 1 / Fx.UpdateHz
		if accumulator < step then
			return
		end
		local elapsed = math.min(accumulator, 0.25)
		accumulator = 0
		clock += elapsed
		local frozen = still()
		local index = 1
		while index <= #tags do
			local tag = tags[index]
			if tag.root.Parent == nil then
				table.remove(tags, index)
			else
				stepTag(tag, elapsed, frozen)
				index += 1
			end
		end
		if #tags == 0 and loop then
			loop:Disconnect()
			loop = nil
		end
	end)
end

-- Builds the tag for `titleId` into a transparent Frame that fills its parent. nil for an unknown
-- id. `zIndex` is the base ZIndex (the tag uses base .. base + 3).
function TitleTag.Create(titleId: string, zIndex: number?): Frame?
	local def = Titles.Get(titleId)
	if not def then
		return nil
	end
	local z = zIndex or 1
	local tier = def.tier
	local main = def.colors[1]

	local root = Kit.Frame({
		Name = "TitleTag",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = false,
		ZIndex = z,
	})
	root:SetAttribute("TitleId", def.id)

	local halo: Frame? = nil
	if tier >= 6 then
		local created = Kit.Frame({
			Name = "Halo",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.08, 1.4),
			BackgroundColor3 = main,
			BackgroundTransparency = 0.75,
			Active = false,
			ZIndex = z,
			Parent = root,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = created
		halo = created
	end

	local rim: UIStroke? = nil
	if tier >= 2 then
		local plate = Kit.Frame({
			Name = "Plate",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.Ink:Lerp(main, 0.18),
			BackgroundTransparency = 0.22,
			Active = false,
			ZIndex = z + 1,
			Parent = root,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = plate
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Rim"
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = main
		stroke.Thickness = if tier >= 5 then 2 else 1.5
		stroke.Transparency = 0.15
		stroke.Parent = plate
		rim = stroke
	end

	local layer: Frame? = nil
	local maxParticles = if def.particle then Fx.Particles[tier] or 0 else 0
	if tier >= 7 then
		maxParticles = Fx.Particles[7]
	end
	if maxParticles > 0 then
		layer = Kit.Frame({
			Name = "Particles",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ClipsDescendants = false,
			Active = false,
			ZIndex = z + 2,
			Parent = root,
		})
	end

	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(if tier >= 2 then 0.88 else 1, 0.78)
	label.Font = Kit.FontHeavy
	label.Text = def.name
	label.TextScaled = true
	label.TextColor3 = if tier >= 3 then WHITE else main
	label.ZIndex = z + 3
	label.Parent = root
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = C.Ink
	textStroke.Thickness = 1.5
	textStroke.Parent = label

	local gradient: UIGradient? = nil
	if tier >= 3 then
		local created = Instance.new("UIGradient")
		created.Color = sequence(if tier >= 7 then PRISM else def.colors)
		created.Parent = label
		gradient = created
	end

	local tag: Tag = {
		root = root,
		def = def,
		gradient = gradient,
		rim = rim,
		halo = halo,
		layer = layer,
		particles = {},
		maxParticles = maxParticles,
		active = true,
		phase = rng:NextNumber(0, 10),
	}
	-- Tiers 1-3 never move, so they never join the loop.
	if tier >= 4 then
		table.insert(tags, tag)
		ensureLoop()
	end
	return root
end

-- Pauses (false) or resumes a tag's animation, e.g. when its player is far away.
function TitleTag.SetActive(root: Frame, active: boolean)
	for _, tag in tags do
		if tag.root == root then
			tag.active = active
			return
		end
	end
end

-- "#RRGGBB" of a title's main colour, for rich-text chat prefixes.
function TitleTag.Hex(titleId: string): string
	local def = Titles.Get(titleId)
	local color = if def then def.colors[1] else C.Foam
	return string.format(
		"#%02X%02X%02X",
		math.floor(color.R * 255 + 0.5),
		math.floor(color.G * 255 + 0.5),
		math.floor(color.B * 255 + 0.5)
	)
end

return TitleTag
