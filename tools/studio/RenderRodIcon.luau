--[[
	RenderRodIcon.luau: a temporary photo booth for rod-finish icons (assets/publish).
	Run in Edit mode through Studio MCP `execute_luau`. Creates no scripts and nothing
	that should be saved: everything lives in Workspace._IconStudio, 3000 studs above
	the map, and `_G.RodIconCleanup()` removes it and restores the editor camera.

	Steps (see assets/publish/README.md, "Rebuilding the icons"):
	  1. Run this file (sets up the rig with the first finish).
	  2. For each finish: execute_luau `_G.RodIconSkin("TidalGlass")`, then
	     screen_capture, and save the image as assets/publish/renders/<FinishId>.jpg.
	  3. execute_luau `_G.RodIconCleanup()`. Do not save the place with the rig in it.
	  4. python -I tools/publish/make_icons.py

	The rod is drawn exactly as FishingVisualController draws a finish (Neon parts take
	the accent, every other part the finish colour and material), against a flat green
	backdrop the compositor keys out. Framing keeps the rod inside the circle Creator
	Hub crops icons to.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Monetization = require(ReplicatedStorage.Shared.Config.Monetization)

local ROD = "AbyssalTrident" -- the chunkiest silhouette; thin rods read poorly at 512 px
local CENTER = Vector3.new(0, 3000, 0)
local CAMERA_DISTANCE = 25 -- at FOV 20 the rod spans ~70% of the frame height
local FIRST_SKIN = Monetization.RodSkinOrder[1]

local old = Workspace:FindFirstChild("_IconStudio")
if old then
	old:Destroy()
end
local studio = Instance.new("Folder")
studio.Name = "_IconStudio"
studio.Parent = Workspace

local backdrop = Instance.new("Part")
backdrop.Name = "Backdrop"
backdrop.Anchored = true
backdrop.CastShadow = false
backdrop.Size = Vector3.new(80, 80, 1)
backdrop.CFrame = CFrame.new(CENTER + Vector3.new(0, 0, -25))
backdrop.Color = Color3.fromRGB(0, 255, 0)
backdrop.Material = Enum.Material.SmoothPlastic
backdrop.Parent = studio

local lamp = Instance.new("Part")
lamp.Name = "Lamp"
lamp.Anchored = true
lamp.CanCollide = false
lamp.Transparency = 1
lamp.Size = Vector3.one
lamp.CFrame = CFrame.new(CENTER + Vector3.new(-12, 10, 20))
lamp.Parent = studio
local light = Instance.new("PointLight")
light.Range = 40
light.Brightness = 0.5
light.Shadows = false
light.Parent = lamp

local rod = (ReplicatedStorage.Assets.Rods :: any)[ROD]:Clone() :: Model
rod.Name = "IconRod"
rod.Parent = studio
local neon: { [BasePart]: boolean } = {}
for _, descendant in rod:GetDescendants() do
	if descendant:IsA("BasePart") then
		descendant.CastShadow = false
		neon[descendant] = descendant.Material == Enum.Material.Neon
	end
end
-- Three-quarter view: tip up and to the right, tilted away so the reel shows.
local direction = Vector3.new(1, 1, -0.6).Unit
rod:PivotTo(CFrame.lookAt(CENTER, CENTER + direction, Vector3.new(-0.3, 0.2, 1).Unit))
local box = rod:GetBoundingBox()
rod:PivotTo(rod:GetPivot() + (CENTER - box.Position))

local camera = Workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
camera.FieldOfView = 20
camera.CFrame = CFrame.new(CENTER + Vector3.new(0, 0, CAMERA_DISTANCE), CENTER)
camera.Focus = CFrame.new(CENTER)

local function applySkin(skinId: string)
	local skin = Monetization.RodSkins[skinId]
	assert(skin, `unknown rod finish {skinId}`)
	for part, isNeon in neon do
		if isNeon then
			part.Color = skin.accent
			part.Material = Enum.Material.Neon
		else
			part.Color = skin.color
			part.Material = skin.material
		end
	end
end

local function cleanup()
	local folder = Workspace:FindFirstChild("_IconStudio")
	if folder then
		folder:Destroy()
	end
	camera.CameraType = Enum.CameraType.Fixed
	camera.FieldOfView = 70
	camera.CFrame = CFrame.new(Vector3.new(0, 80, 160), Vector3.zero)
	_G.RodIconSkin = nil
	_G.RodIconCleanup = nil
end

_G.RodIconSkin = applySkin
_G.RodIconCleanup = cleanup
applySkin(FIRST_SKIN)

return `Icon studio ready ({ROD}, {FIRST_SKIN}). Finishes: {table.concat(Monetization.RodSkinOrder, ", ")}`
