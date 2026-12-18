--!strict
-- Client-side pond presentation: creature models swimming along cubic Bezier
-- paths inside each pond's water volume, mutation / aura VFX, inspection cards
-- and pond event effects. Phase 3.3: the Gold Aura (Master Aquarium pass) around an
-- owner's water and the Angler's Club mark on the pond marker.
--
-- The server never simulates swimming. It only replicates which creatures are
-- slotted (PondSync); every position here is cosmetic and local.
--
-- Performance (improvement plan 3.5, Config/Performance): every pond picks a LOD
-- tier from the camera each frame. Near ponds animate fully; farther ones update
-- joints at a reduced rate, then freeze joints and decimate the swim path, then
-- freeze; small fish are hidden at a distance, and auras / Highlights switch off.
-- Off-screen ponds only advance path time. The loop is tagged in the MicroProfiler
-- as RII.PondSwim (with RII.CreatureJoints nested).
--
-- Streaming: the Pond<n> models are Persistent (BuildGreybox), so their Water part
-- is always present. The code still tolerates a Water part leaving the world (map
-- rebuilt, or a place without Persistent ponds): its fish are hidden until it is
-- back, and a rebuilt pond is re-bound on the next retry.
--
-- Growth (GreyboxVersion 6, Config/PondConfig Growth): every hole is dug at its largest
-- size and `Water` is that largest volume. The pond shown is the owner's tier from
-- PondSnapshot.maxSlots: this controller resizes the map's WaterBody / WaterTop / Floor and
-- the four Bank blocks to it (locally, cosmetic only), tweens them when the owner buys a
-- slot, and keeps every fish inside the tier. On a v5 map (no WaterBody) the whole Water
-- part is the pond, as before.
--
-- Pond trim (Config/GearStyles Trim / TrimLayout): every client draws each owner's worn trim (the
-- owner's PondTrimStyle attribute) as a band, caps and accents on the bank top round the shown tier.
-- Local parts in PondVisuals (never streamed), hidden while the pond's Water part is out of the
-- world, re-laid with the growth tween, rebuilt when Low VFX changes (it drops the inlay and studs),
-- and removed when the owner takes it off, leaves or the pond changes hands.
--
-- Swimming (PondConfig.Swim): targets lean to the edges of each fish's roam box and must
-- be a real distance away, depth follows the species' habit (bed / mid-water / surface),
-- fish avoid each other's next targets, pause now and then, and turn smoothly. Every
-- Bezier control point stays inside the roam box, so the whole curve does (convex hull):
-- containment without clamping positions. The drawn size is capped to the tier (length
-- and the model's measured height); the true size shows in hand and in every menu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Monetization = require(Shared.Config.Monetization)
local Performance = require(Shared.Config.Performance)
local PondConfig = require(Shared.Config.PondConfig)
local GearStyles = require(Shared.Config.GearStyles)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Parent.UI.Kit)
local CreatureModel = require(script.Parent.Parent.Visual.CreatureModel)
local Effects = require(script.Parent.Parent.Visual.Effects)
local HighlightPool = require(script.Parent.Parent.Visual.HighlightPool)
local FloatingText = require(script.Parent.Parent.Visual.FloatingText)
local Lod = require(script.Parent.Parent.Visual.Lod)
local AudioController = require(script.Parent.AudioController)

local Theme = Kit.Theme

type PondSnapshot = Types.PondSnapshot
type PondFish = Types.PondFish
type SpeciesQuirk = "None" | "Puffer" | "Crab" | "Manta" | "Angler"

type FishVisual = {
	uid: string,
	slot: number,
	goldPerSec: number,
	nextGoldTickAt: number,
	signature: string, -- species/weight/mutation; a change forces a rebuild
	model: Model,
	root: BasePart,
	joints: { [string]: Motor6D },
	effects: CreatureModel.Effects,
	card: TextLabel?,
	highlightKey: string?, -- set while a pooled Highlight is held
	highlightColor: Color3?, -- Mythic / Void / Storm fish get one when close enough
	auraRank: number, -- 1 = the pond's best earner; only the top Creature.MaxAuraFishPerPond draw auras
	hideDistance: number, -- unscaled; bigger fish stay visible farther (Performance.Creature)
	hidden: boolean, -- unparented by distance LOD
	jointAccum: number, -- seconds since the last joint update (Mid tier)
	pathAccum: number, -- seconds since the last root write (Far tier)
	swimIntensity: number, -- from this frame's path pass, for the joint pass
	quirk: SpeciesQuirk,
	habit: PondConfig.SwimHabit,
	baseScale: number,
	appliedScale: number,
	inflateMult: number,
	inflateVel: number,
	length: number, -- drawn length (studs, after the tier cap)
	capped: boolean, -- drawn smaller than its true size; rebuilt when the tier changes
	bodyHalfY: number, -- half the drawn model's measured height (studs)
	-- Bezier segment in the water part's local space
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	t: number,
	duration: number,
	speed: number, -- studs / second (per-fish jitter included)
	idle: boolean, -- this segment is a short hover and turn
	facing: Vector3, -- smoothed heading in water space
	facingAt: number, -- os.clock() of the last heading update
	phase: number,
	tempo: number, -- tail beat frequency multiplier
	-- Roam box (water space): every control point stays inside it.
	boxCenter: Vector3,
	boxHalf: Vector3,
}

-- The map's visible pond parts (GreyboxVersion 6), with the measurements this controller
-- needs to lay them out at any tier. nil on a v5 map.
type Basin = {
	body: BasePart,
	top: BasePart,
	floor: BasePart,
	banks: { BasePart }, -- N, S, E, W
	topY: number, -- WaterTop centre, water space
	topThickness: number,
	floorThickness: number,
	floorLip: number, -- floor overhang past the water on each side
	bankOuter: number, -- banks' outer half-size (under the rim), water space
	bankHeight: number,
	bankY: number, -- banks' centre, water space
}

type PondView = {
	plot: number,
	ownerUserId: number,
	model: Instance,
	water: BasePart,
	inWorld: boolean, -- false while the Water part is out of the world (streamed out / rebuilt)
	ancestryConnection: RBXScriptConnection?,
	center: Vector3, -- bounding sphere for LOD (the shown tier)
	radius: number,
	fish: { [string]: FishVisual },
	starfallUntil: number,
	marker: BillboardGui?,
	markerOwner: number,
	markerSub: TextLabel?,
	aura: Model?, -- Gold Aura (Phase 3.3); nil = off
	auraSparkles: ParticleEmitter?,
	basin: Basin?,
	slots: number, -- tier shown (maxSlots, clamped); 0 = not laid out yet
	footprint: number, -- studs, square
	depth: number, -- studs below the surface
	surfaceY: number, -- water space y of the surface (top of Water)
	growthTweens: { Tween },
	-- Pond trim (GearStyles): drawn from the owner's PondTrimStyle attribute.
	trim: Model?,
	trimParts: { [string]: BasePart }, -- piece name -> part (GearStyles.TrimLayout names)
	trimStyle: string?, -- style id drawn now (nil = none)
	trimLowVfx: boolean, -- the piece set drawn (Low VFX drops the inlay and studs)
	trimOwner: Player?, -- whose attribute is watched
	trimConnection: RBXScriptConnection?,
}

local CARD_DISTANCE = 55
local CARD_SIZE = Vector2.new(7.5, 3.4) -- studs
local MAX_CARD_OFFSET_Y = 11 -- studs: clamps 12x Colossal fish so cards stay on-screen
local MARKER_SIZE = Vector2.new(190, 78) -- pixels: constant on screen so it reads from across the map
local MARKER_HEIGHT = 36 -- studs above the water (clears the hub cliff from most angles)
local RIPPLE_DISTANCE = 220 -- studs from camera for ambient weather ripples
local RAIN_RIPPLE_INTERVAL = 0.30 -- seconds between ambient ripple ticks in Rain
local STORM_RIPPLE_INTERVAL = 0.15 -- seconds between ambient ripple ticks in Storm
local RAIN_RIPPLE_COLOR = Color3.fromRGB(205, 232, 255)
local STORM_RIPPLE_COLOR = Color3.fromRGB(185, 220, 255)
local CARD_GRADIENT_TOP = Color3.fromRGB(28, 40, 62)
local CARD_GRADIENT_BOTTOM = Color3.fromRGB(12, 18, 30)
local CARD_TEXT_STROKE = Color3.fromRGB(10, 14, 22)

