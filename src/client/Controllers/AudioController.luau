--!strict
-- Centralized audio controller for Reel It In.
-- Manages SoundGroup mixing buses, 2D and spatial 3D one-shot playback with pitch
-- randomization, voice budget caps, persistent dynamic loops, and world ambience.
--
-- Music (plan 2.7) is the one part built on the Audio API (AudioPlayer -> Wire ->
-- AudioFader "MusicBus" -> AudioDeviceOutput), which Roblox now recommends for new
-- audio; the working `Sound` code above it is kept as is. One AudioPlayer per mood
-- (Calm / Night / Storm, Config/Audio.luau `Music`) crossfades on Workspace `Weather`
-- and on day/night (Weather.IsNight(Lighting.ClockTime), as AmbientController does).

local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Audio = require(Shared.Config.Audio)
local Weather = require(Shared.Config.Weather)

type SoundDef = Audio.SoundDef
type SoundGroupName = Audio.SoundGroupName
type MusicMood = Audio.MusicMood

type MusicChannel = {
	mood: MusicMood,
	player: AudioPlayer,
	def: Audio.MusicMoodDef,
	index: number, -- current track in the mood's playlist
	tween: Tween?,
}

type OneShotRecord = {
	sound: Sound,
	cleanup: () -> (),
}

type LoopRecord = {
	sound: Sound,
}

local AudioController = {}

local rng = Random.new()
local soundGroups: { [string]: SoundGroup } = {}
local activeOneShots: { OneShotRecord } = {}
local activeLoops: { [string]: LoopRecord } = {}
local spatialAmbienceInstances: { Instance } = {}

local isMuted = false
local rainSound: Sound? = nil
local weatherConnection: RBXScriptConnection? = nil
local mapAddedConnection: RBXScriptConnection? = nil
local mapRemovedConnection: RBXScriptConnection? = nil
local initialized = false

local musicBus: AudioFader? = nil
local musicChannels: { [MusicMood]: MusicChannel } = {}
local currentMood: MusicMood? = nil
local musicStarted = false
local masterLevel = 1.0 -- Master slider (0 when muted), mirrored onto the music bus
local musicLevel = 1.0 -- "Music & Ambience" slider

-- Hierarchy & Group Helpers -------------------------------------------------------------

local function ensureSoundGroups()
	if initialized then
		return
	end
	initialized = true

	-- Master SoundGroup
	local masterDef = Audio.GetGroup("Master")
	local masterGroup = SoundService:FindFirstChild(masterDef.name)
	if not masterGroup or not masterGroup:IsA("SoundGroup") then
		masterGroup = Instance.new("SoundGroup")
		masterGroup.Name = masterDef.name
		masterGroup.Volume = masterDef.volume
		masterGroup.Parent = SoundService
	end
	soundGroups[masterDef.name] = masterGroup :: SoundGroup

	-- Sub-buses
	for groupName, groupDef in Audio.SoundGroups do
		if groupName == "Master" then
			continue
		end
		local existing = masterGroup:FindFirstChild(groupName)
		if not existing or not existing:IsA("SoundGroup") then
			existing = Instance.new("SoundGroup")
			existing.Name = groupName
			existing.Volume = groupDef.volume
			existing.Parent = masterGroup
		end
		soundGroups[groupName] = existing :: SoundGroup
	end
end

local function getSoundGroup(name: SoundGroupName): SoundGroup
	ensureSoundGroups()
	return soundGroups[name] or soundGroups.SFX or soundGroups.Master
end

local function getTerrain(): Instance
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	return terrain or Workspace
end

-- Ambience Landmark Setup ---------------------------------------------------------------

local function clearSpatialAmbience()
	for _, inst in spatialAmbienceInstances do
		pcall(function()
			if inst:IsA("Sound") then
				inst:Stop()
			end
			inst:Destroy()
		end)
	end
	table.clear(spatialAmbienceInstances)
end

-- Streaming: ambience sounds live on client-owned Attachments in Terrain (never streamed
-- out), placed at the landmark's position. A landmark that has not streamed in yet falls
-- back to its FishingZone (Persistent), and the sound moves to the landmark once it arrives.
local landmarkWatch: RBXScriptConnection? = nil
local rescanQueued = false

