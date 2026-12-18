# Resources and performance budget audit (Reel It In, main @ 926a59c, 2026-12-18)

Scope: audit only. Nothing in the repo or the place was edited, saved or played. Evidence types:
- **VERIFIED (Studio)**: read-only `execute_luau` instance counts in the open place (Studio "Reel it in", placeId 82051242749395, Edit mode, 2026-12-18). No playtest was started (another auditor owns the playtest), so nothing below is a runtime measurement.
- **VERIFIED (code)**: read directly from source, cited as `file:line`.
- **SUSPECTED**: arithmetic estimates built on the verified numbers.
- No measurement was taken on a phone, and no MicroProfiler, SceneAnalysisService, draw call, triangle, memory or network capture exists. CLAUDE.md admits this in many places ("not profiled on a phone" for SLIM/streaming, titles, rod finishes, the 60 detailed fish and pond growth).

Severity scale used in the notes: critical / high / medium / low.

## Q0. Overall: what is over budget, unmeasured, or outdated on a low-end phone?

### Takeaway
Nothing found is critical. The largest risks are four things. Particle load runs about 2 to 4 times over the "~100 particles/s" figure the project uses as its mobile scene cap, but that figure misreads a Roblox per-emitter cap. Streaming is effectively off because the target radius is wider than the whole map, so the 266 SLIM models do nothing. The waterfall emitters are never culled. None of it has been profiled on a device. The engine API usage is mostly current: no deprecated calls were found. The legacy holdouts are the reel input (ContextActionService and UserInputService), Sound-based SFX, TouchEnabled in the compact-layout check, and no Player.Presence gating.

### Cited Findings
Ranked findings (each is detailed under its question below):

| # | Sev | Finding | Number vs budget | Status |
|---|---|---|---|---|
| 1 | high | No device profiling at all: no MicroProfiler capture, no SceneAnalysis draw call or triangle figure, no client memory figure | 0 measurements against the Roblox reference of ~800k tris / ~600 draw calls for 60 fps (Roblox `rbx-scene-analysis` skill guidance) | VERIFIED (absence) |
| 2 | high | Worst-case creature aura particles near a middle pond (desktop) | 36 fish x 33.1/s = ~1,190/s, plus Storm rain 380/s, waterfall 282/s and finishes ~100/s, so ~1,950/s against the persona's PC budget of 2,000 simultaneous particles | SUSPECTED (estimate from VERIFIED rates) |
| 3 | medium | Mobile / Low VFX worst case at your own pond in a Storm | ~200 (pond) + 100 (rain, clipped by the engine) + 60 to 87 (waterfall, if near) + ~40 (finishes) = ~400 to 430/s, about 4x the "~100/s mobile cap" CLAUDE.md uses; that cap is per emitter in the Roblox docs | SUSPECTED |
| 4 | medium | Streaming target radius 512 covers the whole ~480-stud basin, so nothing streams out on normal devices, and the 266 SLIM models never get their stand-ins | radius 512 vs pond centres 116 to 164 studs from the hub | VERIFIED (Studio) + docs |
| 5 | medium | Waterfall emitters always on (only beams are distance-culled) | 13 emitters, 482/s at full quality, 147/s Low VFX, whatever the camera distance | VERIFIED (code + Studio) |
| 6 | medium | StateSync sends the whole profile snapshot on every change | coalesced to 4 Hz max; ~10 to 25 KB a sync (estimate); Roblox lists "sending the player's entire inventory when they purchase an item" as a common mistake | VERIFIED (code) / size SUSPECTED |
| 7 | medium | Reel input on ContextActionService sink + UserInputService.InputBegan; GetLastInputType for prompts | Best practices: Input Action System + PreferredInput | VERIFIED (code) |
| 8 | medium | No `Player.Presence` gating; onboarding starts on PlayerAdded/CharacterAdded | Best practices: start gameplay on Presence == Connected (mobile pre-roll ads) | VERIFIED (grep: 0 uses) |
| 9 | medium | Highlight pool up to 18 live Highlights (Rare+/mutated fish within 140 studs + held fish) | Each Highlight is extra render work; cost unmeasured; the pool's "31 engine limit" comment is stale (docs: 255) | VERIFIED (code) / cost SUSPECTED |
| 10 | medium | 1,508 shadow-casting parts, GlobalShadows on, DepthOfField + Bloom + SunRays post effects | Docs advise CastShadow off on small parts; post effects not tiered for low-end in code | VERIFIED (Studio) |
| 11 | low | Index tab builds one ViewportFrame per species (up to 30 per water tab, ~35 parts each) | unmeasured | VERIFIED (code) / cost SUSPECTED |
| 12 | low | SFX/ambience use legacy `Sound`/`SoundGroup`; music uses the Audio API; music tracks not auditioned | Best practices: Audio API replaces Sound/SoundGroup | VERIFIED (code) |
| 13 | low | DataStore usage is ~2% of standard and up to ~25% of ordered-write budgets | well under budget | VERIFIED (code + docs) |
| 14 | low | Mutation lights stay on under Low VFX (only distance turns them off), unlike FinishFx lights | inconsistency | VERIFIED (code) |
| 15 | low | ModelPreview spin RenderStepped connection is never disconnected | idle per-frame loop | VERIFIED (code) |

### Inferences
- On a low-end phone the game probably holds frame rate in normal play: maps of primitive SmoothPlastic parts, ~2.6k map parts, few lights, no shadowed lights. The dangerous moments are late-game: a pond full of stacked-mutation Epic+ fish, a Storm, and a full server wearing finishes. Those moments are exactly what has never been profiled.
- The project's particle budget language is internally inconsistent. FinishFx correctly cites the doc as "100 particles per second **per emitter** on mobile" (`src/shared/Config/FinishFx.luau:25`). Performance.luau and CLAUDE.md treat ~100/s as a **scene** cap (`src/shared/Config/Performance.luau` MutationAuras comment; CLAUDE.md Ember Grotto row). A budget table with one definition is missing.

