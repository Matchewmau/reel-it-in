--!strict
-- Client-side user preferences store with debounced server persistence.
-- Controllers subscribe via OnChanged to react live to audio, motion, and VFX toggles.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Net = require(Shared.Net)
local Audio = require(Shared.Config.Audio)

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

local DEBOUNCE_SECONDS = 0.45

local DEFAULTS: Settings = {
	masterVolume = Audio.DefaultVolumes.master,
	sfxVolume = Audio.DefaultVolumes.sfx,
	ambienceVolume = Audio.DefaultVolumes.musicAmbience,
	sfxEnabled = true,
	ambienceEnabled = true,
	reducedMotion = false,
	floatingGold = true,
	waypointBeam = true,
	rareBanners = true,
	lowVfx = false,
}

local ClientSettings = {}

local current: Settings = table.clone(DEFAULTS)
local listeners: { (Settings) -> () } = {}
local saveGeneration = 0
local hasPendingSave = false
-- Keys the player changed since the last save. Only these are sent, so a value the
-- player never touched (for example a default that changed in an update) can never
-- overwrite what is already saved for them, even if they change a setting before
-- their saved settings have arrived from the server.
local dirty: { [string]: boolean } = {}
-- The platform Reduced Motion preference has been copied into `reducedMotion` (see SeedFromPlatform).
local motionSeeded = false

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
	dirty[key] = true
	if key == "sfxVolume" then
		current.sfxEnabled = (clean :: number) > 0.001
		dirty.sfxEnabled = true
	elseif key == "ambienceVolume" then
		current.ambienceEnabled = (clean :: number) > 0.001
		dirty.ambienceEnabled = true
	elseif key == "sfxEnabled" then
		if clean == false then
			current.sfxVolume = 0
		elseif current.sfxVolume <= 0.001 then
			current.sfxVolume = Audio.DefaultVolumes.sfx
		end
		dirty.sfxVolume = true
	elseif key == "ambienceEnabled" then
		if clean == false then
			current.ambienceVolume = 0
		elseif current.ambienceVolume <= 0.001 then
			current.ambienceVolume = Audio.DefaultVolumes.musicAmbience
		end
		dirty.ambienceVolume = true
	end
	notifyAll()

	saveGeneration += 1
	local myGen = saveGeneration
	hasPendingSave = true
	task.delay(DEBOUNCE_SECONDS, function()
		if saveGeneration ~= myGen then
			return
		end
		local payload: { [string]: any } = {}
		local currentValues = current :: { [string]: any }
		for changedKey in dirty do
			payload[changedKey] = currentValues[changedKey]
		end
		dirty = {}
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

-- "Reduce motion and flashes" (the one setting behind every shake, pop, punch and full-screen
-- flash, the Storm lightning included): the player's own toggle, or Roblox's platform-wide
-- Reduced Motion preference, which always wins while it is on.
function ClientSettings.ReducesMotion(settings: Settings?): boolean
	if GuiService.ReducedMotionEnabled then
		return true
	end
	local source = settings or current
	return source.reducedMotion == true
end

-- First run: copy the platform Reduced Motion preference into the saved setting, so the
-- choice follows the player to devices where the preference is off. `isNewPlayer` (no catch
-- yet) stands in for "first run": the server fills every setting with its default, so an
-- untouched toggle and one switched off look the same (a persisted "seeded" flag would need a
-- DataService settings key). Once per session, never over a pending change.
function ClientSettings.SeedFromPlatform(isNewPlayer: boolean)
	if motionSeeded or hasPendingSave then
		return
	end
	motionSeeded = true
	if isNewPlayer and GuiService.ReducedMotionEnabled and not current.reducedMotion then
		ClientSettings.Set("reducedMotion", true)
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

-- A change to the platform preference mid-session re-runs every listener, so controllers that
-- read ReducesMotion update live.
GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(notifyAll)

return ClientSettings
