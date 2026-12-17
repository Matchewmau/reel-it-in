--!strict
-- Draws the creature each player is carrying, for every player in the server.
--
-- ShowcaseService (server) replicates what is held through Player attributes;
-- this controller builds the real creature model at its real size (weight
-- drives scale, so a 4x fish really is huge), puts it in the character's hands
-- and makes it flop. Small catches are cradled in front of the chest; anything
-- longer than BIG_LENGTH is hoisted overhead. A fish that came straight off the
-- line leaps out of the water into the player's hands first.
--
-- Performance / streaming (plan 3.5, Config/Performance.Hold): another player's
-- character may stream out while they still hold a fish, so the model is shown only
-- while their HumanoidRootPart is in the world. Beyond Hold.HideDistance the fish is
-- hidden, beyond Mid its joints freeze, beyond AuraDistance its particles stop. The
-- loop is tagged RII.HoldVisual in the MicroProfiler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Rarities = require(Shared.Config.Rarities)
local Performance = require(Shared.Config.Performance)

local CreatureModel = require(script.Parent.Parent.Visual.CreatureModel)
local Effects = require(script.Parent.Parent.Visual.Effects)
local HighlightPool = require(script.Parent.Parent.Visual.HighlightPool)
local Lod = require(script.Parent.Parent.Visual.Lod)
local AudioController = require(script.Parent.AudioController)
local FishingVisualController = require(script.Parent.FishingVisualController)

type Held = {
	seq: number,
	built: CreatureModel.Built,
	size: Vector3, -- model extents at its real scale
	startedAt: number,
	from: Vector3?, -- where it leapt from, if it was just caught
	arrived: boolean,
	phase: number,
	leapTrail: Effects.TrailHandle?,
	posedArms: boolean,
	jointAccum: number, -- seconds since the last joint update (Mid tier)
	highlightColor: Color3?, -- Rare+ or mutated catches get a pooled Highlight while shown
	highlighted: boolean,
}

local BIG_LENGTH = 5 -- studs: >= this is carried overhead
local LEAP_TIME = 0.75 -- seconds for a fresh catch to fly from the water to the hands
local LEAP_ARC = 7 -- peak height of that leap, studs
local LEAP_TRAIL_LIFETIME = 0.32
local LEAP_TRAIL_WATER_COLOR = Color3.fromRGB(170, 236, 255)
local BIG_SPLASH_WEIGHT_RATIO = 2.5
local FLOP_TEMPO = 11 -- tail-beat speed while held
local FLOP_INTENSITY = 1.5 -- how hard it thrashes compared with swimming
local CARD_DISTANCE = 70
local CARD_SIZE = Vector2.new(5.6, 2.15) -- studs
local COLOSSAL_GOLD = Color3.fromRGB(255, 208, 72)
local CARD_GOLD_BORDER = Color3.fromRGB(214, 174, 92)
local MUTATION_IDS: { Types.MutationId } =
	{ "Normal", "Albino", "Golden", "Bioluminescent", "StormCharged", "VoidTouched" }

local HoldLod = Performance.Hold

local HoldVisualController = {}

local held: { [Player]: Held } = {}
local container: Folder

local function toMutation(value: any): Types.MutationId
	for _, id: Types.MutationId in MUTATION_IDS do
		if id == value then
			return id
		end
	end
	return "Normal"
end

local function setJointTransform(joint: Instance?, transform: CFrame)
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		(joint :: any).Transform = transform
	end
end

local function resetArms(character: Model)
	local rightUpper = character:FindFirstChild("RightUpperArm")
	local leftUpper = character:FindFirstChild("LeftUpperArm")
	local rightLower = character:FindFirstChild("RightLowerArm")
	local leftLower = character:FindFirstChild("LeftLowerArm")
	if rightUpper or leftUpper then
		setJointTransform(rightUpper and rightUpper:FindFirstChild("RightShoulder"), CFrame.identity)
		setJointTransform(leftUpper and leftUpper:FindFirstChild("LeftShoulder"), CFrame.identity)
		setJointTransform(rightLower and rightLower:FindFirstChild("RightElbow"), CFrame.identity)
		setJointTransform(leftLower and leftLower:FindFirstChild("LeftElbow"), CFrame.identity)
		return
	end
	local torso = character:FindFirstChild("Torso")
	if torso then
		local r6Right = torso:FindFirstChild("Right Shoulder") or torso:FindFirstChild("RightShoulder")
		local r6Left = torso:FindFirstChild("Left Shoulder") or torso:FindFirstChild("LeftShoulder")
		setJointTransform(r6Right, CFrame.identity)
		setJointTransform(r6Left, CFrame.identity)
	end
