--[[
	Map builder: "The Basin" (layout v3), from reference/revised map.jpeg.

	A cliff-ringed basin of solid ground. North: The Falls feed a river that
	runs past the east side of the hub (the freshwater fishing area) and pours
	into the Abyss, a deep hole in the south that is the saltwater / deep-sea
	fishing spot. The Player Hub and market sit in the middle. Three sunken
	ponds line each side (P1-P3 east, P4-P6 west), each joined to the hub by a
	straight boardwalk and to its neighbours by a circulation loop.
	North-west, between Pond 4 and The Falls, the Ember Grotto (v5; replaces the
	v4 open-air Hot Springs): a volcanic-vent cave carved into the cliff ring.
	A basalt-column mouth (Fingal's Cave) opens on a single high chamber with a
	roof-collapse skylight, three teal vent pools (the Thermal fishing water,
	biome id unchanged) and one landmark straight ahead of the mouth: a black-
	smoker chimney rising from the main pool. Magma channels glow along the back
	wall, apart from the water. A boardwalk leaves the circulation loop for the
	mouth. The Tide 1 gate is drawn by the client (GrottoController puts a local
	"cooled lava" plug at SealSpot); the server refuses casts and travel anyway.

	HOW TO RUN (edit mode, never during a playtest):
	  * Studio MCP: pass this whole file to the `execute_luau` tool, or
	  * paste it into Studio's Command Bar.
	  Then run BuildEnvironment.luau if it exists (set-dressing lives in
	  Map.Decor, which this script wipes along with the rest of the map).

	This is build tooling, not game code. It lives outside src/ so Rojo never
	syncs it, and it creates no scripts. It is idempotent: re-running replaces
	a Map that this script created, and refuses to touch one it did not.

	HOW IT WORKS
	  The floor is generated on a grid of CELL-sized squares. `classify`
	  decides what each cell is (grass, sand, boardwalk, river, pond hole,
	  abyss...) from a few shapes, and each kind is merged into as few boxes
	  as possible. Because the ground is solid everywhere except the pond
	  holes (covered by an invisible lid) and the Abyss (ringed by a railing
	  and an invisible barrier), there is nowhere to fall by accident. The
	  river is a shallow channel you can wade through or cross on bridges.

	Contract with the game code (do not rename without updating the services):
	  Workspace.Map.FishingZones.<any part>   attribute Biome = "Freshwater" | "Saltwater" | "Thermal"
	  Workspace.Map.Ponds.Pond<1..6>          attributes Plot, OwnerUserId, OwnerName
	      .Water                              the MAXIMUM swim volume (invisible): the full
	                                          Gold-slot pond, top 1.5 studs under the ground
	      .WaterBody, .WaterTop, .Floor,      the visible pond, built at the 3-slot size; each
	      .BankN/.BankS/.BankE/.BankW         client resizes them to the owner's slot tier
	                                          (PondVisualController, Config/PondConfig Growth)
	      .Cover                              invisible walkable lid over the whole hole
	      ...OwnerLabel (TextLabel)           sign text, set by the client
	      ...ProximityPrompt                  attribute Action = "Bless"
	      .Spawn                              where the owner (and visitors) arrive
	  Workspace.Map.TravelPoints.<id>         fast-travel markers: Hub, Freshwater, Saltwater, Thermal
	  Workspace.Map.EmberGrotto               the cave (Model, Atomic):
	      .Interior                           invisible chamber volume ("am I inside the cave")
	      .SealSpot                           invisible mouth-sized box where the client
	                                          draws the Tide-gate lava plug
	      .Vents                              the pools (Water = fishable), chimney, crystals;
	                                          the client's travel postcard (PlacePreview)
	  Workspace.Map.Vendors.<Vendor>          ProximityPrompt attribute OpenPanel = HUD tab
	  Fishable water is CanCollide = false and queryable (the bobber raycast
	  relies on it); pond water, rails and barriers are CanQuery = false.

	Instance streaming (plan 3.5; works with Workspace.StreamingEnabled on or off):
	  Ponds.Pond<n>, FishingZones and TravelPoints are Persistent Models (always on
	  every client: ~80 parts the HUD, waypoint, audio and pond visuals read from
	  anywhere on the map); Vendors.<Vendor> are Atomic (prompt, sign and PrimaryPart
	  arrive together). EmberGrotto is Atomic too: the shell, its lights and emitters,
	  Interior and SealSpot arrive together, so the client never sees a cave without a
	  roof or a plug without its spot; it is a visited place, so it is not Persistent.
	  Its fishing zone and travel point stay in the Persistent FishingZones /
	  TravelPoints models. Everything else streams per part.

	The grotto's floor and apron sit 0.3 studs above the basin (the pond-rim height):
	a step nobody notices, and no coplanar faces where the rotated cave floor
	overlaps the axis-aligned grass tiles. Walls and the roof collide and are opaque
	(they stop the camera); everything small inside is non-colliding.]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local Workspace = game:GetService("Workspace")

-- v3 -> v4: the Hot Springs (Thermal zone, travel point, boardwalk)
-- v4 -> v5: the Ember Grotto replaces the Hot Springs (cave, rotated Thermal zone)
-- v5 -> v6: pond holes dug at their largest size (70 x 16 x 70 water, was 46 x 6.5 x 46);
--           the client grows the visible pond inside the hole with the owner's slots
local VERSION = 6

-- Layout (studs). North is -Z, east is +X. Ground level is y = 0. ---------------------
local CELL = 4 -- terrain grid size
local EXTENT = 240 -- the grid spans -EXTENT..EXTENT on X and Z
local BASIN_RADIUS = 236 -- radius of the walkable floor
local HUB_RADIUS = 40 -- sand plaza
local LOOP_RADIUS = 105 -- circulation boardwalk linking all six ponds
local PATH_WIDTH = 14
-- Distance from the hub to each pond's centre (158 until v6). 164 is as far out as the corner
-- ponds (P1, P3, P4, P6) go: their axis-aligned square points a corner at the hub, which must
-- stay off the circulation loop, while the far corners keep clear of the cliff ledges and the
-- Ember Grotto. Centres snap to the CELL grid (corners at 116, 116), so a square hole
-- rasterises to exactly its size.
local POND_RADIUS = 164
-- Compass angles (0 = east, 90 = south). Plot order matches the reference map:
-- P1 north-east, P2 east, P3 south-east, P4 north-west, P5 west, P6 south-west.
local POND_ANGLES = { 315, 0, 45, 225, 180, 135 }
-- v6 holes are dug at the full Gold-slot size (v5: half 26, rim 30, water 46 x 6.5). With a
-- grid-aligned centre, half 38 at power 8 rasterises to a square hole 72 studs across, and a
-- rim half of 41 to a 4-stud square rim with its outer corner cells cut (it keeps the corner
-- clear of the loop, the cliffs and the Ember Grotto). Clearances (arithmetic on the grid):
-- a corner pond's hole corner is ~1 stud off the loop's outer edge and its rim ~8 inside the
-- cliff ledges, ~12 off the Abyss ring walk (P3, P6) and ~5 off the grotto apron (P4); an
-- east / west pond's rim is 12 studs past the loop. dryrun.luau checks the lid, the open
-- water and that everything stays walkable.
local POND_HALF = 38 -- half-size of a pond hole (superellipse, before rasterising)
local POND_RIM = 41 -- half-size including its stone rim
local POND_POWER = 8 -- superellipse exponent: higher = squarer corners
-- The largest swim volume (Config/PondConfig Growth.FullFootprint / MaxDepth must match):
-- one stud inside the 72-stud hole so a stone lip shows even at the top tier, and 16 deep,
-- which leaves the floor just above SOIL_BOTTOM (the hole's walls are the soil's sides).
local WATER_SIZE = 70
local WATER_DEPTH = 16
local WATER_TOP_Y = -1.5 -- pond surface (v5 too): 1.5 studs under the ground and the lid
-- The 3-slot pond the server draws (Growth.BaseFootprint / BaseDepth; the v5 pond's size).
local BASE_WATER_SIZE = 46
local BASE_WATER_DEPTH = 6.5
local BANK_TOP_Y = -0.6 -- the shelf around a small pond, just under the lid (top y = 0)
local BANK_TUCK = 2 -- banks reach this far under the rim / soil past the hole's edge
local ABYSS = { x = 0, z = 115, radius = 50, ring = 14, waterY = -38, floorY = -72 }
local LAGOON = { x = -70, z = 5, radiusX = 22, radiusZ = 45 } -- west lake
-- River centre line from The Falls to the Abyss: { x, z, width }.
local RIVER = {
	{ 0, -236, 24 },
	{ 0, -190, 22 },
	{ 20, -140, 16 },
	{ 48, -90, 16 },
	{ 66, -40, 24 },
	{ 70, 8, 30 },
	{ 58, 50, 18 },
	{ 34, 78, 16 },
}
local RIVER_BED_Y = -2.5
local RIVER_SURFACE_Y = -1.2
local RAIL_HEIGHT = 3.2
local RAIL_PIECE = 14
local BARRIER_HEIGHT = 14 -- invisible wall above the deck (jump height is ~7.2)
local ABYSS_RAIL = ABYSS.radius + 3.5 -- outside the stair-stepped edge of the hole
local CLIFF = { segments = 44, thickness = 44, height = 78, variance = 16 }
-- The Ember Grotto (Thermal), laid out in its own frame: local -Z faces the hub (the
-- mouth side), +X is the Pond 4 side, y = 0 is the basin floor. The axis runs through
-- cliff segment 30 (245.45 deg), so segments 28 and 32 butt into the side walls
-- symmetrically (their corners land ~4 studs inside a wall) and 29-31, which cross the
-- chamber, are left out. Measured clearances: front-west corner ~26 studs from Pond 4's
-- rim, front-east corner ~14 studs from the Falls shelves, Thermal zone (+6) ~18 studs off
-- the Falls zone (+6). Centre r 270 rather than 258: the face then stands 22 studs proud
-- of the cliff instead of 34 and the chamber sits mostly behind the ring.
local GROTTO = {
	segment = 30, -- cliff segment the cave axis runs through
	radius = 270, -- hub to chamber centre
	halfX = 42, -- chamber half-width (local X)
	halfZ = 40, -- chamber half-depth (local Z)
	wall = 18, -- shell thickness: front, sides and back
	lining = 1.5, -- basalt facing on every inner wall and the mouth tunnel
	floorY = 0.3, -- top of the cave floor and apron (pond-rim height, see the header)
	roofY = 46, -- underside of the roof: headroom for the third-person camera
	topY = CLIFF.height - 1.5, -- top of the shell, under the lowest cliff top (no coplanar caps)
	apron = 8, -- rock shelf in front of the face, over the stepped grass edge
	mouth = { width = 28, height = 30 }, -- opening in the front wall (linings make it 25 x 28.5)
	skylight = { x = -4, z = 12, half = 9 }, -- roof-collapse hole over the main pool and chimney
	shaftTilt = 12, -- degrees: the light shaft leans toward the mouth so it lands on the pool
	plug = { z = -49, depth = 4 }, -- SealSpot, mid-tunnel (the front wall spans z -58..-40)
	columnRadius = 2.25, -- basalt columns; one size, reused
	faceColumns = { 46, 40, 34, 27, 19 }, -- heights stepping down either side of the mouth
	pools = { -- local x, z, water radius
		{ x = 0, z = 10, radius = 14 }, -- main pool: the chimney rises from its back half
		{ x = 25, z = -12, radius = 8 },
		{ x = -25, z = -2, radius = 8.5 },
	},
	curb = { height = 1.2, thickness = 1.6, sides = 10 }, -- raised basalt rim: water reads by shape
	waterDepth = 0.9, -- surface 0.3 under the curb top
	chimney = { x = 0, z = 16 }, -- the landmark, dead ahead of the mouth
	travel = { x = 0, z = -32 }, -- arrival: 8 studs inside the chamber, facing the chimney
	loopAngle = 250, -- where the boardwalk leaves the circulation loop
}

local COLOR = {
	Grass = Color3.fromRGB(104, 172, 88),
	Dirt = Color3.fromRGB(122, 88, 60),
	Stone = Color3.fromRGB(132, 136, 144),
	StoneDark = Color3.fromRGB(92, 96, 104),
	Cliff = Color3.fromRGB(118, 122, 130),
	CliffDark = Color3.fromRGB(96, 100, 110),
	Wood = Color3.fromRGB(156, 110, 66),
	WoodDark = Color3.fromRGB(108, 74, 46),
	Rope = Color3.fromRGB(214, 190, 140),
	Sand = Color3.fromRGB(222, 204, 156),
	RiverBed = Color3.fromRGB(150, 150, 132),
	Fresh = Color3.fromRGB(86, 190, 236),
	Pond = Color3.fromRGB(70, 170, 220),
	Deep = Color3.fromRGB(22, 70, 170),
	AbyssWall = Color3.fromRGB(46, 58, 96),
	Foam = Color3.fromRGB(236, 248, 255),
	Shrine = Color3.fromRGB(120, 230, 255),
	Bank = Color3.fromRGB(150, 152, 136), -- pale mossy stone: the undug shelf round a small pond
	Sign = Color3.fromRGB(28, 40, 72),
	-- Ember Grotto: dark blue-grey basalt, orange glow, teal water, sulfur yellow, pale
	-- carbonate. Warm = vents and magma, cool = water, crystals and the way out; no
	-- meaning rides on red vs green.
	Basalt = Color3.fromRGB(58, 62, 78),
	BasaltDark = Color3.fromRGB(40, 44, 58),
	Sulfide = Color3.fromRGB(36, 36, 44), -- black-smoker chimney
	SulfideLight = Color3.fromRGB(54, 52, 62),
	Magma = Color3.fromRGB(236, 84, 18), -- deep orange: lighter Neon oranges bloom to yellow (playtest 2026-12-17)
	MagmaLight = Color3.fromRGB(255, 140, 64),
	LavaCrust = Color3.fromRGB(150, 66, 38),
	VentWater = Color3.fromRGB(52, 176, 206), -- teal-blue: never reads as lava
	VentGlow = Color3.fromRGB(130, 240, 255),
	Carbonate = Color3.fromRGB(236, 232, 222),
	Sulfur = Color3.fromRGB(228, 206, 92),
	Crystal = Color3.fromRGB(86, 226, 206),
	CrystalDark = Color3.fromRGB(46, 148, 150),
	SkyShaft = Color3.fromRGB(214, 230, 255),
	CoolLight = Color3.fromRGB(184, 208, 255),
	SignText = Color3.fromRGB(255, 196, 140),
}

local existing = Workspace:FindFirstChild("Map")
if existing and existing:GetAttribute("GreyboxVersion") == nil then
	error("Workspace.Map already exists and was not made by BuildGreybox - rename or remove it first.")
end

local recording = ChangeHistoryService:TryBeginRecording("Build Reel It In map")
if existing then
	existing:Destroy()
end

local partCount = 0

local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(name, parent, streamingMode)
	local m = Instance.new("Model")
	m.Name = name
	if streamingMode then
		m.ModelStreamingMode = streamingMode
	end
	m.Parent = parent
	return m
end

local function part(parent, name, size, cframe, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	if props then
		for key, value in props do
			p[key] = value
		end
	end
	p.Parent = parent
	partCount += 1
	return p
end

-- Vertical disc: Roblox cylinders run along X, so rotate 90 degrees about Z.
local function disc(parent, name, radius, height, center, color, props)
	local p = part(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		props
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function label(parent, name, text, face, textColor)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = parent
	local text_ = Instance.new("TextLabel")
	text_.Name = name
	text_.Size = UDim2.fromScale(1, 1)
	text_.BackgroundTransparency = 1
	text_.Font = Enum.Font.GothamBlack
	text_.TextScaled = true
	text_.TextWrapped = true
	text_.TextColor3 = textColor or Color3.new(1, 1, 1)
	text_.Text = text
	text_.Parent = gui
	-- Derive UDim via UDim2 so headless Lune dryruns (which expose UDim2) stay compatible.
	local pad = UDim2.fromScale(0.08, 0.1)
	local padding = Instance.new("UIPadding")
	padding.Name = "SignPadding"
	padding.PaddingLeft = pad.X
	padding.PaddingRight = pad.X
	padding.PaddingTop = pad.Y
	padding.PaddingBottom = pad.Y
	padding.Parent = text_
	return text_
end

local function prompt(parent, objectText, actionText, distance)
	local p = Instance.new("ProximityPrompt")
	p.ObjectText = objectText
	p.ActionText = actionText
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.HoldDuration = 0
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

-- Unit direction for a compass angle in degrees.
local function radial(degrees)
	local a = math.rad(degrees)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

-- Shapes ---------------------------------------------------------------------------

local pondCenters = {}
for plot, degrees in POND_ANGLES do
	local at = radial(degrees) * POND_RADIUS
	pondCenters[plot] = Vector3.new(math.round(at.X / CELL) * CELL, 0, math.round(at.Z / CELL) * CELL)
end

-- Where a ray from a pond's centre toward the hub leaves the rim's superellipse (studs).
local function rimExit(center)
	local toHub = -center.Unit
	return POND_RIM / (math.abs(toHub.X) ^ POND_POWER + math.abs(toHub.Z) ^ POND_POWER) ^ (1 / POND_POWER)
end

-- Distance from (x, z) to segment a-b, and how far along it (0..1) the nearest point is.
local function segmentDistance(x, z, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local t = math.clamp(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0, 1)
	local px, pz = ax + dx * t, az + dz * t
	return math.sqrt((x - px) ^ 2 + (z - pz) ^ 2), t
end

local function inRiver(x, z)
	for index = 1, #RIVER - 1 do
		local a, b = RIVER[index], RIVER[index + 1]
		local distance, t = segmentDistance(x, z, a[1], a[2], b[1], b[2])
		if distance <= (a[3] + (b[3] - a[3]) * t) / 2 then
			return true
		end
	end
	return false
end

local function inLagoon(x, z)
	return ((x - LAGOON.x) / LAGOON.radiusX) ^ 2 + ((z - LAGOON.z) / LAGOON.radiusZ) ^ 2 <= 1
end

-- Which pond's rounded square (of the given half-size) contains (x, z), if any.
local function pondAt(x, z, half)
	for plot, center in pondCenters do
		local dx, dz = math.abs(x - center.X) / half, math.abs(z - center.Z) / half
		if dx ^ POND_POWER + dz ^ POND_POWER <= 1 then
			return plot
		end
	end
	return nil
end

-- The Ember Grotto's frame (see GROTTO): centred on its cliff segment, local -Z at the hub.
local grottoAngle = GROTTO.segment / CLIFF.segments * 360
local grottoFrame = CFrame.lookAt(radial(grottoAngle) * GROTTO.radius, Vector3.new(0, 0, 0))
local grottoOuterX = GROTTO.halfX + GROTTO.wall
local grottoOuterZ = GROTTO.halfZ + GROTTO.wall

-- Plan-view (x/z) overlap of two boxes, each a level CFrame plus local half-sizes on X
-- and Z (separating-axis test on the four edge directions).
local function planCorners(cframe, halfX, halfZ)
	local corners = {}
	for _, sign in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		table.insert(corners, cframe * Vector3.new(sign[1] * halfX, 0, sign[2] * halfZ))
	end
	return corners
end
local function planOverlap(cframeA, halfAX, halfAZ, cframeB, halfBX, halfBZ)
	local a, b = planCorners(cframeA, halfAX, halfAZ), planCorners(cframeB, halfBX, halfBZ)
	for _, cframe in { cframeA, cframeB } do
		for _, axis in
			{ cframe:VectorToWorldSpace(Vector3.new(1, 0, 0)), cframe:VectorToWorldSpace(Vector3.new(0, 0, 1)) }
		do
			local minA, maxA, minB, maxB = math.huge, -math.huge, math.huge, -math.huge
			for _, p in a do
				local d = p.X * axis.X + p.Z * axis.Z
				minA, maxA = math.min(minA, d), math.max(maxA, d)
			end
			for _, p in b do
				local d = p.X * axis.X + p.Z * axis.Z
				minB, maxB = math.min(minB, d), math.max(maxB, d)
			end
			if maxA <= minB or maxB <= minA then
				return false
			end
		end
	end
	return true
end

-- Cliff pieces that would stand in the chamber or the mouth are left out of the ring:
-- the grotto's own shell closes the gap. `halfX`, `halfZ` are the piece's plan half-sizes.
local grottoMouthCenterZ = -(grottoOuterZ + GROTTO.apron + GROTTO.halfZ) / 2
local function blocksGrotto(cframe, halfX, halfZ)
	return planOverlap(cframe, halfX, halfZ, grottoFrame, GROTTO.halfX + 1, GROTTO.halfZ + 1)
		or planOverlap(
			cframe,
			halfX,
			halfZ,
			grottoFrame * CFrame.new(0, 0, grottoMouthCenterZ),
			GROTTO.mouth.width / 2 + 4,
			(grottoOuterZ + GROTTO.apron - GROTTO.halfZ) / 2
		)
end

-- The grotto boardwalk: from the circulation loop to the front of the apron (it runs
-- 3 studs under the apron, so there is no sliver of grass between them).
local grottoPathFrom = radial(GROTTO.loopAngle) * LOOP_RADIUS
local grottoPathTo = grottoFrame * Vector3.new(0, 0, -(grottoOuterZ + GROTTO.apron - 3))

local function abyssDistance(x, z)
	return math.sqrt((x - ABYSS.x) ^ 2 + (z - ABYSS.z) ^ 2)
end

-- Boardwalks: one straight spoke from the hub to every pond, a spoke south to the
-- Abyss, the circulation loop, and the ring around the Abyss.
local function onPath(x, z)
	local half = PATH_WIDTH / 2
	local r = math.sqrt(x * x + z * z)
	if math.abs(r - LOOP_RADIUS) <= half then
		return true
	end
	local toAbyss = abyssDistance(x, z)
	if toAbyss >= ABYSS.radius and toAbyss < ABYSS.radius + ABYSS.ring then
		return true
	end
	for _, center in pondCenters do
		-- From the plaza to 2 studs over the rim (for a corner pond that is inside the loop).
		local direction = center.Unit
		local from, to = direction * (HUB_RADIUS - 4), direction * (center.Magnitude - rimExit(center) + 2)
		if segmentDistance(x, z, from.X, from.Z, to.X, to.Z) <= half then
			return true
		end
	end
	if segmentDistance(x, z, grottoPathFrom.X, grottoPathFrom.Z, grottoPathTo.X, grottoPathTo.Z) <= half then
		return true
	end
	return segmentDistance(x, z, 0, HUB_RADIUS - 4, 0, ABYSS.z - ABYSS.radius) <= half
end

-- What is at (x, z)?
--   "none" outside the basin   "void" the Abyss        "pond" a pond hole
--   "rim" stone pond surround  "bridge" boardwalk over water
--   "path" boardwalk on land   "water" river / lagoon  "sand" hub plaza   "grass"
-- The Ember Grotto lays its own floor 0.3 studs above whatever is under it.
local function classify(x, z)
	local r = math.sqrt(x * x + z * z)
	if r > BASIN_RADIUS + CELL then
		return "none"
	end
	if abyssDistance(x, z) < ABYSS.radius then
		return "void"
	end
	if pondAt(x, z, POND_HALF) then
		return "pond"
	end
	local wet = inRiver(x, z) or inLagoon(x, z)
	if onPath(x, z) then
		return if wet then "bridge" else "path"
	end
	if pondAt(x, z, POND_RIM) then
		return "rim"
	end
	if wet then
		return "water"
	end
	if r < HUB_RADIUS then
		return "sand"
	end
	return "grass"
end

-- Terrain --------------------------------------------------------------------------

local map = folder("Map", Workspace)
map:SetAttribute("GreyboxVersion", VERSION)

local terrain = folder("Terrain", map)
local COUNT = EXTENT * 2 / CELL
local grid = table.create(COUNT)
for j = 1, COUNT do
	local row = table.create(COUNT)
	local z = -EXTENT + (j - 0.5) * CELL
	for i = 1, COUNT do
		row[i] = classify(-EXTENT + (i - 0.5) * CELL, z)
	end
	grid[j] = row
end

-- Greedy-merges every cell whose kind is in `kinds` into rectangles and calls
-- emit(centerX, centerZ, sizeX, sizeZ) for each.
local function merge(kinds, emit)
	local used = {}
	for j = 1, COUNT do
		used[j] = {}
	end
	for j = 1, COUNT do
		for i = 1, COUNT do
			if kinds[grid[j][i]] and not used[j][i] then
				local width = 1
				while i + width <= COUNT and kinds[grid[j][i + width]] and not used[j][i + width] do
					width += 1
				end
				local depth = 1
				while j + depth <= COUNT do
					local full = true
					for k = i, i + width - 1 do
						if not kinds[grid[j + depth][k]] or used[j + depth][k] then
							full = false
							break
						end
					end
					if not full then
						break
					end
					depth += 1
				end
				for jj = j, j + depth - 1 do
					for ii = i, i + width - 1 do
						used[jj][ii] = true
					end
				end
				emit(
					-EXTENT + (i - 1 + width / 2) * CELL,
					-EXTENT + (j - 1 + depth / 2) * CELL,
					width * CELL,
					depth * CELL
				)
			end
		end
	end
end

-- A layer of boxes between two heights for the given cell kinds.
local function layer(name, kinds, bottomY, topY, color, props)
	merge(kinds, function(x, z, sizeX, sizeZ)
		part(
			terrain,
			name,
			Vector3.new(sizeX, topY - bottomY, sizeZ),
			CFrame.new(x, (topY + bottomY) / 2, z),
			color,
			props
		)
	end)
end

local SOIL_BOTTOM = -18
layer("Soil", { grass = true, sand = true, rim = true, path = true }, SOIL_BOTTOM, -1, COLOR.Dirt)
layer("Grass", { grass = true }, -1, 0, COLOR.Grass)
layer("Sand", { sand = true }, -1, 0, COLOR.Sand)
layer("PondRim", { rim = true }, -1, 0.3, COLOR.Stone)
layer("Boardwalk", { path = true, bridge = true }, -1, 0.15, COLOR.Wood)
layer("RiverBed", { water = true, bridge = true }, SOIL_BOTTOM, RIVER_BED_Y, COLOR.RiverBed)
layer("Water", { water = true, bridge = true }, RIVER_BED_Y, RIVER_SURFACE_Y, COLOR.Fresh, {
	Transparency = 0.25,
	CanCollide = false,
	CastShadow = false,
})

-- Railings ---------------------------------------------------------------------------
-- A visible post-and-rope rail plus an invisible barrier. The rail is decoration
-- only (no collision, ignored by raycasts); the barrier does all the blocking.

local railings = folder("Railings", map)
local RAIL_PROPS = { CastShadow = false, CanCollide = false, CanQuery = false, CanTouch = false }

local function railPost(position)
	part(
		railings,
		"RailPost",
		Vector3.new(0.9, RAIL_HEIGHT + 0.5, 0.9),
		CFrame.new(position.X, (RAIL_HEIGHT + 0.5) / 2, position.Z),
		COLOR.WoodDark,
		RAIL_PROPS
	)
end

local function railPiece(a, b)
	local length = (b - a).Magnitude
	local mid = (a + b) / 2
	local facing = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	railPost(a)
	part(
		railings,
		"Rail",
		Vector3.new(0.5, 0.5, length),
		facing * CFrame.new(0, RAIL_HEIGHT, 0),
		COLOR.Rope,
		RAIL_PROPS
	)
	part(
		railings,
		"RailLow",
		Vector3.new(0.4, 0.4, length),
		facing * CFrame.new(0, RAIL_HEIGHT * 0.5, 0),
		COLOR.Rope,
		RAIL_PROPS
	)
	part(
		railings,
		"Barrier",
		Vector3.new(0.8, BARRIER_HEIGHT, length + 0.8),
		facing * CFrame.new(0, BARRIER_HEIGHT / 2, 0),
		COLOR.Rope,
		{
			Transparency = 1,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
end

-- A closed ring of railing.
local function railRing(center, radius)
	local pieces = math.ceil(2 * math.pi * radius / RAIL_PIECE)
	for index = 0, pieces - 1 do
		local a = center + radial(index / pieces * 360) * radius
		local b = center + radial((index + 1) / pieces * 360) * radius
		railPiece(a, b)
	end
end

-- The Abyss (saltwater / deep-sea fishing) ---------------------------------------------

local abyss = model("Abyss", map)
local abyssCenter = Vector3.new(ABYSS.x, 0, ABYSS.z)
do
	-- Shaft walls below the soil layer.
	local segments = 32
	local wallRadius = ABYSS.radius + 7
	local wallHeight = SOIL_BOTTOM - ABYSS.floorY + 2
	local wallLength = 2 * math.pi * (wallRadius + 7) / segments + 0.5
	for index = 0, segments - 1 do
		local direction = radial(index / segments * 360)
		local position = abyssCenter + direction * wallRadius + Vector3.new(0, SOIL_BOTTOM - wallHeight / 2 + 1, 0)
		part(
			abyss,
			"ShaftWall",
			Vector3.new(wallLength, wallHeight, 14),
			CFrame.lookAt(position, position + direction),
			if index % 2 == 0 then COLOR.AbyssWall else COLOR.StoneDark
		)
	end
	disc(abyss, "Floor", ABYSS.radius + 8, 2, abyssCenter + Vector3.new(0, ABYSS.floorY, 0), COLOR.AbyssWall)
	-- Fishable water: non-colliding and queryable so bobbers land on it.
	disc(abyss, "Water", ABYSS.radius + 3, 4, abyssCenter + Vector3.new(0, ABYSS.waterY - 2, 0), COLOR.Deep, {
		Transparency = 0.2,
		CanCollide = false,
		CastShadow = false,
	})
	local glow = disc(
		abyss,
		"Glow",
		ABYSS.radius * 0.6,
		1,
		abyssCenter + Vector3.new(0, ABYSS.waterY - 12, 0),
		Color3.fromRGB(60, 120, 255),
		{
			Material = Enum.Material.Neon,
			Transparency = 0.4,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}
	)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(80, 140, 255)
	light.Range = 60
	light.Brightness = 2
	light.Parent = glow

	-- Waterfalls pouring over the rim: the river mouth plus two decorative falls.
	local mouth = RIVER[#RIVER]
	local mouthAngle = math.deg(math.atan2(mouth[2] - ABYSS.z, mouth[1] - ABYSS.x))
	for _, fall in { { mouthAngle, 14 }, { mouthAngle + 150, 9 }, { mouthAngle - 140, 9 } } do
		local direction = radial(fall[1])
		local height = RIVER_SURFACE_Y - ABYSS.waterY
		local position = abyssCenter + direction * (ABYSS.radius - 1.5) + Vector3.new(0, ABYSS.waterY + height / 2, 0)
		part(
			abyss,
			"Waterfall",
			Vector3.new(fall[2], height, 1.2),
			CFrame.lookAt(position, position + direction),
			COLOR.Fresh,
			{
				Material = Enum.Material.Neon,
				Transparency = 0.2,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}
		)
		part(
			abyss,
			"Foam",
			Vector3.new(fall[2] + 4, 1.5, 5),
			CFrame.lookAt(
				abyssCenter + direction * (ABYSS.radius - 4) + Vector3.new(0, ABYSS.waterY + 0.4, 0),
				abyssCenter + Vector3.new(0, ABYSS.waterY + 0.4, 0)
			),
			COLOR.Foam,
			{ CanCollide = false, CanQuery = false, CastShadow = false }
		)
	end

	-- The only real drop in the map: ring it completely.
	railRing(abyssCenter, ABYSS_RAIL)
end

-- The Ember Grotto (Thermal fishing) ------------------------------------------------------
-- A cave behind the cliff ring, built in grottoFrame (local -Z faces the hub). The shell
-- (floor, cliff-coloured walls, basalt linings, roof, grass cap) is a direct child of
-- Map.EmberGrotto; the set pieces a visitor looks at (pools, chimney, magma channels,
-- crystals) are direct children of EmberGrotto.Vents, which the travel postcard copies.
-- Budget (asserted by dryrun.luau): <= 400 parts, <= 8 lights, <= 6 particle emitters,
-- every light unshadowed, every emitter under the 100/s mobile cap.

local grotto = model("EmberGrotto", map, Enum.ModelStreamingMode.Atomic)
local vents = model("Vents", grotto)
local grottoPartsBefore = partCount
local grottoLights, grottoEmitters = 0, 0
do
	local G = GROTTO
	local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
	local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
	-- Small set dressing: no collision, invisible to raycasts and the camera, no shadow.
	local DECOR = { CanCollide = false, CanQuery = false, CastShadow = false }
	local NEON = { Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, CastShadow = false }
	local BASALT = { Material = Enum.Material.Basalt }
	local HIDDEN = { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }

	-- A box centred at local (x, y, z), optionally turned `yaw` degrees about local Y.
	local function box(parent, name, size, x, y, z, color, props, yaw)
		local cframe = grottoFrame * CFrame.new(x, y, z)
		if yaw then
			cframe *= CFrame.Angles(0, math.rad(yaw), 0)
		end
		return part(parent, name, size, cframe, color, props)
	end
	-- A box spanning local x0..x1, y0..y1, z0..z1.
	local function span(parent, name, x0, x1, y0, y1, z0, z1, color, props)
		return box(
			parent,
			name,
			Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			(x0 + x1) / 2,
			(y0 + y1) / 2,
			(z0 + z1) / 2,
			color,
			props
		)
	end
	-- A vertical cylinder standing on local y0.
	local function column(parent, name, radius, height, x, y0, z, color, props)
		return disc(parent, name, radius, height, grottoFrame * Vector3.new(x, y0 + height / 2, z), color, props)
	end
	local function light(parent, color, range, brightness)
		local pointLight = Instance.new("PointLight")
		pointLight.Color = color
		pointLight.Range = range
		pointLight.Brightness = brightness
		pointLight.Shadows = false -- shadows are off below quality 4 anyway; the roof does the dark
		pointLight.Parent = parent
		grottoLights += 1
		return pointLight
	end
	local function emitter(parent, name, props)
		local particles = Instance.new("ParticleEmitter")
		particles.Name = name
		for key, value in props do
			particles[key] = value
		end
		particles.Parent = parent
		grottoEmitters += 1
		return particles
	end

	local floorMidY = (SOIL_BOTTOM + G.floorY) / 2
	-- An Attachment at local (x, y, z) on the floor slab (which shares the grotto frame).
	local floor
	local function anchorAt(name, x, y, z)
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Position = Vector3.new(x, y - floorMidY, z)
		attachment.Parent = floor
		return attachment
	end

	local halfMouth = G.mouth.width / 2
	local mouthTop = G.floorY + G.mouth.height
	local tunnelX = halfMouth - G.lining -- the mouth tunnel's basalt sides
	local tunnelTop = mouthTop - G.lining
	local innerX, innerZ = G.halfX - G.lining, G.halfZ - G.lining

	-- Floor and apron. Solid down to the soil line, because past r ~240 nothing is under them.
	floor = span(
		grotto,
		"GrottoFloor",
		-grottoOuterX,
		grottoOuterX,
		SOIL_BOTTOM,
		G.floorY,
		-grottoOuterZ,
		grottoOuterZ,
		COLOR.Basalt,
		BASALT
	)
	grotto.PrimaryPart = floor
	span(
		grotto,
		"GrottoApron",
		-grottoOuterX,
		grottoOuterX,
		SOIL_BOTTOM,
		G.floorY,
		-grottoOuterZ - G.apron,
		-grottoOuterZ,
		COLOR.StoneDark,
		{ Material = Enum.Material.Slate }
	)

	-- Shell: cliff-coloured outside so it reads as part of the ring, full cliff height.
	local wallTop = G.topY
	span(grotto, "GrottoWall", halfMouth, grottoOuterX, SOIL_BOTTOM, wallTop, -grottoOuterZ, -G.halfZ, COLOR.Cliff)
	span(grotto, "GrottoWall", -grottoOuterX, -halfMouth, SOIL_BOTTOM, wallTop, -grottoOuterZ, -G.halfZ, COLOR.Cliff)
	span(grotto, "GrottoWall", -halfMouth, halfMouth, mouthTop, wallTop, -grottoOuterZ, -G.halfZ, COLOR.CliffDark)
	span(grotto, "GrottoWall", G.halfX, grottoOuterX, SOIL_BOTTOM, wallTop, -G.halfZ, grottoOuterZ, COLOR.CliffDark)
	span(grotto, "GrottoWall", -grottoOuterX, -G.halfX, SOIL_BOTTOM, wallTop, -G.halfZ, grottoOuterZ, COLOR.CliffDark)
	span(grotto, "GrottoWall", -G.halfX, G.halfX, SOIL_BOTTOM, wallTop, G.halfZ, grottoOuterZ, COLOR.Cliff)

	-- Basalt linings: the chamber's inner faces, then the mouth tunnel's sides and ceiling.
	local LINING = BASALT
	span(grotto, "GrottoLining", -G.halfX, G.halfX, G.floorY, G.roofY, innerZ, G.halfZ, COLOR.Basalt, LINING)
	span(grotto, "GrottoLining", innerX, G.halfX, G.floorY, G.roofY, -G.halfZ, innerZ, COLOR.BasaltDark, LINING)
	span(grotto, "GrottoLining", -G.halfX, -innerX, G.floorY, G.roofY, -G.halfZ, innerZ, COLOR.BasaltDark, LINING)
	span(grotto, "GrottoLining", halfMouth, innerX, G.floorY, G.roofY, -G.halfZ, -innerZ, COLOR.Basalt, LINING)
	span(grotto, "GrottoLining", -innerX, -halfMouth, G.floorY, G.roofY, -G.halfZ, -innerZ, COLOR.Basalt, LINING)
	span(grotto, "GrottoLining", -halfMouth, halfMouth, mouthTop, G.roofY, -G.halfZ, -innerZ, COLOR.Basalt, LINING)
	span(
		grotto,
		"GrottoLining",
		tunnelX,
		halfMouth,
		G.floorY,
		mouthTop,
		-grottoOuterZ,
		-G.halfZ,
		COLOR.BasaltDark,
		LINING
	)
	span(
		grotto,
		"GrottoLining",
		-halfMouth,
		-tunnelX,
		G.floorY,
		mouthTop,
		-grottoOuterZ,
		-G.halfZ,
		COLOR.BasaltDark,
		LINING
	)
	span(
		grotto,
		"GrottoLining",
		-tunnelX,
		tunnelX,
		tunnelTop,
		mouthTop,
		-grottoOuterZ,
		-G.halfZ,
		COLOR.BasaltDark,
		LINING
	)

	-- Roof with its one collapse hole, and a grass cap over the shell (the cliff-top colour).
	local sky = G.skylight
	local sx0, sx1, sz0, sz1 = sky.x - sky.half, sky.x + sky.half, sky.z - sky.half, sky.z + sky.half
	span(grotto, "GrottoRoof", -G.halfX, G.halfX, G.roofY, wallTop, -G.halfZ, sz0, COLOR.BasaltDark, BASALT)
	span(grotto, "GrottoRoof", -G.halfX, G.halfX, G.roofY, wallTop, sz1, G.halfZ, COLOR.BasaltDark, BASALT)
	span(grotto, "GrottoRoof", sx1, G.halfX, G.roofY, wallTop, sz0, sz1, COLOR.BasaltDark, BASALT)
	span(grotto, "GrottoRoof", -G.halfX, sx0, G.roofY, wallTop, sz0, sz1, COLOR.BasaltDark, BASALT)
	local capTop = wallTop + 2
	span(grotto, "GrottoTop", -grottoOuterX, grottoOuterX, wallTop, capTop, -grottoOuterZ, sz0, COLOR.Grass)
	span(grotto, "GrottoTop", -grottoOuterX, grottoOuterX, wallTop, capTop, sz1, grottoOuterZ, COLOR.Grass)
	span(grotto, "GrottoTop", sx1, grottoOuterX, wallTop, capTop, sz0, sz1, COLOR.Grass)
	span(grotto, "GrottoTop", -grottoOuterX, sx0, wallTop, capTop, sz0, sz1, COLOR.Grass)

	-- The skylight's pale shaft, leaning toward the mouth so it lands on the main pool.
	do
		local tilt = math.rad(G.shaftTilt)
		local rise = G.roofY - G.floorY
		local shaft = part(
			grotto,
			"LightShaft",
			Vector3.new(sky.half * 2 - 4, rise / math.cos(tilt), sky.half * 2 - 4),
			grottoFrame
				* CFrame.new(sky.x, (G.roofY + G.floorY) / 2, sky.z - rise / 2 * math.tan(tilt))
				* CFrame.Angles(tilt, 0, 0),
			COLOR.SkyShaft,
			{
				Material = Enum.Material.Neon,
				-- 0.93: at 0.88 the shaft washed the dark chimney out to pale grey (playtest).
				Transparency = 0.93,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}
		)
		light(shaft, COLOR.CoolLight, 46, 1.2) -- cool: daylight through the roof
	end

	-- Fingal's Cave: basalt columns fan down either side of the mouth, line the tunnel and
	-- hang over the opening. One radius throughout, so the cylinders instance.
	local radius = G.columnRadius
	local faceZ = -grottoOuterZ - 1 -- mostly in front of the face, standing on the apron
	for _, side in { -1, 1 } do
		for index, height in G.faceColumns do
			column(
				grotto,
				"BasaltColumn",
				radius,
				height,
				side * (halfMouth + radius + (index - 1) * radius * 2),
				G.floorY,
				faceZ,
				if index % 2 == 0 then COLOR.BasaltDark else COLOR.Basalt,
				BASALT
			)
		end
		for _, z in { -grottoOuterZ + 4, -G.halfZ - 4 } do -- either side of the plug
			column(
				grotto,
				"BasaltColumn",
				radius,
				tunnelTop - G.floorY,
				side * tunnelX,
				G.floorY,
				z,
				COLOR.Basalt,
				BASALT
			)
		end
	end
	local lintelHeight = G.faceColumns[1] - G.mouth.height
	for index = -2, 2 do
		column(
			grotto,
			"BasaltColumn",
			radius,
			lintelHeight,
			index * radius * 2,
			mouthTop,
			faceZ,
			if index % 2 == 0 then COLOR.Basalt else COLOR.BasaltDark,
			BASALT
		)
	end

	-- Sign over the mouth, above the hanging columns, readable from the boardwalk.
	local signY = G.floorY + G.faceColumns[1] + 5
	local board =
		box(grotto, "Sign", Vector3.new(G.mouth.width - 2, 4.5, 0.6), 0, signY, -grottoOuterZ - 0.3, COLOR.Sign)
	label(board, "Title", "EMBER GROTTO", Enum.NormalId.Front, COLOR.SignText)

	-- Vent pools: a raised basalt curb (the shape says "water", whatever the colour), teal
	-- water that is non-colliding and queryable so bobbers land on it, a pale glow bed
	-- seen through the surface, and steam rising off it.
	for index, pool in G.pools do
		local curb = G.curb
		local ring = pool.radius + curb.thickness / 2
		local length = 2 * math.pi * (pool.radius + curb.thickness) / curb.sides + 0.3
		local center = grottoFrame * Vector3.new(pool.x, G.floorY + curb.height / 2, pool.z)
		for step = 0, curb.sides - 1 do
			local a = step / curb.sides * 2 * math.pi
			local at = grottoFrame
				* Vector3.new(pool.x + math.cos(a) * ring, G.floorY + curb.height / 2, pool.z + math.sin(a) * ring)
			part(
				vents,
				"Curb",
				Vector3.new(length, curb.height, curb.thickness),
				CFrame.lookAt(at, center),
				if step % 2 == 0 then COLOR.Basalt else COLOR.BasaltDark,
				{ Material = Enum.Material.Basalt, CastShadow = false }
			)
		end
		disc(
			vents,
			"Water",
			pool.radius + 0.4,
			G.waterDepth,
			grottoFrame * Vector3.new(pool.x, G.floorY + 0.02 + G.waterDepth / 2, pool.z),
			COLOR.VentWater,
			{ Transparency = 0.25, CanCollide = false, CastShadow = false }
		)
		local glow = disc(
			vents,
			"GlowBed",
			pool.radius * 0.45,
			0.2,
			grottoFrame * Vector3.new(pool.x, G.floorY + 0.14, pool.z),
			COLOR.VentGlow,
			{
				Material = Enum.Material.Neon,
				Transparency = 0.35,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}
		)
		-- Discs are cylinders turned 90 degrees about Z, so their local +X (Right) is up.
		emitter(glow, "Steam", {
			Texture = SMOKE_TEXTURE,
			EmissionDirection = Enum.NormalId.Right,
			Color = ColorSequence.new(Color3.fromRGB(236, 240, 244)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) }),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.2, 0.7),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = NumberRange.new(3, 5),
			Rate = if index == 1 then 4 else 3,
			Speed = NumberRange.new(2, 3.5),
			SpreadAngle = Vector2.new(20, 20),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-15, 15),
			LightEmission = 0.3,
			LightInfluence = 0.5,
		})
		-- The two small pools each have a vent mound with a magma seam (and its light).
		if index > 1 then
			local side = if pool.x > 0 then -1 else 1
			local vx, vz = pool.x + side * pool.radius * 0.4, pool.z + pool.radius * 0.3
			box(vents, "VentMound", Vector3.new(3, 1.6, 3), vx, G.floorY + 0.8, vz, COLOR.Sulfide, DECOR, 20)
			local seam =
				box(vents, "VentSeam", Vector3.new(2.2, 0.3, 2.2), vx, G.floorY + 1.75, vz, COLOR.Magma, NEON, 20)
			light(seam, COLOR.MagmaLight, 22, 1.4)
		end
	end

	-- The landmark: a black-smoker chimney in the main pool, dead ahead of the mouth, its
	-- smoke rising out through the skylight (and above the cliff line, seen from the hub).
	do
		local cx, cz = G.chimney.x, G.chimney.z
		box(vents, "ChimneyBase", Vector3.new(9, 5, 9), cx, G.floorY + 2.5, cz, COLOR.Sulfide, BASALT)
		local seam = box(vents, "VentSeam", Vector3.new(9.6, 0.5, 9.6), cx, G.floorY + 5.25, cz, COLOR.Magma, NEON)
		light(seam, COLOR.MagmaLight, 44, 2.2)
		-- Tapering tiers (width, height, yaw): non-colliding, out of reach, so they never pop the camera.
		local y = G.floorY + 5.5
		local top
		for index, tier in { { 7.4, 10, 9 }, { 6, 10, -7 }, { 4.8, 8, 12 }, { 3.6, 6, -5 } } do
			local width, height = tier[1], tier[2]
			top = box(
				vents,
				"Chimney",
				Vector3.new(width, height, width),
				cx,
				y + height / 2,
				cz,
				if index % 2 == 0 then COLOR.SulfideLight else COLOR.Sulfide,
				{ Material = Enum.Material.Basalt, CanCollide = false, CanQuery = false },
				tier[3]
			)
			-- A glowing crack down the face that looks at the mouth.
			part(
				vents,
				"MagmaCrack",
				Vector3.new(0.7, height * 0.7, 0.3),
				top.CFrame * CFrame.new((if index % 2 == 0 then -1 else 1) * width * 0.18, 0, -(width / 2 + 0.1)),
				COLOR.Magma,
				NEON
			)
			y += height
		end
		emitter(top, "Smoke", {
			Texture = SMOKE_TEXTURE,
			EmissionDirection = Enum.NormalId.Top,
			Color = ColorSequence.new(Color3.fromRGB(46, 44, 52)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 10) }),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.4),
				NumberSequenceKeypoint.new(0.7, 0.65),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = NumberRange.new(6, 8),
			Rate = 5,
			Speed = NumberRange.new(7, 9),
			SpreadAngle = Vector2.new(8, 8),
			Acceleration = Vector3.new(0, 0.5, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-20, 20),
			LightEmission = 0,
			LightInfluence = 1,
		})
	end

	-- A pale carbonate tower (a "white smoker"): the second landmark, back on the west side.
	do
		local y = G.floorY
		local collide = true
		for _, tier in { { 5, 8, 0 }, { 3.8, 8, 10 }, { 2.6, 6, -8 } } do
			box(
				vents,
				"CarbonateTower",
				Vector3.new(tier[1], tier[2], tier[1]),
				24,
				y + tier[2] / 2,
				26,
				COLOR.Carbonate,
				if collide then nil else { CanCollide = false, CanQuery = false },
				tier[3]
			)
			collide = false
			y += tier[2]
		end
	end

	-- Magma channels along the back and side walls: cracked crust with a neon thread,
	-- flush with the floor (non-colliding) and at least 6 studs from any pool.
	do
		local channels = {
			{ -34, 34, 32.5, 36.5 }, -- back
			{ 32.5, 36.5, 4, 32.5 }, -- west
			{ -36.5, -32.5, 14, 32.5 }, -- east
		}
		for index, channel in channels do
			local x0, x1, z0, z1 = channel[1], channel[2], channel[3], channel[4]
			span(vents, "LavaChannel", x0, x1, G.floorY - 0.3, G.floorY + 0.06, z0, z1, COLOR.LavaCrust, {
				Material = Enum.Material.CrackedLava,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			})
			local alongX = x1 - x0 > z1 - z0
			local thread = box(
				vents,
				"MagmaThread",
				if alongX then Vector3.new(x1 - x0 - 2, 0.2, 1.2) else Vector3.new(1.2, 0.2, z1 - z0 - 2),
				(x0 + x1) / 2,
				G.floorY + 0.12,
				(z0 + z1) / 2,
				COLOR.Magma,
				NEON
			)
			if index == 1 then
				light(thread, COLOR.Magma, 40, 1.6)
				emitter(thread, "Embers", {
					Texture = SPARKLE_TEXTURE,
					EmissionDirection = Enum.NormalId.Top,
					Color = ColorSequence.new(Color3.fromRGB(255, 150, 60), Color3.fromRGB(255, 220, 120)),
					Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.35),
						NumberSequenceKeypoint.new(1, 0.1),
					}),
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(1, 1),
					}),
					Lifetime = NumberRange.new(1.5, 3),
					Rate = 5,
					Speed = NumberRange.new(2, 5),
					SpreadAngle = Vector2.new(30, 30),
					Acceleration = Vector3.new(0, 2, 0),
					LightEmission = 1, -- additive: stays bright in the dark
					LightInfluence = 0,
				})
			end
		end
		-- Glowing cracks climbing the walls above the channels.
		local face = innerZ - 0.15
		box(grotto, "MagmaCrack", Vector3.new(0.8, 22, 0.3), -16, G.floorY + 11, face, COLOR.Magma, NEON)
		box(grotto, "MagmaCrack", Vector3.new(0.7, 15, 0.3), 20, G.floorY + 7.5, face, COLOR.Magma, NEON)
		box(grotto, "MagmaCrack", Vector3.new(0.3, 18, 0.8), innerX - 0.15, G.floorY + 9, 20, COLOR.Magma, NEON)
		box(grotto, "MagmaCrack", Vector3.new(0.3, 12, 0.7), -innerX + 0.15, G.floorY + 6, 24, COLOR.Magma, NEON)
	end

	-- Teal mineral crystals: two clusters by the mouth (they catch the cool light on the
	-- way in) and one at the back. Cool, like the water, but spiky, so they read apart.
	for index, cluster in { { 35, -32 }, { -35, -30 }, { -30, 30 } } do
		local x, z = cluster[1], cluster[2]
		local tall = box(vents, "Crystal", Vector3.new(1.4, 7, 1.4), x, G.floorY + 3.2, z, COLOR.Crystal, {
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, 15 * index)
		tall.CFrame *= CFrame.Angles(math.rad(8), 0, math.rad(-6))
		box(vents, "Crystal", Vector3.new(1.2, 4.5, 1.2), x + 1.8, G.floorY + 2, z + 0.8, COLOR.CrystalDark, DECOR, 30)
		box(vents, "Crystal", Vector3.new(1, 3, 1), x - 1.4, G.floorY + 1.3, z + 1.4, COLOR.Crystal, DECOR, -25)
		if index == 1 then
			light(tall, COLOR.Crystal, 18, 1)
		end
	end

	-- Sulfur crust round the pools and roof-fall rubble under the skylight.
	for _, crust in
		{ { -13, -7, 4, 2.5, 20 }, { 13, -1, 3.5, 2.2, -35 }, { 34, -22, 3, 2, 10 }, { -33, 8, 3.6, 2.4, 60 } }
	do
		box(
			grotto,
			"SulfurCrust",
			Vector3.new(crust[3], 0.2, crust[4]),
			crust[1],
			G.floorY + 0.05,
			crust[2],
			COLOR.Sulfur,
			DECOR,
			crust[5]
		)
	end
	box(
		grotto,
		"Rubble",
		Vector3.new(4, 3, 3.5),
		-14,
		G.floorY + 1.5,
		-12,
		COLOR.BasaltDark,
		{ CastShadow = false },
		25
	)
	box(grotto, "Rubble", Vector3.new(3, 2, 2.5), 12, G.floorY + 1, -20, COLOR.Basalt, { CastShadow = false }, -40)

	-- Lights and drift at the mouth: cool light inside the opening marks the way out (warm
	-- = vents, cool = exit), and a little steam rolls out of the top of the mouth.
	light(anchorAt("MouthLight", 0, G.floorY + 18, -G.halfZ + 2), COLOR.CoolLight, 32, 0.9)
	emitter(anchorAt("MouthDrift", 0, tunnelTop - 4, -G.halfZ - 2), "MouthSteam", {
		Texture = SMOKE_TEXTURE,
		EmissionDirection = Enum.NormalId.Front, -- the floor's -Z: out toward the hub
		Color = ColorSequence.new(Color3.fromRGB(230, 226, 220)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 8) }),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(5, 7),
		Rate = 2,
		Speed = NumberRange.new(1.5, 2.5),
		SpreadAngle = Vector2.new(15, 15),
		Acceleration = Vector3.new(0, 1.2, 0),
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0.2,
		LightInfluence = 0.6,
	})

	-- Invisible volumes for the client: the chamber (from just behind the plug to the back
	-- wall, floor to roof) and the mouth-sized spot where a locked player's lava plug goes.
	local plugFront = G.plug.z + G.plug.depth / 2
	span(grotto, "Interior", -G.halfX, G.halfX, G.floorY, G.roofY, plugFront, G.halfZ, COLOR.Basalt, HIDDEN)
	box(
		grotto,
		"SealSpot",
		Vector3.new(tunnelX * 2, tunnelTop - G.floorY, G.plug.depth),
		0,
		(G.floorY + tunnelTop) / 2,
		G.plug.z,
		COLOR.Basalt,
		HIDDEN
	)
