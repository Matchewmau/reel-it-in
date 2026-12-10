--!strict
-- Centralized audio configuration and sound registry for Reel It In.
-- Defines SoundGroups, verified Roblox audio asset IDs, pitch/volume ranges,
-- voice budget limits, and spatial rolloff distances.

export type SoundGroupName = "Master" | "SFX" | "UI" | "Ambience" | "Music"

export type SoundDef = {
	soundId: string,
	volume: number,
	pitchMin: number,
	pitchMax: number,
	group: SoundGroupName,
	looped: boolean?,
	rollOffMin: number?,
	rollOffMax: number?,
}

export type SoundGroupDef = {
	name: SoundGroupName,
	parent: SoundGroupName?,
	volume: number,
}

local Audio = {}

-- SoundGroup hierarchy configuration. Master is root; sub-buses parent to Master.
Audio.SoundGroups = {
	Master = { name = "Master", parent = nil, volume = 1.0 },
	SFX = { name = "SFX", parent = "Master", volume = 1.0 },
	UI = { name = "UI", parent = "Master", volume = 1.0 },
	Ambience = { name = "Ambience", parent = "Master", volume = 1.0 },
	Music = { name = "Music", parent = "Master", volume = 1.0 },
} :: { [SoundGroupName]: SoundGroupDef }

-- Voice budget & spatial rolloff constants.
Audio.VoiceBudget = {
	maxOneShots = 16, -- max simultaneous 2D/3D one-shot sounds to prevent mobile hitching
	fallbackDuration = 6.0, -- seconds before force-cleaning an unfinished one-shot sound
	defaultRollOffMin = 10,
	defaultRollOffMax = 100,
}

-- Weather ambience crossfade volume targets.
Audio.WeatherRainVolumes = {
	Clear = 0.0,
	Rain = 0.22,
	Storm = 0.38,
} :: { [string]: number }

Audio.WeatherCrossfadeTime = 2.0 -- seconds for crossfading weather ambience

-- Music (improvement plan 2.7) -------------------------------------------------------
-- Three moods, chosen from Workspace.Weather and Weather.IsNight(Lighting.ClockTime):
-- Clear by day -> Calm, Clear by night -> Night, Rain or Storm -> Storm (any hour).
-- Played through the Audio API (AudioPlayer -> AudioFader "MusicBus" ->
-- AudioDeviceOutput), not `Sound`: new audio per Roblox's current guidance. The bus
-- volume follows the "Music & Ambience" slider (ambienceVolume) times Master, like the
-- Music SoundGroup did. An empty `tracks` list silences that mood; all empty = off.
--
-- Licensing: every track below is published in the Creator Store by APMOfficial, the
-- account Roblox uses for its licensed APM Music library ("Courtesy of APM Music"),
-- which Roblox documents as free to use in any experience (create.roblox.com/docs/
-- audio/assets). Found with Studio MCP search_asset on 2026-12-11; not yet heard in a
-- playtest, so swap any that do not fit the mood (alternatives listed per mood).
export type MusicMood = "Calm" | "Night" | "Storm"

export type MusicTrack = {
	asset: string, -- rbxassetid
	title: string,
	source: string, -- where the licence comes from
}

export type MusicMoodDef = {
	volume: number, -- AudioPlayer volume when this mood is fully faded in
	tracks: { MusicTrack }, -- played in order; a single track loops
}

export type MusicConfig = {
	crossfadeTime: number,
	startDelay: number,
	moods: { [MusicMood]: MusicMoodDef },
	weatherMoods: { [string]: MusicMood },
}

