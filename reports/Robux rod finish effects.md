# Sell Silhouettes, Then Ration the Sparkle

Reel It In should make each paid finish a different object first and a light show second: a blocky silhouette that names its element from 30-60 studs away, with a small, rationed set of effects that grows one kind of feedback per price step. **Tidal Glass (99) is a new object** with a modest catch splash. **Ember Forge (149) adds motion and sound**: a cast trail, a rod-only bite tell and a spark burst. **Royal Gold (199) adds the player and a transformation moment**: an idle effect on the character and a crown halo on catch. **Club Aurora uses a different technique, Beam ribbons and an aurora curtain**, so it sits beside Royal Gold rather than above it. The evidence for "shape over tint" is strong: Riot moved skin budgets to changes players actually notice, and recolours sold at premium prices are the most common cosmetic-value complaint. The evidence for the effect limits is just as firm. Roblox caps an emitter at 100 particles/s on mobile and drops flipbooks on low-memory phones, and the Xbox and WCAG flash rules set a hard ceiling of three flashes per second. In practice that means about 12 live particles per player, loops at or below 1 Hz, nothing on or near the bobber or the bite "!", and a per-viewer "other players' rod effects" setting whose Reduced level still shows the silhouette. Every particle count, timing and palette below is a design proposal. None has been profiled on a phone, run through a flash analyser or tested with players, and no sales data shows how much a new model outsells a recolour. **Status (2026-12-18): built.** `tools/studio/BuildGear.luau` builds the four signature finish models into `Assets/RodFinishes`, `FishingVisualController` now wears the finish model instead of recolouring the earned rod (a rarity-coloured `RodTierGem` keeps the earned tier visible), and `client/Visual/FinishFx` + `Config/FinishFx` draw the tiered rod and player effects. The shipped values differ from some proposals below (for example Royal Gold's crown is persistent rather than a catch-only halo); `Config/FinishFx.luau` is the source of truth. The per-viewer effects setting is not built yet.

## Each price step must add a new kind of feedback, not a brighter tint

Successful cosmetic ladders climb by adding layers of feedback. At Valorant's ladder (Select 875, Deluxe 1275, Premium 1775 VP, with Exclusive and Ultra above) ([Riot Support](https://support.riotgames.com/en-us/valorant/store/price-tiers-for-skins-in-valorant)), secondary guides describe Select as **simple reskins with no animation or sound**, Deluxe as better visuals, Premium as **animations plus sound effects**, and the top tiers as equip animations, finishers and variants that are "basically different weapons" ([EarlyGame, 2022](https://earlygame.com/valorant/skin-tiers-explained); [Beebom](https://beebom.com/valorant-skins-bundles-tiers-prices/amp)). Those guides disagree about Exclusive versus Ultra, so treat the exact boundaries as loose. Riot's own lesson on League skins is more useful. Players said they did not notice tweaks to walk and idle animations, so **Riot moved Legendary budget to changes "mains will see"**, such as a weapon turning into a mount. Riot also found that sales alone hid dissatisfaction and now pairs purchase rates with sentiment surveys ([Riot, State of Skins and Events, 2020](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)). The other side of the evidence is backlash against recolours. Overwatch 2's recoloured skins were called "misleading" and "scummy" when they were promoted as new items ([Dexerto](https://dexerto.com/overwatch/overwatch-2-store-slammed-for-scummy-promotion-of-recolored-skins-2844909)), and an Apex recolour priced like a top-tier item was called "a new low" ([Game Rant](https://gamerant.com/apex-legends-recolored-skins-overused-less-good/)). In Reel It In's own genre, Fisch's rod skins are pure reskins that "change nothing about luck, lure, or resilience". They come from crates, events and mastery quests, not from a tiered Robux ladder ([Sportskeeda](https://sportskeeda.com/roblox-news/all-rod-skins-unlock-fisch)), so a structured ladder of shaped finishes would stand out rather than copy a genre norm.

Before this change the finishes were exactly the kind of item that draws that backlash. `applySkin` set every non-Neon part to one colour and material and every Neon part to one accent ([FishingVisualController.luau](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau)). That meant a 199-Robux Royal Gold rod was a gold-tinted copy of whatever rod the player already owns. Applied to the three passes and the Club, the industry layering gives this ladder:

| Finish | Price | What the step adds | Rod, always on | Player effect | Signature catch |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Pearlescent (earned) | Tide Pearls | status, not spectacle | stock shape, slow mint-lilac-peach sheen, one tip glint every 6-10 s | none | default |
| Tidal Glass | 99 | a new object | sea-glass blank, wave hook, glass float reel, ~4 particles/s drips and bubbles | ring of seafoam at the feet on catch only | 12-20 frosted chips and bubbles, one soft light pop |
| Ember Forge | 149 | + motion and sound | anvil guard, bellows reel, glowing seam, ~6/s rising embers, cast trail | 1-2 embers/s lifting from the hands while holding | 20-30 hammer-strike sparks, then a steam "quench" puff |
| Royal Gold | 199 | + player presence and transformation | crown pommel, coin-stack reel, jewel tip, star glints and gold-leaf flakes | gold dust settles round the feet after 3 s standing still; optional 2-3 colourways | 30-40 leaf flakes, a few coins, a crown halo over the head for 1.2 s |
| Club Aurora | Club (120/mo fallback) | a different technique, not more particles | ice-crystal reel, floating prism tip, two Beam ribbons, ~3/s motes | faint ribbon looped round the shoulders while idle | a 2 s aurora curtain rising behind the player, 10-20 star sparkles |

The figures come from the design sheets in the research notes and Riot's noticeability principle. They are proposals, not measured values. One choice needs defending. The elemental design sheets gave every paid finish a persistent player effect, while the tiering analysis kept persistent effects for the 199 tier and the Club. This report keeps each tier's player effect proportional to its price. At 99 the player effect is a one-shot on catch. At 149 it is a sparse ambient effect on the hands. At 199 it is a full idle presence plus a transformation. That follows Riot's rule that **scale should match importance**: when the weakest item is as loud as the strongest, players lose their sense of delight ([VFX Apprentice, League VFX style guide tips](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)). Club Aurora's value should come from being different and from having a regular content cadence, the two things Roblox's subscription guidance stresses ([Roblox, Subscription design](https://create.roblox.com/docs/production/game-design/subscription-design)). If the Club advertises a monthly-changing element, that element has to ship every month, because Roblox requires subscriptions to **honour their described benefits and not revoke them behind the scenes** ([Roblox, Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)).

Selling these items honestly needs three things beyond the Robux-only rule. First, the store should say what each finish does (new shape, trail, catch burst, player effect) rather than lean on rarity-style tier names. Fortnite's removal of its visible rarity tiers became a pricing-trust argument ([PC Gamer](https://www.pcgamer.com/games/battle-royale/epic-removes-the-item-rarity-system-from-fortnite-but-some-fans-aint-happy-and-think-its-trying-to-gouge-players)), and rarity names would also collide with creature rarities. Second, prices must stay fetched, never literal. **Passes are regionally priced by default through Managed Pricing**, and hard-coded prices show the wrong number ([Roblox, Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing)). The catalog already treats `fallbackRobux` as display-only until `GetProductInfoAsync` returns ([Monetization.luau](D:/CODE/reel-it-in/src/shared/Config/Monetization.luau)). Third, no false urgency: Roblox bans fake scarcity and countdowns that restart on their own ([Roblox, Monetization](https://create.roblox.com/docs/production/monetization.md)). Roblox itself does not ban pay-to-win, so the project's stricter rule is a choice the effects must also respect visually. No sparkle should appear before the rarity roll, and a "Cosmetic only" label should sit on every finish.

## Four silhouettes that name their element at 50 studs

Shape and profile are the main way players identify an effect or object ([Game Developer, VFX as game design tools](https://gamedeveloper.com/design/vfx-as-game-design-tools-the-ludology-of-vfx-in-god-of-war-ragnarok-and-halo-infinite)). At phone size each element reads from one or two signature cues, so every finish should be built around its cue.

**Water reads from motion under gravity.** That means rounded droplets, ripples that spread out, and bubbles that shrink as they move with the flow, with round edges only ([VFX Apprentice, stylized water](https://www.vfxapprentice.com/blog/how-to-draw-stylized-water)). Sea glass differs from water by hard faceted edges and a white edge glint. Tidal Glass should therefore pair falling teardrop drips (Roblox `Squash` stretches particles vertically ([Roblox, Particle emitters](https://create.roblox.com/docs/effects/particle-emitters))) with frosted cube chips that tumble but never stretch.

**Fire reads from additive glow on a white-yellow core** that shifts through orange to red. Flames rise, narrow and flicker irregularly, and smoke is layered underneath for depth ([VFX Apprentice, fire FX](https://www.vfxapprentice.com/blog/everything-know-about-fire-fx)). Size should shrink as particles rise ([gamedev.net](https://gamedev.net/tutorials/visual-arts/creating-fire-in-a-particle-editor-r2609)), and smoke should not glow ([PremiumBeat](https://www.premiumbeat.com/blog/vector-fire-effects)).

**Gold reads from contrast, not glow.** A quiet metal body needs a few sharp, short glints, so Royal Gold should keep its light low and spend its budget on timing.

**Aurora reads from slow, soft curtains.** Oxygen's green line decays over about 0.7 s and its red line over 107 s, which is why aurorae fade gradually ([Wikipedia, Aurora](https://en.wikipedia.org/wiki/Aurora)). Nitrogen's blue and red mix to a purple lower fringe on a green curtain ([NPS](https://home.nps.gov/articles/-articles-aps-v8-i1-c9.htm)). Nothing on Club Aurora should blink. Its ribbons should be green-teal with a violet lower edge, scrolling slowly in one direction.

The uncommitted BuildGear models already match these sheets closely ([BuildGear.luau](D:/CODE/reel-it-in/tools/studio/BuildGear.luau)):

- **Tidal Glass:** a frosted prism blank, a breaking-wave curl, a conch pommel and a glass-flanged reel.
- **Ember Forge:** an anvil guard, a bellows reel, a hammer-head pommel and glowing seams.
- **Royal Gold:** a sceptre with a crown pommel, a twisted gold blank with sapphire insets and an orb reel.
- **Club Aurora:** a night-violet spire with frost shards, aurora bands and a halo reel.

The design work that remains is palette discipline against the game's reserved colours. The bite "!" is Foam white with an Ink outline and a Coral or rarity-coloured glow ([FishingVisualController.luau](D:/CODE/reel-it-in/src/client/Controllers/FishingVisualController.luau)). Sun yellow means Gold currency, Lagoon means info, and Uncommon green, Rare blue, Legendary orange and Mythic magenta carry rarity ([Tokens.luau](D:/CODE/reel-it-in/src/client/UI/Tokens.luau)). Each finish needs its own adjustment:

- **Tidal Glass:** keep it paler and greener than Lagoon (40,178,226) and Rare (56,150,255).
- **Ember Forge:** keep the coal core yellow-white rather than Legendary orange (255,150,36).
- **Royal Gold:** use pale leaf gold (255,226,150) for catch confetti so it never looks like a Gold-earned pop-up.
- **Club Aurora:** shift the green toward teal and the fringe toward violet, away from Uncommon (88,212,96) and Mythic (255,70,170).

Each palette should also follow Riot's dominant-plus-complement rule: one theme colour with a small, desaturated complementary accent ([VFX Apprentice](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)). That gives teal with warm sand, orange with soot-blue smoke, gold with royal blue, and green-teal with violet. One BuildGear detail needs care. The Royal Gold crown carries a ruby. A static ruby is fine, but glints should fire on the sapphires and crown points, never on the ruby. A brightness flash involving saturated red is the one colour case the flash rules single out (see the last section).

## Spend effects on cast and catch; never touch the bite

Riot's style guide splits every effect into **primary elements that carry the gameplay signal** (high value, sharp, opaque) and **secondary flavour** (lower value, lower opacity, soft, slow) ([VFX Apprentice](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)). In a fishing loop the primary signals are the bobber, the line and the bite "!". So a finish is secondary by default and only gets a primary moment at the cast and the catch. This lines up with the weapon-skin pattern, where the top tiers stand out on equip and finisher moments rather than through constant ambient effects ([EarlyGame](https://earlygame.com/valorant/skin-tiers-explained)). It also lines up with players' complaints that other players' constant effects make games "unplayable" by hiding mechanics ([Dexerto, Diablo 4](https://dexerto.com/diablo/other-player-effects-make-diablo-4-unplayable-according-to-fans-2860313)). No fishing-specific study exists, so the moment map below is inferred from those patterns.

**Hold and show-off** are high-value but should stay quiet: the silhouette does the work, with only a slow ambient shimmer.

**The cast** is the first primary moment. A tip Trail with a 0.25-0.4 s lifetime only draws while its attachments move, so it is free when the rod is still ([Roblox, Trail](https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/reference/engine/classes/Trail.yaml)). It is paired with one signature beat:

- **Ember Forge:** the bellows compresses for about 0.12 s, then puffs out soot and sparks. Even one frame of anticipation helps readability ([80.lv](https://80.lv/articles/tips-on-making-fluid-and-powerful-animations)).
- **Royal Gold:** one glint runs from the crown to the jewel.
- **Club Aurora:** the ribbons stream after the line and retract.

**While the line is out**, ambient emission should drop to about half and player effects should pause.

**The bite is undecorated at the water.** A finish may give one small tell at the rod only, so the "!" stays the only signal at the waterline:

- **Tidal Glass:** the tip droplet swells and drips once.
- **Ember Forge:** the seam heats from orange to white-yellow.
- **Royal Gold:** the jewel catches a single glint.
- **Club Aurora:** the ribbons scroll faster without blinking.

A 4-stud radius around the bobber gets no finish particles. The splash keeps its normal shape and colour, and no finish uses Foam white or Coral near the waterline.

**The catch is the payoff.** It plays after the reel result, when the "!" has already gone. It uses Riot's three-stage timing: the effect fully activates within the first quarter of its life, then fades briefly ([VFX Apprentice](https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips)). Scaling the burst by the creature's rarity (bigger on Rare and up, biggest on Mythic or Colossal) ties the cosmetic to the player's earned result. Because the burst fires only after the server has rolled and validated the catch, it celebrates luck without implying the rod caused it.

Player effects attach to parts every rig has. Roblox now makes AnimationConstraint the default R15 joint and warns that editing `RigAttachment.CFrame` "disrupts animation retargeting and causes performance issues" ([Roblox, AnimationConstraint](https://create.roblox.com/docs/reference/engine/classes/AnimationConstraint.md)). So FinishFx should create its own Attachments under `HumanoidRootPart` (feet rings, dust, the halo, the Club ribbon) and use the rod's own `Tip` and `Handle` for rod effects. Any extra part should be `Massless` and non-colliding, so it never disturbs the physical joints the Avatar Joint Upgrade adds ([DevForum](https://devforum.roblox.com/t/avatar-joint-upgrade-for-physically-simulated-character-movement-is-now-live/4298561)). Effects should be keyed by player and rebuilt on `CharacterAdded`, because other avatars stream out and back in.

A feet ring is four curved Beams between attachments on a circle, using the standard Bezier quarter-circle constant (CurveSize ≈ 0.552 × radius). A single Beam can only draw a cubic Bezier between two attachments ([Roblox, Beam](https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/reference/engine/classes/Beam.yaml)).

## Six players on one phone: about 12 particles each, no Highlights, one shadowless light

Roblox's official limits are tight. **A single emitter tops out at 400 particles/s, or 100/s on mobile.** Large particles cost fill rate and stacked transparency costs overdraw. **Clients turn flipbooks off automatically when memory is low**, so the first frame of every flipbook texture must work on its own ([Roblox, Particle emitters](https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/effects/particle-emitters.md)). Particles "don't batch well", and changing emitter properties "can have a dramatic impact on performance". Shadows are disabled below quality level 4 ([Roblox, Improve performance](https://create.roblox.com/docs/performance-optimization/improve)).

Highlight is the tempting glow tool to avoid. Roblox raised the limit from 31 to 255 in November 2025, but **each highlighted object costs a draw call and any visible highlight adds a post-processing pass** ([DevForum, Lights, Camera, More Highlights](https://devforum.roblox.com/t/lights-camera-more-highlights/4061534)). Six players with always-on highlights would put that pass on screen permanently. Neon parts plus the scene's Bloom give the glow for free, because Bloom behaves like applying Neon to every bright colour ([Roblox, BloomEffect](https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/reference/engine/classes/BloomEffect.yaml)).

Two engine details matter for code-built effects. First, **`Instance.new` gives an emitter `LightInfluence = 0`**, so bubbles and smoke ignore night and storm lighting unless the code sets it. Glow particles (embers, glints) should stay at 0, and physical ones (bubbles, smoke, gold leaf) should sit at 0.5-1 ([ParticleEmitter.yaml](https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/reference/engine/classes/ParticleEmitter.yaml)). Second, community measurements suggest the engine already thins continuous emission at lower graphics quality, but `Emit(n)` bursts ignore it ([DevForum](https://devforum.roblox.com/t/graphics-quality-lowering-particle-emission-rates/1241979)). Catch bursts must therefore be scaled by hand with `Lod.ParticleScale()` or `Lod.LowVfx()`, both of which already exist in [Lod.luau](D:/CODE/reel-it-in/src/client/Visual/Lod.luau).

The proposed budget at full quality, per player:

| Element | Budget |
| :--- | :--- |
| Emitters | at most 2 (about 12 live particles = Rate × Lifetime) |
| Trail | 1 |
| Beams | up to 4 for a ring, 1 for blank shimmer or Club ribbons |
| Lights | 0-1 PointLight, Range 4-6, `Shadows = false`, local player and nearest few only |
| Highlights | 0 |
| Catch burst | up to 40 particles via `Emit`, one at a time |

The worst case across the server is about 72 live particles, 6 trails and about 30 beams. That is well inside the per-emitter caps, but **no official Roblox per-scene mobile budget exists**. The often-quoted 3,500 on-screen mobile cap is a single community claim, so these numbers need a MicroProfiler pass on a real phone before they ship.

Distance and quality fold into three render tiers that reuse the existing LOD machinery:

| Tier | Contents | Who sees it |
| :--- | :--- | :--- |
| T1 Rod | silhouette, materials, Neon accents and slow colour tweens | always, including Low VFX and the low-end profile |
| T2 Ambient | ambient emitters, cast trail and the rod-only bite tell | your own rod; others within about 70 studs, the first pond LOD step |
| T3 Showcase | player effects and catch bursts | your own rod; others within about 40 studs at half count |

Beyond 70 studs, other players get T1 only. Off-screen players are skipped by the existing frustum test.

The buyer should always see their own finish at full effect unless they turn on Low VFX. A per-viewer setting for other players' rod effects (Full, Reduced or Off) follows the pattern of Guild Wars 2, Warframe and Marvel Rivals, which all give players local-only control of allies' effects ([Snow Crows](https://snowcrows.com/guides/new-player-guides/instanced-content-suggested-settings); [Marvel Rivals guide](https://topuplist.com/blogs/detail/marvel-rivals-team-up-vfx-toggle-settings-guide)). Xbox guideline 117 also asks for a way to disable moving and flashing content ([Microsoft, XAG 117](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117)). Here the silhouette-first design pays off a second time. **Reduced keeps the model and trails and drops auras and catch bursts**, so a viewer can calm the screen without erasing what the buyer paid for. That tension worries paid-cosmetic owners in other games ([GW2 forums](https://en-forum.guildwars2.com/topic/131286-how-will-hide-player-visual-effects-impact-gem-store-items/page/3)). No data exists on how such settings affect cosmetic sales.

## Photosensitivity: one Hertz loops, one glint per rod, no saturated red

Roblox publishes no photosensitivity rule for experiences, so the usable standard is Xbox Accessibility Guideline 118 (aligned with Harding and WCAG). A flash is a 10% luminance change. An effect fails if flashes come "approximately more than three per second" or cover about 20% of the screen. Saturated red, R/(R+G+B) ≥ 0.8, counts as a red flash. The guideline adds that **eliminating risky content beats warning screens** and that about 1 in 4,000 people are susceptible ([Microsoft, XAG 118](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/118); [W3C, WCAG 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html)). The Epilepsy Foundation consensus adds two more limits. Patterns that oscillate or reverse should show **no more than five light-dark pairs**. And "for some people, flashing/blinking can cause symptoms at less than 3 Hz" ([MDN](https://developer.mozilla.org/en-US/docs/Web/Accessibility/Guides/Seizure_disorders)). So the legal threshold is a ceiling, not a target.

For the finishes this becomes six concrete rules:

1. **Loops stay at or below 1 Hz.** Every idle loop (sheen, ember "breath", prism bob, colour drift, ribbon sway) runs at 1 Hz or slower on an eased sine curve, never an on/off step. Most of the sheets sit at 0.1-0.5 Hz. The same 60 BPM ceiling is the "heartbeat" pace VFX artists use for calm effects ([VFX Apprentice, timing](https://www.vfxapprentice.com/blog/the-soul-of-effects-what-is-timing-in-vfx)).
2. **One glint per rod at a time.** Each rod gets one glint at a time with at least 1.5 s of rest. Phases are randomised per player so six rods never pulse in sync, which would read as one large flash. Six rods together stay well under three per second in any area of the screen.
3. **Ember Forge flickers by size, position and slow colour, never by brightness strobing.** Its ramp stays under the red ratio: (255,120,48) is 0.60 and (170,52,28) is 0.68. A tempting pure ember red such as (200,30,10) is 0.83 and fails.
4. **Club Aurora's ribbon textures use soft gradients** with at most five low-contrast bands, scrolling slowly in one direction.
5. **One brightness peak per catch.** Each catch pop rises and falls once, in 0.4 s or less.
6. **Low VFX doubles as reduced motion.** It turns colour cycling and pulsing into static colours, because Roblox gives developers no reduced-motion preference.

Before shipping, record a clip of six players catching at once and run it through a flash analyser such as Harding. Epilepsy Action notes that the Harding test does not catch every trigger, so passing it is necessary but not proof of safety ([Epilepsy Action](https://epilepsy.org.uk/?p=110779)).

## Conclusion

The most useful finding is that the silhouette does three jobs at once. It is what makes a finish worth more than a recolour. It survives every LOD level, Low VFX and the Reduced setting for other players' effects. And because it has no flashing, it carries no photosensitivity risk. That reverses the usual order of cosmetic work: the model is the product, and particles are a capped extra to spend on cast and catch. BuildGear has already done the hardest part. The cheapest next step is to swap `applySkin` for the signature models and build `Visual/FinishFx` around the T1/T2/T3 tiers and the `FishingState` gates described here.

One design question the research did not settle: a worn finish replaces the whole rod model, so it also hides which earned rod tier (up to the Mythic) the player owns. A paid look that covers an earned status symbol cuts against the project's rule that paid items stay distinct from earned ones. A small, permanent tier mark on the handle would keep both kinds of flex visible. Finally, none of this has been measured. The particle budget needs a phone MicroProfiler pass, the silhouettes need checking at phone size and 30-60 studs in a six-player test, and the ladder's value needs purchase rates read alongside player sentiment, as Riot learned to do.
