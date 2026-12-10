--!strict
-- Live-ops configuration bridge backed by Roblox ConfigService.
--
-- Wraps all ConfigService calls in pcall with safe 1.0 defaults so Studio,
-- offline tests, and unconfigured places run cleanly without errors.

local MIN_MULTIPLIER = 0.25
local MAX_MULTIPLIER = 10.0

local LiveConfigService = {}

local luckMultiplier = 1.0
local goldMultiplier = 1.0
local mutationMultiplier = 1.0

local function readMultiplier(snapshot: any, key: string, default: number): number
	local ok, value = pcall(function(): any
		return snapshot:GetValue(key)
	end)
	if ok and type(value) == "number" and value == value then
		return math.clamp(value, MIN_MULTIPLIER, MAX_MULTIPLIER)
	end
	return default
end

local function applySnapshot(snapshot: any)
	luckMultiplier = readMultiplier(snapshot, "LuckMultiplier", 1.0)
	goldMultiplier = readMultiplier(snapshot, "GoldMultiplier", 1.0)
	mutationMultiplier = readMultiplier(snapshot, "MutationMultiplier", 1.0)
end

function LiveConfigService.GetLuckMultiplier(): number
	return luckMultiplier
end

function LiveConfigService.GetGoldMultiplier(): number
	return goldMultiplier
end

function LiveConfigService.GetMutationMultiplier(): number
	return mutationMultiplier
end

function LiveConfigService.Init() end

function LiveConfigService.Start()
	task.spawn(function()
		local okService, configService = pcall(function(): any
			return (game :: any):GetService("ConfigService")
		end)
		if not okService or not configService then
			return
		end

		local okSnapshot, snapshot = pcall(function(): any
			return configService:GetConfigAsync()
		end)
		if not okSnapshot or not snapshot then
			return
		end

		applySnapshot(snapshot)

		pcall(function()
			snapshot.UpdateAvailable:Connect(function()
				local refreshed = pcall(function()
					snapshot:Refresh()
				end)
				if refreshed then
					applySnapshot(snapshot)
				end
			end)
		end)
	end)
end

return LiveConfigService
