--!strict
-- Interactive Player Hub presentation:
--   1. Runtime Hub plaza lighting + warm sunlit spawn pad & golden compass rose
--      so the center plaza never reads as a dark grey patch.
--   2. Client-spawned friendly guide NPC ("Captain Reed") standing beside the
--      spawn pad to teach new anglers the ropes.
--   3. Idle breathing, proximity look-at, overhead role titles, approach speech
--      bubbles, and direct talk prompts for all Hub vendor NPCs.
--   4. "Deckhand Wren", Reed's deckhand, standing beside the local player's OWN
--      pond Spawn while the guide chain is unfinished. Players spawn at their
--      pond, so this is the first face they see: the bubble says the current
--      guide step's hint and the prompt runs its one-tap action ("Go Fish"). She
--      appears once the player is present (Player.Presence, Config/Onboarding), so a
--      phone's pre-roll ad never plays over her first line (retention plan F2).
--
-- Vendor titles come from Config/Glossary: one name per place (audit UX-11).
--
-- Purely local and cosmetic: never mutates server state or Workspace.Map.Decor
-- hierarchy (all added prompts, billboards and Captain Reed live in
-- Workspace.HubNpcVisuals).

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Weather = require(Shared.Config.Weather)
local Performance = require(Shared.Config.Performance)
local Glossary = require(Shared.Config.Glossary)
local Onboarding = require(Shared.Config.Onboarding)

local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local Lod = require(script.Parent.Parent.Visual.Lod)
local Kit = require(script.Parent.Parent.UI.Kit)

type NpcPartInfo = {
	part: BasePart,
	offset: CFrame,
	isHead: boolean,
}

type NpcEntry = {
	id: string,
	model: Model,
	origin: CFrame,
	headPivotOffset: CFrame,
	parts: { NpcPartInfo },
	phase: number,
	currentYaw: number,
	approached: boolean,
	tipIndex: number,
	tips: { string },
	speechGui: BillboardGui,
	titleGui: BillboardGui, -- the name card under the bubble (also kept off the top chips)
	speechFrame: Frame,
	speechLabel: TextLabel,
	speechStroke: UIStroke,
	speechAlpha: number,
	titleHidden: boolean, -- the name card is hidden under a top chip (hysteresis state)
	titleChangedAt: number, -- os.clock() of the last show/hide of the name card
	promptAnchor: BasePart,
	isOwned: boolean, -- true for Captain Reed (destroyed on clear), false for Map.Decor NPCs
}

type GuidePalette = {
	jacket: Color3,
	jacketDark: Color3,
	hatBand: Color3,
}

type VendorSpec = {
	title: string,
	subtitle: string,
	actionText: string,
	panel: string,
	accent: Color3,
	tips: { string },
}

local MAP_NAME = "Map"
local DECOR_NAME = "Decor"
local VISUALS_FOLDER_NAME = "HubNpcVisuals"

local HUB_CENTER = Vector3.new(0, 0, 0)
local SPAWN_DEFAULT_POS = Vector3.new(0, 0.5, 10)
local SPAWN_WARM_COLOR = Color3.fromRGB(204, 186, 146)
local FILL_LIGHT_POS = Vector3.new(0, 12, 10)
local FILL_LIGHT_COLOR = Color3.fromRGB(255, 224, 168)
local FILL_LIGHT_RANGE = 56
local FILL_LIGHT_DAY_BRIGHTNESS = 0.65
local FILL_LIGHT_NIGHT_BRIGHTNESS = 1.65

local COMPASS_GOLD = Color3.fromRGB(255, 214, 96)
local COMPASS_BRASS = Color3.fromRGB(196, 152, 68)
local COMPASS_RING_RADIUS = 6.2

local GUIDE_POSITION = Vector3.new(10, 0, 4)
local GUIDE_LOOK_TARGET = Vector3.new(0, 0, 10)

-- Pond guide: placed in front of and beside the player's pond Spawn (the player
-- arrives facing the water), turned to face the Spawn.
local POND_GUIDE_FORWARD = 5 -- studs from the Spawn toward the pond water
local POND_GUIDE_SIDE = 4 -- studs to the right of the Spawn
local POND_GUIDE_PROMPT_DISTANCE = 14
local POND_GUIDE_DEFAULT_ACTION = "Talk"
local POND_GUIDE_TITLE = "Deckhand Wren"
local POND_GUIDE_SUBTITLE = "[Your Guide]"
local POND_GUIDE_ACCENT = Color3.fromRGB(255, 150, 96)

local REED_PALETTE: GuidePalette = {
	jacket = Color3.fromRGB(36, 134, 144),
	jacketDark = Color3.fromRGB(26, 102, 114),
	hatBand = Color3.fromRGB(36, 134, 144),
}
local WREN_PALETTE: GuidePalette = {
	jacket = Color3.fromRGB(214, 98, 58),
	jacketDark = Color3.fromRGB(160, 68, 40),
	hatBand = Color3.fromRGB(214, 98, 58),
}

local ANIMATE_DISTANCE = 130 -- studs from Hub center before freezing NPC motion
local APPROACH_RADIUS = 16 -- studs for look-at turn + speech bubble
local BOB_AMPLITUDE = 0.12 -- studs idle breathing motion
local BOB_SPEED = 2.2 -- radians per second
local MAX_TURN_RAD = math.rad(55)
local BODY_TURN_SHARE = 0.52
local HEAD_TURN_SHARE = 0.48
local TURN_SMOOTHNESS = 6.5
local SPEECH_FADE_SPEED = 6.0
local RESCAN_DELAY = 0.25

