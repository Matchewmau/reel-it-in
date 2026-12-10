--!strict
-- Shared client level-of-detail helpers (improvement plan 3.5): the low-end device
-- profile, the effective Low VFX state, a camera frustum test, and streaming-safe
-- lookups for world instances that may stream in and out.
--
-- Tunables live in Config/Performance. Controllers read the state here every frame
-- (cheap field reads) and subscribe with Lod.OnChanged to react when it flips.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Performance = require(Shared.Config.Performance)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Kit = require(script.Parent.Parent.UI.Kit)

local Lod = {}

local started = false
local lowEnd = false
local settingLowVfx = false
local listeners: { () -> () } = {}
local cameraConnection: RBXScriptConnection? = nil

local function savedQualityLevel(): number
	-- 0 = Automatic (unknown to a LocalScript), 1..10 = the player's chosen level.
	local ok, value = pcall(function(): number
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return if ok and type(value) == "number" then value else 0
end

local function computeLowEnd(): boolean
	local config = Performance.LowEnd
	if config.UseCompactLayout and Kit.IsCompact() then
		return true
	end
	local quality = savedQualityLevel()
	return quality >= 1 and quality <= config.MaxSavedQualityLevel
end

local function notify()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

local function refresh()
	local wasLowVfx = Lod.LowVfx()
	local wasLowEnd = lowEnd
	lowEnd = computeLowEnd()
	if wasLowEnd ~= lowEnd or wasLowVfx ~= Lod.LowVfx() then
		notify()
	end
end

local function watchCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
	end
	refresh()
end

local function ensureStarted()
	if started then
		return
	end
	started = true
	lowEnd = computeLowEnd()
	settingLowVfx = ClientSettings.Get().lowVfx
	ClientSettings.OnChanged(function(settings)
		if settings.lowVfx ~= settingLowVfx then
			settingLowVfx = settings.lowVfx
			notify()
		end
	end)
	pcall(function()
		local gameSettings = UserSettings():GetService("UserGameSettings")
		gameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(refresh)
	end)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
end

-- Device profile --------------------------------------------------------------------------

-- True on phones / touch-only screens and at low saved graphics quality.
function Lod.IsLowEnd(): boolean
	ensureStarted()
	return lowEnd
end

-- The Low VFX setting, or a low-end device when Performance.LowEnd.ImpliesLowVfx.
function Lod.LowVfx(): boolean
	ensureStarted()
	return settingLowVfx or (lowEnd and Performance.LowEnd.ImpliesLowVfx)
end

-- Multiplier for every LOD distance (shorter on low-end devices).
function Lod.DistanceScale(): number
	ensureStarted()
	return if lowEnd then Performance.LowEnd.DistanceScale else 1
end

-- Multiplier for authored ParticleEmitter rates.
function Lod.ParticleScale(): number
	return if Lod.LowVfx() then Performance.Particles.LowVfxRateScale else 1
end

-- Called (deferred) whenever IsLowEnd or LowVfx changes. Returns a disconnect function.
function Lod.OnChanged(fn: () -> ()): () -> ()
	ensureStarted()
	table.insert(listeners, fn)
	return function()
		local index = table.find(listeners, fn)
		if index then
			table.remove(listeners, index)
		end
	end
end

-- Camera ------------------------------------------------------------------------------------

-- Conservative sphere-vs-view-frustum test against the four side planes (no near or
-- far plane): false only when the sphere is certainly off-screen.
function Lod.InView(camera: Camera, center: Vector3, radius: number): boolean
	local relative = camera.CFrame:PointToObjectSpace(center)
	local depth = -relative.Z -- the camera looks down its -Z
	if depth < -radius then
		return false
	end
	local viewport = camera.ViewportSize
	local tanY = math.tan(math.rad(camera.FieldOfView) * 0.5)
	local tanX = tanY * viewport.X / math.max(viewport.Y, 1)
	if math.abs(relative.X) > depth * tanX + radius * math.sqrt(1 + tanX * tanX) then
		return false
	end
	if math.abs(relative.Y) > depth * tanY + radius * math.sqrt(1 + tanY * tanY) then
		return false
	end
	return true
end

-- Streaming ---------------------------------------------------------------------------------

-- Whether an instance is currently in the world. With StreamingEnabled, a streamed-out
-- instance keeps its Luau identity but is parented to nil, and a held reference
-- (a character, a map part) silently keeps its last position.
function Lod.InWorld(instance: Instance?): boolean
	return instance ~= nil and instance:IsDescendantOf(Workspace)
end

-- A player's HumanoidRootPart, only while their character is streamed in.
function Lod.CharacterRoot(player: Player?): BasePart?
	local character = if player then player.Character else nil
	if not character or not character:IsDescendantOf(Workspace) then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Distance from the current camera to a point (math.huge without a camera).
function Lod.CameraDistance(position: Vector3): number
	local camera = Workspace.CurrentCamera
	if not camera then
		return math.huge
	end
	return (position - camera.CFrame.Position).Magnitude
end

-- Convenience for controllers that only care about the local player.
function Lod.LocalRoot(): BasePart?
	return Lod.CharacterRoot(Players.LocalPlayer)
end

return Lod
