--!strict
-- Rod-in-hand, fishing line, bobber and water effects for EVERY player in the
-- server, so neighbours can see who is fishing and when someone has a bite.
--
-- The server replicates the Player attributes "RodId", "FishingState" and "RodSkin"
-- (Phase 3.3: a cosmetic finish from Config/Monetization; nil = none).
-- Everything drawn here is local and cosmetic, positioned each frame from the
-- character's hand: nothing is created or simulated on the server.
--
-- Rods and the bobber use the authored models under ReplicatedStorage/Assets
-- (Rods/<RodId>, Props/Bobber) when they exist, and plain blocky stand-ins
-- when they do not, so the game never depends on art being present.
--
-- Performance / streaming (plan 3.5, Config/Performance.Fishing): another player's
-- character may stream out (it keeps its last position while parented to nil), so
-- nothing is drawn for a character that is not in the world. Other players farther
-- than Fishing.RemoteDistance from the camera are not drawn either; their state is
-- still followed so a cast that started out of range does not replay its flick when
-- they come into range. The loop is tagged RII.FishingVisual in the MicroProfiler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Baits = require(Shared.Config.Baits)
local Monetization = require(Shared.Config.Monetization)
local FinishFxConfig = require(Shared.Config.FinishFx)
local CastPose = require(Shared.Config.CastPose)
local Performance = require(Shared.Config.Performance)
local Rarities = require(Shared.Config.Rarities)
local Rods = require(Shared.Config.Rods)
local GearStyles = require(Shared.Config.GearStyles)

local Effects = require(script.Parent.Parent.Visual.Effects)
local FinishFx = require(script.Parent.Parent.Visual.FinishFx)
local Lod = require(script.Parent.Parent.Visual.Lod)
local Kit = require(script.Parent.Parent.UI.Kit)
local AudioController = require(script.Parent.AudioController)

type Visual = {
	rodId: string,
	skinId: string, -- "" = no finish
	styleKey: string, -- worn bobber + line styles (Config/GearStyles); a change rebuilds the visual
	folder: Folder,
	rod: Model, -- parented to `folder` while shown
	handle: BasePart, -- the anchored part we position each frame
	tip: Attachment,
	reel: Motor6D?,
	rodFx: FinishFx.RodFx?, -- rod-finish particles and ribbon (nil = no finish effects)
	aura: FinishFx.Aura?, -- rod-finish effects on the player
	heldSeq: any, -- last HeldSeq seen, so a fresh catch fires the finish's catch burst once
	castTrail: Effects.TrailHandle?,
	trailUntil: number,
	bobber: Model,
	bobberRoot: BasePart,
	line: Beam,
	alert: BillboardGui,
	alertMark: TextLabel,
	alertGlow: TextLabel, -- the larger "!" behind the mark, in the rarity colour
	alertGlowStroke: UIStroke,
	alertGlowPrismatic: UIGradient, -- enabled for Mythic (rainbow) and Secret (scanline) only
	alertRarity: string, -- rarity the glow is painted for; "" = neutral
	baitId: string?,
	baitModel: Model?,
	baitLine: Beam?,
	baitOffset: Vector3,
	baitVel: Vector3,
	lastTipPos: Vector3?,
	baitPhase: number,
	state: string,
	stateAt: number,
	castFrom: Vector3?, -- rod tip when the cast began (start of the arc)
	castPoint: Vector3?, -- where the bobber sits on the water
	landed: boolean,
	lastSplash: number,
	reelAngle: number,
}

local CAST_DISTANCES = { 14, 20, 26, 32 } -- studs out, tried in order
local CAST_ANGLES = { 0, 25, -25, 50, -50, 80, -80, 120, -120, 180 } -- degrees off the facing direction
-- Seconds for the bobber to fly out. Shared with CastPoseController (Config/CastPose) so
-- the arm flick, the rod whip and the bobber landing finish on the same frame.
local CAST_TIME = CastPose.Cast.flightTime
local CAST_ARC = 5 -- peak height of that flight, studs
local CAST_TRAIL_DURATION = 0.45 -- seconds the cast whip trail stays enabled
local CAST_TRAIL_LIFETIME = 0.22
local CAST_TRAIL_DEFAULT_COLOR = Color3.fromRGB(215, 245, 255)
local BITE_SPLASH_INTERVAL = 0.45 -- seconds between splashes while a fish is on
local REEL_SPEED = 16 -- radians per second while a fish is on
local RECENT_CAST_MEMORY = 3 -- seconds a finished cast's position is remembered
local FALLBACK_ROD_LENGTH = 5
local TIER_GEM_SIZE = 0.2 -- studs; the earned rod's rarity gem on a finish rod's grip
local REST_TILT = math.rad(25) -- rod angle above horizontal when idle
local FISHING_TILT = math.rad(50) -- while the line is out
local CAST_BACK_TILT = math.rad(125) -- wind-up behind the shoulder at the start of a cast
local FIGHT_TILT = math.rad(64) -- hauled back against a hooked fish
local FIGHT_SHAKE = math.rad(4) -- shudder amplitude while it fights
local FIGHT_SHAKE_SPEED = 30 -- radians per second
local BAIT_SCALE = 0.42 -- uniform scale for dangling equipped bait on idle rod
local BAIT_LINE_LENGTH = 1.25 -- studs of line from rod tip to dangling bait
local BAIT_LINE_WIDTH = 0.04
local BAIT_SWAY_STIFFNESS = 26
local BAIT_SWAY_DAMPING = 5.5
local BAIT_MAX_SWAY = 0.72 -- studs max horizontal displacement from tip
local BAIT_MAX_TIP_SPEED = 32 -- clamp sudden spikes in tip velocity
local BAIT_SPIN_SPEED = 1.15 -- gentle ambient rotation radians/s
local BAIT_FALLBACK_COLORS: { [string]: Color3 } = {
	Earthworm = Color3.fromRGB(218, 126, 120),
	KrillPaste = Color3.fromRGB(255, 146, 118),
	GlowingFirefly = Color3.fromRGB(196, 255, 72),
	SquidInkCapsule = Color3.fromRGB(118, 72, 186),
	AmethystLure = Color3.fromRGB(178, 92, 255),
	PhoenixEmber = Color3.fromRGB(255, 150, 36),
	StarlightRoe = Color3.fromRGB(255, 224, 118),
}

