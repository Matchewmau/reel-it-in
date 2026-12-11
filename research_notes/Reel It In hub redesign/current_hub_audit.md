# Current state of the Player Hub (Reel It In) - audit for a "beautify / more colourful / more enticing" redesign

Scope: read-only audit of the local codebase at `D:\CODE\reel-it-in` (branch `chore/creator-hub-catalog`, 2026-12-11). Sources are local files cited as `path:line`. One live data point comes from running the headless builder check `lune run tools/studio/dryrun_environment.luau`, which changes no project files; its output is cited as "dryrun_environment output". No Studio MCP tool was used, so nothing here was checked against the saved place: the place may differ from the builders if someone edited it by hand.

## 1. Where the hub is built, and its geometry, materials, colours and part counts

### Takeaway
The hub is a flat sand disc 40 studs in radius at the map origin. It is built entirely of `SmoothPlastic` boxes, plus a few `Neon` parts. Three small vendor stalls stand on its north half, three decorative market huts sit just outside it to the north, and a 10x10 beige spawn pad is near the centre. Apart from that the plaza is mostly empty sand. `Decor.Hub` holds just 7 parts.

### Cited Findings
**Builders and where they live**
- The world is built by two Studio-run scripts outside `src/`. `BuildGreybox.luau` builds the bare map, including `Map.Hub`, `Map.Vendors`, `Map.TravelPoints` and the terrain tiles. `BuildEnvironment.luau` then adds set-dressing to `Map.Decor` and sets the Lighting effects. — tools/studio/BuildGreybox.luau:1-22; tools/studio/BuildEnvironment.luau:1-27
- BuildGreybox wipes and rebuilds the whole `Workspace.Map`, including `Decor`, so BuildEnvironment must run after it. — tools/studio/BuildGreybox.luau:14-18, 134-142
- Runtime hub visuals also come from a client controller. `HubNpcController` adds a plaza fill light, a golden compass rose round the spawn pad, and Captain Reed, all under `Workspace.HubNpcVisuals`. — src/client/Controllers/HubNpcController.luau:1-16, 76, 277-393

**Layout numbers** (north = -Z, east = +X, ground y = 0)
- `HUB_RADIUS = 40` (the sand plaza), `PATH_WIDTH = 14`, `LOOP_RADIUS = 105` (the circulation boardwalk) and `POND_RADIUS = 158`. Pond spokes run at compass angles 315, 0, 45, 225, 180 and 135 degrees. — tools/studio/BuildGreybox.luau:60-69
- A cell is "sand" when r < 40 and it is not a path, water or rim. — tools/studio/BuildGreybox.luau:371-373
- Boardwalk spokes start at radius `HUB_RADIUS - 4` (36), so each of the 6 pond spokes and the south spoke to the Abyss cuts 4 studs into the sand disc. — tools/studio/BuildGreybox.luau:325-335
- Nearby features:
  - The river passes east of the hub, centre x≈66-70 at z -40..8, width 24-30. — tools/studio/BuildGreybox.luau:78-87
  - The west lagoon is centred at (-70, 5), radiusX 22. — tools/studio/BuildGreybox.luau:76
  - The Abyss is centred at (0, 115), radius 50. — tools/studio/BuildGreybox.luau:75
- Ground is built from merged boxes in layers:
  - Soil from y -18 to -1 (Dirt).
  - Sand from y -1 to 0.
  - Boardwalk from y -1 to 0.15 (Wood).
  - — tools/studio/BuildGreybox.luau:452-460

**Materials and greybox palette**
- Every greybox `part()` defaults to `Enum.Material.SmoothPlastic` with Smooth surfaces. — tools/studio/BuildGreybox.luau:163-171
- Every BuildEnvironment prop is `SmoothPlastic` unless it is kind "N", which is `Neon`. — tools/studio/BuildEnvironment.luau:1202
- No Textures, Decals, SurfaceAppearance, MaterialVariants or Terrain voxels are used by either hub builder. A grep for those classes in BuildGreybox, BuildEnvironment, HubNpcController and AmbientController found none; textures appear only in WaterfallVisualController beams. — grep, src/client/Controllers/WaterfallVisualController.luau:230-233
- Greybox `COLOR` table, the hub-relevant entries (RGB):

  | Entry | RGB |
  | :--- | :--- |
  | Sand | 222,204,156 |
  | Grass | 104,172,88 |
  | Dirt | 122,88,60 |
  | Wood | 156,110,66 |
  | WoodDark | 108,74,46 |
  | Rope | 214,190,140 |
  | Stone | 132,136,144 |
  | StoneDark | 92,96,104 |
  | Shrine | 120,230,255 |
  | Sign | 28,40,72 |
  | Fresh (river) | 86,190,236 |

  — tools/studio/BuildGreybox.luau:109-132

**Spawn pad**
- `Map.Hub.HubSpawn` is a SpawnLocation, size 10x1x10 at (0, 0.5, 10), colour 204,186,146, SmoothPlastic, `CastShadow = false`. — tools/studio/BuildGreybox.luau:799-812
- HubNpcController re-applies the same colour (`SPAWN_WARM_COLOR`) at runtime. — src/client/Controllers/HubNpcController.luau:80, 380-389

