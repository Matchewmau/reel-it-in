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