local Music: MusicConfig = {
	crossfadeTime = 4.0, -- seconds; long enough that weather changes feel like a swell, not a cut
	startDelay = 2.0, -- seconds after join before the first track fades in (lets the HUD settle)
	moods = {
		Calm = {
			volume = 0.35,
			tracks = {
				-- "Calm and laid-back, peaceful guitar bed" (Juice Music, GUITAR HEART), 102 s.
				{ asset = "rbxassetid://1839919231", title = "Lonely Promises", source = "APMOfficial / APM Music" },
			},
			-- Alternative: 9045759510 "Chase the Sun Away" (dreamy reverb guitar, 158 s).
		},
		Night = {
			volume = 0.3,
			tracks = {
				-- "Minimal, warm cue ... calm, thoughtful reflection ... violin harmonics" (KPM), 180 s.
				{ asset = "rbxassetid://9042151938", title = "Peaceful Grace (b)", source = "APMOfficial / APM Music" },
			},
			-- Alternative: 104736247807569 "Night Falls Underscore Ambient + Melody".
		},
		Storm = {
			volume = 0.3,
			tracks = {
				-- "Indistinct wailing guitar textures echo aimlessly" (KPM, atmospheres), 212 s.
				{
					asset = "rbxassetid://9038563228",
					title = "Here Comes the Rain (c)",
					source = "APMOfficial / APM Music",
				},
			},
			-- Alternative: 9038328823 "She Was a Great Leader (B)" (tension drones, no hits).
		},
	},
	-- Weather id -> mood; anything not listed (Clear) uses Calm by day and Night by night.
	weatherMoods = {
		Rain = "Storm",
		Storm = "Storm",
	},
}
Audio.Music = Music

function Audio.GetMusicMood(mood: MusicMood): MusicMoodDef
	return Audio.Music.moods[mood]
end

-- Catch rarity to SFX event mapping.
Audio.CatchRarityMap = {
	Common = "CatchCommon",
	Uncommon = "CatchCommon",
	Rare = "CatchRare",
	Epic = "CatchEpic",
	Legendary = "CatchEpic",
	Mythic = "CatchMythic",
} :: { [string]: string }

-- Gacha reveal trigger to SFX event mapping.
Audio.GachaSoundMap = {
	buildup = "GachaBuildup",
	tease = "GachaTease",
	burst = "GachaBurst",
	reveal = "GachaReveal",
	flip = "GachaFlip",
	dismiss = "GachaDismiss",
} :: { [string]: string }