end
local grottoParts = partCount - grottoPartsBefore

-- Encircling cliff walls + The Falls -----------------------------------------------------

local cliffs = folder("Cliffs", map)
do
	local centerRadius = BASIN_RADIUS + CLIFF.thickness / 2 - 2
	local length = 2 * math.pi * (centerRadius + CLIFF.thickness / 2) / CLIFF.segments + 1
	local fallsHeight = CLIFF.height - 12
	for index = 0, CLIFF.segments - 1 do
		local degrees = index / CLIFF.segments * 360
		local direction = radial(degrees)
		local isFalls = math.abs(degrees - 270) < 360 / CLIFF.segments * 0.6
		-- Deterministic height variation so the rim looks craggy, not machined.
		local height = if isFalls
			then fallsHeight
			else CLIFF.height + math.floor((math.sin(index * 2.7) * 0.5 + 0.5) * CLIFF.variance)
		local base = direction * centerRadius
		local cframe = CFrame.lookAt(base, base + direction)
		-- Segments that would stand in the Ember Grotto are left out; its shell closes the ring.
		if blocksGrotto(cframe, length / 2, CLIFF.thickness / 2) then
			continue
		end
		part(
			cliffs,
			"Cliff",
			Vector3.new(length, height - SOIL_BOTTOM, CLIFF.thickness),
			cframe * CFrame.new(0, (height + SOIL_BOTTOM) / 2, 0),
			if index % 2 == 0 then COLOR.Cliff else COLOR.CliffDark
		)
		part(
			cliffs,
			"CliffTop",
			Vector3.new(length, 2, CLIFF.thickness),
			cframe * CFrame.new(0, height + 1, 0),
			if isFalls then COLOR.Fresh else COLOR.Grass,
			if isFalls then { Material = Enum.Material.Neon, Transparency = 0.2 } else nil
		)
		-- A stepped ledge at the foot of each wall breaks up the sheer face.
		local ledgeAt = cframe * CFrame.new(0, 0, CLIFF.thickness / 2 + 3)
		if not isFalls and not blocksGrotto(ledgeAt, length / 2, 5) then
			local ledge = 18 + (index % 3) * 10
			part(
				cliffs,
				"CliffLedge",
				Vector3.new(length, ledge, 10),
				cframe * CFrame.new(0, ledge / 2, CLIFF.thickness / 2 + 3),
				if index % 2 == 0 then COLOR.CliffDark else COLOR.Cliff
			)
		end
	end

	-- The Falls: three tiers stepping down the north wall into the river head.
	local falls = model("TheFalls", cliffs)
	local FALL = { Material = Enum.Material.Neon, Transparency = 0.2, CanCollide = false, CanQuery = false }
	local wallZ = -(BASIN_RADIUS - 2)
	local tiers = {
		{ top = fallsHeight + 2, bottom = 44, z = wallZ + 1, width = 26 },
		{ top = 44, bottom = 20, z = wallZ + 9, width = 30 },
		{ top = 20, bottom = RIVER_SURFACE_Y, z = wallZ + 18, width = 34 },
	}
	for index, tier in tiers do
		part(
			falls,
			"Cascade",
			Vector3.new(tier.width, tier.top - tier.bottom, 1.5),
			CFrame.new(0, (tier.top + tier.bottom) / 2, tier.z),
			COLOR.Fresh,
			FALL
		)
		-- Rock shelf each tier lands on, with foam along its lip.
		if index < #tiers then
			local nextZ = tiers[index + 1].z
			part(
				falls,
				"Shelf",
				Vector3.new(tier.width + 12, tier.bottom - SOIL_BOTTOM, nextZ - tier.z),
				CFrame.new(0, (tier.bottom + SOIL_BOTTOM) / 2 - 1, (tier.z + nextZ) / 2),
				COLOR.CliffDark
			)
			part(
				falls,
				"ShelfWater",
				Vector3.new(tier.width, 0.6, nextZ - tier.z),
				CFrame.new(0, tier.bottom - 0.6, (tier.z + nextZ) / 2),
				COLOR.Fresh,
				FALL
			)
		end
		part(
			falls,
			"Foam",
			Vector3.new(tier.width + 4, 2.5, 4),
			CFrame.new(0, tier.bottom + 1, tier.z + 2),
			COLOR.Foam,
			{ CanCollide = false, CanQuery = false, CastShadow = false }
		)
	end