**Travel point**
- `TravelPoints.Hub` sits at (0, 0, 16), faces north toward (0, 0, -30), and is invisible. — tools/studio/BuildGreybox.luau:838-856
- `TravelPoints.Freshwater` is at (46, 0, 6), just off the plaza's east edge, facing the river. — tools/studio/BuildGreybox.luau:857

**Vendors** ("a market row along the north side of the plaza, facing the centre")
- Each vendor is an Atomic Model with these parts:
  - a navy `Sign`, 10x2.5x0.4 at y=9, with white GothamBlack text on both faces;
  - two WoodDark `SignPost`s, 0.6x8;
  - an invisible `Prompt` anchor 4 studs in front, carrying a ProximityPrompt (`MaxActivationDistance` 12, `HoldDuration` 0, key E).
  - — tools/studio/BuildGreybox.luau:868-891, 197-237
- **RodGachaShrine** (OpenPanel "Shop") at (-24, 0, -24):
  - StoneDark `BaseLower` 12x1x12 and Stone `BaseUpper` 8x1x8.
  - A Neon `Flame` 3x4x3 in colour 120,230,255, with a PointLight (Range 18, Brightness 2).
  - A Neon `FlameCore` 1.6x2x1.6 in pink 255,120,220.
  - About 8 parts in all.
  - — tools/studio/BuildGreybox.luau:893-910
- **BaitMerchant** (OpenPanel "Baits") at (0, 0, -33):
  - A Wood `Counter` 10x3x3.
  - A red `Roof` 12x0.8x7 in 196,70,60.
  - 2 roof posts and 3 crates.
  - About 11 parts.
  - — tools/studio/BuildGreybox.luau:912-922
- **FishAppraiser** (OpenPanel "Backpack") at (24, 0, -24):
  - A Wood `Table` 9x0.8x4 on 4 legs.
  - A scale with a gold beam and pans in 255,204,64.
  - About 13 parts.
  - — tools/studio/BuildGreybox.luau:924-937
- The greybox prints "3 vendors". The dry run asserts exactly these 3 panels: Shop, Baits and Backpack. — tools/studio/BuildGreybox.luau:1052; tools/studio/dryrun.luau:135-140

**Map totals**
- The greybox builds 1,265 parts for the whole map. — dryrun_environment output ("[BuildGreybox] Built Workspace.Map v4 ... 1265 parts")

**Decor around the hub** (BuildEnvironment)
- **Market huts** (`Decor.Market`): three huts, each with a 14x12 footprint and doors facing south.
  - Shared structure: foundation, walls, door, lit window, side window, tilted awning on 2 posts, roof eave; then either a pitched roof (RoofMid, RoofRidge, Chimney) or a flat roof (RoofDeck, gold ShopSign 6x2.4, Vent). — tools/studio/BuildEnvironment.luau:922-948

  | Hut | Position | Walls | Roof | Trim | Awning | Roof type |
  | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
  | 1 | (0, -59) | plaster 232,220,196 | 170,78,62 | 142,62,50 | 196,70,60 | pitched |
  | 2 | (-23, -57) | wood 156,110,66 | 88,62,44 | (not recorded) | green 86,156,92 | pitched |
  | 3 | (23, -57) | blue 72,110,190 | 48,72,140 | (not recorded) | white | flat |

  — tools/studio/BuildEnvironment.luau:1329-1368
  - All three stand outside the 40-stud plaza, on grass.
- **Market small props:**
  - A notice board at (-11.5, -46): WoodLight board, Paper notice and a yellow notice in Bloom[1] 255,214,92. — tools/studio/BuildEnvironment.luau:814-827, 1370
  - Barrels and crates around the huts. — tools/studio/BuildEnvironment.luau:1371-1376
- **Decor.Hub** (on the sand itself): one Barrel at (11.5, -36.5), one CrateStack at (-11.5, -36.5) and one Crate at (17.5, -35.5). — tools/studio/BuildEnvironment.luau:1378-1381
- **Live counts per folder:**

  | Folder | Parts | Contents |
  | :--- | :--- | :--- |
  | Hub | 7 | Barrel x1, Crate x1, CrateStack x1 |
  | Market | 57 | MarketHut x3, NoticeBoard x1, Barrel x3, Crate x1, CrateStack x2 |
  | Npcs | 30 | 3 NPCs |
  | Lights | 82 | HubPlazaLantern x1, LampPost x26 |

  — dryrun_environment output
- **Vendor NPCs** (`Decor.Npcs`): static boxy figures of 10 parts each, facing the plaza centre. — tools/studio/BuildEnvironment.luau:950-1012, 1384-1408
  - ShrineKeeper: indigo robe 64,56,128 and 80,72,152, a Neon sash and staff orb in 120,230,255.
  - BaitMerchantNpc: green shirt 88,150,96, straw hat 226,196,110, bait bucket.
  - AppraiserNpc: purple vest 110,72,150, black top hat, gold monocle and hand scale.