local function anchoredLoop(def: Audio.SoundDef, name: string, position: Vector3)
	local anchor = Instance.new("Attachment")
	anchor.Name = name
	anchor.WorldPosition = position
	anchor.Parent = getTerrain()

	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.soundId
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitchMin
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = def.rollOffMin or Audio.VoiceBudget.defaultRollOffMin
	sound.RollOffMaxDistance = def.rollOffMax or Audio.VoiceBudget.defaultRollOffMax
	sound.SoundGroup = getSoundGroup(def.group)
	sound.Parent = anchor
	pcall(function()
		sound:Play()
	end)
	table.insert(spatialAmbienceInstances, anchor)
end

local function zoneOfBiome(map: Instance, biome: string): BasePart?
	local fishingZones = map:FindFirstChild("FishingZones")
	if fishingZones then
		for _, zone in fishingZones:GetDescendants() do
			if zone:IsA("BasePart") and zone:GetAttribute("Biome") == biome then
				return zone
			end
		end
	end
	return nil
end

local function fallsLandmark(map: Instance): BasePart?
	local cliffs = map:FindFirstChild("Cliffs")
	local theFalls = (if cliffs then cliffs:FindFirstChild("TheFalls") else nil) or map:FindFirstChild("TheFalls")
	if theFalls then
		local foam = theFalls:FindFirstChild("Foam")
		local cascade = theFalls:FindFirstChild("Cascade")
		if foam and foam:IsA("BasePart") then
			return foam
		elseif cascade and cascade:IsA("BasePart") then
			return cascade
		elseif theFalls:IsA("BasePart") then
			return theFalls
		end
	end
	return nil
end

local function abyssLandmark(map: Instance): BasePart?
	local abyss = map:FindFirstChild("Abyss")
	if abyss then
		local foam = abyss:FindFirstChild("Foam")
		local waterfall = abyss:FindFirstChild("Waterfall")
		if foam and foam:IsA("BasePart") then
			return foam
		elseif waterfall and waterfall:IsA("BasePart") then
			return waterfall
		elseif abyss:IsA("BasePart") then
			return abyss
		end
	end
	return nil
end

local function setupSpatialAmbience(map: Instance)
	clearSpatialAmbience()
	if landmarkWatch then
		landmarkWatch:Disconnect()
		landmarkWatch = nil
	end
	local missingLandmark = false

	-- 1. Freshwater Waterfall Ambience
	local fallsDef = Audio.Get("AmbienceWaterfall")
	if fallsDef then
		local fallsPart = fallsLandmark(map)
		if not fallsPart then
			missingLandmark = true
			fallsPart = zoneOfBiome(map, "Freshwater")
		end
		if fallsPart then
			anchoredLoop(fallsDef, "Spatial_Waterfall", fallsPart.Position)
		end
	end

	-- 2. Saltwater Abyss Ambience
	local abyssDef = Audio.Get("AmbienceAbyss")
	if abyssDef then
		local abyssPart = abyssLandmark(map)
		if not abyssPart then
			missingLandmark = true
			abyssPart = zoneOfBiome(map, "Saltwater")
		end
		if abyssPart then
			anchoredLoop(abyssDef, "Spatial_Abyss", abyssPart.Position)
		end
	end

	-- 3. Pond Water Ambience (pond models are Persistent, but anchors keep this
	-- correct in a place where they are not)
	local pondDef = Audio.Get("AmbiencePond")
	if pondDef then
		local pondsFolder = map:FindFirstChild("Ponds")
		if pondsFolder then
			for _, pond in pondsFolder:GetChildren() do
				local water = pond:FindFirstChild("Water")
				if water and water:IsA("BasePart") then
					anchoredLoop(pondDef, "Spatial_Pond", water.Position)
				end
			end
		end
	end

	-- A landmark still streamed out: rebuild once a matching part arrives.
	if missingLandmark then
		landmarkWatch = map.DescendantAdded:Connect(function(instance: Instance)
			if rescanQueued or not instance:IsA("BasePart") then
				return
			end
			local name = instance.Name
			if name == "Foam" or name == "Cascade" or name == "Waterfall" or name == "TheFalls" or name == "Abyss" then
				rescanQueued = true
				task.defer(function()
					rescanQueued = false
					if map.Parent == Workspace then
						setupSpatialAmbience(map)
					end
				end)
			end
		end)
	end
end

-- Music ---------------------------------------------------------------------------------

