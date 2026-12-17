# Weight-to-visual-size scaling for creature models (Reel It In)

Scope: how Roblox collection games turn a weight/size stat into rendered model size, what curve to use so heavy catches look dramatically big, and the practical limits of very large models in small enclosures. Researched 2026-12-18. Project context checked in code: `src/shared/Config/Creatures.luau` (`Weight.ScaleExponent = 0.65`, `Creatures.ModelScale(ratio) = ratio ^ 0.65`, `IncomeExponent = 1.5`, roll skew `u^1.9`), `src/client/Visual/CreatureModel.luau` (calls `model:ScaleTo(scale)`; aura emitters clamped to scale 0.6-3.0), `src/client/Visual/Effects.luau` (splash/burst scale clamped 0.4-5). Base lengths are small (River Minnow 1.6 studs, Spotted Koi 2.6 studs).

## Q1. Which game is "Steal an Egg", and how do Steal an Egg, Steal a Brainrot, Grow a Garden, Fisch, Pet Simulator and Adopt Me map size/weight to the model?

### Takeaway
"Steal an Egg" is a real, popular 2026 Roblox game (not a misremembered Steal a Brainrot): eggs and pets carry a weight in kg that spans many orders of magnitude (records claimed in the millions of kg), and the biggest hatches are described as towering over the base. Its weight curve that guides document is for income (ratio^(37/60), softening to ^(2/5) past 125x), not for rendering; no source gives its visual-scale formula. Of the comparison games, only weight-based ones (Steal an Egg, Grow a Garden, Fisch) scale the model continuously; Pet Simulator (Huge/Titanic) and Grow a Garden 2 (Normal/Big/Huge/Mega) use stepped named tiers; Steal a Brainrot and Adopt Me signal rarity with colour/effects, not size.