end

local function cleanupLeapTrail(entry: Held, immediate: boolean)
	local trailHandle = entry.leapTrail
	if not trailHandle then
		return
	end
	entry.leapTrail = nil
	trailHandle.Trail.Enabled = false
	if immediate then
		if trailHandle.Trail.Parent ~= nil then
			trailHandle.Trail:Destroy()
		end
		if trailHandle.A0.Parent ~= nil then
			trailHandle.A0:Destroy()
		end
		if trailHandle.A1.Parent ~= nil then
			trailHandle.A1:Destroy()
		end
	else
		task.delay(LEAP_TRAIL_LIFETIME + 0.05, function()
			if trailHandle.Trail.Parent ~= nil then
				trailHandle.Trail:Destroy()
			end
			if trailHandle.A0.Parent ~= nil then
				trailHandle.A0:Destroy()
			end
			if trailHandle.A1.Parent ~= nil then
				trailHandle.A1:Destroy()
			end
		end)
	end
end

local function destroy(player: Player)
	local existing = held[player]
	if existing then
		HighlightPool.Release("hold_" .. player.UserId)
		cleanupLeapTrail(existing, true)
		if existing.posedArms and player.Character then
			resetArms(player.Character)
		end
		existing.built.model:Destroy()
		held[player] = nil
	end
end

local function addCard(built: CreatureModel.Built, weight: number, size: Vector3)
	local mutations = built.mutations
	local info = Rarities.Get(built.species.rarity)
	local weightRatio = weight / built.species.baseWeight
	local isColossal = weightRatio >= Creatures.Weight.ColossalMinRatio

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HeldCard"
	billboard.Adornee = built.root
	billboard.Size = UDim2.fromScale(CARD_SIZE.X, CARD_SIZE.Y)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + CARD_SIZE.Y / 2 + 0.45, 0)
	billboard.MaxDistance = CARD_DISTANCE
	billboard.LightInfluence = 0
	billboard.Parent = built.root

	local borderColor = if isColossal
		then COLOSSAL_GOLD
		elseif built.species.rarity == "Common" then CARD_GOLD_BORDER
		else info.color

	-- Crisp dark-navy rounded card (reference/HUD design.jpeg)
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.fromScale(0.5, 0.04)
	card.Size = UDim2.fromScale(0.96, 0.82)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	card.BackgroundTransparency = 0.06
	card.BorderSizePixel = 0
	card.ZIndex = 2
	card.Parent = billboard

	local cardGradient = Instance.new("UIGradient")
	cardGradient.Rotation = 90
	cardGradient.Color = ColorSequence.new(Color3.fromRGB(28, 38, 56), Color3.fromRGB(13, 19, 31))
	cardGradient.Parent = card

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.22, 0)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = borderColor
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card

	-- Subtle speech-bubble pointer notch centered below the card
	local notch = Instance.new("Frame")
	notch.Name = "Pointer"
	notch.AnchorPoint = Vector2.new(0.5, 0.5)
	notch.Position = UDim2.fromScale(0.5, 0.86)
	notch.Size = UDim2.fromScale(0.08, 0.2)
	notch.Rotation = 45
	notch.BackgroundColor3 = Color3.fromRGB(13, 19, 31)
	notch.BackgroundTransparency = 0.06
	notch.BorderSizePixel = 0
	notch.ZIndex = 1
	notch.Parent = billboard

	local notchStroke = Instance.new("UIStroke")
	notchStroke.Color = borderColor
	notchStroke.Thickness = 1.6
	notchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	notchStroke.Parent = notch

	local isRareOrBetter = Rarities.IsAtLeast(built.species.rarity, "Rare")
	local isSpecial = isColossal or isRareOrBetter or #mutations > 0

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "SpeciesName"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromScale(0.05, 0.08)
	nameLabel.Size = UDim2.fromScale(0.9, 0.44)
	nameLabel.Font = Enum.Font.GothamBlack
	nameLabel.Text = if isSpecial then `★ {built.species.name} ★` else built.species.name
	nameLabel.TextScaled = true
	nameLabel.TextXAlignment = Enum.TextXAlignment.Center
	nameLabel.TextColor3 = if isColossal
		then COLOSSAL_GOLD
		elseif isRareOrBetter then info.color:Lerp(Color3.fromRGB(255, 252, 244), 0.35)
		else Color3.fromRGB(255, 252, 244)
	nameLabel.TextStrokeColor3 = Color3.fromRGB(10, 14, 22)
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.ZIndex = 3
	nameLabel.Parent = card

	local detailParts = {
		`<font color="#{info.color:ToHex()}">[{built.species.rarity}]</font>  {Format.Weight(weight)}`,
	}
	if isColossal then
		table.insert(detailParts, `<font color="#{COLOSSAL_GOLD:ToHex()}">★ COLOSSAL</font>`)
	end
	-- Stacked mutations: every name, rarest first ("Void-Touched Golden"); the card text scales.
	if #mutations > 0 then
		table.insert(detailParts, Mutations.PrefixName(mutations))
	end

	local detailLabel = Instance.new("TextLabel")
	detailLabel.Name = "Details"
	detailLabel.BackgroundTransparency = 1
	detailLabel.Position = UDim2.fromScale(0.05, 0.54)
	detailLabel.Size = UDim2.fromScale(0.9, 0.36)
	detailLabel.Font = Enum.Font.GothamBold
	detailLabel.RichText = true
	detailLabel.Text = table.concat(detailParts, " · ")
	detailLabel.TextScaled = true
	detailLabel.TextColor3 = Color3.fromRGB(236, 240, 246)
	detailLabel.TextStrokeColor3 = Color3.fromRGB(10, 14, 22)
	detailLabel.TextStrokeTransparency = 0.3
	detailLabel.ZIndex = 3
	detailLabel.Parent = card