-- The Audio API does not route through SoundGroups, so the bus mirrors Master x Music.
local function refreshMusicGain()
	local bus = musicBus
	if bus then
		bus.Volume = masterLevel * Audio.GetGroup("Music").volume * musicLevel
	end
end

local function musicMoodNow(): MusicMood
	local weather = Workspace:GetAttribute("Weather")
	if type(weather) == "string" then
		local mapped: MusicMood? = Audio.Music.weatherMoods[weather]
		if mapped then
			return mapped
		end
	end
	local timeOfDay: MusicMood = if Weather.IsNight(Lighting.ClockTime) then "Night" else "Calm"
	return timeOfDay
end

local function fadeChannel(channel: MusicChannel, target: number, onDone: (() -> ())?)
	local previous = channel.tween
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(
		channel.player,
		TweenInfo.new(Audio.Music.crossfadeTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Volume = target }
	)
	channel.tween = tween
	if onDone then
		tween.Completed:Once(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed then
				onDone()
			end
		end)
	end
	tween:Play()
end

local function setMusicMood(mood: MusicMood)
	if mood == currentMood then
		return
	end
	currentMood = mood
	-- A mood with no tracks has no channel: everything fades out to silence.
	for channelMood, channel in musicChannels do
		if channelMood == mood then
			if not channel.player.IsPlaying then
				pcall(function()
					channel.player:Play()
				end)
			end
			fadeChannel(channel, channel.def.volume)
		else
			fadeChannel(channel, 0, function()
				if currentMood ~= channelMood then
					channel.player:Stop()
				end
			end)
		end
	end
end

local function buildMusic()
	local hasTracks = false
	for _, def in Audio.Music.moods do
		if #def.tracks > 0 then
			hasTracks = true
		end
	end
	if not hasTracks then
		return -- no licensed tracks configured: music stays off
	end

	local folder = Instance.new("Folder")
	folder.Name = "Music"
	folder.Parent = SoundService

	local output = Instance.new("AudioDeviceOutput")
	output.Name = "MusicOutput"
	output.Parent = folder

	local bus = Instance.new("AudioFader")
	bus.Name = "MusicBus"
	bus.Parent = folder
	musicBus = bus
	refreshMusicGain()

	local busWire = Instance.new("Wire")
	busWire.SourceInstance = bus
	busWire.TargetInstance = output
	busWire.Parent = bus

	for mood: MusicMood, def in Audio.Music.moods do
		if #def.tracks == 0 then
			continue
		end
		local player = Instance.new("AudioPlayer")
		player.Name = "Music_" .. mood
		player.Asset = def.tracks[1].asset
		player.Looping = #def.tracks == 1
		player.Volume = 0
		player.Parent = folder

		local wire = Instance.new("Wire")
		wire.SourceInstance = player
		wire.TargetInstance = bus
		wire.Parent = player

		local channel: MusicChannel = { mood = mood, player = player, def = def, index = 1, tween = nil }
		musicChannels[mood] = channel

		if #def.tracks > 1 then
			-- Playlist: on each track's end, move to the next and keep going if still current.
			player.Ended:Connect(function()
				channel.index = channel.index % #def.tracks + 1
				player.Asset = def.tracks[channel.index].asset
				if currentMood == mood then
					pcall(function()
						player:Play()
					end)
				end
			end)
		end
	end
end

local function startMusic()
	buildMusic()
	if next(musicChannels) == nil then
		return
	end
	local function refresh()
		if musicStarted then
			setMusicMood(musicMoodNow())
		end
	end
	Workspace:GetAttributeChangedSignal("Weather"):Connect(refresh)
	-- ClockTime steps once a second from WeatherService; the mood check is cheap.
	Lighting:GetPropertyChangedSignal("ClockTime"):Connect(refresh)
	task.delay(Audio.Music.startDelay, function()
		musicStarted = true
		refresh()
	end)
end

-- Lifecycle -----------------------------------------------------------------------------

function AudioController.Init()
	ensureSoundGroups()
end