local GOLD_TICK_INTERVAL = 5.0 -- seconds between staggered +gold floating popups
local GOLD_TICK_DISTANCE = 95 -- studs from local player to own pond
local GOLD_TICK_COLOR = Color3.fromRGB(255, 224, 96)
local EVENT_AUDIO_DISTANCE = 110
local VOID_HIGHLIGHT_COLOR = Color3.fromRGB(190, 90, 255)
local STORM_HIGHLIGHT_COLOR = Color3.fromRGB(90, 232, 255)
local SURGE_TEXT_COLOR = Color3.fromRGB(120, 240, 255)
local STARFALL_TEXT_COLOR = Color3.fromRGB(255, 232, 120)
local BLESSING_TEXT_COLOR = Color3.fromRGB(128, 255, 176)

local PUFFER_TRIGGER_DISTANCE = 14 -- studs: local player proximity to puff up
local PUFFER_MAX_SCALE = 1.45
local PUFFER_INFLATE_STIFFNESS = 140
local PUFFER_INFLATE_DAMPING = 10
local PUFFER_DEFLATE_STIFFNESS = 48
local PUFFER_DEFLATE_DAMPING = 11

-- Species quirks keep their old feel on top of the shared swim model.
local MANTA_SPEED = 0.78
local MANTA_TEMPO = 0.55
local ANGLER_SPEED = 0.85
local TEMPO_SCALE = 9 -- tail beats: tempo = TEMPO_SCALE / sqrt(length), clamped
local TEMPO_MIN = 2.5
local TEMPO_MAX = 9
local MIN_SEGMENT_SECONDS = 0.8

local Tags = Performance.ProfilerTags
local CreatureLod = Performance.Creature
local Swim = PondConfig.Swim
local Growth = PondConfig.Growth

local PondVisualController = {}

local rng = Random.new()
local views: { [number]: PondView } = {}
local pending: { [number]: PondSnapshot } = {}
local container: Folder

-- Scratch buffers reused every frame by the swim loop (no per-frame allocation).
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local jointQueue: { FishVisual } = {}

-- Inspection cards ---------------------------------------------------------------------

local function buildCard(species: Creatures.Species, root: BasePart, scale: number, colossal: boolean): TextLabel
	local info = Rarities.Get(species.rarity)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "InspectCard"
	billboard.Adornee = root
	billboard.Size = UDim2.fromScale(CARD_SIZE.X, CARD_SIZE.Y)
	billboard.StudsOffsetWorldSpace =
		Vector3.new(0, math.min(species.length * scale * 0.35 + 2.2, MAX_CARD_OFFSET_Y), 0)
	billboard.MaxDistance = CARD_DISTANCE
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.Parent = root

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	card.BackgroundTransparency = 0.08
	card.BorderSizePixel = 0
	card.Parent = billboard
	Kit.Gradient(card, CARD_GRADIENT_TOP, CARD_GRADIENT_BOTTOM)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.16, 0)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = if colossal then Theme.Gold else info.color
	stroke.Thickness = if colossal then 2.5 else 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Theme.Text
	label.TextStrokeColor3 = CARD_TEXT_STROKE
	label.TextStrokeTransparency = 0.3
	label.RichText = true
	label.TextWrapped = true
	label.Parent = card

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.07, 0)
	padding.PaddingBottom = UDim.new(0.07, 0)
	padding.PaddingLeft = UDim.new(0.05, 0)
	padding.PaddingRight = UDim.new(0.05, 0)
	padding.Parent = label

	return label
end

local function cardText(fish: PondFish, species: Creatures.Species): string
	local info = Rarities.Get(species.rarity)
	local hex = info.color:ToHex()
	local mutationLine = ""
	local prefix = Mutations.PrefixName(Mutations.ListOf(fish))
	if prefix ~= "" then
		mutationLine = ` · {prefix}`
	end
	local header = if fish.colossal
		then `<font color="#FFCC40">★ COLOSSAL ★</font>\n{species.name}`
		else species.name
	return `{header}\n<font color="#{hex}">[{species.rarity}]{mutationLine}</font>\n<font color="#FFCC40">{Format.Rate(
		fish.goldPerSec
	)}</font> · {Format.Weight(fish.weight)}`
end

local function signatureOf(fish: PondFish): string
	local list = table.concat(Mutations.ListOf(fish), ",")
	return `{fish.speciesId}|{fish.weight}|{fish.mutation}|{list}|{fish.colossal}`
end

local function clampToBox(point: Vector3, center: Vector3, half: Vector3): Vector3
	return Vector3.new(
		math.clamp(point.X, center.X - half.X, center.X + half.X),
		math.clamp(point.Y, center.Y - half.Y, center.Y + half.Y),
		math.clamp(point.Z, center.Z - half.Z, center.Z + half.Z)
	)
end

local function axisDistance(position: number, step: number, middle: number, extent: number): number
	if step > 1e-4 then
		return (middle + extent - position) / step
	elseif step < -1e-4 then
		return (middle - extent - position) / step
	end
	return math.huge
end

-- Distance from `start` along unit `direction` to the box's boundary (0 if outside).
local function distanceToBoxEdge(start: Vector3, direction: Vector3, center: Vector3, half: Vector3): number
	local best = math.min(
		axisDistance(start.X, direction.X, center.X, half.X),
		axisDistance(start.Y, direction.Y, center.Y, half.Y),
		axisDistance(start.Z, direction.Z, center.Z, half.Z)
	)
	return if best == math.huge then 0 else math.max(best, 0)
end

local function classifyQuirk(speciesId: string): SpeciesQuirk
	local lower = string.lower(speciesId)
	if string.find(lower, "puffer", 1, true) then
		return "Puffer"
	elseif string.find(lower, "crab", 1, true) then
		return "Crab"
	elseif string.find(lower, "manta", 1, true) then
		return "Manta"
	elseif string.find(lower, "angler", 1, true) then
		return "Angler"
	end
	return "None"
end

local function releaseHighlight(visual: FishVisual)
	local key = visual.highlightKey
	if key then
		visual.highlightKey = nil
		HighlightPool.Release(key)
	end
end

local function destroyFishVisual(visual: FishVisual)
	releaseHighlight(visual)
	visual.model:Destroy()
end

-- Tier geometry ---------------------------------------------------------------------------

-- Segment timing: part smoothstep, part linear (Swim.EaseMix), so fish surge gently
-- between waypoints instead of stopping at each one.
local function easeT(t: number): number
	return t + Swim.EaseMix * (t * t * (3 - 2 * t) - t)
end

local function bezier(visual: FishVisual, t: number): (Vector3, Vector3)
	local u = 1 - t
	local p0, p1, p2, p3 = visual.p0, visual.p1, visual.p2, visual.p3
	local position = p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
	local tangent = (p1 - p0) * (3 * u * u) + (p2 - p1) * (6 * u * t) + (p3 - p2) * (3 * t * t)
	return position, tangent
end

-- Where the fish is on its path now (water space).
local function pathPosition(visual: FishVisual): Vector3
	local position = bezier(visual, easeT(visual.t))
	return position
end

-- The roam box (water space) for a fish of drawn `length` and half-height `bodyHalfY` in
-- the view's tier: the tier box inset by the body, never below Swim.MinRoamFraction of the
-- tier on X / Z, and at least Swim.MinRoamDepth of vertical travel. A fish too tall for that
-- may break the surface with its back; it never sinks into the bed.
local function roamBox(view: PondView, length: number, bodyHalfY: number): (Vector3, Vector3)
	local halfFootprint = view.footprint / 2
	local inset = length * Swim.BodyInset + Swim.EdgeMargin
	local halfXZ = math.max(halfFootprint - inset, halfFootprint * Swim.MinRoamFraction)
	local surface = view.surfaceY
	local low = surface - view.depth + bodyHalfY + Swim.EdgeMargin
	local high = surface - bodyHalfY - Swim.EdgeMargin
	local minRange = math.max(Swim.MinRoamDepth, view.depth * Swim.MinRoamDepthFraction)
	if high - low < minRange then
		high = low + minRange
	end
	return Vector3.new(0, (low + high) / 2, 0), Vector3.new(halfXZ, (high - low) / 2, halfXZ)
end

local function lengthCap(view: PondView, colossal: boolean): number
	return view.footprint * (if colossal then Swim.ColossalLengthCap else Swim.LengthCap)
end

local function heightCap(view: PondView): number
	return view.depth * Swim.MaxHeightFraction
end