local CARD_BG_TOP = Color3.fromRGB(26, 38, 58)
local CARD_BG_BOTTOM = Color3.fromRGB(13, 19, 32)
local CARD_TEXT = Color3.fromRGB(255, 252, 244)
local CARD_STROKE = Color3.fromRGB(10, 14, 22)
local SPEECH_BG = Color3.fromRGB(252, 248, 236)
local SPEECH_TEXT = Color3.fromRGB(26, 36, 54)

local VENDOR_SPECS: { [string]: VendorSpec } = {
	ShrineKeeper = {
		title = Glossary.RodShrineKeeper,
		subtitle = `[{Glossary.RodShrine}: Rods & Fusion]`, -- was "[Rod Gacha & Fusion]"
		actionText = `Visit {Glossary.RodShrine}`,
		panel = "Shop",
		accent = Color3.fromRGB(120, 230, 255),
		tips = {
			"Try fusing duplicate rod shards!",
			"Mythic rods widen your reel bar and bend the odds.",
			"Every 40 pulls guarantees an Epic+ rod!",
		},
	},
	BaitMerchantNpc = {
		title = Glossary.BaitShop, -- was "Bait Merchant"
		subtitle = "[River, Abyss & Grotto Baits]",
		actionText = "Browse Baits",
		panel = "Baits",
		accent = Color3.fromRGB(110, 232, 142),
		tips = {
			"Freshwater worms won't work in the Abyss!",
			"Squid Ink Capsule unlocks Bioluminescent catches by day.",
			"Mineral Geodes pull Golden catches from the Ember Grotto's vent pools.",
			"Phoenix Ember and Starlight Roe work in any water, and only the top tiers bite!",
		},
	},
	AppraiserNpc = {
		title = Glossary.Appraiser,
		subtitle = "[Appraise & Sell]",
		actionText = "Sell Catches",
		panel = "Backpack",
		accent = Color3.fromRGB(255, 208, 72),
		tips = {
			"Big mutated catches sell for huge gold!",
			"Keep your highest gold/sec catches in your Pond.",
			"Colossal catches fetch a king's ransom!",
		},
	},
}

local GUIDE_TIPS: { string } = {
	"Ahoy! Press E and I'll teach you the ropes!",
	"River & Falls are Freshwater; the Abyss is Saltwater!",
	"Slot your best catches in your Pond for passive gold!",
}

local HubNpcController = {}

local guideListeners: { () -> () } = {}
local panelListeners: { (string) -> () } = {}
local pondGuideListeners: { (GoalTracker.Action?) -> () } = {}

local visualsFolder: Folder? = nil
local plazaFillLight: PointLight? = nil
local compassFolder: Folder? = nil
local guideEntry: NpcEntry? = nil
local pondGuideEntry: NpcEntry? = nil
local pondGuidePlot: number? = nil
local pondGuideAction: GoalTracker.Action? = nil
local vendorEntries: { [Instance]: NpcEntry } = {}

local boundMap: Instance? = nil
local boundDecor: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}
local decorConnections: { RBXScriptConnection } = {}
local rescanWaiting = false
local reducedMotion = false

-- Callback firing -----------------------------------------------------------------------

local function fireGuideRequested()
	for _, fn in guideListeners do
		task.spawn(fn)
	end
end

local function firePondGuideRequested()
	local action = pondGuideAction
	for _, fn in pondGuideListeners do
		task.spawn(fn, action)
	end
end

local function fireOpenPanelRequested(tab: string)
	for _, fn in panelListeners do
		task.spawn(fn, tab)
	end
end

-- Hierarchy helpers ---------------------------------------------------------------------

local function ensureVisualsFolder(): Folder
	if visualsFolder and visualsFolder.Parent ~= nil then
		return visualsFolder
	end
	local existing = Workspace:FindFirstChild(VISUALS_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		visualsFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = VISUALS_FOLDER_NAME
	folder.Parent = Workspace
	visualsFolder = folder
	return folder
end

local function makeDecorPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	collide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = collide == true
	part.CanQuery = collide == true
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function isHeadPartName(name: string): boolean
	return string.find(name, "Head", 1, true) ~= nil
		or string.find(name, "Hat", 1, true) ~= nil
		or string.find(name, "Monocle", 1, true) ~= nil
		or string.find(name, "Beard", 1, true) ~= nil
		or string.find(name, "Mustache", 1, true) ~= nil
		or string.find(name, "Eye", 1, true) ~= nil
end

-- Hub dark-patch fix (runtime) ----------------------------------------------------------

local function buildCompassRose(center: Vector3)
	if compassFolder and compassFolder.Parent ~= nil then
		compassFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "HubCompassRose"
	folder.Parent = ensureVisualsFolder()
	compassFolder = folder

	local y = center.Y + 0.46
	-- Warm golden octagonal-style inlaid ring segments around the 10x10 spawn pad.
	local segments = 12
	local segLength = 2 * math.pi * COMPASS_RING_RADIUS / segments + 0.18
	for index = 0, segments - 1 do
		local angle = (index / segments) * math.pi * 2
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local pos = Vector3.new(center.X + radial.X * COMPASS_RING_RADIUS, y, center.Z + radial.Z * COMPASS_RING_RADIUS)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, y, center.Z))
		local seg = makeDecorPart(
			folder,
			"CompassRim",
			Vector3.new(segLength, 0.08, 0.36),
			cf,
			COMPASS_BRASS,
			Enum.Material.SmoothPlastic,
			false
		)
		seg.Transparency = 0.08
	end

	-- Inner glowing golden accent ring flush with the pad edge.
	local innerRadius = 5.45
	local innerSegLen = 2 * math.pi * innerRadius / segments + 0.12
	for index = 0, segments - 1 do
		local angle = (index / segments) * math.pi * 2
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local pos = Vector3.new(center.X + radial.X * innerRadius, y + 0.02, center.Z + radial.Z * innerRadius)
		local cf = CFrame.lookAt(pos, Vector3.new(center.X, y + 0.02, center.Z))
		local glowSeg = makeDecorPart(
			folder,
			"CompassGlow",
			Vector3.new(innerSegLen, 0.06, 0.14),
			cf,
			COMPASS_GOLD,
			Enum.Material.Neon,
			false
		)
		glowSeg.Transparency = 0.25
	end

	-- Four cardinal compass pointers (N/E/S/W) with North highlighted brightest.
	local cardinals = {
		{ dir = Vector3.new(0, 0, -1), length = 1.65, width = 0.55, color = COMPASS_GOLD },
		{ dir = Vector3.new(0, 0, 1), length = 1.2, width = 0.44, color = COMPASS_BRASS },
		{ dir = Vector3.new(1, 0, 0), length = 1.2, width = 0.44, color = COMPASS_BRASS },
		{ dir = Vector3.new(-1, 0, 0), length = 1.2, width = 0.44, color = COMPASS_BRASS },
	}
	for index, point in cardinals do
		local dist = COMPASS_RING_RADIUS + point.length * 0.45
		local pos = Vector3.new(center.X + point.dir.X * dist, y + 0.03, center.Z + point.dir.Z * dist)
		local cf = CFrame.lookAt(pos, pos + point.dir)
		local marker = makeDecorPart(
			folder,
			"CardinalTick" .. index,
			Vector3.new(point.width, 0.08, point.length),
			cf,
			point.color,
			if index == 1 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			false
		)
		if index == 1 then
			marker.Transparency = 0.12
		end
	end
