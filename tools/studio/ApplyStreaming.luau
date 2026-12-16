--[[
	ApplyStreaming.luau: turns on instance streaming for Reel It In (plan 3.5).
	Run in Edit mode through Studio MCP `execute_luau` (or the command bar), then save
	the place. Idempotent; creates no scripts. Pass a falsy STREAMING to turn it back off.

	Workspace settings (the game code works with streaming on or off):
	  StreamingEnabled          true
	  ModelStreamingBehavior    Improved   (models stream with their parts, not all at join)
	  StreamingMinRadius        64         (default; the player's own pond area loads first)
	  StreamingTargetRadius     512        (covers the ~480-stud basin from any point, so in
	                                        practice only low-memory devices stream anything out)
	  StreamOutBehavior         Opportunistic (free memory beyond the target radius when needed)
	  StreamingIntegrityMode    PauseOutsideLoadedArea (never walk onto unloaded ground)

	It also re-applies the model modes BuildGreybox / BuildEnvironment now author, so an
	existing place does not need a rebuild:
	  Map.Ponds.Pond<n>                     Persistent
	  Map.FishingZones, Map.TravelPoints    Persistent (converted from Folder to Model)
	  Map.Vendors.<Vendor>                  Atomic
	  Map.EmberGrotto                       Atomic (the cave streams in whole: no floor
	                                        without walls, no pool without its zone's room)
	  Map.Decor animated models, Decor.Npcs Atomic
	  Map.Decor CliffTops/CliffFaces/Forest SLIM level of detail (beta; skipped if unsupported)
]]

local Workspace = game:GetService("Workspace")

local STREAMING = true

local function setStreaming()
	Workspace.StreamingEnabled = STREAMING
	if not STREAMING then
		return
	end
	-- Not settable from Edit-mode Luau in current Studio (Improved is the engine default
	-- for new places); set it in Workspace properties if this place still shows Legacy.
	pcall(function()
		(Workspace :: any).ModelStreamingBehavior = (Enum :: any).ModelStreamingBehavior.Improved
	end)
	Workspace.StreamingMinRadius = 64
	Workspace.StreamingTargetRadius = 512
	Workspace.StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic
	Workspace.StreamingIntegrityMode = Enum.StreamingIntegrityMode.PauseOutsideLoadedArea
end

-- Folder -> Model with the same name, children and attributes (same parent).
local function asModel(container: Instance): Model
	if container:IsA("Model") then
		return container
	end
	local model = Instance.new("Model")
	model.Name = container.Name
	for name, value in container:GetAttributes() do
		model:SetAttribute(name, value)
	end
	for _, child in container:GetChildren() do
		child.Parent = model
	end
	model.Parent = container.Parent
	container:Destroy()
	return model
end

local changed = {}
local function mode(instance: Instance?, streamingMode: Enum.ModelStreamingMode)
	if instance and instance:IsA("Model") and instance.ModelStreamingMode ~= streamingMode then
		instance.ModelStreamingMode = streamingMode
		table.insert(changed, `{instance:GetFullName()} -> {streamingMode.Name}`)
	end
end

setStreaming()

local map = Workspace:FindFirstChild("Map")
if map then
	local ponds = map:FindFirstChild("Ponds")
	if ponds then
		for _, pond in ponds:GetChildren() do
			mode(pond, Enum.ModelStreamingMode.Persistent)
		end
	end
	for _, name in { "FishingZones", "TravelPoints" } do
		local container = map:FindFirstChild(name)
		if container then
			mode(asModel(container), Enum.ModelStreamingMode.Persistent)
		end
	end
	local vendors = map:FindFirstChild("Vendors")
	if vendors then
		for _, vendor in vendors:GetChildren() do
			mode(vendor, Enum.ModelStreamingMode.Atomic)
		end
	end
	local grotto = map:FindFirstChild("EmberGrotto")
	if grotto and grotto:IsA("Model") then
		mode(grotto, Enum.ModelStreamingMode.Atomic)
	end
	local decor = map:FindFirstChild("Decor")
	if decor then
		local npcs = decor:FindFirstChild("Npcs")
		for _, descendant in decor:GetDescendants() do
			if not descendant:IsA("Model") then
				continue
			end
			local animated = descendant:GetAttribute("AmbientBob") ~= nil
				or descendant:GetAttribute("AmbientSway") ~= nil
				or descendant:GetAttribute("AmbientOrbit") ~= nil
			if animated or descendant.Parent == npcs then
				mode(descendant, Enum.ModelStreamingMode.Atomic)
			else
				local folder = descendant.Parent
				local folderName = if folder then folder.Name else ""
				if folderName == "CliffTops" or folderName == "CliffFaces" or folderName == "Forest" then
					pcall(function()
						descendant.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
					end)
				end
			end
		end
	end
end

print(
	`[ApplyStreaming] StreamingEnabled = {Workspace.StreamingEnabled}, target radius {Workspace.StreamingTargetRadius}; {#changed} model mode(s) changed.`
)
for _, line in changed do
	print("  " .. line)
end