### Gaps
- Draw calls, triangles, client memory, network kB/s, frame time: none can be measured without a playtest; not done here by instruction.

## Q1. Creature rigs: part counts and worst-case pond / server load

### Takeaway
The 67 rigs average 34.3 parts (18 to 64). A maxed 12-slot pond of top-tier fish is 600 to 770 parts. Six such ponds plus held fish can add ~5,000 parts on top of the 2,624-part map. The hide LOD barely hides anything on desktop because every pond edge is within 330 studs of every other pond.

### Cited Findings
- VERIFIED (Studio): `ReplicatedStorage.Assets.Creatures` = 67 models, 2,301 BaseParts (avg 34.3), 330 Neon parts, 530 Motor6D, 1,704 WeldConstraint, 67 Attachments, 1 light (AbyssalAngler), 0 MeshParts, 0 emitters.
- VERIFIED (Studio) per-species part counts, top 10: AbyssalAngler 64 (1 PointLight), ThousandYearSalamander 58 (20 neon), BenthicHydra 51, CelestialLeviathan 50 (25 neon), AuraFarmer 50, MonsoonSawshark 50, JugglingSnapper 49, SunforgeCoelacanth 46, SideEyeScorchsole 44, ElderbarkPike / MaelstromKraken 43. Bottom: RiverMinnow 18, PelicanGulper 20, CandystripeGoby 20, SulfurSprat / SilverstreakShiner / PebbleDarter 23. This matches CLAUDE.md's "20-58 parts" for the generated rigs plus the 64-part hand-built Angler.
- VERIFIED (code): max slots = `MaxGoldSlots 8 + 4` Robux = 12 (`src/shared/Config/PondConfig.luau:59,101`); backpack cap 30 (`PondConfig.luau:54`).
- VERIFIED (code): per creature at most 3 mutation auras, 2 emitters each, stack rate scale 1 / 0.7 / 0.55 (`src/shared/Config/Performance.luau` `MutationAuras`); one MutationLight per creature (`src/client/Visual/CreatureModel.luau` applyMutations, "One MutationLight per creature"); Epic+ rarities add a 2-emitter rarity aura (mist 5/s + glints 5/s) on top (`CreatureModel.luau` ~line 365-395; `Rarities.luau` `hasAura = true` for Epic and above).
- VERIFIED (Studio): pond water centres Pond1 (116,-116), Pond2 (164,0), Pond3 (116,116), Pond4-6 mirrored; adjacent ponds 126 studs apart, same-side ends 232, opposite 303 to 328.
- VERIFIED (code): LOD distances, measured camera to pond bounding-sphere edge: Near 70, Mid 150 (joints 15 Hz), Far 260 (path 10 Hz), Frozen 320, Hide 330 x max(1, length/2), AuraDistance 120 (Low VFX 45), HighlightDistance 140; low-end multiplies all by 0.75 (`src/shared/Config/Performance.luau` `Creature`, `LowEnd.DistanceScale`).
- Per-model part count guidance: the Roblox docs warn that "too many parts in a Model could cause rebuilds more often" for FastCluster models — [Roblox: Improve performance](https://create.roblox.com/docs/performance-optimization/improve.md).
- Reference point: "~800k triangles and ~600 draw calls is roughly the range where most devices can maintain 60fps"; each instance ~0.5 KB of memory (Roblox Studio MCP skill `rbx-scene-analysis`, loaded 2026-12-18; no public URL).

### Inferences
- SUSPECTED worst pond: 12 x 64 = 768 parts (12 Anglers); a realistic late-game pond of Legendary/Mythic/Secret fish is ~12 x 45 to 50 = 540 to 600 parts.
- SUSPECTED worst server, everything visible to one client: 6 ponds x 768 = 4,608 creature parts, plus 6 held fish (<= 64 each, <= 384), plus 6 rods (~35 parts each from 210 parts / 6 rods, or ~31 for finishes) and 6 avatars. That is ~5,200 extra parts, about 3x the 2,624 map parts, so ~7,800 to 8,000 BaseParts in Workspace.
- SUSPECTED: Hide LOD rarely triggers on desktop. With a bounding radius of ~43 to 50 studs, the farthest pond edge from any pond is ~255 to 285 studs, under the 330 hide distance, so a client keeps every fish of every pond parented. On low-end (330 x 0.75 = 247.5) only the opposite-side ponds' small fish hide.
- SUSPECTED joint work: Near tier = 12 fish x ~8 Motor6D writes per frame for the camera's own pond; adjacent ponds (edges ~76 to 83 studs away) sit in Mid at 15 Hz. That is manageable, but it is tagged `RII.CreatureJoints` and has never been captured.
- Creature parts count against the persona's "every asset needs LOD0-LOD3" rule. Here LOD is behavioural only (animation rate, aura off, hide); there is no geometry LOD (no reduced rig), and the rigs are Parts, not meshes, so RenderFidelity does not apply.

### Gaps
- Per-rarity part averages, triangle cost of a 64-part rig, and draw calls per pond need SceneAnalysisService in a playtest.
- How often a real late-game pond reaches 12 Epic+ multi-mutation fish (`economy.luau` says 3+ stacks are 0 to 7.3% of catches depending on conditions; not converted to a pond-state distribution).

## Q2. Particles and lights near a player in a full 6-player server

### Takeaway
At full quality, near a middle pond in a Storm, ~1,950 particles/s is the worst case. Low VFX / low-end brings this to ~400 to 430/s. Single emitters stay under the mobile per-emitter cap of 100/s except rain (380/s, which the engine clips on mobile). Static lights (48, none shadowed) are modest. Dynamic lights (up to ~36 creature lights + rods + finishes) and 18 Highlights are unmeasured.

### Cited Findings
- Official cap: "A single particle emitter can create up to 400 particles per second (100 per second on mobile)" and "Particle count can impact performance due to overdraw" — [Roblox: Particle emitters](https://create.roblox.com/docs/effects/particle-emitters.md). The same page: "mobile devices have much lower limits than desktops" for large rain.
- The 100/s figure is per emitter, not per scene. FinishFx quotes it correctly (`src/shared/Config/FinishFx.luau:25`); CLAUDE.md ("22 particles/s (mobile cap ~100/s)") and the Performance.luau MutationAuras comment ("against the ~100/s mobile scene cap") use it as a scene cap.
- Persona budget: "Max simultaneous particles on screen: 500 (mobile) / 2000 (PC)" (`.agents/game-development/technical-artist.md:74`).
- Docs: "property changes to ParticleEmitters can have a dramatic impact on performance" — [Roblox: Improve performance](https://create.roblox.com/docs/performance-optimization/improve.md). `CreatureModel.SetEffects` only writes Rate/Enabled on change (`src/client/Visual/CreatureModel.luau:575-590`), which follows that advice.
- DevForum, non-staff and unsourced: off-screen emitters "still emit" and "there's no particle culling in roblox" — [DevForum: Do offscreen particles affect performance?](https://devforum.roblox.com/t/do-offscreen-particles-affect-performance/1996195). Weak evidence.

Emitter inventory (VERIFIED code rates; lifetimes in brackets):
- Creature mutation auras: Storm-Charged arcs 9 + sparks 5; others smoke 7, motes 7, spores 8, glow 4, glints 6, gleam 6 (`CreatureModel.luau:131-335`), each <= 14/s per aura; a 3-aura stack is <= 23.1/s (`Performance.luau` MutationAuras). The Epic+ rarity aura adds mist 5 [0.9-1.5 s] + glints 5 [0.55-1.0 s] (`CreatureModel.luau` ~371-393). So **~33.1/s for an Epic+ fish with 3 mutations**.
- Rain: one emitter, Rain 180/s, Storm 380/s (`src/shared/Config/Weather.luau:131,162`), lifetime 0.75-1.05 s (`Weather.luau:58-59`), x0.5 under Low VFX (`WeatherVisualController.luau:46`, `Performance.Particles.LowVfxRateScale`).
- Waterfalls (`src/client/Controllers/WaterfallVisualController.luau`): Falls cascade 44/s x 3 Cascade parts, Falls foam 26 + 24 x 3 Foam parts, Abyss waterfall 34 x 3, Abyss foam 22 x 3, Abyss energy 18 + 14 x 1 (lines 457-631). Part counts VERIFIED (Studio): `TheFalls` Cascade x3 / Foam x3, `Abyss` Waterfall x3 / Foam x3 / Water x1. Total **482/s** at full quality (Falls 282, Abyss 200); Low VFX scale 0.32 with a floor of 2 gives **~147/s**. Emitters are not distance-gated: `ANIMATE_MAX_DISTANCE = 420` gates beam animation only (`:73`, `:786-790`).
- Ember Grotto: 6 emitters, combined Rate 22, 7 PointLights, 126 parts — VERIFIED (Studio), matching CLAUDE.md.
- Rod finishes: <= 25/s per player cap, busiest Ember Forge 16.5/s (`FinishFx.luau:438` and header comment); Low VFX hides other players' auras and halves rates (`src/client/Visual/FinishFx.luau:100,353,417`).
- Titles: 2D frames in a BillboardGui, at most 7 per tag, 42 in a full server (`src/shared/Config/Titles.luau:46-50`): not world particles.
- Static lights VERIFIED (Studio): Workspace has 48 lights, all PointLight, **0 with Shadows**: Map.Decor 39 (Lights folder 27, Abyss 6, Market 3, Ponds 3), EmberGrotto 7, Abyss 1, Vendors 1. Ranges: 26 studs x26, 14 x6, 16-24 x8, 32-60 x6.
- Dynamic lights VERIFIED (code): 1 MutationLight per mutated fish with a light colour (Bioluminescent, Storm-Charged, Void-Touched, Golden; `Mutations.luau:114,132,150`, `CreatureModel.luau:351`); AbyssalAngler has 1 authored light; rods 3 lights over 6 models and finishes 4 over 4 (Studio). Creature lights are toggled only by distance (`CreatureModel.SetEffects`), not by Low VFX, while FinishFx turns its lights off under Low VFX (`FinishFx.luau:353`).
- Highlights: pool capped at 18 (`src/client/Visual/HighlightPool.luau` `MAX_HIGHLIGHTS = 18`), whose header claims "Roblox's 31-Highlight engine limit". The docs now say "Studio only displays 255 simultaneous Highlight instances on the client" — [Roblox: Highlight](https://create.roblox.com/docs/reference/engine/classes/Highlight.md).
- Docs on lights/shadows: "Excessive shadow casting… maps that contain a high number and density of light objects that cast shadows (or… small parts influenced by shadows) can have performance issues"; "Use the BasePart.CastShadow property to disable shadow casting on small parts"; "Use fewer light instances" — [Roblox: Improve performance](https://create.roblox.com/docs/performance-optimization/improve.md).
- VERIFIED (Studio): 1,508 of 2,624 Workspace parts have CastShadow = true (Map.Terrain folder 782 of 823, incl. 164 boardwalk planks; Decor 418 of 1,269); `Lighting.GlobalShadows = true`; Lighting holds Sky, SunRays, Atmosphere, Bloom, **DepthOfField**, ColorCorrection. `Lighting.Technology` was not readable from plugin context.

### Inferences
- SUSPECTED, desktop worst case (Storm, camera at Pond2 or Pond5 whose two neighbours' edges are ~76 to 83 studs away, within AuraDistance 120): 3 ponds x 12 fish x 33.1/s = **~1,192/s** creature auras, + 380 rain + 282 Falls (if in view) + ~99 (6 x 16.5 finishes) = **~1,950/s**. Alive particles are roughly rate x ~0.9 s mean life, so ~1,750 alive, just under the persona's 2,000 PC cap, all transparent, with overdraw in the pond.
- SUSPECTED, low-end worst case (own pond full, Storm, Low VFX): AuraDistanceLowVfx 45 x 0.75 = 33.75 studs, so only the own pond: 12 x 33.1 x 0.5 = **~199/s** across up to 96 emitters, + rain min(190, 100 engine cap) = **100/s**, + own finish ~8/s + other players' rod particles (rod only, halved) ~30/s, + waterfall 60 to 87/s if near = **~340 to 430/s**. Alive ~300 to 390: under the persona's 500 mobile cap, but ~4x the project's own "~100/s" framing.
- The single biggest always-on source is the waterfall set, 482/s at full quality, which never turns off with distance. Whether the engine skips off-screen emitters is unverified (forum only).
- Storm rain at 380/s (190/s Low VFX) exceeds the mobile per-emitter cap of 100/s, so on phones the visible density is set by the engine clamp, not by the config. The Low VFX halving does nothing there.
- SUSPECTED dynamic lights at night near a middle pond, desktop: up to 36 creature lights (3 ponds) + 6 held-fish lights + up to ~12 rod/finish lights + ~10 decor lamps in range, so **~60 non-shadow PointLights** plus 18 Highlights. Unmeasured; the light grid (`LightGridCPU`) and `computeLightingPerform` scopes would show it.
- 782 ground/boardwalk slabs casting shadows onto each other is the type of "small parts influenced by shadows" the docs flag. The engine disables shadows below quality level 4 anyway, so this costs mid/high-quality devices only.
- DepthOfField is a full-screen post pass; no code path turns post effects down for low-end (`Performance.LowEnd` has no post-effect flag). SUSPECTED cost on phones; unmeasured.

### Gaps
- Real on-screen particle count, overdraw, and GPU time: needs a playtest with the MicroProfiler (`Perform/Scene/UpdateView` covers particle updates per the docs) and the Device Simulator.
- Whether Roblox culls or skips simulation for off-screen or distant ParticleEmitters: no official source found.
- Lighting.Technology (Voxel / ShadowMap / Future) could not be read; it changes the light cost a lot.
- Highlight render cost: no official per-Highlight cost figure found.

## Q3. Map, streaming settings, Persistent/Atomic/SLIM usage

### Takeaway
The map is small and cheap: 2,624 anchored primitive parts, no meshes, unions or decals. Persistent models are tiny (99 parts), which fits the docs. But the 512-stud target radius covers the whole basin, so instance streaming and the 266 SLIM models give almost no runtime benefit except under memory pressure. ReplicatedStorage.Assets (5,738 instances) downloads to every client regardless.

### Cited Findings
- VERIFIED (Studio) Workspace: 3,144 instances, 2,624 BaseParts (all anchored), 0 MeshParts, 0 Unions, 0 Decals/Textures, 98 Neon, 82 semi-transparent, 395 Models, 6 ParticleEmitters, 48 lights, 0 Beams/Trails/Sounds in the saved place (client VFX are created at runtime). Materials: SmoothPlastic 2,453, Neon 98, Basalt 68, CrackedLava 3, Slate 1.
- VERIFIED (Studio) Map breakdown (parts): Terrain folder 823 (Grass 331, Soil 199, Boardwalk 164, RiverBed 41, Water 41, PondRim 26, Sand 21), Decor 1,269 (CliffTops 476, Forest 265, CliffFaces 121, Lights 82, Abyss 64, Market 57, Riverside 54, Lagoon 46, Ponds 35, Wildlife 32, Npcs 30, Hub 7), Cliffs 132, EmberGrotto 126, Railings 100, Ponds 90 (15 each), Abyss 41, Vendors 32, FishingZones 5, TravelPoints 4. GreyboxVersion = 6. Workspace.Terrain has no voxel terrain children.
- VERIFIED (Studio) streaming: StreamingEnabled true, StreamingTargetRadius 512, StreamingMinRadius 64, StreamOutBehavior Opportunistic, StreamingIntegrityMode PauseOutsideLoadedArea. `ModelStreamingBehavior` could not be read from plugin context (error), so Improved vs Legacy is unverified; `tools/studio/ApplyStreaming.luau` sets it only inside `pcall` and its own comment says it cannot be set from Edit-mode Luau.
- VERIFIED (Studio) model modes: Persistent 8 models (6 ponds + FishingZones + TravelPoints) = 99 parts; Atomic 33 models = 258 parts; Default 354. `LevelOfDetail = SLIM` on 266 models (Automatic 129), set by `ApplyStreaming.luau` on CliffTops / CliffFaces / Forest models.
- `ApplyStreaming.luau` header: the 512 radius "covers the ~480-stud basin from any point, so in practice only low-memory devices stream anything out".
- Docs on Persistent: "Persistent models are intended for very rare circumstances, such as when a small number of parts must always be present on clients… overuse may negatively impact performance" — [Roblox: Instance streaming](https://create.roblox.com/docs/workspace/streaming.md).
- Docs on SLIM: requires StreamingEnabled, a place saved to Roblox, and "Team Create must be enabled for the game" — [Roblox: SLIM](https://create.roblox.com/docs/workspace/streaming/slim.md). The best-practices tool (2026-12-15) describes SLIM as stand-ins "for models… that have streamed out", flags it **BETA**, and says "If it has no effect in a playtest, tell the user it needs the beta" (Roblox Studio MCP `get_best_practices`).
- Docs: set world models to SLIM "to render optimized lightweight SLIM meshes for models as distance from the camera increases" — [Roblox: Improve performance](https://create.roblox.com/docs/performance-optimization/improve.md).
- VERIFIED (Studio) ReplicatedStorage.Assets: 5,738 instances (2,817 parts, 2,186 welds, 540 Motor6D, 91 models: 67 creatures, 6 rods, 13 baits, 4 rod finishes, 1 prop). ReplicatedStorage is outside Workspace streaming, so every client receives it at join.
- Roblox guidance: ~0.5 KB of memory per instance (Studio MCP skill `rbx-scene-analysis`).

### Inferences
- Persistent use is correct and small: 99 parts, well inside the docs' "small number of parts" intent. No finding.
- SUSPECTED medium: SLIM is effectively inert. With a 512-stud target radius over a ~480-stud map nothing is streamed out on normal devices, so the 266 SLIM models render as full parts. SLIM stand-ins only appear on low-memory devices after Opportunistic stream-out. Whether SLIM is even active also depends on Team Create (unverified) and the beta.
- SUSPECTED low: join payload is the whole Workspace (~3.1k instances, ~1.6 MB) plus Assets (~5.7k, ~2.9 MB at 0.5 KB each). That is small by Roblox standards; the skill only flags counts near 50k+.
- 266 SLIM models on Decor plus the AmbientController moving Atomic Decor are correctly separated: animated models are Atomic, not SLIM (`ApplyStreaming.luau` decor loop). That matches the best-practice "skip models with… runtime changes".

### Gaps
- `ModelStreamingBehavior` and Team Create status could not be read.
- Whether SLIM stand-ins render at all in this place needs a playtest on a low-memory device or a lowered radius test (not done; audit-only).

## Q4. Client per-frame and polling loops

### Takeaway
Ten per-frame connections are always connected, plus the camera bind. Most are distance- or state-gated inside, and every one carries a MicroProfiler tag, which is good practice. Several still run with nothing to do: FishingVisual and HoldVisual iterate all players every frame; HubNpc updates its plaza light every frame before its distance check; Waterfall animates beams within 420 studs, which covers the whole basin; ModelPreview's spin loop never disconnects. None is measured.

### Cited Findings
Always-connected per-frame loops (VERIFIED code):
- `AmbientController.luau:425` PreRender: `updateNightLights()` then movers (<= 30 models per frame, 450 studs; low-end 14 at 20 Hz, 220 studs — `Performance.Ambient`).
- `CastPoseController.luau:503` PreSimulation: every player within 110 studs (CLAUDE.md "Cast/reel body pose").
- `FishingVisualController.luau:951` PreSimulation: loops `Players:GetPlayers()` every frame and reads `RodId` / `RodSkin` attributes per player, building or updating rods, lines and bobbers. Others are hidden beyond 220 studs (`Performance.Fishing.RemoteDistance`).
- `HoldVisualController.luau:488` PreSimulation: loops all players every frame, reads `HeldSpecies` / `HeldWeight` / `HeldSeq`.
- `HubNpcController.luau:1139` PreRender: `updatePlazaFillLight()` runs before the `ANIMATE_DISTANCE` early return (`:1104-1121`).
- `PondVisualController.luau:1577` PreSimulation (`updateSwim`, LOD tiers) plus a 0.15 s ambient loop (`:1587`) for gold popups, starfall and ripples.
- `WaterfallVisualController.luau:907` PreSimulation: beam curve/transparency animation within `ANIMATE_MAX_DISTANCE = 420` (`:73`); plus a ripple loop every 0.28 s (0.65 s Low VFX), `:827`.
- `WaypointController.luau:391` PreRender: early-outs when the guide is disabled (`:247`).
- `WeatherVisualController.luau:343` PreRender: `updateRainPosition` returns early when the rain rate is 0 (`:312`).
- `CameraController.luau:237` BindToRenderStep at Camera + 1.

Connected only while needed (VERIFIED code):
- `TitleTag.luau:207` Heartbeat, throttled to 20 Hz (`Titles.Fx.UpdateHz`), disconnects when no tags remain.
- `Kit.luau:950` prismatic-rim Heartbeat, disconnects when no Mythic/Secret rims remain; frozen under Reduced Motion.
- `ReelController.luau:961` RenderStepped only while reeling; `GachaRevealController.luau:2108` while the reveal is open.
- `ModelPreview.luau:112` RenderStepped spin loop: created on first spinner and **never disconnected**; it runs an empty loop afterwards.

Polling loops: HUDController 0.5 s and 1 s (`:4146`, `:4153`) and 20 s (`:2466`), LeaderboardController 1 s (`:839`), SidebarController goal refresh and 30 s (`:1391`, `:1401`), SocialController (`:480`), LiveEventController (`:273`), GrottoController at `Grotto.PollSeconds` (5 Hz per CLAUDE.md) (`:243`), TitleController check (`:172`), ClientState 1 s until the first snapshot.
- Every per-frame system has a `debug.profilebegin` scope listed in `Performance.ProfilerTags` (`Performance.luau`), which the Roblox profiling guidance relies on: manual scopes show by name, automatic ones only as "$Script" (Studio MCP skill `rbx-perf-profiling`).
- Docs: "Gameplay loops on Heartbeat or RenderStepped" are listed among what Server Authority replaces (Roblox Studio MCP `get_best_practices`); here the loops are cosmetic client loops, which that guidance says belong in RenderStepped.

### Inferences
- SUSPECTED low: the waterfall's 420-stud gate is larger than any distance inside the ~480-stud basin from a typical play spot, so the beams animate essentially always.
- SUSPECTED low: FishingVisual and HoldVisual do 6-player attribute reads per frame even when no one is fishing or holding: negligible CPU, but always on.
- With 10 always-on per-frame callbacks, frame cost depends mainly on PondSwim (up to 36 fish in Near/Mid). That is the scope to capture first.

### Gaps
- No per-scope timing exists. Capture `RII.*` with LibMP on a low-end device preset to rank them.

## Q5. Network: attribute churn and StateSync / PondSync payloads

### Takeaway
Replication is modest. The only steady churn is the `Gold` attribute at 1 Hz per player. StateSync is coalesced (at most 4 Hz) but always sends the full snapshot (entire creature map, discovered map, Index view, quests, store, prestige), which the Roblox docs name as a common mistake. Its byte size is unmeasured.

### Cited Findings
- VERIFIED (code): `DataService.AddGold` sets the `Gold` Player attribute without marking a sync (`src/server/Services/DataService.luau:640-655`); PondService grants income every second for every player (`src/server/Services/PondService.luau:870-881`). With 6 players that is 6 attribute changes per second replicated to every client.
- VERIFIED (code): other Player attributes change on events only: Held* (show-off and catch), FishingState, RodId/RodSkin, BaitId, RideAlong* (60 s windows), Coop* (1 Hz check `Social.StormSummon.CheckSeconds = 1`, written only on change), Friend/Party (15 s refresh `Social.luau:31`). Workspace Weather*, LiveEvent* re-resolved every 5 s (`LiveEvents.luau:89`; attributes replicate only on change).
- VERIFIED (code): StateSync loop every `SYNC_INTERVAL = 0.25` s, fires only for dirty sessions (`DataService.luau:52,788-799`). `buildSnapshot` sends `creatures` (whole map), `pond`, `rods`, `baits`, `pity`, `crate`, `stats`, `discovered`, `settings`, plus extensions: PondService (incomePerSlot …), QuestService, DailyRewardService, IndexService (per-species Index view), PrestigeService, MonetizationService store (`DataService.luau:530-551`; `src/shared/Types.luau:316-352`).
- VERIFIED (code): MarkDirty call sites: PondService 8, MonetizationService 7, PrestigeService 6, FishingService 5, GachaService 5, IndexService 4, QuestService 4, ReferralService 3, DataService 3, DevService 3, DailyRewardService 1. Periodic ones are throttled: the EarnGold daily quest resyncs only on 2% steps (`QuestService.luau:174-182`); Prestige marks dirty only when the pending Pearl count changes (`PrestigeService.luau:333-340`, 5 s check).
- VERIFIED (code): PondSync goes to all clients only on recompute (`PondService.luau:195`): <= 12 fish x {slot, uid, speciesId, weight, mutation, mutations, colossal, goldPerSec} (`:124-153`).
- Docs: "Excessive remote traffic… Dispatching more data than is required. For example, sending the player's entire inventory when they purchase an item rather than just details of the item purchased" — [Roblox: Improve performance](https://create.roblox.com/docs/performance-optimization/improve.md).
- Docs on Server Authority: not used. The game has no competitive physics; the reel minigame result is validated server-side (CLAUDE.md) — [Roblox: Server authority](https://create.roblox.com/docs/projects/server-authority.md) (via `get_best_practices`).

### Inferences
- SUSPECTED snapshot size: creatures <= ~46 entries (30 backpack + 12 pond + 3 keepsakes + 1 overflow) x ~150-200 B = ~7-9 KB; Index view 67 species x ~80-120 B = ~5-8 KB; discovered/seen ~1.5 KB; quests/store/prestige/daily ~2-4 KB. Total **~15-25 KB per StateSync**. At one sync per catch (~10-20 s) that is ~1-2 KB/s per player on average. The ceiling, a sync every 0.25 s during rapid actions such as bulk sell or gacha, is ~60-100 KB/s for that player.
- SUSPECTED medium: moving to delta events (or splitting rarely changing parts such as the Index view and store out of the per-catch sync) would cut most of this. Severity stays medium because the 4 Hz coalescing bounds it.

### Gaps
- Actual serialized size of a late-game snapshot and real kB/s per player (Developer Console Network tab / `Stats` in a playtest). Not measured.

## Q6. DataStore budget: profile size, autosave, request budgets, leaderboards

### Takeaway
Persistence uses well under 5% of the standard DataStore budget and at most ~25% of the ordered-write budget in a full server. The profile is an estimated ~20-35 KB against a 4 MB per-key limit. The audit brief's "60 + numPlayers x 10" budget is outdated: current docs give 60 + numPlayers x 40 for standard reads and writes, and 30 + numPlayers x 5 for ordered writes.

### Cited Findings
- Current limits: Standard Read (GetAsync / UpdateAsync) 60 + numPlayers x 40 per minute; Standard Write (SetAsync / IncrementAsync / UpdateAsync) 60 + numPlayers x 40; Ordered Read (GetAsync / BatchGetAsync / UpdateAsync) 60 + numPlayers x 40; **Ordered Write 30 + numPlayers x 5**; **Ordered List (GetSortedAsync) 5 + numPlayers x 2**; value size **4,194,304 bytes per key** — [Roblox: Data store error codes and limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits.md).
- VERIFIED (code): one key per player, `"u_" .. player.UserId` (`DataService.luau:427`); session lock through `UpdateAsync` with a 15-minute stale timeout (`:48`, `:430-460`); retries with `2^attempt` backoff, 6 s on a foreign lock (`:473`, `:524`); autosave when 90 s have passed since the last save, checked every 10 s (`:49`, `:801-812`); BindToClose waits up to 25 s (`:815-826`). Keys by UserId match the best-practice "User IDs in data store keys for automated RTBF" (Roblox Studio MCP `get_best_practices` index).
- VERIFIED (code): LeaderboardService refreshes every 90 s (`LeaderboardService.luau:52`). Per refresh it does 3 `GetSortedAsync` calls (one per board) and, for each player marked dirty, up to 3 `SetAsync` calls (only when the encoded score grew, `:238-259`, `:294-310`), plus one flush on leave (`:537`). Friends board: `GetFriendsWhoPlayedAsync` + one `BatchGetAsync` per board (<= 100 keys, `:61`, `:375`, `:412`).
- Other stores: NotificationService daily log (UpdateAsync) and queue (SetAsync / RemoveAsync; sending is off by config), ReferralService pending store (UpdateAsync on referral events only) (`NotificationService.luau:143-261`, `ReferralService.luau:155,203`).
- Persona: "Never save data more frequently than once per 6 seconds per key" (`.agents/game-development/roblox-studio/roblox-systems-scripter.md:47`). Autosave at 90 s complies.
- VERIFIED (code) profile shape: `creatures` map, `indexStats` per species {count, bestWeight, mutations map, colossal}, `discovered`, `seen`, `claimedIndexRewards`, `titles`, quests, daily, prestige, cosmetics, club, merchant, crate, settings, purchases (`src/shared/Types.luau:100-105, 269-314`).
- Best practice for leaderboards: write one integer score per player to an OrderedDataStore keyed `tostring(UserId)` "for every player, with a default on join"; APIs listed are `UpdateAsync` / `IncrementAsync` (Roblox Studio MCP `get_best_practices`, Friends/Global leaderboards). The code keys by `tostring(userId)` but writes with `SetAsync`, only for scores > 0 (`LeaderboardService.luau:248-251`). The Creator Hub registration of `TotalGold_v1` is still listed as not done (CLAUDE.md "Not built yet").

### Inferences
- SUSPECTED budget use with 6 players: standard UpdateAsync ~4/min autosave (6 players / 1.5 min) + joins/leaves, against 300/min read and 300/min write, so **~1-3%**. Ordered writes: worst case 3 boards x 6 players per 90 s = 12/min + leave flushes, against 60/min, so **<= ~25%**. GetSortedAsync 2/min against 17/min, ~12%.
- SUSPECTED profile size: creatures ~46 x ~180 B = ~8 KB; indexStats 67 x ~120 B = ~8 KB; discovered + seen + claimed ~4 KB; the rest ~3-6 KB. Total **~20-35 KB**, under 1% of 4 MB. Growth is bounded by the 30 backpack cap and the 67 species; `purchases` is the only append-only list found (its growth with Robux purchases is unbounded but tiny per entry).
- Low: leaderboard `SetAsync` without a default row means players with a 0 score never appear (cosmetic) and diverges from the recommended `UpdateAsync` / `IncrementAsync` pattern; not a budget risk.

### Gaps
- Real serialized profile size of a late-game save (could be measured with `HttpService:JSONEncode` length in a playtest).
- Throughput limits per key (bytes per minute) were not looked up.

## Q7. Audio: simultaneous sounds, assets, legacy vs Audio API

### Takeaway
Music runs on the Audio API (AudioPlayer, AudioFader, Wire, AudioDeviceOutput). All SFX and ambience still use legacy `Sound` and `SoundGroup`. Simultaneous voices are capped at 16 one-shots plus a handful of beds. CLAUDE.md says the music tracks have not been auditioned, and audio memory is unmeasured.

### Cited Findings
- VERIFIED (code): `Instance.new` counts in `src/`: Sound x6 and SoundGroup x2 (all in `src/client/Controllers/AudioController.luau:99,113,158,505,578,672,734,810`); AudioPlayer x1, AudioFader x1, AudioDeviceOutput x1, Wire x2 (music bus).
- VERIFIED (code): `Audio.VoiceBudget.maxOneShots = 16` simultaneous one-shots, 6 s force-clean (`src/shared/Config/Audio.luau:55-60`); the eviction loop is at `AudioController.luau:648`. Beds: 2 time-of-day beds, up to 3 zone beds (FreshwaterRiver, FreshwaterLagoon, ThermalGrotto), rain ambience, and music (CLAUDE.md Contracts "Ambience beds", "SoundService.Music").
- VERIFIED (code): 49 `rbxassetid://` references in `Audio.luau`, 7 ids reused across entries; music picks are "Found with Studio MCP search_asset on 2026-12-11; not yet heard" plus 2026-12-15 additions "not yet auditioned" (`Audio.luau:116-119`); a sting is noted as "description not returned by the search; audition" (`:402`).
- VERIFIED (Studio): the saved place has 0 SoundService descendants and 0 Sounds in Workspace; all audio is created at runtime.
- Best practice: "Audio API: AudioPlayer, AudioEmitter, AudioListener, Wire; replaces Sound, SoundGroup and SoundEffect" (Roblox Studio MCP `get_best_practices`, 2026-12-15 index).

### Inferences
- SUSPECTED peak: ~16 one-shots + 2 + 3 + 1 beds + 1 music player is ~23 concurrent voices. Acceptable on phones in general; unmeasured.
- Low: a mixed graph (Audio API music, legacy SFX) means two mixing systems; the zone reverb (`AudioController.SetZoneReverb`, CLAUDE.md Grotto row) can only reach whichever system it was built on.

### Gaps
- Audio memory per asset (`SceneAnalysisService:GetAudioMemoryAsync()` needs play mode).
- Whether every asset id is still available and licensed (not checked; music is unauditioned by the project's own note).

## Q8. Roblox best practices and deprecated APIs

### Takeaway
No deprecated globals or APIs are used anywhere in `src/`. Party API, AnimationConstraint support, UserId keys, OrderedDataStore boards and SLIM follow current guidance. The gaps are: gameplay input still on ContextActionService and UserInputService (Input Action System adopted only for the modal Back button), TouchEnabled and GetLastInputType decisions, no Player.Presence gating, Sound-based SFX, and the stale Highlight-limit comment.

### Cited Findings
- VERIFIED (grep, 0 hits in `src/`): `wait(`, `spawn(`, `delay(`, `:connect(`, `TeleportPartyAsync`, `SetNetworkOwner`, `BodyVelocity` / `BodyGyro` / `BodyPosition`, `Ray.new`, `FindPartOnRay`, `tick()`, `:Remove()`, `GetMouse`, `LoadAnimation`, `loadstring`.
- Input — best practice: "Input Action System (InputContext, InputAction); replaces ContextActionService:BindAction(), UserInputService.InputBegan for gameplay actions", and "UserInputService.PreferredInput… instead of guessing from TouchEnabled or the last input type… Don't pick UI from TouchEnabled, KeyboardEnabled or LastInputTypeChanged" (Roblox Studio MCP `get_best_practices`; docs [Roblox: Input](https://create.roblox.com/docs/input.md)).
  - VERIFIED (code): reel hold/sink uses `ContextActionService:BindActionAtPriority` (`ReelController.luau:866`, `GachaRevealController.luau:2092`) and `UserInputService.InputBegan` (`ReelController.luau:2255`, `HUDController.luau:4099`, `LeaderboardController.luau:815`, `SidebarController.luau:1415`, `GachaRevealController.luau:2364`); gamepad prompt choice via `GetLastInputType()` (`ReelController.luau:715,1136`; `GachaRevealController.luau:609`).
  - VERIFIED (code): partial adoption: `Modal.luau:162-180` creates an `InputContext` / `InputAction` / `InputBinding` for ButtonB, and `Kit.PreferredInput()` wraps `UserInputService.PreferredInput` (`Kit.luau:570-580`).
  - VERIFIED (code): `Kit.IsCompact()` (the phone layout switch) uses `UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled` (`Kit.luau:539`), so the layout is picked from TouchEnabled.
- Player.Presence — best practice: "start gameplay once player.Presence == Enum.PlayerPresence.Connected" because mobile pre-roll ads make PlayerAdded fire before the player can play (Roblox Studio MCP `get_best_practices`; [Roblox: Player](https://create.roblox.com/docs/reference/engine/classes/Player.md)). VERIFIED (grep): no `Presence` reference in `src/`. Profiles load on `PlayerAdded` (`DataService.luau:777`) and spawning/travel on `CharacterAdded` (`TravelService.luau:195-220`). The onboarding target "spawn-to-first-catch under 60 s" (CLAUDE.md, Guide presence row) is measured from that point.
- Audio API vs Sound: see Q7 (legacy SFX).
- AnimationConstraint joints — best practice "Avatar Joint Upgrade (AnimationConstraint joints); replaces Motor6D C0/C1 joint edits, IsA("Motor6D") checks". VERIFIED: 7 `AnimationConstraint` references; CastPoseController handles both (CLAUDE.md: "code that poses character limbs must accept both").
- Party API — VERIFIED: `PartyId` x9 and `SocialService:GetPlayersByPartyId` x2; no `TeleportPartyAsync`. Compliant.
- TextService filtering — VERIFIED (grep): no `FilterStringAsync`. Displayed names are Roblox DisplayNames and fixed config titles; no player-authored broadcast text path was found by grep (TextBox content was not exhaustively traced). SUSPECTED compliant.
- OrderedDataStore leaderboards keyed by UserId — compliant (Q6); Creator Hub registration pending.
- Data store keys by UserId — compliant (`DataService.luau:427`).
- SLIM — used on 266 static models (correct target per guidance) but inert at this radius (Q3); BETA, requires Team Create.
- Server Authority — not used; not needed for this game's non-physics core loop (the server validates reel timing).
- Highlight — `HighlightPool.luau` header says "Roblox's 31-Highlight engine limit"; docs: 255 simultaneous Highlights — [Roblox: Highlight](https://create.roblox.com/docs/reference/engine/classes/Highlight.md). The cap of 18 is conservative; only the comment is stale.
- Engine-version caveat: `Workspace.ModelStreamingBehavior`, `Workspace.AvatarUnificationMode`, `Workspace.SignalBehavior` and `Lighting.Technology` were not readable from the MCP plugin context in this Studio build; the corresponding settings are unverified.

### Inferences
- Medium: the reel minigame is the core loop and the one place where hybrid devices (touch laptops, phones with controllers) could mis-prompt (GetLastInputType) or mis-layout (TouchEnabled in IsCompact). Moving the reel to an InputContext would also put it in the right place if Server Authority is ever adopted.
- Medium: without Presence gating, mobile players who see a pre-roll ad may have the guide NPC, first-session timers and analytics funnel steps start while they are still in the ad. That inflates spawn-to-first-catch and the onboarding drop-off.

### Gaps
- Whether pre-roll ads are enabled for this experience (Creator Hub setting; not readable here).
- Exhaustive trace of TextBox-entered text: not done.