-- The bite "!" (UI redesign: "Rarity should also arrive earlier"). The "!" itself is always
-- Foam with an Ink outline: it is the most urgent call to action in the game, so it never
-- fades to a Common grey. Rarity rides in a larger, translucent "!" glow behind it. Rarity is
-- only ever known for the local player (the server sends it in their own Bite payload);
-- everyone else's glow stays neutral Coral ("look here"), so no rarity is ever guessed.
local BITE_MARK_FILL = Kit.Color.Foam
local BITE_MARK_STROKE = 2.5 -- px; Ink outline so the mark reads over bright water
local BITE_MARK_STUDS = 2.4 -- the "!" itself, in studs (unchanged from the single-label mark)
local BITE_GLOW_NEUTRAL = Kit.Color.Coral
local BITE_GLOW_STUDS = 3.4 -- the glow "!" behind it; the billboard is sized to hold it
local BITE_GLOW_TRANSPARENCY = 0.3
local BITE_GLOW_STROKE = 6 -- px; widens the glow glyph into a halo around the mark

local FishingVisualController = {}

local localBiteRarity: Types.Rarity? = nil
local visuals: { [Player]: Visual } = {}
local recentCasts: { [Player]: { point: Vector3, at: number } } = {}
local container: Folder

-- Construction ----------------------------------------------------------------------------