-- Builds the creature at its true size, capped to the tier: length (Swim.LengthCap) and
-- the built model's measured height (Swim.MaxHeightFraction of the depth), so an upright
-- or deep-bodied fish fits as well as a long one. Returns the drawn height too.
local function buildForTier(view: PondView, fish: PondFish): (CreatureModel.Built?, number)
	local options: CreatureModel.BuildOptions = {
		mutations = fish.mutations,
		maxLength = lengthCap(view, fish.colossal),
	}
	local built = CreatureModel.Build(fish.speciesId, fish.weight, fish.mutation, true, options)
	if not built then
		return nil, 0
	end
	local height = built.model:GetExtentsSize().Y
	local maxHeight = heightCap(view)
	if height <= maxHeight or height <= 0 then
		return built, height
	end
	-- Too tall for the tier: rebuild at the length that brings the height under the cap
	-- (one extra build, only for tall fish, only when they are placed or the tier changes).
	options.maxLength = built.length * maxHeight / height
	built.model:Destroy()
	local rebuilt = CreatureModel.Build(fish.speciesId, fish.weight, fish.mutation, true, options)
	if not rebuilt then
		return nil, 0
	end
	return rebuilt, rebuilt.model:GetExtentsSize().Y
end

-- A target in the fish's roam box: Swim.EdgeChance of them on the ring near the walls, the
-- rest anywhere; depth from the species' habit band. Of Swim.Candidates draws, the one that
-- travels far enough and keeps most room from the other fish's targets wins.
local function pickTarget(view: PondView, visual: FishVisual): Vector3
	local center, half = visual.boxCenter, visual.boxHalf
	local band = Swim.DepthBands[visual.habit]
	local start = visual.p3
	local minTravel = Swim.MinTravel * (half.X + half.Z)
	local roomCap = half.X + half.Z
	local best, bestScore = start, -math.huge
	for _ = 1, Swim.Candidates do
		local x, z
		if rng:NextNumber() < Swim.EdgeChance then
			local angle = rng:NextNumber(0, math.pi * 2)
			local ring = rng:NextNumber(Swim.EdgeRing[1], Swim.EdgeRing[2])
			local c, s = math.cos(angle), math.sin(angle)
			local m = math.max(math.abs(c), math.abs(s))
			x, z = c / m * ring, s / m * ring
		else
			x, z = rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)
		end
		local level = rng:NextNumber(band[1], band[2])
		local candidate =
			Vector3.new(center.X + x * half.X, center.Y - half.Y + level * 2 * half.Y, center.Z + z * half.Z)
		local dx, dz = candidate.X - start.X, candidate.Z - start.Z
		local travel = math.sqrt(dx * dx + dz * dz)
		local room = roomCap
		for _, other in view.fish do
			if other ~= visual then
				local gap = (other.p3 - candidate).Magnitude - (other.length + visual.length) * 0.5
				if gap < room then
					room = gap
				end
			end
		end
		-- Far enough beats everything; then the most room; a short hop only if nothing else.
		local score = if travel >= minTravel then roomCap * 4 + room else travel + room
		if score > bestScore then
			best, bestScore = candidate, score
		end
	end
	return best
end

-- Starts the next Bezier segment. The first handle continues the current heading (so fish
-- never snap-turn), shortened so it stays inside the roam box; with the other control
-- points inside too, the whole curve stays in the box.
local function nextSegment(view: PondView, visual: FishVisual)
	local center, half = visual.boxCenter, visual.boxHalf
	local start = visual.p3
	local carry = visual.p3 - visual.p2
	local idle = not visual.idle and rng:NextNumber() < Swim.IdleChance
	local target: Vector3
	if idle then
		-- A short hover and turn.
		local angle = rng:NextNumber(0, math.pi * 2)
		local drift = rng:NextNumber(Swim.IdleDrift[1], Swim.IdleDrift[2])
		target = clampToBox(
			start + Vector3.new(math.cos(angle) * drift, rng:NextNumber(-0.2, 0.2) * drift, math.sin(angle) * drift),
			center,
			half
		)
	else
		target = pickTarget(view, visual)
	end
	local toTarget = target - start
	local distance = toTarget.Magnitude
	local handleScale = if visual.quirk == "Manta" then Swim.MantaHandleScale else Swim.HandleScale
	local handle = math.max(distance * handleScale, if idle then 0.2 else 1)
	local outDir = if carry.Magnitude > 0.05 then carry.Unit elseif distance > 0.05 then toTarget.Unit else visual.facing
	local reach = distanceToBoxEdge(start, outDir, center, half) * 0.95

	visual.p0 = start
	-- (clamped as well: right after a pond shrinks the fish may start outside its new box)
	visual.p1 = clampToBox(start + outDir * math.min(handle, reach), center, half)
	visual.p2 = if idle
		then target
		else clampToBox(
			target
				+ Vector3.new(
					rng:NextNumber(-1, 1) * handle,
					rng:NextNumber(-1, 1) * handle * 0.2,
					rng:NextNumber(-1, 1) * handle
				),
			center,
			half
		)
	visual.p3 = target
	visual.t = 0
	visual.idle = idle

	if idle then
		visual.duration = rng:NextNumber(Swim.IdleSeconds[1], Swim.IdleSeconds[2])
	else
		-- Approximate arc length with the control polygon.
		local length = (visual.p1 - visual.p0).Magnitude
			+ (visual.p2 - visual.p1).Magnitude
			+ (visual.p3 - visual.p2).Magnitude
		local speed = visual.speed * (1 + rng:NextNumber(-Swim.SegmentJitter, Swim.SegmentJitter))
		visual.duration = math.max(length / speed, MIN_SEGMENT_SECONDS)
	end
end

-- Fits a fish to the view's (new) tier: new roam box, and a fresh segment from where it is.
local function refitFish(view: PondView, visual: FishVisual)
	local position = pathPosition(visual)
	visual.boxCenter, visual.boxHalf = roamBox(view, visual.length, visual.bodyHalfY)
	visual.p3 = position
	visual.p2 = position - visual.facing * 0.1
	visual.idle = false
	nextSegment(view, visual)
end

-- True when the fish's drawn size depends on the tier: it is capped now, or the view's
-- new caps would cap it.
local function needsRebuild(view: PondView, visual: FishVisual, colossal: boolean): boolean
	return visual.capped
		or visual.length > lengthCap(view, colossal) + 0.01
		or visual.bodyHalfY * 2 > heightCap(view) + 0.01
end

local function createFish(view: PondView, fish: PondFish, startAt: Vector3?): FishVisual?
	local built, height = buildForTier(view, fish)
	if not built then
		return nil
	end
	local species, model, root, joints, scale = built.species, built.model, built.root, built.joints, built.scale
	local quirk: SpeciesQuirk = classifyQuirk(species.id)
	local habit: PondConfig.SwimHabit = PondConfig.SwimHabit(species.id)

	local length = built.length
	local bodyHalfY = height / 2
	local boxCenter, boxHalf = roamBox(view, length, bodyHalfY)

	local label = buildCard(species, root, scale, fish.colossal)
	label.Text = cardText(fish, species)

	-- Small fish dart, giants cruise; every fish a little different.
	local speed = math.clamp(Swim.SpeedScale / math.sqrt(math.max(length, 0.5)), Swim.SpeedMin, Swim.SpeedMax)
		* (1 + rng:NextNumber(-Swim.FishJitter, Swim.FishJitter))
	local tempo = math.clamp(TEMPO_SCALE / math.sqrt(math.max(length, 0.5)), TEMPO_MIN, TEMPO_MAX)
	if quirk == "Manta" then
		speed *= MANTA_SPEED
		tempo *= MANTA_TEMPO
	elseif quirk == "Angler" then
		speed *= ANGLER_SPEED
	end

	local band = Swim.DepthBands[habit]
	local start = startAt
		or Vector3.new(
			boxCenter.X + rng:NextNumber(-1, 1) * boxHalf.X,
			boxCenter.Y - boxHalf.Y + rng:NextNumber(band[1], band[2]) * 2 * boxHalf.Y,
			boxCenter.Z + rng:NextNumber(-1, 1) * boxHalf.Z
		)

	-- Stacked mutations: any Void-Touched or Storm-Charged in the list earns the glow.
	local list = Mutations.ListOf(fish)
	local void = Mutations.Has(list, "VoidTouched")
	local storm = Mutations.Has(list, "StormCharged")
	local highlightColor: Color3? = nil
	if Rarities.IsAtLeast(species.rarity, "Mythic") or void or storm then
		highlightColor = if void
			then VOID_HIGHLIGHT_COLOR
			elseif storm then STORM_HIGHLIGHT_COLOR
			else Rarities.Get(species.rarity).color
	end

	local heading = rng:NextNumber(0, math.pi * 2)
	local stagger = ((fish.slot * 1.13) % GOLD_TICK_INTERVAL) + 0.6
	local visual: FishVisual = {
		uid = fish.uid,
		slot = fish.slot,
		goldPerSec = fish.goldPerSec,
		nextGoldTickAt = os.clock() + stagger,
		signature = signatureOf(fish),
		model = model,
		root = root,
		joints = joints,
		effects = built.effects,
		card = label,
		highlightKey = nil,
		highlightColor = highlightColor,
		auraRank = 1, -- set by rankAuras once the pond's fish are known
		hideDistance = CreatureLod.HideDistance * math.max(1, length / CreatureLod.HideReferenceLength),
		hidden = false,
		-- Random starting offsets stagger reduced-rate updates across frames.
		jointAccum = rng:NextNumber(0, 1 / CreatureLod.JointRateMid),
		pathAccum = rng:NextNumber(0, 1 / CreatureLod.PathRateFar),
		swimIntensity = 1,
		quirk = quirk,
		habit = habit,
		baseScale = scale,
		appliedScale = scale,
		inflateMult = 1,
		inflateVel = 0,
		length = length,
		capped = built.trueLength > length + 0.01,
		bodyHalfY = bodyHalfY,
		p0 = start,
		p1 = start,
		p2 = start,
		p3 = start,
		t = 1,
		duration = 1,
		speed = speed,
		idle = true, -- so the first segment swims
		facing = Vector3.new(math.cos(heading), 0, math.sin(heading)),
		facingAt = os.clock(),
		phase = rng:NextNumber(0, math.pi * 2),
		tempo = tempo,
		boxCenter = boxCenter,
		boxHalf = boxHalf,
	}
	nextSegment(view, visual)
	root.CFrame = view.water.CFrame * CFrame.lookAt(start, start + visual.facing)
	-- Auras and the Highlight start off; the swim loop's LOD pass turns them on when
	-- the camera is close enough (Performance.Creature.AuraDistance / HighlightDistance).
	CreatureModel.SetEffects(visual.effects, false, Lod.ParticleScale())
	model.Parent = container

	return visual