end

-- Player Hub -------------------------------------------------------------------------

local hub = folder("Hub", map)

local spawn = Instance.new("SpawnLocation")
spawn.Name = "HubSpawn"
spawn.Size = Vector3.new(10, 1, 10)
spawn.CFrame = CFrame.new(0, 0.5, 10)
spawn.Anchored = true
spawn.Neutral = true
spawn.Color = Color3.fromRGB(204, 186, 146)
spawn.Material = Enum.Material.SmoothPlastic
spawn.TopSurface = Enum.SurfaceType.Smooth
spawn.CastShadow = false
spawn.Parent = hub
partCount += 1

-- Fishing zones: invisible volumes the server tests the player's position against.
-- A Persistent Model (not a Folder) so the zones stay on every client with streaming on:
-- the HUD cast check and the waypoint/audio fallbacks read them from anywhere.
local zones = model("FishingZones", map, Enum.ModelStreamingMode.Persistent)
-- `cframe` overrides `position` for a turned zone. FishingService and every client test
-- zones in the part's own space, so turned zones work everywhere.
local function zone(name, biome, size, position, cframe)
	local z = part(zones, name, size, cframe or CFrame.new(position), COLOR.Fresh, {
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	z:SetAttribute("Biome", biome)
	return z
end
zone("FreshwaterFalls", "Freshwater", Vector3.new(70, 24, 110), Vector3.new(8, 8, -175))
zone("FreshwaterRiver", "Freshwater", Vector3.new(60, 24, 150), Vector3.new(60, 8, -36))
zone("FreshwaterLagoon", "Freshwater", Vector3.new(64, 24, 110), Vector3.new(LAGOON.x, 8, LAGOON.z))
zone("SaltwaterAbyss", "Saltwater", Vector3.new(136, 24, 134), Vector3.new(ABYSS.x, 8, ABYSS.z + 2))
-- The Ember Grotto's chamber, turned with the cave. Its front edge is the inner face of the
-- front wall, so the +6 padding reaches 6 studs into the mouth tunnel and no further (the
-- lava plug sits 7-11 studs in); it stays ~18 studs off The Falls zone, both padded.
zone(
	"ThermalGrotto",
	"Thermal",
	Vector3.new(GROTTO.halfX * 2, 24, GROTTO.halfZ * 2),
	nil,
	grottoFrame * CFrame.new(0, 8, 0)
)

-- Fast-travel arrival markers (TravelService). Named by Travel.luau destination id;
-- the character arrives above the marker, facing the marker's -Z.
local travelPoints = model("TravelPoints", map, Enum.ModelStreamingMode.Persistent)
local function travelPoint(id, position, lookAt)
	local at = Vector3.new(position.X, 0.5, position.Z)
	return part(
		travelPoints,
		id,
		Vector3.new(4, 1, 4),
		CFrame.lookAt(at, Vector3.new(lookAt.X, at.Y, lookAt.Z)),
		COLOR.Stone,
		{
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
end
travelPoint("Hub", Vector3.new(0, 0, 16), Vector3.new(0, 0, -30))
travelPoint("Freshwater", Vector3.new(46, 0, 6), Vector3.new(70, 0, 6))
travelPoint("Saltwater", Vector3.new(0, 0, ABYSS.z - ABYSS.radius - 9), abyssCenter)
-- Just inside the grotto's mouth, facing the chimney (the camera settles in the tunnel).
travelPoint(
	"Thermal",
	grottoFrame * Vector3.new(GROTTO.travel.x, 0, GROTTO.travel.z),
	grottoFrame * Vector3.new(GROTTO.chimney.x, 0, GROTTO.chimney.z)
)

-- Vendors: a market row along the north side of the plaza, facing the centre. --------

local vendors = folder("Vendors", map)

local function vendor(name, title, panel, position, build)
	local v = model(name, vendors, Enum.ModelStreamingMode.Atomic)
	-- A vendor's front (prompt side) is its local -Z; this yaw points it at the origin.
	local origin = CFrame.new(position) * CFrame.Angles(0, math.atan2(position.X, position.Z), 0)
	build(v, origin)

	local board = part(v, "Sign", Vector3.new(10, 2.5, 0.4), origin * CFrame.new(0, 9, 0), COLOR.Sign)
	label(board, "Title", title, Enum.NormalId.Front)
	label(board, "TitleBack", title, Enum.NormalId.Back)
	part(v, "SignPost", Vector3.new(0.6, 8, 0.6), origin * CFrame.new(-4.5, 4, 0), COLOR.WoodDark)
	part(v, "SignPost", Vector3.new(0.6, 8, 0.6), origin * CFrame.new(4.5, 4, 0), COLOR.WoodDark)

	local anchor = part(v, "Prompt", Vector3.new(1, 1, 1), origin * CFrame.new(0, 3, -4), COLOR.Sign, {
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local p = prompt(anchor, title, "Open", 12)
	p:SetAttribute("OpenPanel", panel)
	v.PrimaryPart = anchor
	return v
end

-- A: Rod Gacha Shrine
vendor("RodGachaShrine", "ROD GACHA SHRINE", "Shop", Vector3.new(-24, 0, -24), function(v, origin)
	part(v, "BaseLower", Vector3.new(12, 1, 12), origin * CFrame.new(0, 0.5, 0), COLOR.StoneDark)
	part(v, "BaseUpper", Vector3.new(8, 1, 8), origin * CFrame.new(0, 1.5, 0), COLOR.Stone)
	local flame = part(v, "Flame", Vector3.new(3, 4, 3), origin * CFrame.new(0, 4, 0), COLOR.Shrine, {
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Color = COLOR.Shrine
	light.Range = 18
	light.Brightness = 2
	light.Parent = flame
	part(v, "FlameCore", Vector3.new(1.6, 2, 1.6), origin * CFrame.new(0, 7, 0), Color3.fromRGB(255, 120, 220), {
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
end)

-- B: Bait Merchant & Crate Gacha
vendor("BaitMerchant", "BAIT MERCHANT", "Baits", Vector3.new(0, 0, -33), function(v, origin)
	part(v, "Counter", Vector3.new(10, 3, 3), origin * CFrame.new(0, 1.5, 0), COLOR.Wood)
	part(v, "Roof", Vector3.new(12, 0.8, 7), origin * CFrame.new(0, 7.4, 1), Color3.fromRGB(196, 70, 60))
	for _, x in { -5, 5 } do
		part(v, "RoofPost", Vector3.new(0.8, 7, 0.8), origin * CFrame.new(x, 3.5, 3.5), COLOR.WoodDark)
	end
	part(v, "Crate", Vector3.new(3, 3, 3), origin * CFrame.new(-8, 1.5, 1), COLOR.Wood)
	part(v, "CrateSmall", Vector3.new(2, 2, 2), origin * CFrame.new(-8, 4, 1), COLOR.WoodDark)
	part(v, "Crate", Vector3.new(3, 3, 3), origin * CFrame.new(8, 1.5, 2), COLOR.Wood)
end)

-- C: Fish Appraiser & Seller
vendor("FishAppraiser", "FISH APPRAISER", "Backpack", Vector3.new(24, 0, -24), function(v, origin)
	part(v, "Table", Vector3.new(9, 0.8, 4), origin * CFrame.new(0, 3, 0), COLOR.Wood)
	for _, x in { -4, 4 } do
		for _, z in { -1.5, 1.5 } do
			part(v, "TableLeg", Vector3.new(0.6, 2.6, 0.6), origin * CFrame.new(x, 1.3, z), COLOR.WoodDark)
		end
	end
	part(v, "ScaleBase", Vector3.new(1, 2, 1), origin * CFrame.new(0, 4.4, 0), COLOR.StoneDark)
	part(v, "ScaleBeam", Vector3.new(5, 0.4, 0.4), origin * CFrame.new(0, 5.6, 0), Color3.fromRGB(255, 204, 64))
	for _, x in { -2.3, 2.3 } do
		part(v, "ScalePan", Vector3.new(1.6, 0.3, 1.6), origin * CFrame.new(x, 4.6, 0), Color3.fromRGB(255, 204, 64))
	end
end)

-- Sunken player ponds ----------------------------------------------------------------
-- v6: every hole is dug at the full Gold-slot size. `Water` is that largest swim volume
-- (invisible). The visible pond (WaterBody, WaterTop, Floor and four Bank blocks) is built
-- here at the 3-slot size; PondVisualController resizes it on every client to the owner's
-- slot tier (Config/PondConfig Growth) and keeps the fish inside that tier. Everything under
-- the Cover lid is visual only, so the banks neither collide nor take raycasts.

local ponds = folder("Ponds", map)
local WATER_PROPS = {
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CastShadow = false,
}

-- The hole as rasterised: half-size (studs) of the square that holds every "pond" cell of
-- a plot, so the lid and the banks cover what was actually dug.
local function holeHalfOf(plot, center)
	local half = 0
	local reach = POND_RIM + CELL
	for j = 1, COUNT do
		local z = -EXTENT + (j - 0.5) * CELL
		if math.abs(z - center.Z) <= reach then
			for i = 1, COUNT do
				local x = -EXTENT + (i - 0.5) * CELL
				if math.abs(x - center.X) <= reach and grid[j][i] == "pond" and pondAt(x, z, POND_HALF) == plot then
					half = math.max(half, math.abs(x - center.X) + CELL / 2, math.abs(z - center.Z) + CELL / 2)
				end
			end
		end
	end
	return half
end

local maxFloorTopY = WATER_TOP_Y - WATER_DEPTH
local bankBottomY = maxFloorTopY - 1 -- under the deepest floor
local baseFloorTopY = WATER_TOP_Y - BASE_WATER_DEPTH

for plot, center in pondCenters do
	local toHub = -center.Unit
	local side = Vector3.new(-toHub.Z, 0, toHub.X)
	local holeHalf = holeHalfOf(plot, center)
	assert(
		WATER_SIZE / 2 <= holeHalf,
		`Pond{plot}: the {WATER_SIZE}-stud water does not fit its {holeHalf * 2}-stud hole`
	)

	-- Persistent: the swim volume, owner sign and map-wide owner markers are drawn by
	-- every client wherever the camera is (PondVisualController).
	local pond = model("Pond" .. plot, ponds, Enum.ModelStreamingMode.Persistent)
	pond:SetAttribute("Plot", plot)
	pond:SetAttribute("OwnerUserId", 0)
	pond:SetAttribute("OwnerName", "")

	-- The largest swim volume. PondVisualController keeps creatures inside the owner's tier,
	-- a box with the same top and centre line inside this part.
	local water = part(
		pond,
		"Water",
		Vector3.new(WATER_SIZE, WATER_DEPTH, WATER_SIZE),
		CFrame.new(center.X, WATER_TOP_Y - WATER_DEPTH / 2, center.Z),
		COLOR.Pond,
		{
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
	pond.PrimaryPart = water

	-- The visible 3-slot pond: water body, surface sheet and bed.
	part(
		pond,
		"WaterBody",
		Vector3.new(BASE_WATER_SIZE, BASE_WATER_DEPTH, BASE_WATER_SIZE),
		CFrame.new(center.X, WATER_TOP_Y - BASE_WATER_DEPTH / 2, center.Z),
		COLOR.Pond,
		{
			Transparency = 0.78,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
	part(
		pond,
		"WaterTop",
		Vector3.new(BASE_WATER_SIZE, 0.3, BASE_WATER_SIZE),
		CFrame.new(center.X, WATER_TOP_Y + 0.25, center.Z),
		COLOR.Pond,
		{
			Transparency = 0.6,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
	part(
		pond,
		"Floor",
		Vector3.new(BASE_WATER_SIZE + 2, 1, BASE_WATER_SIZE + 2),
		CFrame.new(center.X, baseFloorTopY - 0.5, center.Z),
		COLOR.StoneDark,
		WATER_PROPS
	)

	-- The shelf round a small pond: four blocks from below the deepest floor up to just under
	-- the lid, from the water's edge to BANK_TUCK under the rim. Their inner faces are the
	-- small pond's walls; at the top tier they shrink to the lip between water and rim.
	local outer = holeHalf + BANK_TUCK
	local inner = BASE_WATER_SIZE / 2
	local bankHeight = BANK_TOP_Y - bankBottomY
	local bankY = (BANK_TOP_Y + bankBottomY) / 2
	local BANK_PROPS = { CanCollide = false, CanQuery = false, CanTouch = false }
	for _, spec in
		{
			{ "BankN", Vector3.new(outer * 2, bankHeight, outer - inner), Vector3.new(0, 0, -(outer + inner) / 2) },
			{ "BankS", Vector3.new(outer * 2, bankHeight, outer - inner), Vector3.new(0, 0, (outer + inner) / 2) },
			{ "BankE", Vector3.new(outer - inner, bankHeight, inner * 2), Vector3.new((outer + inner) / 2, 0, 0) },
			{ "BankW", Vector3.new(outer - inner, bankHeight, inner * 2), Vector3.new(-(outer + inner) / 2, 0, 0) },
		}
	do
		local offset = spec[3]
		part(
			pond,
			spec[1],
			spec[2],
			CFrame.new(center.X + offset.X, bankY, center.Z + offset.Z),
			COLOR.Bank,
			BANK_PROPS
		)
	end

	-- Invisible lid so nobody falls into a pond they can't climb out of.
	part(
		pond,
		"Cover",
		Vector3.new(holeHalf * 2 + 1, 0.5, holeHalf * 2 + 1),
		CFrame.new(center.X, -0.25, center.Z),
		COLOR.Pond,
		{
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		}
	)

	-- Claimable gate + signpost where the hub boardwalk arrives: just past the rim, or, where
	-- a corner pond reaches the circulation loop, at the loop's outer edge (posts on the grass
	-- either side of the corner, the sign over it).
	local gateDistance = math.min(rimExit(center) + 1, center.Magnitude - (LOOP_RADIUS + PATH_WIDTH / 2 + 1.5))
	local gate = center + toHub * gateDistance
	local facing = CFrame.lookAt(gate, gate + toHub) -- local -Z points at the hub
	for _, sign in { -1, 1 } do
		part(
			pond,
			"GatePost",
			Vector3.new(1.5, 11, 1.5),
			facing * CFrame.new(sign * (PATH_WIDTH / 2 + 1), 5.5, 0),
			COLOR.WoodDark
		)
	end
	local board = part(pond, "Sign", Vector3.new(PATH_WIDTH + 3.5, 3, 0.5), facing * CFrame.new(0, 10, 0), COLOR.Sign)
	label(board, "OwnerLabel", "Unclaimed Pond", Enum.NormalId.Front)

	-- Feeding / blessing node.
	local feedAt = gate + side * 13
	local pedestal = part(pond, "FeedNode", Vector3.new(3, 3, 3), CFrame.new(feedAt.X, 1.5, feedAt.Z), COLOR.Wood)
	part(
		pond,
		"FeedBowl",
		Vector3.new(2.2, 0.6, 2.2),
		CFrame.new(feedAt.X, 3.3, feedAt.Z),
		Color3.fromRGB(255, 204, 64)
	)
	local feed = prompt(pedestal, "Neighbour's Pond", "Feed (+15% Luck)", 10)
	feed:SetAttribute("Action", "Bless")

	-- Where the owner is dropped off (not a SpawnLocation; reserved for the service).
	local spawnAt = gate - side * 13 + toHub * 3
	part(pond, "Spawn", Vector3.new(4, 1, 4), CFrame.new(spawnAt.X, 0.5, spawnAt.Z), COLOR.Stone, {
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(
	`[BuildGreybox] Built Workspace.Map v{VERSION} "The Basin": {partCount} parts, {#POND_ANGLES} sunken ponds, the Abyss, The Falls + river, the Ember Grotto ({grottoParts} parts, {grottoLights} lights, {grottoEmitters} emitters), 3 vendors, 5 fishing zones, 4 travel points.`
)
