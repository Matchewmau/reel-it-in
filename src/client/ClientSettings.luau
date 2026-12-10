--!strict
-- Client-side user preferences store with debounced server persistence.
-- Controllers subscribe via OnChanged to react live to audio, motion, and VFX toggles.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Net = require(Shared.Net)

export type Settings = {
	masterVolume: number,
	sfxVolume: number,
	ambienceVolume: number,
	sfxEnabled: boolean,
	ambienceEnabled: boolean,
	reducedMotion: boolean,
	floatingGold: boolean,
	waypointBeam: boolean,
	rareBanners: boolean,
	lowVfx: boolean,
	reelAssist: boolean, -- Phase 2.2: read by the server when it builds the reel
}

export type SettingKey =
	"masterVolume"
	| "sfxVolume"
	| "ambienceVolume"
	| "sfxEnabled"
	| "ambienceEnabled"
	| "reducedMotion"
	| "floatingGold"
	| "waypointBeam"
	| "rareBanners"
	| "lowVfx"
	| "reelAssist"

local DEBOUNCE_SECONDS = 0.45

local DEFAULTS: Settings = {
	masterVolume = 0.8,
	sfxVolume = 1.0,
	ambienceVolume = 1.0,
	sfxEnabled = true,
	ambienceEnabled = true,
	reducedMotion = false,
	floatingGold = true,
	waypointBeam = true,
	rareBanners = true,
	lowVfx = false,
	reelAssist = false,
}

local ClientSettings = {}

local current: Settings = table.clone(DEFAULTS)
local listeners: { (Settings) -> () } = {}
local saveGeneration = 0
local hasPendingSave = false

local function snapshotCopy(): Settings
	return table.clone(current)
end

local function notifyAll()
	local copy = snapshotCopy()
	for _, listener in listeners do
		task.spawn(listener, copy)
	end
end

local function sanitizeValue(key: SettingKey, value: any): (boolean, any)
	if key == "masterVolume" or key == "sfxVolume" or key == "ambienceVolume" then
		if type(value) ~= "number" or not (value >= -math.huge and value <= math.huge) then
			return false, nil
		end
		return true, math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
	end
	if type(value) ~= "boolean" then
		return false, nil
	end
	return true, value
end

function ClientSettings.Get(): Settings
	return snapshotCopy()
end

function ClientSettings.Set(key: SettingKey, value: any)
	if (DEFAULTS :: { [string]: any })[key] == nil then
		return
	end
	local valid, clean = sanitizeValue(key, value)
	if not valid then
		return
	end

	local currentMap = current :: { [string]: any }
	if currentMap[key] == clean then
		return
	end
	currentMap[key] = clean
	if key == "sfxVolume" then
		current.sfxEnabled = (clean :: number) > 0.001
	elseif key == "ambienceVolume" then
		current.ambienceEnabled = (clean :: number) > 0.001
	elseif key == "sfxEnabled" then
		if clean == false then
			current.sfxVolume = 0
		elseif current.sfxVolume <= 0.001 then
			current.sfxVolume = 1
		end
	elseif key == "ambienceEnabled" then
		if clean == false then
			current.ambienceVolume = 0
		elseif current.ambienceVolume <= 0.001 then
			current.ambienceVolume = 1
		end
	end
	notifyAll()

	saveGeneration += 1
	local myGen = saveGeneration
	hasPendingSave = true
	task.delay(DEBOUNCE_SECONDS, function()
		if saveGeneration ~= myGen then
			return
		end
		local payload = snapshotCopy()
		Net.Invoke("SaveSettings", payload)
		if saveGeneration == myGen then
			hasPendingSave = false
		end
	end)
end

function ClientSettings.ApplyServer(tbl: any)
	if hasPendingSave or type(tbl) ~= "table" then
		return
	end

	local changed = false
	local currentMap = current :: { [string]: any }
	local keys: { SettingKey } = {
		"masterVolume",
		"sfxVolume",
		"ambienceVolume",
		"sfxEnabled",
		"ambienceEnabled",
		"reducedMotion",
		"floatingGold",
		"waypointBeam",
		"rareBanners",
		"lowVfx",
		"reelAssist",
	}
	for _, key: SettingKey in keys do
		local raw = tbl[key]
		if raw ~= nil then
			local valid, clean = sanitizeValue(key, raw)
			if valid and currentMap[key] ~= clean then
				currentMap[key] = clean
				changed = true
			end
		end
	end

	if changed then
		notifyAll()
	end
end

function ClientSettings.OnChanged(fn: (Settings) -> ()): () -> ()
	table.insert(listeners, fn)
	task.spawn(fn, snapshotCopy())
	return function()
		for index = #listeners, 1, -1 do
			if listeners[index] == fn then
				table.remove(listeners, index)
				break
			end
		end
	end
end

return ClientSettings