function AudioController.Start()
	ensureSoundGroups()

	-- Weather Ambience Rain Loop (2D, crossfaded on weather change)
	local rainDef = Audio.Get("AmbienceRain")
	if rainDef then
		local rain = Instance.new("Sound")
		rain.Name = "AmbienceRain"
		rain.SoundId = rainDef.soundId
		rain.Looped = true
		rain.SoundGroup = getSoundGroup(rainDef.group)
		rain.Parent = SoundService

		local initialWeather = Workspace:GetAttribute("Weather")
		local weatherKey = if typeof(initialWeather) == "string" then initialWeather else "Clear"
		rain.Volume = Audio.WeatherRainVolumes[weatherKey] or 0.0

		pcall(function()
			rain:Play()
		end)
		rainSound = rain

		if weatherConnection then
			weatherConnection:Disconnect()
		end
		weatherConnection = Workspace:GetAttributeChangedSignal("Weather"):Connect(function()
			local current = Workspace:GetAttribute("Weather")
			local currentKey = if typeof(current) == "string" then current else "Clear"
			local targetVolume = Audio.WeatherRainVolumes[currentKey] or 0.0
			if rainSound then
				local tween = TweenService:Create(
					rainSound,
					TweenInfo.new(Audio.WeatherCrossfadeTime, Enum.EasingStyle.Linear),
					{ Volume = targetVolume }
				)
				tween:Play()
			end
		end)
	end

	-- Spatial Ambience from Map Landmarks
	local existingMap = Workspace:FindFirstChild("Map")
	if existingMap then
		setupSpatialAmbience(existingMap)
	end

	if mapAddedConnection then
		mapAddedConnection:Disconnect()
	end
	mapAddedConnection = Workspace.ChildAdded:Connect(function(child)
		if child.Name == "Map" then
			setupSpatialAmbience(child)
		end
	end)

	if mapRemovedConnection then
		mapRemovedConnection:Disconnect()
	end
	mapRemovedConnection = Workspace.ChildRemoved:Connect(function(child)
		if child.Name == "Map" then
			clearSpatialAmbience()
			if landmarkWatch then
				landmarkWatch:Disconnect()
				landmarkWatch = nil
			end
		end
	end)

	startMusic()
end

-- Voice Budget & One-Shot Playback ------------------------------------------------------

local function enforceVoiceCap()
	while #activeOneShots >= Audio.VoiceBudget.maxOneShots do
		local oldest = table.remove(activeOneShots, 1)
		if oldest then
			oldest.cleanup()
		end
	end
end

function AudioController.Play(eventName: string, pitchScale: number?, volumeScale: number?)
	local def = Audio.Get(eventName)
	if not def then
		return
	end

	ensureSoundGroups()
	enforceVoiceCap()

	local pitch = rng:NextNumber(def.pitchMin, def.pitchMax) * (pitchScale or 1.0)
	local volume = def.volume * (volumeScale or 1.0)

	local sound = Instance.new("Sound")
	sound.Name = eventName
	sound.SoundId = def.soundId
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.Looped = false
	sound.SoundGroup = getSoundGroup(def.group)
	sound.Parent = SoundService

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		for i = #activeOneShots, 1, -1 do
			if activeOneShots[i].sound == sound then
				table.remove(activeOneShots, i)
				break
			end
		end
		pcall(function()
			sound:Stop()
		end)
		sound:Destroy()
	end

	sound.Ended:Once(cleanup)
	local timeout = if sound.TimeLength > 0
		then math.max(Audio.VoiceBudget.fallbackDuration, sound.TimeLength + 1.0)
		else Audio.VoiceBudget.fallbackDuration
	task.delay(timeout, cleanup)

	local ok = pcall(function()
		sound:Play()
	end)
	if not ok then
		cleanup()
		return
	end

	table.insert(activeOneShots, { sound = sound, cleanup = cleanup })
end

function AudioController.PlayAt(eventName: string, position: Vector3, pitchScale: number?, volumeScale: number?)
	local def = Audio.Get(eventName)
	if not def then
		return
	end

	ensureSoundGroups()
	enforceVoiceCap()

	local pitch = rng:NextNumber(def.pitchMin, def.pitchMax) * (pitchScale or 1.0)
	local volume = def.volume * (volumeScale or 1.0)

	local attachment = Instance.new("Attachment")
	attachment.Name = "AudioEmitter_" .. eventName
	attachment.WorldPosition = position
	attachment.Parent = getTerrain()

	local sound = Instance.new("Sound")
	sound.Name = eventName
	sound.SoundId = def.soundId
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.Looped = false
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = def.rollOffMin or Audio.VoiceBudget.defaultRollOffMin
	sound.RollOffMaxDistance = def.rollOffMax or Audio.VoiceBudget.defaultRollOffMax
	sound.SoundGroup = getSoundGroup(def.group)
	sound.Parent = attachment

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		for i = #activeOneShots, 1, -1 do
			if activeOneShots[i].sound == sound then
				table.remove(activeOneShots, i)
				break
			end
		end
		pcall(function()
			sound:Stop()
		end)
		attachment:Destroy()
	end

	sound.Ended:Once(cleanup)
	local timeout = if sound.TimeLength > 0
		then math.max(Audio.VoiceBudget.fallbackDuration, sound.TimeLength + 1.0)
		else Audio.VoiceBudget.fallbackDuration
	task.delay(timeout, cleanup)

	local ok = pcall(function()
		sound:Play()
	end)
	if not ok then
		cleanup()
		return
	end

	table.insert(activeOneShots, { sound = sound, cleanup = cleanup })
