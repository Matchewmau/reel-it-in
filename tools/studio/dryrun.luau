-- Headless dry run of the Studio build scripts, using Lune's Roblox instance
-- implementation. Catches script errors and checks the contract the game code
-- relies on, without touching a real place.
--
--   lune run tools/studio/dryrun.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any

local game = roblox.Instance.new("DataModel")
local services = {
	Workspace = game:GetService("Workspace"),
	ReplicatedStorage = game:GetService("ReplicatedStorage"),
	ChangeHistoryService = {
		TryBeginRecording = function()
			return nil
		end,
		FinishRecording = function() end,
	},
}
local fakeGame = {
	GetService = function(_, name: string)
		return assert(services[name], "dryrun has no stand-in for service " .. name)
	end,
}

local function run(path: string)
	local env = {
		game = fakeGame,
		workspace = services.Workspace,
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim2 = roblox.UDim2,
		Vector2 = roblox.Vector2,
		NumberRange = roblox.NumberRange,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		ColorSequence = roblox.ColorSequence,
		Enum = roblox.Enum,
	}
	luau.load(fs.readFile(path), { debugName = path, environment = env })()
end

local failures = 0
local function check(label: string, condition: boolean, detail: string?)
	if not condition then
		failures += 1
	end
	print(`  {if condition then "ok   " else "FAIL "} {label} {if condition then "" else detail or ""}`)
end

-- Greybox -----------------------------------------------------------------------------
run("tools/studio/BuildGreybox.luau")
run("tools/studio/BuildGreybox.luau") -- must be safely re-runnable