end

local function create(
	player: Player,
	seq: number,
	speciesId: string,
	weight: number,
	mutation: Types.MutationId,
	mutations: { Types.MutationId }
): Held?
	local built = CreatureModel.Build(speciesId, weight, mutation, true, { mutations = mutations })
	if not built then
		return nil
	end
	local size = built.model:GetExtentsSize()
	addCard(built, weight, size)

	local from: Vector3? = nil
	local leapTrail: Effects.TrailHandle? = nil
	local rarityColor = Rarities.Get(built.species.rarity).color
	if player:GetAttribute("HeldFromCatch") == true then
		from = FishingVisualController.GetRecentCastPoint(player, 2)
		if from then
			local weightRatio = weight / built.species.baseWeight
			local isBigSplash = weightRatio >= BIG_SPLASH_WEIGHT_RATIO
			Effects.Splash(from, if isBigSplash then 2.7 else 2.2)
			AudioController.PlayAt(if isBigSplash then "SplashBig" else "SplashSmall", from)

			local body = built.model:FindFirstChild("Body")
			local trailPart: BasePart = if body and body:IsA("BasePart") then body else built.root
			local halfSpan = math.clamp(size.Y * 0.35, 0.35, 1.35)
			local trailColor = if Rarities.IsAtLeast(built.species.rarity, "Rare")
				then LEAP_TRAIL_WATER_COLOR:Lerp(rarityColor, 0.45)
				else LEAP_TRAIL_WATER_COLOR
			leapTrail = Effects.AttachTrail(
				trailPart,
				Vector3.new(0, halfSpan, 0),
				Vector3.new(0, -halfSpan, 0),
				trailColor,
				LEAP_TRAIL_LIFETIME
			)
		end
	end

	built.model.Parent = container

	local highlightColor: Color3? = nil
	local highlighted = false
	if Rarities.IsAtLeast(built.species.rarity, "Rare") or #built.mutations > 0 then
		highlightColor = rarityColor
		highlighted = HighlightPool.Acquire(
			"hold_" .. player.UserId,
			built.model,
			rarityColor,
			rarityColor,
			0.78,
			0.15,
			"Flex"
		) ~= nil
	end

	return {
		seq = seq,
		built = built,
		size = size,
		startedAt = os.clock(),
		from = from,
		arrived = from == nil,
		phase = (player.UserId % 628) / 100,
		leapTrail = leapTrail,
		posedArms = false,
		jointAccum = 0,
		highlightColor = highlightColor,
		highlighted = highlighted,
	}