end

-- Persistent Looping Sounds -------------------------------------------------------------

function AudioController.StartLoop(key: string, eventName: string, pitch: number?, volume: number?)
	AudioController.StopLoop(key)

	local def = Audio.Get(eventName)
	if not def then
		return
	end

	ensureSoundGroups()

	local sound = Instance.new("Sound")
	sound.Name = "Loop_" .. key
	sound.SoundId = def.soundId
	sound.Looped = true
	sound.PlaybackSpeed = pitch or def.pitchMin
	sound.Volume = volume or def.volume
	sound.SoundGroup = getSoundGroup(def.group)
	sound.Parent = SoundService

	pcall(function()
		sound:Play()
	end)

	activeLoops[key] = {
		sound = sound,
	}
end

function AudioController.SetLoopPitch(key: string, pitch: number)
	local loop = activeLoops[key]
	if loop and loop.sound then
		loop.sound.PlaybackSpeed = pitch
	end
end

function AudioController.StopLoop(key: string)
	local loop = activeLoops[key]
	if loop then
		activeLoops[key] = nil
		pcall(function()
			loop.sound:Stop()
		end)
		loop.sound:Destroy()
	end
end

-- Volume & Mute Controls ----------------------------------------------------------------

function AudioController.SetMuted(muted: boolean)
	ensureSoundGroups()
	isMuted = muted
	local master = soundGroups.Master
	if master then
		master.Volume = if muted then 0 else (Audio.GetGroup("Master").volume or 1.0)
	end
	masterLevel = if muted then 0 else Audio.GetGroup("Master").volume
	refreshMusicGain()
end

function AudioController.IsMuted(): boolean
	return isMuted
end

function AudioController.ApplySettings(settings: {
	masterVolume: number?,
	sfxVolume: number?,
	ambienceVolume: number?,
	sfxEnabled: boolean?,
	ambienceEnabled: boolean?,
})
	ensureSoundGroups()
	local masterVol = if type(settings.masterVolume) == "number"
		then math.clamp(settings.masterVolume, 0, 1)
		else (if isMuted then 0 else 1)
	isMuted = masterVol <= 0.001
	local master = soundGroups.Master
	if master then
		master.Volume = masterVol
	end

	local sfxVol = if type(settings.sfxVolume) == "number"
		then math.clamp(settings.sfxVolume, 0, 1)
		elseif settings.sfxEnabled == false then 0
		else 1
	local sfx = soundGroups.SFX
	if sfx then
		sfx.Volume = Audio.GetGroup("SFX").volume * sfxVol
	end
	local ui = soundGroups.UI
	if ui then
		ui.Volume = Audio.GetGroup("UI").volume * sfxVol
	end

	local ambVol = if type(settings.ambienceVolume) == "number"
		then math.clamp(settings.ambienceVolume, 0, 1)
		elseif settings.ambienceEnabled == false then 0
		else 1
	local amb = soundGroups.Ambience
	if amb then
		amb.Volume = Audio.GetGroup("Ambience").volume * ambVol
	end
	local music = soundGroups.Music
	if music then
		music.Volume = Audio.GetGroup("Music").volume * ambVol
	end
	-- The Audio API music bus follows the same two sliders.
	masterLevel = masterVol
	musicLevel = ambVol
	refreshMusicGain()
end

-- Convenience Helpers -------------------------------------------------------------------

function AudioController.PlayCatchRarity(rarity: string, position: Vector3?)
	local eventName = Audio.CatchRarityMap[rarity] or "CatchCommon"
	if position then
		AudioController.PlayAt(eventName, position)
	else
		AudioController.Play(eventName)
	end
end

return AudioController