end

local function ensurePlazaFillLight()
	if plazaFillLight and plazaFillLight.Parent ~= nil then
		return
	end
	local folder = ensureVisualsFolder()
	local anchor = makeDecorPart(
		folder,
		"HubPlazaFillLightAnchor",
		Vector3.one,
		CFrame.new(FILL_LIGHT_POS),
		FILL_LIGHT_COLOR,
		Enum.Material.SmoothPlastic,
		false
	)
	anchor.Transparency = 1

	local light = Instance.new("PointLight")
	light.Name = "HubPlazaFillLight"
	light.Color = FILL_LIGHT_COLOR
	light.Range = FILL_LIGHT_RANGE
	light.Brightness = FILL_LIGHT_DAY_BRIGHTNESS
	light.Shadows = false
	light.Enabled = true
	light.Parent = anchor
	plazaFillLight = light
end

local function applyHubSpawnFix()
	ensurePlazaFillLight()

	local map = Workspace:FindFirstChild(MAP_NAME)
	local hub = map and map:FindFirstChild("Hub")
	local hubSpawn = hub and hub:FindFirstChild("HubSpawn")
	if hubSpawn and hubSpawn:IsA("BasePart") then
		hubSpawn.Color = SPAWN_WARM_COLOR
		hubSpawn.CastShadow = false
		buildCompassRose(hubSpawn.Position)
	else
		buildCompassRose(SPAWN_DEFAULT_POS)
	end
end

local function updatePlazaFillLight()
	local light = plazaFillLight
	if not light or light.Parent == nil then
		return
	end
	local night = Weather.IsNight(Lighting.ClockTime)
	local weather = Workspace:GetAttribute("Weather")
	local darkWeather = weather == "Storm" or weather == "Rain"
	local targetBrightness = if night or darkWeather then FILL_LIGHT_NIGHT_BRIGHTNESS else FILL_LIGHT_DAY_BRIGHTNESS
	if math.abs(light.Brightness - targetBrightness) > 0.02 then
		light.Brightness = targetBrightness
	end
end

-- Overhead UI & Prompts -----------------------------------------------------------------

local function createTitleBillboard(
	adornee: BasePart,
	title: string,
	subtitle: string,
	accent: Color3,
	yOffset: number
): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NpcTitleCard"
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromScale(6.4, 2.05)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, yOffset, 0)
	billboard.MaxDistance = 64
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.Parent = adornee

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(CARD_BG_TOP, CARD_BG_BOTTOM)
	gradient.Parent = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.24, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NpcName"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromScale(0.06, 0.08)
	nameLabel.Size = UDim2.fromScale(0.88, 0.48)
	nameLabel.Font = Enum.Font.GothamBlack
	nameLabel.Text = title
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = CARD_TEXT
	nameLabel.TextStrokeColor3 = CARD_STROKE
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.Parent = frame

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "NpcRole"
	subLabel.BackgroundTransparency = 1
	subLabel.Position = UDim2.fromScale(0.06, 0.56)
	subLabel.Size = UDim2.fromScale(0.88, 0.36)
	subLabel.Font = Enum.Font.GothamBold
	subLabel.Text = subtitle
	subLabel.TextScaled = true
	subLabel.TextColor3 = accent
	subLabel.TextStrokeColor3 = CARD_STROKE
	subLabel.TextStrokeTransparency = 0.25
	subLabel.Parent = frame

	return billboard
end

local function createSpeechBillboard(
	adornee: BasePart,
	accent: Color3,
	yOffset: number
): (BillboardGui, Frame, TextLabel, UIStroke)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NpcSpeechBubble"
	billboard.Adornee = adornee
	billboard.Size = UDim2.fromScale(7.4, 2.2)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, yOffset, 0)
	billboard.MaxDistance = 42
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.Enabled = false
	billboard.Parent = adornee

	local frame = Instance.new("Frame")
	frame.Name = "Bubble"
	frame.Size = UDim2.fromScale(1, 0.86)
	frame.BackgroundColor3 = SPEECH_BG
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.26, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "Tip"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.07, 0.1)
	label.Size = UDim2.fromScale(0.86, 0.8)
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = SPEECH_TEXT
	label.TextTransparency = 1
	label.Parent = frame

	return billboard, frame, label, stroke