- **Lamps:**
  - `LampPost` is a WoodDark post 9.6 tall with a Neon lantern in 255,214,140 and a PointLight (255,196,120, Range 26, Brightness 1.4). — tools/studio/BuildEnvironment.luau:726-736
  - Six lamps ring the plaza at radius 45 (angles 22.5, 157.5, 202.5, 337.5, 252, 288), and two flank the south walk at (±10.5, 46.5). — tools/studio/BuildEnvironment.luau:1448-1454
  - One `HubPlazaLantern` near (0, -19.5): warm amber 255,224,168 PointLight, Range 54, Brightness 1.65, gold cap. — tools/studio/BuildEnvironment.luau:738-752, 1445-1446
- **Runtime additions (client)**, in `Workspace.HubNpcVisuals`:
  - The compass rose, 28 parts: 12 brass rim segments in 196,152,68, 12 Neon gold glow segments in 255,214,96 at radius 5.45, and 4 cardinal ticks, North in Neon. — src/client/Controllers/HubNpcController.luau:87-89, 277-351
  - An invisible fill-light anchor at (0, 12, 10). — src/client/Controllers/HubNpcController.luau:81-85, 353-378
  - Captain Reed, 27 parts, at (10, 0, 4). — src/client/Controllers/HubNpcController.luau:91-92, 660-790

### Inferences
- The disc is about 5,027 sq studs (π·40²). Within it, the only built objects are the 3 vendor stalls (about 32 parts), 7 decor parts, 1 lantern, the spawn pad and the client-side compass rose and Captain Reed. The south half (z > -14) holds only the spawn pad, the compass rose, Captain Reed and the boardwalk mouths.
- The palette leans on desaturated earth tones and greys: sand, beige, wood, stone and navy signs. The saturated colours are small accents: the shrine flame, the bait-stall roof, the blue hut and the NPC clothing.
- The three huts match the reference's brown, red-roof and blue buildings, but they sit 57-59 studs north, outside the plaza, behind the vendor row.

### Gaps
- Part counts for the vendor stalls were counted by hand from the builder code; the dry run does not report them.
- Whether the saved place matches the builders could not be checked without Studio, which was out of scope.

## 2. Lighting, atmosphere, post-processing and day/night

### Takeaway
BuildEnvironment sets Future lighting with a warm golden Atmosphere, mild Bloom, ColorCorrection and SunRays. At runtime the client overwrites the Atmosphere with the per-weather "Clear" values, which are cool and blue, and drives Lighting ambient and fog per weather. No Sky object is created anywhere. Night covers about 46% of a 12-minute day.

### Cited Findings
**Set by BuildEnvironment**
- `Lighting.Technology = Future`. — tools/studio/BuildEnvironment.luau:2128-2132
- Atmosphere: Density 0.22, Offset 0.14, Color 250,232,200, Decay 138,162,188, Glare 0.16, Haze 0.9. The comment calls it a "light golden haze". — tools/studio/BuildEnvironment.luau:2149-2156
- Bloom: Intensity 0.45, Size 26, Threshold 1.0. — tools/studio/BuildEnvironment.luau:2157
- ColorCorrection: Brightness 0.02, Contrast 0.11, Saturation 0.16, Tint 255,249,238. — tools/studio/BuildEnvironment.luau:2158-2164
- SunRays: Intensity 0.09, Spread 0.65. — tools/studio/BuildEnvironment.luau:2165
- The script does not set the time of day; it says that "belongs to WeatherService". — tools/studio/BuildEnvironment.luau:2128

**Applied at runtime by WeatherVisualController**
- It reuses the existing Atmosphere (`FindFirstChildOfClass`), creates a `Clouds` instance on Terrain, and on Start instantly applies the current weather's `visual`. — src/client/Controllers/WeatherVisualController.luau:56-85, 313-321
- That visual sets Lighting Brightness, OutdoorAmbient, Ambient, FogColor, FogStart and FogEnd, plus Atmosphere Density, Offset, Color, Decay and Haze, plus cloud Cover, Density and Color. It tweens over 3.5 s on later changes. — src/client/Controllers/WeatherVisualController.luau:211-284; src/shared/Config/Weather.luau:52
- Per-weather values:

  | Setting | Clear | Rain | Storm |
  | :--- | :--- | :--- | :--- |
  | Brightness | 2.2 | 1.45 | 0.95 |
  | OutdoorAmbient | 140,152,168 | 98,114,134 | 64,76,98 |
  | Ambient | 90,100,112 | (not recorded) | (not recorded) |
  | Fog | 192,214,232, 180-1200 | 90-650 | 55-420 |
  | Atmosphere | Density 0.22, Offset 0.25, Color 199,224,245, Decay 106,130,160, Haze 0.5 | Density 0.38, Haze 2.0 | Density 0.48, Haze 3.5 |
  | Clouds | Cover 0.42, Density 0.45, Color 242,246,255 | Cover 0.78 | Cover 0.95 |

  — src/shared/Config/Weather.luau:86-100, 116-130, 147-161
- Storms add lightning flashes: Brightness jumps to 4.6, and Neon bolt parts appear 210-290 studs away. — src/shared/Config/Weather.luau:62-74; src/client/Controllers/WeatherVisualController.luau:125-196

