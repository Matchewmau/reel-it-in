--!strict
-- Pooled 3D world-space floating feedback text (+Gold ticks, Aura procs, Blessings).
-- Capped at MAX_ACTIVE concurrent popups and distance-culled so busy ponds stay light.

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Parent.UI.Kit)

local FloatingText = {}

local FOLDER_NAME = "Effects"
local MAX_ACTIVE = 18
local MAX_DISTANCE = 110 -- studs from camera; skips distant ponds
local RISE_STUDS = 2.6
local DRIFT_RADIUS = 0.72 -- subtle random horizontal wander in studs
local TOTAL_DURATION = 1.15 -- seconds from spawn to recycle
local POP_IN_TIME = 0.22 -- 0.2 -> 1.12 Back.Out
local SETTLE_TIME = 0.14 -- 1.12 -> 1.0 Quad.Out
local FADE_DELAY = 0.72 -- fade starts here and finishes at TOTAL_DURATION
local FADE_TIME = TOTAL_DURATION - FADE_DELAY
local BASE_TEXT_SIZE = 28
local BASE_STROKE_THICKNESS = 2.6
local BASE_WIDTH = 280
local BASE_HEIGHT = 80
local PARK_CFRAME = CFrame.new(0, -500, 0)

local POP_IN_TWEEN = TweenInfo.new(POP_IN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SETTLE_TWEEN = TweenInfo.new(SETTLE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RISE_TWEEN = TweenInfo.new(TOTAL_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_TWEEN = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

type Slot = {
	carrier: Part,
	billboard: BillboardGui,
	label: TextLabel,
	stroke: UIStroke,
	uiScale: UIScale,
	active: boolean,
	destroyed: boolean,
	generation: number,
	startedAt: number,
	tweens: { Tween },
}

local rng = Random.new()
local pool: { Slot } = {}
local isEnabled = true

local function getEffectsFolder(): Instance
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = Workspace
	return created
end

local function cancelTweens(slot: Slot)
	for _, tween in slot.tweens do
		tween:Cancel()
	end
	table.clear(slot.tweens)
end

local function createSlot(): Slot
	local carrier = Instance.new("Part")
	carrier.Name = "FloatingTextCarrier"
	carrier.Size = Vector3.new(0.2, 0.2, 0.2)
	carrier.CFrame = PARK_CFRAME
	carrier.Transparency = 1
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.CastShadow = false
	carrier.Parent = getEffectsFolder()

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FloatingTextGui"
	billboard.Adornee = carrier
	billboard.Size = UDim2.fromOffset(BASE_WIDTH, BASE_HEIGHT)
	billboard.MaxDistance = MAX_DISTANCE
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.ResetOnSpawn = false
	billboard.Active = false
	billboard.ClipsDescendants = false
	billboard.Enabled = false
	billboard.Parent = carrier

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.88, 0.88)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Kit.FontHeavy
	label.Text = ""
	label.TextSize = BASE_TEXT_SIZE
	label.TextColor3 = Kit.Theme.Text
	label.TextStrokeTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = false
	label.Active = false
	label.Parent = billboard

	local stroke = Instance.new("UIStroke")
	stroke.Color = Kit.Theme.PanelDark
	stroke.Thickness = BASE_STROKE_THICKNESS
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = label

	local slot: Slot = {
		carrier = carrier,
		billboard = billboard,
		label = label,
		stroke = stroke,
		uiScale = uiScale,
		active = false,
		destroyed = false,
		generation = 0,
		startedAt = 0,
		tweens = {},
	}

	carrier.Destroying:Once(function()
		slot.destroyed = true
		slot.active = false
		cancelTweens(slot)
	end)

	return slot
end

local function recycleSlot(slot: Slot)
	cancelTweens(slot)
	slot.active = false
	if not slot.destroyed then
		slot.billboard.Enabled = false
		slot.carrier.CFrame = PARK_CFRAME
	end
end

local function acquireSlot(): Slot
	-- Sweep any externally destroyed slots first and grab the first idle slot.
	local writeIndex = 1
	local idle: Slot? = nil
	local oldest: Slot? = nil

	for readIndex = 1, #pool do
		local slot = pool[readIndex]
		if not slot.destroyed then
			pool[writeIndex] = slot
			writeIndex += 1
			if not slot.active then
				if not idle then
					idle = slot
				end
			elseif not oldest or slot.startedAt < oldest.startedAt then
				oldest = slot
			end
		end
	end
	for clearIndex = writeIndex, #pool do
		pool[clearIndex] = nil
	end

	if idle then
		return idle
	end

	if #pool < MAX_ACTIVE then
		local fresh = createSlot()
		table.insert(pool, fresh)
		return fresh
	end

	-- Pool is at capacity: reclaim the oldest popup so fresh feedback always wins.
	local victim = oldest or pool[1]
	recycleSlot(victim)
	return victim
end

function FloatingText.SetEnabled(enabled: boolean)
	isEnabled = enabled
end

function FloatingText.Spawn(worldPos: Vector3, text: string, color: Color3, scale: number?)
	if not isEnabled or text == "" then
		return
	end

	local camera = Workspace.CurrentCamera
	if camera and (worldPos - camera.CFrame.Position).Magnitude > MAX_DISTANCE then
		return
	end

	local clampedScale = math.clamp(scale or 1, 0.5, 2.5)
	local slot = acquireSlot()
	if slot.carrier.Parent == nil then
		slot.carrier.Parent = getEffectsFolder()
	end

	cancelTweens(slot)
	slot.active = true
	slot.startedAt = os.clock()
	slot.generation += 1
	local gen = slot.generation

	local driftX = rng:NextNumber(-DRIFT_RADIUS, DRIFT_RADIUS)
	local driftZ = rng:NextNumber(-DRIFT_RADIUS, DRIFT_RADIUS)
	local endPos = worldPos + Vector3.new(driftX, RISE_STUDS, driftZ)

	local width = math.round(BASE_WIDTH * clampedScale)
	local height = math.round(BASE_HEIGHT * clampedScale)
	slot.carrier.CFrame = CFrame.new(worldPos)
	slot.billboard.Size = UDim2.fromOffset(width, height)
	slot.label.Text = text
	slot.label.TextColor3 = color
	slot.label.TextSize = math.round(BASE_TEXT_SIZE * clampedScale)
	slot.label.TextTransparency = 0
	slot.stroke.Thickness = math.clamp(BASE_STROKE_THICKNESS * clampedScale, 1.8, 4.0)
	slot.stroke.Transparency = 0
	slot.uiScale.Scale = 0.2
	slot.billboard.Enabled = true

	local riseTween = TweenService:Create(slot.carrier, RISE_TWEEN, { CFrame = CFrame.new(endPos) })
	local popTween = TweenService:Create(slot.uiScale, POP_IN_TWEEN, { Scale = 1.12 })
	table.insert(slot.tweens, riseTween)
	table.insert(slot.tweens, popTween)
	riseTween:Play()
	popTween:Play()

	task.delay(POP_IN_TIME, function()
		if slot.generation ~= gen or slot.destroyed then
			return
		end
		local settleTween = TweenService:Create(slot.uiScale, SETTLE_TWEEN, { Scale = 1.0 })
		table.insert(slot.tweens, settleTween)
		settleTween:Play()
	end)

	task.delay(FADE_DELAY, function()
		if slot.generation ~= gen or slot.destroyed then
			return
		end
		local textFade = TweenService:Create(slot.label, FADE_TWEEN, { TextTransparency = 1 })
		local strokeFade = TweenService:Create(slot.stroke, FADE_TWEEN, { Transparency = 1 })
		local scaleFade = TweenService:Create(slot.uiScale, FADE_TWEEN, { Scale = 0.9 })
		table.insert(slot.tweens, textFade)
		table.insert(slot.tweens, strokeFade)
		table.insert(slot.tweens, scaleFade)
		textFade:Play()
		strokeFade:Play()
		scaleFade:Play()
	end)

	task.delay(TOTAL_DURATION, function()
		if slot.generation ~= gen then
			return
		end
		recycleSlot(slot)
	end)
end

return FloatingText
