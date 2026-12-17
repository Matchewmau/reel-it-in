--!strict
-- Client camera juice: trauma-based Perlin noise shake, smooth FOV targets and
-- punches, and non-blocking full-screen flash overlays. Honors reduced motion.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local RENDER_BIND_NAME = "ReelItInCameraJuice"
local DEFAULT_FOV = 70
local MIN_FOV = 45
local MAX_FOV = 95
local FOV_SMOOTH_RATE = 10

local TRAUMA_DECAY_PER_SEC = 1.65
local SHAKE_FREQUENCY = 18
local MAX_OFFSET_STUDS = 0.75
local MAX_ROLL_RAD = math.rad(3.2)
local MAX_ANGLE_RAD = math.rad(1.8)

local DEFAULT_PUNCH_DURATION = 0.25
local DEFAULT_FLASH_ALPHA = 0.35
local DEFAULT_FLASH_DURATION = 0.28
local REDUCED_MOTION_FOV_SCALE = 0.25

local started = false
local reducedMotion = false

local trauma = 0
local noiseTime = 0

local targetFOV = DEFAULT_FOV
local baseFOV = DEFAULT_FOV
local punchPeak = 0
local punchElapsed = 0
local punchDuration = DEFAULT_PUNCH_DURATION

local flashFrame: Frame? = nil
local flashTween: Tween? = nil
local flashSeq = 0

local function ensureFlashGui(): Frame?
	if flashFrame and flashFrame.Parent ~= nil then
		return flashFrame
	end
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CameraFlashGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 95
	gui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "Flash"
	frame.Size = UDim2.fromScale(1, 1)
	frame.Position = UDim2.fromScale(0, 0)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 1
	frame.Active = false
	frame.Visible = false
	frame.Parent = gui

	flashFrame = frame
	return frame
end

local function sampleNoise(t: number, seed: number): number
	return math.clamp(math.noise(t, seed, 0) * 1.4, -1, 1)
end

local function onRenderStepped(dt: number)
	local clampedDt = math.min(dt, 0.1)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	-- Smooth base FOV toward target, plus decaying punch offset.
	local desiredFOV = if reducedMotion
		then DEFAULT_FOV + (targetFOV - DEFAULT_FOV) * REDUCED_MOTION_FOV_SCALE
		else targetFOV
	local alpha = 1 - math.exp(-FOV_SMOOTH_RATE * clampedDt)
	baseFOV += (desiredFOV - baseFOV) * alpha

	local punchOffset = 0
	if punchPeak ~= 0 then
		punchElapsed += clampedDt
		if punchElapsed >= punchDuration then
			punchPeak = 0
			punchElapsed = 0
		else
			local remaining = 1 - (punchElapsed / punchDuration)
			punchOffset = punchPeak * remaining * remaining
		end
	end

	local finalFOV = math.clamp(baseFOV + punchOffset, MIN_FOV, MAX_FOV)
	if math.abs(camera.FieldOfView - finalFOV) > 0.01 then
		camera.FieldOfView = finalFOV
	end

	-- Organic trauma^2 rotational + positional shake using math.noise.
	if trauma <= 0 then
		return
	end

	trauma = math.max(0, trauma - TRAUMA_DECAY_PER_SEC * clampedDt)
	if reducedMotion or camera.CameraType == Enum.CameraType.Scriptable then
		return
	end

	noiseTime += clampedDt * SHAKE_FREQUENCY
	local shake = trauma * trauma
	if shake <= 1e-4 then
		return
	end

	local offsetX = sampleNoise(noiseTime, 1.7) * MAX_OFFSET_STUDS * shake
	local offsetY = sampleNoise(noiseTime, 13.3) * MAX_OFFSET_STUDS * shake
	local pitch = sampleNoise(noiseTime, 29.1) * MAX_ANGLE_RAD * shake
	local yaw = sampleNoise(noiseTime, 47.9) * MAX_ANGLE_RAD * shake
	local roll = sampleNoise(noiseTime, 73.5) * MAX_ROLL_RAD * shake

	camera.CFrame = camera.CFrame * CFrame.new(offsetX, offsetY, 0) * CFrame.Angles(pitch, yaw, roll)
end

function CameraController.AddTrauma(amount: number)
	if reducedMotion or amount <= 0 then
		return
	end
	trauma = math.clamp(trauma + amount, 0, 1)
end

function CameraController.PunchFOV(delta: number, duration: number?)
	if reducedMotion or delta == 0 then
		return
	end
	local currentRemaining = 0
	if punchPeak ~= 0 and punchDuration > 0 then
		local t = math.clamp(1 - (punchElapsed / punchDuration), 0, 1)
		currentRemaining = punchPeak * t * t
	end
	punchPeak = math.clamp(currentRemaining + delta, -20, 20)
	punchElapsed = 0
	punchDuration = math.max(duration or DEFAULT_PUNCH_DURATION, 0.05)
end

function CameraController.SetTargetFOV(fov: number?)
	targetFOV = math.clamp(fov or DEFAULT_FOV, MIN_FOV, MAX_FOV)
end

function CameraController.FlashScreen(color: Color3, maxAlpha: number?, duration: number?)
	local frame = ensureFlashGui()
	if not frame then
		return
	end

	-- "Reduce motion and flashes": no full-screen flash at all (was capped at 0.14).
	if reducedMotion then
		return
	end
	local alpha = math.clamp(maxAlpha or DEFAULT_FLASH_ALPHA, 0, 1)
	if alpha <= 0 then
		return
	end

	local dur = math.max(duration or DEFAULT_FLASH_DURATION, 0.05)
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end

	flashSeq += 1
	local seq = flashSeq
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1 - alpha
	frame.Visible = true

	local tween = TweenService:Create(
		frame,
		TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	flashTween = tween
	tween.Completed:Once(function()
		if flashSeq == seq and flashFrame then
			flashFrame.Visible = false
		end
	end)
	tween:Play()
end

function CameraController.SetReducedMotion(enabled: boolean)
	reducedMotion = enabled
	if enabled then
		trauma = 0
		punchPeak = 0
		punchElapsed = 0
	end
end

function CameraController.IsReducedMotion(): boolean
	return reducedMotion
end

function CameraController.Init()
	ensureFlashGui()
end

function CameraController.Start()
	if started then
		return
	end
	started = true

	local camera = Workspace.CurrentCamera
	if camera then
		baseFOV = camera.FieldOfView
	end
	ensureFlashGui()

	-- Run right after Roblox's CameraModule (Camera priority = 200) so shake
	-- layers cleanly without drifting the orbit camera.
	RunService:BindToRenderStep(RENDER_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, onRenderStepped)
end

return CameraController