local map = services.Workspace:FindFirstChild("Map")
check("Workspace.Map exists exactly once", map ~= nil and #services.Workspace:GetChildren() == 1)
local ponds = map.Ponds:GetChildren()
check("6 pond plots", #ponds == 6, tostring(#ponds))
local hubSpread = true
for _, pond in ponds do
	local water = pond:FindFirstChild("Water")
	local label = pond:FindFirstChild("OwnerLabel", true)
	local blessPrompt = false
	for _, descendant in pond:GetDescendants() do
		if descendant.ClassName == "ProximityPrompt" and descendant:GetAttribute("Action") == "Bless" then
			blessPrompt = true
		end
	end
	check(
		`{pond.Name}: Plot attr, Water volume, OwnerLabel, Bless prompt`,
		type(pond:GetAttribute("Plot")) == "number" and water ~= nil and label ~= nil and blessPrompt
	)
	-- v6: 164 studs out (158 until v5), snapped to the 4-stud terrain grid.
	local position = water.CFrame.Position
	local radius = (position * roblox.Vector3.new(1, 0, 1)).Magnitude
	local onGrid = position.X % 4 == 0 and position.Z % 4 == 0
	hubSpread = hubSpread and onGrid and math.abs(radius - 164) < 0.5
end
check("ponds sit 164 studs from the hub, on the 4-stud grid", hubSpread)
check("Workspace.Map is GreyboxVersion 6", map:GetAttribute("GreyboxVersion") == 6)

local biomes = {}
for _, zone in map.FishingZones:GetChildren() do
	biomes[zone:GetAttribute("Biome")] = true
end
check(
	"fishing zones cover Freshwater, Saltwater and Thermal",
	biomes.Freshwater == true and biomes.Saltwater == true and biomes.Thermal == true
)
-- Every Biome attribute must be one FishingService understands (Config/Biomes).
local unknownBiome = {}
for _, zone in map.FishingZones:GetChildren() do
	local biome = zone:GetAttribute("Biome")
	if biome ~= "Freshwater" and biome ~= "Saltwater" and biome ~= "Thermal" then
		table.insert(unknownBiome, zone.Name)
	end
end
check("every fishing zone has a known Biome attribute", #unknownBiome == 0, table.concat(unknownBiome, ", "))

-- The Thermal zone (padded as FishingService pads it) must not overlap another biome's
-- zone, or a cast there could roll the wrong pool. Zones may be turned (the Ember Grotto's
-- is), so this is a separating-axis test in plan view, like FishingService's
-- PointToObjectSpace check.
local ZONE_PADDING = 6
local function planCorners(cframe, halfX: number, halfZ: number)
	local corners = {}
	for _, sign in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		table.insert(corners, cframe * roblox.Vector3.new(sign[1] * halfX, 0, sign[2] * halfZ))
	end
	return corners
end
local function zonesOverlap(a, b): boolean
	local halfA, halfB = a.Size / 2, b.Size / 2
	local ca = planCorners(a.CFrame, halfA.X + ZONE_PADDING, halfA.Z + ZONE_PADDING)
	local cb = planCorners(b.CFrame, halfB.X + ZONE_PADDING, halfB.Z + ZONE_PADDING)
	for _, cframe in { a.CFrame, b.CFrame } do
		for _, axis in
			{
				cframe:VectorToWorldSpace(roblox.Vector3.new(1, 0, 0)),
				cframe:VectorToWorldSpace(roblox.Vector3.new(0, 0, 1)),
			}
		do
			local minA, maxA, minB, maxB = math.huge, -math.huge, math.huge, -math.huge
			for _, p in ca do
				local d = p.X * axis.X + p.Z * axis.Z
				minA, maxA = math.min(minA, d), math.max(maxA, d)
			end
			for _, p in cb do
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
local thermalOverlaps = {}
for _, zone in map.FishingZones:GetChildren() do
	if zone:GetAttribute("Biome") == "Thermal" then
		for _, other in map.FishingZones:GetChildren() do
			if other:GetAttribute("Biome") ~= "Thermal" and zonesOverlap(zone, other) then
				table.insert(thermalOverlaps, `{zone.Name}/{other.Name}`)
			end
		end
	end
end
check("the Thermal zone overlaps no other biome's zone", #thermalOverlaps == 0, table.concat(thermalOverlaps, ", "))

-- Same test FishingService runs (part space, +6 padding on every axis).
local function insideZone(zone, position): boolean
	local localPoint = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return math.abs(localPoint.X) <= half.X + ZONE_PADDING
		and math.abs(localPoint.Y) <= half.Y + ZONE_PADDING
		and math.abs(localPoint.Z) <= half.Z + ZONE_PADDING
end
local thermalZones = {}
for _, zone in map.FishingZones:GetChildren() do
	if zone:GetAttribute("Biome") == "Thermal" then
		table.insert(thermalZones, zone)
	end
end
local function inThermal(position): boolean
	for _, zone in thermalZones do
		if insideZone(zone, position) then
			return true
		end
	end
	return false
end

-- The Ember Grotto (Thermal): contract parts, budget, fishable pools ---------------------------
local grotto = map:FindFirstChild("EmberGrotto")
local vents = grotto and grotto:FindFirstChild("Vents")
local interior = grotto and grotto:FindFirstChild("Interior")
local sealSpot = grotto and grotto:FindFirstChild("SealSpot")
local function hidden(part): boolean
	return part ~= nil
		and part:IsA("BasePart")
		and part.Transparency == 1
		and not part.CanCollide
		and not part.CanQuery
		and not part.CanTouch
end
check(
	"Map.EmberGrotto is an Atomic Model with Vents, an invisible Interior and SealSpot",
	grotto ~= nil
		and grotto.ClassName == "Model"
		and grotto.ModelStreamingMode == roblox.Enum.ModelStreamingMode.Atomic
		and vents ~= nil
		and hidden(interior)
		and hidden(sealSpot)
)
check("Map.HotSprings is gone", map:FindFirstChild("HotSprings") == nil)

local grottoWater = {}
local grottoParts, grottoLights, grottoEmitters, emitterRate = 0, 0, 0, 0
local shadowedLights, hotEmitters = 0, 0
if grotto then
	for _, descendant in grotto:GetDescendants() do
		if descendant:IsA("BasePart") then
			grottoParts += 1
		elseif descendant:IsA("Light") then
			grottoLights += 1
			if descendant.Shadows then
				shadowedLights += 1
			end
		elseif descendant.ClassName == "ParticleEmitter" then
			grottoEmitters += 1
			emitterRate += descendant.Rate
			if descendant.Rate > 100 then -- the per-emitter cap on phones
				hotEmitters += 1
			end
		end
	end
	for _, child in vents:GetChildren() do
		if child.Name == "Water" and not child.CanCollide and child.CanQuery then
			table.insert(grottoWater, child)
		end
	end
end
print(
	`  info  Ember Grotto: {grottoParts} parts, {grottoLights} lights, {grottoEmitters} particle emitters ({emitterRate} particles/s in all)`
)
check(
	"grotto budget: <= 400 parts, <= 8 unshadowed lights, <= 6 emitters each under 100/s",
	grottoParts <= 400 and grottoLights <= 8 and shadowedLights == 0 and grottoEmitters <= 6 and hotEmitters == 0,
	`{grottoParts} parts, {grottoLights} lights ({shadowedLights} shadowed), {grottoEmitters} emitters ({hotEmitters} over 100/s)`
)
check("the grotto holds 3 fishable vent pools (non-colliding, queryable)", #grottoWater == 3, tostring(#grottoWater))
local poolsOutsideZone = 0
for _, water in grottoWater do
	if not inThermal(water.CFrame.Position) then
		poolsOutsideZone += 1
	end
end
check(
	"every vent pool lies inside the Thermal zone",
	#grottoWater > 0 and poolsOutsideZone == 0,
	`{poolsOutsideZone} outside`
)

-- Magma never touches fishable water: every lava piece keeps 3 studs from every pool edge.
local lavaTooClose = {}
if vents then
	for _, child in vents:GetChildren() do
		if child.Name == "LavaChannel" or child.Name == "MagmaThread" then
			local p, half = child.CFrame.Position, child.Size / 2
			for _, water in grottoWater do
				local center = water.CFrame.Position
				local radius = water.Size.Y / 2 -- discs: Y is the diameter
				local localCenter = child.CFrame:PointToObjectSpace(roblox.Vector3.new(center.X, p.Y, center.Z))
				local dx = math.max(math.abs(localCenter.X) - half.X, 0)
				local dz = math.max(math.abs(localCenter.Z) - half.Z, 0)
				if math.sqrt(dx * dx + dz * dz) - radius < 3 then
					table.insert(lavaTooClose, child.Name)
				end
			end
		end
	end
end
check("magma channels keep 3+ studs from every vent pool", #lavaTooClose == 0, table.concat(lavaTooClose, ", "))

-- Camera: the shell (walls, linings, roof) collides and is opaque, so it stops the camera;
-- water, glow, steam and small decor never collide.
local shellOk, decorOk = true, true
if grotto then
	for _, descendant in grotto:GetDescendants() do
		if descendant:IsA("BasePart") then
			local name = descendant.Name
			if name == "GrottoWall" or name == "GrottoLining" or name == "GrottoRoof" then
				shellOk = shellOk and descendant.CanCollide and descendant.Transparency == 0
			elseif
				name == "Water"
				or name == "GlowBed"
				or name == "LightShaft"
				or name == "Crystal"
				or name == "MagmaCrack"
				or name == "MagmaThread"
				or name == "LavaChannel"
				or name == "SulfurCrust"
			then
				decorOk = decorOk and not descendant.CanCollide
			end
		end
	end
end
check("grotto walls, linings and roof collide and are opaque", grotto ~= nil and shellOk)
check("grotto water, glow and small decor do not collide", grotto ~= nil and decorOk)

-- The shell is closed: the chamber's outline (sampled every stud, at head height, just
-- outside the chamber box) is solid wall everywhere but the mouth, and the roof covers the
-- chamber except one skylight.
local function solidAt(position, names): boolean
	for _, descendant in grotto:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.CanCollide and names[descendant.Name] then
			local localPoint = descendant.CFrame:PointToObjectSpace(position)
			local half = descendant.Size / 2
			if
				math.abs(localPoint.X) <= half.X
				and math.abs(localPoint.Y) <= half.Y
				and math.abs(localPoint.Z) <= half.Z
			then
				return true
			end
		end
	end
	return false
end
local wallGaps, mouthSamples, roofHoles, roofSamples = 0, 0, 0, 0
if grotto and interior and sealSpot then
	local WALLS = { GrottoWall = true, GrottoLining = true }
	local frame = interior.CFrame
	local half = interior.Size / 2
	local frontZ = -half.Z -- Interior starts behind the plug; the chamber's front wall is further out
	local chamberFront = frame:PointToObjectSpace(sealSpot.CFrame.Position).Z + sealSpot.Size.Z / 2
	local mouthHalf = sealSpot.Size.X / 2
	local function sample(x: number, z: number)
		local position = frame * roblox.Vector3.new(x, -half.Y + 5, z)
		if solidAt(position, WALLS) then
			return
		end
		wallGaps += 1
	end
	-- Sides and back, 0.5 studs outside the chamber box.
	for z = math.floor(frontZ), math.floor(half.Z) do
		sample(half.X + 0.5, z)
		sample(-half.X - 0.5, z)
	end
	for x = math.floor(-half.X), math.floor(half.X) do
		sample(x, half.Z + 0.5)
	end
	-- The front wall, in front of the chamber, except the mouth.
	local frontWall = chamberFront - 8
	for x = math.floor(-half.X), math.floor(half.X) do
		if math.abs(x) > mouthHalf + 1 then
			sample(x, frontWall)
		else
			mouthSamples += 1
		end
	end
	-- Roof: 1 stud above the chamber's top, every 2 studs.
	for x = -half.X + 1, half.X - 1, 2 do
		for z = frontZ + 1, half.Z - 1, 2 do
			roofSamples += 1
			if
				not solidAt(
					frame * roblox.Vector3.new(x, half.Y + 1, z),
					{ GrottoRoof = true, GrottoLining = true, GrottoWall = true }
				)
			then
				roofHoles += 1
			end
		end
	end
end
check(
	"the grotto's walls are closed except the mouth",
	grotto ~= nil and wallGaps == 0 and mouthSamples > 0,
	`{wallGaps} gaps`
)
check(
	"the roof covers the chamber except one skylight (1-10% open)",
	roofSamples > 0 and roofHoles > 0 and roofHoles <= roofSamples * 0.1,
	`{roofHoles} of {roofSamples} samples open`
)

-- Nothing that collides stands in the mouth: a line down the middle of the opening, from the
-- apron to the chamber, at knee and head-and-camera height (cliff segments included).
local mouthBlocked = {}
if grotto and sealSpot and interior then
	local frame = interior.CFrame
	local apron = grotto:FindFirstChild("GrottoApron")
	local startZ = frame:PointToObjectSpace(apron.CFrame.Position).Z - apron.Size.Z / 2
	local endZ = -interior.Size.Z / 2 + 8
	for _, height in { 2, 12, 24 } do
		local z = startZ
		while z <= endZ do
			local position = frame * roblox.Vector3.new(0, -interior.Size.Y / 2 + height, z)
			for _, descendant in map:GetDescendants() do
				if descendant:IsA("BasePart") and descendant.CanCollide then
					local localPoint = descendant.CFrame:PointToObjectSpace(position)
					local half = descendant.Size / 2
					if
						math.abs(localPoint.X) <= half.X
						and math.abs(localPoint.Y) <= half.Y
						and math.abs(localPoint.Z) <= half.Z
					then
						mouthBlocked[descendant.Name] = true
					end
				end
			end
			z += 2
		end
	end
end
local blockers = {}
for name in mouthBlocked do
	table.insert(blockers, name)
end
check("no cliff segment or other solid part blocks the grotto mouth", #blockers == 0, table.concat(blockers, ", "))

-- A locked player at the plug is outside the zone: the plug's hub-side face (+1 stud) is
-- beyond the padded Thermal zone, so the server's Tide refusal is never the only wall.
if sealSpot then
	local front = sealSpot.CFrame * roblox.Vector3.new(0, 0, -sealSpot.Size.Z / 2 - 1)
	check("standing at the sealed mouth is outside the Thermal zone", not inThermal(front))
end

local panels = {}
for _, descendant in map.Vendors:GetDescendants() do
	if descendant.ClassName == "ProximityPrompt" then
		panels[descendant:GetAttribute("OpenPanel")] = true
	end
end
check("3 vendors open the Shop / Baits / Backpack panels", panels.Shop and panels.Baits and panels.Backpack)

-- Instance streaming (plan 3.5): what every client must always have, and what must
-- arrive whole.
local Persistent = roblox.Enum.ModelStreamingMode.Persistent
local Atomic = roblox.Enum.ModelStreamingMode.Atomic
local persistentPonds = true
for _, pond in ponds do
	persistentPonds = persistentPonds and pond.ClassName == "Model" and pond.ModelStreamingMode == Persistent
end
check("streaming: Pond1..6 are Persistent Models", persistentPonds)
check(
	"streaming: FishingZones and TravelPoints are Persistent Models",
	map.FishingZones.ClassName == "Model"
		and map.FishingZones.ModelStreamingMode == Persistent
		and map.TravelPoints.ClassName == "Model"
		and map.TravelPoints.ModelStreamingMode == Persistent
)
local atomicVendors = #map.Vendors:GetChildren() > 0
for _, vendor in map.Vendors:GetChildren() do
	atomicVendors = atomicVendors and vendor.ClassName == "Model" and vendor.ModelStreamingMode == Atomic
end
check("streaming: every Vendors.* model is Atomic", atomicVendors)
local persistentParts = 0
for _, container in { map.FishingZones, map.TravelPoints, table.unpack(ponds) } do
	for _, descendant in container:GetDescendants() do
		if descendant:IsA("BasePart") then
			persistentParts += 1
		end
	end
end
check("streaming: Persistent set stays small (<= 120 parts)", persistentParts <= 120, tostring(persistentParts))
print(`  info  Persistent parts: {persistentParts}`)

-- ApplyStreaming (the Edit-mode switch for an existing place) must run cleanly on a fresh
-- map and leave the authored modes alone.
run("tools/studio/ApplyStreaming.luau")
check(
	"ApplyStreaming: streaming on, target radius 512, modes intact",
	services.Workspace.StreamingEnabled == true
		and services.Workspace.StreamingTargetRadius == 512
		and map.FishingZones.ModelStreamingMode == Persistent
		and map.Vendors:GetChildren()[1].ModelStreamingMode == Atomic
)

local points = map.TravelPoints
check(
	"travel points Hub / Freshwater / Saltwater / Thermal exist",
	points:FindFirstChild("Hub") ~= nil
		and points:FindFirstChild("Freshwater") ~= nil
		and points:FindFirstChild("Saltwater") ~= nil
		and points:FindFirstChild("Thermal") ~= nil
)
local spawns = 0
for _, pond in ponds do
	if pond:FindFirstChild("Spawn") then
		spawns += 1
	end
end
check("every pond has a Spawn arrival marker", spawns == 6, tostring(spawns))

-- v6 ponds: the hole is dug at the largest (full Gold-slot) size; the client grows the
-- visible pond inside it (PondVisualController + Config/PondConfig Growth). -------------
do
	local Loader = require("../sim/loader")
	local PondConfig = Loader.Require(Loader.Shared.Config.PondConfig)
	local baseFootprint, baseDepth = PondConfig.GrowthTier(PondConfig.FreeSlots)
	local fullFootprint, fullDepth = PondConfig.GrowthTier(PondConfig.MaxGoldSlots)
	local _, maxDepth = PondConfig.GrowthTier(PondConfig.MaxSlots)
	print(
		`  info  pond tiers: {baseFootprint} x {baseDepth} at {PondConfig.FreeSlots} slots, {fullFootprint} x {fullDepth} at {PondConfig.MaxGoldSlots}, depth {maxDepth} at {PondConfig.MaxSlots}`
	)

	-- Plan-view footprint of an axis-aligned part: minX, maxX, minZ, maxZ.
	local function footprint(part): (number, number, number, number)
		local p, s = part.CFrame.Position, part.Size
		return p.X - s.X / 2, p.X + s.X / 2, p.Z - s.Z / 2, p.Z + s.Z / 2
	end
	local function containsXZ(part, x: number, z: number): boolean
		local x0, x1, z0, z1 = footprint(part)
		return x >= x0 and x <= x1 and z >= z0 and z <= z1
	end
	local terrainParts = {}
	for _, terrainPart in map:FindFirstChild("Terrain"):GetChildren() do
		if terrainPart:IsA("BasePart") then
			table.insert(terrainParts, terrainPart)
		end
	end
	local WALK_TOPS = { Grass = true, Sand = true, PondRim = true, Boardwalk = true }

	local volumes, visuals, sizes, open, lidded, tucked, dry = true, true, true, true, true, true, true
	local detail: { string } = {}
	for _, pond in ponds do
		local water = pond.Water
		local center = water.CFrame.Position
		local top = center.Y + water.Size.Y / 2
		-- 1. Water is the invisible maximum volume and matches Growth's top tiers.
		volumes = volumes
			and water.Transparency == 1
			and not water.CanCollide
			and not water.CanQuery
			and math.abs(top - -1.5) < 0.01 -- BuildGreybox WATER_TOP_Y (v5 surface height too)
			and math.abs(water.Size.X - fullFootprint) < 0.01
			and math.abs(water.Size.Z - fullFootprint) < 0.01
			and math.abs(water.Size.Y - maxDepth) < 0.01
		-- 2. The visible pond parts exist, never collide or take raycasts, and the server draws
		-- them at the base tier (so a client binding to them sees no jump).
		for _, name in { "WaterBody", "WaterTop", "Floor", "BankN", "BankS", "BankE", "BankW" } do
			local visual = pond:FindFirstChild(name)
			if not (visual and visual:IsA("BasePart") and not visual.CanCollide and not visual.CanQuery) then
				visuals = false
				table.insert(detail, `{pond.Name}.{name}`)
			end
		end
		local body = pond:FindFirstChild("WaterBody")
		if body then
			sizes = sizes
				and math.abs(body.Size.X - baseFootprint) < 0.01
				and math.abs(body.Size.Y - baseDepth) < 0.01
				and math.abs(body.CFrame.Position.Y + body.Size.Y / 2 - top) < 0.01
		end
		-- 3. Nothing roofs the water: no terrain tile overlaps its footprint.
		local wx0, wx1, wz0, wz1 = footprint(water)
		for _, tile in terrainParts do
			local x0, x1, z0, z1 = footprint(tile)
			if x0 < wx1 - 0.01 and x1 > wx0 + 0.01 and z0 < wz1 - 0.01 and z1 > wz0 + 0.01 then
				open = false
				table.insert(detail, `{pond.Name} water under {tile.Name}`)
				break
			end
		end
		-- 4. The lid closes the whole hole: every point near the pond is on a walkable tile
		-- or on the Cover (1-stud sampling, out to 6 studs past the lid).
		local cover = pond.Cover
		local reach = cover.Size.X / 2 + 6
		local near = {}
		for _, tile in terrainParts do
			if WALK_TOPS[tile.Name] then
				local x0, x1, z0, z1 = footprint(tile)
				if
					x1 > center.X - reach
					and x0 < center.X + reach
					and z1 > center.Z - reach
					and z0 < center.Z + reach
				then
					table.insert(near, tile)
				end
			end
		end
		local holes = 0
		for dx = -reach, reach do
			for dz = -reach, reach do
				local x, z = center.X + dx, center.Z + dz
				if not containsXZ(cover, x, z) then
					local covered = false
					for _, tile in near do
						if containsXZ(tile, x, z) then
							covered = true
							break
						end
					end
					if not covered and (x * x + z * z) ^ 0.5 < 230 then
						holes += 1
					end
				end
			end
		end
		if holes > 0 then
			lidded = false
			table.insert(detail, `{pond.Name}: {holes} open points round the lid`)
		end
		-- 5. The banks reach under the rim on every side (no gap at the hole's edge).
		local coverHalf = cover.Size.X / 2
		for _, name in { "BankN", "BankS", "BankE", "BankW" } do
			local bank = pond:FindFirstChild(name)
			if bank then
				local x0, x1, z0, z1 = footprint(bank)
				local reachOut = math.max(center.X - x0, x1 - center.X, center.Z - z0, z1 - center.Z)
				tucked = tucked and reachOut >= coverHalf
			end
		end
		-- 6. Gate posts, the feed node and the Spawn stand on ground, not on the lid.
		for _, child in pond:GetChildren() do
			if child.Name == "GatePost" or child.Name == "FeedNode" or child.Name == "Spawn" then
				local p = child.CFrame.Position
				if containsXZ(cover, p.X, p.Z) then
					dry = false
					table.insert(detail, `{pond.Name}.{child.Name} on the lid`)
				end
			end
		end
	end
	check("pond Water is the invisible max volume (Growth full footprint, max depth, surface y)", volumes)
	check("ponds carry WaterBody, WaterTop, Floor and 4 Banks (non-colliding, no raycasts)", visuals)
	check("the server draws each pond at the base tier (Growth at FreeSlots)", sizes)
	check("no terrain tile roofs any pond's max water", open)
	check("every pond hole is closed by its lid (no open gap round the rim)", lidded)
	check("the banks reach under the rim on every side", tucked)
	check("gate posts, feed nodes and spawns stand beside the hole, not on its lid", dry)
	if #detail > 0 then
		print(`  info  {table.concat(detail, "; ")}`)
	end
end

-- Layout v3 "The Basin": solid ground, one real drop (the Abyss), everything reachable ------
do
	-- Same numbers as BuildGreybox.luau.
	local ABYSS_X, ABYSS_Z, ABYSS_RAIL = 0, 115, 53.5
	local BASIN_RADIUS = 236
	local STEP = 2 -- walkability grid resolution
	local EXTENT = 340 -- past the basin: the Ember Grotto reaches r ~330
	local COUNT = EXTENT * 2 / STEP

	local function cellOf(x: number, z: number): (number, number)
		return math.floor((x + EXTENT) / STEP) + 1, math.floor((z + EXTENT) / STEP) + 1
	end

	-- 1. The Abyss is completely ringed by a barrier.
	local barriers = {}
	for _, descendant in map:GetDescendants() do
		if descendant.Name == "Barrier" then
			table.insert(barriers, descendant)
		end
	end
	local function behindBarrier(x: number, z: number): boolean
		local point = roblox.Vector3.new(x, 2, z)
		for _, barrier in barriers do
			local localPoint = barrier.CFrame:PointToObjectSpace(point)
			if
				math.abs(localPoint.X) <= barrier.Size.X / 2 + 1
				and math.abs(localPoint.Z) <= barrier.Size.Z / 2 + 1
			then
				return true
			end
		end
		return false
	end
	local ringGaps = 0
	for step = 0, 1439 do
		local a = math.rad(step / 4)
		if not behindBarrier(ABYSS_X + math.cos(a) * ABYSS_RAIL, ABYSS_Z + math.sin(a) * ABYSS_RAIL) then
			ringGaps += 1
		end
	end
	check(`the Abyss is fully ringed by a barrier ({#barriers} barrier pieces)`, ringGaps == 0, `{ringGaps} gaps`)

	-- 2. Walkability: rasterise every flat, solid surface at ground level. Parts may be
	-- turned (the Ember Grotto's floor is), so a cell counts when its centre is inside
	-- the part's footprint, tested in the part's own space.
	local walkable: { { boolean } } = {}
	local blocked: { { boolean } } = {}
	for j = 1, COUNT do
		walkable[j] = table.create(COUNT, false)
		blocked[j] = table.create(COUNT, false)
	end
	local function eachCellIn(part, visit: (number, number) -> ())
		local cframe, half = part.CFrame, part.Size / 2
		local reach = 0
		for _, axis in
			{ roblox.Vector3.new(half.X, 0, 0), roblox.Vector3.new(0, half.Y, 0), roblox.Vector3.new(0, 0, half.Z) }
		do
			local world = cframe:VectorToWorldSpace(axis)
			reach += math.sqrt(world.X * world.X + world.Z * world.Z)
		end
		local position = cframe.Position
		local i0, j0 = cellOf(position.X - reach, position.Z - reach)
		local i1, j1 = cellOf(position.X + reach, position.Z + reach)
		for j = math.max(j0, 1), math.min(j1, COUNT) do
			for i = math.max(i0, 1), math.min(i1, COUNT) do
				local x, z = -EXTENT + (i - 0.5) * STEP, -EXTENT + (j - 0.5) * STEP
				local localPoint = cframe:PointToObjectSpace(roblox.Vector3.new(x, position.Y, z))
				if
					math.abs(localPoint.X) <= half.X
					and math.abs(localPoint.Y) <= half.Y
					and math.abs(localPoint.Z) <= half.Z
				then
					visit(i, j)
				end
			end
		end
	end
	local SURFACES = {
		Grass = true,
		Sand = true,
		PondRim = true,
		Boardwalk = true,
		Cover = true,
		GrottoFloor = true,
		GrottoApron = true,
	}
	for _, descendant in map:GetDescendants() do
		if descendant:IsA("BasePart") and SURFACES[descendant.Name] and descendant.CanCollide then
			eachCellIn(descendant, function(i, j)
				walkable[j][i] = true
			end)
		end
	end
	-- Barriers block movement; mark every cell they pass through.
	for _, barrier in barriers do
		local half = barrier.Size.Z / 2
		local t = -half
		while t <= half do
			local world = barrier.CFrame * roblox.Vector3.new(0, 0, t)
			for dx = -1, 1 do
				for dz = -1, 1 do
					local i, j = cellOf(world.X + dx, world.Z + dz)
					if i >= 1 and i <= COUNT and j >= 1 and j <= COUNT then
						blocked[j][i] = true
					end
				end
			end
			t += 1
		end
	end
	-- Rock you cannot step over: the cliff ring and the grotto's walls, columns, chimney...
	-- anything colliding there that rises past step height (1.6) above the floor under it.
	local function rises(part): boolean
		local cframe, half = part.CFrame, part.Size / 2
		local up = 0
		for _, axis in
			{ roblox.Vector3.new(half.X, 0, 0), roblox.Vector3.new(0, half.Y, 0), roblox.Vector3.new(0, 0, half.Z) }
		do
			up += math.abs(cframe:VectorToWorldSpace(axis).Y)
		end
		local bottom, top = cframe.Position.Y - up, cframe.Position.Y + up
		return part.CanCollide and bottom <= 4 and top >= 1.9 and not SURFACES[part.Name]
	end
	local rock = {}
	for _, container in { map.Cliffs, map:FindFirstChild("EmberGrotto") } do
		for _, descendant in container:GetDescendants() do
			if descendant:IsA("BasePart") and rises(descendant) then
				table.insert(rock, descendant)
				eachCellIn(descendant, function(i, j)
					blocked[j][i] = true
				end)
			end
		end
	end

	-- Flood fill from the hub spawn over walkable, unblocked cells (no swimming, no jumping).
	-- `extra` marks more cells as blocked for one run (the sealed-mouth test below).
	local function flood(extra: { { boolean } }?): ({ { boolean } }, number, number)
		local reached: { { boolean } } = {}
		for j = 1, COUNT do
			reached[j] = table.create(COUNT, false)
		end
		local startI, startJ = cellOf(0, 10)
		local queue = { { startI, startJ } }
		reached[startJ][startI] = true
		local head = 1
		local count, insideRail = 0, 0
		while head <= #queue do
			local i, j = queue[head][1], queue[head][2]
			head += 1
			count += 1
			local x, z = -EXTENT + (i - 0.5) * STEP, -EXTENT + (j - 0.5) * STEP
			if math.sqrt((x - ABYSS_X) ^ 2 + (z - ABYSS_Z) ^ 2) < ABYSS_RAIL - 2 then
				insideRail += 1
			end
			for _, offset in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local ni, nj = i + offset[1], j + offset[2]
				if ni >= 1 and ni <= COUNT and nj >= 1 and nj <= COUNT then
					if
						walkable[nj][ni]
						and not blocked[nj][ni]
						and not (extra and extra[nj][ni])
						and not reached[nj][ni]
					then
						reached[nj][ni] = true
						table.insert(queue, { ni, nj })
					end
				end
			end
		end
		return reached, count, insideRail
	end
	local reached, reachedCount, insideRail = flood(nil)
	check("no walkable ground is reachable inside the Abyss railing", insideRail == 0, `{insideRail} cells`)

	local function canReach(position, cells: { { boolean } }?): boolean
		local grid = cells or reached
		local i, j = cellOf(position.X, position.Z)
		return i >= 1 and i <= COUNT and j >= 1 and j <= COUNT and grid[j][i]
	end
	local unreachable: { string } = {}
	for _, pond in ponds do
		if not canReach(pond.Spawn.CFrame.Position) then
			table.insert(unreachable, pond.Name .. " spawn")
		end
		if
			not canReach(pond.FeedNode.CFrame.Position + roblox.Vector3.new(0, 0, 0))
			and not canReach(pond.Spawn.CFrame.Position)
		then
			table.insert(unreachable, pond.Name .. " feed node")
		end
	end
	for _, point in map.TravelPoints:GetChildren() do
		if not canReach(point.CFrame.Position) then
			table.insert(unreachable, "travel point " .. point.Name)
		end
	end
	for _, vendorModel in map.Vendors:GetChildren() do
		if not canReach(vendorModel.Prompt.CFrame.Position) then
			table.insert(unreachable, vendorModel.Name)
		end
	end
	check(
		`every pond, vendor and travel point can be walked to from the hub on dry ground ({reachedCount} cells reachable)`,
		#unreachable == 0,
		table.concat(unreachable, ", ")
	)

	-- The Ember Grotto: walkable from the hub through the mouth, and only through the mouth
	-- (seal the mouth and the chamber is cut off), with dry casting spots next to every
	-- vent pool inside the Thermal zone (as the server pads it).
	local thermalPoint = map.TravelPoints:FindFirstChild("Thermal")
	check(
		"the Ember Grotto is walkable from the hub (Thermal travel point reached)",
		thermalPoint ~= nil and canReach(thermalPoint.CFrame.Position)
	)
	if sealSpot and thermalPoint then
		local sealed: { { boolean } } = {}
		for j = 1, COUNT do
			sealed[j] = table.create(COUNT, false)
		end
		eachCellIn(sealSpot, function(i, j)
			sealed[j][i] = true
		end)
		local sealedReach = flood(sealed)
		check(
			"the mouth is the only way in (sealing it cuts the chamber off from the hub)",
			not canReach(thermalPoint.CFrame.Position, sealedReach)
		)
	end
	local thinPools = {}
	for index, water in grottoWater do
		local center = water.CFrame.Position
		local radius = water.Size.Y / 2 -- discs: Y is the diameter
		local spots = 0
		for j = 1, COUNT do
			for i = 1, COUNT do
				if reached[j][i] then
					local x, z = -EXTENT + (i - 0.5) * STEP, -EXTENT + (j - 0.5) * STEP
					local gap = math.sqrt((x - center.X) ^ 2 + (z - center.Z) ^ 2) - radius
					if gap > 0 and gap <= 8 and inThermal(roblox.Vector3.new(x, 3, z)) then
						spots += 1
					end
				end
			end
		end
		if spots < 20 then
			table.insert(thinPools, `pool {index}: {spots} cells`)
		end
	end
	check(
		"every vent pool has 20+ walkable casting cells within 8 studs, inside the Thermal zone",
		#grottoWater > 0 and #thinPools == 0,
		table.concat(thinPools, ", ")
	)
	check(
		"the Thermal travel point lands inside the Thermal zone",
		thermalPoint ~= nil and inThermal(thermalPoint.CFrame.Position + roblox.Vector3.new(0, 3, 0))
	)
	if thermalPoint and interior then
		local at = interior.CFrame:PointToObjectSpace(thermalPoint.CFrame.Position)
		check(
			"the Thermal travel point is inside the grotto's Interior volume (cave grade on arrival)",
			math.abs(at.X) <= interior.Size.X / 2 and math.abs(at.Z) <= interior.Size.Z / 2
		)
	end

	-- 3. Fishing spots: each zone must have fishable (non-colliding, queryable) water nearby.
	local fishable = {}
	for _, descendant in map:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and descendant.Name == "Water"
			and not descendant.CanCollide
			and descendant.CanQuery
		then
			table.insert(fishable, descendant)
		end
	end
	check("there is fishable water for the bobber to land on", #fishable > 10, tostring(#fishable))

	-- 4. The cliff ring closes the basin. Where the Ember Grotto replaces cliff segments, a
	-- point counts as closed when it is inside the grotto's shell or chamber: the shell's own
	-- closure (walls everywhere but the mouth) is checked above.
	local cliffParts = {}
	for _, descendant in map.Cliffs:GetChildren() do
		if descendant.Name == "Cliff" then
			table.insert(cliffParts, descendant)
		end
	end
	local enclosing = table.clone(cliffParts)
	if grotto then
		for _, descendant in grotto:GetChildren() do
			if descendant.Name == "GrottoWall" or descendant.Name == "Interior" then
				table.insert(enclosing, descendant)
			end
		end
	end
	local open = 0
	for degrees = 0, 359 do
		local a = math.rad(degrees)
		local point = roblox.Vector3.new(math.cos(a) * (BASIN_RADIUS + 8), 10, math.sin(a) * (BASIN_RADIUS + 8))
		local inside = false
		for _, wall in enclosing do
			local localPoint =
				wall.CFrame:PointToObjectSpace(roblox.Vector3.new(point.X, wall.CFrame.Position.Y, point.Z))
			if math.abs(localPoint.X) <= wall.Size.X / 2 and math.abs(localPoint.Z) <= wall.Size.Z / 2 then
				inside = true
				break
			end
		end
		if not inside then
			open += 1
		end
	end
	check(
		`cliff walls (and the grotto shell) enclose the whole basin ({#cliffParts} segments)`,
		open == 0,
		`{open} degrees open`
	)
end

local unanchored = 0
for _, descendant in map:GetDescendants() do
	if descendant:IsA("BasePart") and not descendant.Anchored then
		unanchored += 1
	end
end
check("every map part is anchored", unanchored == 0, tostring(unanchored))

-- Abyssal Angler ------------------------------------------------------------------------
run("tools/studio/BuildAbyssalAngler.luau")
run("tools/studio/BuildAbyssalAngler.luau")

local saltwater = services.ReplicatedStorage.Assets.Creatures.Saltwater
check("exactly one AbyssalAngler under Assets/Creatures/Saltwater", #saltwater:GetChildren() == 1)
local angler = saltwater.AbyssalAngler
local root = angler.PrimaryPart
check(
	"PrimaryPart is RootPart with an AuraAttachment",
	root ~= nil and root.Name == "RootPart" and root:FindFirstChild("AuraAttachment") ~= nil
)

local expected = { "Body", "Head", "Jaw", "Tail", "TailFin", "LeftFin", "RightFin", "DorsalFin", "Lure" }
local motors = {}
for _, descendant in angler:GetDescendants() do
	if descendant.ClassName == "Motor6D" then
		motors[descendant.Name] = descendant
	end
end
for _, name in expected do
	local motor = motors[name]
	local bone = angler:FindFirstChild(name)
	local wired = motor ~= nil and bone ~= nil and motor.Part1 == bone and motor.Part0 ~= nil
	-- C0/C1 must describe the same world pivot, or the rig would snap when simulated.
	local aligned = false
	if wired then
		local pivot0 = motor.Part0.CFrame * motor.C0
		local pivot1 = motor.Part1.CFrame * motor.C1
		aligned = (pivot0.Position - pivot1.Position).Magnitude < 1e-3
	end
	check(`Motor6D "{name}" joins a bone part with matching pivots`, wired and aligned)
end

local minZ, maxZ, anchored, colliding = math.huge, -math.huge, 0, 0
for _, descendant in angler:GetDescendants() do
	if descendant:IsA("BasePart") then
		if descendant ~= root then
			minZ = math.min(minZ, descendant.CFrame.Position.Z - descendant.Size.Z / 2)
			maxZ = math.max(maxZ, descendant.CFrame.Position.Z + descendant.Size.Z / 2)
		end
		if descendant.Anchored then
			anchored += 1
		end
		if descendant.CanCollide then
			colliding += 1
		end
	end
end
check("only RootPart is anchored and nothing collides", anchored == 1 and colliding == 0)
print(string.format("  info  angler length %.2f studs (Creatures.luau length = 8.0)", maxZ - minZ))
check("model length matches the configured species length", math.abs((maxZ - minZ) - 8.0) < 0.75)

-- Full roster (BuildCreatures) -------------------------------------------------------------------
run("tools/studio/BuildCreatures.luau")
run("tools/studio/BuildCreatures.luau")

-- Expected species + lengths come straight from the game config.
local configSource = fs.readFile("src/shared/Config/Creatures.luau")
local REQUIRED_BONES = { "Body", "Head", "Tail", "LeftFin", "RightFin", "DorsalFin" }
local rosterCount = 0
for id, biome, lengthText in string.gmatch(configSource, 'id = "(%w+)",.-biome = "(%w+)",.-length = ([%d%.]+)') do
	rosterCount += 1
	local expectedLength = tonumber(lengthText) :: number
	local folder = services.ReplicatedStorage.Assets.Creatures:FindFirstChild(biome)
	local model = folder and folder:FindFirstChild(id)
	if not model then
		check(`{id}: authored model exists under Assets/Creatures/{biome}`, false)
		continue
	end

	local problems = {}
	local modelRoot = model.PrimaryPart
	if not modelRoot or modelRoot.Name ~= "RootPart" or not modelRoot:FindFirstChild("AuraAttachment") then
		table.insert(problems, "RootPart/AuraAttachment")
	end
	local modelMotors = {}
	for _, descendant in model:GetDescendants() do
		if descendant.ClassName == "Motor6D" then
			modelMotors[descendant.Name] = descendant
			local pivot0 = descendant.Part0.CFrame * descendant.C0
			local pivot1 = descendant.Part1.CFrame * descendant.C1
			if (pivot0.Position - pivot1.Position).Magnitude > 1e-3 or descendant.Part1.Name ~= descendant.Name then
				table.insert(problems, "joint " .. descendant.Name)
			end
		end
	end
	for _, bone in REQUIRED_BONES do
		if not model:FindFirstChild(bone) or not modelMotors[bone] then
			table.insert(problems, "missing " .. bone)
		end
	end
	local lo, hi, anchoredParts, collidingParts, partTotal = math.huge, -math.huge, 0, 0, 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			partTotal += 1
			if descendant ~= modelRoot then
				lo = math.min(lo, descendant.CFrame.Position.Z - descendant.Size.Z / 2)
				hi = math.max(hi, descendant.CFrame.Position.Z + descendant.Size.Z / 2)
			end
			anchoredParts += if descendant.Anchored then 1 else 0
			collidingParts += if descendant.CanCollide then 1 else 0
		end
	end
	if anchoredParts ~= 1 or collidingParts ~= 0 then
		table.insert(problems, "anchoring/collision")
	end
	if math.abs((hi - lo) - expectedLength) > expectedLength * 0.1 then
		table.insert(problems, string.format("length %.2f vs config %.2f", hi - lo, expectedLength))
	end
	check(
		string.format("%-19s rig ok (%d parts, %.2f studs long)", id, partTotal, hi - lo),
		#problems == 0,
		table.concat(problems, ", ")
	)
end
-- Every species entry in the config was parsed above (so none slipped past the model
-- checks); the roster size itself comes from the config, not from this file.
local _, declared = string.gsub(configSource, '\n\t\tid = "%w+",', "")
check(
	`all {declared} species in Creatures.luau were checked for an authored model`,
	rosterCount == declared and rosterCount > 0,
	`{rosterCount} parsed`
)

print(if failures == 0 then "\nBuild scripts passed the dry run." else `\n{failures} dry-run check(s) FAILED.`)
if failures > 0 then
	error("dry run failed")
end