**Day/night**
- `DayLengthSeconds = 720`, `StartClockTime = 9`, `NightStart = 18.5`, `NightEnd = 5.5`. — src/shared/Config/Weather.luau:45-48
- WeatherService advances `Lighting.ClockTime` on the server. — src/server/Services/WeatherService.luau:142, 165
- No lighting value changes between day and night. The weather visual is keyed only on weather id; only the lights flagged `NightLight` and the music mood react to the hour. — src/shared/Config/Weather.luau:10-41; src/client/Controllers/AmbientController.luau:17, 372; src/shared/Config/Audio.luau:54-55

**Lights in the hub**
- Every Light BuildEnvironment creates is tagged `NightLight = true`, so it is enabled only at night. — tools/studio/BuildEnvironment.luau:1216-1224; src/client/Controllers/AmbientController.luau:17
  - This covers all lamp posts, the HubPlazaLantern and the hut windows.
- By day the hub's only lights are:
  - the shrine PointLight (Range 18), which is not NightLight-tagged — tools/studio/BuildGreybox.luau:901-905
  - the client fill light at Brightness 0.65; it rises to 1.65 at night or in Rain or Storm. — src/client/Controllers/HubNpcController.luau:82-85, 395-407

**Missing instances**
- No `Sky` instance, `EnvironmentDiffuseScale`, `EnvironmentSpecularScale`, `ShadowSoftness`, `GeographicLatitude`, `ExposureCompensation` or `DepthOfField` setting was found in the hub builders or controllers. — grep across tools/studio/BuildGreybox.luau, BuildEnvironment.luau, HubNpcController.luau, AmbientController.luau, WaterfallVisualController.luau, WeatherService.luau

### Inferences
- The warm golden Atmosphere written by BuildEnvironment (250,232,200) is effectively dead at runtime: the client replaces it with the Clear values (199,224,245, cool blue) on join. Together with the cool grey-blue OutdoorAmbient (140,152,168), the "warm, inviting" mood the builder intended never reaches players. A redesign that wants a warmer, more saturated look should change `Weather.Defs.*.visual`, not BuildEnvironment.
- Night is (24 − 18.5 + 5.5) / 24 = 11/24 ≈ 46% of every 720 s day. At night the hub look depends on the lamp ring, the amber lantern and the fill light, so night readability matters as much as day.
- The default Roblox sky is presumably in use. This is unconfirmed: the place file may hold a Sky that was not created by script.

### Gaps
- The saved place's actual Lighting children (Sky, extra effects) and properties such as `EnvironmentDiffuseScale` are not visible from source. Studio inspection is needed.

## 3. Ambient life near the hub: motion, NPCs, particles, beams and sound

### Takeaway
Beyond NPC idle breathing and look-at, the hub has no ambient motion, particles, beams or local soundscape. The rich VFX and spatial audio in the game are spent on the Falls, the Abyss and the ponds.

### Cited Findings
**AmbientController**
- It animates Decor instances that carry `AmbientBob`, `AmbientSway` or `AmbientOrbit` (plus optional `AmbientPeriod`). It enables `NightLight` lights only at night. — src/client/Controllers/AmbientController.luau:1-23, 54-60
- The animated specs are buoys (bob 0.3), the rowboat (bob 0.25, sway 4) and flying birds (orbit). — tools/studio/BuildEnvironment.luau:864-920
- Flight paths circle (-70, 84, -80), (85, 96, 22), the Abyss, and (-60, 76, 62). None is over the plaza. — tools/studio/BuildEnvironment.luau:2110-2123
- Perched birds sit on the first and last hut roofs. — tools/studio/BuildEnvironment.luau:2093-2109
- Nothing in `Decor.Hub` or `Decor.Market` carries an Ambient attribute. — tools/studio/BuildEnvironment.luau:780-827, 1378-1381

**NPCs**
- HubNpcController gives the three vendor NPCs and Captain Reed:
  - idle breathing (bob 0.12 studs);
  - a look-at turn within 16 studs (max 55 degrees);
  - overhead title billboards (navy gradient card with an accent colour);
  - approach speech bubbles that cycle tips;
  - Talk prompts that open the matching HUD tab.
  - — src/client/Controllers/HubNpcController.luau:115-131, 133-177, 409-530, 1002-1066
- Motion freezes beyond 130 studs from the hub centre. — src/client/Controllers/HubNpcController.luau:115
- Vendor accent colours: Shrine 120,230,255, Bait 110,232,142, Appraiser 255,208,72. — src/client/Controllers/HubNpcController.luau:133-171
- Captain Reed: a teal jacket 36,134,144, straw hat, white beard, a lantern with a Neon glass, and a rod with a Neon gold charm. — src/client/Controllers/HubNpcController.luau:104-108, 660-790
- Deckhand Wren uses the same figure in orange 214,98,58. She stands at the local player's own pond, not at the hub. — src/client/Controllers/HubNpcController.luau:9-12, 94-113

**Particles and beams**
- WaterfallVisualController builds curtain beams, streak particles, mist, foam rings, the Abyss vortex and bubble streams, all for The Falls and the Abyss only. — src/client/Controllers/WaterfallVisualController.luau:1-18
- No ParticleEmitter or Beam is created for the hub. — grep of HubNpcController and the two builders
- The shrine "flame" is a static Neon block. — tools/studio/BuildGreybox.luau:897-909

