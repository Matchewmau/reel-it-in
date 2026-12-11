# Roblox engine techniques for a polished, colourful, phone-safe hub (as of Dec 2026)

Scope note: researched 2026-12-11 against create.roblox.com docs and DevForum announcements. Where an official page gave no number, the number is either marked as community/anecdotal or moved to Gaps. "Inference" bullets are the researcher's synthesis for Reel It In (Part-built voxel world, streaming on, SLIM decor, phones first) and are not sourced facts.

## Lighting: modes, mobile cost, and global values for a warm, saturated stylized look

### Takeaway
`Lighting.Technology` is deprecated (fully replaced 23 July 2025) by **Unified Lighting**: `LightingStyle` (Realistic / Soft) plus `PrioritizeLightingQuality` (bool), neither scriptable, so they must be set by hand in Studio. For a bright cartoon hub on phones the safest base is `LightingStyle = Soft` (old ShadowMap/Voxel look, diffused shadows) with saturated part colours doing the work; shadows switch off automatically below quality level 4 anyway, so most phones see an unshadowed scene and the palette and ambient colours carry the look.

### Cited Findings
- Unified Lighting replaces `Technology` with `LightingStyle` and `PrioritizeLightingQuality`; "Neither of these properties are scriptable." Announced as a Studio beta 21 Jan 2025; "fully released and is now live in all experiences" 23 Jul 2025, at which point Technology was deprecated — [DevForum: Let There Be (Unified) Light!](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)
- LightingStyle values: **Realistic** = "High-fidelity lighting with detailed shadows and shading"; **Soft** = "flatter-looking Lighting with diffused shadows". "We may expand the options for Lighting Style in the future." — [DevForum: Unified Lighting](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)
- PrioritizeLightingQuality: Enabled trades lighting quality off more slowly and lowers draw distance etc. first; Disabled reduces lighting quality first to preserve draw distance. Docs: when true it "prioritizes features such as advanced shadows and high‑quality shaders at closer distances" — [DevForum: Unified Lighting](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512); [Roblox docs: Lighting](https://create.roblox.com/docs/environment/lighting)
- Old-to-new mapping: Future -> Realistic + Prioritize on; ShadowMap -> Soft + on; Voxel -> Soft + off. Realistic + off "will use the 'Future' lighting technology" with a shorter shading distance — [DevForum: Unified Lighting](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)
- Roblox's performance claim: "for all experiences performance will not degrade", and in some scenarios "improved performance for the same perceptible visual quality". No per-device tiers are published — [DevForum: Unified Lighting](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)
- Community feedback: the reduced render distance of the highest-quality lighting is "a fairly noticeable downgrade from Future in large open spaces" (user opinion) — [DevForum thread pages via search](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512?page=15)
- The old Compatibility lighting was sunset and became "Retro" tone mapping via `ColorGradingEffect` (see Post-processing) — [DevForum: Compatibility Lighting becomes Retro Tone Mapping](https://devforum.roblox.com/t/compatibility-lighting-becomes-retro-tone-mapping-sunset-migration/3128560)
- Current Lighting properties (API index): Ambient, AmbientOcclusionIntensity, Brightness, ClockTime, ColorShift_Bottom/Top, EnvironmentDiffuseScale, EnvironmentSpecularScale, ExposureCompensation, ExtendLightRangeTo120 (RolloutState, not scriptable), FogColor/FogEnd/FogStart, GeographicLatitude, GlobalShadows, LightingStyle, OutdoorAmbient, PrioritizeLightingQuality, ShadowSoftness, TimeOfDay. **Deprecated:** Technology, Outlines, ShadowColor — [Roblox API: Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting)
- `AmbientOcclusionIntensity` is a newer Lighting property (listed in the API index; no description retrieved) — [Roblox API: Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting)
- ShadowSoftness "adjusts how blurry shadows are from a value of 0 (hard edges) to 1 (soft edges)" and **only applies when LightingStyle is Realistic** — [Roblox docs: Lighting](https://create.roblox.com/docs/environment/lighting)
- EnvironmentDiffuseScale and EnvironmentSpecularScale range 0-1; specular near 1 makes smooth/metallic surfaces reflect the environment — [Roblox docs: Lighting](https://create.roblox.com/docs/environment/lighting)
- Docs example values: OutdoorAmbient [255,150,50] (warm) and [0,175,255] (cool); Ambient [160,80,0]; Brightness 0.5 / 1.5 / 3.75; ExposureCompensation -1 / 0 / 1.25; ClockTime 0-24 (6.3 = 06:18) — [Roblox docs: Lighting](https://create.roblox.com/docs/environment/lighting)
- "Shadows are disabled below quality level 4"; set `BasePart.CastShadow = false` on small or distant parts and moving objects — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Some Apple-mobile lighting issues have been reported by developers (thread title only; not investigated) — [DevForum: Lighting Issues on Apple Mobile devices](https://devforum.roblox.com/t/lighting-issues-on-apple-mobile-devices/3682732)
- A third-party guide says the Technology dropdown is gone and to use LightingStyle (consistent with the official sources) — [vi3w.in guide](https://vi3w.in/guides/roblox-lighting-technology-not-showing)

### Inferences
- **Recommended hub preset (starting point, tune by eye on a phone):** LightingStyle = Soft, PrioritizeLightingQuality = off (keep draw distance on phones; the hub is wide and open and Soft hides little), GlobalShadows on (free on low-end phones since they are dropped below QL4 anyway), ClockTime ~14-15.5 (high, slightly warm sun; long shadows of 16-17 read "golden hour" but darken boardwalk faces), GeographicLatitude ~20-35 to angle the sun across the basin, Brightness ~2-3, ExposureCompensation 0 to +0.3, Ambient a dark warm-purple (e.g. ~[70,60,90]) so unlit faces stay colourful rather than grey, OutdoorAmbient a light warm or sky tint (~[150,140,160]), ColorShift_Top a pale warm yellow, ColorShift_Bottom a faint cool blue (warm/cool split on top vs underside faces), EnvironmentDiffuseScale ~0.3-0.5 and EnvironmentSpecularScale ~0.2-0.4 (keeps Plastic/SmoothPlastic matte and saturated; high specular washes colours toward the sky colour). These numbers are synthesis from the doc example ranges plus common stylized practice, not Roblox-published presets.
- Because neither LightingStyle nor PrioritizeLightingQuality can be scripted, `BuildGreybox`/`BuildEnvironment` cannot set them; they are one-time manual place settings (like `ModelStreamingBehavior` already is). Record them in CLAUDE.md's "Place state set up through MCP" note. Other Lighting properties (Ambient, Brightness, ClockTime, effects) can be set from Edit-mode Luau.
- Realistic (Future) style is attractive in screenshots but its benefit is mostly local-light shadows and specular, which phones at low quality drop; it is not worth it for a cartoon hub whose look comes from colour.

### Gaps
- No official per-quality-level or per-device breakdown of what Soft vs Realistic costs on phones; Roblox only promises "performance will not degrade".
- No retrieved description/default/range for `AmbientOcclusionIntensity` (whether it is screen-space AO, and whether phones get it).
- Exact Lighting defaults (Brightness, Ambient, etc.) were not returned by the API page fetch.

## Post-processing: Atmosphere, Sky/Clouds, ColorCorrection, ColorGrading, Bloom, SunRays, DepthOfField

### Takeaway
Use Atmosphere lightly (low Density, moderate Haze, warm Color) for depth, a ColorCorrectionEffect for a modest saturation/contrast push, and keep Bloom subtle or off; the community consensus for cartoon builds is "colour correction + sun rays, little bloom". Post effects are partly or fully dropped at low quality levels, so the base scene must look good with none of them.

### Cited Findings
- Atmosphere properties: **Density** (approx 0-0.35 on the docs slider; more particles obstruct objects/terrain), **Offset** 0-1 (higher = horizon silhouette, lower = distant objects blend into sky), **Haze** up to 12.8 shown, **Color** (combine with high Haze), **Glare** 0-1 (needs Haze > 0), **Decay** (hue away from sun; needs Glare and Haze > 0). "Density only directly affects objects and terrain" but changes skybox visibility; low Offset can let the skybox show through terrain — [Roblox docs: Atmosphere](https://create.roblox.com/docs/environment/atmosphere)
- Post effects: BloomEffect ("When this effect has a high value, parts with light colors glow"), BlurEffect, ColorCorrectionEffect (Brightness, Contrast, Saturation "Sets the intensity of colors", TintColor), **ColorGradingEffect**, DepthOfFieldEffect, SunRaysEffect (halo around the sun, shaped by occluders). Effects under Lighting show to all players; under Camera to one player — [Roblox docs: Post-processing effects](https://create.roblox.com/docs/environment/post-processing-effects)
- ColorGradingEffect.TonemapperPreset: **Default** = "post‑2019 Roblox appearance which provides vivid colors and high contrasts"; **Retro** = pre-2019 look (less saturated, less contrast; pair with light brightness <= 1.0). It works with any lighting style and replaced Compatibility lighting; "first step toward more presets" — [Roblox docs: Post-processing](https://create.roblox.com/docs/environment/post-processing-effects); [DevForum: Retro Tone Mapping](https://devforum.roblox.com/t/compatibility-lighting-becomes-retro-tone-mapping-sunset-migration/3128560)
- Quality levels: raising QualityLevel increases render distance, shading, texture resolution, particle limits, trail fidelity and "post-effect quality"; "on low quality levels some post effects may be completely disabled and objects that are far away will not be rendered". Which effect drops at which level is not documented — [Roblox API: QualityLevel](https://create.roblox.com/docs/reference/engine/enums/QualityLevel.md)
- Studio may hide effects unless Editor Quality Level is set to max (Studio Settings > Rendering) — [Roblox docs: Post-processing](https://create.roblox.com/docs/environment/post-processing-effects)
- Community (anecdotal): several builders avoid Bloom for cartoon looks and use ColorCorrection + SunRays instead; one suggests ColorCorrection Brightness 0.03, Saturation 0.3 for a cartoony look; simulators commonly push Saturation for vibrancy; Atmosphere density/haze can make a scene "more orangey/yellowy to make it look more sunny" — [DevForum: Cartoon lighting settings?](https://devforum.roblox.com/t/cartoon-lighting-settings/333686); [DevForum: Lighting Settings For Cartoony Style](https://devforum.roblox.com/t/lighting-settings-for-cartoony-style/2167959); [DevForum: Bloom vs Color Correction](https://devforum.roblox.com/t/bloom-vs-color-correction/494805); [DevForum: Good Warm Lighting](https://devforum.roblox.com/t/good-warm-lighting/2128280)
- A retro-style recipe quoted: Bloom Intensity 0, Size 24, Threshold 0.95 + ColorGrading Retro (period look, not cartoon) — [DevForum: Tips on Achieving 2015-2017 Roblox Lighting?](https://devforum.roblox.com/t/tips-on-achieving-2015-2017-roblox-lighting/4334776)
- Players cannot toggle individual effects; the single graphics slider governs them (feature requests only) — [DevForum: More Advanced Graphics options](https://devforum.roblox.com/t/more-advanced-graphics-options/4670101); [DevForum: Less restricted graphics configurations](https://devforum.roblox.com/t/less-restricted-graphics-configurations/4547913)

### Inferences
- **Starting values for the hub (synthesis, tune on device):**
  - Atmosphere: Density 0.20-0.28, Offset 0.15-0.25, Haze 1-2, Glare 0.2-0.4, Color warm cream (~[255,235,210]), Decay soft peach/pink (~[255,190,170]). Keep Density low: the basin is only ~480 studs across, so high Density turns far cliffs milky and on phones (shorter draw distance) reads as fog rather than depth.
  - ColorCorrectionEffect: Saturation +0.15 to +0.3, Contrast +0.05 to +0.1, Brightness 0 to +0.05, TintColor a very faint warm (~[255,250,240]). Above ~0.35 saturation, already-saturated BrickColors clip and skin tones of avatars go orange.
  - ColorGradingEffect: TonemapperPreset Default (vivid). Do not use Retro for this game.
  - Bloom: Intensity 0.3-0.6, Size 18-24, Threshold 0.9-1.0, so only Neon/lamps glow. Over-bloom washes the whole white-ish boardwalk and sand.
  - SunRays: Intensity 0.05-0.12, Spread 0.6-0.8. Cheap-looking but adds warmth when looking toward the sun.
  - DepthOfField: off in gameplay (blurs the pond/creatures the player is looking at and costs a full-screen pass); use only via Camera on menu/gacha reveal screens if wanted.
- Put the world-look effects under Lighting (all players); per-player moment effects (catch reveal tint, storm grade) under Camera from the client so they can be tweened without replication.
- Weather already exists (`WeatherVisualController`): grade per weather by tweening Atmosphere/ColorCorrection values rather than swapping skyboxes. The hub's "inviting" look should be the Clear preset, which is ~69% of server time.

### Gaps
- No official numeric defaults for Atmosphere/Bloom/SunRays/ColorCorrection were retrieved, and no Roblox-published list of which effects are dropped at which QualityLevel.
- Sky / Clouds (the `Clouds` instance: Cover, Density, Color) was not researched in this pass; no source collected.

## Materials and colour: Materials vs MaterialVariants vs custom terrain materials, SmoothPlastic vs Plastic, Neon, SurfaceAppearance, decals, palettes

### Takeaway
For a Part-built voxel hub, built-in **SmoothPlastic/Plastic + strong part Color** is the cheapest, most saturated option; MaterialVariants (via MaterialService) add tiling textures without per-part assets but cost texture memory; Neon is for small glowing accents only. Expanded Terrain custom materials (fully launched Oct 2026) give up to 62 paintable terrain materials with custom colours, relevant only if the hub uses terrain.

### Cited Findings
- Plastic is the default material; Plastic and SmoothPlastic share density 0.7 / elasticity 0.5; friction 0.3 vs 0.2. Plastic has a texture-based look; SmoothPlastic has no texture assets — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- Neon and ForceField are "unique" materials with textures bundled in Studio — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- Glass: "Refraction of light through the glass material is not supported on mobile devices due to computational limitations." — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- MaterialService overrides "apply one custom material to every instance of a base material in a place", including terrain; MaterialVariants set Color/Normal/etc maps, StudsPerTile and Pattern; "Square textures work best"; reused variants must live in MaterialService — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- Studio has a "prompt‑based Material Generator" for custom materials — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- **Expanded Terrain / Custom Terrain Materials:** full launch 22 Oct 2026; "define up to 62 materials to paint onto terrain", each with a custom colour and optional MaterialVariant; enabled per place via Workspace "Expanded Terrain" = Enabled then reopen; materials are script-editable. Benchmark: "reduced CPU memory overhead by 90% and meshing latency by 45%", but as of 27 Oct 2026 the performance improvements were Studio-only pending a client crash fix. Not yet included: custom water, material blending. Thin terrain under 16 voxels may vanish with streaming and a small radius — [DevForum: Full Launch Custom Terrain Materials](https://devforum.roblox.com/t/full-launch-publish-games-with-custom-terrain-materials-and-performance-improvements/4950620); [Roblox docs: Custom terrain materials](https://create.roblox.com/docs/parts/custom-terrain-materials)
- Roblox's own current best-practices index lists "Custom terrain materials (Expanded Terrain)" as replacing "MaterialService:SetBaseMaterialOverride() to restyle one area" and "Terrain:SetMaterialColor() to tint one area" — Roblox Studio MCP `get_best_practices` feature index (tool description available in this session; not a public URL)
- Texture memory depends on pixels, not file size: "a 1024x1024 pixel texture consumes four times the graphics memory of a 512x512"; textures "usually need at most 512x512", minor images under 256x256; upload each asset once; use one texture tinted via SurfaceAppearance.Color instead of colour variants; use trim sheets — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Decals, textures and particles "batch poorly" for draw calls — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)

### Inferences
- **SmoothPlastic vs Plastic:** SmoothPlastic gives flat, toy-like colour fields (best for the VoxelMorph cartoon look and for signage panels); Plastic's subtle noise texture helps large ground/cliff faces not look like a void. Suggested split: SmoothPlastic for props, stalls, creatures, trims; Plastic or a single soft MaterialVariant for big floors/cliffs. Wood/WoodPlanks for the boardwalk is fine and costs nothing extra (built-in).
- **Neon:** treat as an emissive accent (lantern cores, rune strips, vendor icons, path studs); with Bloom on it glows. Keep Neon area small; large Neon surfaces blow out under Bloom and lose hue. Neon is also how the creature rig standard marks authored glow, so keeping environment Neon sparse preserves creature readability.
- **Palette advice (synthesis of standard stylized-art practice, no Roblox source):** limited palette of ~5 hue families; warm (sand, wood, coral, gold) for walkable/hub surfaces and vendors, cool (teal water, blue-green foliage, lavender shadows via Ambient) for background; one saturated accent hue per vendor/zone (e.g. Appraiser gold, Rod Shrine violet, Bait counter coral, Travel teal) so players learn zones by colour; value contrast between walkway (light) and edges/rails (darker) for phone readability; avoid pure white (blows out under Bloom/exposure) and pure black.
- "Gradient" tricks with Parts: stack 2-4 slabs of stepped colour (light top, darker base), use SurfaceGui with a UIGradient on signage, or vertex-free colour steps along long walls; Beams also take a ColorSequence for gradient light shafts/waterfalls.
- SurfaceAppearance needs MeshParts and uploaded PBR maps; it does not fit a script-built Part world and adds texture memory, so skip it for the hub.
- The Material Generator / `generate_material` MCP tool could produce a stylized wood or sand MaterialVariant quickly, but each variant is texture memory on phones; use at most 2-3 in the hub, at 512 or below.

### Gaps
- No official statement found on how Roblox's tonemapper treats highly saturated BrickColors (clipping behaviour).
- No Roblox-published colour-palette guidance for stylized builds; palette advice above is general art practice.

## Cheap dynamic juice: particles, beams, trails, local lights, Highlight, Billboard/SurfaceGui, tweens, animated textures

### Takeaway
Particles are capped by the engine on mobile (100/s per emitter) and cost mostly by overdraw and size, so use few, small, low-rate emitters; local lights now reach 120 studs but cost grows steeply with range, so prefer Neon + Bloom for glow and a handful of short-range, non-shadowed PointLights; Highlight is limited to 31 at once, so it is not a decor tool.

### Cited Findings
- ParticleEmitter: up to "400 particles per second (100 per second on mobile)"; "keep the particle rate as low as possible"; overdraw cost "especially when particles are overlapping"; "Particle size can impact performance due to fill-rate"; max Lifetime 20 s — [Roblox docs: Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)
- LightEmission 0 = normal blending, 1 = additive (glow in low light); LightInfluence controls how much environmental light tints particles; Brightness scales emitted light when LightInfluence is 0 — [Roblox docs: Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)
- Flipbooks (Grid2x2/4x4/8x8, up to 30 fps) cost memory and "clients can deactivate them when memory runs low", likely on older phones; reuse textures — [Roblox docs: Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)
- "property changes to ParticleEmitters can have a dramatic impact on performance" — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Local light range limit doubled from 60 to 120 studs for PointLight, SpotLight, SurfaceLight; "computational cost rises exponentially as range increases" — [DevForum: Extended Light Ranges: Doubling the Limit to 120](https://devforum.roblox.com/t/extended-light-ranges-doubling-the-limit-to-120/3954367). Lighting has a non-scriptable `ExtendLightRangeTo120` RolloutState property — [Roblox API: Lighting](https://create.roblox.com/docs/reference/engine/classes/Lighting). One forum reply on the Unified Lighting thread said range "is still limited to 60" (earlier date; likely superseded) — [DevForum: Unified Lighting](https://devforum.roblox.com/t/let-there-be-unified-light-unified-lighting-is-fully-live/3401512)
- Lights guidance: "Disable Light.Shadows where casting isn't needed, limit light range and angle, and use fewer lights" — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Highlight: only 31 simultaneous Highlights render; extras silently ignored; disabled Highlights still use a slot; on mobile the first Highlight carries most of the cost and cost grows with screen coverage — [Roblox docs: Highlighting](https://create.roblox.com/docs/effects/highlighting); [DevForum: Highlights now support Outlines on Mobile](https://devforum.roblox.com/t/highlights-now-support-outlines-on-mobile-client-beta/3059061); a newer thread hints the limit may change — [DevForum: Lights, Camera, More Highlights](https://devforum.roblox.com/t/lights-camera-more-highlights/4061534)
- Overlapping transparent objects force pixels to be drawn multiple times; remove layered transparency — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)

### Inferences
- **Particle budget for the hub (synthesis):** <= 8-10 ambient emitters visible at once, each Rate 1-6, Lifetime 2-5 s, small Size (0.2-0.8 studs), one shared texture; e.g. fireflies/pollen (LightEmission 1, LightInfluence 0) around the fountain/vendors, a gentle mist at the falls base, sparkles over the Rod Shrine. Disable or halve Rate when `Lod` low-end profile / Low VFX is on (the project already has this switch).
- **Lights:** Treat local lights as night-only (`NightLight = true` attribute already exists for AmbientController). Daytime glow comes from Neon + Bloom, which is nearly free. At night, <= ~6-10 PointLights in the hub, Range 10-20, Shadows = false. No public Roblox number for "safe light count on mobile" was found.
- **Beams:** best value juice: a Beam with a scrolling texture (TextureSpeed) between two attachments makes waterfall sheets, glowing guide paths, light shafts and rope lights in one draw element with no physics. Set LightEmission 1 / LightInfluence 0 for glow and Transparency via NumberSequence for soft ends. (Engine behaviour from general knowledge; not re-verified in this pass.)
- **Trails:** only on moving things (bobber, gacha orbs); not for static decor.
- **Animated textures:** a `Texture` with OffsetStudsU/V scrolled from the client (RenderStepped or a looping tween) gives flowing water/river/conveyor surfaces; do it in one client controller (AmbientController) for parts within ~150 studs, matching the existing LOD distances.
- **Motion:** client-side CFrame animation in one batched loop (as AmbientController does with AmbientBob/Sway/Orbit) beats many TweenService tweens on server-replicated parts; never animate decor on the server (replication + physics). Use `workspace:BulkMoveTo` for many anchored parts per frame. Animated decor must not be SLIM (SLIM breaks on runtime changes; see Performance).
- **Signage:** one SurfaceGui per sign with a few TextLabels is cheap; avoid many BillboardGuis with AlwaysOnTop and large hit areas; set `MaxDistance` / `LightInfluence = 0` and `Brightness` 1-2 for bright, legible signs. Prefer SurfaceGui text over Decal images (decals batch poorly, and text needs no upload).
- Highlight: reserve for interaction focus (e.g. the vendor the guide beam points at), never for ambient decoration.

### Gaps
- No official mobile limit for the number of simultaneous PointLights/SpotLights (Roblox only says "use fewer lights").
- No sourced numbers for Beam, Trail, BillboardGui, or SurfaceGui rendering cost, or TweenService vs manual CFrame cost; the bullets above are engineering inference.
- Not verified this session whether Beam/Texture properties changed in 2025-2026.

## Water: Terrain water vs Part water, making water read as bright turquoise

### Takeaway
Terrain water has built-in reflection, transparency and waves but its default colour is a dark teal and it needs terrain voxels; the project's water is Parts (fishable water must be `CanCollide = false` and queryable), so the inviting look must come from colour, layered depth Parts, transparency and a scrolling texture, not engine water shading.

### Cited Findings
- Terrain water: WaterColor default "[0.05, 0.33, 0.36] (a dark teal)"; WaterReflectance 0-1, default 1; WaterTransparency 0-1, default 0.3; WaterWaveSize 0-1 studs; WaterWaveSpeed 0-100 waves/min — [Roblox API: Terrain](https://create.roblox.com/docs/reference/engine/classes/Terrain.md)
- Terrain `Decoration` toggles animated grass; `GrassLength` 0.1-1 — [Roblox API: Terrain](https://create.roblox.com/docs/reference/engine/classes/Terrain.md)
- Custom water is explicitly not yet part of Expanded Terrain — [DevForum: Full Launch Custom Terrain Materials](https://devforum.roblox.com/t/full-launch-publish-games-with-custom-terrain-materials-and-performance-improvements/4950620)
- Glass refraction is not supported on mobile — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- Layered transparency causes overdraw — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)

### Inferences
- **Part water recipe (synthesis):** top water Part SmoothPlastic (or Glass for a slight sheen on PC; Glass does not refract on mobile, so it degrades gracefully) in a bright turquoise (~[40,200,210] to [60,215,220]) at Transparency 0.25-0.4, over an opaque "bed" Part in a deeper teal/blue (~[20,120,160]) with a lighter sand rim; this two-layer trick reads as depth without many transparent layers (keep to one transparent layer to limit overdraw). Add a `Texture` of soft caustic/ripple lines (one shared 256-512 px image, Transparency ~0.7, white) scrolled via OffsetStudsU/V on the client; foam ring Parts or Beams at edges and the falls. Reflectance 0.05-0.15 on the top Part adds sky sparkle.
- If any hub water is Terrain, set WaterColor to a bright turquoise, WaterTransparency ~0.5-0.7 over light sand, WaterReflectance ~0.3-0.5 (default 1 mirrors the sky and darkens the look), WaterWaveSize ~0.1-0.2. Terrain water must stay `CanQuery`-compatible with the bobber raycast contract (fishable water must be queryable and non-colliding); terrain is a different hit path, so this would need code changes.
- Keep pond water `CanQuery = false` per the existing contract; any new decorative water in the hub should also be `CanQuery = false` unless it is meant to be fishable.

### Gaps
- No official guidance found on styling Part water or on Terrain water's mobile cost/quality fallbacks.

## Performance: draw calls, part counts, MeshPart/Part/Union, streaming, LOD, SLIM, memory, MicroProfiler

### Takeaway
Roblox's guidance is: fewer draw calls (identical meshes + identical materials batch), fewer triangles, minimal layered transparency, shadows off on small/moving parts, Box collision and CanCollide/CanTouch/CanQuery off on decor, streaming with Opportunistic stream-out, and SLIM for static distant models. SLIM is the current replacement for `ModelLevelOfDetail.StreamingMesh` but is unsupported for animated or runtime-changed models.

### Cited Findings
- "the fewer draw calls per frame, the less computational time is spent rendering a frame"; identical meshes batch when they share a MeshContent and matching materials/SurfaceAppearances; check with Render Stats (Shift+F2) — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- "Too many parts in a Model could cause rebuilds more often" (FastCluster); triangle count influences frame time; avoid `RenderFidelity = Precise` on many meshes, use Automatic/Performance — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Set CanCollide, CanTouch, CanQuery false where not needed; "It's generally safe to set any small anchored part's collision fidelity to Box" — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Engine already does frustum and occlusion culling by default — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- Streaming: StreamingMinRadius default 64, StreamingTargetRadius default 1024 (keep Target > Min); StreamOutBehavior LowMemory (default) vs **Opportunistic (recommended)**, which lets the client "aggressively garbage collect content"; ModelStreamingBehavior Improved recommended; Atomic streams all initial descendants together; Persistent never streams out, use rarely — [Roblox docs: Instance streaming](https://create.roblox.com/docs/workspace/streaming)
- Extra replication foci raise memory; clients are "more likely ... to be killed by the OS for using too much memory" — [Roblox docs: Instance streaming](https://create.roblox.com/docs/workspace/streaming)
- **SLIM:** cloud-transcoded composite meshes with several LODs; set `Model.LevelOfDetail = SLIM`; needs StreamingEnabled and a place saved to Roblox; can "dramatically reduce draw calls, triangle counts, and memory usage"; best for static geometry; runtime changes (parts added/removed, material changes) prevent correct rendering; animated models unsupported; models with a Humanoid or Scale 0 excluded; PartOperations "might not render correctly"; transcoding takes 1-2 min; coplanar faces may z-fight (offset ~0.01 studs); UVs regenerated so material tiling may look slightly different; unsupported platforms fall back to Disabled; batch script converts StreamingMesh models — [Roblox docs: SLIM](https://create.roblox.com/docs/workspace/streaming/slim)
- SLIM was announced as a client beta; known issues included z-fighting and missing PartOperation geometry when streamed out — [DevForum: Introducing SLIM](https://devforum.roblox.com/t/client-beta-introducing-scalable-lightweight-interactive-models-slim/4034709); Roblox newsroom introduced it Dec 2025 to reduce "draw calls, triangles, and instances" — [Roblox Newsroom: Introducing SLIM](https://about.roblox.com/newsroom/2025/12/introducing-roblox-slim-scalable-lightweight-interactive-models)
- Roblox's best-practices index lists SLIM as replacing `Enum.ModelLevelOfDetail.StreamingMesh` and "distant models vanishing when streamed out" — Roblox Studio MCP `get_best_practices` feature index (session tool description)
- Shadows are disabled below quality level 4; disable CastShadow on small/distant/moving parts — [Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)

### Inferences
- **For a Part-built hub:** the main lever is draw calls from many unique material/colour combinations; reuse a small palette of exact Color3 + Material pairs (also good art direction). Thousands of plain anchored Parts with few distinct materials are fine; keep each decor Model modest in part count (FastCluster rebuilds), and never move parts inside a SLIM model.
- Unions (PartOperations) are risky under SLIM and add mesh memory; prefer plain Parts (or WedgeParts/CornerWedges) for voxel shapes; if a mesh is reused many times (lanterns, crates), one MeshPart duplicated batches better than many unions.
- Every hub decor Part: Anchored, CanCollide false unless walkable, CanTouch false, CanQuery false (except where the bobber raycast or prompts need it), CastShadow false for anything under ~2 studs, CollisionFidelity Box on any MeshPart.
- Hub vendor/stall models: Atomic (already the contract for Vendors); static set-dressing clusters: SLIM; anything with AmbientBob/Sway/Orbit: not SLIM (Atomic), since runtime motion breaks SLIM.
- Consider StreamOutBehavior = Opportunistic for phone memory (the place currently uses target radius 512 + PauseOutsideLoadedArea per CLAUDE.md); test that pond visuals tolerate parts streaming out.
- MicroProfiler: the project already tags `RII.*` scopes; profile the hub on the smallest phone preset and on a real device, and use Render Stats (Shift+F2) for draw calls before/after the redesign.

### Gaps
- Roblox publishes no hard draw-call, part-count, or memory budget for mobile (no "keep under N draw calls" number found).
- No official MeshPart vs Part vs Union rendering comparison on the performance page.
- SLIM's beta/GA status as of Dec 2026 is unclear: the docs page does not mention beta, the CLAUDE.md notes say "SLIM (beta)".

## New 2025-2026 features relevant to environment art

### Takeaway
The relevant 2025-2026 additions are Unified Lighting (Jul 2025), ColorGradingEffect (Default/Retro tonemapping), 120-stud local light range (Sep 2025), SLIM (Dec 2025 onward), Procedural Models (Studio beta, Apr 2026), Expanded Terrain custom materials (GA Oct 2026), and Studio AI generation (Material Generator, plus MCP tools for meshes, textures, materials and procedural models). For a scripted Part hub, Procedural Models and SLIM help most; Expanded Terrain only matters if terrain is used.

### Cited Findings
- **Procedural Models:** announced 28 Apr 2026 as the "Edit-Time Procedural Models" Studio beta (enable in Beta Features, restart); Insert Object > ProceduralModel gives a template; an `OnGenerate` function is the core; models behave like normal objects until parameters change; the same system works at edit time and runtime; can be generated by Assistant or the Roblox Studio MCP server; cannot be packages; not supported inside Actors; can make permanent edit-time changes — [DevForum: Introducing Procedural Models](https://devforum.roblox.com/t/studio-beta-introducing-procedural-models-build-parametrized-3d-models-with-code-or-ai/4592056); [Roblox docs: Procedural models](https://create.roblox.com/docs/parts/procedural-models)
- Roblox's best-practices index lists Procedural Models as replacing "One-off part-placing loops" and "Rebuilding a model for each size" — Roblox Studio MCP `get_best_practices` feature index (session tool description)
- Studio went "agentic" in April 2026 (Assistant planning/building/testing tools) — [Roblox Newsroom: Roblox Studio going agentic](https://about.roblox.com/en-au/newsroom/2026/04/roblox-studio-going-agentic); [TechCrunch, 16 Apr 2026](https://techcrunch.com/2026/04/16/robloxs-ai-assistant-gets-new-agentic-tools-to-plan-build-and-test-games/)
- Prompt-based Material Generator in Studio — [Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)
- Expanded Terrain custom materials (62 slots, GA 22 Oct 2026) — [DevForum: Full Launch](https://devforum.roblox.com/t/full-launch-publish-games-with-custom-terrain-materials-and-performance-improvements/4950620)
- Unified Lighting, ColorGradingEffect, 120-stud lights, SLIM — cited in sections above.
- The Roblox Studio MCP server available to this project exposes `generate_material`, `generate_texture`, `generate_mesh`, `generate_procedural_model`, `generate_scene` tools (observed in this session's tool list; capabilities not tested).

### Inferences
- **Procedural Models fit Reel It In's pipeline well:** the hub's builders (`BuildGreybox`, `BuildEnvironment`) are already code that places Parts; turning repeated props (stalls, lantern posts, fences, boardwalk segments, bridges) into parametric ProceduralModels would let them be resized/re-coloured in Studio without re-running the whole builder. Caveats: still a Studio beta, edit-time changes are permanent, and the CLAUDE.md rule that scripts live only in `src/` via Rojo means the `OnGenerate` source must be managed carefully (it is a script-like asset living in Workspace, outside Rojo). Treat as optional; the existing Lune-dryrun builder pipeline is already reproducible.
- **SLIM:** already in use for cliffs/forest; extend to static hub clusters (stall roofs, rock piles, distant buildings) but not to anything AmbientController animates.
- **AI generation:** useful for 1-3 stylized MaterialVariants (sand, planks, stone) or a signage texture; keep outputs at 512 px or less and limited in number for phone memory. Generated meshes break the "everything is reproducible from Build*.luau" property unless the asset ids are recorded in source.
- **Unified Lighting** is a manual, one-time setting (unscriptable); ColorGradingEffect Default should be added explicitly so the vivid tonemapper is documented in the builder.

### Gaps
- No source found for RDC 2025 talks specifically on stylized environment art or mobile rendering budgets.
- Did not verify whether the Procedural Models beta graduated to GA by Dec 2026, nor whether SLIM left beta.
- No public Roblox data on the memory/performance cost of AI-generated MaterialVariants versus built-in materials.
