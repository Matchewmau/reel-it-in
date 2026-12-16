# Volcanic / hydrothermal-vent cave fishing area: theme, fauna and level design

Context for the writer: the area replaces the current Thermal biome ("Hot Springs", 6 species in `src/shared/Config/Creatures.luau`: Sulfur Sprat (Common), Steamshell Terrapin (Uncommon), Geyser Eel (Rare), Opal Pupfish (Epic), Cinder Sturgeon (Legendary), Sunforge Coelacanth (Mythic)). It unlocks after the first Tide Reset. Art is blocky part-built voxel models. Research budget was about 25 tool calls. Pages marked "(snippet)" were seen only as search-result summaries, not fetched in full.

## 1. Real hydrothermal-vent and volcanic-water features and fauna (flavour-text material)

### Takeaway
Real vents give a ready-made, readable visual kit: black chimneys with dark "smoke", white carbonate towers, red-plumed tube-worm thickets, pale blind animals, and a faint heat glow. Nearly every vent animal has a single memorable "hook fact" (no mouth, iron shell, hairy claws farming bacteria, an eye on its back) that can become a one-line Index entry.

### Cited Findings

**Vent geology and features**
- Vent fluid exits at 60 °C up to 464 °C, against ambient deep water of about 2 °C. Black smokers are sulfide-rich, usually at 2,500-3,000 m, and can exceed 400 °C. White smokers vent lighter minerals (barium, calcium, silicon) and produce cooler plumes. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)
- Chimneys have been recorded growing about 30 cm per day; some reach 60 m; the chimney nicknamed "Godzilla" reached 40 m before it fell over in 1996. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)
- Vent zones hold 10,000 to 100,000 times more organisms than the surrounding seafloor; chemosynthetic bacteria using hydrogen sulfide are the base of the food chain. A green sulfur bacterium near a black smoker at 2,500 m photosynthesises using the smoker's faint glow instead of sunlight. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)
- Discovery: first direct observation of Galápagos vent ecosystems on 17 February 1977 from DSV *Alvin*; black smokers found April 1979 on the East Pacific Rise at 21° N. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)
- Lost City (Mid-Atlantic Ridge) is a white, carbonate vent field: its tower "Poseidon" is 60 m tall and 100 m across and vents 91 °C fluid. — [NOAA repository abstract](https://repository.library.noaa.gov/view/noaa/59651); NOAA's log gives "200-foot" for the same chimney — [NOAA Ocean Explorer 2005](https://oceanexplorer.noaa.gov/explorations/05lostcity/logs/july25/july25.html) (snippet)
- Lost City's calcium carbonate towers "shine brightly" in lights; fresh material is brighter white and ageing carbonate turns greyish or golden brown. — [NOAA Ocean Explorer Lost City logs](https://oceanexplorer.noaa.gov/explorations/05lostcity/logs/july31/july31.html) (snippet)
- Brine pools: the Gulf of Mexico "Hot Tub of Despair" (found 2015) is a circular pool about 100 ft around and 12 ft deep, nearly 3,300 ft down, at about 19 °C; its salt content kills and preserves animals that fall in (preserved crabs). — [Live Science](https://www.livescience.com/planet-earth/rivers-oceans/hot-tub-of-despair-the-deadly-ocean-pool-that-traps-and-pickles-creatures-that-fall-in) (snippet); [Nautilus Live video](https://nautiluslive.org/video/2015/06/01/brine-pool-hot-tub-despair)

**Vent fauna (hook facts)**
- Giant tube worm *Riftia pachyptila*: up to 3 m long, ~4 cm body diameter; tube up to 2 m, growing 10-85 cm per year, the fastest-growing known marine invertebrate (about 1.5 m in under two years). Bright red plume coloured by hemoglobin that binds oxygen and hydrogen sulfide for symbiotic bacteria. Adults have no mouth, gut or anus; bacteria live in a spongy organ, the trophosome. Discovered 1977 on the Galápagos Rift; lives at 2-30 °C, preferring sites up to 54 °C. — [Wikipedia: Riftia](https://en.wikipedia.org/wiki/Riftia)
- About 285 billion bacteria per ounce of tubeworm tissue. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)
- Pompeii worm *Alvinella pompejana*: ~10 cm (up to 13 cm), pale grey body with red feathery gills on the head; its tail sits in water up to 50 °C while its head is in ~22 °C water; carries a fleece of symbiotic bacteria up to ~1 cm thick on its back; named after Pompeii (Vesuvius, AD 79), genus named after *Alvin*. — [Wikipedia: Pompeii worm](https://en.wikipedia.org/wiki/Pompeii_worm). The vent article gives tolerance "up to 80 °C" — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent) (sources differ: 50 °C measured tube temperature vs 80 °C tolerance).
- Scaly-foot snail *Chrysomallon squamiferum* ("sea pangolin"): first found 2001 at the Kairei field, Indian Ocean; its foot sclerites and shell use iron sulfides (pyrite, greigite). — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent); described as the only living multicellular animal known to use iron sulfide in its skeleton — [Wikipedia: Scaly-foot gastropod](https://en.wikipedia.org/wiki/Scaly-foot_gastropod). Listed Endangered by IUCN in July 2019, the first species listed due to deep-sea mining risk. — [Live Science](https://www.livescience.com/66017-metal-snail-endangered.html); sources differ on its range (3 sites per Live Science vs 8 vents per [Scientific American](https://www.scientificamerican.com/article/celebrate-endangered-species-day-meet-the-scaly-foot-snail-the-most-metal-animal-in-the-world/)).
- Yeti crabs (*Kiwa*): *Kiwa puravida* waves its claws in seep fluid to keep the bacteria living in its setae ("hair") productive and harvests them with comb-like mouthparts; isotope evidence says the bacteria are its main food. — [Thurber et al. 2011, PLoS ONE](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3227565/). For the vent species *K. hirsuta* the farming is suspected but not observed — same source. Dense *Kiwa* masses occur near the East Scotia Ridge — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent) (photo caption).
- Vent shrimp *Rimicaris exoculata*: has a modified, smooth, lens-less "dorsal eye" on its back (about 0.5% of body volume); a 1989 Nature paper argued it could detect the black-body glow of ~350 °C vents that is invisible to humans; this remains a hypothesis, not a demonstrated behaviour. — [Van Dover et al. 1989, Nature](https://www.nature.com/articles/337458a0); [Machon et al. 2019, eLife](https://elifesciences.org/articles/50647)
- Vent eelpout *Thermarces cerberus* (a zoarcid, described 1986): lives at 2,300-2,630 m on the East Pacific Rise and Galápagos Rift. — [FishBase](https://fishbase.se/summary/48327). It mainly eats limpets and amphipods and may preferentially take large limpets, possibly shaping which animals (including tube worms) can settle. — [Sancho et al. 2005](https://web.stanford.edu/group/MicheliLab/pdf/57-Sanchoetal2005DSR.pdf)
- Vent predators also include the octopus *Vulcanoctopus hydrothermalis*; "Eel City" near Nafanua (American Samoa) is dominated by the eel *Dysommina rugosa*. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent)

**Cave and volcanic-water fauna**
- *Munidopsis polymorpha* ("jameito"): a small, blind, pale squat lobster living only in the anchialine lava-tube pool of Jameos del Agua, Lanzarote; population density tracks hiding places more than food; numbers fell after the site opened to tourism. — [Wikipedia: Munidopsis polymorpha](https://en.wikipedia.org/wiki/Munidopsis_polymorpha); [Canary Islands education wiki](https://www3.gobiernodecanarias.org/medusa/wiki/index.php?title=Cangrejo_ciego) (snippet)
- Blind Mexican tetra (cave form of *Astyanax mexicanus*): about 30 cave populations; blind and depigmented ("pinkish-white"); eye loss varies by cave (Pachón fish have lost eyes completely); navigates with its lateral line (pressure sensing); cave populations are under 20,000 years old. — [Wikipedia: Mexican tetra](https://en.wikipedia.org/wiki/Mexican_tetra)
- Olm *Proteus anguinus*: blind cave salamander with atrophied eyes and almost no pigment; predicted maximum lifespan over 100 years, adult average 68.5 years, at only 15-20 g. — [Voituron et al. 2011, Biology Letters (PMC)](https://pmc.ncbi.nlm.nih.gov/articles/PMC3030882); [National Geographic](https://www.nationalgeographic.com/science/article/the-olm-the-blind-cave-salamander-that-lives-to-100)

**Glow**
- About 76% of animals in MBARI's eastern-Pacific ROV footage were bioluminescent (97-99.7% of cnidarians, about half of fishes and cephalopods); the share is similar from the surface to 4,000 m; a separate MBARI summary gives 45% for bottom-dwellers. — [Martini & Haddock 2017, Scientific Reports](https://pmc.ncbi.nlm.nih.gov/articles/PMC5379559/); [MBARI bioluminescence project](https://www.mbari.org/project/bioluminescence-and-fluorescence/) (snippet)

### Inferences
- Visual vocabulary that reads in blocky parts: black/charcoal stepped chimneys topped by a dark "smoke" particle column (black smoker), a shorter pale-grey or cream tower with white wisps (white smoker / Lost City carbonate), red-tipped white tube clusters (Riftia: white tube + red plume reads instantly), orange-yellow sulfur crusts, and a dense dark pool with a sharp "shoreline" (brine pool). Hot vent glow can be a dim warm Neon block at the chimney base, which is fair stylisation of the faint thermal glow documented above.
- Suggested roster of 6 (stylised, all real-biology-grounded; names are proposals that avoid other games' names, see section 3):
  - Common: **Glowback Shrimp** (Rimicaris: the "eye on its back" is a pale glowing panel on top; flavour: "Sees the vent glow you can't"). Alt: **Pale Cave Tetra** (blind, pinkish-white, "swims by feel").
  - Uncommon: **Woolclaw Crab** (yeti crab: white shaggy voxel "fur" on the claws; flavour: "Waves its claws to farm its own lunch").
  - Rare: **Smokestack Eelpout** (Thermarces: long pale-pink eel body, blunt head; flavour: "Patrols the chimneys for limpets").
  - Epic: **Ironfoot Snail** (scaly-foot snail: black metallic shell and overlapping iron-scale foot; flavour: "Wears armour made of iron sulfide"; conservation note possible).
  - Legendary: **Crimson Plume Worm** (Riftia: a fish-sized "tube" with a big red plume; flavour: "No mouth, no gut, three metres long").
  - Mythic: a vent octopus (Vulcanoctopus) or an ancient olm-like giant ("lived a hundred years in the dark"). The olm's >100-year lifespan and the Pompeii worm's head-cool/tail-hot body are the strongest "mythic" hooks. Both proposals are invention on top of real animals.
- The Pompeii worm (tail in hot water, head in cool) is a good alternative Rare/Epic with a two-tone rig (grey body, red gill crown).
- Not every vent animal is a "fish"; the current roster already includes non-fish (Terrapin, Kraken, Jelly), so worms, crabs and snails fit the collection. They do need a VoxelMorph rig that satisfies the required bones (Body, Head, Tail, fins); worms and snails would need fins re-read as gills/plume or foot flaps.
- Renaming or replacing the six Thermal species touches saved Index data and species ids; that is a design decision outside this research.

### Gaps
- Dumbo octopus facts were not researched (it is a deep-sea, not specifically vent, animal).
- No source found here on exact colours of black-smoker "smoke" particles beyond "sulfide-rich / black"; colour of greigite/pyrite on the snail (metallic black/brassy) is common knowledge but not cited above.
- Smithsonian Ocean and NOAA species pages returned HTTP 403, so Wikipedia and primary papers were used instead.

## 2. Real lava tubes and volcanic sea caves (shapes, skylights, columns, steam)

### Takeaway
Real volcanic caves give two strong, simple silhouettes: the round, smooth-walled lava tube with roof-collapse skylights, and the cathedral-like sea cave walled with hexagonal basalt columns. Both are naturally blocky and map well onto parts.

### Cited Findings
- Fingal's Cave (Staffa, Scotland) is a sea cave walled by basalt columns formed by slow cooling of a thick lava flow; most columns are hexagonal, some five- or seven-sided. — [Wikipedia: Fingal's Cave](https://en.wikipedia.org/wiki/Fingal%27s_Cave); [Oregon State: Columnar jointing](https://volcano.oregonstate.edu/columnar-jointing) (snippet)
- Its size is reported inconsistently: about 18 m high x 70 m deep — [Live Science](https://www.livescience.com/planet-earth/geology/fingals-cave-scotlands-cave-of-melody-where-eerie-echoes-bounce-off-pillars-of-solidified-lava); about 20 m x 75 m — [Wikipedia: Staffa](https://en.wikipedia.org/wiki/Staffa); about 22 m x 82 m — [Atlas Obscura](https://www.atlasobscura.com/places/fingal-s-cave). It is one of 19 sea caves on Staffa, whose name is Old Norse for "pillar island" — [National Trust for Scotland](https://www.nts.org.uk/visit/places/staffa/highlights/geology) (snippet)
- Live Science calls it the "cave of melody" for the echoes off its columns. — [Live Science](https://www.livescience.com/planet-earth/geology/fingals-cave-scotlands-cave-of-melody-where-eerie-echoes-bounce-off-pillars-of-solidified-lava)
- Lava tubes form when molten lava drains and leaves an empty tube; Nāhuku (formerly Thurston Lava Tube) is Hawai'i Volcanoes NP's walk-through tube. — [NPS: Nāhuku](https://www.nps.gov/places/nahuku.htm)
- NPS defines a skylight as a hole in a lava tube's roof where the ceiling has collapsed. Kazumura Cave in Kīlauea's ~500-year-old 'Ailā'au flow is more than 40 miles (65 km) long, thought to be the longest lava tube. — [NPS: Lava Tubes](https://www.nps.gov/havo/learn/nature/lava-tubes.htm). Guinness also lists it as the longest and deepest lava cave — [Guinness World Records](https://www.guinnessworldrecords.com/world-records/66733-longest-lava-cave); the Kazumura Cave Atlas counts 101 entrances — [Wikipedia: Kazumura Cave](https://www.wikipedia.com/wiki/Kazumura_Cave)
- Jameos del Agua and Cueva de los Verdes lie in a single 6 km lava tube from the Monte Corona eruption, with at least 1.5 km running below sea level ("Tunnel of Atlantis"); Jameos holds a seawater (anchialine) lake. — [Wikipedia: Jameos del Agua](https://en.wikipedia.org/wiki/Jameos_del_Agua) (snippet); [Wikipedia: Munidopsis polymorpha](https://en.wikipedia.org/wiki/Munidopsis_polymorpha)

### Inferences
- Map fit: the basin is ringed by cliffs, so a Fingal-style mouth (a tall, straight-sided cave framed by hexagonal basalt columns) cut into the cliff wall gives a recognisable entrance; a lava-tube corridor behind it (rounded, with one or two skylights) leads to a larger vent chamber. Jameos del Agua is the strongest single real precedent: a collapsed lava tube that opens onto a glowing underground lake with endemic blind animals.
- Scale (inference, not sourced): a default Roblox character is about 5 studs tall; if a person is ~1.75 m, 1 stud is roughly 0.35 m, so Fingal's ~20 m mouth is about 55-60 studs high. A mouth of that order is large enough to read from the hub and to keep a third-person camera clear (see section 4).
- Skylights double as gameplay light: a sun shaft from a roof hole onto the first pool lights the way in and contrasts with the glowing vents deeper in.
- Hexagonal columns are cheap in parts (one hex prism or a stack of 2-3 blocks rotated), and staggered column heights make natural stepping terraces and seating around pools.

### Gaps
- No primary source fetched on steam/fumarole visuals or mineral crystals in lava tubes (gypsum, lava stalactites); not researched in depth.
- Fingal's Cave dimensions conflict across sources (18-22 m high).

## 3. How other games present and gate volcanic / lava fishing zones and caves

### Takeaway
The genre's volcanic zones are almost always late-game and gated by a gear upgrade (heat-proof rod, hook, armour or vehicle) or a quest, and they are read through a dark-rock + orange-lava palette. Fisch (the Roblox genre leader) already has a "Volcanic Vents" area and "Magma/Obsidian" naming, so Reel It In should avoid those exact names.

### Cited Findings
- **Stardew Valley:** the Volcano Dungeon is inside the volcano on Ginger Island, entered through a large cave on its south side; the Lava Eel is caught only in lava at Mines floor 100 or the Volcano Caldera (floor 10, the Forge), and at the Caldera only at Fishing level 7+; fishing inside the dungeon floors is not possible. The Lava Eel sells for 700-1,400g. — [Stardew Valley Wiki: Lava Eel](https://stardewvalleywiki.com/Lava_Eel); [Stardew Valley Wiki: Volcano Dungeon](https://wiki.stardewvalley.net/Volcano_Dungeon); [Game Rant](https://gamerant.com/stardew-valley-how-to-catch-lava-eel-guide/) (snippets; numbers are community-edited)
- **Terraria:** fishing in lava requires the Hotline Fishing Hook, the Lavaproof Fishing Hook, or Underworld critter bait (Magma Snail, Lavafly, Hell Butterfly); the Obsidifish is a lava-only catch. — [Terraria Wiki: Lava Fishing](https://terraria.wiki.gg/wiki/Lava_Fishing); [Terraria Wiki: Obsidifish](https://terraria.wiki.gg/wiki/Obsidifish) (snippets)
- **Fisch (Roblox):** Roslit Volcano requires the Magma Rod (earned by giving a Pufferfish to an NPC) or the Reinforced Rod; volcano catches include Obsidian Swordfish (Mythic), Obsidian Salmon (Legendary), Pyrogrub, Ember Perch; a volcano eruption was Fisch's first live event. — [Destructoid](https://www.destructoid.com/how-to-get-the-magma-rod-in-fisch-roblox/); [Sportskeeda](https://sportskeeda.com/roblox-news/roblox-fisch-how-get-magma-rod) (snippets)
- **Fisch "Volcanic Vents":** the first area of Mariana's Veil, reached by submarine from Roslit Bay after a quest and a submarine Heat upgrade; guides say to follow coloured glowing vines down and to use gliders to cross lava to a lava pond; it has a 10-fish bestiary and a Volcanic Rod (300k-400k C$, sources differ). — [Droid Gamers](https://www.droidgamers.com/guides/fisch-volcanic-vents/); [Dot Esports](https://dotesports.com/roblox/news/100-complete-volcanic-vents-bestiary-in-fisch-all-10-fish-locations) (snippets)
- **Dredge:** Devil's Spine is a volcanic island-chain region; some catches need a Volcanic-type rod; it contains aberrations such as Bursting Anglerfish and Medusa Octopus, a blind giant "Unseeing Mother", and a Coelacanth behind an explodable wall. — [DREDGE Wiki: Devil's Spine](https://dredge.wiki.gg/wiki/Devil's_Spine); [GamesRadar](https://gamesradar.com/dredge-recording-rarities-exotic-fish); [TheGamer](https://www.thegamer.com/dredge-scariest-fish-aberrations/) (snippets)
- **Minecraft Basalt Deltas:** jagged basalt and blackstone, basalt columns, lava seas and shallow lava/magma pools, glowstone on the ceiling, dull lilac fog (#685F70) and drifting white ash particles. — [Minecraft Wiki: Basalt Deltas](https://minecraft.wiki/w/Basalt_Deltas)
- **Zelda: Breath of the Wild:** Death Mountain's heat damages Link unless he drinks a Fireproof Elixir or wears the Flamebreaker set (bought in Goron City or partly earned via a quest catching fireproof lizards). — [Zelda Dungeon Wiki: Flamebreaker Set](https://www.zeldadungeon.net/wiki/Flamebreaker_Set); [Zelda Dungeon Wiki: Fireproof Elixir](https://www.zeldadungeon.net/wiki/Fireproof_Elixir) (snippets)

### Inferences
- Gating precedent splits into (a) gear (Terraria hook, Fisch rod/submarine, Dredge rod, Zelda armour), (b) skill/level (Stardew Fishing 7), (c) quest (Fisch Dr. Glimmerfin, Stardew volcano progression). Reel It In's prestige gate (Tide 1) is type (b)/(c); a diegetic cue (e.g. a cooled-lava or basalt "plug" in the cave mouth that opens at Tide 1, or a heat-proof line from the prestige shop) would make the gate visible in the world rather than only a refused travel button, which CLAUDE.md lists as a known gap.
- Naming: avoid "Volcanic Vents", "Lava Eel", "Obsidian ___", "Magma Rod", "Ember Perch", "Obsidifish" and "Unseeing Mother" as names; biology-derived names (Plume, Smokestack, Ironfoot, Woolclaw, Glowback) are distinct. Coelacanth (current Mythic) also appears in Dredge's Devil's Spine, but it is a real animal, so only a naming coincidence.
- Reel It In's area is underwater-vent-themed but must be fished from the shore of cave pools, so the fiction is "vents breaking the surface inside a cliff cave" (like Jameos del Agua's tube-lake), not Fisch's deep-sea submarine dive. That is also a differentiator.

### Gaps
- Animal Crossing and Spiritfarer volcanic content was not researched (no clear volcanic fishing zone found or searched for).
- Minecraft dripstone caves not researched.
- Most game facts come from wiki/guide snippets that may change with patches.

## 4. Cave level design: entrance readability, light as wayfinding, landmarks, orientation, camera

### Takeaway
Use one oversized landmark visible from the entrance, light (warm vent glow + one cool skylight) as the main guide, and keep spaces wide enough that a third-person Roblox camera never fights the walls.

### Cited Findings
- In a dark exploration game, oversized, memorable props (big stalactites, boulders) act as landmarks or "weenies"; scale makes reused models distinctive; theming layers on a shared kit signal new territory cheaply; designer observed players getting "lost in 3 rooms" in early builds. — [Craig Stevenson, Game Developer, 2016](https://www.gamedeveloper.com/design/navigation-and-wayfinding-in-a-quot-dark-game-quot-part-1)
- Bright, directional lighting can highlight key areas while dim lighting signals mystery or danger. — [Unity blog: Level design basics](https://unity.com/blog/level-design-basics) (snippet; page not fetched)
- Landmarks can be periodically hidden then revealed from new angles as the player approaches. — search summary attributing this to architectural level-design writing, e.g. [Totten, An Architectural Approach to Level Design](https://gamedeveloper.com/design/excerpts-from-an-architectural-approach-to-level-design) (snippet; not verified on the page)
- Roblox camera occlusion: in `Zoom` mode the camera moves in until nothing blocks the subject; in `Invisicam` mode blocking parts turn locally translucent. — [Roblox docs: DevCameraOcclusionMode](https://create.roblox.com/docs/reference/engine/enums/DevCameraOcclusionMode.md). Developers report Zoom snapping forward jarringly or clipping in small tunnels, and that the property may not be changeable from a LocalScript. — [DevForum: Zoom to avoid clipping](https://devforum.roblox.com/t/template-games-should-have-devcameraocclusionmode-set-to-zoom-to-avoid-camera-clipping/594940); [DevForum: setting occlusion in script](https://devforum.roblox.com/t/how-can-i-set-the-occlusion-mode-of-the-players-camera-in-a-script/1802073) (forum posts, not official)
- Fisch players are told to follow coloured glowing vines to find the way down into its vent area — an in-genre example of light-coded wayfinding. — [Droid Gamers](https://www.droidgamers.com/guides/fisch-volcanic-vents/) (snippet)

### Inferences
- Entrance: a tall basalt-column portal in the cliff, lit from inside with a warm orange glow and a steam/smoke plume rising out of the cave mouth or a skylight above it, so it reads from the hub before the player reaches it. A Travel point (`Thermal`) should arrive just inside the mouth facing the vent chamber's landmark.
- Weenie: one tall black-smoker chimney in the main chamber, visible from the mouth along a straight sightline, with a smoke column reaching a skylight; smaller chimneys and a white carbonate tower act as secondary landmarks around the pools.
- Orientation: keep the layout a single loop or hub-and-spokes (mouth -> tube -> main chamber with 2-3 pools), never a maze; the "lost in 3 rooms" finding argues for a small footprint. Light the exit with daylight-coloured (cool) light so "way out" and "fishing pools" (warm) are separated by temperature, not just brightness.
- Camera: author the tunnel and chamber with generous ceilings and widths (well above the camera's default zoom distance) so `Zoom` occlusion rarely triggers; avoid thin overhangs directly above fishing spots, since the cast camera looks up and back. This is inference; no Roblox-specific cave measurements were found.
- Fishing contract: the existing `FishingZones` contract requires fishable water to be `CanCollide = false` and queryable; vent pools in a cave fit that unchanged. Zone beds (`ThermalSprings`) are named in `Audio.ZoneBeds`, so renaming the zone silences its bed (from CLAUDE.md).

### Gaps
- Robert Yang et al.'s "The Level Design Book" and worldofleveldesign were not reached in this budget; the Disney "weenie" origin appeared only in a search summary and is not cited.
- No sourced guidance found on fitting a cave into a cliff wall specifically, or on recommended tunnel dimensions for third-person cameras.

## 5. Readable, accessible colour palette for a volcanic cave

### Takeaway
Dark basalt + magma orange + teal/blue mineral water is a sound base because blue-orange is the most recommended colour-blind-safe pairing; carry meaning by luminance, shape and labels, never red vs green.

### Cited Findings
- Blue paired with orange (or red) is repeatedly called the safest colour-blind pairing; luminance (lightness) contrast is the key parameter; red/green, green/brown, green/blue, blue/purple and blue/grey pairings are commonly listed to avoid; do not rely on colour alone (use shape, icon, text). — [Smashing Magazine: Designing for colorblindness](https://smashingmagazine.com/2024/02/designing-for-colorblindness); [Venngage: Color-blind friendly palette](https://venngage.com/blog/color-blind-friendly-palette); [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=91) (snippets)
- Splatoon's locked light-orange vs dark-blue team colours are cited as a colour-blind best practice. — search summary of forum/guide sources (e.g. [Godot forum](https://forum.godotengine.org/t/color-blind-friendly-palette/49668)) (snippet; not verified)
- Minecraft's Basalt Deltas uses a desaturated lilac fog (#685F70) with white ash over black basalt, an established "readable" volcanic look. — [Minecraft Wiki: Basalt Deltas](https://minecraft.wiki/w/Basalt_Deltas)
- Real vent palette anchors: black sulfide chimneys; bright-white fresh carbonate ageing to grey/golden brown; red hemoglobin tube-worm plumes; pale/pinkish-white blind cave animals. — [Wikipedia: Hydrothermal vent](https://en.wikipedia.org/wiki/Hydrothermal_vent); [NOAA Lost City logs](https://oceanexplorer.noaa.gov/explorations/05lostcity/logs/july31/july31.html); [Wikipedia: Riftia](https://en.wikipedia.org/wiki/Riftia); [Wikipedia: Mexican tetra](https://en.wikipedia.org/wiki/Mexican_tetra)

### Inferences
- Proposed palette roles: basalt (very dark blue-grey, not pure black, so silhouettes still read), magma/vent glow (orange-amber Neon, the warm "go here" colour), mineral water (teal-blue, the fishable surface), sulfur crust (pale yellow accents), white carbonate and pale cave fauna (bright neutrals for silhouette contrast), and a desaturated violet-grey haze for depth. Creature reds (tube-worm plumes) should sit on pale bodies so the plume reads by lightness, not hue.
- The project already reserves colour roles in the UI (Coral for alerts, rarity hues green/blue/purple/orange/rose); in-world, orange lava next to the Legendary-orange rarity frame is harmless because the frame always also shows the rarity name, but in-world glow should not be the only cue for a fishing spot (add the existing bobber/zone markers or a shape cue).
- Lava (if any) should be decorative and clearly separated from fishable teal water, so players never confuse "deadly" and "fishable" surfaces by colour alone; a raised basalt rim (shape cue) helps.

### Gaps
- No contrast-ratio testing was done on the proposed palette; it should be checked with a colour-blindness simulator in Studio screenshots.