**Sound**
- Spatial ambience loops exist only for the waterfall, the Abyss and each pond. — src/client/Controllers/AudioController.luau:198-245
  - AmbienceWaterfall at volume 0.32, AmbienceAbyss at 0.28, AmbiencePond at 0.14. — src/shared/Config/Audio.luau (AmbienceWaterfall/Abyss/Pond entries, ~lines 318-340)
- Music is global by mood: Calm (APM "Lonely Promises"), Night ("Peaceful Grace (b)") and Storm. — src/shared/Config/Audio.luau:86-125
- Neither layer has any hub- or market-specific sound.

**Other**
- The waypoint beam falls back to `TravelPoints.Hub` when its target is streamed out. — src/client/Controllers/WaypointController.luau:12, 144-181

### Inferences
- The hub is the one landmark area with no environmental "juice". Players who arrive by Travel → Hub see a static scene: only the NPCs breathe, and the lamps light up only at night.
- There is an established pattern for adding hub juice without touching the Decor part budget: a client cosmetic controller, as with WaterfallVisualController and HubNpcController. Such additions still cost frame time and should be profiled under a new `Performance.ProfilerTags` entry. The `HubNpc` tag already exists. — src/shared/Config/Performance.luau:24-37

### Gaps
- There is no measured frame-time cost for HubNpcController or AmbientController on a phone. Performance.luau says "None of this is measured on a device yet". — src/shared/Config/Performance.luau:19-20

## 4. What the design intends for the hub (GDD, CLAUDE.md, plan, reference images)

### Takeaway
The GDD asks for a "crisp, vibrant blocky voxel" look. The reference art shows a warm, saturated, lively central market: colourful huts, a glowing shrine, crate piles, an appraisal table, colour-coded path markers to the ponds, and shops along the Abyss rim. The built hub reproduces the layout but not the density, saturation or warmth.

### Cited Findings
**GDD and CLAUDE.md**
- The GDD's visual style: "Crisp, vibrant blocky voxel aesthetic built using VoxelMorph rigs". — docs/GDD.md:6
- The GDD lists three hub vendors: the Rod Gacha Shrine (pulls + fusion), the Bait Merchant & Crate Gacha, and the Fish Appraiser & Seller. — docs/GDD.md:17-20
- The GDD originally placed the hub on "a split-biome island" with a saltwater ocean pier. — docs/GDD.md:15
- CLAUDE.md records the switch to "The Basin" from `reference/revised map.jpeg`: solid ground, cliffs, The Falls and river, the Abyss hole, and a straight boardwalk from the hub to every pond. — CLAUDE.md "GDD deviations: World layout"

**Improvement plan**
- The plan mentions the hub only in its onboarding items: Captain Reed stands at the hub while players spawn at their own pond, so a guide presence moved to the pond spawn (Deckhand Wren). — reports/Reel It In improvement plan.md:36, 125
- No plan item covers hub art or ambience.

**Reference images** (described from viewing them)
- `reference/revised map.jpeg`, the current layout target:
  - The "Player Hub" is a brown/tan dirt plaza between the river (east) and the sunken ponds (west).
  - On it stand three voxel buildings: a brown wooden hut, a small red-roofed stall, and a large saturated-blue building.
  - The plaza is framed by green grass, bushes and pines.
  - Boardwalks leaving the hub carry coloured dotted guide lines (purple, yellow, green, cyan/blue) toward the pond spokes.
  - The "Central Activity Hub & Market" also reaches the north rim of the Abyss: a dark tunnel or arch in the cliff wall, signboards, and a row of colourful (red, green, white) vending/shop machines along the Abyss ring walkway.
  - The palette throughout is lush and saturated: bright greens, turquoise and white-foam water, warm wood.
- `reference/world and map.jpeg`, the superseded layout; its "Central Hub Activity & Vendors" panel shows the vendor look:
  - **A: Rod Gacha Shrine** is a dark stone pedestal with a glowing cyan-to-magenta flame emitting sparks.
  - **B: Bait Merchant & Crate Gacha** shows stacked wooden crates, some with gold trim.
  - **C: Fish appraisal & Sales** is a wooden table with a balance scale and papers.
  - A wooden pier, dirt paths and a dotted "6-Player Circulation Path" complete the scene.
- `reference/reel it in.jpeg`, the key mood art:
  - Low warm golden sunlight from the upper left.
  - Saturated turquoise and blue water with blocky white foam.
  - Rich wood boardwalks with thick rope railings and posts.
  - Lush green voxel pines and moss-covered stone terraces with tiered waterfalls.
  - Glowing purple accents (the void angler, the trident rod).
  - Translucent glowing ponds with floating info cards.
- `reference/assets design.jpeg`, the UI kit:
  - Warm wood and brass frames.
  - Saturated rarity colours: grey, blue, green, purple, orange, red.
  - A striped red/white shop-awning icon for SHOP.
  - These suggest a matching palette vocabulary for in-world signage.
- `reference/visual assets.jpeg` (VoxelMorph): creature rig art with neon-glow mutation styling; it says nothing about the hub.

### Inferences
- **Specific intent gaps against the reference:**
  - The three buildings sit outside and behind the plaza instead of forming it.
  - There are no coloured wayfinding lines on the boardwalks.
  - There is no market presence at the Abyss rim: no shops, tunnel or vending row.
  - The shrine has no particles or sparks.
  - The light is cool rather than golden.
