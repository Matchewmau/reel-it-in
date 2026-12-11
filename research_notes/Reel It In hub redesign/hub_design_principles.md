# Hub / town-square design principles for "Reel It In" (industry-wide, transferable to a blocky Roblox hub)

Research date: 2026-12-11. About 20 searches and fetches. Primary sources (GDC Vault listings, Game Developer write-ups of talks) are preferred; blog and aggregator sources are flagged. Items marked "unverified" come from the researcher's general knowledge with no source found in this pass. They are kept in Inferences or Gaps only.

## 1. Hub/town design in cozy and social games: what makes hubs memorable, and how vendors are presented

### Takeaway
The hubs players remember work as "home": a small, legible place with a routine of familiar service stops, a central gathering space and visible traces of other players. Their memorability comes from compact consolidation (every service within a few steps), a strong central focal point and visible other-player content, not from size. Bigger hubs with more capacity have felt emptier, not livelier.

### Cited Findings
- Hubs are towns the player returns to between adventures to restock and reflect. They give security, community and belonging, and routine plus familiar faces make them feel like home: "more than online lobbies or markets" (Heather Alexandra, Kotaku, 29 Jan 2018). — [Kotaku: Hub Worlds Can Be Games' Greatest Pleasure](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- Monster Hunter: World's Astera is a four-level base where each service is a distinct, themed station: a tradeyard for potions, a garden for honey, a forge, a quest board, and a canteen where a cat cooks. The repeated routine through these stations builds security and familiarity. — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- Dark Souls 2's Majula works through mood: a seaside refuge with a sunset sky and a chime soundtrack, used to rest, plan and reflect. — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- Splatoon 2's hub shows static displays of other players, where you can inspect their gear and read their messages; this builds community. In Dragon Ball FighterZ's explorable lobby, players chat and show off avatars, but important options can get buried under NPC interactions (a cautionary note). — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- Splatoon (2015) Inkopolis Plaza showed other players' drawings as graffiti and billboards around the plaza, and as speech bubbles above Inklings walking up to you. Splatoon 2's smaller Inkopolis Square is populated by Inklings you have played matches with or who have posted drawings. — [Inkipedia: Miiverse](https://www.splatoonwiki.org/wiki/Miiverse); [Inkipedia: Inkopolis Square](https://splatoonwiki.org/wiki/The_Square)
- Monster Hunter: World's 16-player Gathering Hub was criticised by fans as feeling emptier than older 4-player hubs: "the gathering hall of old with only four players feels more alive than World's with 16, because no one uses them". Players also complained the hub was not connected to the town, so you could not meet other players by the blacksmith. Treat this as community opinion (a change.org petition and a Steam thread), not data. — [change.org petition](https://www.change.org/p/capcom-make-gathering-hall-relevant-again-monster-hunter-world-needs-it); [Steam discussion](https://steamcommunity.com/app/2246340/discussions/0/4362373720223910362/?ctp=3)
- Monster Hunter Rise capped its Gathering Hub at 4 players and put the smithy, Buddy Board and most village services inside the hub, "so you don't need to leave the hub". — [Game8](https://game8.co/games/Monster-Hunter-Rise/archives/324834); [Fextralife wiki](https://monsterhunterrise.wiki.fextralife.com/Gathering+Hub)
- Animal Crossing: New Horizons: the plaza in front of Resident Services is where events and visitors appear, and Resident Services is one of the only starting buildings. No developer interview specifically about plaza design was found. — [Nookipedia: New Horizons](https://nookipedia.com/wiki/New_Horizons)
- Webfishing (Oct 2024, solo developer) peaked near 25,000 concurrent players a month after release. Coverage describes it as "a cozycore hangout game" with lake and seaside environments, emotes, props and text chat, where the fishing itself is simple. The Steam page pitches it as "designed around being social and hanging out with friends and strangers in the camp". Character customisation "to show off to your friends" was called one of the most rewarding parts. — [PC Gamer: chatroom fishing game](https://www.pcgamer.com/games/heres-an-adorable-cozy-little-multiplayer-chatroom-fishing-game/); [PC Gamer: dev thought 100 people would play](https://www.pcgamer.com/games/sports/webfishing-dev-thought-like-100-people-would-play-it-ever-thanks-the-24-000-people-who-flooded-in-to-play-their-silly-project-and-hints-at-future-updates); [Wikipedia: Webfishing](https://en.wikipedia.org/wiki/Webfishing)
- Disney's hub-and-spoke layout: an open central congregation space where guests regroup and choose a direction, with the castle as the focal point. Super Mario Odyssey's Bubblaine copies it: a champagne-glass tower at the centre orients players, with branching landmarks to four objectives (Game Developer, 8 Apr 2019). — [Game Developer: What Mario Learned from Mickey Mouse, Part 3](https://gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies)

### Inferences
- For a 6-player server, a compact hub matches MH Rise's 4-player lesson better than MH World's 16: six people in a tight plaza feel like a crowd, while six people in a large plaza feel like nobody is there. Keep the plaza small enough that two or three players are usually in view of each other.
- Present each vendor as a themed station with its own silhouette and prop language, Astera-style (a shrine for the rod gacha, a market counter with bait buckets, a scale and magnifier for the Appraiser, a ledger or blueprint table for pond management), not as identical stalls with signs. Players remember a place by its "cat cook" moment, so give each vendor one characterful, animated keeper or prop.
- Webfishing's success suggests the hangout itself is a feature in a social fishing game. The hub should have places to idle together (benches, a dock edge, a campfire) and not just service counters.
- Unverified (no source found in this pass): Stardew Valley's Pelican Town square hosts its seasonal festivals and has the noticeboard outside Pierre's; Sea of Thieves outposts use a consistent kit (tavern, shipwright, merchant, gold hoarder) in the same arrangement at every outpost, so players learn one layout; Destiny's Tower is a ring of vendors around a central courtyard where players dance and emote. Use these as design references, not cited facts.

### Gaps
- No primary-source interviews found for Stardew Valley, Palia, Disney Dreamlight Valley, Dredge (Greater Marrow), Cat Goes Fishing or Pokemon Center design within the tool budget.
- No GDC talk found specifically on the Destiny Tower as a social space; Bungie's GDC talks found cover world pillars, UI and networking.
- No source found on Sea of Thieves outpost layout. The Rare GDC 2018 art talk exists, but no write-up lists its rules.

## 2. Wayfinding and composition: weenies, leading lines, framing, colour-coding, breadcrumbs, readability

### Takeaway
Use one large central landmark that is visible from everywhere, a hub-and-spoke plan, a secondary landmark at the head of each spoke, and animation and saturation to pull the eye. Show each landmark only from places where it belongs, and reveal the next landmark from the current one.

### Cited Findings
- Weenies are landmarks that "beckon the guests towards them". Good weenies use staging, size, form, colour and motion. Examples: Cinderella's Castle, Space Mountain, Mario Odyssey's Sand Kingdom tower and inverted pyramid. — [Game Developer, 2019](https://gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies)
- Staging: Disney makes Splash Mountain and Big Thunder Mountain visible only from Frontierland, so a land's weenies never break the theme of a neighbouring land. Designers control what is seen, and when. — [Game Developer, 2019](https://gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies)
- Sequential weenies: in Tostarena, each landmark becomes visible from the previous one, ordered by proximity. Side weenies lead to smaller rewards and the main path to larger ones. — [Game Developer, 2019](https://gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies)
- Decision points: hubs supply the space for a choice, and weenies supply the options. — [Game Developer, 2019](https://gamedeveloper.com/design/what-mario-learned-from-mickey-mouse---part-3-decision-making-and-weenies)
- Origin: Scott Rogers (THQ) gave a GDC 2009 talk on level-design lessons from Disneyland, describing weenies as landmarks that draw guests toward locations and the castle as the hub's first weenie. — [Boing Boing summary, 2009](https://boingboing.net/2009/03/27/gamedesign-lessons-f.html/amp) (fetch returned 403; summary taken from search snippet); [craphound transcript notes](https://craphound.com/disneylandleveldesign.txt)
- Tim Cain's adaptation of Imagineer Marty Sklar's rules lists "create visual magnets" for game zones. This is a secondary wiki source. — [turbo-wiki: Everything I Learned from Disneyland](https://turbo-wiki.pages.dev/tim-cain/level-design/everything-i-learned-from-disneyland)
- Breath of the Wild (Nintendo, CEDEC 2017, not GDC): terrain built from triangles hides and reveals landmarks, so the player chooses to go over or around. "Gravity" describes landmarks placed to side-track players and pull them around points of interest. Late in development, playtesters going straight from A to B were not enjoying the game, and the breadcrumb trail of landmarks was the fix. — [Kotaku: BotW's biggest design secret](https://kotaku.com/breath-of-the-wilds-biggest-design-secret-lots-of-tria-1819113140); [GMTK: How Nintendo Solved Zelda's Open World Problem](https://gmtk.substack.com/p/how-nintendo-solved-zeldas-open-world); [translated CEDEC slides (gist)](https://gist.github.com/idbrii/e39fe96279aa1670319bfa521d907399)
- Six elements of visual guidance (Liu Xinyan, Game Developer, 13 Jan 2025):
  1. Signifiers, as a last resort (L4D2 arrows).
  2. Affordance (handles, stairs).
  3. Signal-to-noise: dense detail only where it matters, large simple shapes elsewhere (Chants of Sennaar).
  4. Instinct cues: faces, and shifts from narrow to open space.
  5. Art methods: frames and leading lines to the vanishing point; rhythm and a break in rhythm; saturation contrast (AC Valhalla's collectible plants are more saturated than the plants around them).
  6. Events: walking NPCs, flickering lights and startled birds guide attention better than static scenes.
  — [Game Developer: 6 elements of visual guidance](https://gamedeveloper.com/design/6-elements-of-visual-guidance)

### Inferences
- Hub plan: place one tall, animated, saturated central weenie in the plaza. For a fishing game this could be a lighthouse, a giant fish-shaped weathervane, a fountain with a jumping-fish statue, or a "trophy aquarium" tower. It should be visible from every pond and from the river and Abyss, so it doubles as the "way home" landmark. Each spoke (boardwalk to each pond side, river and falls, Abyss) gets its own secondary weenie at its far end, visible from the plaza: the falls' spray and mist, an Abyss lighthouse or warning beacon, and pond-owner banners.
- Use the boardwalk as the leading line. Lanterns or flag poles along it at a regular rhythm are breadcrumbs that also give scale.
- Apply staging: the Abyss's dark, moody palette should not be visible from the cozy plaza centre. Frame it through an arch or gate so it reads as "a different land".
- Hide-and-reveal works even in a compact basin. A low hedge, a market awning or a rise in the boardwalk can briefly hide a destination and then reveal it, which costs nothing on mobile.

### Gaps
- No primary transcript of Rogers' 2009 talk was retrieved (403). The specific rule list is from secondary summaries.
- No data was found on optimal hub size or traversal time for mobile; see section 6 for inference.

## 3. Colour theory for stylized environments: limited palettes, value, warm/cool, saturation hierarchy

### Takeaway
Read the scene in value first. Keep the bulk of the environment in a calmer, lower-contrast, slightly less saturated band, and reserve the highest saturation, strongest value contrast and sharpest detail for interactables. A small sampled palette (A Short Hike sampled its colours from autumn photos) gives cohesion. "More colourful" should come from a few strong, intentional accents, not from saturating everything.

### Cited Findings
- Valve (Moby Francke, TF2 art director; Gamefest, 29 Jul 2008): three levels of readability: colour (team), then silhouette (class), then fine detail (up close). The red team's world uses warm colours and natural materials (wood, brick) and the blue team's uses cool colours and industrial materials (concrete, steel). Detail is concentrated where it matters (the chest and weapons). Characters are graded from a dark bottom to a bright top, with rim light, and shadows are cool rather than black. — [Game Developer: How Valve makes art to enhance gameplay](https://gamedeveloper.com/art/in-depth-how-valve-makes-art-to-enhance-gameplay)
- Valve (Randy Lundeen, Left 4 Dead): a saturation threshold keeps key items (health packs, exits) visible, and "anything below that moves towards gray". Fog was lightened so silhouettes stayed readable. — [Game Developer, 2008](https://gamedeveloper.com/art/in-depth-how-valve-makes-art-to-enhance-gameplay)
- Test the scene in greyscale: value contrast, clean silhouettes and bright light pull the eye on their own. If contrast is spread over the whole scene, it stops directing attention; keep backgrounds and walkable surfaces at similar values so key elements stand apart (Dota 2 analysis). — [Game Developer: How to reduce visual confusion](https://gamedeveloper.com/design/how-to-reduce-visual-confusion-in-your-game); [80.lv: Sky emotional environments (Flora Yu)](https://80.lv/articles/how-to-design-emotional-game-environments-for-sky-children-of-the-light/)
- A saturated object in a muted surround draws the eye (citing Lidwell). Mirror's Edge keeps a neutral palette so red and yellow accents stand out. — [Game Developer: Design principles as applied to VR](https://www.gamedeveloper.com/design/design-principles-as-applied-to-virtual-reality)
- Do not rely on colour alone. Use size, shape, sharpness and brightness too (this helps colour-blind players), and reserve red for important things. — [Game Developer: Perceiving is believing, part 2](https://www.gamedeveloper.com/design/perceiving-is-believing-part-2)
- A Short Hike (Adam Robinson-Yu): in his GDC postmortem he said the palette was sampled directly from photos of the Canadian Shield in autumn. The art style was the first thing he built: "a cute fall forest diorama using as little pixels as possible". — [Wikipedia: A Short Hike](https://en.wikipedia.org/wiki/A_Short_Hike); [Nintendo Everything interview](https://nintendoeverything.com/interview-a-short-hike-dev-on-bringing-the-game-to-switch-inspiration-art-style-possibility-of-a-sequel-more/); [PlayStation Blog, 5 Aug 2021](https://blog.playstation.com/2021/08/05/crafting-a-tiny-open-world-a-look-behind-the-scenes-at-the-creation-of-a-short-hike/)
- Sea of Thieves (Ryan Stevenson, GDC 2018, "Visual Adventures on Sea of Thieves"): "a few simple rules permeate through all aspects of a game's visuals to create a unique stylized look". The rules themselves are not in the public write-ups. The intended feel is a timeless, evocative "pirate adventure playground". — [GDC Vault](https://gdcvault.com/play/1025015/Visual-Adventures-on-Sea-of); [80.lv summary, 9 Apr 2018](https://80.lv/articles/gdc18-visual-adventures-on-sea-of-thieves); [Game Developer video post](https://gamedeveloper.com/art/video-how-rare-crafted-the-look-and-feel-of-i-sea-of-thieves-i-)
- Fortnite (Peter Ellis, GDC 2018, "Developing the Art of Fortnite"): the team moved from a gloomy look to a comic style. A bold palette and chunky silhouettes are designed for visibility; that claim comes from a secondary article. — [GDC Vault](https://gdcvault.com/play/1024936/Developing-the-Art-of-Fortnite); [PC Games Hardware (German)](https://www.pcgameshardware.de/Fortnite-Spiel-16272/Specials/Epic-Games-Unreal-Engine-4-GDC-2018-1253176/); [PSU (secondary)](https://www.psu.com/news/the-secret-genius-of-fortnites-art-style/)

### Inferences
- A saturation ladder for the hub, low to high:
  1. Cliffs, ground and boardwalk planks: muted, mid-value earth tones, close in value to each other.
  2. Foliage and water: medium saturation.
  3. Buildings and stalls: warm and moderately saturated.
  4. Interactables (vendor awnings, the ProximityPrompt target prop, the rod shrine, travel markers): the most saturated, plus a value pop (bright top, darker base, as with TF2 characters).
  5. Neon or emissive: only for rare and live elements (the gacha shrine's glow, the Mythic trophy, event banners).
  This matches Lundeen's saturation threshold and fits Roblox parts well, since colour and Material are the main levers.
- Give each vendor a signature hue, TF2-style, repeated in its awning, flag, UI panel header and waypoint beam. The player then learns "orange = bait" and can find it at a glance. Back it with a unique silhouette (shrine roof, scale, barrel stack) for colour-blind players.
- Warm/cool zoning: a warm hub (sunset oranges, cream, coral), cool freshwater spokes (teal and green), and a deep-blue and violet Abyss. Warm colours advance and cool colours recede, so a warm hub reads as "home base" against cooler surroundings. This is a standard colour-theory principle; no game-specific source was fetched for it.
- "A bit more colourful" safely means more hue variety among the interactable layer and the accents (bunting, flower beds, lanterns, painted boats), while the large surfaces stay calm. Raising the saturation of large surfaces would erase the interactable hierarchy.
- Sample the palette, A Short Hike-style, from 1-2 reference photos or the project's `reference/` images, and cap it at roughly 8-12 named colours in a config. This keeps new decor on-palette.
- Blocky and voxel styles are already silhouette-heavy, so colour and value carry readability. Avoid many small, differently coloured parts on large surfaces; they create noise without adding readability.

### Gaps
- Specific Sea of Thieves, Fortnite, Wind Waker, BotW and Genshin Impact colour rules were not retrievable from primary text in this pass; the talks exist but no detailed write-up was found.
- No quantitative study was found linking saturation hierarchy to player task performance in games; the evidence is designer practice.

## 4. "Juice" and life in the environment: ambient motion, NPC idles, sound layers, day/night, secrets, seasonal re-dressing

### Takeaway
Motion is the strongest attention and "aliveness" cue: walking NPCs, flickering lights and startled birds guide the eye better than static scenes. Juice (wobble, squash, bounce, tweening) makes interaction feel satisfying, and audio aliveness comes from layered beds plus randomised one-shots that never audibly loop. Juice can be overdone; one GDC talk argues it can cost immersion.

### Cited Findings
- "Events" (walking NPCs, flickering lights, startled birds) guide attention more effectively than static scenes. — [Game Developer: 6 elements of visual guidance, 2025](https://gamedeveloper.com/design/6-elements-of-visual-guidance)
- "Juice It or Lose It" (Martin Jonasson and Petri Purho, GDC Europe 2012, Independent Games Summit): a live demo that adds tweening, stretching and squashing to a plain Breakout clone. Juice is things that "wobble, squirt, and bounce" and a catch-all for making a game more satisfying to interact with. One source instead places the talk at a Nordic Game event; the GDC Vault listing supports GDC Europe. — [GDC Vault](https://gdcvault.com/play/1016487/Juice-It-or-Lose); [Game Developer: Is your game juicy enough?](https://gamedeveloper.com/design/video-is-your-game-juicy-enough-)
- Counterpoint: "Don't Juice It or Lose It" (Folmer Kelly, GDC Europe 2014) argues that heavy polish can cost player immersion. — [GDC Vault](https://gdcvault.com/play/1020861/Don-t-Juice-It-or)
- Prototype's city ambience (Scott Morgan, 2009) used three tiers: background beds, a midground made from groups of world objects, and foreground reactions. The midground and background blend to create depth. — [Game Developer: Dynamic game audio ambience](https://gamedeveloper.com/audio/dynamic-game-audio-ambience-bringing-i-prototype-i-s-new-york-city-to-life)
- 3D spot loops make up most ambience assets, and many simultaneous layers should stay subtle. — [Audiokinetic: Designing ambience systems in Wwise](https://blog.audiokinetic.com/en/designing-ambience-systems-in-wwise/)
- Ghost of Tsushima's ambience system (GDC talk) adapts to time, weather and region. — [GDC Vault: Big World, Small Team](https://www.gdcvault.com/play/1026976/contactUs)
- Mood carries a hub: Majula's sunset sky and chime soundtrack are the core of its "refuge" identity. — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)

### Inferences (for a blocky hub, cheap on mobile)
- Ambient motion checklist, each item a few parts plus a client tween (Reel It In already has `AmbientBob` / `AmbientSway` / `AmbientOrbit` attributes on `Map.Decor`):
  - bunting and pennants swaying between stalls;
  - lanterns bobbing, with `NightLight` at dusk;
  - a weathervane or windmill turning;
  - gulls orbiting the central landmark;
  - occasional fish jumping in the river and plaza fountain (randomised timer, splash particle);
  - steam from a food stall;
  - a cat sleeping on a crate that wakes when approached.
  Prefer many small, slow, desynchronised motions over a few big ones (desynchronise by giving each its own `AmbientPeriod`).
- Vendor NPC idles: one looping idle plus one reaction when a player comes near or buys (wave, ring a bell, hold up a fish). This is the "cat cook" memorability from section 1.
- Sound layers for the plaza:
  - a bed (water lapping, wind, distant falls);
  - a midground of 3D spot emitters at each stall (bubbling bait tank, shrine chimes, scale clinks);
  - randomised one-shots (gulls, splashes, a bell);
  - a day/night swap (crickets and frogs at night).
- Weather and day-night should re-dress the hub: wet sheen and puddle ripples in Rain, lanterns and bunting whipping harder in Storm, lit windows at night. WeatherService already publishes `Weather`/`WeatherNext`.
- Discoverable secrets: a hidden fish carving, a bench with a plaque, a message in a bottle that changes weekly, or a small cave behind the falls. These reward exploring without adding UI.
- Seasonal and live-event re-dressing: swap bunting colours, banners and the fountain centrepiece for `LiveEvent` or `Seasons` rotations. The weekly update slot gives a natural cadence.
- Respect the Kelly counterpoint. Motion in the plaza's periphery should be slow and low amplitude so it does not compete with the interactable hierarchy or the catch celebrations.

### Gaps
- No empirical study was found quantifying how ambient life changes perceived quality or retention; the evidence is designer practice and talks.
- Joanna Orland's GDC ambience talk was referenced by a blog but not verified.

## 5. Social and retention value of hubs: show-off spaces, gathering spots, emotes and photo spots, event stages

### Takeaway
Hubs drive social play when they show other players' achievements and presence in the world (Splatoon's plaza displays of real players and their posts, avatar show-off in DBFZ and Webfishing). A social fishing hub should make catches visible in the space: trophy boards, an aquarium of the server's best catches, statues of top players. Quantitative retention data for hubs specifically was not found.

### Cited Findings
- Splatoon's plaza turned other players' drawings into in-world graffiti and billboards, and showed real players walking around; Splatoon 2's hub shows players you have played with. — [Inkipedia: Miiverse](https://www.splatoonwiki.org/wiki/Miiverse); [Inkipedia: Inkopolis Square](https://splatoonwiki.org/wiki/The_Square)
- Splatoon 2 lets you inspect other players' gear and read their messages, and Kotaku argues this builds community. — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- DBFZ/Xenoverse lobbies: players chat and show off avatars, which brings life, but important options get buried under NPC interactions. — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- Webfishing: "Crafting the perfect character to show off to your friends is one of the most rewarding parts"; emotes, props and chat; a Discord of more than 17,000 members within about 2.5 weeks; a peak of about 25,000 concurrent players. — [PC Gamer](https://www.pcgamer.com/games/sports/webfishing-dev-thought-like-100-people-would-play-it-ever-thanks-the-24-000-people-who-flooded-in-to-play-their-silly-project-and-hints-at-future-updates); [PC Gamer: chatroom fishing game](https://www.pcgamer.com/games/heres-an-adorable-cozy-little-multiplayer-chatroom-fishing-game/)
- Animal Crossing's Resident Services plaza is the stage for events and visitors. — [Nookipedia](https://nookipedia.com/wiki/New_Horizons)
- Mario Odyssey's Athens/God of War comparisons call some landmarks "picture spots" (secondary aggregator). — [AOL: How Disneyland Wrote the Video Game Rule Book](https://www.aol.com/articles/disneyland-wrote-video-game-rule-150000682.html)

### Inferences
- Show-off structures for the hub, each backed by existing systems:
  - A Trophy Aquarium tank in the plaza that renders the Server Best Catches top 5 (`BestCatchService`) as live swimming models via `CreatureModel`. It turns an existing sidebar into a world object.
  - A Hall of Anglers: blocky statues or framed boards of the all-time Heaviest and Mythics leaders (`LeaderboardService`), using a player-name plaque and the species model on a plinth.
  - A weigh-in scale stage at the Appraiser, where holding a creature (the existing `Held*` attributes) next to it shows its weight on a big board to everyone nearby.
  - A display spot for the `IndexTitle` attribute (currently unrendered, per CLAUDE.md "Not built yet"), such as a title banner over players in the plaza.
- Gathering spots: a dock-edge "sit and fish" bench row, a campfire ring, and a bandstand or event stage that hosts live events and the Storm summon ritual (CoopService).
- A photo spot: a framed scenic overlook with the central weenie and the falls composed behind it (Disney's "picture spot" idea). Roblox players screenshot and share, and Webfishing's virality came from shared fan content.
- Put the show-off elements on the path between services, not in a corner, so passive exposure happens on every vendor run. This is consistent with the MH World complaint that a hub disconnected from the services goes unused.

### Gaps
- No quantitative data (D1/D7 retention, session length) was found that isolates the effect of hub design or show-off features. Treat all retention claims as designer opinion.
- No designer statement was found on statues of top players specifically (as in WoW or Tera); unverified.

## 6. Common mistakes: clutter, colour noise hiding interactables, hubs too big for mobile, too many prompts

### Takeaway
The main failure modes are spreading contrast and saturation everywhere (nothing stands out), burying options under NPC noise, oversized hubs that feel empty, and leaning on signifiers and UI arrows instead of world composition.

### Cited Findings
- Spreading strong contrast over the whole scene defeats its purpose; contrast directs attention only when most of the scene is calmer. — [Game Developer: How to reduce visual confusion](https://gamedeveloper.com/design/how-to-reduce-visual-confusion-in-your-game)
- Signal-to-noise: dense detail only in critical areas, large simple shapes elsewhere. Signifiers such as arrows are a last resort because they break immersion. — [Game Developer: 6 elements of visual guidance](https://gamedeveloper.com/design/6-elements-of-visual-guidance)
- Important options buried under NPC interactions (DBFZ lobby). — [Kotaku, 2018](https://kotaku.com/hub-worlds-can-be-games-greatest-pleasure-1822520149)
- A 16-player hub that felt emptier than 4-player hubs, and a hub disconnected from the town services (MH World, community opinion). — [change.org](https://www.change.org/p/capcom-make-gathering-hall-relevant-again-monster-hunter-world-needs-it); [Steam discussion](https://steamcommunity.com/app/2246340/discussions/0/4362373720223910362/?ctp=3)
- Grain or effects applied uniformly tire players (Lundeen: "if we apply grain uniformly, people would get tired"). Overlays and effects belong where they mean something. — [Game Developer, 2008](https://gamedeveloper.com/art/in-depth-how-valve-makes-art-to-enhance-gameplay)
- Over-juicing can cost immersion. — [GDC Vault: Don't Juice It or Lose It](https://gdcvault.com/play/1020861/Don-t-Juice-It-or)
- BotW playtesters disliked feeling guided A-to-B; landmark gravity replaced explicit direction. — [GMTK](https://gmtk.substack.com/p/how-nintendo-solved-zeldas-open-world)

### Inferences
- Mobile traversal: keep every vendor within a short walk of each other and of the spawn-facing hub entrance. Roblox's default WalkSpeed is 16 studs/s, so a 60-80 stud plaza crosses in about 4-5 s (an inference, not a sourced target). Fast travel already covers the long spokes, so the plaza itself should be compact.
- One prompt at a time: space ProximityPrompts so no two vendor prompts overlap at a normal standing spot. On phones, overlapping prompts become a tap-target problem; see the project's `Kit.Compact.ButtonHeight` rule.
- Do not add floating signs, arrows and beams on top of good composition. Use the guide beam (`WaypointController`) only for the onboarding steps, as now, and let the weenies do the rest.
- Keep decor out of the walkable line between stalls; tall decor belongs at the plaza perimeter. Clutter in the walking path also hurts phone players using the thumbstick.
- Part-count budgets matter more than in console games. The project already cut pines for the Hot Springs budget, so ambient life should come from motion on a few parts rather than many static parts.

### Gaps
- No published Roblox- or mobile-specific study on hub size or prompt density was found in this pass.
- No source was found that quantifies "UI prompt fatigue" in hubs.