end

local function createPromptAnchor(
	position: Vector3,
	objectText: string,
	actionText: string,
	distance: number,
	onTriggered: () -> ()
): BasePart
	local anchor = makeDecorPart(
		ensureVisualsFolder(),
		"NpcPrompt_" .. objectText,
		Vector3.one,
		CFrame.new(position),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic,
		false
	)
	anchor.Transparency = 1

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NpcTalkPrompt"
	prompt.ObjectText = objectText
	prompt.ActionText = actionText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = distance
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(onTriggered)
	prompt.Parent = anchor

	return anchor
end

-- NPC Registration & Rigging ------------------------------------------------------------

local function buildNpcEntry(
	id: string,
	model: Model,
	title: string,
	subtitle: string,
	accent: Color3,
	actionText: string,
	promptDistance: number,
	tips: { string },
	onTriggered: () -> (),
	isOwned: boolean
): NpcEntry?
	local root = model.PrimaryPart or model:FindFirstChild("Torso")
	if not root or not root:IsA("BasePart") then
		return nil
	end

	local origin = root.CFrame
	local headPart = model:FindFirstChild("Head")
	local headPivotWorld = if headPart and headPart:IsA("BasePart")
		then CFrame.new(headPart.Position) * origin.Rotation
		else origin * CFrame.new(0, 1.8, 0)
	local headPivotOffset = origin:ToObjectSpace(headPivotWorld)

	local parts: { NpcPartInfo } = {}
	local topY = origin.Position.Y
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local headFlag = isHeadPartName(descendant.Name)
			local refFrame = if headFlag then headPivotWorld else origin
			table.insert(parts, {
				part = descendant,
				offset = refFrame:ToObjectSpace(descendant.CFrame),
				isHead = headFlag,
			})
			topY = math.max(topY, descendant.Position.Y + descendant.Size.Y * 0.5)
		end
	end

	local promptAnchor =
		createPromptAnchor(origin.Position + Vector3.new(0, 0.35, 0), title, actionText, promptDistance, onTriggered)
	local headClearance = math.max(topY - origin.Position.Y, 3.2)
	local titleGui = createTitleBillboard(promptAnchor, title, subtitle, accent, headClearance + 1.15)
	local speechGui, speechFrame, speechLabel, speechStroke =
		createSpeechBillboard(promptAnchor, accent, headClearance + 3.45)

	local phase = (math.abs(math.floor(origin.Position.X * 13 + origin.Position.Z * 7)) % 628) / 100
	return {
		id = id,
		model = model,
		origin = origin,
		headPivotOffset = headPivotOffset,
		parts = parts,
		phase = phase,
		currentYaw = 0,
		approached = false,
		tipIndex = 0,
		tips = tips,
		speechGui = speechGui,
		titleGui = titleGui,
		speechFrame = speechFrame,
		speechLabel = speechLabel,
		speechStroke = speechStroke,
		speechAlpha = 0,
		titleHidden = false,
		titleChangedAt = -math.huge,
		promptAnchor = promptAnchor,
		isOwned = isOwned,
	}
end

local function restoreAndCleanupEntry(entry: NpcEntry)
	if entry.promptAnchor.Parent ~= nil then
		entry.promptAnchor:Destroy()
	end
	if entry.isOwned then
		if entry.model.Parent ~= nil then
			entry.model:Destroy()
		end
		return
	end
	-- Restore Map.Decor vendor NPC parts cleanly to their exact authored CFrames. Also
	-- when the NPC has streamed out (model parented to nil, parts still inside it): if
	-- the engine keeps our local CFrames when it streams back in, they are the authored
	-- ones, so the next scan never records a bobbing pose as the origin.
	local headWorld = entry.origin * entry.headPivotOffset
	for _, info in entry.parts do
		if info.part.Parent ~= nil then
			local ref = if info.isHead then headWorld else entry.origin
			info.part.CFrame = ref * info.offset
		end
	end
end

-- Client-spawned Captain Reed (Guide NPC) -----------------------------------------------