- The red/white striped awning and wood-and-brass sign style in the UI kit are a ready-made in-world signage language. In-world vendor signs today are flat navy boards. — tools/studio/BuildGreybox.luau:127, 876-878

### Gaps
- No written art-direction document beyond GDD line 6 and the images was found: no palette spec, mood board notes or hub spec.

## 5. Constraints a redesign must respect

### Takeaway
The hub sits inside a tight net of name contracts, placement rules that keep the plaza deliberately empty, and a Decor budget that is already 99.5% used (1,294 of 1,300 parts, 39 of 40 lights, 26 of 30 animated). Adding meaningful hub decor therefore requires one of three things: changing rule d and the budget in both the builder and its dry run, with a recorded rationale; trading parts from the cliff-top or forest folders; or adding visuals client-side.

### Cited Findings
**Name and attribute contracts**
- `Workspace.Map.Vendors.<Vendor>`: each must contain a part named `Prompt` holding a ProximityPrompt with attribute `OpenPanel`, plus a `Sign`, and be an Atomic Model.
  - HUDController opens the tab named by `OpenPanel`. — src/client/Controllers/HUDController.luau:3108-3113
  - WaypointController finds vendors by that attribute (`Backpack` = Appraiser, `Shop` = Rod Shrine). — src/client/Controllers/WaypointController.luau:129-135
  - BuildEnvironment reads `Prompt` and `Sign` by name. — tools/studio/BuildEnvironment.luau:397-412
  - The dry run asserts the Shop, Baits and Backpack panels exist and that vendors are Atomic. — tools/studio/dryrun.luau:135-162
- CLAUDE.md's contract table also lists `Rods` and `Pond` as `OpenPanel` values, but no vendor builds them. — CLAUDE.md contracts table; tools/studio/BuildGreybox.luau:893-937
- `Map.Hub.HubSpawn` (SpawnLocation) is read by HubNpcController, which recolours it and centres the compass rose on it. — src/client/Controllers/HubNpcController.luau:380-393
  - Its fallback position is hard-coded to (0, 0.5, 10). — src/client/Controllers/HubNpcController.luau:79
- `TravelPoints.Hub` must exist; the dry run asserts it. — tools/studio/dryrun.luau:186-188
  - TravelService falls back to it when a player has no plot. — src/server/Services/TravelService.luau:110-112
  - WaypointController falls back to it as well. — src/client/Controllers/WaypointController.luau:144-181
- **NPC names:** HubNpcController binds vendor NPCs by the Decor model names `ShrineKeeper`, `BaitMerchantNpc` and `AppraiserNpc`. — src/client/Controllers/HubNpcController.luau:133-171
  - The dry run requires each NPC to have 6-10 parts, stand within 16 studs of its vendor prompt, and face the plaza. — tools/studio/dryrun_environment.luau:29, 869-901
  - NPC models must be Atomic because HubNpcController records per-part offsets. — tools/studio/BuildEnvironment.luau:1177-1183
- **Travel postcards** (PlacePreview) clone geometry by path:
  - Hub = `Decor.Market.MarketHut` (the first match);
  - Crate = `Decor.Market.Crate`;
  - Shrine = `Vendors.RodGachaShrine`;
  - Merchant = `Vendors.BaitMerchant`.
  - Renaming or moving these breaks the travel menu's hub postcard. — src/client/UI/PlacePreview.luau:5-14
- **Ambient attributes:** on a Model (with PrimaryPart, at most 20 parts) or BasePart under `Map.Decor`; `NightLight = true` on Lights. — tools/studio/BuildEnvironment.luau:43-49; src/client/Controllers/AmbientController.luau:10-17

**Placement rules** (BuildEnvironment, re-asserted by the dry run)
- a. Ground props stand on grass (market props may use the plaza sand) and stay 1.5 studs clear of boardwalks, rims and water.
- c. 7 studs stay clear around vendor prompts, the hub spawn pad and travel markers.
- d. **"The hub plaza stays empty apart from small market props hugging the vendors on its north side."** — tools/studio/BuildEnvironment.luau:29-41, 62-73
  - The constants are `HUB_RADIUS = 40` and `MARKET_Z = -14`, with a 5-stud maximum footprint. — tools/studio/BuildEnvironment.luau:1097-1104
  - The dry run adds a 12-stud maximum height (`MARKET_PROP_HEIGHT`) and requires each prop to be within 16 studs of a vendor prompt (`VENDOR_HUG`). Only the folders Hub, Npcs, Market and Lights may stand on the plaza. — tools/studio/dryrun_environment.luau:25-29, 542, 640-656, 717-719
- No decor may stand inside a vendor stall, gate post or feed node. — tools/studio/dryrun_environment.luau:727-744

**Walkability**
- Every pond, vendor `Prompt` and travel point must be reachable from the hub spawn on dry ground: a flood fill over Grass, Sand, PondRim, Boardwalk and Cover tiles, with no jumping. — tools/studio/dryrun.luau:243-340

