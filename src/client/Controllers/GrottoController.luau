--!strict
-- The Ember Grotto (the Thermal water, greybox v5) on this client:
--   * the cave grade: while the local character is inside Map.EmberGrotto.Interior, a
--     ColorCorrectionEffect owned here tweens in (warm, a little darker, more contrast)
--     and back out on leaving. Lighting.Brightness and Lighting.Ambient are never written;
--     the day/night cycle and weather keep them.
--   * shelter: WeatherVisualController.SetSheltered stops the rain under the roof, and
--     AudioController.SetZoneReverb gives the SFX a cave reverb.
--   * the Tide gate: below Prestige.BiomeLevel("Thermal") a cooled lava plug (local,
--     anchored, colliding) seals the mouth with a sign saying when it opens. The server
--     refuses Thermal casts and travel on its own; the plug only shows the rule.
--
-- Streaming-safe: Map.EmberGrotto is an Atomic model that can stream out, so the
-- Interior and SealSpot geometry (static) is cached the first time it is in the world,
-- the plug lives in Workspace (outside the streamed model), and the character is read
-- through Lod.LocalRoot. Tunables: Config/Grotto.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Grotto = require(Shared.Config.Grotto)
local Prestige = require(Shared.Config.Prestige)

local Lod = require(script.Parent.Parent.Visual.Lod)
local AudioController = require(script.Parent.AudioController)
local WeatherVisualController = require(script.Parent.WeatherVisualController)

local GrottoController = {}

type Box = { cframe: CFrame, size: Vector3 }

local player = Players.LocalPlayer

local interiorBox: Box? = nil
local sealBox: Box? = nil
local inside = false
local grade: ColorCorrectionEffect? = nil
local gradeTween: Tween? = nil
local plug: Model? = nil
local plugBody: BasePart? = nil

-- Map lookups -------------------------------------------------------------------------------

-- Cache a named part's geometry the first time it is in the world (it never moves).
local function findBox(name: string): Box?
	local map = Workspace:FindFirstChild("Map")
	local grotto = map and map:FindFirstChild(Grotto.MapName)
	local part = grotto and grotto:FindFirstChild(name)
	if part and part:IsA("BasePart") and Lod.InWorld(part) then
		return { cframe = part.CFrame, size = part.Size }
	end
	return nil
end

local function contains(box: Box, position: Vector3): boolean
	local offset = box.cframe:PointToObjectSpace(position)
	local half = box.size / 2
	return math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z
end

-- The cave grade -------------------------------------------------------------------------

local function ensureGrade(): ColorCorrectionEffect
	local existing = grade
	if existing and existing.Parent == Lighting then
		return existing
	end
	local found = Lighting:FindFirstChild(Grotto.Grade.Name)
	local effect = if found and found:IsA("ColorCorrectionEffect") then found else Instance.new("ColorCorrectionEffect")
	effect.Name = Grotto.Grade.Name
	effect.Brightness = 0
	effect.Contrast = 0
	effect.Saturation = 0
	effect.TintColor = Color3.new(1, 1, 1)
	effect.Enabled = true
	effect.Parent = Lighting
	grade = effect
	return effect
end

local function tweenGrade(on: boolean)
	local effect = ensureGrade()
	local previous = gradeTween
	if previous then
		previous:Cancel()
	end
	local config = Grotto.Grade
	local tween = TweenService:Create(
		effect,
		TweenInfo.new(if on then config.TweenIn else config.TweenOut, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{
			Brightness = if on then config.Brightness else 0,
			Contrast = if on then config.Contrast else 0,
			Saturation = if on then config.Saturation else 0,
			TintColor = if on then config.Tint else Color3.new(1, 1, 1),
		}
	)
	gradeTween = tween
	tween:Play()
end

local function setInside(on: boolean)
	if on == inside then
		return
	end
	inside = on
	tweenGrade(on)
	WeatherVisualController.SetSheltered(on)
	AudioController.SetZoneReverb(if on then Grotto.Reverb else nil)
	-- A locked player who is somehow already inside (a Tide set back in testing) can
	-- always walk out: the plug only collides for players outside.
	local body = plugBody
	if body then
		body.CanCollide = not on
	end
end

-- The Tide gate ------------------------------------------------------------------------------

local function tideLevel(): number
	local value = player:GetAttribute("TideLevel")
	return if type(value) == "number" then value else 0
end

local function isLocked(): boolean
	return not Prestige.IsBiomeUnlocked(tideLevel(), Grotto.Biome)
end

local function removePlug()
	local model = plug
	plug, plugBody = nil, nil
	if model then
		model:Destroy()
	end
end

local function buildPlug(box: Box)
	local config = Grotto.Seal
	local model = Instance.new("Model")
	model.Name = config.Name

	local body = Instance.new("Part")
	body.Name = "Plug"
	body.Anchored = true
	body.CanCollide = not inside
	body.CanTouch = false
	body.Size = box.size
	body.CFrame = box.cframe
	body.Color = config.Color
	body.Material = config.Material
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Parent = model
	model.PrimaryPart = body

	-- Faint cracks on the hub-facing (-Z, Front) face: fixed zig-zags, no randomness, so
	-- every player sees the same plug.
	local width, height, depth = box.size.X, box.size.Y, box.size.Z
	for index = 1, config.CrackCount do
		local x = -width / 2 + width * (index - 0.5) / config.CrackCount
		local length = height * (0.35 + 0.12 * (index % 3))
		local crack = Instance.new("Part")
		crack.Name = "Crack"
		crack.Anchored = true
		crack.CanCollide = false
		crack.CanQuery = false
		crack.CanTouch = false
		crack.CastShadow = false
		crack.Material = Enum.Material.Neon
		crack.Color = config.CrackColor
		crack.Transparency = config.CrackTransparency
		crack.Size = Vector3.new(0.35, length, 0.1)
		crack.CFrame = box.cframe
			* CFrame.new(x, -height / 2 + length / 2 + height * 0.08 * (index % 2), -depth / 2 - 0.06)
			* CFrame.Angles(0, 0, math.rad(if index % 2 == 0 then 11 else -9))
		crack.Parent = model
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SealSign"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = body
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.42)
	text.Size = UDim2.fromScale(0.8, 0.22)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextWrapped = true
	text.TextColor3 = config.TextColor
	text.TextStrokeTransparency = 0.4
	text.Text = (string.gsub(config.Text, "{level}", tostring(Prestige.BiomeLevel(Grotto.Biome))))
	text.Parent = gui

	model.Parent = Workspace
	plug, plugBody = model, body
end

local function refreshPlug()
	if not isLocked() then
		removePlug()
		return
	end
	local box = sealBox
	if box and not plug then
		buildPlug(box)
	end
end

-- Lifecycle ----------------------------------------------------------------------------------

local function poll()
	if not interiorBox then
		interiorBox = findBox(Grotto.InteriorName)
	end
	if not sealBox then
		sealBox = findBox(Grotto.SealSpotName)
		if sealBox then
			refreshPlug()
		end
	end
	local root = Lod.LocalRoot()
	local box = interiorBox
	setInside(root ~= nil and box ~= nil and contains(box, root.Position))
end

function GrottoController.Init()
	ensureGrade()
end

function GrottoController.Start()
	player:GetAttributeChangedSignal("TideLevel"):Connect(refreshPlug)
	task.spawn(function()
		while true do
			poll()
			task.wait(Grotto.PollSeconds)
		end
	end)
end

return GrottoController