-- The guide figure (boots to straw hat). Captain Reed and Deckhand Wren share it
-- with different jacket colours. `collide` = whether the body parts block players.
local function buildGuideFigure(modelName: string, base: CFrame, palette: GuidePalette, collide: boolean): Model
	local model = Instance.new("Model")
	model.Name = modelName

	local bootColor = Color3.fromRGB(72, 48, 34)
	local trouserColor = Color3.fromRGB(48, 62, 86)
	local jacketColor = palette.jacket
	local jacketDark = palette.jacketDark
	local shirtColor = Color3.fromRGB(242, 236, 222)
	local beltColor = Color3.fromRGB(92, 60, 38)
	local brassColor = Color3.fromRGB(238, 194, 78)
	local skinColor = Color3.fromRGB(236, 196, 160)
	local beardColor = Color3.fromRGB(236, 238, 242)
	local eyeColor = Color3.fromRGB(24, 28, 38)
	local strawColor = Color3.fromRGB(232, 200, 112)
	local strawBand = palette.hatBand
	local woodColor = Color3.fromRGB(154, 108, 64)
	local lanternGlow = Color3.fromRGB(255, 218, 126)

	local function addBox(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		solid: boolean?
	): Part
		return makeDecorPart(model, name, size, base * offset, color, material, solid == true and collide)
	end

	-- Boots & trousers
	addBox("LeftBoot", Vector3.new(0.96, 0.55, 1.15), CFrame.new(-0.52, 0.275, -0.06), bootColor, nil, true)
	addBox("RightBoot", Vector3.new(0.96, 0.55, 1.15), CFrame.new(0.52, 0.275, -0.06), bootColor, nil, true)
	addBox("LeftLeg", Vector3.new(0.9, 1.55, 0.95), CFrame.new(-0.52, 1.32, 0), trouserColor, nil, true)
	addBox("RightLeg", Vector3.new(0.9, 1.55, 0.95), CFrame.new(0.52, 1.32, 0), trouserColor, nil, true)

	-- Teal fisherman jacket & shirt collar (PrimaryPart = Torso)
	local torso = addBox("Torso", Vector3.new(2.05, 2.05, 1.1), CFrame.new(0, 3.12, 0), jacketColor, nil, true)
	addBox("ShirtV", Vector3.new(0.72, 1.65, 0.14), CFrame.new(0, 3.24, -0.54), shirtColor)
	addBox("Belt", Vector3.new(2.14, 0.32, 1.18), CFrame.new(0, 2.26, 0), beltColor)
	addBox("BeltBuckle", Vector3.new(0.46, 0.36, 0.18), CFrame.new(0, 2.26, -0.58), brassColor)
	addBox("JacketCollar", Vector3.new(1.5, 0.28, 1.16), CFrame.new(0, 4.12, 0.04), jacketDark)

	-- Arms (left arm forward slightly holding brass lantern, right arm holding rod)
	addBox(
		"LeftArm",
		Vector3.new(0.84, 1.95, 0.88),
		CFrame.new(-1.44, 3.1, -0.14) * CFrame.Angles(math.rad(22), 0, 0),
		jacketColor
	)
	addBox("LeftHand", Vector3.new(0.62, 0.45, 0.62), CFrame.new(-1.44, 2.15, -0.52), skinColor)
	addBox(
		"RightArm",
		Vector3.new(0.84, 1.95, 0.88),
		CFrame.new(1.44, 3.1, -0.08) * CFrame.Angles(math.rad(14), 0, 0),
		jacketColor
	)
	addBox("RightHand", Vector3.new(0.62, 0.45, 0.62), CFrame.new(1.44, 2.18, -0.34), skinColor)

	-- Brass lantern hanging from left hand
	addBox("LanternCap", Vector3.new(0.76, 0.2, 0.76), CFrame.new(-1.44, 1.92, -0.68), brassColor)
	addBox(
		"LanternGlass",
		Vector3.new(0.58, 0.78, 0.58),
		CFrame.new(-1.44, 1.44, -0.68),
		lanternGlow,
		Enum.Material.Neon
	)
	addBox("LanternBase", Vector3.new(0.72, 0.18, 0.72), CFrame.new(-1.44, 0.98, -0.68), brassColor)

	-- Wooden fishing rod resting against right shoulder
	addBox(
		"RodHandle",
		Vector3.new(0.24, 1.2, 0.24),
		CFrame.new(1.56, 2.35, -0.35) * CFrame.Angles(math.rad(-20), 0, math.rad(-8)),
		bootColor
	)
	addBox(
		"RodShaft",
		Vector3.new(0.14, 4.6, 0.14),
		CFrame.new(1.9, 4.95, 0.6) * CFrame.Angles(math.rad(-20), 0, math.rad(-8)),
		woodColor
	)
	addBox("RodCharm", Vector3.new(0.32, 0.32, 0.32), CFrame.new(2.22, 7.1, 1.42), COMPASS_GOLD, Enum.Material.Neon)

	-- Head, friendly eyes, white sailor beard, wide straw fisherman hat
	addBox("Head", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 4.82, 0), skinColor)
	addBox("LeftEye", Vector3.new(0.18, 0.2, 0.1), CFrame.new(-0.28, 4.92, -0.64), eyeColor)
	addBox("RightEye", Vector3.new(0.18, 0.2, 0.1), CFrame.new(0.28, 4.92, -0.64), eyeColor)
	addBox("Beard", Vector3.new(1.24, 0.52, 0.42), CFrame.new(0, 4.32, -0.52), beardColor)
	addBox("Mustache", Vector3.new(0.92, 0.2, 0.16), CFrame.new(0, 4.58, -0.66), beardColor)
	addBox(
		"HatBrim",
		Vector3.new(2.75, 0.22, 2.75),
		CFrame.new(0, 5.56, 0) * CFrame.Angles(math.rad(-4), 0, 0),
		strawColor
	)
	addBox(
		"HatBand",
		Vector3.new(1.62, 0.24, 1.62),
		CFrame.new(0, 5.78, 0) * CFrame.Angles(math.rad(-4), 0, 0),
		strawBand
	)
	addBox(
		"HatCrown",
		Vector3.new(1.54, 0.64, 1.54),
		CFrame.new(0, 6.18, 0.03) * CFrame.Angles(math.rad(-4), 0, 0),
		strawColor
	)

	model.PrimaryPart = torso
	model.Parent = ensureVisualsFolder()
	return model
end

local function buildCaptainReed(): NpcEntry?
	local base = CFrame.lookAt(GUIDE_POSITION, GUIDE_LOOK_TARGET)
	local model = buildGuideFigure("CaptainReed", base, REED_PALETTE, true)
	return buildNpcEntry(
		"CaptainReed",
		model,
		"Captain Reed",
		"[Guide - Learn the Ropes]",
		COMPASS_GOLD,
		"Learn the Ropes",
		12,
		GUIDE_TIPS,
		fireGuideRequested,
		true
	)
end

-- Deckhand Wren at the player's own pond ------------------------------------------------

local function localPlot(): number?
	local plot = Players.LocalPlayer:GetAttribute("Plot")
	if type(plot) == "number" and plot > 0 then
		return plot
	end
	return nil
end