end

-- Unparenting releases the pooled Highlight (HighlightPool watches ancestry).
local function hideModel(entry: Held)
	if entry.built.model.Parent ~= nil then
		entry.built.model.Parent = nil
	end
	entry.highlighted = false
end

local function showModel(player: Player, entry: Held)
	if entry.built.model.Parent ~= container then
		entry.built.model.Parent = container
	end
	local color = entry.highlightColor
	if color and not entry.highlighted then
		entry.highlighted = HighlightPool.Acquire(
			"hold_" .. player.UserId,
			entry.built.model,
			color,
			color,
			0.78,
			0.15,
			"Flex"
		) ~= nil
	end
end

-- Two-hand procedural arm posing: cradles small catches (< 5 studs) at chest
-- height, hoists trophy fish (>= 5 studs) overhead. Supports both Motor6D and
-- AnimationConstraint joints on R15 and R6 avatars.
local function poseArms(character: Model, overhead: boolean, now: number, phase: number)
	local bob = math.sin(now * 5 + phase) * math.rad(2)
	local rightUpper = character:FindFirstChild("RightUpperArm")
	local leftUpper = character:FindFirstChild("LeftUpperArm")
	local rightLower = character:FindFirstChild("RightLowerArm")
	local leftLower = character:FindFirstChild("LeftLowerArm")
	if rightUpper or leftUpper then
		local rightShoulder = rightUpper and rightUpper:FindFirstChild("RightShoulder")
		local leftShoulder = leftUpper and leftUpper:FindFirstChild("LeftShoulder")
		local rightElbow = rightLower and rightLower:FindFirstChild("RightElbow")
		local leftElbow = leftLower and leftLower:FindFirstChild("LeftElbow")
		if overhead then
			setJointTransform(rightShoulder, CFrame.Angles(math.rad(162) + bob, 0, math.rad(14)))
			setJointTransform(leftShoulder, CFrame.Angles(math.rad(162) + bob, 0, math.rad(-14)))
			setJointTransform(rightElbow, CFrame.Angles(math.rad(16), 0, 0))
			setJointTransform(leftElbow, CFrame.Angles(math.rad(16), 0, 0))
		else
			setJointTransform(rightShoulder, CFrame.Angles(math.rad(58) + bob, 0, math.rad(-18)))
			setJointTransform(leftShoulder, CFrame.Angles(math.rad(58) + bob, 0, math.rad(18)))
			setJointTransform(rightElbow, CFrame.Angles(math.rad(56), 0, 0))
			setJointTransform(leftElbow, CFrame.Angles(math.rad(56), 0, 0))
		end
		return
	end

	local torso = character:FindFirstChild("Torso")
	if torso then
		local angle = (if overhead then math.rad(162) else math.rad(76)) + bob
		local rightShoulder = torso:FindFirstChild("Right Shoulder") or torso:FindFirstChild("RightShoulder")
		local leftShoulder = torso:FindFirstChild("Left Shoulder") or torso:FindFirstChild("LeftShoulder")
		setJointTransform(rightShoulder, CFrame.Angles(0, 0, angle))
		setJointTransform(leftShoulder, CFrame.Angles(0, 0, -angle))
	end
end