local function localPart(name: string, size: Vector3, color: Color3, anchored: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = anchored
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	return part
end

local function weldTo(root: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

local function assetModel(folderName: string, id: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild(folderName)
	local template = folder and folder:FindFirstChild(id)
	if template and template:IsA("Model") and template.PrimaryPart then
		return template:Clone()
	end
	return nil
end

-- Makes a cloned asset safe to puppet: only its root is anchored, nothing collides.
local function prepare(model: Model, root: BasePart)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant == root
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		end
	end
end

-- Returns the rod model, its Handle, the Tip attachment and the optional Reel joint. A worn
-- finish with a signature rod (Assets/RodFinishes/<skinId>, BuildGear) replaces the rod's look:
-- each finish is its own silhouette. Without one, the rod's own model is used (and tinted).
local function buildRod(rodId: string, skinId: string): (Model, BasePart, Attachment, Motor6D?, boolean)
	local finishModel = if skinId ~= "" then assetModel("RodFinishes", skinId) else nil
	if finishModel then
		local finishHandle = finishModel.PrimaryPart
		local finishTip = finishModel:FindFirstChild("Tip", true)
		if finishHandle and finishTip and finishTip:IsA("Attachment") then
			prepare(finishModel, finishHandle)
			-- The finish hides the earned rod's own model, so a gem in the rod's rarity colour on
			-- the butt of the grip (clear of the hand) keeps the earned tier visible: paid looks
			-- never hide earned progress.
			local rodDef = Rods.Get(rodId)
			if rodDef then
				local gem =
					localPart("RodTierGem", Vector3.one * TIER_GEM_SIZE, Rarities.Get(rodDef.rarity).color, false)
				gem.Material = Enum.Material.Neon
				gem.CFrame = finishHandle.CFrame
					* CFrame.new(
						0,
						finishHandle.Size.Y / 2 + TIER_GEM_SIZE * 0.3,
						finishHandle.Size.Z / 2 - TIER_GEM_SIZE
					)
					* CFrame.Angles(0, math.rad(45), 0)
				gem.Parent = finishModel
				weldTo(finishHandle, gem)
			end
			local finishReel = finishHandle:FindFirstChild("Reel")
			return finishModel,
				finishHandle,
				finishTip,
				if finishReel and finishReel:IsA("Motor6D") then finishReel else nil,
				true
		end
		finishModel:Destroy()
	end
	local authored = assetModel("Rods", rodId)
	local handle = if authored then authored.PrimaryPart else nil
	local tip = if authored then authored:FindFirstChild("Tip", true) else nil
	if authored and handle and tip and tip:IsA("Attachment") then
		prepare(authored, handle)
		local reel = handle:FindFirstChild("Reel")
		return authored, handle, tip, if reel and reel:IsA("Motor6D") then reel else nil, false
	end
	if authored then
		authored:Destroy()
	end

	-- Stand-in: a handle and a shaft tinted by the rod's rarity.
	local def = Rods.Get(rodId)
	local color = if def and def.rarity ~= "Common"
		then Rarities.Get(def.rarity).color
		else Color3.fromRGB(150, 108, 66)
	local model = Instance.new("Model")
	model.Name = rodId
	local fallbackHandle = localPart("Handle", Vector3.new(0.35, 0.35, 1.2), Color3.fromRGB(52, 40, 32), true)
	fallbackHandle.Parent = model
	model.PrimaryPart = fallbackHandle
	local shaft = localPart("Shaft", Vector3.new(0.18, 0.18, FALLBACK_ROD_LENGTH), color, false)
	shaft.CFrame = fallbackHandle.CFrame * CFrame.new(0, 0, -0.6 - FALLBACK_ROD_LENGTH / 2)
	if def and Rarities.IsAtLeast(def.rarity, "Epic") then
		shaft.Material = Enum.Material.Neon
	end
	shaft.Parent = model
	weldTo(fallbackHandle, shaft)
	local fallbackTip = Instance.new("Attachment")
	fallbackTip.Name = "Tip"
	fallbackTip.Position = Vector3.new(0, 0, -FALLBACK_ROD_LENGTH / 2)
	fallbackTip.Parent = shaft
	return model, fallbackHandle, fallbackTip, nil, false
end

-- Worn gear styles (Config/GearStyles, Player attributes): the key the rebuild check compares.
local function styleKeyOf(player: Player): string
	local bobber = GearStyles.FromAttribute(player, "Bobber")
	local line = GearStyles.FromAttribute(player, "Line")
	return `{if bobber then bobber.id else ""},{if line then line.id else ""}`
end

-- Bobber parts a style recolours: the top float takes colors[1], the bottom colors[2]. Names
-- from tools/studio/BuildGear.luau BOBBER_DESIGN, plus the stand-in's Top / RootPart.
local BOBBER_STYLE_PARTS: { [string]: number } = {
	FloatRed = 1,
	FloatRedCap = 1,
	Antenna = 1,
	Top = 1,
	FloatWhite = 2,
	FloatWhiteCap = 2,
	RootPart = 2,
}

local function styleBobber(bobber: Model, style: GearStyles.StyleDef)
	for _, part in bobber:GetDescendants() do
		local slot = if part:IsA("BasePart") then BOBBER_STYLE_PARTS[part.Name] else nil
		if slot and part:IsA("BasePart") then
			part.Color = style.colors[slot] or style.colors[1]
		end
	end
end

-- Returns the bobber model, its root and the attachment the line ties to.
local function buildBobber(): (Model, BasePart, Attachment)
	local authored = assetModel("Props", "Bobber")
	local root = if authored then authored.PrimaryPart else nil
	local lineEnd = if authored then authored:FindFirstChild("Line", true) else nil
	if authored and root and lineEnd and lineEnd:IsA("Attachment") then
		prepare(authored, root)
		return authored, root, lineEnd
	end
	if authored then
		authored:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "Bobber"
	local base = localPart("RootPart", Vector3.new(0.9, 0.55, 0.9), Color3.fromRGB(245, 245, 245), true)
	base.Parent = model
	model.PrimaryPart = base
	local top = localPart("Top", Vector3.new(0.9, 0.55, 0.9), Color3.fromRGB(232, 64, 56), false)
	top.CFrame = base.CFrame * CFrame.new(0, 0.55, 0)
	top.Parent = model
	weldTo(base, top)
	local fallbackLine = Instance.new("Attachment")
	fallbackLine.Name = "Line"
	fallbackLine.Position = Vector3.new(0, 0.3, 0)
	fallbackLine.Parent = top
	return model, base, fallbackLine
end

-- Builds a scaled, non-colliding 3D dangling bait model + thin line Beam tied to `tip`.
local function buildDanglingBait(baitId: string, tip: Attachment, handle: BasePart, folder: Folder): (Model, Beam)
	local model: Model
	local root: BasePart
	local authored = assetModel("Baits", baitId)
	if authored and authored.PrimaryPart then
		model = authored
		root = authored.PrimaryPart
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("WeldConstraint") then
				descendant:Destroy()
			elseif descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.CastShadow = false
			end
		end
		model:ScaleTo(BAIT_SCALE)
	else
		if authored then
			authored:Destroy()
		end
		local baitDef = Baits.Get(baitId)
		local color = BAIT_FALLBACK_COLORS[baitId]
			or (if baitDef then Rarities.Get(baitDef.rarity).color else Color3.fromRGB(238, 142, 118))
		local isGlowing = baitDef ~= nil and Rarities.IsAtLeast(baitDef.rarity, "Rare")

		model = Instance.new("Model")
		model.Name = "Bait_" .. baitId
		local capsule = localPart("RootPart", Vector3.new(0.32, 0.52, 0.32), color, true)
		if isGlowing then
			capsule.Material = Enum.Material.Neon
		end
		capsule.Parent = model
		model.PrimaryPart = capsule
		root = capsule

		local band = localPart("Band", Vector3.new(0.36, 0.12, 0.36), Color3.fromRGB(245, 240, 220), true)
		band.CFrame = capsule.CFrame * CFrame.new(0, 0.08, 0)
		band.Parent = model
	end

	local topAtt = Instance.new("Attachment")
	topAtt.Name = "HookTop"
	topAtt.Position = Vector3.new(0, root.Size.Y * 0.5 + 0.04, 0)
	topAtt.Parent = root

	local baitLine = Instance.new("Beam")
	baitLine.Name = "DanglingBaitLine"
	baitLine.Attachment0 = tip
	baitLine.Attachment1 = topAtt
	baitLine.Width0 = BAIT_LINE_WIDTH
	baitLine.Width1 = BAIT_LINE_WIDTH
	baitLine.FaceCamera = true
	baitLine.Segments = 6
	baitLine.Color = ColorSequence.new(Color3.fromRGB(238, 242, 248))
	baitLine.Transparency = NumberSequence.new(0.22)
	baitLine.LightInfluence = 0
	baitLine.Enabled = true
	baitLine.Parent = handle

	model.Parent = folder
	return model, baitLine
end

local function clearDanglingBait(visual: Visual)
	if visual.baitModel then
		visual.baitModel:Destroy()
		visual.baitModel = nil
	end
	if visual.baitLine then
		visual.baitLine:Destroy()
		visual.baitLine = nil
	end
	visual.baitId = nil
	visual.baitOffset = Vector3.zero
	visual.baitVel = Vector3.zero
	visual.lastTipPos = nil
end

local function updateDanglingBait(
	player: Player,
	visual: Visual,
	state: string,
	now: number,
	dt: number,
	simulate: boolean
)
	local rawBait = player:GetAttribute("BaitId")
	local baitId: string? = if type(rawBait) == "string" and rawBait ~= "" then rawBait else nil
	if state ~= "Idle" or not baitId then
		if visual.baitModel ~= nil or visual.baitLine ~= nil then
			clearDanglingBait(visual)
		end
		return
	end

	if visual.baitId ~= baitId or visual.baitModel == nil or visual.baitLine == nil then
		clearDanglingBait(visual)
		local model, baitLine = buildDanglingBait(baitId, visual.tip, visual.handle, visual.folder)
		visual.baitId = baitId
		visual.baitModel = model
		visual.baitLine = baitLine
	end

	local baitModel = visual.baitModel
	if not baitModel then
		return
	end

	local tipPos = visual.tip.WorldPosition
	local lastTipPos = visual.lastTipPos
	if not simulate or not lastTipPos or (tipPos - lastTipPos).Magnitude > 8 then
		-- Far away (or the rod jumped): hang straight down, no sway simulation.
		visual.baitOffset = Vector3.zero
		visual.baitVel = Vector3.zero
		visual.lastTipPos = tipPos
	else
		local step = math.clamp(dt, 1 / 240, 0.05)
		local delta = tipPos - lastTipPos
		local tipHorizVel = Vector3.new(delta.X, 0, delta.Z) / step
		local speed = tipHorizVel.Magnitude
		if speed > BAIT_MAX_TIP_SPEED then
			tipHorizVel = tipHorizVel * (BAIT_MAX_TIP_SPEED / speed)
		end

		local breeze =
			Vector3.new(math.sin(now * 2.1 + visual.baitPhase) * 0.08, 0, math.cos(now * 1.6 + visual.baitPhase) * 0.06)
		local accel = (breeze - visual.baitOffset) * BAIT_SWAY_STIFFNESS
			- (visual.baitVel + tipHorizVel * 0.45) * BAIT_SWAY_DAMPING
		visual.baitVel += accel * step
		visual.baitOffset += visual.baitVel * step

		local horiz = Vector3.new(visual.baitOffset.X, 0, visual.baitOffset.Z)
		if horiz.Magnitude > BAIT_MAX_SWAY then
			visual.baitOffset = horiz.Unit * BAIT_MAX_SWAY
		else
			visual.baitOffset = horiz
		end
		visual.lastTipPos = tipPos
	end

	local ox, oz = visual.baitOffset.X, visual.baitOffset.Z
	local dropY = math.sqrt(math.max(BAIT_LINE_LENGTH * BAIT_LINE_LENGTH - (ox * ox + oz * oz), 0.3))
	local baitPos = tipPos + Vector3.new(ox, -dropY, oz)
	local pitch = math.clamp(oz * 0.65, -0.55, 0.55)
	local roll = math.clamp(-ox * 0.65, -0.55, 0.55)
	local spin = now * BAIT_SPIN_SPEED + visual.baitPhase
	baitModel:PivotTo(CFrame.new(baitPos) * CFrame.Angles(pitch, spin, roll))
end

-- Cosmetic rod finish: tint and material on every visible part, accent on Neon parts.
local function applySkin(rod: Model, skin: Monetization.RodSkinDef)
	for _, part in rod:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			if part.Material == Enum.Material.Neon then
				part.Color = skin.accent
			else
				part.Color = skin.color
				part.Material = skin.material
			end
			if part:IsA("MeshPart") then
				part.TextureID = ""
			end
		end
	end
end

local function build(player: Player, rodId: string, skinId: string): Visual
	local folder = Instance.new("Folder")
	folder.Name = "Fishing_" .. player.UserId
	folder.Parent = container

	local rod, handle, tip, reel, isFinishModel = buildRod(rodId, skinId)
	local bobber, bobberRoot, lineEnd = buildBobber()
	local bobberStyle = GearStyles.FromAttribute(player, "Bobber")
	if bobberStyle then
		styleBobber(bobber, bobberStyle)
	end
	local lineStyle = GearStyles.FromAttribute(player, "Line")

	local rodDef = Rods.Get(rodId)
	local skin = Monetization.GetRodSkin(skinId)
	if skin and not isFinishModel then
		applySkin(rod, skin)
	end
	-- Element effects (Config/FinishFx): on the rod, and an aura on the player.
	local rodFx = if skin then FinishFx.AttachRod(rod, tip, skinId) else nil
	local aura = if skin then FinishFx.CreateAura(skinId, folder) else nil
	local trailColor = if skin
		then skin.accent
		elseif rodDef and rodDef.rarity ~= "Common" then Rarities.Get(rodDef.rarity).color
		else CAST_TRAIL_DEFAULT_COLOR
	local tipParent = tip.Parent
	local castTrail: Effects.TrailHandle? = nil
	if tipParent and tipParent:IsA("BasePart") then
		castTrail = Effects.AttachTrail(
			tipParent,
			tip.Position + Vector3.new(0, 0.14, 0),
			tip.Position + Vector3.new(0, -0.14, 0),
			trailColor,
			CAST_TRAIL_LIFETIME
		)
	else
		castTrail = Effects.AttachTrail(
			handle,
			Vector3.new(0, 0.14, -FALLBACK_ROD_LENGTH),
			Vector3.new(0, -0.14, -FALLBACK_ROD_LENGTH),
			trailColor,
			CAST_TRAIL_LIFETIME
		)
	end
	if castTrail then
		castTrail.Trail.Enabled = false
	end

	local line = Instance.new("Beam")
	line.Attachment0 = tip
	line.Attachment1 = lineEnd
	line.Width0 = 0.06
	line.Width1 = 0.06
	line.FaceCamera = true
	line.Segments = 12
	line.Color = ColorSequence.new(if lineStyle then lineStyle.colors[1] else Color3.fromRGB(240, 240, 240))
	line.Transparency = NumberSequence.new(0.2)
	line.LightInfluence = 0
	line.Enabled = false
	line.Parent = handle

	-- "!" over the bobber when a fish is on the line.
	local alert = Instance.new("BillboardGui")
	alert.Size = UDim2.fromScale(BITE_GLOW_STUDS, BITE_GLOW_STUDS)
	alert.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	alert.AlwaysOnTop = true
	alert.MaxDistance = 140
	alert.Enabled = false
	alert.Adornee = bobberRoot
	alert.Parent = bobberRoot
	-- Glow first and below: the same glyph, larger, in the rarity colour.
	local glow = Instance.new("TextLabel")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(1, 1)
	glow.BackgroundTransparency = 1
	glow.Font = Kit.FontHeavy
	glow.Text = "!"
	glow.TextScaled = true
	glow.TextColor3 = BITE_GLOW_NEUTRAL
	glow.TextTransparency = BITE_GLOW_TRANSPARENCY
	glow.ZIndex = 1
	glow.Parent = alert
	local glowStroke = Kit.TextStroke(glow, BITE_GLOW_NEUTRAL, BITE_GLOW_STROKE)
	glowStroke.Transparency = BITE_GLOW_TRANSPARENCY
	-- The glow carries no readable text, so a coloured gradient on it is fine (Mythic and Secret).
	local glowPrismatic = Instance.new("UIGradient")
	glowPrismatic.Name = "Prismatic"
	glowPrismatic.Color = Kit.Prismatic
	glowPrismatic.Rotation = 90
	glowPrismatic.Enabled = false
	glowPrismatic.Parent = glow

	local markShare = BITE_MARK_STUDS / BITE_GLOW_STUDS
	local mark = Instance.new("TextLabel")
	mark.Name = "Mark"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.Size = UDim2.fromScale(markShare, markShare)
	mark.BackgroundTransparency = 1
	mark.Font = Kit.FontHeavy
	mark.Text = "!"
	mark.TextScaled = true
	mark.TextColor3 = BITE_MARK_FILL
	mark.ZIndex = 2
	mark.Parent = alert
	Kit.TextStroke(mark, Kit.Color.Ink, BITE_MARK_STROKE)

	return {
		rodId = rodId,
		skinId = skinId,
		styleKey = styleKeyOf(player),
		folder = folder,
		rod = rod,
		handle = handle,
		tip = tip,
		reel = reel,
		rodFx = rodFx,
		aura = aura,
		heldSeq = player:GetAttribute("HeldSeq"),
		castTrail = castTrail,
		trailUntil = 0,
		bobber = bobber,
		bobberRoot = bobberRoot,
		line = line,
		alert = alert,
		alertMark = mark,
		alertGlow = glow,
		alertGlowStroke = glowStroke,
		alertGlowPrismatic = glowPrismatic,
		alertRarity = "",
		baitId = nil,
		baitModel = nil,
		baitLine = nil,
		baitOffset = Vector3.zero,
		baitVel = Vector3.zero,
		lastTipPos = nil,
		baitPhase = (player.UserId % 628) / 100,
		state = "Idle",
		stateAt = os.clock(),
		castFrom = nil,
		castPoint = nil,
		landed = false,
		lastSplash = 0,
		reelAngle = 0,
	}
end

local function destroy(player: Player)
	local visual = visuals[player]
	if visual then
		clearDanglingBait(visual)
		visual.rod:Destroy()
		visual.bobber:Destroy()
		visual.folder:Destroy()
		visuals[player] = nil
	end
end

-- Placement -------------------------------------------------------------------------------

-- Where the bobber lands: the nearest open water in front of the character. Water
-- surfaces in the map are non-colliding parts, so a hit on something solid (a
-- boardwalk, a bank) means "cast further"; the last hit is the fallback.
local function findCastPoint(root: BasePart): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { container }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude

	-- Straight ahead first, then fanning out to either side, so a cast made while
	-- facing along a boardwalk still finds the water beside it.
	local fallback: Vector3? = nil
	for _, degrees in CAST_ANGLES do
		local look = (root.CFrame * CFrame.Angles(0, math.rad(degrees), 0)).LookVector
		for _, distance in CAST_DISTANCES do
			local ahead = root.Position + look * distance
			local hit = Workspace:Raycast(ahead + Vector3.new(0, 12, 0), Vector3.new(0, -60, 0), params)
			if hit then
				if not hit.Instance.CanCollide then
					return hit.Position
				end
				fallback = fallback or hit.Position
			end
		end
	end
	return fallback or (root.Position + root.CFrame.LookVector * CAST_DISTANCES[1] - Vector3.new(0, 8, 0))
end

local function getHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function show(model: Model, parent: Instance, visible: boolean)
	local target = if visible then parent else nil
	if model.Parent ~= target then
		model.Parent = target
	end
end

local function hideAll(visual: Visual)
	clearDanglingBait(visual)
	show(visual.rod, visual.folder, false)
	show(visual.bobber, visual.folder, false)
	visual.line.Enabled = false
	visual.alert.Enabled = false
	if visual.castTrail then
		visual.castTrail.Trail.Enabled = false
	end
end

-- Out of drawing range: follow FishingState without effects or sounds, so coming
-- into range mid-cast places the bobber directly (the "joined mid-cast" path below).
local function followState(player: Player, visual: Visual, now: number)
	local rawState = player:GetAttribute("FishingState")
	local state = if type(rawState) == "string" then rawState else "Idle"
	if state == visual.state then
		return
	end
	visual.state = state
	visual.stateAt = now
	if state ~= "Waiting" and state ~= "Biting" then
		local point = visual.castPoint
		if point then
			recentCasts[player] = { point = point, at = now }
		end
	end
	visual.castPoint = nil
	visual.landed = true
end

-- Tint the glow behind the bite "!" for the hooked fish's rarity (local player only), else
-- neutral Coral. The "!" itself stays Foam + Ink for every bite.
local function paintAlert(visual: Visual, rarity: Types.Rarity?)
	local key = rarity or ""
	if visual.alertRarity == key then
		return
	end
	visual.alertRarity = key
	local glowColor = if rarity then Kit.RarityColor(rarity) else BITE_GLOW_NEUTRAL
	local prismatic = rarity == "Mythic" or rarity == "Secret"
	-- Mythic / Secret: a white glyph under the tier's gradient (the gradient multiplies the
	-- colour): the Mythic rainbow, or the Secret's monochrome scanline (Kit.SecretRim).
	visual.alertGlow.TextColor3 = if prismatic then Color3.new(1, 1, 1) else glowColor
	visual.alertGlowStroke.Color = glowColor
	visual.alertGlowPrismatic.Color = if rarity == "Secret" then Kit.SecretRim else Kit.Prismatic
	visual.alertGlowPrismatic.Enabled = prismatic
end

-- The finish's player aura: shown while the character is in the world (also while showing off a
-- fish, which is the flex moment), stepped back while a line is out, and a burst on each fresh
-- catch (HeldSeq bumps with HeldFromCatch).
local function updateFinishAura(
	player: Player,
	visual: Visual,
	root: BasePart?,
	cameraDistance: number,
	isLocal: boolean,
	now: number
)
	local aura = visual.aura
	if not aura then
		return
	end
	local rawState = player:GetAttribute("FishingState")
	local fishing = rawState == "Waiting" or rawState == "Biting"
	local intensity = FinishFx.Intensity(cameraDistance, FinishFxConfig.AuraDistance, isLocal, true)
	FinishFx.UpdateAura(aura, root, now, intensity, fishing)
	local seq = player:GetAttribute("HeldSeq")
	if seq ~= visual.heldSeq then
		visual.heldSeq = seq
		if seq ~= nil and player:GetAttribute("HeldFromCatch") == true then
			FinishFx.CatchBurst(aura)
		end
	end
end

local function update(player: Player, visual: Visual, now: number, dt: number)
	-- Lod.CharacterRoot is nil while the character is streamed out.
	local root = Lod.CharacterRoot(player)
	local character = if root then player.Character else nil
	local hand = if character then getHand(character) else nil
	local isLocal = player == Players.LocalPlayer
	local cameraDistance = if root then Lod.CameraDistance(root.Position) else math.huge
	updateFinishAura(player, visual, root, cameraDistance, isLocal, now)
	if root and not isLocal and cameraDistance > Performance.Fishing.RemoteDistance * Lod.DistanceScale() then
		hideAll(visual)
		followState(player, visual, now)
		return
	end
	-- A player showing off a fish has their hands full: no rod.
	local carrying = player:GetAttribute("HeldSpecies") ~= nil
	if not hand or not root or carrying then
		hideAll(visual)
		return
	end
	show(visual.rod, visual.folder, true)
	local rodFx = visual.rodFx
	if rodFx then
		FinishFx.UpdateRod(rodFx, FinishFx.Intensity(cameraDistance, FinishFxConfig.RodDistance, isLocal, false))
	end

	local rawState = player:GetAttribute("FishingState")
	local state = if type(rawState) == "string" then rawState else "Idle"
	local fishing = state == "Waiting" or state == "Biting"

	if state ~= visual.state then
		local previous = visual.state
		visual.state = state
		visual.stateAt = now
		if isLocal and state ~= "Biting" then
			-- A new cast or the line coming in: last bite's rarity no longer applies.
			localBiteRarity = nil
		end
		if state == "Waiting" then
			-- A new cast: the bobber flies from the rod tip to the water.
			local tip = visual.line.Attachment0
			local tipPos = if tip then tip.WorldPosition else hand.Position
			visual.castFrom = tipPos
			visual.castPoint = findCastPoint(root)
			visual.landed = false
			visual.trailUntil = now + CAST_TRAIL_DURATION
			AudioController.PlayAt("CastWhoosh", tipPos)
			if rodFx then
				FinishFx.CastBurst(rodFx)
			end
		elseif state == "Biting" then
			local bobberPos = visual.castPoint or visual.bobberRoot.Position
			if visual.castPoint then
				Effects.Splash(visual.castPoint, 1.4)
			end
			AudioController.PlayAt("BiteAlert", bobberPos)
			visual.lastSplash = now
		elseif not fishing then
			local point = visual.castPoint
			if point then
				-- Remembered briefly so a caught fish can leap from here (HoldVisualController).
				recentCasts[player] = { point = point, at = now }
				if previous == "Biting" then
					Effects.Splash(point, 2)
				end
			end
			visual.castPoint = nil
		end
	end

	if visual.castTrail then
		visual.castTrail.Trail.Enabled = state == "Waiting" and now < visual.trailUntil
	end

	-- Rod pose: resting low; whipped from behind the shoulder to the front on a
	-- cast; held high while waiting; pulled back and shuddering while a fish fights.
	local sinceChange = now - visual.stateAt
	local tilt = REST_TILT
	if state == "Waiting" then
		if sinceChange < CAST_TIME then
			local t = sinceChange / CAST_TIME
			tilt = CAST_BACK_TILT + (FISHING_TILT - CAST_BACK_TILT) * (t * t)
		else
			tilt = FISHING_TILT
		end
	elseif state == "Biting" then
		tilt = FIGHT_TILT + math.sin(now * FIGHT_SHAKE_SPEED) * FIGHT_SHAKE
		visual.reelAngle += REEL_SPEED * dt
	end
	local castPoint = visual.castPoint
	if fishing and not castPoint then
		-- Joined mid-cast: no cast moment to anchor to, so place it now.
		castPoint = findCastPoint(root)
		visual.castPoint = castPoint
		visual.landed = true
	end

	local handleBase = CFrame.new(hand.Position, hand.Position + root.CFrame.LookVector)
	if fishing and castPoint then
		local flatTarget = Vector3.new(castPoint.X, hand.Position.Y, castPoint.Z)
		if (flatTarget - hand.Position).Magnitude > 0.1 then
			handleBase = CFrame.lookAt(hand.Position, flatTarget)
		end
	end
	visual.handle.CFrame = handleBase * CFrame.Angles(tilt, 0, 0)
	-- The body (arms, torso) is posed by CastPoseController from the same FishingState
	-- timing; the rod only follows the hand's position here, so the two never fight.

	updateDanglingBait(
		player,
		visual,
		state,
		now,
		dt,
		isLocal or cameraDistance <= Performance.Fishing.BaitSwayDistance * Lod.DistanceScale()
	)

	if not fishing or not castPoint then
		show(visual.bobber, visual.folder, false)
		visual.line.Enabled = false
		visual.alert.Enabled = false
		return
	end
	show(visual.bobber, visual.folder, true)
	visual.line.Enabled = true

	local elapsed = now - visual.stateAt
	local castFrom = visual.castFrom
	if state == "Waiting" and not visual.landed and castFrom and elapsed < CAST_TIME then
		-- In flight: a parabola from the rod tip to the water.
		local t = elapsed / CAST_TIME
		local position = castFrom:Lerp(castPoint, t) + Vector3.new(0, math.sin(t * math.pi) * CAST_ARC, 0)
		visual.bobberRoot.CFrame = CFrame.new(position)
		visual.line.CurveSize0 = 0
		visual.line.CurveSize1 = 0
		visual.alert.Enabled = false
		return
	end
	if not visual.landed then
		visual.landed = true
		Effects.Splash(castPoint, 1)
		AudioController.PlayAt("BobberPlop", castPoint)
	end

	local bob
	if state == "Biting" then
		-- Yanked under and thrashing, with spray while the fight goes on.
		bob = -0.45 + math.sin(elapsed * 22) * 0.18
		if now - visual.lastSplash >= BITE_SPLASH_INTERVAL then
			visual.lastSplash = now
			Effects.Splash(castPoint, 0.7)
		end
		local reel = visual.reel
		if reel then
			reel.Transform = CFrame.Angles(visual.reelAngle, 0, 0)
		end
	else
		bob = math.sin(elapsed * 2.4) * 0.08
	end
	visual.bobberRoot.CFrame = CFrame.new(castPoint + Vector3.new(0, bob, 0))
	visual.line.CurveSize0 = 0
	visual.line.CurveSize1 = 0
	local biting = state == "Biting"
	if biting then
		paintAlert(visual, if isLocal then localBiteRarity else nil)
	end
	visual.alert.Enabled = biting
end

-- Set by ReelController when this client's Bite arrives (nil when the reel ends). The
-- Bite event and the "Biting" attribute can land in either order; the "!" is repainted
-- each frame it shows, so whichever comes second still wins.
function FishingVisualController.SetLocalBiteRarity(rarity: Types.Rarity?)
	localBiteRarity = rarity
end

-- Where this player's line was in the water, if their cast ended within `maxAge`
-- seconds. Lets other visuals (a caught fish leaping into hand) start from there.
function FishingVisualController.GetRecentCastPoint(player: Player, maxAge: number): Vector3?
	-- The catch and the end of the cast replicate in the same frame, and whichever
	-- controller updates first must not matter: a line that is still drawn counts.
	local visual = visuals[player]
	if visual and visual.castPoint then
		return visual.castPoint
	end
	local recent = recentCasts[player]
	if recent and os.clock() - recent.at <= math.min(maxAge, RECENT_CAST_MEMORY) then
		return recent.point
	end
	return nil
end

-- World position of this player's rod tip while the rod is drawn (for the
-- line-snap effect on a lost fish), else nil.
function FishingVisualController.GetRodTip(player: Player): Vector3?
	local visual = visuals[player]
	if not visual or visual.rod.Parent == nil then
		return nil
	end
	return visual.tip.WorldPosition
end

function FishingVisualController.Init()
	container = Instance.new("Folder")
	container.Name = "FishingVisuals"
	container.Parent = Workspace
end

function FishingVisualController.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		destroy(player)
		recentCasts[player] = nil
	end)

	-- PreSimulation: the step where Motor6D.Transform writes (the reel) are picked up.
	RunService.PreSimulation:Connect(function(dt: number)
		debug.profilebegin(Performance.ProfilerTags.FishingVisual)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local rodId = player:GetAttribute("RodId")
			if type(rodId) == "string" then
				local rawSkin = player:GetAttribute("RodSkin")
				local skinId = if type(rawSkin) == "string" then rawSkin else ""
				local existing: Visual? = visuals[player]
				if
					existing
					and existing.rodId == rodId
					and existing.skinId == skinId
					and existing.styleKey == styleKeyOf(player)
				then
					update(player, existing, now, dt)
				else
					destroy(player)
					local created = build(player, rodId, skinId)
					visuals[player] = created
					update(player, created, now, dt)
				end
			end
		end
		debug.profileend()
	end)
end

return FishingVisualController