local function ownPondParts(plot: number): (BasePart?, BasePart?)
	local map = Workspace:FindFirstChild(MAP_NAME)
	local ponds = map and map:FindFirstChild("Ponds")
	local pond = ponds and ponds:FindFirstChild("Pond" .. plot)
	if not pond then
		return nil, nil
	end
	local spawn = pond:FindFirstChild("Spawn")
	local water = pond:FindFirstChild("Water")
	return if spawn and spawn:IsA("BasePart") then spawn else nil,
		if water and water:IsA("BasePart") then water else nil
end

local function destroyPondGuide()
	local entry = pondGuideEntry
	if entry then
		restoreAndCleanupEntry(entry)
	end
	pondGuideEntry = nil
	pondGuidePlot = nil
end

local function promptOf(entry: NpcEntry): ProximityPrompt?
	return entry.promptAnchor:FindFirstChildOfClass("ProximityPrompt")
end

local function applyPondGuideStep(entry: NpcEntry, step: GoalTracker.GuideStepInfo)
	pondGuideAction = step.action
	entry.tips = { step.hint }
	entry.tipIndex = 0
	entry.speechLabel.Text = step.hint
	local prompt = promptOf(entry)
	if prompt then
		local label = if step.action then step.action.label else POND_GUIDE_DEFAULT_ACTION
		-- "GO FISH" -> "Go Fish" so it reads like the other prompts.
		local words: { string } = {}
		for word in string.gmatch(string.lower(label), "%S+") do
			table.insert(words, string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2))
		end
		prompt.ActionText = table.concat(words, " ")
	end
end

local function buildPondGuide(plot: number): NpcEntry?
	local spawn, water = ownPondParts(plot)
	if not spawn then
		return nil
	end
	local groundY = spawn.Position.Y - spawn.Size.Y * 0.5
	local spawnFlat = Vector3.new(spawn.Position.X, groundY, spawn.Position.Z)
	local toWater = if water
		then Vector3.new(water.Position.X - spawnFlat.X, 0, water.Position.Z - spawnFlat.Z)
		else Vector3.new(0, 0, -1)
	local forward = if toWater.Magnitude > 0.01 then toWater.Unit else Vector3.new(0, 0, -1)
	local right = forward:Cross(Vector3.yAxis)
	local position = spawnFlat + forward * POND_GUIDE_FORWARD + right * POND_GUIDE_SIDE
	local base = CFrame.lookAt(position, spawnFlat)
	-- Not solid: Wren must never block a player arriving at, or leaving, the pond.
	local model = buildGuideFigure("DeckhandWren", base, WREN_PALETTE, false)
	return buildNpcEntry(
		"DeckhandWren",
		model,
		POND_GUIDE_TITLE,
		POND_GUIDE_SUBTITLE,
		POND_GUIDE_ACCENT,
		POND_GUIDE_DEFAULT_ACTION,
		POND_GUIDE_PROMPT_DISTANCE,
		{ "" },
		firePondGuideRequested,
		true
	)
end

-- Shows Wren at the local player's pond while the guide chain runs; removes her
-- once it is complete. Safe to call often (state, plot and map changes).
local function refreshPondGuide()
	local step = GoalTracker.GuideStep(ClientState.Snapshot)
	local plot = localPlot()
	-- Not before the player can see her (pre-roll ad); Start re-runs this on Presence.
	if not Onboarding.IsPresent(Players.LocalPlayer) then
		return
	end
	if not step or not plot then
		destroyPondGuide()
		pondGuideAction = if step then step.action else nil
		return
	end
	local entry = pondGuideEntry
	if entry and (pondGuidePlot ~= plot or entry.model.Parent == nil) then
		destroyPondGuide()
		entry = nil
	end
	if not entry then
		entry = buildPondGuide(plot)
		pondGuideEntry = entry
		pondGuidePlot = if entry then plot else nil
	end
	if entry then
		applyPondGuideStep(entry, step)
	end
end

-- Map.Decor vendor NPC binding ----------------------------------------------------------

local function clearVendorEntries()
	for _, entry in vendorEntries do
		restoreAndCleanupEntry(entry)
	end
	table.clear(vendorEntries)
end

local function scanVendorNpcs()
	clearVendorEntries()
	local decor = boundDecor
	if not decor then
		return
	end
	local npcsFolder = decor:FindFirstChild("Npcs")
	if not npcsFolder then
		return
	end
	for npcName, spec in VENDOR_SPECS do
		local npcModel = npcsFolder:FindFirstChild(npcName)
		if npcModel and npcModel:IsA("Model") then
			local panelTab = spec.panel
			local entry = buildNpcEntry(
				npcName,
				npcModel,
				spec.title,
				spec.subtitle,
				spec.accent,
				spec.actionText,
				10,
				spec.tips,
				function()
					fireOpenPanelRequested(panelTab)
				end,
				false
			)
			if entry then
				vendorEntries[npcModel] = entry
			end
		end
	end
end

local function disconnectAll(list: { RBXScriptConnection })
	for _, conn in list do
		conn:Disconnect()
	end
	table.clear(list)
end

local function scheduleRescan()
	if rescanWaiting then
		return
	end
	rescanWaiting = true
	task.delay(RESCAN_DELAY, function()
		rescanWaiting = false
		applyHubSpawnFix()
		scanVendorNpcs()
	end)
end

