# Elemental VFX language for blocky rod finishes (Tidal Glass, Ember Forge, Royal Gold, Club Aurora, Pearlescent)

Scope: the visual language of water / sea glass, fire / forge, royal gold and aurora in a stylized blocky style, and how to turn each into a fishing-rod silhouette plus layered effects that stay readable in a 6-player Roblox server. Project anchors were read from the repo (file paths cited as sources). Anything marked "proposed" is an original design inference, not a sourced fact.

Project facts that constrain every sheet (from the repo):
- Current finishes are flat recolours: `applySkin` sets every non-Neon part to `skin.color` + `skin.material` and every Neon part to `skin.accent`; no particles, lights or shape changes exist yet — [FishingVisualController.luau L398-413](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau)
- Current finish values: Tidal Glass color (120,214,230) Glass, accent (170,245,255); Ember Forge (58,44,40) Slate, accent (255,120,48); Royal Gold (232,184,72) Foil, accent (255,230,140); Club Aurora (92,70,168) SmoothPlastic, accent (120,255,214), club only; Pearlescent (236,232,226) SmoothPlastic, accent (150,236,220), earned with Tide Pearls, "No Robux item grants it" — [Monetization.luau L233-285](D:/CODE/reel-it-in/src/shared/Config/Monetization.luau)
- The bite "!" is always Foam (255,248,232) with a 2.5 px Ink (10,24,36) outline, 2.4 studs; a 3.4-stud translucent glow "!" behind it is the rarity colour for the local player and neutral Coral (255,94,86) for everyone else — [FishingVisualController.luau L112-123](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau); token values — [Tokens.luau](D:/CODE/reel-it-in/src/client/UI/Tokens.luau)
- Reserved UI hues: Sun (255,200,48) = Gold currency; Lagoon (40,178,226) = info; Coral = alerts. Rarity colours: Uncommon (88,212,96), Rare (56,150,255), Legendary (255,150,36), Mythic (255,70,170) — [CLAUDE.md, GDD deviations "Rarity colours"](D:/CODE/reel-it-in/CLAUDE.md); [Tokens.luau](D:/CODE/reel-it-in/src/client/UI/Tokens.luau)
- Rod contract: points along -Z, `Handle` is PrimaryPart with a `Grip` attachment, one `Tip` attachment, optional `Reel` part on a Motor6D spun about X — [CLAUDE.md contracts table](D:/CODE/reel-it-in/CLAUDE.md)
- Perf anchors: the Ember Grotto runs 22 particles/s against a "mobile cap ~100/s"; a low-end profile implies Low VFX; pond LOD steps at 70 / 150 / 260 / 320 studs — [CLAUDE.md, GDD deviations "Thermal water" and "Mobile performance"](D:/CODE/reel-it-in/CLAUDE.md)

## 1. Stylized VFX principles (shape, timing, anticipation, readability) applied to water, fire, gold and aurora

### Takeaway
The transferable rules are: a strict primary/secondary hierarchy (gameplay signal bright, sharp, opaque; flavour dim, soft, translucent), mid-range values with peaks reserved for the instant of impact, one dominant hue plus a small desaturated complementary accent, a three-stage lifetime (short anticipation, pop within the first quarter of life, smooth dissipation) and short lifetimes to avoid clutter and overdraw. For rod finishes the "gameplay signal" is the bobber, line and bite "!", so every finish effect is secondary by default and only gets a primary moment at cast and catch.

