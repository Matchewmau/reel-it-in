--[[
	VoxelMorph creature builder: designs, models and rigs for the roster.

	HOW TO RUN (edit mode): pass this file to the Studio MCP `execute_luau` tool,
	or paste it into the Command Bar. It creates no scripts. Output:

	  ReplicatedStorage/Assets/Creatures/<Biome>/<SpeciesId>   (Model, one per species)

	Every model follows the rig standard in CLAUDE.md / GDD section 6:
	  RootPart (anchored, invisible, AuraAttachment) -> Body -> Head [-> Jaw]
	                                                  Body -> Tail [-> Tail2 -> Tail3] -> TailFin
	                                                  Body -> LeftFin, RightFin, DorsalFin
	  * faces -Z, one Motor6D per bone named after its Part1, pivot at the hinge
	  * decorative voxels are children of their bone, joined by WeldConstraints

	HOW A CREATURE IS DESIGNED
	  Each species is a `fish{...}` spec: proportions for the standard bones plus
	  `extras`, lists of voxels that give it its silhouette (snout, gills, horns,
	  spikes, markings). Designs are authored in arbitrary "design units"; the
	  builder scales the finished model so its nose-to-tail length equals
	  `length`, which must match the species' `length` in Creatures.luau.

	  Voxel tuple: { sizeX, sizeY, sizeZ,  x, y, z,  colorKey, flags }
	    position is relative to the centre of the bone it is listed under
	    flags: "m" also add a copy mirrored across X   "n" Neon (authored glow)
	  Colour keys: P/S/A = the species palette from Creatures.luau
	               (primary / secondary / accent); K black, W white, T tooth;
	               anything else is defined in the spec's `colors`.

	The Abyssal Angler keeps its own hand-built script (BuildAbyssalAngler.luau).
	Models this script did not generate are never overwritten.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GENERATOR = "BuildCreatures"
local V = Vector3.new
local rgb = Color3.fromRGB

local SHARED_COLORS = {
	K = rgb(18, 18, 24),
	W = rgb(250, 250, 255),
	T = rgb(240, 226, 170),
}

-- Rig intermediate representation ------------------------------------------------------

local function newRig(spec)
	local rig = { spec = spec, bones = {}, order = {} }
	function rig.bone(name, parent, pivot, size, pos, color)
		local bone = { name = name, parent = parent, pivot = pivot, size = size, pos = pos, color = color, voxels = {} }
		rig.bones[name] = bone
		table.insert(rig.order, bone)
		return bone
	end
	return rig
end

-- Adds voxel tuples to a bone. `flipX` negates X (used to mirror fin extras).
local function addVoxels(bone, list, flipX)
	if not bone or not list then
		return
	end
	for _, v in list do
		local flags = v[8] or ""
		local x = if flipX then -v[4] else v[4]
		local size = V(v[1], v[2], v[3])
		local neon = string.find(flags, "n") ~= nil
		table.insert(bone.voxels, { size = size, pos = bone.pos + V(x, v[5], v[6]), color = v[7], neon = neon })
		if string.find(flags, "m") then
			table.insert(bone.voxels, { size = size, pos = bone.pos + V(-x, v[5], v[6]), color = v[7], neon = neon })
		end
	end
end

-- The standard fish template ---------------------------------------------------------------

local function fish(spec)
	local rig = newRig(spec)
	local bw, bh, bl = spec.body[1], spec.body[2], spec.body[3]
	local thin = spec.thin or math.max(0.3, bw * 0.1)
	local finColor = spec.finColor or "A"

	-- Body
	local body = rig.bone("Body", "RootPart", V(0, 0, 0), V(bw, bh, bl), V(0, 0, 0), spec.bodyColor or "P")
	if spec.belly ~= false then
		addVoxels(body, { { bw * 0.86, bh * 0.28, bl * 0.94, 0, -bh * 0.4, 0, spec.bellyColor or "S" } })
	end

	-- Head (+ optional hinged jaw)
	local hw, hh, hl = spec.head[1], spec.head[2], spec.head[3]
	local hy = spec.headY or 0
	local head =
		rig.bone("Head", "Body", V(0, hy, -bl / 2), V(hw, hh, hl), V(0, hy, -bl / 2 - hl / 2), spec.headColor or "P")
	local eye = spec.eye
	if eye ~= false then
		eye = eye or {}
		local size = eye[1] or hh * 0.28
		local ey, ez = eye[2] or hh * 0.12, eye[3] or -hl * 0.15
		if eye.color then
			addVoxels(head, { { 0.25, size, size, hw / 2 + 0.05, ey, ez, eye.color, if eye.neon then "mn" else "m" } })
		else
			addVoxels(head, {
				{ 0.2, size, size, hw / 2 + 0.02, ey, ez, "W", "m" },
				{ 0.22, size * 0.55, size * 0.55, hw / 2 + 0.06, ey, ez - size * 0.1, "K", "m" },
			})
		end
	end
	if spec.jaw then
		local jh, jl = spec.jaw[1], spec.jaw[2]
		local jw = spec.jawWidth or hw * 0.94
		local jy = hy - hh / 2 - jh / 2 + (spec.jawOverlap or 0.25)
		local jz = -bl / 2 - jl / 2 - (spec.jawShift or 0)
		rig.bone("Jaw", "Head", V(0, jy + jh / 2, -bl / 2), V(jw, jh, jl), V(0, jy, jz), spec.jawColor or "S")
	end

	-- Tail chain: Tail, Tail2, Tail3...
	local tw, th, tl = spec.tail[1], spec.tail[2], spec.tail[3]
	local segments = spec.tailSegments or 1
	local taper = spec.taper or 0.8
	local z = bl / 2
	local previous = "Body"
	for index = 1, segments do
		local name = if index == 1 then "Tail" else "Tail" .. index
		local factor = taper ^ (index - 1)
		rig.bone(
			name,
			previous,
			V(0, 0, z),
			V(tw * factor, th * factor, tl),
			V(0, 0, z + tl / 2),
			spec.tailColor or "P"
		)
		z += tl
		previous = name
	end

	-- Tail fin: "fork" (two lobes), "round" (single paddle) or "fluke" (horizontal, whale-like)
	if spec.tailFin then
		local fh, fl = spec.tailFin[1], spec.tailFin[2]
		local style = spec.tailStyle or "fork"
		local tailFinColor = spec.tailFinColor or finColor
		if style == "fluke" then
			local bone = rig.bone(
				"TailFin",
				previous,
				V(0, 0, z),
				V(fh * 0.45, thin, fl * 0.5),
				V(0, 0, z + fl * 0.25),
				tailFinColor
			)
			addVoxels(bone, { { fh * 0.34, thin, fl * 0.65, fh * 0.36, 0, fl * 0.45, tailFinColor, "m" } })
		elseif style == "round" then
			local bone =
				rig.bone("TailFin", previous, V(0, 0, z), V(thin, fh, fl * 0.7), V(0, 0, z + fl * 0.35), tailFinColor)
			addVoxels(bone, { { thin, fh * 0.62, fl * 0.3, 0, 0, fl * 0.5, tailFinColor } })
		else
			local bone = rig.bone(
				"TailFin",
				previous,
				V(0, 0, z),
				V(thin, fh * 0.5, fl * 0.5),
				V(0, 0, z + fl * 0.25),
				tailFinColor
			)
			addVoxels(bone, {
				{ thin, fh * 0.3, fl * 0.62, 0, fh * 0.36, fl * 0.44, tailFinColor },
				{ thin, fh * 0.3, fl * 0.62, 0, -fh * 0.36, fl * 0.44, tailFinColor },
			})
		end
	end

	-- Dorsal fin
	local dh, dl, dz = spec.dorsal[1], spec.dorsal[2], spec.dorsal[3]
	rig.bone(
		"DorsalFin",
		"Body",
		V(0, bh / 2, dz),
		V(thin, dh, dl),
		V(0, bh / 2 + dh / 2, dz),
		spec.dorsalColor or finColor
	)

	-- Pectoral fins (wings / legs for some species)
	local pl, pw, pz, py = spec.pectoral[1], spec.pectoral[2], spec.pectoral[3], spec.pectoral[4]
	local pt = spec.finThick or thin
	local px = bw / 2 + pl / 2
	local left = rig.bone("LeftFin", "Body", V(-bw / 2, py, pz), V(pl, pt, pw), V(-px, py, pz), finColor)
	local right = rig.bone("RightFin", "Body", V(bw / 2, py, pz), V(pl, pt, pw), V(px, py, pz), finColor)
	addVoxels(left, spec.finExtras, false)
	addVoxels(right, spec.finExtras, true)

	for boneName, list in spec.extras or {} do
		assert(rig.bones[boneName], `{spec.id}: extras reference missing bone {boneName}`)
		addVoxels(rig.bones[boneName], list, false)
	end
	return rig
end

-- The upright template (Aura Farmer, the Freshwater Secret) ---------------------------------
-- A fish balanced on its tail: the body stands along +Y, the tail runs DOWN from it and the
-- tail fin lies flat underneath as a pedestal. Bone names, parents and the one-Motor6D-per-bone
-- rule are the standard ones, so CreatureModel's swim animation drives it unchanged: Body and
-- Head yaw reads as a slow look-around and the pectoral flap as relaxed arms. As for every rig,
-- `length` is the nose-to-tail (Z) extent (here the aura ring); the height comes on top.
--   body / head / tail / tailFin = { width, height, depth }
--   dorsal = { height, depth, centreY } on the back (+Z)
--   pectoral = { length, thickness, depth, y, z }
local function upright(spec)
	local rig = newRig(spec)
	local bw, bh, bd = spec.body[1], spec.body[2], spec.body[3]
	local base = spec.baseY or 1
	local top = base + bh
	local thin = spec.thin or 0.4
	local finColor = spec.finColor or "A"

	rig.bone("Body", "RootPart", V(0, base, 0), V(bw, bh, bd), V(0, base + bh / 2, 0), spec.bodyColor or "P")
	local hw, hh, hd = spec.head[1], spec.head[2], spec.head[3]
	local hz = spec.headZ or 0
	rig.bone("Head", "Body", V(0, top, hz), V(hw, hh, hd), V(0, top + hh / 2, hz), spec.headColor or "P")
	local tw, th, td = spec.tail[1], spec.tail[2], spec.tail[3]
	rig.bone("Tail", "Body", V(0, base, 0), V(tw, th, td), V(0, base - th / 2, 0), spec.tailColor or "P")
	local fw, fh, fd = spec.tailFin[1], spec.tailFin[2], spec.tailFin[3]
	local foot = base - th
	rig.bone(
		"TailFin",
		"Tail",
		V(0, foot, 0),
		V(fw, fh, fd),
		V(0, foot - fh / 2, spec.tailFinZ or 0),
		spec.tailFinColor or finColor
	)
	local dh, dd, dy = spec.dorsal[1], spec.dorsal[2], spec.dorsal[3]
	rig.bone(
		"DorsalFin",
		"Body",
		V(0, dy, bd / 2),
		V(thin, dh, dd),
		V(0, dy, bd / 2 + dd / 2),
		spec.dorsalColor or finColor
	)
	local pl, pt, pd, py, pz = spec.pectoral[1], spec.pectoral[2], spec.pectoral[3], spec.pectoral[4], spec.pectoral[5]
	local left = rig.bone("LeftFin", "Body", V(-bw / 2, py, pz), V(pl, pt, pd), V(-bw / 2 - pl / 2, py, pz), finColor)
	local right = rig.bone("RightFin", "Body", V(bw / 2, py, pz), V(pl, pt, pd), V(bw / 2 + pl / 2, py, pz), finColor)
	addVoxels(left, spec.finExtras, false)
	addVoxels(right, spec.finExtras, true)

	for boneName, list in spec.extras or {} do
		assert(rig.bones[boneName], `{spec.id}: extras reference missing bone {boneName}`)
		addVoxels(rig.bones[boneName], list, false)
	end
	return rig
end

-- Species designs ----------------------------------------------------------------------------

local SPECIES = {
	-- FRESHWATER -------------------------------------------------------------------------------
	fish({
		-- Slim silver darter with a dark lateral stripe.
		id = "RiverMinnow",
		biome = "Freshwater",
		length = 1.6,
		colors = { P = rgb(160, 178, 190), S = rgb(226, 232, 236), A = rgb(90, 120, 140) },
		body = { 2, 2.8, 6 },
		head = { 1.8, 2.4, 2.2 },
		tail = { 1.3, 1.8, 2 },
		tailFin = { 3.2, 1.8 },
		dorsal = { 1.1, 2, 0.4 },
		pectoral = { 1.2, 1, -1.8, -0.7 },
		eye = { 0.75, 0.3, -0.3 },
		extras = {
			Body = { { 0.15, 0.5, 5.2, 1.0, 0.35, 0, "A", "m" } },
			Head = { { 1.3, 1.4, 0.6, 0, -0.2, -1.4, "S" } },
		},
	}),
	fish({
		-- White koi with orange saddles, black spots and little barbels.
		id = "SpottedKoi",
		biome = "Freshwater",
		length = 2.6,
		colors = { P = rgb(255, 132, 38), S = rgb(250, 246, 240), A = rgb(30, 30, 34) },
		body = { 3, 3.4, 6.4 },
		bodyColor = "S",
		headColor = "S",
		tailColor = "S",
		belly = false,
		finColor = "P",
		head = { 2.8, 3, 2.6 },
		tail = { 1.9, 2.3, 2.4 },
		tailFin = { 4.6, 2.8 },
		dorsal = { 1.2, 3.6, 0 },
		pectoral = { 1.8, 1.5, -2, -1 },
		extras = {
			Head = {
				{ 2.2, 0.5, 2, 0, 1.45, 0.1, "P" },
				{ 0.25, 0.25, 0.9, 0.9, -1.2, -1.5, "P", "m" },
			},
			Body = {
				{ 3.3, 1.5, 2.2, 0, 1.1, -1.6, "P" },
				{ 3.3, 1.3, 1.8, 0, 1.2, 1.7, "P" },
				{ 0.2, 1.4, 1.4, 1.55, -0.2, 0.3, "P", "m" },
				{ 0.2, 0.6, 0.6, 1.72, 0.9, -1.2, "K", "m" },
				{ 0.2, 0.5, 0.5, 1.55, -0.6, 2, "K", "m" },
				{ 0.7, 0.2, 0.7, 0.5, 1.92, -1.6, "K" },
				{ 0.6, 0.2, 0.6, -0.4, 1.92, 1.9, "K" },
			},
			Tail = { { 2.1, 2.5, 0.8, 0, 0, 0.3, "P" } },
		},
	}),
	fish({
		-- Long armoured body and a toothy, crocodile-like snout.
		id = "AlligatorGar",
		biome = "Freshwater",
		length = 5.2,
		colors = { P = rgb(92, 110, 72), S = rgb(196, 190, 150), A = rgb(52, 62, 44) },
		body = { 2.6, 2.6, 9 },
		head = { 2.4, 2.2, 2.4 },
		jaw = { 0.6, 6.2 },
		jawWidth = 1.5,
		tail = { 1.9, 2, 2.6 },
		tailFin = { 3.4, 2.2 },
		tailStyle = "round",
		dorsal = { 1.1, 1.8, 3.4 },
		pectoral = { 1.4, 1.1, -3.4, -1 },
		eye = { 0.55, 0.45, 0.2 },
		extras = {
			Head = {
				{ 1.5, 0.8, 4, 0, -0.35, -3.2, "P" },
				{ 1.5, 0.4, 0.6, 0, 0.25, -4.9, "A" },
				{ 0.18, 0.45, 0.18, 0.6, -0.95, -2, "T", "m" },
				{ 0.18, 0.45, 0.18, 0.6, -0.95, -3, "T", "m" },
				{ 0.18, 0.45, 0.18, 0.6, -0.95, -4, "T", "m" },
				{ 0.18, 0.45, 0.18, 0.6, -0.95, -5, "T", "m" },
			},
			Jaw = {
				{ 0.18, 0.4, 0.18, 0.55, 0.5, -2.6, "T", "m" },
				{ 0.18, 0.4, 0.18, 0.55, 0.5, -1.6, "T", "m" },
				{ 0.18, 0.4, 0.18, 0.55, 0.5, -0.6, "T", "m" },
				{ 0.18, 0.4, 0.18, 0.55, 0.5, 0.4, "T", "m" },
			},
			Body = {
				{ 1.6, 0.35, 1.4, 0, 1.45, -3, "A" },
				{ 1.6, 0.35, 1.4, 0, 1.45, -1, "A" },
				{ 1.6, 0.35, 1.4, 0, 1.45, 1, "A" },
				{ 1.6, 0.35, 1.4, 0, 1.45, 3, "A" },
				{ 0.15, 0.8, 7.6, 1.32, 0.2, 0, "A", "m" },
			},
		},
	}),
	fish({
		-- Wide-headed pink walker with feathery gills and glowing crystal growths.
		id = "CrystalAxolotl",
		biome = "Freshwater",
		length = 2.8,
		colors = { P = rgb(255, 170, 210), S = rgb(255, 224, 240), A = rgb(120, 230, 255), D = rgb(235, 110, 170) },
		body = { 3, 2.4, 5 },
		head = { 4.2, 2.6, 3 },
		tail = { 1.6, 2.2, 2.6 },
		tailSegments = 2,
		tailFin = { 3, 2.4 },
		tailStyle = "round",
		tailFinColor = "S",
		dorsal = { 0.9, 5.5, 1.2 },
		dorsalColor = "A",
		finColor = "P",
		finThick = 0.7,
		pectoral = { 1.6, 0.8, -1.5, -1 },
		eye = { 0.5, 0.4, -0.9, color = "K" },
		extras = {
			Head = {
				{ 1.4, 0.4, 0.4, 2.7, 1.0, 0.5, "D", "m" },
				{ 1.6, 0.4, 0.4, 2.8, 0.2, 0.8, "D", "m" },
				{ 1.4, 0.4, 0.4, 2.7, -0.6, 0.5, "D", "m" },
				{ 0.4, 0.5, 0.5, 3.5, 1.0, 0.5, "A", "mn" },
				{ 0.4, 0.5, 0.5, 3.7, 0.2, 0.8, "A", "mn" },
				{ 0.4, 0.5, 0.5, 3.5, -0.6, 0.5, "A", "mn" },
				{ 2.4, 0.2, 0.2, 0, -0.6, -1.52, "D" },
			},
			Body = {
				{ 1.5, 0.7, 0.8, 2.1, -1, 1.6, "P", "m" },
				{ 0.5, 0.6, 0.5, 0.9, 1.4, -0.8, "A", "mn" },
				{ 0.6, 0.9, 0.6, 0, 1.5, -1.9, "A", "n" },
			},
		},
	}),
	fish({
		-- Broad storm-grey bruiser: flat head, long barbels, lightning down its flanks.
		id = "ThunderheadCatfish",
		biome = "Freshwater",
		length = 6.0,
		colors = { P = rgb(70, 78, 96), S = rgb(150, 160, 180), A = rgb(255, 240, 110), D = rgb(46, 52, 68) },
		body = { 4, 3.4, 7 },
		head = { 5, 2.8, 3.2 },
		headY = -0.2,
		jaw = { 0.7, 3.4 },
		tail = { 2.6, 2.8, 3 },
		tailFin = { 4.8, 2.6 },
		dorsal = { 2.8, 2.4, -0.6 },
		finColor = "D",
		pectoral = { 2.2, 1.8, -2.4, -1.2 },
		eye = { 0.6, 0.7, -0.6, color = "A", neon = true },
		extras = {
			Head = {
				{ 2.6, 0.28, 0.28, 3.6, -1.0, -1.2, "S", "m" },
				{ 0.28, 0.28, 2.2, 4.8, -1.0, -0.2, "S", "m" },
				{ 0.25, 1.2, 0.25, 0.9, -2.2, -1.2, "S", "m" },
				{ 4.2, 0.4, 2.4, 0, 1.5, 0.2, "D" },
			},
			Body = {
				{ 0.2, 0.5, 1.6, 2.05, 0.8, -1.8, "A", "mn" },
				{ 0.2, 1.2, 0.5, 2.05, 0.3, -0.9, "A", "mn" },
				{ 0.2, 0.5, 1.6, 2.05, -0.2, 0, "A", "mn" },
				{ 0.2, 1.0, 0.5, 2.05, -0.6, 0.9, "A", "mn" },
				{ 2.8, 0.4, 6, 0, 1.85, 0, "D" },
			},
			DorsalFin = { { 0.45, 0.8, 1.0, 0, 1.6, 0.4, "A", "n" } },
		},
	}),
	fish({
		-- Serpentine jade dragon: antlers, whiskers, a pale mane and gold rings.
		id = "JadeRiverDragon",
		biome = "Freshwater",
		length = 8.0,
		colors = { P = rgb(40, 170, 120), S = rgb(190, 240, 200), A = rgb(255, 208, 70), D = rgb(24, 110, 80) },
		body = { 3, 3, 6 },
		head = { 3.2, 2.8, 3.2 },
		jaw = { 0.7, 4.8 },
		jawWidth = 2.2,
		tail = { 2.7, 2.7, 5 },
		tailSegments = 3,
		taper = 0.82,
		tailFin = { 4, 3 },
		dorsal = { 1.4, 5.2, 0 },
		dorsalColor = "S",
		finColor = "A",
		finThick = 0.8,
		pectoral = { 1.6, 0.9, -1.8, -1.3 },
		eye = { 0.6, 0.6, -0.4, color = "A", neon = true },
		extras = {
			Head = {
				{ 2.3, 1.6, 1.8, 0, -0.3, -2.5, "P" },
				{ 0.4, 0.3, 0.3, 0.6, 0.6, -3.2, "D", "m" },
				{ 0.5, 1.4, 0.5, 1, 2, 0.8, "A", "m" },
				{ 0.5, 0.5, 1.8, 1, 2.6, 1.6, "A", "m" },
				{ 0.4, 0.9, 0.4, 1, 3.2, 2.2, "A", "m" },
				{ 2.2, 0.22, 0.22, 2.6, -0.5, -3, "A", "m" },
				{ 0.22, 0.22, 2, 3.6, -0.5, -2.1, "A", "m" },
				{ 3.4, 0.5, 1, 0, 1.5, -0.6, "D" },
			},
			Jaw = {
				{ 0.2, 0.4, 0.2, 0.8, 0.5, -1.8, "T", "m" },
				{ 0.2, 0.4, 0.2, 0.8, 0.5, -1.0, "T", "m" },
			},
			Body = { { 3.15, 3.15, 0.5, 0, 0, 2.4, "A" } },
			Tail = {
				{ 0.5, 1.0, 3.6, 0, 1.8, 0, "S" },
				{ 1.5, 0.8, 0.9, 2.0, -1.2, 1, "A", "m" },
			},
			Tail2 = {
				{ 0.4, 0.8, 3.4, 0, 1.5, 0, "S" },
				{ 2.4, 2.4, 0.4, 0, 0, 2, "A" },
			},
			Tail3 = { { 0.35, 0.6, 3, 0, 1.25, 0, "S" } },
		},
	}),
	-- Plan 3.2: second species per Freshwater tier.
	fish({
		-- Slender mottled bottom-dweller: eel-like body, long low dorsal, chin barbels.
		id = "ReedLoach",
		biome = "Freshwater",
		length = 1.9,
		colors = { P = rgb(132, 112, 70), S = rgb(214, 196, 150), A = rgb(70, 58, 36) },
		body = { 1.6, 1.8, 7 },
		head = { 1.5, 1.5, 1.8 },
		headY = -0.1,
		tail = { 1.3, 1.4, 2.4 },
		tailSegments = 2,
		taper = 0.8,
		tailFin = { 2.0, 1.4 },
		tailStyle = "round",
		dorsal = { 0.6, 4.5, 0.8 },
		pectoral = { 0.9, 0.8, -2.6, -0.6 },
		eye = { 0.45, 0.35, -0.3 },
		extras = {
			Head = {
				{ 0.15, 0.15, 0.9, 0.5, -0.6, -1.2, "A", "m" },
				{ 0.15, 0.15, 0.7, 0.25, -0.7, -1.2, "A", "m" },
			},
			Body = {
				{ 0.15, 0.5, 0.7, 0.82, 0.3, -2.2, "A", "m" },
				{ 0.15, 0.4, 0.6, 0.82, -0.1, -0.4, "A", "m" },
				{ 0.15, 0.5, 0.8, 0.82, 0.35, 1.4, "A", "m" },
				{ 0.15, 0.35, 0.5, 0.82, -0.2, 2.8, "A", "m" },
			},
			Tail = { { 0.12, 0.35, 1.0, 0.67, 0.2, 0, "A", "m" } },
		},
	}),
	fish({
		-- Tall golden disc: dark vertical bars, fiery spined crest and fins.
		id = "SunburstPerch",
		biome = "Freshwater",
		length = 2.2,
		colors = { P = rgb(240, 196, 60), S = rgb(255, 236, 170), A = rgb(222, 84, 40), D = rgb(60, 70, 40) },
		body = { 2.2, 4.4, 4.4 },
		head = { 2.0, 3.4, 1.8 },
		headY = -0.2,
		tail = { 1.2, 2.0, 1.2 },
		tailFin = { 3.8, 1.8 },
		dorsal = { 1.6, 3.6, -0.2 },
		finColor = "A",
		pectoral = { 1.1, 1.0, -0.8, -0.6 },
		eye = { 0.7, 0.5, -0.2 },
		extras = {
			Head = { { 1.0, 0.35, 0.3, 0, -0.6, -0.95, "K" } },
			Body = {
				{ 2.3, 3.6, 0.45, 0, 0.2, -1.2, "D" },
				{ 2.3, 3.8, 0.45, 0, 0.2, 0.1, "D" },
				{ 2.3, 3.4, 0.45, 0, 0.2, 1.4, "D" },
				{ 0.3, 1.2, 1.6, 0, -2.6, 1.0, "A" },
				{ 0.3, 0.9, 0.7, 0.5, -2.5, -1.2, "A", "m" },
			},
			DorsalFin = {
				{ 0.25, 0.8, 0.25, 0, 1.0, -1.3, "A" },
				{ 0.25, 0.9, 0.25, 0, 1.05, -0.2, "A" },
				{ 0.25, 0.8, 0.25, 0, 1.0, 0.9, "A" },
			},
		},
	}),
	fish({
		-- Armoured giant: shovel snout with barbels, rows of bony scutes, shark-like tail.
		id = "BrambleSturgeon",
		biome = "Freshwater",
		length = 6.2,
		colors = { P = rgb(96, 90, 80), S = rgb(214, 204, 180), A = rgb(236, 226, 196), D = rgb(60, 56, 50) },
		body = { 2.6, 2.4, 9 },
		head = { 2.2, 2.0, 2.2 },
		headY = -0.1,
		tail = { 1.8, 1.8, 2.6 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 3.6, 2.4 },
		dorsal = { 1.0, 1.4, 3.0 },
		finColor = "D",
		pectoral = { 1.6, 1.2, -3.2, -0.9 },
		eye = { 0.4, 0.4, 0.2 },
		extras = {
			Head = {
				{ 1.4, 0.6, 3.0, 0, -0.4, -2.4, "P" },
				{ 1.0, 0.4, 0.6, 0, -0.45, -4.1, "D" },
				{ 0.12, 0.5, 0.12, 0.25, -0.95, -2.6, "S", "m" },
				{ 0.12, 0.5, 0.12, 0.25, -0.95, -3.0, "S", "m" },
				{ 0.6, 0.3, 1.2, 0, 1.1, 0, "A" },
			},
			Body = {
				{ 0.5, 0.4, 0.6, 0, 1.35, -3.6, "A" },
				{ 0.5, 0.4, 0.6, 0, 1.35, -2.2, "A" },
				{ 0.5, 0.4, 0.6, 0, 1.35, -0.8, "A" },
				{ 0.5, 0.4, 0.6, 0, 1.35, 0.6, "A" },
				{ 0.5, 0.4, 0.6, 0, 1.35, 2.0, "A" },
				{ 0.3, 0.35, 0.6, 1.35, 0.3, -3.4, "A", "m" },
				{ 0.3, 0.35, 0.6, 1.35, 0.3, -1.8, "A", "m" },
				{ 0.3, 0.35, 0.6, 1.35, 0.3, -0.2, "A", "m" },
				{ 0.3, 0.35, 0.6, 1.35, 0.3, 1.4, "A", "m" },
				{ 0.3, 0.35, 0.6, 1.35, 0.3, 3.0, "A", "m" },
			},
			Tail = { { 0.4, 0.35, 0.5, 0, 1.0, -0.4, "A" } },
			TailFin = { { 0.3, 1.0, 1.6, 0, 1.7, 1.5, "D" } },
		},
	}),
	fish({
		-- Mossy shell with glowing mushrooms, stubby flipper legs and a beaked head.
		id = "GlowmossTurtle",
		biome = "Freshwater",
		length = 3.4,
		colors = {
			P = rgb(88, 120, 72),
			S = rgb(206, 196, 140),
			A = rgb(150, 255, 170),
			D = rgb(54, 80, 46),
			M = rgb(112, 168, 80),
			L = rgb(120, 140, 96),
		},
		body = { 5.0, 2.0, 5.2 },
		head = { 1.6, 1.4, 1.8 },
		headColor = "L",
		headY = -0.2,
		tail = { 0.8, 0.7, 1.0 },
		tailColor = "L",
		dorsal = { 0.8, 2.6, -0.2 },
		dorsalColor = "M",
		finColor = "L",
		finThick = 0.5,
		pectoral = { 2.0, 1.4, -1.6, -0.6 },
		eye = { 0.4, 0.3, -0.3, color = "K" },
		extras = {
			Head = {
				{ 1.0, 0.9, 0.8, 0, -0.1, 1.0, "L" },
				{ 1.2, 0.5, 0.4, 0, -0.35, -1.0, "D" },
			},
			Body = {
				{ 5.3, 0.35, 5.5, 0, 0.5, 0, "D" },
				{ 4.0, 0.8, 4.4, 0, 1.3, 0, "P" },
				{ 2.8, 0.6, 3.2, 0, 1.9, 0, "D" },
				{ 1.6, 0.3, 1.4, 0.8, 2.25, -0.6, "M" },
				{ 1.2, 0.3, 1.0, -1.0, 2.25, 0.8, "M" },
				{ 1.4, 0.3, 1.2, -1.2, 1.75, -1.4, "M" },
				{ 0.25, 0.5, 0.25, 0.9, 2.6, -0.6, "S" },
				{ 0.7, 0.3, 0.7, 0.9, 2.95, -0.6, "A", "n" },
				{ 0.2, 0.4, 0.2, -1.0, 2.55, 0.8, "S" },
				{ 0.55, 0.25, 0.55, -1.0, 2.85, 0.8, "A", "n" },
				{ 0.4, 0.25, 0.4, 0.2, 2.3, 1.6, "A", "n" },
				{ 1.4, 0.5, 1.0, 2.8, -0.6, 1.8, "L", "m" },
			},
		},
	}),
	fish({
		-- Long gold-plated leaper: upturned jaw with chin barbels, big scales, red fins set far back.
		id = "AuricArowana",
		biome = "Freshwater",
		length = 6.4,
		colors = { P = rgb(232, 180, 60), S = rgb(255, 232, 150), A = rgb(200, 60, 40), D = rgb(170, 120, 30) },
		body = { 2.0, 3.0, 9 },
		head = { 1.9, 2.6, 2.4 },
		headY = 0.2,
		jaw = { 0.7, 2.6 },
		tail = { 1.5, 2.4, 2.0 },
		tailFin = { 4.0, 2.6 },
		tailStyle = "round",
		dorsal = { 2.0, 2.6, 3.0 },
		finColor = "A",
		pectoral = { 2.2, 1.0, -3.2, -1.0 },
		eye = { 0.7, 0.5, -0.3 },
		extras = {
			Head = { { 0.15, 1.6, 0.9, 0.97, -0.1, 0.6, "D", "m" } },
			Jaw = { { 0.15, 0.15, 1.4, 0.25, -0.2, -1.4, "D", "m" } },
			Body = {
				{ 0.12, 0.9, 1.2, 1.02, 0.7, -3.4, "S", "m" },
				{ 0.12, 0.9, 1.2, 1.02, 0.7, -1.8, "D", "m" },
				{ 0.12, 0.9, 1.2, 1.02, 0.7, -0.2, "S", "m" },
				{ 0.12, 0.9, 1.2, 1.02, 0.7, 1.4, "D", "m" },
				{ 0.12, 0.9, 1.2, 1.02, 0.7, 3.0, "S", "m" },
				{ 0.12, 0.9, 1.2, 1.02, -0.4, -2.6, "D", "m" },
				{ 0.12, 0.9, 1.2, 1.02, -0.4, -1.0, "S", "m" },
				{ 0.12, 0.9, 1.2, 1.02, -0.4, 0.6, "D", "m" },
				{ 0.12, 0.9, 1.2, 1.02, -0.4, 2.2, "S", "m" },
				{ 0.4, 1.8, 2.6, 0, -2.2, 3.0, "A" },
				{ 0.6, 0.3, 8, 0, 1.55, 0, "D" },
			},
		},
	}),
	fish({
		-- Giant river salamander: flat wide head and body, four stubby legs, paddle tail,
		-- stone plates on its back and a glowing lotus garden on its brow.
		id = "LotusElder",
		biome = "Freshwater",
		length = 8.5,
		colors = {
			P = rgb(84, 92, 104),
			S = rgb(150, 150, 140),
			A = rgb(255, 150, 210),
			D = rgb(56, 62, 72),
			G = rgb(70, 160, 90),
			Y = rgb(255, 220, 90),
		},
		body = { 5.0, 2.2, 7 },
		head = { 5.4, 1.8, 3.2 },
		headY = -0.1,
		jaw = { 0.6, 3.0 },
		jawWidth = 5.0,
		tail = { 3.0, 1.8, 3.2 },
		tailSegments = 2,
		taper = 0.75,
		tailFin = { 2.6, 3.0 },
		tailStyle = "round",
		dorsal = { 0.8, 5.0, 0.4 },
		dorsalColor = "D",
		finColor = "P",
		finThick = 0.8,
		pectoral = { 1.8, 1.2, -2.4, -0.9 },
		eye = { 0.5, 0.45, -0.5, color = "Y", neon = true },
		extras = {
			Head = {
				{ 4.6, 1.0, 1.0, 0, -0.2, -1.8, "P" },
				{ 2.4, 0.2, 2.2, 0, 1.0, 0.3, "G" },
				{ 0.5, 0.7, 0.5, 0.45, 1.4, 0.3, "A", "mn" },
				{ 0.5, 0.7, 0.5, 0, 1.4, -0.15, "A", "n" },
				{ 0.5, 0.7, 0.5, 0, 1.4, 0.75, "A", "n" },
				{ 0.4, 0.5, 0.9, 0.95, 1.25, 0.3, "A", "m" },
				{ 0.4, 0.4, 0.4, 0, 1.55, 0.3, "Y", "n" },
				{ 0.3, 0.2, 0.3, 1.8, 0.95, -0.6, "D", "m" },
			},
			Body = {
				{ 1.8, 0.8, 1.2, 3.4, -0.9, 2.4, "P", "m" },
				{ 0.8, 0.4, 1.4, 4.2, -1.2, 2.2, "D", "m" },
				{ 0.3, 0.5, 6, 2.55, -0.6, 0, "D", "m" },
				{ 1.4, 0.35, 1.4, 1.2, 1.25, -1.8, "D", "m" },
				{ 1.2, 0.35, 1.2, 1.2, 1.25, 1.2, "D", "m" },
				{ 1.2, 0.2, 1.2, 1.5, 1.45, 0.2, "G", "m" },
				{ 0.35, 0.45, 0.35, 1.5, 1.7, 0.2, "A", "mn" },
			},
			Tail = { { 0.4, 0.6, 3.0, 0, 1.1, 0, "D" } },
		},
	}),

	-- Roster expansion, Freshwater (2026-12-18). Art ladder (reports/Mutation stacking and
	-- roster expansion.md, section 5): every species reads as a solid silhouette distinct from
	-- its tier-mates (the Index shows uncaught fish that way); Common / Uncommon are clean
	-- shapes with no Neon; Rare adds one distinctive feature; Epic a signature shape that breaks
	-- the outline (plus at most a small Neon eye or accent); Legendary adds light Neon seams on
	-- Body / Head / Tail, which mutation tinting skips (CreatureModel tints only *Fin and Lure
	-- bones), so the glow survives every mutation; Mythic adds a crown or halo and three Neon
	-- motes, welded in place (no orbit code yet); the Secret gets a silhouette nobody shares.
	-- Opaque SmoothPlastic + Neon only, light Neon colours (bloom is often off on phones).
	fish({
		-- Tiny sand-coloured darter propped up on its pectoral fins: high eyes, two dorsal
		-- humps and blue saddle bars.
		id = "PebbleDarter",
		biome = "Freshwater",
		length = 1.3,
		colors = { P = rgb(206, 178, 128), S = rgb(242, 228, 198), A = rgb(64, 112, 196) },
		body = { 2, 2.2, 5 },
		head = { 2, 2, 2 },
		tail = { 1.2, 1.4, 1.6 },
		tailFin = { 2.4, 1.4 },
		tailStyle = "round",
		tailFinColor = "P",
		dorsal = { 1.2, 1.6, -1.0 },
		finColor = "A",
		finThick = 0.4,
		pectoral = { 1.0, 1.0, -1.2, -0.9 },
		finExtras = { { 0.4, 0.9, 0.5, -0.3, -0.6, 0, "A" } },
		eye = { 0.8, 0.55, -0.2 },
		extras = {
			Body = {
				{ 0.3, 1.0, 1.6, 0, 1.6, 1.3, "A" },
				{ 0.12, 1.4, 0.45, 1.02, 0.1, -1.4, "A", "m" },
				{ 0.12, 1.4, 0.45, 1.02, 0.1, 0, "A", "m" },
				{ 0.12, 1.4, 0.45, 1.02, 0.1, 1.4, "A", "m" },
			},
		},
	}),
	fish({
		-- Deep, diamond-backed shiner (unlike the slim minnow): olive back, a mirror-white
		-- stripe down each flank, a little upturned mouth, a tall pointed dorsal and a big
		-- deeply forked tail.
		id = "SilverstreakShiner",
		biome = "Freshwater",
		length = 1.8,
		colors = { P = rgb(196, 204, 196), S = rgb(244, 246, 240), A = rgb(96, 120, 84) },
		body = { 1.6, 3.2, 6.4 },
		head = { 1.4, 2.2, 1.8 },
		headY = 0.2,
		tail = { 1.0, 1.4, 1.8 },
		tailFin = { 5.0, 2.8 },
		dorsal = { 1.8, 1.4, -0.4 },
		pectoral = { 1.0, 0.8, -2.2, -0.8 },
		eye = { 0.65, 0.3, -0.2 },
		extras = {
			Head = { { 0.8, 0.4, 0.5, 0, 0.3, -1.1, "P" } },
			Body = {
				{ 1.2, 0.5, 3.6, 0, 1.75, -0.6, "A" },
				{ 1.2, 0.5, 3.0, 0, -1.75, 0.6, "S" },
				{ 0.25, 1.0, 1.4, 0, -2.2, 1.8, "A" },
				{ 0.12, 0.45, 6.0, 0.82, 0.2, 0, "W", "m" },
			},
			Tail = { { 0.12, 0.3, 1.6, 0.52, 0.1, 0, "W", "m" } },
		},
	}),
	fish({
		-- Squat mud-brown bullhead: broad flat head, eight barbels (out, forward, under and
		-- up), a short spiny dorsal and a rounded tail.
		id = "WhiskeredBullhead",
		biome = "Freshwater",
		length = 1.8,
		colors = { P = rgb(110, 88, 60), S = rgb(206, 186, 140), A = rgb(52, 40, 30) },
		body = { 2.6, 2.2, 4.4 },
		head = { 3.0, 2.0, 2.2 },
		headY = -0.1,
		tail = { 1.6, 1.6, 1.8 },
		tailFin = { 2.6, 1.6 },
		tailStyle = "round",
		dorsal = { 1.8, 1.0, -0.8 },
		finColor = "A",
		pectoral = { 1.2, 0.9, -1.4, -0.8 },
		eye = { 0.4, 0.3, -0.5 },
		extras = {
			Head = {
				{ 1.6, 0.2, 0.2, 2.2, -0.6, -0.9, "A", "m" },
				{ 0.2, 0.2, 1.4, 0.45, -0.75, -1.7, "A", "m" },
				{ 0.2, 0.2, 1.2, 0.95, -0.7, -1.6, "A", "m" },
				{ 0.2, 0.2, 1.0, 0.6, 0.55, -1.5, "A", "m" },
			},
			Body = {
				{ 1.6, 0.3, 1.2, 0.3, 1.15, -0.8, "A" },
				{ 1.2, 0.3, 1.0, -0.4, 1.15, 1.0, "A" },
			},
			DorsalFin = { { 0.3, 0.5, 0.3, 0, 0.7, -0.35, "A" } },
		},
	}),
	fish({
		-- Round lily-green sunfish: an orange belly, a black "ear" flap with a red tip and a
		-- lily pad (with one flower) worn on its back like a hat.
		id = "LilypadPumpkinseed",
		biome = "Freshwater",
		length = 2.0,
		colors = {
			P = rgb(96, 150, 80),
			S = rgb(240, 140, 50),
			A = rgb(40, 62, 40),
			L = rgb(120, 190, 90),
			F = rgb(255, 180, 210),
			E = rgb(220, 60, 50),
		},
		body = { 1.6, 3.6, 3.6 },
		belly = false,
		head = { 1.4, 2.6, 1.4 },
		headY = -0.2,
		tail = { 0.9, 1.4, 0.8 },
		tailFin = { 3.0, 1.4 },
		dorsal = { 0.9, 3.0, 0.2 },
		pectoral = { 0.9, 0.9, -0.6, -0.4 },
		eye = { 0.65, 0.35, -0.1 },
		extras = {
			Body = {
				-- two crossed slabs round the square body into a disc
				{ 1.62, 2.6, 4.4, 0, 0, 0, "P" },
				{ 1.62, 4.4, 2.6, 0, 0, 0, "P" },
				{ 1.66, 1.2, 3.0, 0, -1.6, 0, "S" },
				-- the lily pad hat rests on the dorsal fin
				{ 3.6, 0.25, 3.6, 0, 2.8, -0.2, "L" },
				{ 0.6, 0.5, 0.6, 0.8, 3.15, 0.7, "F" },
				{ 0.3, 0.3, 0.3, 0.8, 3.45, 0.7, "S" },
			},
			Head = {
				{ 0.15, 0.6, 0.5, 0.72, -0.3, 0.45, "K", "m" },
				{ 0.15, 0.3, 0.2, 0.74, -0.3, 0.75, "E", "m" },
			},
		},
	}),
	fish({
		-- Classic olive brook trout: wormy dark back, red and blue freckles, orange belly, a
		-- square tail, an adipose nub and white-edged lower fins.
		id = "FreckledBrookTrout",
		biome = "Freshwater",
		length = 2.6,
		colors = {
			P = rgb(92, 112, 70),
			S = rgb(236, 140, 80),
			A = rgb(60, 74, 46),
			R = rgb(220, 50, 50),
			B = rgb(90, 140, 230),
		},
		body = { 2.2, 3.0, 7.4 },
		head = { 2.0, 2.6, 2.6 },
		jaw = { 0.6, 2.2 },
		tail = { 1.4, 2.0, 2.0 },
		tailFin = { 3.6, 2.0 },
		dorsal = { 1.4, 2.0, -0.8 },
		finColor = "S",
		pectoral = { 1.4, 1.0, -2.4, -1.0 },
		finExtras = { { 1.4, 0.32, 0.25, 0, 0, -0.45, "W" } },
		eye = { 0.6, 0.45, -0.3 },
		extras = {
			Body = {
				{ 1.8, 0.3, 6.4, 0, 1.45, 0, "A" },
				{ 0.3, 0.6, 0.6, 0, 1.75, 2.8, "P" },
				{ 0.12, 0.35, 0.35, 1.12, 0.3, -2.2, "R", "m" },
				{ 0.12, 0.35, 0.35, 1.12, 0.3, 0.4, "R", "m" },
				{ 0.12, 0.35, 0.35, 1.12, -0.1, 2.4, "R", "m" },
				{ 0.12, 0.3, 0.3, 1.12, 0.8, -1.0, "B", "m" },
			},
		},
	}),
	fish({
		-- Copper crayfish (the first crustacean in Freshwater): big pincers held forward on
		-- the pectoral "arms", long antennae, stalk eyes, walking legs and a segmented tail
		-- ending in a flat fan.
		id = "CopperbackCrayfish",
		biome = "Freshwater",
		length = 2.0,
		colors = { P = rgb(196, 104, 52), S = rgb(236, 190, 140), A = rgb(110, 56, 30) },
		body = { 2.0, 1.4, 3.0 },
		head = { 1.4, 1.0, 1.2 },
		headY = -0.1,
		tail = { 1.6, 1.1, 1.3 },
		tailSegments = 2,
		taper = 0.85,
		tailFin = { 2.6, 1.6 },
		tailStyle = "fluke",
		tailFinColor = "A",
		dorsal = { 0.3, 2.4, -0.2 },
		dorsalColor = "A",
		finColor = "P",
		finThick = 0.6,
		pectoral = { 1.0, 0.7, -0.9, -0.2 },
		finExtras = {
			{ 0.6, 0.6, 2.0, -0.3, 0, -1.3, "P" },
			{ 1.1, 0.7, 1.2, -0.45, 0, -2.8, "A" },
			{ 0.35, 0.5, 1.1, -0.75, 0, -3.9, "P" },
			{ 0.35, 0.5, 0.9, -0.1, 0, -3.8, "P" },
		},
		eye = { 0.35, 0.65, -0.3, color = "K" },
		extras = {
			Head = { { 0.15, 0.15, 2.8, 0.4, 0.35, -2.0, "A", "m" } },
			Body = {
				{ 0.2, 0.7, 0.2, 1.1, -0.9, -0.6, "A", "m" },
				{ 0.2, 0.7, 0.2, 1.1, -0.9, 0.3, "A", "m" },
				{ 0.2, 0.7, 0.2, 1.1, -0.9, 1.2, "A", "m" },
				{ 1.8, 0.2, 0.3, 0, 0.72, 0.4, "A" },
			},
			Tail = { { 1.7, 0.3, 0.35, 0, 0.5, 0.4, "A" } },
			Tail2 = { { 1.45, 0.3, 0.35, 0, 0.45, 0.4, "A" } },
		},
	}),
	fish({
		-- Long striped torpedo (Rare feature: the tiger bars): flat duckbill jaws with teeth,
		-- dorsal and anal fins set far back by a big forked tail.
		id = "TigerstripeMuskie",
		biome = "Freshwater",
		length = 5.6,
		colors = { P = rgb(150, 160, 110), S = rgb(230, 228, 200), A = rgb(60, 70, 44), D = rgb(100, 110, 70) },
		body = { 2.4, 2.8, 9 },
		head = { 2.2, 2.2, 2.6 },
		jaw = { 0.6, 4.6 },
		jawWidth = 2.0,
		tail = { 1.8, 2.2, 2.4 },
		tailFin = { 4.6, 2.6 },
		dorsal = { 1.6, 2.0, 3.2 },
		finColor = "D",
		pectoral = { 1.4, 1.0, -3.2, -1.0 },
		eye = { 0.55, 0.5, 0 },
		extras = {
			Head = { { 2.0, 0.6, 2.4, 0, -0.3, -2.4, "P" } },
			Jaw = {
				{ 0.15, 0.35, 0.15, 0.8, 0.45, -1.9, "T", "m" },
				{ 0.15, 0.35, 0.15, 0.8, 0.45, -1.0, "T", "m" },
				{ 0.15, 0.35, 0.15, 0.8, 0.45, -0.1, "T", "m" },
			},
			Body = {
				{ 0.3, 1.6, 2.0, 0, -2.0, 3.2, "D" },
				{ 1.8, 0.3, 8, 0, 1.45, 0, "A" },
				{ 0.12, 2.0, 0.5, 1.22, 0.2, -3.2, "A", "m" },
				{ 0.12, 2.0, 0.5, 1.22, 0.2, -1.6, "A", "m" },
				{ 0.12, 2.0, 0.5, 1.22, 0.2, 0, "A", "m" },
				{ 0.12, 2.0, 0.5, 1.22, 0.2, 1.6, "A", "m" },
				{ 0.12, 2.0, 0.5, 1.22, 0.2, 3.2, "A", "m" },
			},
		},
	}),
	fish({
		-- Slate-blue paddlefish (Rare feature: the spoon snout): a flat paddle nearly as long
		-- as its body, speckled and wider at the tip, a big gill cover, a wide jaw and a
		-- shark-like tail with a longer upper lobe.
		id = "SpoonbillPaddlefish",
		biome = "Freshwater",
		length = 5.8,
		colors = { P = rgb(100, 118, 140), S = rgb(210, 218, 226), A = rgb(60, 72, 90), D = rgb(52, 62, 78) },
		body = { 2.6, 2.8, 7 },
		head = { 2.4, 2.4, 2.0 },
		jaw = { 0.8, 2.0 },
		jawWidth = 2.2,
		tail = { 1.6, 1.8, 2.4 },
		tailFin = { 4.4, 2.6 },
		dorsal = { 1.6, 1.8, 1.6 },
		finColor = "A",
		pectoral = { 1.6, 1.2, -2.4, -1.1 },
		eye = { 0.35, 0.4, 0.3, color = "K" },
		extras = {
			Head = {
				{ 1.4, 0.3, 4.6, 0, -0.2, -3.3, "S" },
				{ 2.0, 0.3, 1.6, 0, -0.2, -5.0, "S" },
				{ 0.3, 0.32, 0.3, 0.4, -0.2, -4.2, "D", "m" },
				{ 0.3, 0.32, 0.3, 0.6, -0.2, -5.2, "D", "m" },
				{ 0.2, 2.0, 1.4, 1.22, -0.1, 0.2, "D", "m" },
			},
			Body = { { 2.0, 0.3, 6.4, 0, 1.45, 0, "A" } },
			TailFin = { { 0.3, 1.2, 1.4, 0, 1.6, 1.2, "A" } },
		},
	}),
	fish({
		-- Glass knifefish (Rare feature: you can see its bones). The "glass" is pale opaque
		-- blocks, never real transparency (each transparent part is its own draw call); the
		-- spine and ribs are light Neon on Body / Tail. A ribbon fin runs along the belly and
		-- the blade of a body tapers to a point with no tail fin.
		id = "GhostglassKnifefish",
		biome = "Freshwater",
		length = 3.4,
		colors = {
			P = rgb(220, 232, 238),
			S = rgb(200, 214, 224),
			A = rgb(150, 240, 255),
			D = rgb(150, 160, 180),
		},
		body = { 1.4, 2.6, 5.0 },
		belly = false,
		head = { 1.2, 1.8, 1.6 },
		headY = 0.2,
		tail = { 1.0, 1.8, 2.4 },
		tailSegments = 2,
		taper = 0.55,
		dorsal = { 0.3, 1.6, 0.6 },
		dorsalColor = "S",
		finColor = "S",
		pectoral = { 0.8, 0.7, -1.6, 0 },
		eye = { 0.5, 0.3, -0.2, color = "K" },
		extras = {
			Body = {
				{ 0.2, 0.8, 4.6, 0, -1.6, 0.2, "S" },
				{ 0.1, 0.25, 4.8, 0.72, 0.3, 0, "A", "mn" },
				{ 0.1, 1.0, 0.15, 0.72, -0.2, -1.6, "A", "mn" },
				{ 0.1, 1.0, 0.15, 0.72, -0.2, -0.5, "A", "mn" },
				{ 0.1, 1.0, 0.15, 0.72, -0.2, 0.6, "A", "mn" },
				{ 0.1, 1.0, 0.15, 0.72, -0.2, 1.7, "A", "mn" },
				{ 0.06, 0.6, 1.0, 0.7, -0.7, -1.2, "D", "m" },
			},
			Tail = {
				{ 0.15, 0.7, 2.2, 0, -1.2, 0, "S" },
				{ 0.1, 0.22, 2.4, 0.52, 0, 0, "A", "mn" },
			},
			Tail2 = {
				{ 0.12, 0.5, 2.0, 0, -0.75, 0, "S" },
				{ 0.1, 0.2, 2.4, 0.3, 0, 0, "A", "mn" },
			},
		},
	}),
	fish({
		-- Pearl-lilac betta (Epic shape: the petal fins): a small body under a huge drooping
		-- veil tail, a sail dorsal that trails back and a long anal "gown"; a small Neon
		-- crescent moon on each cheek.
		id = "MoonpetalBetta",
		biome = "Freshwater",
		length = 2.6,
		colors = {
			P = rgb(200, 170, 230),
			S = rgb(245, 235, 255),
			A = rgb(150, 110, 210),
			M = rgb(235, 240, 255),
		},
		body = { 2.0, 2.4, 4.2 },
		head = { 1.8, 2.0, 1.6 },
		tail = { 1.2, 1.6, 1.0 },
		tailFin = { 6.0, 4.0 },
		tailStyle = "round",
		tailFinColor = "A",
		dorsal = { 2.6, 3.4, 0.6 },
		dorsalColor = "A",
		finColor = "S",
		pectoral = { 1.2, 1.0, -0.8, -0.6 },
		eye = { 0.6, 0.35, -0.1 },
		extras = {
			Head = {
				{ 0.15, 0.6, 0.2, 0.92, 0.3, 0.65, "M", "mn" },
				{ 0.15, 0.2, 0.3, 0.92, 0.6, 0.5, "M", "mn" },
				{ 0.15, 0.2, 0.3, 0.92, 0.0, 0.5, "M", "mn" },
			},
			Body = {
				{ 0.3, 2.6, 3.2, 0, -2.4, 1.0, "A" },
				{ 0.3, 1.4, 1.8, 0, -3.8, 2.0, "S" },
				{ 0.2, 1.6, 0.3, 0.6, -2.0, -1.0, "S", "m" },
				{ 0.15, 0.8, 0.8, 1.02, 0.4, -0.8, "S", "m" },
				{ 0.15, 0.8, 0.8, 1.02, 0.4, 0.8, "S", "m" },
			},
			DorsalFin = {
				{ 0.3, 1.6, 2.4, 0, 0.6, 2.0, "A" },
				{ 0.3, 1.0, 1.4, 0, -0.2, 3.6, "S" },
			},
			TailFin = {
				{ 0.3, 2.0, 2.2, 0, -2.6, 2.0, "S" },
				{ 0.3, 1.6, 1.8, 0, 2.6, 1.6, "S" },
				{ 0.3, 1.2, 1.4, 0, -3.6, 3.0, "A" },
			},
		},
	}),
	fish({
		-- Navy eel (Epic shape: the lantern tail): a long ribbon dorsal, frilled gill "ears",
		-- small Neon eyes, and a tail tip that curls up and over into a hooked stalk carrying a
		-- glowing wisp.
		id = "WisplightEel",
		biome = "Freshwater",
		length = 5.0,
		colors = {
			P = rgb(40, 50, 90),
			S = rgb(120, 140, 200),
			A = rgb(170, 255, 220),
			D = rgb(28, 34, 62),
		},
		body = { 1.6, 1.8, 4.0 },
		head = { 1.6, 1.6, 2.0 },
		jaw = { 0.4, 1.6 },
		jawWidth = 1.2,
		tail = { 1.5, 1.6, 3.0 },
		tailSegments = 3,
		taper = 0.82,
		tailFin = { 1.6, 1.2 },
		tailStyle = "round",
		tailFinColor = "D",
		dorsal = { 0.6, 3.6, 0.2 },
		dorsalColor = "D",
		finColor = "S",
		pectoral = { 0.8, 0.7, -1.4, 0 },
		eye = { 0.5, 0.35, -0.4, color = "A", neon = true },
		extras = {
			Head = { { 0.3, 0.9, 0.6, 0.9, 0.3, 0.6, "S", "m" } },
			Body = {
				{ 0.12, 0.25, 0.25, 0.82, 0.3, -1.2, "S", "m" },
				{ 0.12, 0.25, 0.25, 0.82, -0.2, 0.2, "S", "m" },
				{ 0.12, 0.25, 0.25, 0.82, 0.3, 1.4, "S", "m" },
			},
			Tail = { { 0.25, 0.6, 2.8, 0, 1.1, 0, "D" } },
			Tail2 = { { 0.22, 0.5, 2.8, 0, 0.95, 0, "D" } },
			Tail3 = {
				{ 0.25, 2.2, 0.25, 0, 1.6, 1.2, "D" },
				{ 0.25, 0.25, 0.8, 0, 2.6, 0.8, "D" },
				{ 0.8, 0.8, 0.8, 0, 2.6, 0, "A", "n" },
			},
		},
	}),
	fish({
		-- Moss-green newt that thinks it is a dragon (Epic shape: the crest): a tall jagged
		-- moss crest from brow to tail, four splayed legs, an orange belly with eft spots and
		-- small amber Neon eyes.
		id = "MossdrakeNewt",
		biome = "Freshwater",
		length = 3.4,
		colors = {
			P = rgb(90, 130, 70),
			S = rgb(240, 150, 60),
			A = rgb(255, 200, 90),
			M = rgb(150, 200, 90),
			O = rgb(230, 80, 50),
		},
		body = { 2.0, 1.6, 4.6 },
		head = { 1.8, 1.3, 1.8 },
		tail = { 1.2, 1.2, 2.6 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 1.6, 2.0 },
		tailStyle = "round",
		tailFinColor = "M",
		dorsal = { 1.6, 3.0, -0.6 },
		dorsalColor = "M",
		finColor = "P",
		finThick = 0.5,
		pectoral = { 1.4, 0.7, -1.4, -0.4 },
		finExtras = { { 0.5, 0.9, 0.6, -0.5, -0.6, -0.1, "P" } },
		eye = { 0.45, 0.35, -0.3, color = "A", neon = true },
		extras = {
			Head = { { 0.3, 1.0, 0.5, 0, 0.95, 0.4, "M" } },
			Body = {
				{ 1.4, 0.5, 0.7, 1.7, -0.4, 1.6, "P", "m" },
				{ 0.5, 0.8, 0.6, 2.2, -0.9, 1.6, "P", "m" },
				{ 0.35, 1.4, 0.6, 0, 1.4, 0.9, "M" },
				{ 0.35, 1.0, 0.6, 0, 1.2, 1.9, "M" },
				{ 0.12, 0.35, 0.35, 1.02, 0.25, -1.0, "O", "m" },
				{ 0.12, 0.35, 0.35, 1.02, 0.25, 0.8, "O", "m" },
			},
			DorsalFin = {
				{ 0.3, 0.8, 0.4, 0, 1.1, -0.9, "M" },
				{ 0.3, 0.6, 0.4, 0, 1.0, 0.7, "M" },
			},
			Tail = {
				{ 0.3, 1.2, 0.6, 0, 1.1, -0.4, "M" },
				{ 0.3, 0.9, 0.5, 0, 1.0, 0.8, "M" },
			},
			Tail2 = { { 0.25, 0.7, 0.5, 0, 0.75, 0, "M" } },
		},
	}),
	fish({
		-- Deep-bodied golden carp with a humped back and red fins, halfway to a dragon: horns,
		-- long whiskers curling back from its lips, a flame-tipped dorsal. Legendary light:
		-- pale-gold Neon seams along its lateral line, gill edge and tail.
		id = "DragongateCarp",
		biome = "Freshwater",
		length = 6.4,
		colors = {
			P = rgb(236, 176, 52),
			S = rgb(255, 226, 140),
			A = rgb(210, 64, 40),
			D = rgb(190, 120, 30),
			N = rgb(255, 236, 160),
		},
		body = { 3.2, 4.0, 7 },
		head = { 2.8, 3.2, 2.6 },
		headY = -0.2,
		tail = { 2.0, 2.6, 2.4 },
		tailFin = { 5.6, 3.2 },
		dorsal = { 2.2, 4.8, 0.2 },
		finColor = "A",
		pectoral = { 2.0, 1.4, -2.6, -1.4 },
		eye = { 0.8, 0.6, -0.3 },
		extras = {
			Head = {
				{ 0.22, 0.22, 2.6, 1.5, -1.0, 0.4, "A", "m" },
				{ 0.22, 0.9, 0.22, 1.5, -1.6, 1.6, "A", "m" },
				{ 0.35, 1.4, 0.35, 0.7, 2.2, 0.2, "S", "m" },
				{ 0.35, 0.35, 0.9, 0.7, 2.75, 0.75, "S", "m" },
				{ 0.12, 2.6, 0.22, 1.42, -0.1, 1.0, "N", "mn" },
			},
			Body = {
				{ 2.6, 0.8, 4.4, 0, 2.2, -0.4, "P" },
				{ 0.12, 0.9, 1.1, 1.62, 0.8, -2.2, "D", "m" },
				{ 0.12, 0.9, 1.1, 1.62, 0.8, 0, "D", "m" },
				{ 0.12, 0.9, 1.1, 1.62, 0.8, 2.2, "D", "m" },
				{ 0.12, 0.9, 1.1, 1.62, -0.6, -1.1, "D", "m" },
				{ 0.12, 0.9, 1.1, 1.62, -0.6, 1.1, "D", "m" },
				{ 0.12, 0.22, 6.6, 1.64, 0.1, 0, "N", "mn" },
			},
			Tail = { { 0.12, 0.2, 2.2, 1.02, 0.1, 0, "N", "mn" } },
			DorsalFin = {
				{ 0.3, 0.8, 0.6, 0, 1.4, -1.8, "S" },
				{ 0.3, 0.7, 0.6, 0, 1.35, 0.2, "S" },
			},
		},
	}),
	fish({
		-- Ancient pike plated in bark, with a sapling growing from its back (two leafy twigs),
		-- a bark cap and sap-amber Neon eyes. Legendary light: amber sap glows (Neon) in the
		-- seams and cracks between its bark plates.
		id = "ElderbarkPike",
		biome = "Freshwater",
		length = 6.8,
		colors = {
			P = rgb(96, 118, 72),
			S = rgb(220, 214, 170),
			A = rgb(70, 90, 50),
			B = rgb(110, 80, 52),
			L = rgb(120, 190, 80),
			N = rgb(255, 214, 120),
		},
		body = { 2.6, 2.8, 9.5 },
		head = { 2.4, 2.2, 3.0 },
		jaw = { 0.6, 4.4 },
		jawWidth = 1.8,
		tail = { 1.8, 2.2, 2.6 },
		tailFin = { 4.6, 2.6 },
		dorsal = { 1.4, 2.0, 3.4 },
		dorsalColor = "A",
		finColor = "A",
		pectoral = { 1.4, 1.0, -3.4, -1.0 },
		eye = { 0.55, 0.5, 0.2, color = "N", neon = true },
		extras = {
			Head = {
				{ 1.6, 0.6, 2.6, 0, -0.4, -2.6, "P" },
				{ 2.0, 0.4, 2.4, 0, 1.2, 0.1, "B" },
				{ 0.8, 0.25, 0.8, 0.4, 1.5, 0.5, "L" },
				{ 0.12, 1.4, 0.2, 1.22, -0.1, 1.2, "N", "mn" },
			},
			Body = {
				-- the sapling
				{ 0.45, 2.6, 0.45, 0, 2.6, -0.6, "B" },
				{ 0.4, 0.4, 1.6, 0, 3.0, -1.4, "B" },
				{ 0.35, 1.2, 0.35, 0, 3.6, -2.05, "B" },
				{ 0.35, 1.0, 0.35, 0, 4.2, -0.6, "B" },
				{ 0.35, 0.35, 1.0, 0, 3.5, 0, "B" },
				{ 0.8, 0.5, 0.9, 0, 4.4, -2.05, "L" },
				{ 0.7, 0.5, 0.8, 0, 4.95, -0.6, "L" },
				{ 0.6, 0.45, 0.7, 0, 3.8, 0.4, "L" },
				-- bark plates
				{ 1.4, 0.4, 1.6, 0, 1.55, -3.6, "B" },
				{ 1.4, 0.4, 1.6, 0, 1.55, -1.9, "B" },
				{ 1.4, 0.4, 1.6, 0, 1.55, 0.5, "B" },
				{ 1.4, 0.4, 1.6, 0, 1.55, 2.1, "B" },
				{ 0.3, 1.0, 1.8, 1.35, 0.4, -2.8, "B", "m" },
				{ 0.3, 1.0, 1.8, 1.35, 0.4, -0.2, "B", "m" },
				{ 0.3, 1.0, 1.8, 1.35, 0.4, 2.4, "B", "m" },
				-- sap seams
				{ 0.12, 0.2, 8.6, 1.36, -0.3, 0, "N", "mn" },
				{ 0.12, 1.0, 0.25, 1.36, 0.4, -1.5, "N", "mn" },
				{ 0.12, 1.0, 0.25, 1.36, 0.4, 1.1, "N", "mn" },
			},
		},
	}),
	fish({
		-- Slate-teal lungfish: a long eel-like body ending in a pointed paddle tail, a low
		-- ribbon dorsal and four long thread fins. Legendary light: a network of rain-blue Neon
		-- veins over its flanks, head and tail.
		id = "RainveinLungfish",
		biome = "Freshwater",
		length = 6.0,
		colors = {
			P = rgb(70, 96, 100),
			S = rgb(176, 190, 170),
			A = rgb(110, 130, 120),
			D = rgb(44, 62, 66),
			N = rgb(150, 220, 255),
		},
		body = { 2.2, 2.2, 5 },
		head = { 2.0, 1.8, 2.2 },
		headY = -0.1,
		tail = { 2.0, 2.0, 2.8 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 2.6, 2.4 },
		tailStyle = "round",
		tailFinColor = "A",
		dorsal = { 0.5, 4.0, 1.2 },
		dorsalColor = "A",
		finColor = "A",
		finThick = 0.25,
		pectoral = { 2.8, 0.3, -1.6, -0.6 },
		finExtras = { { 0.25, 1.0, 0.25, -1.25, -0.6, 0, "A" } },
		eye = { 0.35, 0.35, -0.4 },
		extras = {
			Head = { { 0.12, 0.18, 1.6, 1.02, 0.3, 0.2, "N", "mn" } },
			Body = {
				-- pelvic threads
				{ 2.4, 0.25, 0.25, 2.2, -0.8, 1.6, "A", "m" },
				{ 0.25, 0.8, 0.25, 3.3, -1.25, 1.6, "A", "m" },
				-- veins
				{ 0.12, 0.2, 4.4, 1.12, 0.4, 0, "N", "mn" },
				{ 0.12, 0.9, 0.18, 1.12, -0.05, -1.4, "N", "mn" },
				{ 0.12, 0.9, 0.18, 1.12, -0.05, 0.2, "N", "mn" },
				{ 0.12, 0.9, 0.18, 1.12, -0.05, 1.6, "N", "mn" },
				-- mottled back
				{ 0.8, 0.3, 0.9, 0.4, 1.15, -1.2, "D" },
				{ 0.7, 0.3, 0.8, -0.4, 1.15, 0.6, "D" },
				{ 0.6, 0.3, 0.7, 0.3, 1.15, 2.0, "D" },
			},
			Tail = { { 0.12, 0.18, 2.6, 1.02, 0.3, 0, "N", "mn" } },
			Tail2 = { { 0.12, 0.16, 2.6, 0.72, 0.2, 0, "N", "mn" } },
		},
	}),
	fish({
		-- Horse-headed river serpent (the generic Celtic water-horse): a raised head with a long
		-- muzzle, ears and nostrils, a mist mane from forelock to tail, front flippers ending in
		-- hooves. Legendary light: mist-white Neon seams on Body / Tail. Mythic: a floating halo
		-- of mist over its head and three Neon motes around it (welded; orbit is a follow-up).
		id = "MistmaneWaterhorse",
		biome = "Freshwater",
		length = 9.0,
		colors = {
			P = rgb(110, 140, 170),
			S = rgb(226, 236, 244),
			A = rgb(140, 220, 230),
			D = rgb(60, 76, 96),
			N = rgb(200, 245, 255),
			O = rgb(180, 255, 240),
		},
		body = { 3.0, 3.4, 5 },
		head = { 2.4, 2.6, 2.6 },
		headY = 1.6,
		jaw = { 0.8, 3.4 },
		jawWidth = 1.8,
		jawShift = 1.3,
		jawColor = "P",
		tail = { 2.6, 3.0, 3.6 },
		tailSegments = 3,
		taper = 0.78,
		tailFin = { 4.6, 3.0 },
		tailFinColor = "S",
		dorsal = { 1.2, 2.4, 1.6 },
		dorsalColor = "S",
		finColor = "A",
		finThick = 0.6,
		pectoral = { 2.0, 1.4, -1.6, -1.4 },
		finExtras = { { 0.8, 0.6, 1.0, -0.7, -0.6, -0.2, "D" } },
		eye = { 0.6, 0.5, 0.2, color = "N", neon = true },
		extras = {
			Head = {
				{ 1.8, 1.6, 2.4, 0, -0.3, -2.4, "P" },
				{ 0.3, 0.3, 0.3, 0.5, 0.1, -3.62, "D", "m" },
				{ 0.4, 1.0, 0.5, 0.8, 1.7, 0.6, "P", "m" },
				{ 0.7, 1.6, 2.2, 0, 1.4, 0.8, "S" },
				-- halo of mist
				{ 3.0, 0.25, 0.25, 0, 3.2, -0.9, "N", "n" },
				{ 3.0, 0.25, 0.25, 0, 3.2, 1.9, "N", "n" },
				{ 0.25, 0.25, 2.6, 1.375, 3.2, 0.5, "N", "mn" },
				{ 0.45, 0.45, 0.45, 2.0, 2.2, -1.6, "O", "n" },
			},
			Body = {
				{ 0.8, 1.4, 5.0, 0, 2.2, -0.2, "S" },
				{ 0.6, 1.0, 0.9, 0.5, 2.6, -1.4, "S", "m" },
				{ 0.12, 0.25, 4.6, 1.52, 0.6, 0, "N", "mn" },
				{ 0.5, 0.5, 0.5, 2.6, 1.0, -1.4, "O", "n" },
				{ 0.5, 0.5, 0.5, -2.8, -0.6, 1.0, "O", "n" },
			},
			Tail = {
				{ 0.6, 1.2, 3.6, 0, 1.6, 0, "S" },
				{ 0.12, 0.22, 3.4, 1.32, 0.4, 0, "N", "mn" },
			},
			Tail2 = { { 0.5, 1.0, 3.4, 0, 1.3, 0, "S" } },
			Tail3 = { { 0.4, 0.8, 3.0, 0, 1.05, 0, "S" } },
		},
	}),
	fish({
		-- Giant ink-black salamander standing tall on four legs (unlike the flat Lotus Elder):
		-- a jagged crest from neck to tail tip, lantern eyes on raised turrets, slit pupils.
		-- Legendary light: amber Neon spots on Body / Head / Tail. Mythic: a crown of five
		-- ember spines with Neon tips and three ember motes around it (welded).
		id = "ThousandYearSalamander",
		biome = "Freshwater",
		length = 8.0,
		colors = {
			P = rgb(40, 36, 48),
			S = rgb(90, 76, 70),
			A = rgb(255, 190, 70),
			C = rgb(70, 44, 60),
			N = rgb(255, 214, 120),
			O = rgb(255, 236, 170),
		},
		body = { 3.2, 2.4, 6 },
		head = { 3.0, 1.8, 2.8 },
		jaw = { 0.6, 2.6 },
		jawWidth = 2.8,
		eye = false,
		tail = { 2.2, 2.0, 3.2 },
		tailSegments = 3,
		taper = 0.75,
		tailFin = { 3.0, 2.4 },
		tailStyle = "round",
		tailFinColor = "C",
		dorsal = { 1.8, 5.0, 0 },
		dorsalColor = "C",
		finColor = "P",
		finThick = 0.7,
		pectoral = { 1.6, 0.9, -2.0, -0.6 },
		finExtras = {
			{ 0.6, 1.6, 0.7, -0.6, -1.0, 0, "P" },
			{ 1.0, 0.3, 1.0, -0.7, -1.8, -0.2, "P" },
		},
		extras = {
			Head = {
				-- lantern eyes
				{ 0.9, 0.7, 0.9, 1.0, 1.1, -0.4, "P", "m" },
				{ 0.7, 0.7, 0.7, 1.0, 1.6, -0.45, "N", "mn" },
				{ 0.2, 0.45, 0.1, 1.0, 1.6, -0.82, "K", "m" },
				{ 0.5, 0.12, 0.5, 0.5, 0.92, 0.7, "N", "mn" },
				-- crown of ember spines
				{ 0.3, 1.2, 0.3, 0, 1.5, 0.9, "A" },
				{ 0.3, 0.9, 0.3, 0.7, 1.35, 1.0, "A", "m" },
				{ 0.3, 0.7, 0.3, 1.3, 1.25, 1.1, "A", "m" },
				{ 0.3, 0.3, 0.3, 0, 2.25, 0.9, "O", "n" },
				{ 0.3, 0.3, 0.3, 0.7, 1.95, 1.0, "O", "mn" },
				{ 0.3, 0.3, 0.3, 1.3, 1.75, 1.1, "O", "mn" },
			},
			Body = {
				-- hind legs
				{ 1.6, 0.8, 1.0, 2.4, -0.6, 2.2, "P", "m" },
				{ 0.6, 1.6, 0.7, 3.0, -1.6, 2.2, "P", "m" },
				{ 1.0, 0.3, 1.0, 3.1, -2.4, 2.0, "P", "m" },
				-- ember spots and motes
				{ 0.12, 0.5, 0.5, 1.62, 0.4, -2.0, "N", "mn" },
				{ 0.12, 0.5, 0.5, 1.62, -0.2, 0, "N", "mn" },
				{ 0.12, 0.5, 0.5, 1.62, 0.4, 2.0, "N", "mn" },
				{ 0.5, 0.5, 0.5, 2.8, 1.6, -1.2, "O", "n" },
				{ 0.45, 0.45, 0.45, -3.0, 1.2, 1.0, "O", "n" },
			},
			DorsalFin = {
				{ 0.3, 1.0, 0.6, 0, 1.3, -1.8, "C" },
				{ 0.3, 1.2, 0.6, 0, 1.4, 0, "C" },
				{ 0.3, 1.0, 0.6, 0, 1.3, 1.8, "C" },
			},
			Tail = {
				{ 0.3, 1.4, 3.0, 0, 1.6, 0, "C" },
				{ 0.12, 0.4, 0.4, 1.12, 0.3, 0, "N", "mn" },
				{ 0.45, 0.45, 0.45, 1.8, 1.8, 0.6, "O", "n" },
			},
			Tail2 = { { 0.3, 1.1, 3.0, 0, 1.4, 0, "C" } },
			Tail3 = { { 0.3, 0.8, 2.6, 0, 1.1, 0, "C" } },
		},
	}),
	upright({
		-- Aura Farmer (the Freshwater Secret): a white-and-orange koi balanced on its fanned
		-- tail, arms out, eyes half-closed, completely unbothered. No other species shares the
		-- silhouette: upright, inside a floating octagonal aura ring, under a four-pointed aura
		-- crown. Ring, crown and three motes are light aquamarine Neon (the Secret tier hue,
		-- readable without bloom) on Body / Head, which mutation tinting skips; they are
		-- welded, so a slow client-side orbit is a follow-up.
		id = "AuraFarmer",
		biome = "Freshwater",
		length = 3.6,
		colors = { P = rgb(250, 246, 240), S = rgb(255, 150, 60), A = rgb(150, 255, 225) },
		body = { 3.0, 5.0, 2.6 },
		head = { 2.8, 2.6, 2.8 },
		headZ = -0.1,
		tail = { 2.0, 1.6, 1.8 },
		tailFin = { 4.6, 0.6, 2.4 },
		tailFinZ = 0.3,
		tailFinColor = "S",
		dorsal = { 4.0, 1.4, 3.8 },
		dorsalColor = "S",
		finColor = "P",
		pectoral = { 2.2, 0.4, 1.2, 4.4, -0.2 },
		finExtras = { { 0.5, 1.0, 1.0, -0.9, 0.5, 0, "S" } },
		extras = {
			Head = {
				{ 2.9, 0.8, 2.2, 0, 0.95, 0.35, "S" },
				-- half-closed, unbothered eyes
				{ 0.2, 0.8, 0.8, 1.45, 0.15, -0.6, "W", "m" },
				{ 0.22, 0.45, 0.45, 1.48, 0, -0.7, "K", "m" },
				{ 0.26, 0.4, 0.9, 1.48, 0.4, -0.6, "S", "m" },
				{ 1.0, 0.2, 0.12, 0, -0.55, -1.44, "K" },
				{ 0.2, 1.0, 0.2, 0.8, -1.5, -1.25, "S", "m" },
				-- aura crown
				{ 3.0, 0.3, 0.3, 0, 2.3, -1.35, "A", "n" },
				{ 3.0, 0.3, 0.3, 0, 2.3, 1.35, "A", "n" },
				{ 0.3, 0.3, 2.4, 1.35, 2.3, 0, "A", "mn" },
				{ 0.35, 0.8, 0.35, 1.35, 2.75, -1.35, "A", "mn" },
				{ 0.35, 0.8, 0.35, 1.35, 2.75, 1.35, "A", "mn" },
				{ 0.45, 0.45, 0.45, -2.4, 0.8, -1.0, "A", "n" },
			},
			Body = {
				{ 3.1, 1.6, 2.0, 0, 0.9, 0.4, "S" },
				{ 3.1, 1.0, 1.6, 0, -1.3, 0.6, "S" },
				{ 0.15, 0.6, 0.6, 1.55, -0.3, -0.4, "K", "m" },
				{ 0.6, 0.5, 0.15, -0.3, 1.6, -1.36, "K" },
				-- the aura ring: an octagon floating round the waist (sets the Z length)
				{ 5.2, 0.3, 0.3, 0, -1.7, -3.8, "A", "n" },
				{ 5.2, 0.3, 0.3, 0, -1.7, 3.8, "A", "n" },
				{ 0.3, 0.3, 5.2, 3.8, -1.7, 0, "A", "mn" },
				{ 0.6, 0.3, 0.6, 2.9, -1.7, 3.5, "A", "mn" },
				{ 0.6, 0.3, 0.6, 3.5, -1.7, 2.9, "A", "mn" },
				{ 0.6, 0.3, 0.6, 2.9, -1.7, -3.5, "A", "mn" },
				{ 0.6, 0.3, 0.6, 3.5, -1.7, -2.9, "A", "mn" },
				{ 0.5, 0.5, 0.5, 3.4, 0.6, -1.4, "A", "n" },
				{ 0.45, 0.45, 0.45, -3.2, 1.8, 1.4, "A", "n" },
			},
			TailFin = { { 1.4, 0.5, 1.6, 1.7, 0, 1.6, "P", "m" } },
		},
	}),

	-- SALTWATER --------------------------------------------------------------------------------
	fish({
		-- Orange reef fish with three white bands trimmed in black.
		id = "Clownfish",
		biome = "Saltwater",
		length = 1.6,
		colors = { P = rgb(255, 120, 30), S = rgb(255, 255, 255), A = rgb(24, 24, 28) },
		body = { 2.6, 3.4, 5 },
		belly = false,
		finColor = "P",
		head = { 2.4, 3, 2 },
		tail = { 1.6, 2.2, 1.5 },
		tailFin = { 3.2, 1.8 },
		tailStyle = "round",
		dorsal = { 1.2, 3.2, 0 },
		pectoral = { 1.4, 1.3, -1.4, -0.9 },
		finExtras = { { 0.4, 0.34, 1.3, -0.6, 0, 0, "K" } },
		extras = {
			Body = {
				{ 2.8, 3.6, 0.9, 0, 0, -1.5, "S" },
				{ 2.8, 3.6, 0.9, 0, 0, 1.2, "S" },
				{ 2.82, 3.62, 0.2, 0, 0, -2.05, "K" },
				{ 2.82, 3.62, 0.2, 0, 0, -0.95, "K" },
				{ 2.82, 3.62, 0.2, 0, 0, 0.65, "K" },
				{ 2.82, 3.62, 0.2, 0, 0, 1.75, "K" },
			},
			Head = {
				{ 2.6, 3.2, 0.6, 0, 0, 0.5, "S" },
				{ 2.62, 3.22, 0.15, 0, 0, 0.12, "K" },
			},
			Tail = { { 1.8, 2.4, 0.5, 0, 0, 0.3, "S" } },
			DorsalFin = { { 0.34, 0.3, 3.2, 0, 0.7, 0, "K" } },
		},
	}),
	fish({
		-- Round, spiky and permanently surprised.
		id = "Pufferfish",
		biome = "Saltwater",
		length = 2.2,
		colors = { P = rgb(236, 210, 110), S = rgb(255, 248, 220), A = rgb(120, 92, 40) },
		body = { 5, 5, 5 },
		belly = false,
		finColor = "P",
		head = { 3.8, 3.6, 1.4 },
		headY = 0.2,
		tail = { 1.4, 1.6, 1.2 },
		tailFin = { 2.2, 1.4 },
		tailStyle = "round",
		dorsal = { 1, 1.4, 1.8 },
		pectoral = { 1.2, 1.4, -0.4, -0.2 },
		eye = { 1.3, 0.5, -0.1 },
		extras = {
			Body = {
				-- Three overlapping slabs round the cube off into a ball.
				{ 5.6, 3.4, 3.4, 0, 0.2, 0, "P" },
				{ 3.4, 5.6, 3.4, 0, 0, 0, "P" },
				{ 3.4, 3.4, 5.6, 0, 0.2, 0, "P" },
				{ 5.2, 1.4, 5.2, 0, -1.7, 0, "S" },
				{ 3.2, 0.5, 3.2, 0, -2.7, 0, "S" },
				{ 0.4, 0.9, 0.4, 1.2, 3.0, -1.2, "A", "m" },
				{ 0.4, 0.9, 0.4, 1.2, 3.0, 1.2, "A", "m" },
				-- Side spikes sit in a diamond: two-above-one-below read as a face.
				{ 0.9, 0.4, 0.4, 3.1, 1.5, 0, "A", "m" },
				{ 0.9, 0.4, 0.4, 3.1, 0.1, -1.5, "A", "m" },
				{ 0.9, 0.4, 0.4, 3.1, 0.1, 1.5, "A", "m" },
				{ 0.9, 0.4, 0.4, 3.1, -1.3, 0, "A", "m" },
				{ 0.4, 0.8, 0.4, 1.2, -3.1, -1.0, "A", "m" },
				{ 0.4, 0.8, 0.4, 1.2, -3.1, 1.0, "A", "m" },
				{ 0.4, 0.4, 0.8, 1.2, 1.0, 3.0, "A", "m" },
			},
			Head = { { 1.4, 0.9, 0.5, 0, -0.9, -0.9, "S" } },
		},
	}),
	fish({
		-- Pale pink deep-sea shark: blade-like rostrum and a jaw that juts forward.
		id = "GoblinShark",
		biome = "Saltwater",
		length = 6.5,
		colors = { P = rgb(226, 164, 170), S = rgb(244, 214, 216), A = rgb(110, 70, 84) },
		body = { 3, 3, 8 },
		head = { 2.8, 2.4, 2.8 },
		headY = 0.1,
		jaw = { 0.7, 3.4 },
		jawWidth = 2.0,
		jawShift = 0.8,
		tail = { 2.1, 2.2, 2.8 },
		tailSegments = 2,
		taper = 0.75,
		tailFin = { 2.4, 1.6 },
		tailStyle = "round",
		dorsal = { 2.2, 2.2, -0.8 },
		pectoral = { 2.6, 1.8, -2.4, -1.1 },
		finExtras = { { 1.2, 0.3, 1.2, -1.6, 0, 0.5, "A" } },
		eye = { 0.45, 0.2, -0.6, color = "K" },
		extras = {
			Head = {
				{ 2, 0.6, 4.6, 0, 0.9, -3.4, "P" },
				{ 1.6, 0.3, 4, 0, 0.5, -3.2, "S" },
				{ 0.15, 1.2, 0.2, 1.42, -0.1, 0.5, "A", "m" },
				{ 0.15, 1.2, 0.2, 1.42, -0.1, 0.9, "A", "m" },
				{ 0.16, 0.6, 0.16, 0.5, -1.4, -1.0, "T", "m" },
				{ 0.16, 0.5, 0.16, 0.9, -1.4, -0.4, "T", "m" },
			},
			Jaw = {
				{ 0.16, 0.7, 0.16, 0.3, 0.6, -1.4, "T", "m" },
				{ 0.16, 0.7, 0.16, 0.8, 0.6, -1.3, "T", "m" },
				{ 0.16, 0.6, 0.16, 0.85, 0.55, -0.6, "T", "m" },
				{ 0.16, 0.5, 0.16, 0.85, 0.5, 0.1, "T", "m" },
			},
			DorsalFin = { { 0.3, 1.0, 1.2, 0, 1.5, 0.4, "A" } },
			Tail = { { 0.3, 1, 1.2, 0, 1.5, 0.4, "A" } },
			TailFin = {
				{ 0.3, 1.4, 2.2, 0, 1.5, 1.2, "A" },
				{ 0.3, 1.0, 1.8, 0, 2.4, 2.4, "A" },
				{ 0.3, 0.8, 1, 0, -1.2, 0.4, "A" },
			},
		},
	}),
	fish({
		-- Flat ghostly glider: the "fins" are its wings, with glowing spectral markings.
		id = "PhantomMantaRay",
		biome = "Saltwater",
		length = 7.0,
		colors = { P = rgb(56, 66, 120), S = rgb(170, 190, 255), A = rgb(120, 255, 240) },
		body = { 6, 1.6, 6 },
		head = { 4, 1.4, 1.4 },
		tail = { 0.7, 0.7, 4 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 1.0, 1.0 },
		tailStyle = "round",
		tailFinColor = "S",
		dorsal = { 0.8, 1.4, 2.4 },
		dorsalColor = "S",
		finColor = "P",
		finThick = 0.5,
		pectoral = { 5, 5, 0.2, 0 },
		finExtras = {
			{ 2.6, 0.4, 3, -3.6, 0, 0.9, "P" },
			{ 1.4, 0.3, 1.6, -5.4, 0, 1.8, "S" },
			{ 4.4, 0.2, 4.2, 0.1, -0.3, 0, "S" },
		},
		eye = { 0.5, 0.3, 0, color = "A", neon = true },
		extras = {
			Head = {
				{ 0.8, 0.8, 1.8, 1.7, -0.2, -1.4, "P", "m" },
				{ 2.2, 0.3, 0.3, 0, -0.5, -0.72, "S" },
			},
			Body = {
				{ 0.6, 0.15, 0.6, 1.6, 0.85, -1.2, "A", "mn" },
				{ 0.5, 0.15, 0.5, 1.0, 0.85, 0.6, "A", "mn" },
				{ 1.2, 0.15, 0.4, 0, 0.85, -2, "A", "n" },
				{ 0.3, 0.15, 3, 0, 0.85, 1, "A", "n" },
			},
		},
	}),
	fish({
		-- Star-flecked titan: huge jaw, golden crown, whale fluke, constellations on its hide.
		id = "CelestialLeviathan",
		biome = "Saltwater",
		length = 9.0,
		colors = { P = rgb(24, 26, 70), S = rgb(110, 90, 220), A = rgb(255, 236, 160), D = rgb(14, 14, 44) },
		body = { 5, 5, 8 },
		head = { 5.4, 4.8, 4.6 },
		jaw = { 1.2, 5.6 },
		jawWidth = 4.8,
		tail = { 4, 4, 5 },
		tailSegments = 3,
		taper = 0.78,
		tailFin = { 7, 3 },
		tailStyle = "fluke",
		dorsal = { 3, 6, 0 },
		finColor = "S",
		pectoral = { 3.6, 2.4, -2, -1.8 },
		eye = { 0.9, 0.6, -0.6, color = "A", neon = true },
		extras = {
			Head = {
				{ 0.5, 1.6, 0.5, 0, 3.1, 0.4, "A", "n" },
				{ 0.5, 1.1, 0.5, 1.2, 2.9, 0.8, "A", "mn" },
				{ 0.5, 0.8, 0.5, 2.1, 2.7, 1.3, "A", "mn" },
				{ 5.6, 0.6, 1.6, 0, 2.2, -0.8, "D" },
				{ 0.3, 0.8, 0.3, 0.8, -2.7, -2.0, "T", "m" },
				{ 0.3, 0.8, 0.3, 1.8, -2.7, -1.8, "T", "m" },
			},
			Jaw = {
				{ 0.3, 0.9, 0.3, 0.8, 1.0, -2.4, "T", "m" },
				{ 0.3, 0.9, 0.3, 1.8, 1.0, -2.2, "T", "m" },
				{ 0.3, 0.7, 0.3, 2.1, 0.9, -1.0, "T", "m" },
			},
			Body = {
				{ 0.25, 0.4, 0.4, 2.55, 1.2, -2.4, "W", "mn" },
				{ 0.25, 0.3, 0.3, 2.55, -0.4, -0.8, "A", "mn" },
				{ 0.25, 0.5, 0.5, 2.55, 0.6, 1.2, "W", "mn" },
				{ 0.25, 0.3, 0.3, 2.55, -1.2, 2.8, "A", "mn" },
				{ 0.4, 0.25, 0.4, 1.4, 2.55, -1.6, "W", "mn" },
				{ 0.3, 0.25, 0.3, 1.2, 2.55, 2, "A", "mn" },
			},
			Tail = { { 0.25, 0.4, 0.4, 2.05, 0.8, 0, "W", "mn" } },
			Tail2 = { { 0.25, 0.3, 0.3, 1.6, -0.4, 1, "A", "mn" } },
			Tail3 = { { 0.25, 0.3, 0.3, 1.25, 0.4, 0, "W", "mn" } },
		},
	}),
	-- Plan 3.2: second species per Saltwater tier.
	fish({
		-- Red-and-white banded shrimp: rostrum spike, whip antennae, segmented tail, tail fan.
		id = "CoralShrimp",
		biome = "Saltwater",
		length = 1.5,
		colors = { P = rgb(232, 70, 60), S = rgb(255, 196, 176), A = rgb(255, 250, 245) },
		body = { 2.0, 2.2, 3.0 },
		head = { 1.9, 2.0, 2.2 },
		headY = 0.1,
		tail = { 1.8, 1.9, 1.4 },
		tailSegments = 3,
		taper = 0.82,
		tailFin = { 3.0, 1.6 },
		tailStyle = "fluke",
		dorsal = { 0.4, 1.2, 0 },
		dorsalColor = "A",
		finColor = "S",
		pectoral = { 0.9, 0.5, -0.4, -1.0 },
		eye = { 0.5, 0.6, -0.4, color = "K" },
		extras = {
			Head = {
				{ 0.25, 0.3, 1.6, 0, 0.7, -1.7, "P" },
				{ 0.1, 0.1, 3.6, 0.5, 0.5, -2.8, "A", "m" },
				{ 0.12, 0.12, 1.4, 0.3, 0.2, -1.6, "A", "m" },
				{ 0.12, 0.9, 0.12, 0.6, -1.3, -0.4, "A", "m" },
				{ 0.12, 0.9, 0.12, 0.7, -1.3, 0.3, "A", "m" },
			},
			Body = {
				{ 2.06, 2.26, 0.3, 0, 0, 0.8, "A" },
				{ 0.12, 1.0, 0.12, 0.7, -1.4, -0.6, "S", "m" },
				{ 0.12, 1.0, 0.12, 0.7, -1.4, 0.4, "S", "m" },
			},
			Tail = { { 1.86, 1.96, 0.25, 0, 0, 0.3, "A" } },
			Tail2 = { { 1.52, 1.6, 0.25, 0, 0, 0.3, "A" } },
		},
	}),
	fish({
		-- Striped hoverer behind fans of feathery spines and a tall spiny crest.
		id = "PlumedLionfish",
		biome = "Saltwater",
		length = 2.4,
		colors = { P = rgb(176, 58, 52), S = rgb(250, 236, 220), A = rgb(255, 214, 170), D = rgb(96, 26, 30) },
		body = { 2.2, 2.6, 4.4 },
		head = { 2.0, 2.4, 1.8 },
		tail = { 1.3, 1.6, 1.4 },
		tailFin = { 2.8, 1.6 },
		tailStyle = "round",
		thin = 0.3,
		dorsal = { 3.0, 3.0, -0.4 },
		dorsalColor = "S",
		finColor = "A",
		pectoral = { 3.0, 2.4, -0.6, -0.4 },
		finExtras = {
			{ 2.8, 0.32, 0.18, -0.2, 0, -0.9, "D" },
			{ 2.8, 0.32, 0.18, -0.2, 0, 0, "D" },
			{ 2.8, 0.32, 0.18, -0.2, 0, 0.9, "D" },
			{ 1.2, 0.2, 0.2, -1.9, 0, -0.6, "S" },
			{ 1.2, 0.2, 0.2, -1.9, 0, 0.5, "S" },
		},
		eye = { 0.6, 0.5, -0.2 },
		extras = {
			Head = {
				{ 2.06, 2.46, 0.25, 0, 0, 0.3, "D" },
				{ 0.15, 0.8, 0.15, 0.6, 1.5, -0.4, "S", "m" },
			},
			Body = {
				{ 2.3, 2.7, 0.3, 0, 0, -1.6, "D" },
				{ 2.3, 2.7, 0.3, 0, 0, -0.6, "D" },
				{ 2.3, 2.7, 0.3, 0, 0, 0.4, "D" },
				{ 2.3, 2.7, 0.3, 0, 0, 1.4, "D" },
				{ 0.3, 1.2, 1.4, 0, -1.8, 1.2, "A" },
			},
			DorsalFin = {
				{ 0.32, 2.6, 0.15, 0, 0, -1, "D" },
				{ 0.32, 2.6, 0.15, 0, 0, 0, "D" },
				{ 0.32, 2.6, 0.15, 0, 0, 1, "D" },
				{ 0.2, 1.2, 0.2, 0, 1.9, -1.2, "S" },
				{ 0.2, 1.2, 0.2, 0, 1.9, -0.4, "S" },
				{ 0.2, 1.2, 0.2, 0, 1.9, 0.4, "S" },
				{ 0.2, 1.2, 0.2, 0, 1.9, 1.2, "S" },
			},
		},
	}),
	fish({
		-- Steel-blue shark with a hammer-wide head (eyes at the tips) and a tall dorsal.
		id = "IronheadHammerhead",
		biome = "Saltwater",
		length = 6.6,
		colors = { P = rgb(92, 112, 140), S = rgb(226, 232, 240), A = rgb(60, 74, 96) },
		body = { 2.8, 2.8, 9 },
		head = { 2.4, 1.6, 2.4 },
		headY = 0.2,
		tail = { 2.0, 2.0, 2.6 },
		tailSegments = 2,
		taper = 0.72,
		tailFin = { 4.0, 2.4 },
		dorsal = { 3.2, 2.6, -1.0 },
		dorsalColor = "P",
		finColor = "P",
		pectoral = { 2.8, 1.8, -2.4, -1.0 },
		eye = false,
		extras = {
			Head = {
				{ 7.0, 0.9, 1.4, 0, 0.1, -0.6, "P" },
				{ 6.6, 0.3, 1.2, 0, -0.45, -0.6, "S" },
				{ 0.3, 0.5, 0.5, 3.55, 0.1, -0.6, "K", "m" },
				{ 1.4, 0.2, 0.3, 0, -0.75, 0.2, "A" },
			},
			Body = {
				{ 0.15, 1.0, 0.15, 1.42, 0.1, -3.8, "A", "m" },
				{ 0.15, 1.0, 0.15, 1.42, 0.1, -3.4, "A", "m" },
				{ 0.15, 1.0, 0.15, 1.42, 0.1, -3.0, "A", "m" },
				{ 0.3, 0.8, 0.8, 0, 1.7, 3.2, "P" },
				{ 0.3, 0.7, 0.8, 0, -1.7, 3.0, "P" },
			},
			TailFin = { { 0.3, 1.2, 1.6, 0, 1.9, 1.8, "P" } },
		},
	}),
	fish({
		-- Glowing bell (Body + Head dome) leading frilled oral arms (the tail chain) and
		-- long trailing tentacles. Moves bell-first.
		id = "AuroraJelly",
		biome = "Saltwater",
		length = 4.2,
		colors = {
			P = rgb(150, 110, 230),
			S = rgb(220, 200, 255),
			A = rgb(120, 255, 230),
			D = rgb(255, 140, 230),
		},
		body = { 4.4, 4.4, 2.4 },
		belly = false,
		head = { 3.4, 3.4, 1.4 },
		headColor = "S",
		eye = false,
		tail = { 1.6, 1.6, 2.0 },
		tailSegments = 3,
		taper = 0.75,
		tailColor = "S",
		tailFin = { 1.6, 1.6 },
		tailStyle = "round",
		tailFinColor = "D",
		dorsal = { 0.8, 1.6, -0.2 },
		dorsalColor = "A",
		finColor = "P",
		pectoral = { 0.8, 2.0, 0.6, 0 },
		extras = {
			Head = {
				{ 2.2, 2.2, 0.6, 0, 0, -0.9, "S" },
				{ 0.4, 0.4, 0.3, 0.9, 0.9, -0.75, "A", "mn" },
				{ 0.4, 0.4, 0.3, 0.9, -0.9, -0.75, "A", "mn" },
			},
			Body = {
				{ 4.8, 0.5, 0.6, 0, 2.2, 0.9, "P" },
				{ 4.8, 0.5, 0.6, 0, -2.2, 0.9, "P" },
				{ 0.5, 4.8, 0.6, 2.2, 0, 0.9, "P", "m" },
				{ 0.4, 0.4, 0.4, 2.3, 2.3, 1.0, "D", "mn" },
				{ 0.4, 0.4, 0.4, 2.3, -2.3, 1.0, "D", "mn" },
				{ 0.2, 0.2, 5.0, 1.6, 1.6, 3.6, "A", "mn" },
				{ 0.2, 0.2, 4.6, 1.6, -1.6, 3.4, "A", "mn" },
			},
			Tail = {
				{ 0.3, 2.2, 2.2, 0, 0, 0, "D" },
				{ 2.2, 0.3, 2.2, 0, 0, 0, "D" },
			},
			Tail2 = {
				{ 0.3, 1.6, 2.0, 0, 0, 0, "D" },
				{ 1.6, 0.3, 2.0, 0, 0, 0, "D" },
			},
		},
	}),
	fish({
		-- Cobalt speedster: spear bill, a huge sail fin with glowing spots, crescent tail,
		-- lightning stripes down its flanks.
		id = "StormsailMarlin",
		biome = "Saltwater",
		length = 8.0,
		colors = { P = rgb(36, 70, 140), S = rgb(210, 226, 245), A = rgb(90, 200, 255), D = rgb(24, 40, 90) },
		body = { 2.6, 3.2, 9 },
		head = { 2.2, 2.6, 2.4 },
		headY = 0.1,
		tail = { 1.6, 1.8, 2.6 },
		tailSegments = 2,
		taper = 0.65,
		tailFin = { 6.0, 2.6 },
		dorsal = { 4.4, 7.0, -0.4 },
		dorsalColor = "D",
		finColor = "D",
		pectoral = { 3.0, 1.0, -2.8, -1.2 },
		eye = { 0.7, 0.5, -0.2 },
		extras = {
			Head = {
				{ 0.4, 0.4, 5.0, 0, 0.1, -3.6, "S" },
				{ 1.0, 0.9, 1.2, 0, -0.1, -1.6, "P" },
			},
			Body = {
				{ 0.12, 2.2, 0.35, 1.32, 0.2, -3.0, "A", "mn" },
				{ 0.12, 2.2, 0.35, 1.32, 0.2, -1.6, "A", "mn" },
				{ 0.12, 2.2, 0.35, 1.32, 0.2, -0.2, "A", "mn" },
				{ 0.12, 2.2, 0.35, 1.32, 0.2, 1.2, "A", "mn" },
				{ 0.12, 2.2, 0.35, 1.32, 0.2, 2.6, "A", "mn" },
			},
			DorsalFin = {
				{ 0.34, 0.6, 0.6, 0, 0.8, -2.0, "A", "n" },
				{ 0.34, 0.6, 0.6, 0, 1.2, 0, "A", "n" },
				{ 0.34, 0.6, 0.6, 0, 0.6, 1.8, "A", "n" },
				{ 0.34, 0.6, 0.6, 0, -0.6, -1.0, "A", "n" },
			},
		},
	}),
	fish({
		-- Crimson kraken: a great mantle dome leads (with glowing runes), slit-pupil eyes
		-- at the arm base, arms reaching out to the sides and trailing behind, a clubbed
		-- tentacle bundle as the tail chain.
		id = "MaelstromKraken",
		biome = "Saltwater",
		length = 9.0,
		colors = {
			P = rgb(150, 30, 48),
			S = rgb(240, 170, 150),
			A = rgb(90, 255, 220),
			D = rgb(90, 16, 32),
			Y = rgb(255, 210, 90),
		},
		body = { 5.0, 4.0, 4.0 },
		head = { 5.6, 5.0, 5.0 },
		headY = 0.6,
		eye = false,
		tail = { 2.6, 2.2, 3.0 },
		tailSegments = 3,
		taper = 0.75,
		tailFin = { 3.0, 2.6 },
		tailStyle = "round",
		tailFinColor = "D",
		dorsal = { 1.0, 2.6, 0.2 },
		dorsalColor = "D",
		finColor = "P",
		finThick = 1.0,
		pectoral = { 3.4, 1.2, 0.6, -1.2 },
		finExtras = {
			{ 1.2, 0.3, 0.5, -0.6, -0.6, 0, "S" },
			{ 1.0, 1.0, 1.0, -2.0, 0.4, 0.6, "P" },
		},
		extras = {
			Head = {
				{ 4.4, 1.0, 4.0, 0, 2.8, 0.2, "P" },
				{ 4.0, 3.6, 0.8, 0, 0.2, -2.8, "P" },
				{ 0.2, 1.4, 0.3, 2.85, 0.8, -1.0, "A", "mn" },
				{ 0.2, 0.3, 1.4, 2.85, 1.3, 0.4, "A", "mn" },
				{ 0.8, 0.2, 0.8, 0, 3.35, 0.2, "A", "n" },
				{ 0.25, 0.6, 0.6, 2.85, -0.8, 0.8, "D", "m" },
			},
			Body = {
				{ 0.4, 1.4, 1.4, 2.6, 0.5, -0.6, "Y", "mn" },
				{ 0.45, 0.35, 1.0, 2.65, 0.5, -0.6, "K", "m" },
				{ 0.9, 0.9, 7.0, 1.6, -0.8, 5.0, "P", "m" },
				{ 0.8, 0.8, 6.0, 1.0, 1.2, 4.4, "D", "m" },
				{ 0.3, 0.25, 0.3, 1.6, -1.3, 2.4, "S", "m" },
				{ 0.3, 0.25, 0.3, 1.6, -1.3, 3.8, "S", "m" },
				{ 0.3, 0.25, 0.3, 1.6, -1.3, 5.2, "S", "m" },
			},
			DorsalFin = { { 0.4, 0.6, 1.2, 0, 0.6, 0, "A", "n" } },
			Tail = { { 0.5, 0.25, 0.5, 0, -1.15, 0, "S" } },
			Tail3 = { { 0.2, 0.3, 0.8, 0.7, 0, 0, "A", "mn" } },
		},
	}),

	-- Roster expansion, Saltwater (2026-12-18; reports/Mutation stacking and roster expansion.md,
	-- section 5 art ladder). Silhouette first: each species has one outline no tier-mate shares,
	-- because the Index draws uncaught fish as solid silhouettes. Each rarity step adds one kind
	-- of feedback: Common / Uncommon clean shapes (no Neon); Rare one distinctive feature; Epic
	-- an outline-breaking appendage; Legendary authored Neon seams on Head / Body / Tail bones
	-- (mutation tinting recolours *Fin and Lure bones and skips other Neon, so the glow survives
	-- every mutation); Mythic and Secret add 2-4 small Neon "orbit" voxels standing off the
	-- body plus a crown or halo. The orbit voxels are welded (static); a client orbit / juggle
	-- animation is a follow-up. All opaque, SmoothPlastic + Neon only, light Neon colours.
	fish({
		-- Big wide head, a tapering mottled body and fan pectorals spread like a hand of cards.
		id = "TidepoolSculpin",
		biome = "Saltwater",
		length = 1.8,
		colors = { P = rgb(176, 84, 62), S = rgb(236, 200, 172), A = rgb(92, 42, 34) },
		body = { 2.4, 2.2, 4.2 },
		head = { 3.2, 2.4, 2.2 },
		headY = 0.1,
		tail = { 1.4, 1.4, 2.0 },
		tailFin = { 2.4, 1.6 },
		tailStyle = "round",
		dorsal = { 1.2, 3.0, -0.4 },
		dorsalColor = "A",
		finColor = "S",
		pectoral = { 2.0, 2.2, -1.0, -0.5 },
		finExtras = {
			{ 1.8, 0.32, 0.25, -0.1, 0, -0.6, "A" },
			{ 1.8, 0.32, 0.25, -0.1, 0, 0.3, "A" },
		},
		eye = { 0.7, 0.75, -0.2 },
		extras = {
			Head = {
				{ 0.4, 0.3, 0.3, 1.75, 0.2, 0.6, "A", "m" },
				{ 2.4, 0.4, 0.4, 0, -0.75, -1.15, "S" },
				{ 0.2, 0.4, 0.4, 1.62, -0.3, 0.3, "A", "m" },
			},
			Body = {
				{ 0.15, 0.6, 0.7, 1.22, 0.4, -1.0, "A", "m" },
				{ 0.15, 0.5, 0.6, 1.22, -0.2, 0.6, "A", "m" },
				{ 0.8, 0.15, 0.8, 0.3, 1.12, 0.8, "A" },
			},
		},
	}),
	fish({
		-- Small white goby with peppermint bands, two dorsals and big eyes.
		id = "CandystripeGoby",
		biome = "Saltwater",
		length = 1.4,
		colors = { P = rgb(250, 246, 240), S = rgb(255, 222, 222), A = rgb(226, 56, 76) },
		body = { 1.8, 1.8, 5.0 },
		belly = false,
		head = { 1.7, 1.7, 1.8 },
		tail = { 1.2, 1.4, 1.6 },
		tailFin = { 2.0, 1.4 },
		tailStyle = "round",
		dorsal = { 1.2, 1.4, -1.2 },
		finColor = "A",
		pectoral = { 1.0, 0.9, -1.6, -0.5 },
		eye = { 0.6, 0.45, -0.1 },
		extras = {
			Head = { { 1.76, 1.76, 0.3, 0, 0, 0.45, "A" } },
			Body = {
				{ 1.86, 1.86, 0.45, 0, 0, -1.4, "A" },
				{ 1.86, 1.86, 0.45, 0, 0, 0.1, "A" },
				{ 1.86, 1.86, 0.45, 0, 0, 1.6, "A" },
				{ 0.3, 1.0, 1.4, 0, 1.4, 1.3, "A" },
				{ 1.2, 0.3, 2.0, 0, -1.0, 1.0, "S" },
			},
			Tail = { { 1.26, 1.46, 0.3, 0, 0, 0.2, "A" } },
		},
	}),
	fish({
		-- A hermit crab living in a blue bottle cap with a crimped silver rim instead of a shell:
		-- eye stalks, antennae, claws (the pectorals) reaching forward, walking legs.
		id = "BottlecapHermitCrab",
		biome = "Saltwater",
		length = 1.5,
		colors = { P = rgb(236, 108, 72), S = rgb(64, 128, 212), A = rgb(226, 228, 234), C = rgb(255, 204, 176) },
		body = { 3.0, 1.6, 3.0 },
		bodyColor = "S",
		belly = false,
		head = { 1.6, 1.2, 1.4 },
		headY = -0.3,
		headColor = "P",
		eye = false,
		tail = { 1.2, 0.9, 0.9 },
		tailColor = "P",
		tailFin = { 1.0, 0.8 },
		tailStyle = "round",
		tailFinColor = "C",
		dorsal = { 0.5, 1.0, 0.6 },
		dorsalColor = "A",
		finColor = "P",
		finThick = 0.6,
		pectoral = { 0.8, 1.6, -1.4, -0.6 },
		finExtras = {
			{ 0.7, 0.6, 0.7, 0, 0, -1.1, "P" },
			{ 0.2, 0.35, 0.8, -0.2, 0, -1.8, "C" },
			{ 0.2, 0.35, 0.6, 0.2, 0, -1.7, "C" },
		},
		extras = {
			Head = {
				{ 0.2, 0.9, 0.2, 0.4, 0.95, -0.3, "P", "m" },
				{ 0.35, 0.35, 0.35, 0.4, 1.55, -0.35, "K", "m" },
				{ 0.12, 0.12, 1.0, 0.2, 0.3, -1.1, "C", "m" },
			},
			Body = {
				{ 3.2, 1.0, 0.25, 0, -0.1, -1.55, "A" },
				{ 3.2, 1.0, 0.25, 0, -0.1, 1.55, "A" },
				{ 0.25, 1.0, 3.2, 1.55, -0.1, 0, "A", "m" },
				{ 1.8, 0.15, 1.8, 0, 0.85, 0, "W" },
				{ 0.25, 0.7, 0.25, 1.1, -1.0, -1.2, "P", "m" },
				{ 0.25, 0.7, 0.25, 1.3, -1.0, -0.6, "P", "m" },
			},
		},
	}),
	fish({
		-- Purple mantle with yellow skirt fins down both sides (scalloped), white-tipped arms
		-- bunched in front, big eyes and dark mottles.
		id = "FlamboyantCuttlefish",
		biome = "Saltwater",
		length = 2.4,
		colors = { P = rgb(150, 70, 170), S = rgb(255, 214, 90), A = rgb(244, 240, 236), D = rgb(98, 40, 122) },
		body = { 2.4, 1.8, 4.4 },
		head = { 2.0, 1.6, 1.4 },
		headY = -0.1,
		eye = { 0.7, 0.35, 0 },
		tail = { 1.6, 1.2, 0.9 },
		dorsal = { 0.4, 3.4, 0 },
		dorsalColor = "S",
		finColor = "S",
		finThick = 0.25,
		pectoral = { 0.7, 4.2, 0.2, -0.3 },
		finExtras = {
			{ 0.3, 0.27, 0.5, -0.25, 0, -1.4, "D" },
			{ 0.3, 0.27, 0.5, -0.25, 0, 0, "D" },
			{ 0.3, 0.27, 0.5, -0.25, 0, 1.4, "D" },
		},
		extras = {
			Head = {
				{ 0.3, 0.3, 1.4, 0.55, -0.2, -1.3, "P", "m" },
				{ 0.3, 0.3, 1.1, 0.2, -0.5, -1.2, "P", "m" },
				{ 0.3, 0.3, 0.3, 0.55, -0.2, -2.15, "A", "m" },
				{ 0.3, 0.3, 0.3, 0.2, -0.5, -1.9, "A", "m" },
			},
			Body = {
				{ 0.15, 0.6, 0.8, 1.22, 0.35, -1.0, "D", "m" },
				{ 0.15, 0.5, 0.7, 1.22, 0.1, 0.9, "D", "m" },
				{ 1.4, 0.15, 3.6, 0, 0.95, 0, "D" },
			},
		},
	}),
	fish({
		-- Serpentine olive moray: gaping toothy jaw, dark speckles, a crest from neck to tail.
		id = "SpeckledMoray",
		biome = "Saltwater",
		length = 3.2,
		colors = { P = rgb(196, 172, 74), S = rgb(240, 228, 172), A = rgb(52, 46, 30) },
		body = { 1.6, 1.9, 4.0 },
		head = { 1.6, 1.8, 2.0 },
		headY = 0.1,
		jaw = { 0.6, 1.8 },
		jawWidth = 1.4,
		jawOverlap = 0.05,
		tail = { 1.5, 1.7, 2.6 },
		tailSegments = 3,
		taper = 0.82,
		tailFin = { 1.2, 1.0 },
		tailStyle = "round",
		dorsal = { 0.5, 3.8, 0 },
		pectoral = { 0.4, 0.5, -1.4, -0.2 },
		eye = { 0.45, 0.45, -0.3 },
		extras = {
			Head = {
				{ 0.15, 0.35, 0.15, 0.5, -0.95, -0.6, "T", "m" },
				{ 0.15, 0.35, 0.15, 0.5, -0.95, 0.1, "T", "m" },
				{ 0.2, 0.3, 0.3, 0.82, 0.1, 0.6, "A", "m" },
			},
			Jaw = { { 0.15, 0.3, 0.15, 0.5, 0.45, -0.4, "T", "m" } },
			Body = {
				{ 0.15, 0.35, 0.35, 0.82, 0.5, -1.2, "A", "m" },
				{ 0.15, 0.3, 0.3, 0.82, -0.2, -0.2, "A", "m" },
				{ 0.15, 0.35, 0.35, 0.82, 0.4, 0.9, "A", "m" },
			},
			Tail = {
				{ 0.3, 0.4, 2.4, 0, 1.0, 0, "P" },
				{ 0.15, 0.3, 0.3, 0.77, 0.2, 0.3, "A", "m" },
			},
			Tail2 = { { 0.3, 0.35, 2.4, 0, 0.85, 0, "P" } },
			Tail3 = { { 0.25, 0.3, 2.4, 0, 0.7, 0, "P" } },
		},
	}),
	fish({
		-- A yellow box with blue spots: horns forward over the eyes and back under the tail,
		-- a puckered orange mouth and a fan tail.
		id = "LonghornCowfish",
		biome = "Saltwater",
		length = 1.9,
		colors = { P = rgb(250, 210, 60), S = rgb(255, 240, 182), A = rgb(44, 96, 168), M = rgb(236, 130, 60) },
		body = { 3.0, 2.8, 3.6 },
		head = { 2.6, 2.4, 1.4 },
		tail = { 0.8, 0.9, 1.0 },
		tailFin = { 2.2, 1.6 },
		tailStyle = "round",
		dorsal = { 0.6, 0.9, 1.0 },
		finColor = "S",
		pectoral = { 0.7, 0.8, -1.0, -0.2 },
		eye = { 0.75, 0.55, 0.1 },
		extras = {
			Head = {
				{ 0.4, 0.4, 1.8, 0.75, 1.3, -1.2, "P", "m" },
				{ 0.7, 0.5, 0.4, 0, -0.6, -0.85, "M" },
			},
			Body = {
				{ 0.4, 0.4, 1.6, 1.1, -1.5, 2.4, "P", "m" },
				{ 0.15, 0.45, 0.45, 1.52, 0.7, -0.9, "A", "m" },
				{ 0.15, 0.4, 0.4, 1.52, -0.3, 0.2, "A", "m" },
				{ 0.15, 0.45, 0.45, 1.52, 0.6, 1.2, "A", "m" },
				{ 0.5, 0.15, 0.5, -0.6, 1.47, 0, "A" },
				{ 0.5, 0.15, 0.5, 0.7, 1.47, -0.8, "A" },
			},
		},
	}),
	fish({
		-- Barreleye: a pale "glass" dome over the head, built as an open frame (opaque posts
		-- and a lid, no transparency) so the two green tube eyes inside stay visible; a tiny
		-- mouth, nostrils that pass for eyes and big pale fan fins.
		id = "LanterneyeSpookfish",
		biome = "Saltwater",
		length = 3.0,
		colors = { P = rgb(58, 64, 98), S = rgb(212, 228, 240), A = rgb(140, 255, 170), G = rgb(70, 160, 110) },
		body = { 1.8, 2.0, 4.4 },
		head = { 2.0, 1.4, 2.2 },
		headY = -0.2,
		eye = false,
		tail = { 1.2, 1.4, 1.8 },
		tailFin = { 2.6, 1.6 },
		dorsal = { 0.9, 1.2, 1.0 },
		finColor = "S",
		pectoral = { 1.6, 1.4, -0.8, -0.4 },
		extras = {
			Head = {
				{ 1.8, 0.25, 2.0, 0, 2.15, 0, "S" },
				{ 0.25, 1.5, 0.25, 0.78, 1.4, -0.88, "S", "m" },
				{ 0.25, 1.5, 0.25, 0.78, 1.4, 0.88, "S", "m" },
				{ 0.5, 1.0, 0.5, 0.4, 1.2, 0, "G", "m" },
				{ 0.5, 0.3, 0.5, 0.4, 1.85, 0, "A", "mn" },
				{ 0.8, 0.4, 0.5, 0, -0.45, -1.2, "P" },
				{ 0.2, 0.3, 0.3, 1.02, -0.1, -0.6, "K", "m" },
			},
			Body = { { 0.15, 0.4, 3.6, 0.92, 0.5, 0, "S", "m" } },
		},
	}),
	fish({
		-- Mostly mouth: a long upper jaw over a huge hinged pouch, a tiny eye at the snout tip,
		-- a slim body and a whip tail ending in a pink light.
		id = "PelicanGulper",
		biome = "Saltwater",
		length = 5.0,
		colors = { P = rgb(30, 30, 42), S = rgb(74, 66, 94), A = rgb(255, 120, 160) },
		body = { 1.6, 1.8, 3.0 },
		belly = false,
		head = { 2.2, 1.2, 3.6 },
		headY = 0.4,
		jaw = { 1.0, 3.6 },
		jawWidth = 2.0,
		jawOverlap = 0.1,
		tail = { 1.0, 1.0, 3.0 },
		tailSegments = 3,
		taper = 0.6,
		tailFin = { 0.6, 0.8 },
		tailStyle = "round",
		dorsal = { 0.5, 1.8, 0.6 },
		pectoral = { 0.6, 0.6, -0.8, -0.3 },
		eye = { 0.35, 0.3, -1.4, color = "W" },
		extras = {
			Jaw = {
				{ 2.4, 1.4, 3.0, 0, -0.8, 0.2, "S" },
				{ 1.6, 0.6, 2.2, 0, -1.7, 0.4, "S" },
			},
			Head = { { 2.3, 0.2, 3.4, 0, -0.55, 0, "K" } },
			Tail = { { 0.2, 0.3, 2.6, 0, 0.6, 0, "S" } },
			Tail2 = { { 0.15, 0.25, 2.6, 0, 0.4, 0, "S" } },
			Tail3 = { { 0.4, 0.4, 0.4, 0, 0, 1.3, "A", "n" } },
		},
	}),
	fish({
		-- Giant isopod: a flat lilac shell of overlapping plates, side lappets, walking legs,
		-- long antennae and a fan of tail plates.
		id = "TrenchIsopod",
		biome = "Saltwater",
		length = 2.6,
		colors = { P = rgb(204, 194, 212), S = rgb(150, 140, 162), A = rgb(118, 108, 132) },
		body = { 3.2, 1.6, 4.4 },
		belly = false,
		head = { 2.4, 1.2, 1.2 },
		headY = -0.1,
		eye = { 0.5, 0.15, 0, color = "K" },
		tail = { 2.4, 1.2, 1.2 },
		tailFin = { 3.0, 1.4 },
		tailStyle = "fluke",
		tailFinColor = "S",
		dorsal = { 0.3, 3.6, 0 },
		dorsalColor = "A",
		finColor = "S",
		pectoral = { 0.9, 0.6, -1.8, -0.7 },
		extras = {
			Head = {
				{ 0.15, 0.15, 2.0, 0.8, 0.2, -1.5, "S", "m" },
				{ 0.15, 0.15, 1.2, 0.4, 0.1, -1.1, "A", "m" },
			},
			Body = {
				{ 3.4, 0.45, 0.5, 0, 0.7, -1.6, "A" },
				{ 3.4, 0.45, 0.5, 0, 0.7, -0.55, "A" },
				{ 3.4, 0.45, 0.5, 0, 0.7, 0.5, "A" },
				{ 3.4, 0.45, 0.5, 0, 0.7, 1.55, "A" },
				{ 0.4, 0.5, 0.8, 1.75, -0.2, -1.1, "P", "m" },
				{ 0.4, 0.5, 0.8, 1.75, -0.2, 0, "P", "m" },
				{ 0.4, 0.5, 0.8, 1.75, -0.2, 1.1, "P", "m" },
				{ 0.2, 0.6, 0.2, 1.3, -1.05, -0.6, "S", "m" },
				{ 0.2, 0.6, 0.2, 1.3, -1.05, 0.4, "S", "m" },
				{ 0.2, 0.6, 0.2, 1.3, -1.05, 1.4, "S", "m" },
			},
			Tail = { { 2.6, 0.4, 0.5, 0, 0.45, 0, "A" } },
		},
	}),
	fish({
		-- Flying fish: long wing fins with lantern spots (the signature outline), small rear
		-- wings, a long lower tail lobe, a dark-blue back over a silver belly.
		id = "LanternwingGlider",
		biome = "Saltwater",
		length = 3.2,
		colors = { P = rgb(42, 92, 172), S = rgb(222, 236, 250), A = rgb(255, 226, 120), D = rgb(26, 58, 120) },
		body = { 1.8, 2.0, 5.0 },
		head = { 1.7, 1.8, 1.8 },
		tail = { 1.2, 1.4, 1.6 },
		tailFin = { 3.4, 2.0 },
		tailFinColor = "D",
		dorsal = { 0.8, 1.4, 0.8 },
		dorsalColor = "D",
		finColor = "P",
		pectoral = { 4.6, 2.6, -0.8, 0.5 },
		finExtras = {
			{ 4.2, 0.32, 0.15, -0.1, 0, -0.8, "S" },
			{ 4.2, 0.32, 0.15, -0.1, 0, 0.1, "S" },
			{ 2.6, 0.32, 0.6, -0.6, 0, 1.5, "P" },
			{ 0.5, 0.5, 0.5, -2.3, 0, -1.1, "A", "n" },
			{ 0.4, 0.4, 0.4, -1.0, 0, 1.0, "A", "n" },
		},
		eye = { 0.7, 0.4, -0.2 },
		extras = {
			Head = { { 1.76, 0.4, 1.86, 0, 0.75, 0, "D" } },
			Body = {
				{ 1.86, 0.5, 4.8, 0, 0.8, 0, "D" },
				{ 1.6, 0.2, 1.2, 1.7, -0.5, 1.6, "P", "m" },
				{ 0.4, 0.4, 0.4, 2.4, -0.5, 1.9, "A", "mn" },
			},
			TailFin = { { 0.3, 0.8, 1.2, 0, -1.4, 1.5, "D" } },
		},
	}),
	fish({
		-- Coral-orange octopus: a tall mantle dome crowned with branching pink and teal coral
		-- (the signature outline), horizontal-pupil eyes at the arm base, arms spread to the
		-- sides and trailing behind with pale suckers.
		id = "CoralcrownOctopus",
		biome = "Saltwater",
		length = 3.6,
		colors = {
			P = rgb(222, 104, 82),
			S = rgb(255, 202, 182),
			A = rgb(255, 128, 200),
			C = rgb(110, 222, 200),
			D = rgb(160, 64, 56),
		},
		body = { 3.2, 2.6, 2.6 },
		belly = false,
		head = { 3.4, 3.2, 3.0 },
		headY = 0.6,
		eye = false,
		tail = { 1.8, 1.4, 2.2 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 1.6, 1.4 },
		tailStyle = "round",
		tailFinColor = "D",
		dorsal = { 0.6, 1.4, 0.2 },
		dorsalColor = "D",
		finColor = "P",
		finThick = 0.7,
		pectoral = { 2.4, 0.8, 0.4, -0.9 },
		finExtras = {
			{ 0.8, 0.7, 0.8, -1.2, 0.3, 0.6, "P" },
			{ 0.3, 0.2, 0.3, -0.4, -0.45, 0, "S" },
		},
		extras = {
			Head = {
				{ 0.25, 0.6, 0.6, 1.72, -0.4, 0.4, "S", "m" },
				{ 0.4, 1.4, 0.4, 0, 2.3, 0.2, "A" },
				{ 0.4, 0.4, 1.4, 0, 2.8, -0.3, "A" },
				{ 0.35, 1.0, 0.35, 0, 3.4, -0.8, "A" },
				{ 0.35, 0.8, 0.35, 0, 3.3, 0.7, "A" },
				{ 0.35, 1.2, 0.35, 0.9, 2.2, 0.6, "C", "m" },
				{ 0.9, 0.35, 0.35, 1.35, 2.75, 0.6, "C", "m" },
				{ 0.35, 0.8, 0.35, 1.65, 3.1, 0.6, "C", "m" },
				{ 0.3, 0.6, 0.3, 0.7, 2.0, -0.7, "A", "m" },
			},
			Body = {
				{ 0.45, 0.8, 0.8, 1.62, 0.5, -0.6, "W", "m" },
				{ 0.5, 0.25, 0.7, 1.65, 0.5, -0.6, "K", "m" },
				{ 0.6, 0.6, 4.0, 1.0, -0.9, 2.8, "P", "m" },
				{ 0.25, 0.2, 0.25, 1.0, -1.25, 1.6, "S", "m" },
				{ 0.25, 0.2, 0.25, 1.0, -1.25, 2.8, "S", "m" },
				{ 0.25, 0.2, 0.25, 1.0, -1.25, 4.0, "S", "m" },
			},
			Tail = { { 0.2, 0.15, 0.2, 0, -0.75, 0, "S" } },
		},
	}),
	fish({
		-- Leafy seadragon: a long tube snout, a slim golden body and leaf fronds sprouting up,
		-- down and sideways from every segment (the signature outline). Pale frond tips stand
		-- in for the "mirage" shimmer (opaque blocks, no transparency).
		id = "MirageLeafdragon",
		biome = "Saltwater",
		length = 3.4,
		colors = {
			P = rgb(222, 172, 72),
			S = rgb(250, 232, 172),
			A = rgb(150, 212, 110),
			D = rgb(100, 156, 84),
		},
		body = { 1.4, 1.8, 3.0 },
		head = { 1.2, 1.4, 1.4 },
		headY = 0.4,
		tail = { 1.0, 1.2, 2.0 },
		tailSegments = 3,
		taper = 0.75,
		tailFin = { 1.2, 1.0 },
		tailStyle = "round",
		tailFinColor = "A",
		dorsal = { 0.9, 1.6, 0.2 },
		dorsalColor = "A",
		finColor = "A",
		pectoral = { 0.6, 0.6, -0.8, 0.1 },
		eye = { 0.5, 0.2, 0 },
		extras = {
			Head = {
				{ 0.45, 0.45, 2.2, 0, -0.15, -1.7, "P" },
				{ 0.2, 1.1, 0.7, 0, 1.2, 0.2, "A" },
				{ 0.2, 0.4, 0.5, 0, 1.9, 0.35, "S" },
				{ 1.0, 0.2, 0.5, 0.95, 0.4, 0.3, "D", "m" },
			},
			Body = {
				{ 1.46, 1.86, 0.25, 0, 0, -0.5, "S" },
				{ 1.46, 1.86, 0.25, 0, 0, 0.8, "S" },
				{ 0.2, 1.4, 0.9, 0, -1.6, -0.6, "A" },
				{ 0.2, 0.5, 0.6, 0, -2.5, -0.7, "S" },
				{ 1.5, 0.2, 0.9, 1.4, 0.4, -0.4, "A", "m" },
				{ 0.5, 0.2, 0.6, 2.4, 0.5, -0.4, "S", "m" },
				{ 1.3, 0.2, 0.8, 1.3, -0.6, 1.0, "D", "m" },
			},
			Tail = {
				{ 0.2, 1.2, 0.8, 0, 1.2, 0.2, "A" },
				{ 0.2, 0.4, 0.5, 0, 2.0, 0.3, "S" },
				{ 1.2, 0.2, 0.7, 1.1, -0.4, 0.2, "D", "m" },
			},
			Tail2 = {
				{ 0.2, 1.0, 0.7, 0, -1.0, 0, "A" },
				{ 1.0, 0.2, 0.6, 0.85, 0.3, 0.2, "A", "m" },
			},
			Tail3 = {
				{ 0.2, 0.8, 0.6, 0, 0.75, 0, "A" },
				{ 0.8, 0.2, 0.5, 0.6, -0.2, 0, "D", "m" },
			},
		},
	}),
	fish({
		-- Slate sawshark: a long toothed saw (the signature outline) with pale-cyan Neon
		-- lightning teeth and a Neon lightning bolt down each flank (Head / Body / Tail seams),
		-- barbels under the saw, gill slits, two dorsals and a shark tail.
		id = "MonsoonSawshark",
		biome = "Saltwater",
		length = 6.8,
		colors = { P = rgb(84, 96, 112), S = rgb(222, 228, 234), A = rgb(150, 232, 255), D = rgb(52, 60, 74) },
		body = { 2.6, 2.4, 8.4 },
		head = { 2.2, 1.8, 2.2 },
		headY = 0.1,
		tail = { 1.8, 1.8, 2.6 },
		tailSegments = 2,
		taper = 0.7,
		tailFin = { 3.8, 2.4 },
		dorsal = { 2.0, 2.0, -1.2 },
		dorsalColor = "D",
		finColor = "D",
		pectoral = { 2.8, 1.6, -2.2, -0.8 },
		eye = { 0.45, 0.45, 0.4 },
		extras = {
			Head = {
				{ 1.0, 0.35, 5.6, 0, -0.2, -3.9, "S" },
				{ 0.3, 0.2, 0.35, 0.65, -0.2, -2.0, "A", "mn" },
				{ 0.3, 0.2, 0.35, 0.65, -0.2, -3.1, "A", "mn" },
				{ 0.3, 0.2, 0.35, 0.65, -0.2, -4.2, "A", "mn" },
				{ 0.3, 0.2, 0.35, 0.65, -0.2, -5.3, "A", "mn" },
				{ 0.3, 0.2, 0.35, 0.65, -0.2, -6.4, "A", "mn" },
				{ 0.15, 0.9, 0.15, 0.3, -0.75, -3.6, "S", "m" },
			},
			Body = {
				{ 2.8, 0.4, 7.8, 0, 1.0, 0, "D" },
				{ 0.15, 0.8, 0.15, 1.32, 0.1, -3.7, "D", "m" },
				{ 0.15, 0.8, 0.15, 1.32, 0.1, -3.3, "D", "m" },
				{ 0.15, 0.8, 0.15, 1.32, 0.1, -2.9, "D", "m" },
				{ 0.12, 0.25, 1.8, 1.32, 0.55, -1.7, "A", "mn" },
				{ 0.12, 0.9, 0.25, 1.32, 0.2, -0.9, "A", "mn" },
				{ 0.12, 0.25, 1.8, 1.32, -0.15, -0.1, "A", "mn" },
				{ 0.12, 0.9, 0.25, 1.32, -0.5, 0.7, "A", "mn" },
				{ 0.12, 0.25, 1.4, 1.32, -0.85, 1.3, "A", "mn" },
				{ 0.3, 1.2, 1.2, 0, 1.6, 2.6, "D" },
			},
			Tail = { { 0.12, 0.2, 2.2, 0.92, 0.2, 0, "A", "mn" } },
			TailFin = { { 0.3, 1.0, 1.6, 0, 1.8, 1.8, "D" } },
		},
	}),
	fish({
		-- Ammonite: a coiled cream shell with tiger bands round the coil (the signature
		-- outline), a keel, Neon pearl-lustre sutures tracing the whorl (Body seams), a crown
		-- with a Neon pearl, and a hooded soft body with tentacles at the aperture.
		id = "PearlkingAmmonite",
		biome = "Saltwater",
		length = 4.2,
		colors = {
			P = rgb(238, 208, 172),
			S = rgb(196, 130, 92),
			A = rgb(255, 250, 236),
			D = rgb(150, 92, 62),
			L = rgb(226, 156, 132),
		},
		body = { 3.0, 4.4, 4.0 },
		belly = false,
		head = { 2.4, 1.8, 1.4 },
		headY = -1.0,
		headColor = "L",
		eye = { 0.55, 0.35, 0, color = "K" },
		tail = { 2.0, 2.2, 0.8 },
		dorsal = { 1.2, 2.6, 1.0 },
		dorsalColor = "D",
		finColor = "L",
		pectoral = { 0.9, 0.7, -1.6, -1.6 },
		extras = {
			Head = {
				{ 2.6, 0.5, 1.6, 0, 0.9, 0.1, "D" },
				{ 0.3, 0.3, 2.0, 0.8, -0.5, -1.6, "L", "m" },
				{ 0.3, 0.3, 1.6, 0.35, -0.7, -1.4, "L", "m" },
				{ 0.3, 0.3, 1.8, 0.6, -0.2, -1.5, "L", "m" },
			},
			Body = {
				{ 2.8, 0.9, 3.4, 0, 2.5, 0.3, "P" },
				{ 2.8, 3.6, 0.9, 0, 0.4, 2.35, "P" },
				{ 3.2, 1.8, 1.8, 0, 0.5, 0.5, "S" },
				{ 3.3, 0.9, 0.9, 0, 0.5, 0.5, "D" },
				{ 0.12, 1.2, 0.35, 1.52, 1.7, 0.5, "S", "m" },
				{ 0.12, 0.35, 1.4, 1.52, 0.5, -1.2, "S", "m" },
				{ 0.12, 1.2, 0.35, 1.52, -0.9, 0.5, "S", "m" },
				{ 0.12, 0.2, 2.6, 1.54, -1.7, 0.2, "A", "mn" },
				{ 0.12, 2.6, 0.2, 1.54, 0.3, -1.85, "A", "mn" },
				{ 0.12, 0.2, 2.4, 1.54, 2.05, 0.4, "A", "mn" },
				{ 1.4, 0.3, 1.4, 0, 3.15, -1.1, "T" },
				{ 0.3, 0.6, 0.3, 0.55, 3.6, -1.65, "T", "m" },
				{ 0.3, 0.6, 0.3, 0.55, 3.6, -0.55, "T", "m" },
				{ 0.8, 0.8, 0.8, 0, 3.7, -1.1, "A", "n" },
			},
		},
	}),
	fish({
		-- Silver ribbon: a tall, thin body over three tail segments, a red crest from brow to
		-- tail tip, long red "oar" rays under the chest, and a lighthouse beacon on its brow
		-- (Neon lamp and pale-blue Neon lateral seams on Head / Body / Tail bones).
		id = "LighthouseOarfish",
		biome = "Saltwater",
		length = 8.6,
		colors = {
			P = rgb(202, 212, 228),
			S = rgb(242, 246, 252),
			A = rgb(255, 232, 150),
			R = rgb(226, 72, 84),
			N = rgb(170, 230, 255),
			D = rgb(70, 80, 100),
		},
		body = { 1.0, 2.4, 5.0 },
		head = { 1.0, 2.2, 1.6 },
		tail = { 0.9, 2.2, 4.0 },
		tailSegments = 3,
		taper = 0.85,
		tailFin = { 1.4, 1.0 },
		tailStyle = "round",
		tailFinColor = "R",
		dorsal = { 0.8, 4.8, 0 },
		dorsalColor = "R",
		finColor = "R",
		pectoral = { 0.6, 0.5, -1.8, -0.5 },
		eye = { 0.5, 0.3, -0.2 },
		extras = {
			Head = {
				{ 0.25, 1.8, 0.4, 0, 1.9, 0.4, "R" },
				{ 0.25, 0.4, 1.4, 0, 2.9, 0.9, "R" },
				{ 0.8, 0.3, 0.8, 0, 1.25, -0.3, "D" },
				{ 0.6, 0.6, 0.6, 0, 1.7, -0.3, "A", "n" },
				{ 0.8, 0.3, 0.8, 0, 2.15, -0.3, "D" },
				{ 0.15, 0.15, 1.2, 0.55, -0.3, 0.2, "N", "mn" },
			},
			Body = {
				{ 0.2, 2.6, 0.25, 0.2, -2.4, -1.8, "R", "m" },
				{ 0.3, 0.4, 0.5, 0.2, -3.85, -1.8, "R", "m" },
				{ 0.15, 0.2, 4.8, 0.55, 0.1, 0, "N", "mn" },
				{ 0.15, 0.3, 0.3, 0.55, 0.7, -1.4, "D", "m" },
				{ 0.15, 0.3, 0.3, 0.55, -0.4, 0.6, "D", "m" },
			},
			Tail = {
				{ 0.25, 0.8, 3.8, 0, 1.5, 0, "R" },
				{ 0.15, 0.2, 3.8, 0.5, 0.1, 0, "N", "mn" },
			},
			Tail2 = {
				{ 0.25, 0.7, 3.8, 0, 1.3, 0, "R" },
				{ 0.15, 0.2, 3.8, 0.43, 0.05, 0, "N", "mn" },
			},
			Tail3 = { { 0.25, 0.6, 3.6, 0, 1.15, 0, "R" } },
		},
	}),
	fish({
		-- The island-turtle: a rock shell carrying a sand-and-grass island with a palm and a
		-- treasure chest (the signature outline), a gold crown with a Neon gem on its head,
		-- Neon sea-glass seams round the shell rim and three Neon orbit motes off the body.
		id = "Aspidochelone",
		biome = "Saltwater",
		length = 9.4,
		colors = {
			P = rgb(70, 112, 102),
			S = rgb(150, 132, 98),
			A = rgb(255, 226, 120),
			D = rgb(96, 84, 64),
			Y = rgb(236, 214, 160),
			G = rgb(84, 168, 84),
			L = rgb(128, 90, 52),
			N = rgb(160, 240, 220),
		},
		body = { 6.0, 2.4, 6.4 },
		bodyColor = "S",
		belly = false,
		head = { 1.8, 1.6, 2.2 },
		headY = -0.4,
		headColor = "P",
		tail = { 0.9, 0.8, 1.4 },
		tailColor = "P",
		dorsal = { 1.2, 1.2, 2.2 },
		dorsalColor = "D",
		finColor = "P",
		finThick = 0.6,
		pectoral = { 3.4, 2.2, -1.6, -0.8 },
		finExtras = { { 1.4, 0.55, 1.0, -1.6, 0, 0.7, "P" } },
		eye = { 0.45, 0.3, -0.3 },
		extras = {
			Head = {
				{ 1.2, 0.5, 0.6, 0, -0.45, -1.1, "D" },
				{ 1.4, 0.3, 1.4, 0, 0.95, 0.2, "A" },
				{ 0.3, 0.5, 0.3, 0.55, 1.35, -0.35, "A", "m" },
				{ 0.3, 0.5, 0.3, 0.55, 1.35, 0.75, "A", "m" },
				{ 0.35, 0.35, 0.35, 0, 1.3, -0.4, "N", "n" },
			},
			Body = {
				{ 6.4, 0.5, 6.8, 0, -1.0, 0, "D" },
				{ 0.15, 0.25, 6.0, 3.12, -0.5, 0, "N", "mn" },
				{ 6.0, 0.25, 0.15, 0, -0.5, -3.32, "N", "n" },
				{ 4.6, 0.8, 4.8, 0, 1.6, 0, "Y" },
				{ 3.2, 0.5, 3.2, 0.3, 2.2, 0.3, "G" },
				{ 0.5, 2.8, 0.5, 0.8, 3.8, 0.6, "L" },
				{ 2.8, 0.3, 0.6, 0.8, 5.2, 0.6, "G" },
				{ 0.6, 0.3, 2.8, 0.8, 5.2, 0.6, "G" },
				{ 0.4, 0.4, 0.4, 1.1, 4.9, 0.3, "L" },
				{ 1.0, 0.7, 0.7, -1.2, 2.4, -0.8, "L" },
				{ 1.0, 0.25, 0.7, -1.2, 2.875, -0.8, "A", "n" },
				{ 1.0, 0.8, 1.0, -1.6, 2.2, 1.6, "S" },
				{ 1.6, 0.5, 1.4, 3.4, -0.8, 2.4, "P", "m" },
				-- orbit motes
				{ 0.45, 0.45, 0.45, 4.0, 0.6, -2.6, "N", "n" },
				{ 0.45, 0.45, 0.45, -4.1, 1.2, 1.4, "A", "n" },
				{ 0.45, 0.45, 0.45, 1.6, 0.2, 4.4, "N", "n" },
			},
			Tail = { { 0.5, 0.3, 0.6, 0, 0, 1.0, "P" } },
		},
	}),
	fish({
		-- Three-headed deep serpent: a crowned centre head with a hinged jaw, two side heads on
		-- stepped necks (the signature outline), dorsal spines, pale-aqua Neon seams along the
		-- flanks and tail, and three Neon orbit motes off the body.
		id = "BenthicHydra",
		biome = "Saltwater",
		length = 9.2,
		colors = {
			P = rgb(34, 82, 92),
			S = rgb(122, 192, 182),
			A = rgb(170, 255, 230),
			D = rgb(20, 50, 60),
			Y = rgb(255, 236, 150),
		},
		body = { 4.0, 3.4, 6.0 },
		head = { 2.0, 1.8, 2.8 },
		headY = 1.2,
		jaw = { 0.6, 2.4 },
		jawWidth = 1.6,
		tail = { 3.0, 2.8, 3.6 },
		tailSegments = 3,
		taper = 0.75,
		tailFin = { 3.6, 2.4 },
		tailFinColor = "D",
		dorsal = { 1.6, 2.0, -1.4 },
		dorsalColor = "D",
		finColor = "D",
		pectoral = { 2.6, 1.8, -1.4, -1.2 },
		eye = { 0.45, 0.35, -0.3, color = "Y", neon = true },
		extras = {
			Head = {
				{ 1.8, 0.3, 1.4, 0, 1.05, 0.3, "Y" },
				{ 0.3, 0.7, 0.3, 0.6, 1.5, 0.3, "Y", "mn" },
				{ 0.3, 0.9, 0.3, 0, 1.6, 0.3, "Y", "n" },
				{ 0.2, 0.4, 0.2, 0.5, -1.0, -0.8, "T", "m" },
			},
			Jaw = { { 0.2, 0.35, 0.2, 0.55, 0.45, -0.6, "T", "m" } },
			Body = {
				-- side necks and heads
				{ 1.3, 1.3, 1.6, 1.5, 0.6, -3.4, "P", "m" },
				{ 1.2, 1.2, 1.6, 2.3, 1.1, -4.6, "P", "m" },
				{ 1.6, 1.4, 2.0, 2.9, 1.5, -6.0, "P", "m" },
				{ 1.4, 0.5, 1.8, 2.9, 0.6, -6.2, "S", "m" },
				{ 0.2, 0.4, 0.4, 3.75, 1.8, -6.4, "Y", "mn" },
				{ 0.3, 0.8, 0.3, 2.9, 2.5, -5.5, "D", "m" },
				-- dorsal spines
				{ 0.3, 1.0, 0.6, 0, 2.1, 0.6, "D" },
				{ 0.3, 0.8, 0.6, 0, 2.0, 2.0, "D" },
				-- Neon seam
				{ 0.15, 0.25, 5.4, 2.06, 0.4, 0, "A", "mn" },
				-- orbit motes
				{ 0.45, 0.45, 0.45, 3.3, -1.0, 1.8, "A", "n" },
				{ 0.45, 0.45, 0.45, -3.2, 2.2, 2.6, "A", "n" },
				{ 0.45, 0.45, 0.45, 0.8, 3.6, 3.2, "Y", "n" },
			},
			Tail = {
				{ 0.15, 0.25, 3.4, 1.55, 0.3, 0, "A", "mn" },
				{ 0.3, 0.8, 0.6, 0, 1.7, 0, "D" },
			},
			Tail2 = {
				{ 0.15, 0.2, 3.4, 1.17, 0.2, 0, "A", "mn" },
				{ 0.3, 0.6, 0.5, 0, 1.3, 0, "D" },
			},
			Tail3 = { { 0.15, 0.2, 3.2, 0.88, 0.15, 0, "A", "mn" } },
		},
	}),
	fish({
		-- Secret: a rosy snapper with six fins down one flank and seven down the other (the
		-- LeftFin bone + 5 flank fins, the RightFin bone + 6), its pectorals raised like
		-- juggling hands, three Neon pearls in an arc over its back joined by a dotted trail
		-- (the orbit voxels), a gold Neon lateral seam and a jutting underbite.
		id = "JugglingSnapper",
		biome = "Saltwater",
		length = 5.4,
		colors = {
			P = rgb(236, 88, 92),
			S = rgb(255, 216, 202),
			A = rgb(255, 236, 150),
			D = rgb(176, 52, 64),
			C = rgb(150, 232, 255),
			M = rgb(255, 176, 230),
		},
		body = { 2.6, 3.4, 6.0 },
		head = { 2.4, 3.0, 2.4 },
		headY = 0.1,
		jaw = { 0.7, 2.0 },
		jawWidth = 1.9,
		tail = { 1.6, 2.2, 1.8 },
		tailFin = { 4.6, 2.4 },
		tailFinColor = "D",
		dorsal = { 1.4, 4.4, -0.2 },
		dorsalColor = "D",
		finColor = "D",
		pectoral = { 1.8, 1.0, -1.4, 0.6 },
		eye = { 0.85, 0.55, -0.2 },
		extras = {
			-- six on the left: the pectoral (with its raised "hand") + five flank fins
			LeftFin = {
				{ 0.4, 1.0, 0.8, -0.7, 0.6, 0, "D" },
				{ 0.8, 0.25, 0.5, 0.5, -0.4, 1.2, "S" },
				{ 0.8, 0.25, 0.5, 0.5, -1.1, 1.9, "S" },
				{ 0.8, 0.25, 0.5, 0.5, -0.5, 2.6, "S" },
				{ 0.8, 0.25, 0.5, 0.5, -1.2, 3.3, "S" },
				{ 0.8, 0.25, 0.5, 0.5, -0.6, 4.0, "S" },
			},
			-- seven on the right: the pectoral (with its raised "hand") + six flank fins
			RightFin = {
				{ 0.4, 1.0, 0.8, 0.7, 0.6, 0, "D" },
				{ 0.8, 0.25, 0.5, -0.5, -0.4, 1.1, "S" },
				{ 0.8, 0.25, 0.5, -0.5, -1.1, 1.7, "S" },
				{ 0.8, 0.25, 0.5, -0.5, -0.5, 2.3, "S" },
				{ 0.8, 0.25, 0.5, -0.5, -1.2, 2.9, "S" },
				{ 0.8, 0.25, 0.5, -0.5, -0.6, 3.5, "S" },
				{ 0.8, 0.25, 0.5, -0.5, -1.0, 4.1, "S" },
			},
			DorsalFin = {
				{ 0.3, 0.6, 0.2, 0, 1.0, -1.6, "D" },
				{ 0.3, 0.6, 0.2, 0, 1.0, -0.6, "D" },
				{ 0.3, 0.5, 0.2, 0, 0.95, 0.4, "D" },
			},
			Head = {
				{ 2.2, 0.8, 1.6, 0, 1.6, 0.3, "P" },
				{ 2.0, 0.5, 0.5, 0, -0.4, -1.3, "S" },
			},
			Body = {
				{ 0.12, 0.25, 5.4, 1.32, 0.5, 0, "A", "mn" },
				{ 0.12, 0.5, 0.5, 1.32, 1.1, -1.6, "D", "m" },
				{ 0.12, 0.5, 0.5, 1.32, 1.2, 0.2, "D", "m" },
				{ 0.12, 0.5, 0.5, 1.32, 1.1, 2.0, "D", "m" },
				-- the juggling arc: three Neon pearls and a dotted trail between them
				{ 0.7, 0.7, 0.7, -2.9, 2.6, -1.2, "A", "n" },
				{ 0.7, 0.7, 0.7, 0.3, 4.6, -0.8, "C", "n" },
				{ 0.7, 0.7, 0.7, 3.0, 3.2, -0.4, "M", "n" },
				{ 0.3, 0.3, 0.3, -1.8, 3.8, -1.0, "W" },
				{ 0.3, 0.3, 0.3, -0.8, 4.4, -0.9, "W" },
				{ 0.3, 0.3, 0.3, 1.4, 4.4, -0.6, "W" },
				{ 0.3, 0.3, 0.3, 2.4, 3.9, -0.5, "W" },
			},
		},
	}),

	-- THERMAL (the Ember Grotto, plan 3.2) ------------------------------------------------------
	fish({
		-- Slim sulfur-yellow sprat: ochre back stripe and pale mineral speckles.
		id = "SulfurSprat",
		biome = "Thermal",
		length = 1.7,
		colors = { P = rgb(232, 206, 84), S = rgb(252, 244, 206), A = rgb(150, 112, 40) },
		body = { 2, 2.6, 6 },
		head = { 1.8, 2.2, 2 },
		tail = { 1.2, 1.6, 2 },
		tailFin = { 3.4, 2 },
		dorsal = { 1.2, 1.6, -0.2 },
		pectoral = { 1.1, 1, -1.6, -0.6 },
		eye = { 0.7, 0.3, -0.2 },
		extras = {
			Body = {
				{ 1.6, 0.3, 5.4, 0, 1.3, 0, "A" },
				{ 0.15, 0.4, 0.4, 1.02, 0.6, -1.6, "S", "m" },
				{ 0.15, 0.3, 0.3, 1.02, 0.2, 0.6, "S", "m" },
				{ 0.15, 0.4, 0.4, 1.02, 0.7, 1.8, "S", "m" },
			},
			Head = { { 1.2, 0.8, 0.5, 0, -0.4, -1.2, "S" } },
		},
	}),
	fish({
		-- Domed terracotta shell with mineral-teal scute seams and white steam vents on top;
		-- the "fins" are paddle flippers (a hind pair rides on each front flipper).
		id = "SteamshellTerrapin",
		biome = "Thermal",
		length = 2.4,
		colors = { P = rgb(186, 104, 64), S = rgb(238, 222, 190), A = rgb(64, 190, 176), D = rgb(116, 128, 88) },
		body = { 4.4, 1.8, 4.6 },
		head = { 1.4, 1.2, 1.4 },
		headColor = "D",
		headY = -0.2,
		tail = { 0.7, 0.6, 0.9 },
		tailColor = "D",
		tailFin = { 0.8, 0.6 },
		tailStyle = "round",
		tailFinColor = "D",
		dorsal = { 0.7, 3.4, 0 },
		dorsalColor = "P",
		finColor = "D",
		finThick = 0.5,
		pectoral = { 2.0, 1.2, -1.2, -0.7 },
		finExtras = { { 1.4, 0.5, 1.0, -0.3, 0, 2.6, "D" } },
		eye = { 0.35, 0.15, -0.2, color = "K" },
		extras = {
			Body = {
				{ 3.6, 0.8, 3.8, 0, 1.2, 0, "P" },
				{ 2.2, 0.5, 2.4, 0, 1.8, 0, "P" },
				{ 3.62, 0.12, 0.2, 0, 1.25, -0.8, "A" },
				{ 3.62, 0.12, 0.2, 0, 1.25, 0.8, "A" },
				{ 0.2, 0.12, 3.82, 0.9, 1.25, 0, "A", "m" },
				{ 0.3, 0.4, 0.3, 0.7, 2.2, -0.5, "W", "m" },
				{ 0.3, 0.4, 0.3, 0, 2.2, 0.6, "W" },
			},
			Head = { { 1.0, 0.4, 0.4, 0, -0.35, -0.8, "S" } },
		},
	}),
	fish({
		-- Smokestack Eelpout: a pale pink vent eelpout with a soot-dark cap and soot spots
		-- down its flanks from the smoker plumes; magma-orange eyes.
		id = "GeyserEel",
		biome = "Thermal",
		length = 5.6,
		colors = { P = rgb(226, 170, 162), S = rgb(248, 230, 224), A = rgb(255, 128, 48), D = rgb(58, 56, 66) },
		body = { 1.8, 2, 5 },
		head = { 1.8, 1.8, 2.2 },
		jaw = { 0.5, 2.0 },
		jawWidth = 1.4,
		tail = { 1.6, 1.8, 3.2 },
		tailSegments = 3,
		taper = 0.8,
		tailFin = { 1.6, 1.4 },
		tailStyle = "round",
		dorsal = { 0.6, 4.4, 0.4 },
		pectoral = { 0.9, 0.8, -1.8, -0.3 },
		eye = { 0.45, 0.4, -0.4, color = "A", neon = true },
		extras = {
			Body = {
				{ 0.15, 0.4, 0.4, 0.92, 0.3, -1.6, "D", "m" },
				{ 0.15, 0.4, 0.4, 0.92, 0.3, 0, "D", "m" },
				{ 0.15, 0.4, 0.4, 0.92, 0.3, 1.6, "D", "m" },
			},
			Head = { { 1.2, 0.6, 1.0, 0, 0.3, -1.4, "D" } },
			Tail = {
				{ 0.4, 0.5, 2.8, 0, 1.05, 0, "P" },
				{ 0.15, 0.35, 0.35, 0.82, 0.3, 0, "D", "m" },
			},
			Tail2 = {
				{ 0.35, 0.45, 2.8, 0, 0.9, 0, "P" },
				{ 0.15, 0.3, 0.3, 0.66, 0.2, 0, "D", "m" },
			},
			Tail3 = { { 0.3, 0.4, 2.6, 0, 0.75, 0, "P" } },
		},
	}),
	fish({
		-- Ironscale Pupfish: deep-bodied, armoured in dark iron-sulfide scales (like the
		-- scaly-foot snail) with brassy pyrite flecks and glints, a sail dorsal and a fan tail.
		id = "OpalPupfish",
		biome = "Thermal",
		length = 2.2,
		colors = { P = rgb(58, 62, 74), S = rgb(150, 140, 120), A = rgb(206, 176, 98), L = rgb(92, 98, 112) },
		body = { 2.6, 3.4, 4.6 },
		head = { 2.4, 2.8, 1.8 },
		tail = { 1.6, 2.2, 1.4 },
		tailFin = { 3.6, 2.2 },
		tailStyle = "round",
		tailFinColor = "L",
		dorsal = { 1.8, 3.2, 0.2 },
		dorsalColor = "L",
		finColor = "A",
		pectoral = { 1.3, 1.1, -1.2, -0.6 },
		eye = { 0.8, 0.4, -0.2 },
		extras = {
			Body = {
				{ 0.2, 0.8, 0.8, 1.32, 0.8, -1.2, "A", "m" },
				{ 0.2, 0.6, 0.6, 1.32, -0.2, 0.4, "L", "m" },
				{ 0.2, 0.7, 0.7, 1.32, 0.9, 1.5, "A", "m" },
				{ 0.2, 0.3, 0.3, 1.36, 0.2, -0.4, "W", "mn" },
				{ 0.2, 0.3, 0.3, 1.36, 1.3, 0.6, "W", "mn" },
			},
			Head = { { 2.0, 0.8, 0.5, 0, -0.6, -1.0, "S" } },
			DorsalFin = { { 0.3, 0.4, 0.4, 0, 1.0, 0.6, "A", "n" } },
		},
	}),
	fish({
		-- Armoured charcoal sturgeon: shovel snout, barbels, rows of scutes over glowing ember seams.
		id = "CinderSturgeon",
		biome = "Thermal",
		length = 7.0,
		colors = { P = rgb(52, 48, 54), S = rgb(120, 110, 112), A = rgb(255, 112, 36), D = rgb(34, 30, 36) },
		body = { 3.2, 3, 9 },
		head = { 2.8, 2.4, 2.6 },
		headY = -0.2,
		tail = { 2.2, 2.2, 3.2 },
		tailSegments = 2,
		taper = 0.72,
		tailFin = { 4.4, 2.8 },
		dorsal = { 1.4, 1.8, 3.2 },
		finColor = "D",
		pectoral = { 2.2, 1.6, -3.2, -1.2 },
		eye = { 0.45, 0.4, 0.2, color = "A", neon = true },
		extras = {
			Head = {
				{ 2.0, 0.8, 3.2, 0, -0.5, -2.6, "P" },
				{ 1.2, 0.5, 1.0, 0, -0.4, -4.4, "S" },
				{ 0.2, 0.9, 0.2, 0.4, -1.3, -2.6, "S", "m" },
				{ 0.2, 0.9, 0.2, 0.8, -1.3, -2.2, "S", "m" },
				{ 2.4, 0.3, 1.8, 0, 1.25, 0.2, "D" },
			},
			Body = {
				{ 0.18, 0.3, 8.2, 1.62, 0.1, 0, "A", "mn" },
				{ 0.2, 0.2, 7.6, 0.55, 1.52, 0, "A", "mn" },
				{ 1.0, 0.6, 1.2, 0, 1.7, -3.4, "D" },
				{ 1.0, 0.6, 1.2, 0, 1.7, -1.2, "D" },
				{ 1.0, 0.6, 1.2, 0, 1.7, 1.0, "D" },
				{ 0.6, 0.8, 1.0, 1.7, 0.6, -3, "D", "m" },
				{ 0.6, 0.8, 1.0, 1.7, 0.6, -1, "D", "m" },
				{ 0.6, 0.8, 1.0, 1.7, 0.6, 1, "D", "m" },
				{ 0.6, 0.8, 1.0, 1.7, 0.6, 3, "D", "m" },
			},
			Tail = { { 0.6, 0.6, 1.0, 0, 1.3, 0, "D" } },
			TailFin = { { 0.3, 1.2, 1.6, 0, 1.4, 1.4, "D" } },
		},
	}),
	fish({
		-- Ancient lobe-finned titan: rust scales with amber flecks, molten cracks glowing from
		-- its core, fleshy lobed fins, a second dorsal and a three-lobed tail.
		id = "SunforgeCoelacanth",
		biome = "Thermal",
		length = 8.5,
		colors = { P = rgb(120, 54, 36), S = rgb(236, 168, 92), A = rgb(255, 226, 120), D = rgb(78, 34, 26) },
		body = { 4.4, 4.6, 9 },
		head = { 4, 4, 3.6 },
		jaw = { 1.0, 3.4 },
		jawWidth = 3.4,
		tail = { 3.2, 3.6, 3.4 },
		tailSegments = 2,
		taper = 0.78,
		tailFin = { 6, 3.2 },
		dorsal = { 2.8, 2.8, -1.6 },
		finColor = "D",
		finThick = 0.8,
		pectoral = { 3.2, 2.0, -2.6, -1.4 },
		finExtras = { { 1.2, 1.2, 1.4, 1.0, 0, 0, "P" } },
		eye = { 0.9, 0.7, -0.4, color = "A", neon = true },
		extras = {
			Head = {
				{ 4.2, 0.6, 2.6, 0, 2.1, 0.2, "D" },
				{ 0.25, 0.5, 0.5, 2.02, 0.9, 0.6, "S", "m" },
				{ 0.3, 0.7, 0.3, 1.2, -2.3, -1.4, "T", "m" },
			},
			Jaw = {
				{ 0.3, 0.7, 0.3, 1.2, 0.7, -1.2, "T", "m" },
				{ 0.3, 0.6, 0.3, 1.5, 0.65, -0.2, "T", "m" },
			},
			Body = {
				{ 0.6, 1.6, 1.4, 0, -3.0, 1.6, "D" },
				{ 0.6, 1.6, 1.4, 0, 3.0, 2.4, "D" },
				{ 0.25, 0.5, 0.5, 2.22, 1.2, -2.6, "S", "m" },
				{ 0.25, 0.4, 0.4, 2.22, -0.4, -0.6, "S", "m" },
				{ 0.25, 0.6, 0.6, 2.22, 0.8, 1.6, "S", "m" },
				{ 0.25, 0.4, 0.4, 2.22, -1.2, 3.2, "S", "m" },
				{ 0.2, 2.4, 0.25, 2.24, 0, -1.6, "A", "mn" },
				{ 0.2, 0.25, 2.2, 2.24, 1.1, -0.4, "A", "mn" },
				{ 0.2, 2.0, 0.25, 2.24, -0.2, 2.4, "A", "mn" },
				{ 1.6, 0.2, 1.6, 0, 2.32, 0.4, "A", "n" },
			},
			Tail = { { 0.25, 0.5, 0.5, 1.62, 0.6, 0, "S", "m" } },
			TailFin = { { 0.5, 1.0, 1.6, 0, 0, 1.6, "A", "n" } },
		},
	}),
	fish({
		-- Secret (2026-12-18): a basalt flatfish lying flat on the vents (a wide oval disc,
		-- an outline no other Thermal species has), both eyes on top of its head and both
		-- pupils pushed to one side: the side-eye. Heavy lids, one brow raised, a crooked
		-- mouth, a deadpan Neon halo, Neon magma cracks across its back (Body seams), a
		-- fringe of fins all round (LeftFin / RightFin), a fluke tail and three Neon ember
		-- motes off the body (orbit voxels, welded; an orbit animation is a follow-up).
		id = "SideEyeScorchsole",
		biome = "Thermal",
		length = 5.6,
		colors = {
			P = rgb(70, 66, 72),
			S = rgb(196, 186, 178),
			A = rgb(255, 150, 60),
			D = rgb(40, 36, 42),
			E = rgb(255, 186, 110),
			Y = rgb(255, 234, 160),
		},
		body = { 5.0, 1.0, 5.2 },
		head = { 3.6, 0.9, 1.6 },
		headY = 0.05,
		eye = false,
		tail = { 2.0, 0.8, 1.4 },
		tailFin = { 3.2, 1.8 },
		tailStyle = "fluke",
		tailFinColor = "D",
		dorsal = { 0.6, 1.4, 1.6 },
		dorsalColor = "D",
		finColor = "D",
		finThick = 0.25,
		pectoral = { 1.0, 5.6, 0.2, -0.1 },
		finExtras = {
			{ 0.3, 0.3, 0.4, 0.2, 0, -1.8, "A" },
			{ 0.3, 0.3, 0.4, 0.2, 0, 0.2, "A" },
			{ 0.3, 0.3, 0.4, 0.2, 0, 2.2, "A" },
		},
		extras = {
			Head = {
				-- both eyes on top, both looking to the same side, half-lidded
				{ 0.9, 0.8, 0.9, -0.2, 0.8, 0.1, "W" },
				{ 0.9, 0.8, 0.9, -1.3, 0.75, -0.1, "W" },
				{ 0.35, 0.5, 0.5, 0.2, 0.85, 0.05, "K" },
				{ 0.35, 0.5, 0.5, -0.9, 0.8, -0.15, "K" },
				{ 1.0, 0.3, 1.0, -0.2, 1.2, 0.1, "D" },
				{ 1.0, 0.3, 1.0, -1.3, 1.15, -0.1, "D" },
				-- one brow raised
				{ 1.0, 0.2, 0.3, -0.2, 1.75, -0.2, "K" },
				{ 1.0, 0.2, 0.3, -1.3, 1.45, -0.4, "K" },
				-- crooked, unimpressed mouth
				{ 1.2, 0.15, 0.2, 0.8, -0.05, -0.85, "K" },
				{ 0.2, 0.3, 0.2, 1.3, -0.15, -0.85, "K" },
				-- deadpan halo
				{ 1.9, 0.18, 0.18, -0.75, 2.3, -0.9, "Y", "n" },
				{ 1.9, 0.18, 0.18, -0.75, 2.3, 0.9, "Y", "n" },
				{ 0.18, 0.18, 1.9, -1.7, 2.3, 0, "Y", "n" },
				{ 0.18, 0.18, 1.9, 0.2, 2.3, 0, "Y", "n" },
			},
			Body = {
				-- two plates round the block into an oval disc
				{ 4.0, 0.9, 6.4, 0, 0, 0.1, "P" },
				{ 6.0, 0.8, 3.6, 0, 0, 0.2, "P" },
				-- magma cracks
				{ 0.2, 0.12, 2.6, 0.9, 0.53, 0.6, "E", "n" },
				{ 1.4, 0.12, 0.2, 0.3, 0.53, -0.6, "E", "n" },
				{ 0.2, 0.12, 1.4, -0.4, 0.53, -1.2, "E", "n" },
				{ 1.6, 0.12, 0.2, -1.3, 0.53, 1.0, "E", "n" },
				{ 0.2, 0.12, 1.2, -2.0, 0.53, 1.5, "E", "n" },
				{ 0.8, 0.12, 0.8, -1.6, 0.53, -1.0, "D" },
				{ 0.6, 0.12, 0.6, 2.0, 0.53, -0.4, "D" },
				-- ember motes
				{ 0.4, 0.4, 0.4, 2.8, 1.4, -1.8, "E", "n" },
				{ 0.4, 0.4, 0.4, -3.0, 1.0, 1.6, "Y", "n" },
				{ 0.4, 0.4, 0.4, 1.4, 2.0, 2.8, "E", "n" },
			},
			DorsalFin = { { 0.6, 0.2, 0.6, 0, 0.4, 0, "S" } },
		},
	}),
}

-- Instantiation ------------------------------------------------------------------------------

local function ensureFolder(parent, name)
	local found = parent:FindFirstChild(name)
	if not found then
		found = Instance.new("Folder")
		found.Name = name
		found.Parent = parent
	end
	return found
end

local function makePart(name, size, position, color, neon, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Color = color
	part.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function instantiate(rig)
	local spec = rig.spec

	-- Bounding box of the design, to scale it to the species' length.
	local minV = V(math.huge, math.huge, math.huge)
	local maxV = V(-math.huge, -math.huge, -math.huge)
	local function grow(pos, size)
		local half = size / 2
		minV = V(math.min(minV.X, pos.X - half.X), math.min(minV.Y, pos.Y - half.Y), math.min(minV.Z, pos.Z - half.Z))
		maxV = V(math.max(maxV.X, pos.X + half.X), math.max(maxV.Y, pos.Y + half.Y), math.max(maxV.Z, pos.Z + half.Z))
	end
	for _, bone in rig.order do
		grow(bone.pos, bone.size)
		for _, voxel in bone.voxels do
			grow(voxel.pos, voxel.size)
		end
	end
	local scale = spec.length / (maxV.Z - minV.Z)
	local center = (minV + maxV) / 2
	local function place(v)
		return (v - center) * scale
	end
	local function colorOf(key)
		local color = spec.colors[key] or SHARED_COLORS[key]
		assert(color, `{spec.id}: unknown colour key {key}`)
		return color
	end

	local model = Instance.new("Model")
	model.Name = spec.id
	model:SetAttribute("SpeciesId", spec.id)
	model:SetAttribute("RigVersion", 1)
	model:SetAttribute("GeneratedBy", GENERATOR)
	model:SetAttribute("DesignLength", spec.length)

	local root = makePart("RootPart", (maxV - minV) * scale, V(0, 0, 0), colorOf("P"), false, model)
	root.Transparency = 1
	root.Anchored = true
	model.PrimaryPart = root
	local aura = Instance.new("Attachment")
	aura.Name = "AuraAttachment"
	aura.Parent = root

	local parts = { RootPart = root }
	local count = 1
	for _, bone in rig.order do
		local bonePart = makePart(bone.name, bone.size * scale, place(bone.pos), colorOf(bone.color), false, model)
		parts[bone.name] = bonePart
		count += 1
		for _, voxel in bone.voxels do
			local detail =
				makePart("Voxel", voxel.size * scale, place(voxel.pos), colorOf(voxel.color), voxel.neon, bonePart)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bonePart
			weld.Part1 = detail
			weld.Parent = detail
			count += 1
		end
	end

	local motors = 0
	for _, bone in rig.order do
		local part0, part1 = parts[bone.parent], parts[bone.name]
		local pivot = CFrame.new(place(bone.pivot))
		local motor = Instance.new("Motor6D")
		motor.Name = bone.name
		motor.Part0 = part0
		motor.Part1 = part1
		motor.C0 = part0.CFrame:ToObjectSpace(pivot)
		motor.C1 = part1.CFrame:ToObjectSpace(pivot)
		motor.Parent = part0
		motors += 1
	end

	return model, count, motors
end

-- Build ----------------------------------------------------------------------------------------

local assets = ensureFolder(ReplicatedStorage, "Assets")
local creatures = ensureFolder(assets, "Creatures")
ensureFolder(creatures, "Freshwater")
ensureFolder(creatures, "Saltwater")
ensureFolder(creatures, "Thermal")

local recording = ChangeHistoryService:TryBeginRecording("Build VoxelMorph creatures")
local summary = {}
for _, rig in SPECIES do
	local spec = rig.spec
	local folder = creatures[spec.biome]
	local existing = folder:FindFirstChild(spec.id)
	if existing and existing:GetAttribute("GeneratedBy") ~= GENERATOR then
		table.insert(summary, `{spec.id}: SKIPPED (a model not made by this script already exists)`)
	else
		if existing then
			existing:Destroy()
		end
		local model, count, motors = instantiate(rig)
		model.Parent = folder
		table.insert(summary, `{spec.id}: {count} parts, {motors} joints`)
	end
end
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print("[BuildCreatures] " .. table.concat(summary, " | "))