### Cited Findings
**Steal an Egg (identification: confirmed as its own game; developer not found)**
- Steal an Egg is a Roblox multiplayer game where players steal eggs from guarded nests, hatch pets, and build income collections; it has its own codes pages (Oct 2026) and Discord communities (~58.5k members on one server) — [PCGamesN](https://www.pcgamesn.com/roblox/steal-an-egg-codes); [Destructoid, updated Oct 3 2026](https://www.destructoid.com/steal-an-egg-codes/); [Discord listing](https://discord.com/servers/steal-an-egg-roblox-1369683742389698642)
- "An egg's size and mutations can also change how long it needs before it opens"; size and mutations set a pet's income, so two pets of the same species differ in value — [AllThingsHow beginner guide](https://allthings.how/steal-an-egg-beginner-guide-biomes-speed-and-pets-explained/)
- Visible size: "A 13.2M kg Cosmic Skeleton Boss Egg hatches a pet that towers over the base"; "The largest egg in view is the one that hatches the largest pet" (server-hopping advice is to scan nests for the visibly biggest egg) — [AllThingsHow, updated Sep 2 2026](https://allthings.how/how-to-get-the-biggest-eggs-in-steal-an-egg-server-hopping/)
- Weight carries from egg to pet, and eggs can keep growing on your plot (especially at night) before hatching; a Fuse Machine merges three of a species and rerolls size — [AllThingsHow](https://allthings.how/?p=141544); [Roonby, Aug 2026](https://roonby.com/2026/08/20/5-ways-to-get-huge-eggs-fast-in-steal-an-egg-guide/); [bo3.gg](https://bo3.gg/games/articles/steal-an-egg-mutations-guide). Conflict: rblxguide says size is rolled at hatch, separate from colour — [rblxguide sizes](https://rblxguide.com/games/steal-an-egg/mechanics/sizes-and-weight)
- Income formula (fan wiki, "last synced 2026-10-24"): Base Value x (Actual Weight / Base Weight)^(37/60) x mutation multipliers, up to 125x base weight; past 125x the exponent drops to 2/5 (continuous at the join). Table: ~x4.14 at 10x base weight, ~x17.1 at 100x, ~x19.6 at 125x — [rblxguide sizes](https://rblxguide.com/games/steal-an-egg/mechanics/sizes-and-weight); [rblxguide mutations](https://rblxguide.com/games/steal-an-egg/mutations). The page does not describe how the model renders. The calculator is marked beta — [rblxguide calculator](https://rblxguide.com/games/steal-an-egg/income-calculator?pet=flurry-hare)
- Player-reported extremes: 19M kg Gorilla King; a 55,153,977 kg Prehistoric Brontosaurus egg; a YouTube title claiming a 93,205,952 kg egg (unverified) — [stealanegg.fans Gorilla King](https://www.stealanegg.fans/pets/gorilla-king/); [stealanegg.fans eggs](https://www.stealanegg.fans/eggs/); [YouTube title](https://www.youtube.com/watch?v=t1gskW_kwr4)

**Steal a Brainrot**
- Rarity/value is signalled by mutations that recolour or add effects (Gold 1.25x up to Eclipse 14x; Radioactive gives a neon-green look); traits stack separately. No size mutation or weight-to-size mechanic found — [Beebom](https://beebom.com/steal-a-brainrot-mutations-and-traits-list); [Sportskeeda](https://www.sportskeeda.com/roblox-news/all-mutations-effects-steal-brainrot); [rblxguide](https://rblxguide.com/games/steal-a-brainrot/mutations)

**Grow a Garden (original and GaG 2)**
- Pet weight classes (fan guide): Small < 1 kg, Normal 1-4.99, Huge 5-6.99, Titanic 7-8.99, Godly 9+ kg; ~0.1% of hatches roll "huge", which multiplies hatch weight by 4x; Brontosaurus raises hatch size/weight, capped at +30% per egg — search summary of [AllThingsHow](https://allthings.how/?p=43035), [Roonby](https://roonby.com/2025/11/14/3-ways-to-get-easy-huge-pets-in-grow-a-garden/), [Sportskeeda Brontosaurus](https://www.sportskeeda.com/roblox-news/what-brontosaurus-grow-garden). Sources conflict on whether pets grow with age: a calculator uses W = (Wh/11) x (A + 10) — [gagcalculator](https://gagcalculator.app/pet-weight-calculator) — while another guide says age does not change size — [Roonby](https://roonby.com/2025/11/14/3-ways-to-get-easy-huge-pets-in-grow-a-garden/)
- Grow a Garden 2 uses stepped size variants Normal / Big / Huge / Mega, fixed at acquisition ("this is not an evolution or progression system"); "OMG its BIG!" badge 1.30M awards (0.9%), "OMG its MEGA!" 81.86K; no numeric visual scale published — [gag2 wiki sizes](https://gag2-wiki.pages.dev/pets/sizes/)
- Fruit value uses weight vs base weight, one fan formula squaring it: Value = round(P x M x V x clamp(W/B, 0.95, inf)^2) (unverified) — search summary of [growagarden2 blog](https://growagarden2-2i2.pages.dev/blog/fruit-weight-explained/) and [AllThingsHow GaG2 values](https://allthings.how/grow-a-garden-2-plant-values-how-weight-and-mutations-set-price/)
- Visibly oversized crops are part of the appeal: "crops that are too big to even pick up", "bamboo stalks as tall as trees" — search summary of [Sportskeeda](https://www.sportskeeda.com/roblox-news/how-get-big-plants-grow-garden) / [PC Gamer](https://www.pcgamer.com/games/survival-crafting/grow-a-garden-bigger-crops)

**Fisch**
- Every fish has a minimum and base weight; above base = "Big", >= 2x base = "Giant"; natural max 2.1x base weight, more only with boosts — [Fisch values wiki](https://fischvalue.simdif.com/fish_rarity%20.html)
- A Giant "will look the same, but will be larger" than a standard or Big catch; Big/Giant "increase size" / "greatly increase size" (sources conflict on the sell multiplier: ~1.99x vs x1) — search summaries of [AllThingsHow Fisch mutations](https://allthings.how/fisch-mutations-explained-every-multiplier-and-how-to-trigger-them/) and [Dot Esports](https://dotesports.com/roblox/news/all-mutations-in-fisch-and-what-they-do) (pages not fetched; exact curve unknown)

**Pet Simulator**
- Titanic pets are larger than Huge pets "in both size and power" (PSX wiki); PS99 Titanics are described as "massive blocky creatures" you can ride; Titanics come from events or very low-odds eggs (e.g. 0.05%) — [PSX wiki Titanic Pets](https://pet-simulator.fandom.com/wiki/Titanic_Pets_(Pet_Simulator_X)); search summaries of [The Nerd Stash](https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/) and [Pro Game Guides](https://progameguides.com/roblox/how-to-get-the-titanic-emoji-corgi-in-pet-simulator-99-roblox)

**Adopt Me**
- Mega Neon is a glow change (cycles colours every 1-2 s) made by fusing four Neons; no source mentions a body-size change — [Adopt Me Helpshift Neon FAQ](https://upliftgames.helpshift.com/hc/en/3-adopt-me/faq/41-neon-faq); [adoptmevalues](https://www.adoptmevalues.app/blog/neon-and-mega-neon-pets-explained)

### Inferences
- The owner's reference is most likely literal: Steal an Egg exists and its whole hook is visibly huge eggs/pets. What makes its animals look enormous is the range, not the exponent: weights spread over ~6-8 orders of magnitude, so even a soft visual curve produces base-towering pets. Reel It In's spread is 0.75x-12x (16:1), so no exponent alone reproduces that effect at the top.
- Steal an Egg's documented income exponent (37/60 ~ 0.62) is almost the same as Reel It In's current visual exponent (0.65); that is a coincidence of numbers, not evidence of its render curve.
- Two patterns exist in the genre: continuous weight -> size (Steal an Egg, Fisch Big/Giant, Grow a Garden) and stepped named tiers that come with a discrete size jump (PSX/PS99 Huge -> Titanic, GaG2 Big/Huge/Mega). Named tiers give a name to shout ("OMG its BIG!" is a badge in GaG2), which Reel It In already has as "Colossal".

### Gaps
- No source states the actual render formula (linear, power, stepped) or a size cap for Steal an Egg, Fisch, Grow a Garden or PS99; all are inferred from descriptions. The Steal an Egg developer/group and release date were not found.
- No PS99-specific numeric size ratio for Huge vs Titanic vs normal pets.

## Q2. Physically plausible mapping vs "feel"; which curve should Reel It In use?

### Takeaway
Physics says length ~ mass^(1/3) (fish length-weight W = aL^b with b near 3), which would make a 12x Colossal only ~2.3x longer: too subtle. People also under-perceive area growth (visual-area exponent ~0.7), so a game must exaggerate. Reel It In's current ratio^0.65 already roughly doubles the physical exponent; on paper it already gives 3.2x length at 6x and 5.0x at 12x. If big fish still don't read as huge, the fix is more likely a Colossal step, a higher top-end exponent, and absolute size against the avatar than a steeper curve everywhere.

### Cited Findings
- Fish length-weight relationship is W = a x L^b; b > 3 means a fish gains more weight than length predicts (e.g. many morays) — [FishBase LENGTH-WEIGHT table manual](https://fishbase.se/manual/FishbaseThe_LENGTH_WEIGHT_table.htm). (The isometric b = 3 value is the standard reading of this model but is not stated on that page.)
- Stevens's power law psi(I) = k I^a: visual length exponent 1.0, visual area exponent 0.7 (projected square) — [Wikipedia, Stevens's power law](https://en.wikipedia.org/wiki/Stevens%27s_power_law)
- Area-perception exponents range 0.70-1.0 by condition; Baird's conjecture: "high" (0.9-1.2) with a reference standard present, "low" (0.6-0.9) without one — search summary of Macmillan et al. 1974, [Perception & Psychophysics via Springer](https://link.springer.com/article/10.3758/BF03203953)
- Community Roblox approach: lerp/`math.map` the weight's position in [min, max] onto [minScale, maxScale] and call `Model:ScaleTo`, unclamped — [DevForum: weight system like Fisch or Grow a Garden](https://devforum.roblox.com/t/how-to-create-a-weight-system-like-fisch-or-grow-a-garden/3906311)
- Random-size generation with rarer large values via exp/log sampling (`size = floor(exp(r * log(max+1))) - 1`) and a bias exponent `r^(1/(1+0.1*level))` for boosts — [DevForum: Grow a Garden random fruit size](https://devforum.roblox.com/t/how-grow-a-garden-random-fruit-size-system-works/3763727)

### Inferences
Length multiplier (model scale) by weight ratio, computed here. Median roll ~2.16x (u = 0.5 under the `u^1.9` skew):

| weight ratio | cube root (physics) | ^0.5 | ^0.65 (current) | ^0.8 |
| :--- | :--- | :--- | :--- | :--- |
| 0.75 (min) | 0.91 | 0.87 | 0.83 | 0.79 |
| 1.0 | 1.00 | 1.00 | 1.00 | 1.00 |
| 2.16 (median) | 1.29 | 1.47 | 1.65 | 1.85 |
| 4.0 | 1.59 | 2.00 | 2.46 | 3.03 |
| 6.0 (normal cap) | 1.82 | 2.45 | 3.20 | 4.19 |
| 7.0 (Colossal min) | 1.91 | 2.65 | 3.54 | 4.74 |
| 12.0 (Colossal max) | 2.29 | 3.46 | 5.03 | 7.30 |

- Against the median catch, the current curve makes a 6x fish ~1.9x longer and a 12x Colossal ~3.0x longer: inside the requested 2-4x band only at the very top. Area on screen grows with scale^2, so perceived "bigness" (area^0.7) grows roughly with scale^1.4: a 3x-longer fish reads ~4.7x bigger.
- Recommended shape (design proposal, not sourced from any game): keep the low end gentle so small fish stay readable (floor the scale near 0.85), keep ^0.65 through the normal range, then add a discrete Colossal jump, e.g. scale = ratio^0.65 x 1.35 for Colossals (7x -> ~4.8, 12x -> ~6.8; ~2.9-4.1x the median). That mirrors the genre's named-tier jump (Huge/Titanic, Big/Mega), so "COLOSSAL" is visible before the label is read, without inflating every Uncommon.
- Alternative: a piecewise exponent (0.65 to 6x, 0.8 above), continuous at the join, like Steal an Egg's two-segment income curve in reverse.
- Absolute size matters more than relative size for "huge". A Common at 1.6 studs x 3.2 is ~5 studs, about avatar height. Rarer, longer species reach far bigger absolute sizes on the same curve. Consider a per-rarity or per-species display multiplier, or a minimum displayed length for Colossals, if the owner's complaint is about small species.
- Keep the visual curve separate from `IncomeExponent` (1.5) so retuning the look never touches the economy sims.

### Gaps
- No published data on what visual exponent any Roblox hit uses, and no playtest data on which ratio players read as "huge". Validate by screenshot: median vs 6x vs 12x of the same species beside an avatar, in pond and in hand.
- No sourced exponent for perceived volume of 3D objects (only area); the 0.7 area exponent is used as a proxy.

## Q3. Huge models inside a fixed pen/pond/plot

### Takeaway
No source documents how Steal an Egg, Grow a Garden or Fisch prevent clipping; descriptions show they simply let big things look too big ("towers over the base", crops "too big to even pick up"). In-engine, the safe pattern is to cap the pond display scale relative to the water volume while showing true size in hand, on the catch card, and in a showcase.

### Cited Findings
- Steal an Egg tolerates overflow: a 13.2M kg pet "towers over the base" — [AllThingsHow](https://allthings.how/how-to-get-the-biggest-eggs-in-steal-an-egg-server-hopping/)
- Grow a Garden: crops "too big to even pick up", "bamboo stalks as tall as trees", "coconuts heavier than they can carry" — search summary of [Sportskeeda](https://www.sportskeeda.com/roblox-news/how-get-big-plants-grow-garden)
- PS99 Titanics are big enough to be ridden around the world — search summary of [The Nerd Stash](https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/)

### Inferences
- Options for Reel It In, in order of fidelity: (1) true size everywhere, letting Colossals breach the surface (a breach/jump idle reads as intentional, not a bug); (2) cap pond scale to a fraction of the `Water` part's smallest horizontal extent, with the swim-path margin computed from the capped length; (3) true size only when held, on the catch card, in the Backpack preview and on a server showcase, with a capped pond model. Option 3 matches the existing contract that creatures look the same everywhere only if the cap is visible (e.g. "shown at 60%" on the pond card), so prefer (1) or (2) with a breach animation.
- Pond fish already swim on client-side Bezier paths inside `Water`; a capped length must feed the path margin or big fish clip the rim.
- The held view already switches to overhead carry for long fish (`HoldVisualController` `BIG_LENGTH`), so the hand is the natural "true size" stage.

### Gaps
- No developer commentary found on enclosure clipping in any of these games.

## Q4. Roblox technical notes (ScaleTo, size limits, performance, streaming)

### Takeaway
`Model:ScaleTo` scales every geometric property of descendants around the pivot, caches original sizes so repeated calls never drift, and has no documented maximum; the hard limit is the 2048-stud per-axis BasePart size, far above any fish here. Costs to watch at large scale are effects (particles, lights) and streaming classification, not geometry.

### Cited Findings
- `ScaleTo(newScaleFactor)` scales relative to the original size around the pivot; the factor "must be a positive non-zero number" (no max stated); scales part sizes, WeldConstraint/RopeConstraint lengths, HingeConstraint velocities and forces, ParticleEmitter sizes and `Sound.RollOffMinDistance`; original sizes are cached after the first call so scaling to x and back to 1 restores exactly (hence "ScaleTo" not "ScaleBy"); `GetScale` affects joint offsets for animations played through an AnimationController — [Roblox Model API reference](https://create.roblox.com/docs/reference/engine/classes/Model.md)
- `Model.Scale` is Studio-only and errors if used from a script — [Roblox Model API reference](https://create.roblox.com/docs/reference/engine/classes/Model.md)
- Launch announcement: "All properties which have some geometric interpretation in the scene are scalable, including sizes, forces, speeds"; named ParticleEmitters, Beams, Sound rolloff, constraint forces/torques, Humanoid settings, and ClickDetector/ProximityPrompt `MaxActivationDistance`; lights were asked about and not answered — [DevForum: Engine-Level Model Scale API](https://devforum.roblox.com/t/introducing-an-engine-level-model-scale-api-beta/2205722)
- BasePart size is capped at 2048 studs per axis; a staff reply says any Part/MeshPart larger than 2048 in a dimension is treated as persistent for streaming; oversized SpecialMeshes render beyond the cap but have no collision — search summaries of [DevForum: Increase max BasePart size](https://devforum.roblox.com/t/increase-max-basepart-size/441035), [DevForum: surpass 2048 limit](https://devforum.roblox.com/t/is-there-any-way-to-surpass-2048-studs-limit/2130808), [DevForum: oversized SpecialMesh collisions](https://devforum.roblox.com/t/oversized-specialmesh-collisions/1477023)

### Inferences
- Light `Range` and `Brightness` are not confirmed as scaled by `ScaleTo`; `CreatureModel` already sets `Range = 8 * scale` itself, which is the right approach. Its aura clamp (0.6-3.0) means a 5x Colossal gets a 3x aura; raising scale needs the clamp and particle budgets (`Lod.ParticleScale`) rechecked so one Colossal does not exceed the mobile particle cap.
- Pond creatures are client-only, non-colliding, anchored-root Part rigs, so physics cost does not grow with scale. Scaling Parts and MeshParts behaves the same through `ScaleTo`; SpecialMesh children are scaled via their `Scale`.
- LOD distances keyed on length (`HoldVisualController` already scales hide distance by length) should also apply in ponds so a Colossal stays visible from farther away, which is the point of a big fish.

### Gaps
- No official numbers on render cost vs model scale, or on whether `ScaleTo` scales `PointLight.Range`. The 2048 cap is from DevForum posts, not the API docs.

## Q5. Why visible size sells rarity/flex

### Takeaway
No developer commentary or data was found tying visible size to retention or virality. Guides do treat visible bigness as the thing players hunt and show off: nest-scanning for the visibly biggest egg in Steal an Egg, size-named badges with millions of awards in Grow a Garden 2, and "biggest ever" video titles.

### Cited Findings
- Steal an Egg strategy is "the largest egg in view is the one that hatches the largest pet", and server hopping to find big eggs — [AllThingsHow](https://allthings.how/how-to-get-the-biggest-eggs-in-steal-an-egg-server-hopping/)
- Grow a Garden 2 awards size badges ("OMG its BIG!" 1.30M players; "OMG its MEGA!" 81.86K) — [gag2 wiki sizes](https://gag2-wiki.pages.dev/pets/sizes/)
- Video titles centre on size records ("Fusing Biggest Divine Kitsune Ever 17.000.000.000") — [YouTube](https://www.youtube.com/watch?v=t1gskW_kwr4)
- Weight drives value in these games, so bigger reads as more valuable: in Steal an Egg a heavy unmutated pet can out-earn a lighter mutated one — [rblxguide mutations](https://rblxguide.com/games/steal-an-egg/mutations)

### Inferences
- Size is the one rarity signal that reads at a glance, without UI, from across a server and in a thumbnail-sized clip, which is why the genre's "biggest ever" content leads with it. For Reel It In this argues for making Colossal size visible in the pond, in hand and on the server board, not only as a "kg" number.

### Gaps
- No sourced retention, sales or share data on visible size; no TikTok text sources were retrievable.