local function refreshBinding()
	local map = Workspace:FindFirstChild(MAP_NAME)
	if map ~= boundMap then
		disconnectAll(mapConnections)
		boundMap = map
		if map then
			table.insert(mapConnections, map.ChildAdded:Connect(refreshBinding))
			table.insert(mapConnections, map.ChildRemoved:Connect(refreshBinding))
		end
		applyHubSpawnFix()
		destroyPondGuide()
		refreshPondGuide()
	end

	local decor = if map then map:FindFirstChild(DECOR_NAME) else nil
	if decor ~= boundDecor then
		disconnectAll(decorConnections)
		clearVendorEntries()
		boundDecor = decor
		if decor then
			table.insert(decorConnections, decor.ChildAdded:Connect(scheduleRescan))
			table.insert(decorConnections, decor.ChildRemoved:Connect(scheduleRescan))
			-- Streaming: vendor NPC models (Atomic) arrive and leave inside Decor.Npcs,
			-- which the direct-child signals above do not see.
			local function onNpcChange(instance: Instance)
				local parent = instance.Parent
				if parent and parent.Name == "Npcs" and parent.Parent == decor and instance:IsA("Model") then
					scheduleRescan()
				end
			end
			table.insert(decorConnections, decor.DescendantAdded:Connect(onNpcChange))
			table.insert(decorConnections, decor.DescendantRemoving:Connect(onNpcChange))
			scanVendorNpcs()
		end
	end
end

-- Top-centre HUD chips ------------------------------------------------------------------
-- The speech bubble is a world BillboardGui, so the HUD draws over it: when the camera puts it
-- where the weather chip, its forecast line or the live-event chip sit, the bubble fades out
-- instead of showing half-hidden behind them (playtest 2026-12-19: Wren's bubble sat partly
-- behind the weather chip). The chip area is re-read a few times a second, not every frame.

local CHIP_NAMES = { "WeatherHolder", "WeatherForecast", "LiveEventChip" }
local CHIP_REFRESH_SECONDS = 0.25
local CHIP_MARGIN = 10 -- px of clear space kept around the chips
local SPEECH_SIZE_STUDS = Vector2.new(7.4, 2.2 * 0.86) -- the visible bubble (createSpeechBillboard)
local TITLE_SIZE_STUDS = Vector2.new(6.4, 2.05) -- the name card (createTitleBillboard)
-- Hysteresis for the name card (studio pass 2): a hidden card must clear the chips by this many
-- extra px before it shows again, and it never flips twice within CHIP_MIN_HOLD seconds, so a card
-- sitting on a chip's edge while the camera drifts does not blink.
local CHIP_HYSTERESIS_PX = 14
local CHIP_MIN_HOLD = 0.4

local chipRects: { Rect } = {}
local chipCache: { [string]: GuiObject? } = {}
local chipRectsAt = -math.huge

local function refreshChipRects(now: number)
	if now - chipRectsAt < CHIP_REFRESH_SECONDS then
		return
	end
	chipRectsAt = now
	table.clear(chipRects)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local inset = GuiService:GetGuiInset()
	for _, name in CHIP_NAMES do
		local chip = chipCache[name]
		if not chip or not chip:IsDescendantOf(playerGui) then
			local found = playerGui:FindFirstChild(name, true)
			chip = if found and found:IsA("GuiObject") then found else nil
			chipCache[name] = chip
		end
		if chip and chip.Visible and chip.AbsoluteSize.X > 0 then
			-- HUD ScreenGuis keep the top-bar inset (Kit.ScreenGui), viewport points do not.
			local topLeft = chip.AbsolutePosition + inset - Vector2.new(CHIP_MARGIN, CHIP_MARGIN)
			local size = chip.AbsoluteSize + Vector2.new(CHIP_MARGIN * 2, CHIP_MARGIN * 2)
			table.insert(chipRects, Rect.new(topLeft, topLeft + size))
		end
	end
end

-- Would this billboard (bubble or name card) land on a top-centre chip from where the camera is?
local function billboardHitsChips(gui: BillboardGui, sizeStuds: Vector2, camera: Camera, extraPx: number?): boolean
	if #chipRects == 0 then
		return false
	end
	local adornee = gui.Adornee
	if not (adornee and adornee:IsA("BasePart")) then
		return false
	end
	local centre = adornee.Position + gui.StudsOffsetWorldSpace
	local point, onScreen = camera:WorldToViewportPoint(centre)
	if not onScreen or point.Z <= 0 then
		return false
	end
	local pixelsPerStud = camera.ViewportSize.Y / (2 * point.Z * math.tan(math.rad(camera.FieldOfView) / 2))
	local half = sizeStuds * pixelsPerStud / 2 + Vector2.new(extraPx or 0, extraPx or 0)
	local minX, maxX = point.X - half.X, point.X + half.X
	local minY, maxY = point.Y - half.Y, point.Y + half.Y
	for _, rect in chipRects do
		if minX < rect.Max.X and maxX > rect.Min.X and minY < rect.Max.Y and maxY > rect.Min.Y then
			return true
		end
	end
	return false
end

-- Animation loop ------------------------------------------------------------------------