**Budgets**
- The Decor budget is `{ parts = 1300, lights = 40, animated = 30 }`, declared in both BuildEnvironment and the dry run. — tools/studio/BuildEnvironment.luau:59; tools/studio/dryrun_environment.luau:21
- Current use is 1,294 parts, 39 lights and 26 animated instances (471 props). — dryrun_environment output
- The largest consumers are CliffTops (484 parts), Forest (267) and CliffFaces (131). Hub-area folders total only 176 parts: Hub 7, Market 57, Npcs 30, Lights 82. — dryrun_environment output
- The Hot Springs already forced a trade-off: 2 forest pines were cut (48 → 46) for its part budget. — tools/studio/BuildEnvironment.luau:80; CLAUDE.md "Mobile performance" deviation
- **Persistent streaming set:** must stay at or below 120 parts (Ponds, FishingZones, TravelPoints). — tools/studio/dryrun.luau:171
- **Ambient motion caps:** `MaxAnimated = 30` per frame (14 on low-end), `AnimateDistance` 450 studs (220 on low-end), and a 20 Hz update on low-end. — src/shared/Config/Performance.luau:84-92
- **Low-end profile:** a compact (phone) layout or quality level 1-3 counts as low-end and implies Low VFX, with distances × 0.75. — src/shared/Config/Performance.luau:95-107
- Particle rates are × 0.5 under Low VFX. — src/shared/Config/Performance.luau:104-107

**Streaming**
- StreamingTargetRadius is 512 and StreamingMinRadius 64, with `PauseOutsideLoadedArea`. — tools/studio/ApplyStreaming.luau:9-41
- Vendors are Atomic, and animated Decor and NPCs are Atomic. — tools/studio/ApplyStreaming.luau:17-21
- CliffTops, CliffFaces and Forest get SLIM LOD. — tools/studio/BuildEnvironment.luau:1183-1184, 1236-1240
- Single static props stream per part. — tools/studio/BuildEnvironment.luau:1177-1182

**Query and collision rules**
- Fishable water must stay `CanCollide = false` and queryable. Rails and barriers must be `CanQuery = false`. — tools/studio/BuildGreybox.luau:44-45
- Decor parts are `CanQuery` only when they collide. — tools/studio/BuildEnvironment.luau:1206-1207

**Process rules**
- Scripts may be edited only as `.luau` files in `src/`. World geometry must come from the `tools/studio/Build*.luau` scripts run through MCP `execute_luau`, so it stays reproducible. BuildGreybox wipes Decor. — CLAUDE.md top rule and "Rebuilding the place from scratch"
- Every change must pass the `dryrun*.luau` scripts. — CLAUDE.md "Commands"
- **Phones first:** layouts are authored for an 820-px-tall viewport; nothing goes in the bottom-left or bottom-right corners. This applies to UI, but it signals the target device class. — CLAUDE.md "Coding conventions"

### Inferences
- Any real enrichment of the plaza needs the following:
  - Relax or rewrite rule d in both `BuildEnvironment.luau:1097-1104` and `dryrun_environment.luau:640-656`. Keep the 7-stud keep-clear circles and walkability.
  - Either raise `BUDGET` in both files with a recorded rationale (a CLAUDE.md "GDD deviations" entry), or rebalance parts out of CliffTops (484 parts, mostly 1-4-part pines) toward the hub.
  - There is only 1 light and 4 animated slots left. Hub lights or animated banners need either a budget increase or reductions elsewhere (for example the 26 lamp posts).
- Client-side runtime visuals (the HubNpcController / WaterfallVisualController pattern) avoid the Decor budget and the Studio rebuild. They are uncounted by the dry run, however, so they need their own LOD and Low-VFX handling and a MicroProfiler tag.

### Gaps
- No device profiling exists to say whether the 1,300-part Decor budget, or the roughly 2,600 static parts in the map overall, is actually near a phone's limit. The budget appears to be a design choice, not a measurement. — src/shared/Config/Performance.luau:19-20; tools/studio/BuildEnvironment.luau:51

## 6. Weaknesses: why the hub looks plain or uninviting today

### Takeaway
The hub reads as a large empty beige disc with three small, low stalls at one edge. It has no central landmark, no surface variety, no motion or particles, and no market soundscape, and its cool runtime lighting mutes the palette. Several of these weaknesses are enforced by the builder's own rules.

### Cited Findings
1. **An empty plaza by rule.** Rule d confines plaza props to ≤5-stud footprints, ≤12 studs tall, north of z = -14 and within 16 studs of a vendor. The southern ~60% of the disc can hold nothing but the spawn pad. — tools/studio/BuildEnvironment.luau:38-39, 1097-1104; tools/studio/dryrun_environment.luau:640-656. Result: `Decor.Hub` = 7 parts (3 props). — dryrun_environment output
2. **No focal point or landmark.**
   - The tallest hub objects are the vendor signs, at y≈9-10. — tools/studio/BuildGreybox.luau:876
   - The shrine flame tops out near y=8. — tools/studio/BuildGreybox.luau:897-909
   - The amber lantern is 11.35 tall. — tools/studio/BuildEnvironment.luau:740-751
   - The centre has only a flat 10x10 pad and a 0.08-stud-thick compass inlay. — tools/studio/BuildGreybox.luau:801-811; src/client/Controllers/HubNpcController.luau:277-351
   - Neither design source calls for a centrepiece such as a fountain, statue, giant fish trophy, arch or tree.
