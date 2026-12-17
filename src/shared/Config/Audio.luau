--!strict
-- Centralized audio configuration and sound registry for Reel It In.
-- Sources and direction: reports/Audio direction and sourcing.md.
-- Defines SoundGroups, verified Roblox audio asset IDs, pitch/volume ranges,
-- voice budget limits, and spatial rolloff distances.

export type SoundGroupName = "Master" | "SFX" | "UI" | "Ambience" | "Music"

export type SoundDef = {
	soundId: string,
	-- Extra takes of the same sound; each play picks one of soundId + variants at random,
	-- so a sound heard hundreds of times a session does not repeat sample-for-sample.
	variants: { string }?,
	-- Another event played at the same moment (one level only: a layer's own layer is
	-- ignored). Used to stack a short accent on a foley sound.
	layer: string?,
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

-- Settings slider defaults for a new profile (0-1). Read by ClientSettings (before the
-- profile arrives) and DataService (new profiles), and used when a muted slider is
-- switched back on. Sound effects and "Music & Ambience" start at half (owner decision,
-- 2026-12-15; both were 1.0) so a first session opens gentle; players turn them up in Settings.
-- Saved profiles keep the player's own values.
Audio.DefaultVolumes = {
	master = 0.5, -- was 0.8 (owner, 2026-12-15)
	sfx = 0.5, -- was 1.0
	musicAmbience = 0.5, -- was 1.0
}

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

-- Time-of-day beds (reports/Audio direction and sourcing.md section 5): one global 2D loop
-- by day (birds) and one by night (insects), crossfaded on Weather.IsNight. They sit under
-- everything and should be noticed only when they stop; rain and storms thin them out.
export type TimeOfDayBedsConfig = {
	day: string, -- Audio.Events name
	night: string,
	crossfadeTime: number,
	weatherScale: { [string]: number }, -- weather id -> volume multiplier; unlisted = 1
}

Audio.TimeOfDayBeds = {
	day = "AmbienceDayBirds",
	night = "AmbienceNightInsects",
	crossfadeTime = 7.0, -- seconds; slower than the music swell so dusk feels gradual
	weatherScale = {
		Rain = 0.35, -- birds go quiet under rain, but the world is not empty
		Storm = 0.15,
	},
} :: TimeOfDayBedsConfig

-- Zone beds: a 3D loop at the centre of a FishingZone (Persistent, so always streamed in).
-- Zone name -> Audio.Events name.
Audio.ZoneBeds = {
	FreshwaterRiver = "AmbienceRiver",
	FreshwaterLagoon = "AmbienceLagoon",
	ThermalGrotto = "AmbienceGrotto",
} :: { [string]: string }

-- Music (improvement plan 2.7) -------------------------------------------------------
-- Four moods, chosen from Workspace.Weather and Weather.IsNight(Lighting.ClockTime):
-- Clear by day -> Calm, Clear by night -> Night, Rain -> Rain, Storm -> Storm (any hour).
-- Each mood is a shuffled playlist with a short music-free gap between tracks (ambience
-- only), and the bus ducks while the reel is out. Direction and sources:
-- reports/Audio direction and sourcing.md (2026-12-15): a warm, acoustic bed under the
-- water and the reel, never the loudest thing on screen. The first pass looped one
-- 102 s track per mood (~18 plays in a 30 min session); research puts the floor at about
-- 5 min before a piece repeats and 10-15 min of material per mood.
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
-- 2026-12-15 additions (same search, descriptions only, not yet auditioned): more APM
-- tracks per mood, and one DistrokidOfficial track for Rain (licensed for use on Roblox
-- through Roblox's DistroKid partnership; Roblox only, never in off-platform videos).
export type MusicMood = "Calm" | "Night" | "Rain" | "Storm"

export type MusicTrack = {
	asset: string, -- rbxassetid
	title: string,
	source: string, -- where the licence comes from
}

export type MusicMoodDef = {
	volume: number, -- AudioPlayer volume when this mood is fully faded in
	tracks: { MusicTrack }, -- shuffled, never the same track twice in a row
}

export type MusicDuckConfig = {
	level: number, -- bus gain multiplier while ducked
	downTime: number, -- seconds to duck
	upTime: number, -- seconds to come back
	loops: { string }, -- AudioController.StartLoop keys that duck the music while running
}

export type MusicConfig = {
	crossfadeTime: number,
	startDelay: number,
	gapMin: number,
	gapMax: number,
	duck: MusicDuckConfig,
	moods: { [MusicMood]: MusicMoodDef },
	weatherMoods: { [string]: MusicMood },
}

local Music: MusicConfig = {
	crossfadeTime = 4.0, -- seconds; long enough that weather changes feel like a swell, not a cut
	startDelay = 2.0, -- seconds after join before the first track fades in (lets the HUD settle)
	-- Music-free breather between tracks, in seconds (ambience carries the scene). Silence
	-- between cues makes the next one feel fresh and keeps the bed from wearing on players
	-- who leave the game running (report section 1).
	gapMin = 20,
	gapMax = 45,
	-- While the reel minigame runs the music steps back (~-5 dB) so the reel, the fish and
	-- the Perfect stamp read clearly, then swells back after the catch.
	duck = {
		level = 0.55,
		downTime = 0.4,
		upTime = 1.5,
		loops = { "reel" },
	},
	moods = {
		Calm = {
			volume = 0.35,
			tracks = {
				-- "Calm and laid-back, peaceful guitar bed" (Juice Music, GUITAR HEART), 102 s.
				{ asset = "rbxassetid://1839919231", title = "Lonely Promises", source = "APMOfficial / APM Music" },
				-- "Relaxed stroll", easy listening (KPM 1000 LP, THE GOOD LIFE), 163 s.
				{ asset = "rbxassetid://1842285862", title = "Whistling Along", source = "APMOfficial / APM Music" },
				-- "Bright and breezy folk", acoustic guitar (Juice Music, FOLK STORIES), 120 s.
				{ asset = "rbxassetid://1840007459", title = "Sail Boat (c)", source = "APMOfficial / APM Music" },
				-- Solo Hawaiian ukulele (Sonoton, AUTHENTIC HAWAII 2), 112 s.
				{
					asset = "rbxassetid://1845913205",
					title = "Walking On The Beach",
					source = "APMOfficial / APM Music",
				},
			},
			-- Alternatives: 1842690846 "Sunday Morning", 1842634454 "Springtime", 1839815998
			-- "Summer Whistle", 1846210845 "River Talk A", 9045759510 "Chase the Sun Away".
		},
		Night = {
			volume = 0.3,
			tracks = {
				-- "Minimal, warm cue ... calm, thoughtful reflection ... violin harmonics" (KPM), 180 s.
				{ asset = "rbxassetid://9042151938", title = "Peaceful Grace (b)", source = "APMOfficial / APM Music" },
				-- "Expressive solo acoustic guitar" (KPM 1000 LP, IN AT THE DEEP END), 106 s.
				{ asset = "rbxassetid://1842361805", title = "Twilight Blue", source = "APMOfficial / APM Music" },
			},
			-- Alternatives: 1842601084 "Twilight Beach", 1838903796 "Peacefulness", 1842625461
			-- "Music Box Wish", 104736247807569 "Night Falls Underscore Ambient + Melody".
		},
		Rain = {
			volume = 0.28,
			tracks = {
				-- A rainy-day-indoors piano bed; replaces the "wailing" Storm cue for Rain, which is
				-- ~19% of server time (Weather.TimeShares). May carry its own rain: check it
				-- against AmbienceRain when auditioning.
				{
					asset = "rbxassetid://117084814638317",
					title = "Rain Ambience Piano Calm",
					source = "DistrokidOfficial / Roblox x DistroKid",
				},
			},
			-- Alternatives: 96939805199385 "Gentle Rainy Jazz Drift", 136687089974030 "Rainy Day
			-- Work Piano" (both DistrokidOfficial).
		},
		Storm = {
			volume = 0.26, -- was 0.3; storms are the rare, dramatic beat (~12% of time), but still a bed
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
		Rain = "Rain", -- was "Storm"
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
	-- No Secret sound has been sourced yet: it shares Mythic's, and the reveal beat
	-- (ReelMastery "Secret") adds a deeper sting on top. Swap in a "CatchSecret" when one is picked.
	Secret = "CatchMythic",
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
	-- Water foley (2026-12-15): the bobber and both splashes used to be one sample
	-- (9125703162) at three pitches. Now ProSoundEffects "Puddle Impact" takes (Creator Store,
	-- "Courtesy of Pro Sound Effects", licensed by Roblox), several per event. Not yet
	-- auditioned: tune volume and pitch in the first playtest.
	BobberPlop = {
		-- "Puddle Impact, Small ... Light Splashes" 1.5 s, pitched up into a plop.
		soundId = "rbxassetid://9117942768",
		variants = { "rbxassetid://9125703162" }, -- the old plop stays in the mix as a second take
		volume = 0.45,
		pitchMin = 1.2,
		pitchMax = 1.4,
		group = "SFX",
	},
	SplashSmall = {
		-- "Puddle Impact, Big Puddle Splash ... Paddle or Oar Dip" takes 14 and 15, ~2 s.
		soundId = "rbxassetid://9117941618",
		variants = { "rbxassetid://9117941991" },
		volume = 0.5,
		pitchMin = 1.02,
		pitchMax = 1.16,
		group = "SFX",
	},
	SplashBig = {
		-- Same series, takes 20 and 21, ~2.6 s, pitched down for weight.
		soundId = "rbxassetid://9117942473",
		variants = { "rbxassetid://9117942767" },
		volume = 0.75,
		pitchMin = 0.78,
		pitchMax = 0.92,
		group = "SFX",
	},
	-- A bite is the water tugging, not a reward: a quick splash with a quiet, high chime on
	-- top as the alert. It used to be the chime alone, the same asset as CatchEpic, Blessing
	-- and GachaTease, so a bite sounded like a payout.
	BiteAlert = {
		soundId = "rbxassetid://9117941991",
		variants = { "rbxassetid://9117941618" },
		layer = "BiteChime",
		volume = 0.6,
		pitchMin = 1.15,
		pitchMax = 1.3,
		group = "SFX",
	},
	BiteChime = {
		soundId = "rbxassetid://85343009717356",
		volume = 0.38,
		pitchMin = 1.32, -- well above CatchEpic's 0.95-1.02, so the two never sound alike
		pitchMax = 1.4,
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
	-- Selling a creature at the Appraiser: a real handful of coins, heavier than the light
	-- CoinGain tick that marks pond income. ProSoundEffects "Coin Throws ... Multiple Coins",
	-- 2.4 s. Pitched up a touch so it reads as bright, not as coins on concrete.
	SellCoins = {
		soundId = "rbxassetid://9113849583",
		volume = 0.42,
		pitchMin = 1.04,
		pitchMax = 1.14,
		group = "SFX",
	},
	-- Spending Gold on something that stays (a pond slot, bait): one short, friendly sting.
	-- APMOfficial "Sugar Crash (sting)": "Sweet and breezy sting", 4 s (Juice Music).
	Purchase = {
		soundId = "rbxassetid://9044739323",
		volume = 0.5,
		pitchMin = 1.0,
		pitchMax = 1.0,
		group = "SFX",
	},
	-- The "PERFECT!" stamp (ReelMastery.PerfectStamp). It used to share QuestComplete.
	-- APMOfficial "Spinning Around (b)": "Lively energetic theme - link", 2 s (Juice Music).
	PerfectReel = {
		soundId = "rbxassetid://1839881844",
		volume = 0.5,
		pitchMin = 1.0,
		pitchMax = 1.0,
		group = "SFX",
	},
	-- Claiming a Fish Index milestone: rarer than a quest, so it gets its own sting.
	-- APMOfficial "Hopeful Path (sting)" (description not returned by the search; audition).
	IndexMilestone = {
		soundId = "rbxassetid://1838019098",
		volume = 0.6,
		pitchMin = 1.0,
		pitchMax = 1.0,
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
	-- Beds added 2026-12-15 (all ProSoundEffects, "Courtesy of Pro Sound Effects"; loops
	-- marked "Loop" by the library where it said so). Volumes start low on purpose.
	AmbienceDayBirds = {
		-- "Morning Forest Birds, Various Birds Chirping, Light Breeze ... Airy Ambience", 36 s.
		soundId = "rbxassetid://9116971178",
		volume = 0.1,
		pitchMin = 1.0,
		pitchMax = 1.0,
		group = "Ambience",
		looped = true,
	},
	AmbienceNightInsects = {
		-- "Crickets ... Night, Constant Chirping, Breeze ... Loop", 46 s. The library also lists
		-- "Distant Traffic": check it is inaudible at this level.
		soundId = "rbxassetid://9112764023",
		volume = 0.1,
		pitchMin = 1.0,
		pitchMax = 1.0,
		group = "Ambience",
		looped = true,
	},
	AmbienceRiver = {
		-- "Stream Flow, Small River, Water Rush By", 46 s. At the FreshwaterRiver zone centre.
		soundId = "rbxassetid://9119646667",
		volume = 0.24,
		pitchMin = 1.0,
		pitchMax = 1.0,
		group = "Ambience",
		looped = true,
		rollOffMin = 20,
		rollOffMax = 95,
	},
	AmbienceLagoon = {
		-- "Water Lap, Lake Shore, Small Waves, Churning, Wash", 41 s. Lagoon zone centre.
		soundId = "rbxassetid://9120572579",
		volume = 0.2,
		pitchMin = 0.96,
		pitchMax = 0.96,
		group = "Ambience",
		looped = true,
		rollOffMin = 16,
		rollOffMax = 80,
	},
	AmbienceGrotto = {
		-- "Bubbles Suds, Slushy, Gurgly Water", 18 s, slowed for thicker, warmer bubbles.
		soundId = "rbxassetid://9125410093",
		volume = 0.22,
		pitchMin = 0.85,
		pitchMax = 0.85,
		group = "Ambience",
		looped = true,
		rollOffMin = 14,
		rollOffMax = 70,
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