local function updateNpc(entry: NpcEntry, dt: number, now: number, playerPos: Vector3?)
	if entry.model.Parent == nil then
		return
	end

	local npcPos = entry.origin.Position
	local nearPlayer = false
	local targetYaw = 0
	if playerPos then
		local delta = Vector3.new(playerPos.X - npcPos.X, 0, playerPos.Z - npcPos.Z)
		local dist = delta.Magnitude
		if dist <= APPROACH_RADIUS then
			nearPlayer = true
			if dist > 0.25 then
				local localDir = entry.origin:VectorToObjectSpace(delta.Unit)
				targetYaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -MAX_TURN_RAD, MAX_TURN_RAD)
			end
		end
	end

	-- Cycle tip each time the player walks up anew.
	if nearPlayer and not entry.approached then
		entry.approached = true
		entry.tipIndex = (entry.tipIndex % #entry.tips) + 1
		entry.speechLabel.Text = entry.tips[entry.tipIndex]
	elseif not nearPlayer and entry.approached then
		entry.approached = false
	end

	-- Smooth look-at turn + gentle breathing bob.
	local step = math.clamp(dt, 1 / 240, 0.05)
	local turnAlpha = 1 - math.exp(-step * TURN_SMOOTHNESS)
	entry.currentYaw += (targetYaw - entry.currentYaw) * turnAlpha

	local bobY = if reducedMotion then 0 else math.sin(now * BOB_SPEED + entry.phase) * BOB_AMPLITUDE
	local bodyCFrame = entry.origin * CFrame.Angles(0, entry.currentYaw * BODY_TURN_SHARE, 0) + Vector3.new(0, bobY, 0)
	local headWorld = bodyCFrame * entry.headPivotOffset * CFrame.Angles(0, entry.currentYaw * HEAD_TURN_SHARE, 0)

	for _, info in entry.parts do
		if info.part.Parent ~= nil then
			local ref = if info.isHead then headWorld else bodyCFrame
			info.part.CFrame = ref * info.offset
		end
	end

	-- Smoothly fade speech bubble on approach.
	-- Phones: Wren's bubble repeats the hint the sidebar's next-step card already shows, and
	-- at spawn framing it lands on the weather banner, so only her name tag shows there.
	local bubbleAllowed = not (entry == pondGuideEntry and Kit.IsCompact())
	local camera = Workspace.CurrentCamera
	if camera and entry.titleGui.Parent ~= nil then
		-- The name card shows whenever it is in range; hide it while it sits under a chip.
		refreshChipRects(now)
		-- Hidden cards test with a wider box, so the show and hide edges are CHIP_HYSTERESIS_PX apart.
		local extra = if entry.titleHidden then CHIP_HYSTERESIS_PX else 0
		local hits = billboardHitsChips(entry.titleGui, TITLE_SIZE_STUDS, camera, extra)
		if hits ~= entry.titleHidden and now - entry.titleChangedAt >= CHIP_MIN_HOLD then
			entry.titleHidden = hits
			entry.titleChangedAt = now
		end
		entry.titleGui.Enabled = not entry.titleHidden
	end
	if nearPlayer and bubbleAllowed and camera then
		refreshChipRects(now)
		if billboardHitsChips(entry.speechGui, SPEECH_SIZE_STUDS, camera) then
			bubbleAllowed = false
		end
	end
	local targetAlpha = if nearPlayer and bubbleAllowed then 1 else 0
	if math.abs(entry.speechAlpha - targetAlpha) > 0.005 then
		entry.speechAlpha += (targetAlpha - entry.speechAlpha) * (1 - math.exp(-step * SPEECH_FADE_SPEED))
		if entry.speechAlpha < 0.02 and targetAlpha == 0 then
			entry.speechAlpha = 0
		elseif entry.speechAlpha > 0.98 and targetAlpha == 1 then
			entry.speechAlpha = 1
		end
		local visible = entry.speechAlpha > 0.01
		entry.speechGui.Enabled = visible
		if visible then
			entry.speechFrame.BackgroundTransparency = 1 - entry.speechAlpha * 0.94
			entry.speechLabel.TextTransparency = 1 - entry.speechAlpha
			entry.speechStroke.Transparency = 1 - entry.speechAlpha * 0.9
		end
	end
end

-- Public API ----------------------------------------------------------------------------

function HubNpcController.OnGuideRequested(fn: () -> ())
	table.insert(guideListeners, fn)
end

function HubNpcController.OnOpenPanelRequested(fn: (tab: string) -> ())
	table.insert(panelListeners, fn)
end

-- Fired when the player talks to Deckhand Wren, with the current guide step's
-- one-tap action (nil once there is nothing to do).
function HubNpcController.OnPondGuideRequested(fn: (action: GoalTracker.Action?) -> ())
	table.insert(pondGuideListeners, fn)
end

function HubNpcController.SetReducedMotion(enabled: boolean)
	reducedMotion = enabled
end

function HubNpcController.Init()
	ensureVisualsFolder()
end

function HubNpcController.Start()
	applyHubSpawnFix()
	if not guideEntry then
		guideEntry = buildCaptainReed()
	end

	Workspace.ChildAdded:Connect(refreshBinding)
	Workspace.ChildRemoved:Connect(refreshBinding)
	refreshBinding()

	ClientState.OnState(function(_snapshot: Types.Snapshot)
		refreshPondGuide()
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("Plot"):Connect(refreshPondGuide)
	task.spawn(function()
		if Onboarding.WaitForPresence(Players.LocalPlayer) then
			refreshPondGuide()
		end
	end)

	-- The per-frame NPC pass, tagged RII.HubNpc in the MicroProfiler.
	local function stepNpcs(dt: number)
		updatePlazaFillLight()

		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local cameraPos = camera.CFrame.Position

		local hrp = Lod.LocalRoot()
		local playerPos: Vector3? = if hrp then hrp.Position else nil
		local now = os.clock()

		local pondGuide = pondGuideEntry
		if pondGuide and (cameraPos - pondGuide.origin.Position).Magnitude <= ANIMATE_DISTANCE then
			updateNpc(pondGuide, dt, now, playerPos)
		end

		if (cameraPos - HUB_CENTER).Magnitude > ANIMATE_DISTANCE then
			return
		end

		if guideEntry then
			updateNpc(guideEntry, dt, now, playerPos)
		end
		for _, entry in vendorEntries do
			updateNpc(entry, dt, now, playerPos)
		end
	end
	RunService.PreRender:Connect(function(dt: number)
		debug.profilebegin(Performance.ProfilerTags.HubNpc)
		stepNpcs(dt)
		debug.profileend()
	end)
end

return HubNpcController