local function update(player: Player, entry: Held, now: number, dt: number)
	-- Only while the character is streamed in: a streamed-out character keeps its last
	-- position, and the fish would hang in the air where it was.
	local root = Lod.CharacterRoot(player)
	local character = player.Character
	if not character or not root then
		hideModel(entry)
		return
	end

	local distanceScale = Lod.DistanceScale()
	local distance = Lod.CameraDistance(root.Position)
	local hideAt = HoldLod.HideDistance * distanceScale * math.max(1, entry.built.length / HoldLod.HideReferenceLength)
	if distance > hideAt and player ~= Players.LocalPlayer then
		hideModel(entry)
		return
	end
	showModel(player, entry)
	CreatureModel.SetEffects(entry.built.effects, distance <= HoldLod.AuraDistance * distanceScale, Lod.ParticleScale())
	-- Joints: every frame when near, JointRateMid when mid, frozen beyond.
	local animateJoints = distance <= HoldLod.NearDistance * distanceScale
	if not animateJoints and distance <= HoldLod.MidDistance * distanceScale then
		entry.jointAccum += dt
		local interval = 1 / HoldLod.JointRateMid
		if entry.jointAccum >= interval then
			entry.jointAccum %= interval
			animateJoints = true
		end
	end

	-- Carried sideways (the fish's length across the body), head to the player's left.
	local overhead = entry.built.length >= BIG_LENGTH
	local carry
	if overhead then
		carry = root.CFrame * CFrame.new(0, 3.6 + entry.size.Y / 2, 0) * CFrame.Angles(0, math.rad(90), 0)
	else
		carry = root.CFrame
			* CFrame.new(0, 0.3, -(1.3 + entry.size.X / 2))
			* CFrame.Angles(0, math.rad(90), math.rad(8))
	end

	local from = entry.from
	local elapsed = now - entry.startedAt
	if from and not entry.arrived then
		if elapsed < LEAP_TIME then
			-- Fresh catch: arc out of the water, tumbling, into the hands.
			local t = elapsed / LEAP_TIME
			local eased = 1 - (1 - t) ^ 2
			local position = from:Lerp(carry.Position, eased) + Vector3.new(0, math.sin(t * math.pi) * LEAP_ARC, 0)
			entry.built.root.CFrame = CFrame.new(position) * carry.Rotation * CFrame.Angles(0, 0, t * math.pi * 2)
			if animateJoints then
				CreatureModel.AnimateSwim(entry.built.joints, now * FLOP_TEMPO * 1.6, now, entry.phase, 2)
			end
			return
		end
		entry.arrived = true
		cleanupLeapTrail(entry, false)
		Effects.Burst(carry.Position, Rarities.Get(entry.built.species.rarity).color, 1.2)
	end

	-- A little struggle so it reads as alive, not a prop.
	local wiggle = CFrame.Angles(0, math.sin(now * 5 + entry.phase) * 0.08, math.sin(now * 3.2 + entry.phase) * 0.06)
	entry.built.root.CFrame = carry * wiggle
	if animateJoints then
		CreatureModel.AnimateSwim(entry.built.joints, now * FLOP_TEMPO + entry.phase, now, entry.phase, FLOP_INTENSITY)
	end
	poseArms(character, overhead, now, entry.phase)
	entry.posedArms = true
end

function HoldVisualController.Init()
	container = Instance.new("Folder")
	container.Name = "HeldCreatures"
	container.Parent = Workspace
end

function HoldVisualController.Start()
	Players.PlayerRemoving:Connect(destroy)

	-- PreSimulation: after the Animator, and where Motor6D.Transform writes are picked up.
	RunService.PreSimulation:Connect(function(dt: number)
		debug.profilebegin(Performance.ProfilerTags.HoldVisual)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local speciesId = player:GetAttribute("HeldSpecies")
			local weight = player:GetAttribute("HeldWeight")
			local seq = player:GetAttribute("HeldSeq")
			if type(speciesId) ~= "string" or type(weight) ~= "number" or type(seq) ~= "number" then
				destroy(player)
			else
				local existing: Held? = held[player]
				if not existing or existing.seq ~= seq then
					destroy(player)
					-- HeldMutations (stacking) lists every mutation; HeldMutation is the primary.
					existing = create(
						player,
						seq,
						speciesId,
						weight,
						toMutation(player:GetAttribute("HeldMutation")),
						Mutations.FromAttribute(player:GetAttribute("HeldMutations"))
					)
					if existing then
						held[player] = existing
					end
				end
				if existing then
					update(player, existing, now, dt)
				end
			end
		end
		debug.profileend()
	end)
end

return HoldVisualController