3. **A flat, uniform surface.**
   - The plaza is one sand colour, 222,204,156, merged into large boxes. — tools/studio/BuildGreybox.luau:118, 455
   - The spawn pad, 204,186,146, is only slightly darker. — tools/studio/BuildGreybox.luau:807
   - There is no paving pattern, border, inlay or material variation, and everything is SmoothPlastic. — tools/studio/BuildGreybox.luau:169; tools/studio/BuildEnvironment.luau:1202
4. **Market buildings pushed off the plaza.** The three colourful huts sit at z≈-57..-59, outside the 40-stud sand disc and behind the vendor row. — tools/studio/BuildEnvironment.luau:1329-1368
   - The vendors themselves are tiny: a 12x12 shrine base, a 10x3 counter and a 9x4 table. — tools/studio/BuildGreybox.luau:893-937
   - The reference shows the buildings as the plaza's frame. — reference/revised map.jpeg
5. **Muted, cool runtime light.**
   - At runtime the Atmosphere is the Clear preset, 199,224,245, cool blue. — src/shared/Config/Weather.luau:93-97; src/client/Controllers/WeatherVisualController.luau:246-253, 321
   - That replaces the builder's golden 250,232,200. — tools/studio/BuildEnvironment.luau:2149-2156
   - OutdoorAmbient is grey-blue, 140,152,168. — src/shared/Config/Weather.luau:88
   - Saturation is only +0.16. — tools/studio/BuildEnvironment.luau:2162
   - No Sky is set. — grep
   - The reference mood is low, golden sunlight. — reference/reel it in.jpeg
6. **Dark-patch history.**
   - The code itself documents the plaza reading "as a dark grey patch". HubNpcController adds a runtime fill light and compass rose to fix it. — src/client/Controllers/HubNpcController.luau:2-4, 275-393
   - BuildEnvironment adds a HubPlazaLantern "to eliminate the dark center plaza patch". — tools/studio/BuildEnvironment.luau:738-740, 1445-1446
   - This is lighting patched over a flat, low-contrast floor rather than a designed lighting scheme.
7. **No hub motion, VFX or audio.**
   - There are no Ambient-tagged hub or market props: no flags, banners, awnings flapping or chimes. — tools/studio/BuildEnvironment.luau:780-827, 1378-1381
   - There are no particles or beams at the shrine or anywhere in the hub. — grep; tools/studio/BuildGreybox.luau:897-909
   - There is no hub ambience loop: only the waterfall, Abyss and ponds have one. — src/client/Controllers/AudioController.luau:198-245
   - Flying birds orbit elsewhere. — tools/studio/BuildEnvironment.luau:2111-2116
8. **Plain signage.**
   - Vendor signs are flat navy boards (28,40,72) with white GothamBlack capitals. There is no iconography, colour coding per vendor, or striped awning. — tools/studio/BuildGreybox.luau:127, 197-225, 876-878
   - Accent colours per vendor exist only in the client billboards. — src/client/Controllers/HubNpcController.luau:133-171
   - There is no "Player Hub" welcome arch or entrance sign. The Hot Springs and every pond get a gate sign. — tools/studio/BuildGreybox.luau:685-701, 1010-1023
9. **Reference features not built:**
   - coloured wayfinding stripes on the boardwalks;
   - shops and vending along the Abyss rim;
   - shrine sparks and a glowing pedestal;
   - piles of gold-trimmed crates at the bait gacha.
   - — reference/revised map.jpeg; reference/world and map.jpeg; contrast tools/studio/BuildGreybox.luau:893-937
10. **Little reason to visit.**
    - Players spawn at their own pond, not the hub. — src/server/Services/TravelService.luau:110-112; reports/Reel It In improvement plan.md:36
    - Captain Reed, the hub's guide, now duplicates Deckhand Wren at the pond. — src/client/Controllers/HubNpcController.luau:5-12
    - The hub is reached by Travel or the waypoint beam. Its first impression on arrival is the view north from `TravelPoints.Hub` (0, 0, 16) across about 40 studs of empty sand to the low stalls. — tools/studio/BuildGreybox.luau:856

### Inferences
- The highest-leverage fixes are the following:
  - (a) A tall central landmark south of the vendor row, visible from the pond spokes; this needs rule d relaxed.
  - (b) Pulling the colourful huts or vendor stalls onto the plaza edge to frame it.
  - (c) Surface variety: paving rings or tiles in 2-3 warm tones with coloured path stripes per pond spoke.
  - (d) Warmer runtime lighting in `Weather.Defs.Clear.visual`, plus a Sky.
  - (e) A small budget of client-side juice: shrine sparks, banners or bunting on the AmbientSway contract, a market ambience loop.
- All of these must stay within (or deliberately raise) the 1,300-part, 40-light and 30-animated budgets, and keep every name contract in section 5 intact.
- Raising the light count is the tightest constraint (39 of 40). Using Neon parts for glow, without PointLights, is the budget-neutral way to add colour at night.

### Gaps
- No screenshot of the current in-game hub was taken: MCP use was excluded. All visual judgements are inferred from builder code and the dry-run counts, not from rendered frames.
- No player data (heatmaps, time at hub, hub travel frequency) exists in the repository to show how often players visit the hub.
