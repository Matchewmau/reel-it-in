# Reel It In: audio direction and sourcing

Research pass, 2026-12-15. **Wired in the same day:** the ✓ picks plus Purchase, PerfectReel, IndexMilestone and SellCoins are in `Config/Audio.luau`, and all 41 SFX takes and 8 music tracks loaded in a Studio playtest. **No candidate below has been listened to yet**, so they are still subject to the audition checklist in section 8. Every ID came from Studio MCP `search_asset` (Creator Store, free), chosen by the library's own description and duration. The audition checklist at the end is the next step.

## 1. Direction in one paragraph

Aim for a **sunny lakeside afternoon**: warm acoustic instruments (nylon guitar, ukulele, light whistle or flute, soft marimba, upright bass, brushed percussion). Keep it major key and around 80-105 BPM, with no vocals and nothing in the low end that fights the splashes. The music is a bed under the game, not the main event. The **water and the reel are the main voices**, and catches and income are the payoff moments. Cozy fishing games get praised for the same pattern: quiet scenes, nature ambience filling the gaps, and the reel sound breaking the silence ([Vice on Cast n Chill](https://www.vice.com/en/article/cast-n-chill-is-an-idle-and-active-fishing-game-that-has-become-my-new-go-to-when-i-want-to-relax-review/), [NoobFeed review](https://noobfeed.com/reviews/cast-n-chill-review)). A tycoon adds one more layer: a small, satisfying "money" vocabulary (coins, register, purchase chime) that has to stay pleasant on the 500th play.

**"Happy but not overpowering" in concrete terms:**

| Rule | Why |
| :--- | :--- |
| Music bus sits about 8-10 dB under SFX; default music volume ~0.25-0.35 (the current 0.30-0.35 is right) | Players turn repetitive music off or down ([Game Developer, loops](https://gamedeveloper.com/audio/rethinking-the-audio-loop-in-games)) |
| At least 10-15 min of material per mood before anything repeats; rotate 4-6 tracks, shuffled, no immediate repeat | A single piece should run ~5 min before looping, and the current Calm mood loops a 102 s track ([Devon Thome, music fatigue](https://world.hey.com/thome/game-101-reducing-music-fatigue-d0214e31)) |
| 20-60 s of music-off "breathers" between tracks, with ambience only | Silence reads as calm and makes the next track feel fresh ([Disasterpeace](https://disasterpeace.com/blog/tag.game.html)) |
| Duck music about 4-6 dB during the reel minigame and the gacha reveal, then restore over ~1.5 s | Puts focus on the reel and keeps the stingers clear |
| Every repeated SFX gets pitch ±4-8% and 2-4 variants | Repetition causes fatigue, monotony causes boredom ([A Sound Effect](https://asoundeffect.com/game-audio-immersion/)) |
| Reward sounds scale with rarity: Common = a soft "plip", Mythic = a full sting | The current Common catch stays short, which is correct |

## 2. What the game has today (gaps found)

`Config/Audio.luau` and `AudioController` already form a solid system (SoundGroups, 3D one-shots, voice budget, weather crossfade, Audio API music). The problems are in the content:

1. **One track per mood.** Calm loops a 102 s cue, so a 30-minute session hears it ~18 times. This is the biggest "overpowering" risk.
2. **One chime asset stands in for four events.** `85343009717356` ("VC spin chime 4", Vanta Systems) plays as BiteAlert, CatchEpic, Blessing and GachaTease, so the bite alert sounds like a reward.
3. **All three splashes and the bobber are one sample** (`9125703162`) at different pitches.
4. **LineSnap is the cast whoosh pitched up** (the comment already says so).
5. **The Storm music (`9038563228`, "wailing guitar textures")** is melancholy, not cozy. Rain covers ~19% of play time, and "wailing" for a fifth of the session works against the happy brief.
6. **Missing vocabulary:** no day-bird or night-insect beds, no Hot Springs bubbling, no river/stream bed (only the waterfall), no fish-flop on landing, no purchase or slot-expand sound, no Perfect-reel sting, no Index milestone sting.
7. **Provenance.** Several current SFX are community uploads (`91159774426415` "reel spinning", `90618709727045`, `17779566040`, `100836780668038`, `85343009717356`). Roblox moderates them, but there is no stated licence. Prefer the partner libraries below for anything that ships.

## 3. Licensing: which sources are safe

| Source in Creator Store | Status | Use for |
| :--- | :--- | :--- |
| **APMOfficial** ("Courtesy of APM Music") | Licensed by Roblox, free in any experience ([docs](https://create.roblox.com/docs/audio/assets)) | Music, stings |
| **ProSoundEffects** ("Courtesy of Pro Sound Effects") | Same partner programme | Ambience, foley, splashes |
| **Epidemic Sound** (new, rolled out 2026-12-02) | Human-made catalog licensed for Roblox; "free like other Creator Store music" per the FAQ, which still carries a "[PM to confirm]" tag ([GamesBeat](https://gamesbeat.com/roblox-teams-up-with-epidemic-sound-to-bring-licensed-music-to-games-and-gameplay-clips/), [Music Week](https://www.musicweek.com/digital/read/epidemic-sound-announces-roblox-partnership/095645), [MBW](https://www.musicbusinessworldwide.com/roblox-partners-with-epidemic-sound-to-bring-royalty-free-music-to-games-and-on-platform-creator-content/)) | **Probably the best cozy music source.** MCP search didn't surface it by name; browse it in Studio's Toolbox under Audio > Discover New Audio > New Epidemic Sound Music ([Epidemic guide](https://www.epidemicsound.com/blog/music-for-roblox/)) |
| **DistrokidOfficial** | Artist uploads licensed through Roblox's DistroKid deal, Roblox-only ([DevForum](https://devforum.roblox.com/t/amplify-your-experiences-with-new-music/3164792), [DistroKid](https://distrokid.com/roblox/)) | OK as a fallback; quality varies, and many are lofi "study" tracks |
| Community uploads | No stated licence | Avoid for anything shipped |

**Off-platform use (trailers, TikTok/Shorts promos, Creator Hub video):** these licences **cover Roblox only**. A promo video needs separately licensed audio, such as a paid Epidemic subscription or ElevenLabs Music. Otherwise expect Content ID claims or mutes, even when the same track plays fine in-game. Keep the in-game soundtrack and the marketing soundtrack as separate lists.

## 4. Music shortlist (unauditioned)

Target: 4-6 tracks per mood, shuffled. The ✓ marks the first pick to audition.

**Calm (Clear, day): warm acoustic, light whistle, folk**

| ID | Title | Notes from library |
| :--- | :--- | :--- |
| ✓ 1842285862 | Whistling Along | "Relaxed stroll", easy listening, 163 s (KPM *The Good Life*) |
| ✓ 1840007459 | Sail Boat (c) | "Bright and breezy folk", acoustic guitar, 120 s (Juice *Folk Stories*) |
| ✓ 1845913205 | Walking On The Beach | Solo Hawaiian ukulele, 112 s |
| 1842690846 | Sunday Morning | APM, acoustic (description not returned) |
| 1842634454 | Springtime | APM, acoustic |
| 1842187043 | Summer Outing | Upbeat acoustic guitar + piano, 74 s (short; mid-playlist only) |
| 1839815998 / 1839794629 | Summer Whistle / Feelgood Whistle | APM whistle cues; check they aren't too perky |
| 1846210845 | River Talk A | APM; the title fits, check the tone |
| 1839919231 | Lonely Promises | **current** pick; keep it in the rotation |

**Night (Clear, night): sparse, warm, lullaby-adjacent**

| ID | Title | Notes |
| :--- | :--- | :--- |
| 9042151938 | Peaceful Grace (b) | **current**, minimal warm cue with violin harmonics, 180 s |
| ✓ 1842361805 | Twilight Blue | Expressive solo acoustic guitar, 106 s |
| 1842601084 | Twilight Beach | APM |
| 1838903796 | Peacefulness | APM |
| 1842625461 | Music Box Wish | APM music box; could be a lovely night closer |
| 104736247807569 | Night Falls Underscore | already listed as the alternative in config |

**Rain / Storm: replace "wailing" with cozy-rainy**

Rain should feel like "rainy day indoors", not tragedy. The rain ambience loop carries the weather, so the music can stay gentle.

| ID | Title | Notes |
| :--- | :--- | :--- |
| ✓ 117084814638317 | Rain Ambience Piano Calm | DistroKid; may already have rain baked in (check it against the rain loop) |
| 96939805199385 | Gentle Rainy Jazz Drift | DistroKid |
| 136687089974030 | Rainy Day Work Piano | DistroKid |
| 9038563228 | Here Comes the Rain (c) | **current**; consider keeping it for Storm only, at a lower volume |

Splitting **Rain → cozy piano/jazz** and **Storm → the more atmospheric cue** would need a fourth mood. `weatherMoods` already maps Rain and Storm separately, so it is a config change plus one more `MusicMood` value.

## 5. Ambience beds (ProSoundEffects unless noted)

Layer them: a constant **zone bed** (water type) + a **time-of-day bed** (birds or insects) + **weather** (rain, already built).

| Layer | ID | Description | Where |
| :--- | :--- | :--- | :--- |
| Day birds | ✓ 9116971178 | Morning Forest Birds 3: chirps, light breeze, 36 s | Global, day, low (~0.08-0.12) |
| Day birds alt | 9112749076 | Birds Park 2: summer day, insect buzz, 55 s | |
| Night insects | ✓ 9112764023 | Crickets Canyon 2: constant chirp, breeze, 46 s ("distant traffic" in the description; check it's inaudible) | Global, night |
| Night alt | 9117114084 | Night Jungle 6: crickets, distant animals | Fuller, maybe too exotic |
| River | ✓ 9119646667 | Stream Flow 1: small river, 46 s | 3D on the river |
| River close | 9119646118 | Stream Babble 1: trickle, 27 s | Near rocks |
| Lagoon / pond edge | ✓ 9120572579 | Water Lap Small Waves 2: lake shore, 41 s (the description even suggests hot springs) | Lagoon, pond rims |
| Pond alt | 9120571364 | Water Lap Deep Glugs 2: near dock, distant birds | Boardwalk |
| Hot Springs | ✓ 9125410093 | Bubbles Suds Gurgly Water: 18 s | 3D per thermal pool, + Water Lap 2 under it |
| Waterfall | 9120549625 | **current** | keep |
| Abyss | 9116389698 | **current** | keep |

Swap day and night beds on `Weather.IsNight`, crossfading over ~6-8 s, like the music. Keep the global beds very quiet; they should be noticed only when they stop.

## 6. SFX by event

| Event | Today | Candidate(s) | Notes |
| :--- | :--- | :--- | :--- |
| **BiteAlert** | shared chime | Short splash + a soft "tick" of the line; one candidate is `9117942768` (Puddle Impact Small) layered with a UI tick | A bite should sound like the *water*, not a reward. Keep the visual "!" for urgency |
| **BobberPlop** | shared splash | `9119293555` Small Splash Shallow Pool | |
| **SplashSmall / Big** | one sample | `9117941618`, `9117941991`, `9117942473`, `9117942767` (Puddle Impact Big 14/15/20/21) | 4 real variants: random pick + pitch |
| **Fish lands / flop** (new) | none | Nothing clean found; `9126195194` (water movement, drips) as a wet tail | Good candidate for a custom foley or ElevenLabs SFX upload |
| **ReelLoop** | community "reel spinning" | No partner-library reel found. `129544567863715` and `131190373635255` ("fishing_reel SFX") are community uploads | **Recommend sourcing this one properly** (see section 7). It's the signature sound |
| **LineSnap** | pitched whoosh | Nothing clean in partner libraries | Custom: a dry "tink" + a short slack whoosh |
| **CastWhoosh** | `9126283592` | `9114156616` / `9114159112` Doppler Whooshes (Pro) | The current one is fine; add variants |
| **CoinGain** | `1169806635` | `9113849583` Coin Throws 2 (Pro) | For big sells; keep a light tick for income ticks |
| **Purchase / slot expand** (new) | none | APM stings: `9044739323` Sugar Crash (sting) "sweet and breezy", `1840076509` Through the Roof (sting) | One reusable "you bought something" sting |
| **Perfect reel / Index milestone** (new) | reuses QuestComplete | `1839881844` Spinning Around (b), 2 s; `9045119921` Mascot Party - Mnemonic1 (check for "kitsch") | |
| **CatchMythic / GachaBurst** | `6684542570` | keep, or `1838019098` Hopeful Path (sting) | Only the top tiers get a musical sting |
| **UI click / hover** | community | Keep for now; low risk, but replace when a UI pack is sourced | |

## 7. Make vs. find: the few sounds worth sourcing properly

The partner libraries have little fishing-specific foley. Three signature sounds are worth a deliberate source, since they play thousands of times per session:

1. **Reel crank loop** (ratchet clicks, with a faster/higher variant for tension)
2. **Line snap**
3. **Fish flop on land**

Options: record real foley (any spinning reel and a bucket of water), or generate with **ElevenLabs Sound Effects** on a paid plan (licensed for commercial use and the cleanest licence among AI audio tools). Upload through the Asset Manager; the uploader must hold the rights ([import rules](https://create.roblox.com/docs/audio/assets)). Keep the prompt, the export and the plan's licence terms in `assets/audio/` as the record. Avoid Suno or Udio for anything shipped (litigation still open with Sony).

## 8. Audition checklist (next step)

1. Make an audition list from the ✓ picks: 3 Calm, 1 Night, 1 Rain, 5 ambience, 6 SFX.
2. Play each against the actual soundscape: waterfall + pond + rain at real volumes, a cast/reel/catch loop running, music at 0.3. Reject anything that masks the reel, has vocals, or turns sad.
3. Listen to the Calm rotation for 15 minutes straight. If any track gets annoying, cut it.
4. Check loop seams on the ambience beds (Pro "Loop" beds are usually clean; others may click).
5. Check on a phone speaker (most of the audience). Low rumble disappears there, and harsh highs get worse.
6. Then update `Config/Audio.luau`: multi-track moods (the `tracks` list already supports this; add shuffle/no-repeat), new events, and the asset IDs with source/licence comments in the file's existing style.

## Sources

- Roblox: [Audio assets docs](https://create.roblox.com/docs/audio/assets), [Amplify Your Experiences with New Music (DevForum)](https://devforum.roblox.com/t/amplify-your-experiences-with-new-music/3164792), [DistroKid x Roblox](https://distrokid.com/roblox/)
- Epidemic Sound on Roblox: [GamesBeat](https://gamesbeat.com/roblox-teams-up-with-epidemic-sound-to-bring-licensed-music-to-games-and-gameplay-clips/), [Music Week](https://www.musicweek.com/digital/read/epidemic-sound-announces-roblox-partnership/095645), [Music Business Worldwide](https://www.musicbusinessworldwide.com/roblox-partners-with-epidemic-sound-to-bring-royalty-free-music-to-games-and-on-platform-creator-content/), [Epidemic: music for Roblox](https://www.epidemicsound.com/blog/music-for-roblox/)
- Design: [Devon Thome, reducing music fatigue](https://world.hey.com/thome/game-101-reducing-music-fatigue-d0214e31), [Game Developer, rethinking the audio loop](https://gamedeveloper.com/audio/rethinking-the-audio-loop-in-games), [A Sound Effect, game audio immersion](https://asoundeffect.com/game-audio-immersion/), [Disasterpeace blog](https://disasterpeace.com/blog/tag.game.html), [Vice, Cast n Chill](https://www.vice.com/en/article/cast-n-chill-is-an-idle-and-active-fishing-game-that-has-become-my-new-go-to-when-i-want-to-relax-review/), [NoobFeed, Cast n Chill](https://noobfeed.com/reviews/cast-n-chill-review)