end

-- Pond views ----------------------------------------------------------------------------

local function findPlot(plot: number): (Instance?, BasePart?)
	local map = Workspace:FindFirstChild("Map")
	local ponds = map and map:FindFirstChild("Ponds")
	local model = ponds and ponds:FindFirstChild("Pond" .. plot)
	local water = model and model:FindFirstChild("Water")
	if model and water and water:IsA("BasePart") then
		return model, water
	end
	return nil, nil
end

local function ensureSignPadding(label: TextLabel)
	label.TextScaled = true
	label.TextWrapped = true
	local existing = label:FindFirstChildOfClass("UIPadding")
	local padding: UIPadding
	if existing then
		padding = existing
	else
		padding = Instance.new("UIPadding")
		padding.Name = "SignPadding"
		padding.Parent = label
	end
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.PaddingTop = UDim.new(0.1, 0)
	padding.PaddingBottom = UDim.new(0.1, 0)
end

local function styleAllExistingPondSigns()
	local map = Workspace:FindFirstChild("Map")
	local ponds = map and map:FindFirstChild("Ponds")
	if not ponds then
		return
	end
	for _, pondModel in ponds:GetChildren() do
		local label = pondModel:FindFirstChild("OwnerLabel", true)
		if label and label:IsA("TextLabel") then
			ensureSignPadding(label)
		end
	end
end

local function updateSign(view: PondView, pond: PondSnapshot)
	local label = view.model:FindFirstChild("OwnerLabel", true)
	if label and label:IsA("TextLabel") then
		ensureSignPadding(label)
		if pond.ownerUserId == 0 then
			label.Text = "Unclaimed Pond"
		else
			label.Text = `{pond.ownerName}'s Pond\n{Format.Rate(pond.total)}`
		end
	end
end

-- Floating owner marker (avatar + name) high above each claimed pond, visible
-- from anywhere on the map. Your own pond is gold and labelled "MY POND".
local function updateMarker(view: PondView, pond: PondSnapshot)
	if pond.ownerUserId == 0 then
		if view.marker then
			view.marker:Destroy()
			view.marker = nil
			view.markerSub = nil
			view.markerOwner = 0
		end
		return
	end

	local localPlayer = Players.LocalPlayer
	local mine = pond.ownerUserId == localPlayer.UserId
	local accent = if mine then Color3.fromRGB(255, 204, 64) else Color3.fromRGB(72, 132, 214)

	if not view.marker or view.markerOwner ~= pond.ownerUserId then
		if view.marker then
			view.marker:Destroy()
		end
		local scale = if mine then 1.15 else 1
		local marker = Instance.new("BillboardGui")
		marker.Name = "PondMarker" .. pond.plot
		marker.Adornee = view.water
		marker.Size = UDim2.fromOffset(MARKER_SIZE.X * scale, MARKER_SIZE.Y * scale)
		marker.StudsOffsetWorldSpace = Vector3.new(0, MARKER_HEIGHT, 0)
		marker.AlwaysOnTop = true
		marker.MaxDistance = 5000
		marker.LightInfluence = 0
		marker.ResetOnSpawn = false

		local pill = Instance.new("Frame")
		pill.Name = "Pill"
		pill.Size = UDim2.fromScale(1, 0.72)
		pill.BackgroundColor3 = Color3.new(1, 1, 1)
		pill.BackgroundTransparency = 0.08
		pill.BorderSizePixel = 0
		pill.Parent = marker
		Kit.Gradient(pill, CARD_GRADIENT_TOP, CARD_GRADIENT_BOTTOM)
		local pillCorner = Instance.new("UICorner")
		pillCorner.CornerRadius = UDim.new(0.5, 0)
		pillCorner.Parent = pill
		local pillStroke = Instance.new("UIStroke")
		pillStroke.Color = accent
		pillStroke.Thickness = if mine then 3 else 2
		pillStroke.Parent = pill

		-- The owner's avatar headshot, loaded straight from the thumbnail service.
		local face = Instance.new("ImageLabel")
		face.Name = "Face"
		face.AnchorPoint = Vector2.new(0, 0.5)
		face.Position = UDim2.fromScale(0.03, 0.5)
		face.Size = UDim2.fromScale(0.84, 0.84)
		face.SizeConstraint = Enum.SizeConstraint.RelativeYY
		face.BackgroundColor3 = Color3.fromRGB(40, 60, 100)
		face.BorderSizePixel = 0
		face.Image = `rbxthumb://type=AvatarHeadShot&id={pond.ownerUserId}&w=150&h=150`
		face.Parent = pill
		local faceCorner = Instance.new("UICorner")
		faceCorner.CornerRadius = UDim.new(0.5, 0)
		faceCorner.Parent = face

		local name = Instance.new("TextLabel")
		name.Name = "OwnerName"
		name.Position = UDim2.fromScale(0.33, 0.1)
		name.Size = UDim2.fromScale(0.62, 0.45)
		name.BackgroundTransparency = 1
		name.Font = Enum.Font.GothamBlack
		name.Text = pond.ownerName
		name.TextScaled = true
		name.TextColor3 = Theme.Text
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Parent = pill
		Kit.TextStroke(name, CARD_TEXT_STROKE, 1.8)

		local sub = Instance.new("TextLabel")
		sub.Name = "Sub"
		sub.Position = UDim2.fromScale(0.33, 0.55)
		sub.Size = UDim2.fromScale(0.62, 0.33)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.GothamBold
		sub.TextScaled = true
		sub.TextColor3 = accent
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Parent = pill
		Kit.TextStroke(sub, CARD_TEXT_STROKE, 1.5)

		local arrow = Instance.new("TextLabel")
		arrow.Name = "Arrow"
		arrow.Position = UDim2.fromScale(0, 0.72)
		arrow.Size = UDim2.fromScale(1, 0.28)
		arrow.BackgroundTransparency = 1
		arrow.Font = Enum.Font.GothamBlack
		arrow.Text = "v"
		arrow.TextScaled = true
		arrow.TextColor3 = accent
		arrow.TextStrokeColor3 = CARD_TEXT_STROKE
		arrow.TextStrokeTransparency = 0.25
		arrow.Parent = marker

		marker.Parent = localPlayer:WaitForChild("PlayerGui")
		view.marker = marker
		view.markerOwner = pond.ownerUserId
		view.markerSub = sub
	end

	local sub = view.markerSub
	if sub then
		-- Angler's Club members get a CLUB mark (Phase 3.3, status only).
		local owner = Players:GetPlayerByUserId(pond.ownerUserId)
		local club = if owner and owner:GetAttribute("AnglersClub") == true then "CLUB · " else ""
		sub.Text = if mine then `{club}MY POND · {Format.Rate(pond.total)}` else `{club}{Format.Rate(pond.total)}`
	end
end

-- Gold Aura ------------------------------------------------------------------------------

local function auraSparkleRate(): number
	local cfg = Monetization.GoldAura
	return if Lod.LowVfx() then cfg.SparkleRateLowVfx else cfg.SparkleRate
end