-- Sound event definitions with verified Roblox asset IDs.
Audio.Events = {
	CastWhoosh = {
		soundId = "rbxassetid://9126283592",
		volume = 0.55,
		pitchMin = 0.94,
		pitchMax = 1.08,
		group = "SFX",
	},
	BobberPlop = {
		soundId = "rbxassetid://9125703162",
		volume = 0.45,
		pitchMin = 1.28,
		pitchMax = 1.45,
		group = "SFX",
	},
	SplashSmall = {
		soundId = "rbxassetid://9125703162",
		volume = 0.55,
		pitchMin = 1.02,
		pitchMax = 1.16,
		group = "SFX",
	},
	SplashBig = {
		soundId = "rbxassetid://9125703162",
		volume = 0.80,
		pitchMin = 0.72,
		pitchMax = 0.88,
		group = "SFX",
	},
	BiteAlert = {
		soundId = "rbxassetid://85343009717356",
		volume = 0.70,
		pitchMin = 1.05,
		pitchMax = 1.15,
		group = "SFX",
	},
	ReelLoop = {
		soundId = "rbxassetid://91159774426415",
		volume = 0.35,
		pitchMin = 0.90,
		pitchMax = 1.00,
		group = "SFX",
		looped = true,
	},
	-- A lost fish (improvement plan 1.2). Re-uses the verified cast-whoosh asset,
	-- pitched well up so it reads as a sharp line "twang" rather than a swing; when a
	-- dedicated snap sample is sourced, only this soundId changes.
	LineSnap = {
		soundId = "rbxassetid://9126283592",
		volume = 0.6,
		pitchMin = 1.7,
		pitchMax = 1.9,
		group = "SFX",
	},
	CatchCommon = {
		soundId = "rbxassetid://90618709727045",
		volume = 0.60,
		pitchMin = 0.96,
		pitchMax = 1.04,
		group = "SFX",
	},
	CatchRare = {
		soundId = "rbxassetid://3416831713",
		volume = 0.65,
		pitchMin = 0.98,
		pitchMax = 1.06,
		group = "SFX",
	},
	CatchEpic = {
		soundId = "rbxassetid://85343009717356",
		volume = 0.75,
		pitchMin = 0.95,
		pitchMax = 1.02,
		group = "SFX",
	},
	CatchMythic = {
		soundId = "rbxassetid://6684542570",
		volume = 0.85,
		pitchMin = 0.98,
		pitchMax = 1.02,
		group = "SFX",
	},
	CoinGain = {
		soundId = "rbxassetid://1169806635",
		volume = 0.45,
		pitchMin = 0.94,
		pitchMax = 1.12,
		group = "SFX",
	},
	UiClick = {
		soundId = "rbxassetid://17779566040",
		volume = 0.40,
		pitchMin = 0.95,
		pitchMax = 1.06,
		group = "UI",
	},
	UiHover = {
		soundId = "rbxassetid://100836780668038",
		volume = 0.18,
		pitchMin = 1.15,
		pitchMax = 1.25,
		group = "UI",
	},
	Blessing = {
		soundId = "rbxassetid://85343009717356",
		volume = 0.65,
		pitchMin = 1.15,
		pitchMax = 1.25,
		group = "SFX",
	},
	QuestComplete = {
		soundId = "rbxassetid://6684542570",
		volume = 0.70,
		pitchMin = 1.05,
		pitchMax = 1.12,
		group = "SFX",
	},
	Thunder = {
		soundId = "rbxassetid://9126068434",
		volume = 0.75,
		pitchMin = 0.82,
		pitchMax = 1.02,
		group = "Ambience",
	},
	GachaBuildup = {
		soundId = "rbxassetid://9125959352",
		volume = 0.60,
		pitchMin = 0.95,
		pitchMax = 1.05,
		group = "SFX",
	},
	GachaTease = {
		soundId = "rbxassetid://85343009717356",
		volume = 0.65,
		pitchMin = 1.00,
		pitchMax = 1.08,
		group = "SFX",
	},
	GachaBurst = {
		soundId = "rbxassetid://6684542570",
		volume = 0.80,
		pitchMin = 0.95,
		pitchMax = 1.02,
		group = "SFX",
	},
	GachaReveal = {
		soundId = "rbxassetid://90618709727045",
		volume = 0.75,
		pitchMin = 0.98,
		pitchMax = 1.05,
		group = "SFX",
	},
	GachaFlip = {
		soundId = "rbxassetid://9126047581",
		volume = 0.45,
		pitchMin = 1.00,
		pitchMax = 1.14,
		group = "SFX",
	},
	GachaDismiss = {
		soundId = "rbxassetid://17779566040",
		volume = 0.40,
		pitchMin = 0.90,
		pitchMax = 1.00,
		group = "UI",
	},
	AmbienceWaterfall = {
		soundId = "rbxassetid://9120549625",
		volume = 0.32,
		pitchMin = 1.00,
		pitchMax = 1.00,
		group = "Ambience",
		looped = true,
		rollOffMin = 18,
		rollOffMax = 140,
	},
	AmbienceAbyss = {
		soundId = "rbxassetid://9116389698",
		volume = 0.28,
		pitchMin = 0.92,
		pitchMax = 0.92,
		group = "Ambience",
		looped = true,
		rollOffMin = 16,
		rollOffMax = 130,
	},
	AmbiencePond = {
		soundId = "rbxassetid://9120557693",
		volume = 0.14,
		pitchMin = 1.00,
		pitchMax = 1.00,
		group = "Ambience",
		looped = true,
		rollOffMin = 8,
		rollOffMax = 55,
	},
	AmbienceRain = {
		soundId = "rbxassetid://1516791621",
		volume = 0.25,
		pitchMin = 1.00,
		pitchMax = 1.00,
		group = "Ambience",
		looped = true,
	},
} :: { [string]: SoundDef }

function Audio.Get(eventName: string): SoundDef?
	return Audio.Events[eventName]
end

function Audio.GetGroup(name: SoundGroupName): SoundGroupDef
	return Audio.SoundGroups[name]
end

return Audio