### Cited Findings
- Riot's League VFX style guide splits each effect into primary elements (gameplay signal: high value, clear silhouette, high opacity, sharp focal point) and secondary elements (flavour: lower value, reduced opacity, simpler blurred shapes, subtle movement) — [VFX Apprentice, 10 tips from the LoL VFX style guide](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips); original PDF: [League VFX Styleguide](https://nexus.leagueoflegends.com/wp-content/uploads/2017/10/VFX_Styleguide_final_public_hidpjqwx7lqyx0pjj3ss.pdf)
- Scale should match importance; when a weakest attack is as big as an ultimate, players lose their sense of delight — same source
- Avoid "0% pure black or 100% pure white"; keep effect bodies in mid values and reserve the highest spikes for the instantaneous flash/impact core — same source
- A local emission glow widens the value range without changing textures and is "a clear delivery system for information" (trajectory, power tier, remaining duration) — same source
- Environment stays muted, UI gets controlled saturation, VFX gets "a wider, higher saturation ceiling" — same source
- Use a dominant-to-submissive colour ratio: one theme colour, a desaturated complementary accent only in small highlights or low-frequency secondary particles; conventions: healing green, frost blue, gunpowder orange-red — same source
- Avoid photographic or noisy procedural textures; mix soft and hard edges; don't "stack or layer too many alpha shapes" or silhouettes become illegible in fights — same source
- Movement: make the leading edge the brightest, highest-contrast part with darker low-frequency values behind it — same source
- Three-stage lifetime: anticipation/cast, impact/pop "fully activating within the first quarter of the effect's lifespan", dissipation/erosion; "linear timing curves ruin gameplay immersion" — same source
- Keep effects short: lingering effects clutter, hide targets and cause overdraw; even a few extra frames of dissipation can hurt low-spec frame rates — same source
- Each effect rests on shape, colour and motion; climax = "Biggest Contrast, High Saturation", dissipation = "Low Contrast, Low Opacity"; dissipation should be brief; grayscale tintable textures maximise reuse — [80.lv, VFX staples: shape, colour and motion](https://80.lv/articles/vfx-staples-shape-color-and-motion/)
- Timing: anticipation (wind-up) makes the player "believe something is about to happen"; impulse effects may skip anticipation for a punchy hit; even instant effects should "dissipate them gracefully" element by element; crescendos work through "Fast-moving elements versus slow-moving elements"; rhythm effects for healing stay under 60 BPM while attacks are faster ("the heartbeat trick"); block in timing with grey shapes first — [VFX Apprentice, What is timing in VFX](https://www.vfxapprentice.com/blog/the-soul-of-effects-what-is-timing-in-vfx)
- Even one frame of anticipation improves readability (Mariel Cartwright, GDC 2014, as reported) — [80.lv, tips on fluid and powerful animations](https://80.lv/articles/tips-on-making-fluid-and-powerful-animations)
- GDC 2017 "Art Directing VFX for Stylized Games" (Epic, Volition, Double Fine, Motiga) covers translating a game's art direction into VFX that fit the aesthetic — [GDC Vault](https://gdcvault.com/play/1024715/Art-Directing-VFX-for-Stylized); [Game Developer write-up](https://gamedeveloper.com/design/video-tips-on-art-directing-vfx-for-stylized-games)
- Shape and profile act as clear identifiers for players (God of War Ragnarok / Halo Infinite VFX as design tools) — [Game Developer, VFX as game design tools](https://gamedeveloper.com/design/vfx-as-game-design-tools-the-ludology-of-vfx-in-god-of-war-ragnarok-and-halo-infinite)

### Inferences
- Rod finishes are cosmetic, so in the League hierarchy they are always secondary to three primary signals: the bobber, the line and the bite "!". Ambient finish effects should live in mid values, low opacity and slow motion; only the cast (local, 0.3-0.6 s) and the catch (1-2 s) get a primary pop.
- Price ladder = scale of importance: Tidal Glass (99) < Ember Forge (149) < Royal Gold (199) in particle count and footprint, with Club Aurora's identity carried by a unique technique (Beam ribbons) rather than by more particles, so the subscription feels different, not just louder. Pearlescent (earned) sits under Tidal Glass: no particles at rest, no light, no player effect.
- Per element, the "dominant + desaturated complement" rule maps to: water = teal dominant, warm sand accent; fire = orange dominant, cool soot-blue accent in smoke; gold = gold dominant, royal blue complement; aurora = green-teal dominant, violet complement.
- Heartbeat rule for loops: every idle loop (sheen, pulse, drift) at or below 60 BPM (1 Hz) reads calm and also keeps far under the 3 flashes/s limit (section 5).

### Gaps
- I did not watch the GDC 2017 talk or the GDC "Controlled Chaos: 12 Principles of Design for VFX" session; only their listings and a write-up were reachable. The Riot PDF was read through the VFX Apprentice summary, not directly.

## 2. What reads as water vs glass vs fire vs gold vs aurora at a glance (ramps, transparency, emission, size, motion)

### Takeaway
At small screen size each material is identified by one or two signature cues: water = translucency plus rounded droplets and ripples that fall and spread under gravity; glass = hard faceted edges, a near-white specular edge and a tinted, mostly transparent body; fire = additive glow on a white-yellow core that shifts through orange to red and dark smoke, rising, narrowing and accelerating upward with irregular flicker; gold = a warm metallic body whose read comes from a few sharp, short white glints rather than constant glow; aurora = soft-edged vertical curtains, green dominant with a violet lower fringe, moving slowly and fading slowly.

### Cited Findings
Water and glass
- Water reads as liquid through transparency, reflectiveness, bubbles and ripples; ripples show flow direction; bubbles vary in size; foam and water use round edges only; water dissipates into progressively smaller bubbles moving with the flow — [VFX Apprentice, 5 tips on stylized water](https://www.vfxapprentice.com/blog/how-to-draw-stylized-water)
- A stylized rain-splash project used cel-shaded splash geometry against PBR-shaded surroundings for contrast — [80.lv, stylized rain splashes in Houdini](https://80.lv/articles/see-how-stylized-rain-vfx-can-be-set-up-in-houdini-octane-render)
- Roblox `Squash` > 0 stretches particles vertically (rain streaks, e.g. 3), negative values pair with `VelocityParallel` orientation — [Roblox docs, Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)

Fire and embers
- Fire colour indicates temperature (hotter = bluish); red and yellow are the most common choices "for their visceral feeling"; fire "emits a warm, glowing light"; parts are more translucent than others; flames flicker and undulate driven by rising heated air; motion should feel random and "never be completely consistent"; layer fire and smoke for depth — [VFX Apprentice, properties of fire FX](https://www.vfxapprentice.com/blog/everything-know-about-fire-fx)
- A typical stylized ramp: yellow at the top, reddish orange at the base, with smaller white-to-yellow layers forming the bright core — [PremiumBeat, vector fire effects](https://www.premiumbeat.com/blog/vector-fire-effects)
- Flames are wider low and thinner higher, so size over life should shrink upward — [gamedev.net, Creating fire in a particle editor](https://gamedev.net/tutorials/visual-arts/creating-fire-in-a-particle-editor-r2609)
- In one Niagara stylized fire, yellow particles fade out earlier than orange ones (colour separation by lifetime) — [Unreal forums, stylized fire](https://forums.unrealengine.com/t/fire-forest-stylized-fires-vfx/2598779)
- Smoke does not glow: turn off intensity and tint it (one guide suggests a blue tint) — [PremiumBeat](https://www.premiumbeat.com/blog/vector-fire-effects)

Gold
- Commercial treasure effects are built from flipbook sprite bursts of coins and sparkles and loot beams that fade into drifting sparkles; twinkling glints "periodically brighten and fade" — [search summary of asset listings, e.g. ZY VFX treasure light loops](https://zy-vfx.itch.io/treasure-lighting-loop-03); [Unity Star Pack sparkle system](https://assetstore-fallback.unity.com/packages/vfx/particles/star-pack-advanced-sparkle-system-185515). These are product pages, not design guidance.

Aurora
- Atomic oxygen gives the two main colours: green at 557.7 nm and red at 630.0 nm; green sits around 120-400 km and red only above ~300 km, so red is the upper, softer layer — [Wikipedia, Aurora](https://en.wikipedia.org/wiki/Aurora); [NASA Earth Observatory](https://science.nasa.gov/earth/earth-observatory/auroras-dancing-in-the-night/)
- Molecular nitrogen emits blue and red that mix to purple, seen on the lower edge of a green curtain when electrons are very energetic — [NPS, The colors of the aurora](https://home.nps.gov/articles/-articles-aps-v8-i1-c9.htm); [Wikipedia, Aurora](https://en.wikipedia.org/wiki/Aurora)
- The oxygen lines are slow ("0.7 s and 107 s" decay for green and red), which is why flaring and fading are gradual and red structure is washed out, while nitrogen transitions are much faster and keep the lower edges sharp — [Wikipedia, Aurora](https://en.wikipedia.org/wiki/Aurora)

Roblox tools for these reads (current docs)
- `LightEmission` 0 = normal blending, 1 = additive (glow in low light); `LightInfluence` sets how much world light tints particles; `Brightness` scales emitted light when LightInfluence is 0 — [Roblox docs, Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)
- Flipbooks: `Grid2x2` (4 frames), `Grid4x4` (16), `Grid8x8` (64) or Custom; example texture 1024x1024; framerate max 30 fps; leave spacing between frames — same source
- Orientation: FacingCamera (default), FacingCameraWorldUp, VelocityParallel, VelocityPerpendicular; `ZOffset` moves render depth in studs without changing on-screen size, for layering emitters; Shape Box / Sphere / Cylinder / Disc, ShapeStyle Volume or Surface; Sphere and Cylinder "don't display correctly" when parented to an Attachment — same source
- ParticleEmitter also exposes Drag, Acceleration, RotSpeed, SpreadAngle, LockedToPart, VelocityInheritance, TimeScale, `Emit(n)` for one-shot bursts — [Roblox API, ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter)
- A Beam is a cubic Bezier between two Attachments (`CurveSize0/1` place the control points along each attachment's X axis), with Width0/Width1, Color and Transparency sequences, TextureMode Wrap/Stretch/Static, FaceCamera; it stops rendering if either attachment is removed; quality varies with graphics level — [Roblox docs, Beams](https://create.roblox.com/docs/effects/beams)
- Trail has Lifetime, Min/MaxLength, WidthScale (NumberSequence), FaceCamera, LightEmission, LightInfluence, Brightness, TextureMode, Color, Transparency — [Roblox API, Trail](https://create.roblox.com/docs/reference/engine/classes/Trail)
- Point/Spot/Surface lights: Color, Brightness (strongest at centre, "still limited to the light's defined range"), Range in studs, Shadows — [Roblox docs, Light sources](https://create.roblox.com/docs/effects/light-sources)

### Inferences (proposed read recipes, blocky style)
- Blocky particle shapes: use square/diamond textures, not soft round puffs, for anything solid (sea-glass chips, sparks, gold leaf, ice motes); keep soft round textures only for vapour (steam, smoke, mist) and the aurora curtain. This keeps the VoxelMorph look and the "solid = hard edge, gas = soft edge" contrast.
- Water: transparency curve opaque-to-clear (0.2 -> 1) over a short life, gravity acceleration (about -30 to -50 studs/s² on Y), Squash 1-2 on falling droplets, LightEmission 0-0.2 (water reflects, it does not glow). Rings: Disc-shaped flat quads that grow 0.5 -> 3 studs and fade.
- Sea glass (vs water): same teal family but frosted and hard: cube chips with RotSpeed, transparency held at ~0.35 then cut, a near-white highlight voxel, no stretching. Glass "reads" from a white edge glint, water from motion and drip.
- Fire / forge: LightEmission 1 (additive), colour over life white-yellow -> orange -> deep red-brown, size over life shrinking 100% -> 30%, upward Acceleration with mild Drag, randomized RotSpeed and lifetime (0.6-1.4 s) for flicker; smoke as a separate non-additive emitter (LightEmission 0, LightInfluence 1) in warm grey. Sparks: VelocityParallel + Squash 2-4 streaks, gravity, very short life (0.25-0.5 s).
- Gold: the read is in contrast, not glow. Keep the body Foil/Metal with LightEmission 0 effects; add 1-3 star glints (4-point star flipbook Grid2x2) that pop in 0.05 s and fade in 0.25-0.35 s, then rest 1.5-4 s; falling gold-leaf flakes flutter (RotSpeed 90-200 deg/s, Drag 3-5, slow fall).
- Aurora: Beams with a soft vertical gradient (green-teal low, violet edge), TextureMode Wrap with very slow scroll, CurveSize oscillating on a 6-10 s sine; nothing on an aurora finish should blink. Motes that drift upward slowly (0.5-1 stud/s, 3-5 s life) and fade in and out over a second, echoing the slow oxygen decay.

### Gaps
- No authoritative source gives frame timings for stylized gold glints or sparkles; the glint timings above are proposals to test.
- I could not confirm from current docs the keypoint limit for ColorSequence/NumberSequence (commonly cited as 20) or a PointLight Range maximum (commonly cited as 60 studs); the docs pages fetched do not state them.

## 3. Element design sheets: blocky rod silhouette, palette, motion, particles, light, three cost tiers, and cast / bite / catch moments

### Takeaway
Each finish needs a silhouette change, not just a recolour, so it is recognisable on another player at 30-60 studs: Tidal Glass = a breaking-wave hook and stacked sea-glass float reel; Ember Forge = an anvil guard and pleated bellows reel; Royal Gold = a crown pommel, coin-stack reel and set jewel tip; Club Aurora = a hexagonal ice-crystal reel and floating prism tip trailing light ribbons; Pearlescent = the stock silhouette with a slow mother-of-pearl sheen only. Effects escalate in three render-cost tiers that also map onto the existing Low VFX / low-end profile.

### Cited Findings
- Shape and profile are a primary identifier — [Game Developer, VFX as game design tools](https://gamedeveloper.com/design/vfx-as-game-design-tools-the-ludology-of-vfx-in-god-of-war-ragnarok-and-halo-infinite)
- Dominant colour plus small desaturated complement; mid values; peaks only at impact — [VFX Apprentice, LoL tips](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)
- Rod contract (Handle + Grip, one Tip, optional Reel on Motor6D spun about X, points -Z) and Neon-parts-take-accent rule — [CLAUDE.md](D:/CODE/reel-it-in/CLAUDE.md); [FishingVisualController.luau L398-413](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau)
- Existing palette anchors and reserved UI / rarity hues — [Monetization.luau](D:/CODE/reel-it-in/src/shared/Config/Monetization.luau); [Tokens.luau](D:/CODE/reel-it-in/src/client/UI/Tokens.luau)
- Particle budget anchor: mobile cap ~100 particles/s, Grotto 22/s — [CLAUDE.md](D:/CODE/reel-it-in/CLAUDE.md)
- Saturated-red test for flashing: R/(R+G+B) >= 0.8 — [W3C, Understanding SC 2.3.1 (WCAG 2.2)](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html)

### Inferences (all designs below are original proposals)

Shared tier definitions (proposed; render cost, not price):
- T1 "Rod" (always on, also under Low VFX / low-end): silhouette parts, material, Neon accent voxels, slow colour/transparency tween on 1-3 parts, at most one PointLight (Range 4-6, Brightness <= 1) and only on the local player's rod or the nearest few.
- T2 "Ambient" (default quality, within ~70 studs, matching the first pond LOD step): one ambient emitter on the rod at 3-8 particles/s, the cast Trail, the bite tell.
- T3 "Showcase" (local player always; others within ~40 studs; off in Low VFX): a player-level effect (hands / feet / back), one-shot catch burst (<= 40 particles via `Emit`), a short light pop.
- Budget check: 6 players x T2 (<= 8/s) = <= 48 particles/s plus one T3 catch burst at a time keeps well under the ~100/s mobile cap.
- Price ladder within T2/T3: Tidal Glass ~4/s ambient, burst 20; Ember Forge ~6/s, burst 30; Royal Gold ~6/s plus glints, burst 40; Club Aurora 2 Beams + ~3/s motes, burst 25 + 2 s curtain. Pearlescent: T1 only.

#### A. Tidal Glass (99 Robux) — water / sea glass, "Breakwater"
Silhouette (blocky):
- Handle: rope-wrapped grip (alternating light/dark sand voxels at a slight stagger), a sea-glass pebble butt cap (flattened 2x2x1 voxel cluster, frosted).
- Guard: a breaking-wave hook — 4 stepped voxels curling forward and over toward -Z, like a cresting wave, white foam voxel on its lip.
- Reel: stacked sea-glass "float" — three discs of decreasing size in three glass tints (teal, sea green, pale aqua); spins as a unit.
- Blank: frosted glass segments with darker teal node rings every ~1.2 studs (bamboo-like rhythm), a thin core voxel line visible through the glass.
- Tip ornament: a small curled wave hook cradling a 3-voxel teardrop "droplet" (Neon accent), the droplet hanging just below the `Tip` attachment.
Palette (RGB):
- Glass body (120,214,230) [existing]; deep node teal (28,110,130); sea-glass green (130,200,170); foam highlight (225,250,246); rope sand (214,196,150) as the warm complement; accent / droplet (170,245,255) [existing]; light colour (140,230,255).
- Stay paler and greener than Lagoon (40,178,226) and Rare (56,150,255) so it never reads as UI info or a Rare glow.
Motion character: gentle, gravity-led, falling. Drips fall (accelerate down), rings spread outward and slow. Idle period 3-4 s.
Particle shapes: 3-voxel teardrop drips (Squash 1.5, VelocityParallel), flat square ripple rings (Disc, growing), frosted cube "glass chips", round bubbles only in the catch burst.
Light: PointLight (140,230,255), Range 4, Brightness 0.6, no flicker.
Tiers:
- T1: Glass material on blank and reel, Neon droplet; a caustic-like slow transparency shimmer on the droplet (0.1 <-> 0.3 over 3 s).
- T2: a drip from the tip droplet every 1.5-3 s (falls 0.6 s, small ring where it would land is skipped when over water to keep the bobber area clean); 2-4/s tiny bubbles rising inside the reel stack.
- T3 player: wet-footstep ripple rings on the ground (one per step, 0.5 s, only while walking); on catch, a small seafoam ring around the feet.
Moments:
- Cast: the tip leaves a pale aqua Trail (Lifetime 0.25 s, WidthScale 1 -> 0) for the first ~0.4 s of the line's flight; the landing splash keeps its normal shape and colour (it is a primary signal), at most a few teal chips added at the rim.
- Bite: the tip droplet swells (scale 1 -> 1.3 over 0.15 s) and drips once — a small tell at the rod, nowhere near the "!".
- Catch: a crown splash of 12-20 frosted glass chips and bubbles around the player's hands (pop within the first 0.1 s, fall and fade by 0.9 s), one soft light pop (Brightness 0.6 -> 1.2 -> 0 over 0.4 s).

#### B. Ember Forge (149 Robux) — fire / blacksmith forge, "Bellows & Anvil"
Silhouette (blocky):
- Handle: dark leather wrap with two riveted iron bands (rivet voxels proud of the surface), squared iron pommel.
- Guard: a miniature anvil (flat top, stepped waist, horn pointing toward -Z) — the most readable forge icon at distance.
- Reel: a bellows — two flat wooden plates with 3-4 pleated "accordion" voxel ribs between them and a short nozzle pointing up the blank; on spin, the ribs compress and expand (pulse scale) instead of rotating alone.
- Blank: blackened iron, square-section, with a single thin glowing seam (Neon) running along one side like a cooling crack; seam intensity strongest near the handle and fading toward the tip.
- Tip ornament: a pair of tongs (two L-shaped voxel arms) gripping one glowing coal cube.
Palette (RGB):
- Forge iron (58,44,40) [existing]; soot (30,26,26); leather (96,60,40); heat ramp for seam / coal / embers: white-hot (255,240,190) -> yellow (255,196,80) -> orange (255,120,48) [existing accent] -> deep ember (170,52,28); smoke (78,70,68); cool complement in smoke tint (90,96,110); light colour (255,150,70).
- Red-flash check: (170,52,28) gives R/(R+G+B) = 0.68 and (255,120,48) = 0.60, both under the 0.8 saturated-red test; never let a flickering ember go to pure deep red such as (200,30,10) = 0.83.
- Keep the coal core yellow-white rather than orange so the tip does not read as the Legendary rarity orange (255,150,36).
Motion character: rising, accelerating upward, irregular flicker; sparks are fast and ballistic (up then down).
Particle shapes: square ember motes (additive, shrink as they rise), streak sparks (VelocityParallel, Squash 2-4, gravity), soft soot puffs (non-additive, grey).
Light: PointLight (255,150,70), Range 5, Brightness 0.8, slow "breathing" 0.7 <-> 0.9 on a 1.5-2.5 s random walk (no strobing).
Tiers:
- T1: Slate/iron materials, Neon seam and coal with a slow heat breath (Color tween between orange and yellow over ~2 s).
- T2: 4-6/s embers rising off the coal (life 0.8-1.4 s, Acceleration +6 Y, slight sideways drift, size 0.25 -> 0.05); one soot puff from the bellows nozzle on each reel pulse.
- T3 player: occasional embers lifting from the hands and shoulders (1-2/s) and a faint warm rim light on the character at night; on catch, a heat glow on the held fish for 0.5 s.
Moments:
- Cast: the bellows gives one hard puff (soot + 6-10 sparks) at the moment of release — the anticipation is the bellows compressing for ~0.12 s before the swing.
- Bite: the seam heats from orange to white-yellow over 0.3 s (a "metal heating" tell on the rod only).
- Catch: a hammer-strike spark fountain from the anvil guard (20-30 sparks, pop in the first 0.08 s, ballistic, gone by 0.6 s), one light pop, then a short white "quench" steam puff (soft, non-additive) as the fish lands in hand.

#### C. Royal Gold (199 Robux) — gold leaf / royalty, "Sovereign"
Silhouette (blocky):
- Pommel: a crown — a square ring with 4 stepped points at the butt of the handle, a small jewel voxel on the front point.
- Handle: deep royal-blue velvet wrap with gold cord spirals (diagonal gold voxel stripes, few and wide).
- Guard: a flared gold collar with two stepped "wings" (scroll-like), symmetrical.
- Reel: a coin-stack — 3 thick gold discs with milled edges (alternating notch voxels) and an embossed face boss; reads as "money" at a glance.
- Blank: gold with evenly spaced raised bands; between bands, plain gold so glints have quiet space.
- Tip ornament: a cut sapphire (two rotated cubes for a faceted octahedron) held in a three-prong gold setting.
Palette (RGB):
- Gold (232,184,72) [existing]; deep gold shadow (150,100,30); highlight (255,230,140) [existing accent]; glint white (255,250,228); royal blue velvet (36,48,110); sapphire (60,110,230); light colour (255,214,130).
- Gold vs blue is the complementary pair (dominant gold, small blue). Keep the jewel blue rather than red (red jewels plus glints approach the red-flash rule) and rather than magenta (Mythic).
- Collision to manage: Sun (255,200,48) is the Gold currency colour. The rod being gold is thematic, but catch confetti should be paler leaf gold (255,226,150) and must not look like a Gold-earned pop-up.
Motion character: stately and still; the body never moves, glints punctuate it; flakes fall slowly and flutter.
Particle shapes: 4-point star glints (Grid2x2 flipbook), thin square gold-leaf flakes (rotating), a few coin discs only in the catch burst.
Light: PointLight (255,214,130), Range 4, Brightness 0.5 — gold reads from contrast, so keep light low.
Tiers:
- T1: Foil/Metal materials, blue velvet; one specular "sweep" (a Neon bar voxel that travels along the blank, or a colour tween band) every 4-6 s.
- T2: 1-3 star glints at random points on crown, reel edge and jewel (pop 0.05 s, fade 0.3 s, rest 1.5-4 s), staggered so two never fire together; 1-2/s tiny leaf flakes drifting off the reel.
- T3 player: a faint gold dust settling around the feet when standing still for > 3 s; on catch, a crown-shaped halo ring (5 points) above the head for 1.2 s.
Moments:
- Cast: a single glint travels from the crown to the jewel along the blank (0.3 s) as the line leaves the tip.
- Bite: the jewel catches one glint (one flash only).
- Catch: gold-leaf shower (30-40 flakes, pop in the first 0.1 s, slow flutter down over 1.2 s), a few coin discs tumbling, the crown halo.

#### D. Club Aurora (Angler's Club subscription) — aurora borealis, "Skyweaver"
Silhouette (blocky):
- Handle: pale birch / snow-white wrap with dark knots; a small star-shaped (plus-shaped voxel) butt cap.
- Guard: two crescent ice shards curving forward on either side of the blank.
- Reel: a hexagonal ice-crystal disc (flat hex of voxels, translucent) with a darker core; spins slowly even at rest.
- Blank: deep night-violet with 3-5 tiny bright "star" voxels embedded at irregular spacing.
- Tip ornament: a floating prism crystal (octahedron from two rotated cubes) hovering 0.3 studs off the tip, bobbing slowly; two Beam ribbons trail from it back along the blank and curl up into the air.
Palette (RGB):
- Night violet (92,70,168) [existing]; deep night (34,28,78); aurora green-teal (120,255,214) [existing accent]; mint (100,230,170); violet fringe (160,110,255); upper lilac (220,170,255); star white (240,250,255); light colour (120,240,210), very dim.
- Avoid pink-magenta (255,70,170) = Mythic, and pure green (88,212,96) = Uncommon: keep the aurora green shifted toward teal and the fringe toward violet/lilac. This follows the real structure (green dominant, purple lower edge, softer upper colour).
Motion character: slow, drifting, horizontal sway with a vertical lift; fades in and out over ~1 s, never snaps.
Particle shapes: soft-edged Beam curtains (vertical gradient texture, Wrap mode, slow scroll), small square ice motes that rise slowly, star sparkles only in the catch.
Light: PointLight (120,240,210), Range 4, Brightness 0.4, colour slowly cycling teal -> violet over 8-12 s.
Tiers:
- T1: translucent ice reel and prism, Neon star voxels; slow prism bob (0.15 studs, 4 s period) and colour drift teal -> violet (10 s).
- T2: two Beam ribbons from the prism (Width 0.4 -> 0, CurveSize oscillating on a 6-10 s sine, Transparency 0.4 -> 1 along the length); 2-3/s rising ice motes.
- T3 player: a faint ribbon that loops loosely around the player's shoulders while idle (one Beam between two attachments on the character, very transparent); on catch, the curtain.
Moments:
- Cast: the two ribbons stream out after the line and retract over 0.6 s.
- Bite: ribbons speed up and brighten slightly (scroll x2, transparency -0.15) for the duration of the bite — a "the sky stirs" tell that never blinks.
- Catch: a 2 s aurora curtain rises behind the player (one wide Beam, 6-8 studs tall, fades in 0.3 s, holds, fades out 1.2 s) with 10-20 small star sparkles.

#### E. Pearlescent (earned, never sold) — subtler than every paid finish
- Silhouette: the stock rod shape (no new parts), so paid finishes keep the distinct silhouettes and the earned finish reads as status, not as a cheaper copy of a paid one.
- Palette: pearl base (236,232,226) [existing]; sheen mint (150,236,220) [existing accent]; sheen lilac (214,204,240); sheen peach (246,220,204).
- Effect: T1 only — a slow iridescent colour drift on the Neon/accent voxels through mint -> lilac -> peach over 10-12 s, and one soft glint at the tip every 6-10 s. No particles, no light, no player effect, no custom cast/bite/catch moments (it uses the default splash and catch). This keeps it clearly below Tidal Glass in visual weight, as the brief requires, and keeps paid items visibly distinct from earned ones (Experience Designer rule in [CLAUDE.md](D:/CODE/reel-it-in/CLAUDE.md)).

#### Implementation notes (proposed)
- `applySkin` today overwrites material and colour on every part of whatever rod model is equipped; distinct silhouettes need either per-finish ornament models (e.g. `ReplicatedStorage.Assets.RodFinishes.<SkinId>` with `Guard`, `Reel`, `TipOrnament`, `Pommel` parts welded at named attachments on each rod) or per-finish rod variants. A finish that adds parts should attach them to the existing `Grip` / `Tip` / `Reel` contract so every rod tier can wear it.
- Effects should be keyed off the existing `FishingState` (Idle / Waiting / Biting) and `RodSkin` attributes, so every client draws other players' finishes without server parts, as the visual rules in CLAUDE.md require.

### Gaps
- No reference found for how players perceive or value these specific shapes; silhouettes and timings must be judged in a playtest at phone size (smallest Device Simulator preset) and at 30-60 studs.
- Particle counts above are proposals; they have not been profiled on a device.

## 4. Layering so the bobber and bite "!" stay readable, and a 6-player server is not noisy

### Takeaway
Treat the bobber, line and bite "!" as the only primary signals: finish effects stay at the rod and the player, use mid values and low opacity, never use Foam-white or Coral-red near the waterline, go quiet while the line is out, and drop to T1 for other players beyond a short radius.

### Cited Findings
- Primary vs secondary hierarchy; don't stack too many alpha shapes; keep effects short to avoid clutter and overdraw — [VFX Apprentice, LoL tips](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)
- Dissipation phase: "Low Contrast, Low Opacity", and keep it brief — [80.lv, VFX staples](https://80.lv/articles/vfx-staples-shape-color-and-motion/)
- `ZOffset` lets emitters render in front of or behind each other/their parent without changing on-screen size — [Roblox docs, Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)
- Beam quality varies with graphics level; test at lowest and highest quality levels — [Roblox docs, Beams](https://create.roblox.com/docs/effects/beams)
- The "!" is Foam with an Ink outline and a Coral or rarity-coloured glow; the rarity glow is only for the local player — [FishingVisualController.luau L112-123](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau)
- Project LOD distances (70 / 150 / 260 / 320 studs) and the low-end profile implying Low VFX — [CLAUDE.md](D:/CODE/reel-it-in/CLAUDE.md)

### Inferences (proposed rules)
- Spatial rule: no finish particle is emitted beyond the `Tip` attachment toward the water, and the line itself is never tinted; the splash keeps its shape and base colour. The bobber zone (about a 4-stud radius around the bobber) gets no finish effects at all.
- Colour rule: no finish effect uses Foam-white (255,248,232) or Coral (255,94,86) in large or bright areas near the waterline, and no finish uses a rarity hue as its dominant colour, because the "!" glow already uses those to carry rarity.
- State rule: while `FishingState` is Waiting or Biting, ambient T2 emission drops to ~50% and T3 player effects pause; the only finish change during Biting is the small at-the-rod tell. Catch effects play after the reel result, when the "!" is gone.
- Ownership rule: local player gets T1-T3; other players get T2 within ~70 studs (first LOD step) and T3 catch bursts within ~40 studs at half count; beyond 70 studs, T1 only; Low VFX = T1 for everyone.
- Value rule: ambient emitters use LightEmission <= 0.5 and transparency >= 0.4 so they sit in mid values; only the catch pop reaches full brightness, for under 0.2 s.
- Stagger rule: randomize phase per player (glints, drips, ember puffs) so six finishes never pulse in sync, which would read as one big flash.

### Gaps
- No public data found on Roblox-specific overdraw cost of additive particles on phones; needs MicroProfiler / device testing (the `rbx-perf-profiling` skill exists for this).

## 5. Photosensitivity: keep looping effects below flash thresholds (WCAG 2.3.1, Harding / broadcast guidance)

### Takeaway
Keep every repeating effect at or below 1 Hz with soft transitions, never exceed 3 flashes in any one second in any screen region (counting all six players' effects together), never flash to or from saturated red, keep any banded aurora texture to five or fewer soft light-dark pairs, and make catch pops single events, not strobes.

### Cited Findings
- WCAG 2.3.1 (Level A): nothing flashes more than three times in any one-second period, or the flashing is below the general flash and red flash thresholds — [W3C, Understanding SC 2.3.1 (WCAG 2.2)](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html)
- General flash: "a pair of opposing changes in relative luminance of 10% or more of the maximum relative luminance (1.0)" where the darker image is below 0.80; red flash: "any pair of opposing transitions involving a saturated red", with saturated red defined as R/(R+G+B) >= 0.8 and a chromaticity difference > 0.2 — same source
- Area condition: combined flashing area must not exceed 0.006 steradians within any 10-degree visual field (about 25% of that field), estimated as a 341 x 256 px rectangle at 1024 x 768 — same source
- WCAG 2.1 points to the ITU-R BT.1702 industry definition (luminance change of 20 cd/m² or more where the darker image is below 160 cd/m²) — [W3C, WCAG 2.1 Understanding 2.3.1](https://www.w3.org/WAI/WCAG21/Understanding/three-flashes-or-below-threshold); [ITU-R BT.1702](https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.1702-0-200502-S!!TOC-HTM-E.htm)
- SC 2.3.2 (AAA) bans anything flashing more than three times per second regardless of threshold — [W3C, Three Flashes](https://www.w3.org/WAI/WCAG21/Understanding/three-flashes.html)
- Pattern guidance (Epilepsy Foundation of America consensus): stripes that change direction, oscillate, flash or reverse should show no more than five light-dark pairs; unchanging or smoothly drifting patterns no more than eight stripes (conditions: > 0.006 sr, lightest stripe > 50 cd/m², shown >= 0.5 s); most dangerous flash band 5-30 Hz; "For some people, however, flashing/blinking can cause symptoms at less than 3 Hz"; reduce contrast for animated content; avoid fully saturated reds in flashing content — [MDN, Web accessibility for seizures and physical reactions](https://developer.mozilla.org/en-US/docs/Web/Accessibility/Guides/Seizure_disorders)
- Epilepsy Action: reduce the total number of flashes even under threshold, avoid fully saturated reds in flashing content, provide a way to stop flashing content, and note that the Harding test does not catch every trigger — [Epilepsy Action, accessible visual content](https://epilepsy.org.uk/?p=110779)
- UK broadcast rule 2.12 requires precautions to keep risk low for viewers with photosensitive epilepsy; Ofcom's guidance note covers flashing images and regular patterns; the Harding test is used to check footage — [Ofcom Broadcast Code Section 2](https://www.ofcom.org.uk/__data/assets/pdf_file/0020/132077/Broadcast-Code-Section-2.pdf); [ASA, flashing images in advertising](https://www.asa.org.uk/news/flashing-images-in-advertising.html)

### Inferences (proposed rules for the finishes)
- Loop ceiling: every idle loop (sheen, breath, bob, colour drift, ribbon sway) at or below 1 Hz with eased (sine) transitions, not on/off steps. Most sheets above use 0.1-0.5 Hz.
- Glints and sparks: a glint is one flash (rise + fall). Limit to one glint per rod at a time with >= 1.5 s rest; since small rod glints occupy far less than 25% of a 10-degree field they also pass the area condition, but the per-rod limit keeps six rods together well below 3/s in any region.
- Catch pop: one light/brightness pop per catch (<= 0.4 s), no repeating flashes; the catch burst's brightness peak occurs once.
- Ember Forge: flicker by size, position and slow colour tween, not by brightness strobing; keep every flickering colour under the saturated-red ratio (all palette values above are 0.60-0.70).
- Club Aurora: ribbon textures use soft gradients with at most 5 visible light-dark bands, low contrast, and a slow single-direction scroll (the "smoothly drifting" case), never oscillating stripe reversals.
- Low VFX should also serve as the reduced-motion option (disables T2/T3 motion), since the sources recommend letting users stop animated content.

### Gaps
- Ofcom's guidance note PDF (gn_flash.pdf) returned HTTP 403, so its exact pattern and red rules were taken from MDN's quotation of the EFA consensus and from the W3C pages rather than from Ofcom directly. No Harding / PEAT run has been done on any capture of these effects; a recorded playtest clip of a 6-player catch should be run through a flash-analysis tool before shipping.