local function auraPart(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local cfg = Monetization.GoldAura
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Material = Enum.Material.Neon
	part.Color = cfg.Color
	part.Transparency = cfg.RimTransparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function setGoldAura(view: PondView, enabled: boolean)
	if not enabled then
		if view.aura then
			view.aura:Destroy()
			view.aura = nil
			view.auraSparkles = nil
		end
		return
	end
	if view.aura then
		return
	end
	local cfg = Monetization.GoldAura
	local water = view.water
	local size = Vector3.new(view.footprint, 0, view.footprint) -- the shown tier, not the dug hole
	local top = water.CFrame * CFrame.new(0, view.surfaceY + cfg.RimHeight / 2, 0)
	local model = Instance.new("Model")
	model.Name = "GoldAura" .. view.plot
	local t, h = cfg.RimThickness, cfg.RimHeight
	local rims = {
		auraPart("RimN", Vector3.new(size.X + t * 2, h, t), top * CFrame.new(0, 0, -size.Z / 2 - t / 2), model),
		auraPart("RimS", Vector3.new(size.X + t * 2, h, t), top * CFrame.new(0, 0, size.Z / 2 + t / 2), model),
		auraPart("RimW", Vector3.new(t, h, size.Z), top * CFrame.new(-size.X / 2 - t / 2, 0, 0), model),
		auraPart("RimE", Vector3.new(t, h, size.Z), top * CFrame.new(size.X / 2 + t / 2, 0, 0), model),
	}
	local pulse = TweenInfo.new(cfg.PulseSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	for _, rim in rims do
		TweenService:Create(rim, pulse, { Transparency = cfg.PulseTransparency }):Play()
	end

	-- Sparkles rising off the water surface.
	local emitterPart = auraPart("Sparkles", Vector3.new(size.X, 0.1, size.Z), top, model)
	emitterPart.Transparency = 1
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Color = ColorSequence.new(cfg.Color)
	sparkles.LightEmission = 1
	sparkles.Lifetime = cfg.SparkleLifetime
	sparkles.Speed = cfg.SparkleSpeed
	sparkles.EmissionDirection = Enum.NormalId.Top
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Rate = auraSparkleRate()
	sparkles.Parent = emitterPart

	model.Parent = container
	view.aura = model
	view.auraSparkles = sparkles
end

local function setFishHidden(visual: FishVisual, hidden: boolean)
	if visual.hidden == hidden then
		return
	end
	visual.hidden = hidden
	if hidden then
		releaseHighlight(visual)
		visual.model.Parent = nil
	else
		visual.model.Parent = container
	end
end

-- Pond growth ----------------------------------------------------------------------------

local BANK_MIN_THICKNESS = 0.2 -- studs: the banks never vanish (their faces are the pond walls)

local function childPart(model: Instance, name: string): BasePart?
	local child = model:FindFirstChild(name)
	return if child and child:IsA("BasePart") then child else nil
end

-- The map's visible pond parts and their fixed measurements (GreyboxVersion 6).
local function findBasin(model: Instance, water: BasePart): Basin?
	local body, top, floor = childPart(model, "WaterBody"), childPart(model, "WaterTop"), childPart(model, "Floor")
	local north, south = childPart(model, "BankN"), childPart(model, "BankS")
	local east, west = childPart(model, "BankE"), childPart(model, "BankW")
	if not (body and top and floor and north and south and east and west) then
		return nil
	end
	local topLocal = water.CFrame:PointToObjectSpace(top.Position)
	local northLocal = water.CFrame:PointToObjectSpace(north.Position)
	return {
		body = body,
		top = top,
		floor = floor,
		banks = { north, south, east, west },
		topY = topLocal.Y,
		topThickness = top.Size.Y,
		floorThickness = floor.Size.Y,
		floorLip = math.max((floor.Size.X - body.Size.X) / 2, 0),
		bankOuter = math.abs(northLocal.Z) + north.Size.Z / 2,
		bankHeight = north.Size.Y,
		bankY = northLocal.Y,
	}
end

-- LOD bounding sphere of the shown tier.
local function updateBounds(view: PondView)
	local water = view.water
	view.center = water.CFrame:PointToWorldSpace(Vector3.new(0, view.surfaceY - view.depth / 2, 0))
	view.radius = 0.5 * math.sqrt(2 * view.footprint * view.footprint + view.depth * view.depth)
		+ CreatureLod.ViewMargin
end

local function setBasinPart(view: PondView, part: BasePart, size: Vector3, offset: Vector3, tweenInfo: TweenInfo?)
	local goal = view.water.CFrame * CFrame.new(offset)
	if tweenInfo then
		local tween = TweenService:Create(part, tweenInfo, { Size = size, CFrame = goal })
		table.insert(view.growthTweens, tween)
		tween:Play()
	else
		part.Size = size
		part.CFrame = goal
	end
end

-- Lays the map's pond parts out at the view's tier (locally; the server's parts stay at
-- the base tier): water body and surface sheet `footprint` square, the bed `depth` down,
-- and the banks filling the rest of the hole up to the rim.
local function layoutBasin(view: PondView, tweenInfo: TweenInfo?)
	for _, tween in view.growthTweens do
		tween:Cancel()
	end
	table.clear(view.growthTweens)
	local basin = view.basin
	if not basin then
		return
	end
	local footprint, depth, surface = view.footprint, view.depth, view.surfaceY
	setBasinPart(
		view,
		basin.body,
		Vector3.new(footprint, depth, footprint),
		Vector3.new(0, surface - depth / 2, 0),
		tweenInfo
	)
	setBasinPart(
		view,
		basin.top,
		Vector3.new(footprint, basin.topThickness, footprint),
		Vector3.new(0, basin.topY, 0),
		tweenInfo
	)
	local floorSize = footprint + basin.floorLip * 2
	setBasinPart(
		view,
		basin.floor,
		Vector3.new(floorSize, basin.floorThickness, floorSize),
		Vector3.new(0, surface - depth - basin.floorThickness / 2, 0),
		tweenInfo
	)
	local inner = footprint / 2
	local outer = basin.bankOuter
	local thickness = math.max(outer - inner, BANK_MIN_THICKNESS)
	local middle = inner + thickness / 2
	local height, y = basin.bankHeight, basin.bankY
	local banks = basin.banks
	setBasinPart(view, banks[1], Vector3.new(outer * 2, height, thickness), Vector3.new(0, y, -middle), tweenInfo)
	setBasinPart(view, banks[2], Vector3.new(outer * 2, height, thickness), Vector3.new(0, y, middle), tweenInfo)
	setBasinPart(view, banks[3], Vector3.new(thickness, height, inner * 2), Vector3.new(middle, y, 0), tweenInfo)
	setBasinPart(view, banks[4], Vector3.new(thickness, height, inner * 2), Vector3.new(-middle, y, 0), tweenInfo)
end

-- A splash in the middle and ripples round the new edge, near the camera only; the sound
-- plays under Low VFX too, the particles don't.
local function growthEffects(view: PondView)
	local water = view.water
	local surface = water.CFrame:PointToWorldSpace(Vector3.new(0, view.surfaceY, 0))
	local camera = Workspace.CurrentCamera
	if not camera or (surface - camera.CFrame.Position).Magnitude > Growth.EffectDistance then
		return
	end
	AudioController.PlayAt(Growth.SplashSound, surface)
	if Lod.LowVfx() then
		return
	end
	Effects.Splash(surface, Growth.SplashScale)
	local edge = view.footprint / 2 * 0.9
	for index = 1, Growth.RippleCount do
		local angle = index / Growth.RippleCount * math.pi * 2
		local c, s = math.cos(angle), math.sin(angle)
		local m = math.max(math.abs(c), math.abs(s))
		Effects.Ripple(
			water.CFrame:PointToWorldSpace(Vector3.new(c / m * edge, view.surfaceY, s / m * edge)),
			rng:NextNumber(0.9, 1.4)
		)
	end
end

-- Pond trim ------------------------------------------------------------------------------

-- The bank top in water space (the trim sits on it); nil without the v6 basin parts.
local function bankTopY(view: PondView): number?
	local basin = view.basin
	return if basin then basin.bankY + basin.bankHeight / 2 else nil
end

local function destroyTrim(view: PondView)
	if view.trim then
		view.trim:Destroy()
	end
	view.trim = nil
	view.trimStyle = nil
	table.clear(view.trimParts)
end

-- Places every trim piece for the shown tier (tweened with the basin when `tweenInfo` is given).
local function layoutTrim(view: PondView, tweenInfo: TweenInfo?)
	local top = bankTopY(view)
	if not view.trim or not top then
		return
	end
	for _, piece in GearStyles.TrimLayout(view.footprint, view.trimLowVfx) do
		local part = view.trimParts[piece.name]
		if part then
			local goal = view.water.CFrame * CFrame.new(piece.offset + Vector3.new(0, top, 0))
			if tweenInfo then
				local tween = TweenService:Create(part, tweenInfo, { Size = piece.size, CFrame = goal })
				table.insert(view.growthTweens, tween)
				tween:Play()
			else
				part.Size = piece.size
				part.CFrame = goal
			end
		end
	end
end

local function buildTrim(view: PondView, def: GearStyles.StyleDef, lowVfx: boolean)
	destroyTrim(view)
	local look = GearStyles.TrimLook(def.id)
	local main = def.colors[1]
	local accent = def.colors[2] or main
	local model = Instance.new("Model")
	model.Name = "PondTrim" .. view.plot
	for _, piece in GearStyles.TrimLayout(view.footprint, lowVfx) do
		local part = Instance.new("Part")
		part.Name = piece.name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if piece.role == "Band" then
			part.Color = main
			part.Material = look.material
		elseif piece.role == "Inlay" then
			part.Color = accent
			part.Material = if look.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		else -- caps and studs: the accent colour in the style's material, so they read from afar
			part.Color = accent
			part.Material = look.material
		end
		part.Parent = model
		view.trimParts[piece.name] = part
	end
	view.trim = model
	view.trimStyle = def.id
	view.trimLowVfx = lowVfx
	layoutTrim(view, nil)
	model.Parent = if view.inWorld then container else nil
end

-- Draws (or removes) the trim the pond's owner wears. Cheap when nothing changed: called on every
-- PondSync, attribute change, Low VFX change and streaming change.
local function refreshTrim(view: PondView)
	local owner = if view.ownerUserId ~= 0 then Players:GetPlayerByUserId(view.ownerUserId) else nil
	if owner ~= view.trimOwner then
		local previous = view.trimConnection
		if previous then
			previous:Disconnect()
		end
		view.trimConnection = nil
		view.trimOwner = owner
		if owner then
			view.trimConnection = owner:GetAttributeChangedSignal(GearStyles.Attributes.PondTrim):Connect(function()
				refreshTrim(view)
			end)
		end
	end
	local def = if owner then GearStyles.FromAttribute(owner, "PondTrim") else nil
	if not def or not view.basin or view.footprint <= 0 then
		destroyTrim(view)
		return
	end
	local lowVfx = Lod.LowVfx()
	if def.id ~= view.trimStyle or lowVfx ~= view.trimLowVfx or not view.trim then
		buildTrim(view, def, lowVfx)
		return
	end
	local trim = view.trim
	if trim then
		local wanted: Instance? = if Lod.InWorld(view.water) then container else nil
		if trim.Parent ~= wanted then
			trim.Parent = wanted
		end
	end
end

-- Shows the tier for `maxSlots` (PondConfig.GrowthTier). True when the tier changed after
-- the first layout, so the caller refits the fish. Growth tweens over Growth.TweenSeconds
-- (snaps under Reduced Motion) with a splash; a shrink (Tide Reset) just tweens.
local function applyTier(view: PondView, maxSlots: number): boolean
	local slots = math.clamp(maxSlots, PondConfig.FreeSlots, PondConfig.MaxSlots)
	if slots == view.slots then
		return false
	end
	local first = view.slots == 0
	local grew = not first and slots > view.slots
	view.slots = slots
	if view.basin then
		view.footprint, view.depth = PondConfig.GrowthTier(slots)
	else
		-- A v5 map: the whole Water part is the pond, at every tier.
		local size = view.water.Size
		view.footprint, view.depth = math.min(size.X, size.Z), size.Y
	end
	updateBounds(view)
	local animate = not first and not Kit.ReducedMotion()
	local tweenInfo = if animate
		then TweenInfo.new(Growth.TweenSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		else nil
	layoutBasin(view, tweenInfo)
	layoutTrim(view, tweenInfo) -- after layoutBasin, which cancels the previous tweens
	if grew and view.basin and view.inWorld then
		growthEffects(view)
	end
	return not first
end

-- Points a view at a (possibly new) Pond<n> model / Water part and tracks whether
-- that Water part is in the world. Keeps the fish: their paths are in water space.
local function bindWater(view: PondView, model: Instance, water: BasePart)
	local previous = view.ancestryConnection
	if previous then
		previous:Disconnect()
	end
	view.model = model
	view.water = water
	view.basin = findBasin(model, water)
	view.surfaceY = water.Size.Y / 2
	if view.slots > 0 then
		-- New parts (the map was rebuilt): lay them out at the tier already shown.
		local slots = view.slots
		view.slots = 0
		applyTier(view, slots)
	end
	view.inWorld = water:IsDescendantOf(Workspace)
	view.ancestryConnection = water.AncestryChanged:Connect(function()
		view.inWorld = water:IsDescendantOf(Workspace)
		if not view.inWorld then
			for _, visual in view.fish do
				setFishHidden(visual, true)
			end
		end
		refreshTrim(view) -- hides it with the water, shows it again when the water is back
	end)
	local marker = view.marker
	if marker then
		marker.Adornee = water
	end
end

local function applyPond(pond: PondSnapshot)
	local existingView = views[pond.plot]
	if existingView and not existingView.inWorld then
		-- The Water part left the world. If the map was rebuilt, re-bind to the new one.
		local model, water = findPlot(pond.plot)
		if model and water and water ~= existingView.water then
			bindWater(existingView, model, water)
		end
	end
	local view = existingView
	if not view then
		local model, water = findPlot(pond.plot)
		if not model or not water then
			-- The map may not exist (or have streamed in) yet; retry later.
			pending[pond.plot] = pond
			return
		end
		local created: PondView = {
			plot = pond.plot,
			ownerUserId = pond.ownerUserId,
			model = model,
			water = water,
			inWorld = true,
			ancestryConnection = nil,
			center = water.Position,
			radius = 0,
			fish = {},
			starfallUntil = 0,
			marker = nil,
			markerOwner = 0,
			markerSub = nil,
			aura = nil,
			auraSparkles = nil,
			basin = nil,
			slots = 0,
			footprint = 0,
			depth = 0,
			surfaceY = 0,
			growthTweens = {},
			trim = nil,
			trimParts = {},
			trimStyle = nil,
			trimLowVfx = false,
			trimOwner = nil,
			trimConnection = nil,
		}
		bindWater(created, model, water)
		views[pond.plot] = created
		view = created
	end
	assert(view, "pond view missing")
	view.ownerUserId = pond.ownerUserId
	pending[pond.plot] = nil
	local tierChanged = applyTier(view, pond.maxSlots)

	local seen: { [string]: boolean } = {}
	for _, fish in pond.fish do
		seen[fish.uid] = true
		local existing: FishVisual? = view.fish[fish.uid]
		local startAt: Vector3? = nil
		if existing and existing.signature ~= signatureOf(fish) then
			destroyFishVisual(existing)
			view.fish[fish.uid] = nil
			existing = nil
		elseif existing and tierChanged then
			if needsRebuild(view, existing, fish.colossal) then
				-- Its drawn size follows the tier: rebuild it where it is swimming.
				startAt = pathPosition(existing)
				destroyFishVisual(existing)
				view.fish[fish.uid] = nil
				existing = nil
			else
				refitFish(view, existing)
			end
		end
		if existing then
			existing.slot = fish.slot
			existing.goldPerSec = fish.goldPerSec
			local species = Creatures.Get(fish.speciesId)
			if existing.card and species then
				existing.card.Text = cardText(fish, species)
			end
		else
			local created = createFish(view, fish, startAt)
			if created then
				view.fish[fish.uid] = created
			end
		end
	end
	for uid, visual in view.fish do
		if not seen[uid] then
			destroyFishVisual(visual)
			view.fish[uid] = nil
		end
	end
	-- Aura budget (Performance.Creature.MaxAuraFishPerPond): rank by income, best first.
	local ranked: { FishVisual } = {}
	for _, visual in view.fish do
		table.insert(ranked, visual)
	end
	table.sort(ranked, function(a: FishVisual, b: FishVisual): boolean
		if a.goldPerSec ~= b.goldPerSec then
			return a.goldPerSec > b.goldPerSec
		end
		return a.uid < b.uid
	end)
	for rank, visual in ranked do
		visual.auraRank = rank
	end

	if pond.starfallRemaining > 0 then
		view.starfallUntil = math.max(view.starfallUntil, os.clock() + pond.starfallRemaining)
	end
	updateSign(view, pond)
	updateMarker(view, pond)
	if tierChanged then
		setGoldAura(view, false) -- rebuilt at the new size just below
	end
	setGoldAura(view, pond.ownerUserId ~= 0 and pond.goldAura)
	refreshTrim(view)
end

-- Animation -----------------------------------------------------------------------------

-- Path time always advances (cheap), so a frozen or off-screen fish resumes where
-- it would have been instead of where it stopped.
local function advancePath(view: PondView, visual: FishVisual, dt: number)
	visual.t += dt / visual.duration
	if visual.t >= 1 then
		nextSegment(view, visual)
	end
end

-- This frame's root CFrame (and the Puffer's inflation, only when `near`).
local function poseRoot(
	view: PondView,
	visual: FishVisual,
	dt: number,
	now: number,
	localPlayerPos: Vector3?,
	near: boolean
): CFrame
	local position, tangent = bezier(visual, easeT(visual.t))
	-- The body swings toward the path's heading (Swim.TurnRate) rather than snapping to it,
	-- and keeps its heading while hovering.
	local elapsed = math.min(now - visual.facingAt, 1)
	visual.facingAt = now
	if tangent.Magnitude > 0.05 then
		local blended = visual.facing:Lerp(tangent.Unit, 1 - math.exp(-Swim.TurnRate * elapsed))
		if blended.Magnitude > 1e-3 then
			visual.facing = blended.Unit
		end
	end
	local rootCFrame = view.water.CFrame * CFrame.lookAt(position, position + visual.facing)

	local quirk = visual.quirk
	local swimIntensity = if visual.idle then Swim.IdleIntensity else 1.0
	if quirk == "Crab" then
		-- Snappy sideways skitter sway near the pond floor.
		rootCFrame = rootCFrame * CFrame.Angles(0, math.sin(now * 9 + visual.phase) * 0.22, 0)
		swimIntensity *= 1.25
	elseif quirk == "Manta" then
		-- Wide, serene banking glide.
		rootCFrame = rootCFrame * CFrame.Angles(0, 0, math.sin(now * 1.1 + visual.phase) * 0.14)
		swimIntensity *= 0.75
	elseif quirk == "Puffer" and near then
		-- Bouncy spring inflation when the local player approaches within 14 studs.
		local nearby = if localPlayerPos
			then (rootCFrame.Position - localPlayerPos).Magnitude <= PUFFER_TRIGGER_DISTANCE
			else false
		local targetMult = if nearby then PUFFER_MAX_SCALE else 1.0
		local stiffness = if nearby then PUFFER_INFLATE_STIFFNESS else PUFFER_DEFLATE_STIFFNESS
		local damping = if nearby then PUFFER_INFLATE_DAMPING else PUFFER_DEFLATE_DAMPING
		local step = math.min(dt, 0.05)
		local accel = (targetMult - visual.inflateMult) * stiffness - visual.inflateVel * damping
		visual.inflateVel += accel * step
		visual.inflateMult = math.clamp(visual.inflateMult + visual.inflateVel * step, 0.92, 1.58)
		local desiredScale = visual.baseScale * visual.inflateMult
		if math.abs(desiredScale - visual.appliedScale) > 0.004 then
			visual.model:ScaleTo(desiredScale)
			visual.appliedScale = desiredScale
		end
		if visual.inflateMult > 1.12 then
			swimIntensity = 1.45
		end
	end

	visual.swimIntensity = swimIntensity
	return rootCFrame
end

-- Fin / tail / jaw / lure joints (Motor6D.Transform; must run in PreSimulation).
local function animateJoints(visual: FishVisual, now: number)
	local quirk = visual.quirk
	CreatureModel.AnimateSwim(visual.joints, now * visual.tempo + visual.phase, now, visual.phase, visual.swimIntensity)

	if quirk == "Manta" then
		local wingBeat = math.sin(now * 2.0 + visual.phase) * 0.45
		local leftFin = visual.joints.LeftFin
		local rightFin = visual.joints.RightFin
		if leftFin then
			leftFin.Transform = CFrame.Angles(0, 0, wingBeat)
		end
		if rightFin then
			rightFin.Transform = CFrame.Angles(0, 0, -wingBeat)
		end
	elseif quirk == "Angler" then
		local lure = visual.joints.Lure
		if lure then
			lure.Transform =
				CFrame.Angles(math.sin(now * 2.6 + visual.phase) * 0.26, 0, math.cos(now * 1.9 + visual.phase) * 0.22)
		end
		local jaw = visual.joints.Jaw
		if jaw then
			local cycle = (now + visual.phase) % 4.2
			local snapAngle = -0.08
			if cycle < 0.18 then
				snapAngle = -0.08 - (cycle / 0.18) * 0.44
			elseif cycle < 0.30 then
				local closeT = (cycle - 0.18) / 0.12
				snapAngle = -0.52 + closeT * 0.50
			end
			jaw.Transform = CFrame.Angles(snapAngle, 0, 0)
		end
	end
end

-- Per-frame LOD pass ---------------------------------------------------------------------

-- Distance LOD for one fish's aura particles / lights and its pooled Highlight.
local function updateFishEffects(
	view: PondView,
	visual: FishVisual,
	distance: number,
	distanceScale: number,
	particleScale: number
)
	local auraDistance = (if Lod.LowVfx() then CreatureLod.AuraDistanceLowVfx else CreatureLod.AuraDistance)
		* distanceScale
	local auraAllowed = visual.auraRank <= CreatureLod.MaxAuraFishPerPond
	CreatureModel.SetEffects(visual.effects, auraAllowed and distance <= auraDistance, particleScale)

	local color = visual.highlightColor
	if not color then
		return
	end
	local wantHighlight = distance <= CreatureLod.HighlightDistance * distanceScale
	if wantHighlight and not visual.highlightKey then
		local key = `pond_{view.plot}_{visual.uid}`
		if HighlightPool.Acquire(key, visual.model, color, color, 0.84, 0.12, "RarePond") then
			visual.highlightKey = key
		end
	elseif not wantHighlight and visual.highlightKey then
		releaseHighlight(visual)
	end
end

-- The whole pond swim loop (tagged RII.PondSwim). Tiers are per pond, from the
-- camera to the nearest edge of the pond's bounding sphere (Config/Performance):
--   Near   path + joints every frame (Puffer inflation only here)
--   Mid    path every frame, joints at JointRateMid
--   Far    path at PathRateFar, joints frozen
--   Frozen nothing written (path time still advances)
-- Off-screen ponds beyond Near are treated as Frozen. Fish beyond their own hide
-- distance are unparented; auras and Highlights switch off at their own distances.
local function updateSwim(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position
	local localRoot = Lod.LocalRoot()
	local localPlayerPos: Vector3? = if localRoot then localRoot.Position else nil
	local now = os.clock()

	local distanceScale = Lod.DistanceScale()
	local particleScale = Lod.ParticleScale()
	local nearDistance = CreatureLod.NearDistance * distanceScale
	local midDistance = CreatureLod.MidDistance * distanceScale
	local farDistance = CreatureLod.FarDistance * distanceScale
	local frozenDistance = CreatureLod.FrozenDistance * distanceScale
	local jointInterval = 1 / CreatureLod.JointRateMid
	local pathInterval = 1 / CreatureLod.PathRateFar
	local hysteresis = CreatureLod.HideHysteresis

	table.clear(moveParts)
	table.clear(moveCFrames)
	table.clear(jointQueue)

	for _, view in views do
		if not view.inWorld then
			for _, visual in view.fish do
				setFishHidden(visual, true)
			end
			continue
		end
		local distance = math.max((view.center - cameraPosition).Magnitude - view.radius, 0)
		local visible = distance <= nearDistance or Lod.InView(camera, view.center, view.radius)
		local near = distance <= nearDistance
		local mid = distance <= midDistance
		local far = distance <= farDistance
		local animate = visible and distance <= frozenDistance

		for _, visual in view.fish do
			advancePath(view, visual, dt)

			local hideAt = visual.hideDistance * distanceScale
			if visual.hidden then
				if distance < hideAt - hysteresis then
					setFishHidden(visual, false)
				end
			elseif distance > hideAt then
				setFishHidden(visual, true)
			end
			if visual.hidden then
				continue
			end
			updateFishEffects(view, visual, distance, distanceScale, particleScale)
			if not animate then
				continue
			end

			local writePath = far
			if not far then
				visual.pathAccum += dt
				if visual.pathAccum >= pathInterval then
					visual.pathAccum %= pathInterval
					writePath = true
				end
			end
			if writePath then
				table.insert(moveParts, visual.root)
				table.insert(moveCFrames, poseRoot(view, visual, dt, now, localPlayerPos, near))
			end

			if near then
				table.insert(jointQueue, visual)
			elseif mid then
				visual.jointAccum += dt
				if visual.jointAccum >= jointInterval then
					visual.jointAccum %= jointInterval
					table.insert(jointQueue, visual)
				end
			end
		end
	end

	if #moveParts > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	debug.profilebegin(Tags.CreatureJoints)
	for _, visual in jointQueue do
		animateJoints(visual, now)
	end
	debug.profileend()
end

-- Event VFX -----------------------------------------------------------------------------

local function spawnPondRipple(view: PondView, storm: boolean)
	local water = view.water
	local half = view.footprint * 0.5
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(rng:NextNumber()) * 0.85
	local localSurface = Vector3.new(math.cos(angle) * half * radius, view.surfaceY, math.sin(angle) * half * radius)
	local worldPos = (water.CFrame * CFrame.new(localSurface)).Position
	local scale = if storm then rng:NextNumber(0.75, 1.3) else rng:NextNumber(0.6, 1.0)
	local color = if storm then STORM_RIPPLE_COLOR else RAIN_RIPPLE_COLOR
	Effects.Ripple(worldPos, scale, color)
end

local function spawnStar(view: PondView)
	local water = view.water
	local half = view.footprint / 2
	local offset = Vector3.new(rng:NextNumber(-half, half), 0, rng:NextNumber(-half, half))
	local star = Instance.new("Part")
	star.Name = "Starfall"
	star.Size = Vector3.new(0.6, 0.6, 0.6)
	star.Material = Enum.Material.Neon
	star.Color = Color3.fromRGB(255, 236, 160)
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false
	star.CFrame = water.CFrame * CFrame.new(offset + Vector3.new(6, 40, 0)) * CFrame.Angles(0.6, 0.8, 0.3)
	star.Parent = container

	local tween = TweenService:Create(star, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = water.CFrame * CFrame.new(offset + Vector3.new(0, view.surfaceY, 0)),
		Transparency = 0.2,
	})
	tween:Play()
	tween.Completed:Once(function()
		star:Destroy()
	end)
end

local function flashAt(position: Vector3, color: Color3, size: number)
	local flash = Instance.new("Part")
	flash.Name = "Flash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.one * size
	flash.Material = Enum.Material.Neon
	flash.Color = color
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Position = position
	flash.Parent = container
	local tween = TweenService:Create(flash, TweenInfo.new(0.45), { Size = Vector3.one * size * 3, Transparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		flash:Destroy()
	end)
end

local function isNearCamera(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	return (position - camera.CFrame.Position).Magnitude <= EVENT_AUDIO_DISTANCE
end

local function onPondEvent(plot: number, kind: string, data: { [string]: any }?)
	local view = views[plot]
	if not view or not view.inWorld then
		return
	end
	if kind == "Starfall" then
		local duration = if data and type(data.duration) == "number" then data.duration else 30
		view.starfallUntil = os.clock() + duration
		local pos = view.water.Position + Vector3.new(0, view.water.Size.Y / 2 + 4, 0)
		FloatingText.Spawn(pos, "✨ STARFALL x2!", STARFALL_TEXT_COLOR, 1.35)
		if isNearCamera(pos) then
			AudioController.PlayAt("Blessing", pos)
		end
	elseif kind == "StaticSurge" then
		local pond = ClientState.Ponds[plot]
		local slot = if data then data.slot else nil
		local surgePos: Vector3? = nil
		if pond then
			for _, fish in pond.fish do
				local visual = view.fish[fish.uid]
				if fish.slot == slot and visual then
					local pos = visual.root.Position
					flashAt(pos, Color3.fromRGB(255, 244, 120), 3)
					FloatingText.Spawn(pos + Vector3.new(0, 3.2, 0), "⚡ STATIC SURGE!", SURGE_TEXT_COLOR, 1.2)
					surgePos = pos
				end
			end
		end
		if surgePos and isNearCamera(surgePos) then
			AudioController.PlayAt("Blessing", surgePos)
		end
	elseif kind == "Blessing" then
		local pos = view.water.Position + Vector3.new(0, view.water.Size.Y / 2 + 2, 0)
		flashAt(pos, Color3.fromRGB(120, 255, 170), 6)
		FloatingText.Spawn(pos + Vector3.new(0, 2.2, 0), "✨ BLESSED!", BLESSING_TEXT_COLOR, 1.3)
		if isNearCamera(pos) then
			AudioController.PlayAt("Blessing", pos)
		end
	end
end

-- Lifecycle -----------------------------------------------------------------------------

function PondVisualController.Init()
	container = Instance.new("Folder")
	container.Name = "PondVisuals"
	container.Parent = Workspace
end

function PondVisualController.Start()
	styleAllExistingPondSigns()
	ClientState.OnPond(applyPond)
	Lod.OnChanged(function()
		local rate = auraSparkleRate()
		for _, view in views do
			if view.auraSparkles then
				view.auraSparkles.Rate = rate
			end
			refreshTrim(view) -- Low VFX changes the trim's piece set
		end
	end)
	-- Pond trims follow their owners: an owner whose Player arrives after the PondSync gets their
	-- trim drawn, and a leaver's trim goes with them (before the server's next PondSync).
	Players.PlayerAdded:Connect(function(player: Player)
		for _, view in views do
			if view.ownerUserId == player.UserId then
				refreshTrim(view)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, view in views do
			if view.trimOwner == player then
				local connection = view.trimConnection
				if connection then
					connection:Disconnect()
				end
				view.trimConnection = nil
				view.trimOwner = nil
				destroyTrim(view)
			end
		end
	end)
	Net.Event("PondEvent").OnClientEvent:Connect(onPondEvent)

	Workspace.PersistentLoaded:Connect(function(player: Player)
		-- Persistent pond models have all arrived: bind any pond still waiting for them.
		if player == Players.LocalPlayer then
			styleAllExistingPondSigns()
			for _, pond in pending do
				applyPond(pond)
			end
		end
	end)

	-- PreSimulation is the step where Motor6D.Transform writes are picked up.
	RunService.PreSimulation:Connect(function(dt: number)
		debug.profilebegin(Tags.PondSwim)
		updateSwim(dt)
		debug.profileend()
	end)

	task.spawn(function()
		local retryTimer = 0
		local rippleTimer = 0
		local localPlayer = Players.LocalPlayer
		while true do
			local dt = task.wait(0.15)
			debug.profilebegin(Tags.PondAmbient)
			local now = os.clock()
			local rootPart = Lod.LocalRoot()
			local playerPos: Vector3? = if rootPart then rootPart.Position else nil

			for _, view in views do
				if view.starfallUntil > now and view.inWorld then
					spawnStar(view)
				end

				-- Periodic warm-gold income popups above creatures in the local player's own pond.
				if view.ownerUserId == localPlayer.UserId then
					local withinRange = if playerPos
						then (view.water.Position - playerPos).Magnitude <= GOLD_TICK_DISTANCE
						else false
					for _, visual in view.fish do
						if now >= visual.nextGoldTickAt then
							if withinRange and visual.goldPerSec > 0 and not visual.hidden then
								visual.nextGoldTickAt = now + GOLD_TICK_INTERVAL
								local tickGold = math.max(1, visual.goldPerSec * GOLD_TICK_INTERVAL)
								FloatingText.Spawn(
									visual.root.Position + Vector3.new(0, 2.2, 0),
									"+" .. Format.Number(tickGold) .. "g",
									GOLD_TICK_COLOR,
									0.9
								)
							else
								local stagger = ((visual.slot * 1.13) % GOLD_TICK_INTERVAL) + 0.5
								visual.nextGoldTickAt = now + stagger
							end
						end
					end
				end
			end

			-- Ambient rain/storm surface ripples on nearby ponds.
			local weather = Workspace:GetAttribute("Weather")
			if weather == "Rain" or weather == "Storm" then
				local storm = weather == "Storm"
				local interval = if storm then STORM_RIPPLE_INTERVAL else RAIN_RIPPLE_INTERVAL
				rippleTimer += dt
				if rippleTimer >= interval then
					rippleTimer = 0
					local camera = Workspace.CurrentCamera
					if camera then
						local cameraPosition = camera.CFrame.Position
						for _, view in views do
							if view.inWorld and (view.water.Position - cameraPosition).Magnitude <= RIPPLE_DISTANCE then
								local count = if storm then rng:NextInteger(1, 2) else 1
								for _ = 1, count do
									spawnPondRipple(view, storm)
								end
							end
						end
					end
				end
			else
				rippleTimer = 0
			end

			-- Retry ponds whose plot model wasn't available when the sync arrived.
			retryTimer += dt
			if retryTimer >= 2 then
				retryTimer = 0
				for _, pond in pending do
					applyPond(pond)
				end
				-- Re-bind ponds whose Water part left the world (e.g. the map was rebuilt).
				for plot, view in views do
					local pond = ClientState.Ponds[plot]
					if not view.inWorld and pond then
						applyPond(pond)
					end
				end
			end
			debug.profileend()
		end
	end)
end

return PondVisualController
