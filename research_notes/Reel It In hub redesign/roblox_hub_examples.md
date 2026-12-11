# Roblox hub / lobby / spawn design in hit fishing, collecting, simulator and tycoon games

Research date: 2026-12-11. Scope: transferable hub patterns for "Reel It In" (6-player fishing pond tycoon, voxel creatures, central vendor hub on a boardwalk). Sources are mostly fan wikis and guide sites, which describe layouts but rarely the reasoning behind them. Primary developer statements about hub design specifically are scarce (see Gaps). Several pages in results carry odd future-dated "updated 2026" stamps from SEO guide sites; dates are reported as the page states them.

## 1. How top games structure and dress their hub (per game)

### Takeaway
The hits converge on one structure: players spawn either at their own base (tycoon/brainrot/garden) or on a single small starter island packed with every vendor (Fisch, Fish It, Blox Fruits, Pet Sim), and the shared space is designed so that other players' progress is physically visible (plots/bases in a row or ring, a central conveyor everyone watches, trading plazas). The 2026 sequel trend is toward *more* centralisation: Grow a Garden 2 moved every shop into one central area ringed by player gardens.

### Cited Findings

**Fisch (WoozyNate, launched Oct 2024)**
- Starter hub is Moosewood island; "By default, all players spawn on Moosewood Island when they load up the game." — [VGC spawn guide](https://videogameschronicle.com/guide/fisch-spawn-point); [Gamezebo](https://www.gamezebo.com/walkthroughs/how-to-set-spawn-in-fisch/)
- Moosewood sits in the middle of the map, and players are limited to it until level 10, after which they can buy a boat and roam — [Destructoid map guide](https://www.destructoid.com/fisch-map-with-all-islands-and-npcs/); [DroidGamers map guide](https://www.droidgamers.com/guides/fisch-map-guide/)
- Moosewood vendors: Merchant (rods up to Lucky Rod, crab cages, buys fish), Appraiser, Angler, Inn keeper, Shipwright (boats bought and spawned), Lantern Keeper, a tutorial NPC, and a "Gamepass board" (monetisation surfaced as a physical board in the hub) — [Gamezebo Fisch map](https://www.gamezebo.com/walkthroughs/fisch-map/); [Destructoid](https://www.destructoid.com/fisch-map-with-all-islands-and-npcs/); [Fisch Wiki: Merchant](https://fisch.fandom.com/wiki/Merchant)
- The hub contains fishing spots of its own (docks/pier and the Moosewood pond, ~16 fish), so the first catch happens inside the hub without travel — [esports.gg Moosewood bestiary](https://esports.gg/guides/roblox/moosewood-bestiary-in-fisch-a-complete-list-and-guide/)
- A rotating Traveling Merchant appears at the end of the Moosewood docks (or on one of 4 islands at random) — a timed "come look" vendor that pulls players back to the hub — [VGC Traveling Merchant](https://videogameschronicle.com/guide/fisch-traveling-merchant-locations-and-stock); [Gamezebo](https://www.gamezebo.com/walkthroughs/fisch-travelling-merchant/)
- A giant landmark (Statue of Sovereignty) on a tiny island visible near Moosewood (sources disagree whether north of Moosewood or between Moosewood and Sunstone) — [Destructoid](https://www.destructoid.com/fisch-map-with-all-islands-and-npcs/); [Gamezebo](https://www.gamezebo.com/walkthroughs/fisch-map/)
- Developer (Creator Spotlight, 22 Nov 2024): seven islands plus two hidden locations; each island has its own feel, fish, NPCs and surprises; Moosewood is named for its striped maples, with red maples scattered around (a single signature colour accent for the hub); "cozy fishing adventure" drawing on Stardew Valley's fishing; peak ~470,000 CCU after the FischFright Halloween event put it on the front page — [DevForum Creator Spotlight: WoozyNate](https://devforum.roblox.com/t/creator-spotlight-woozynate-makes-a-splash-with-fisch/3269481)
- Launch thread (5 Oct 2024): players praised the "realistic and beautiful" atmosphere and detailed buildings/terrain, but also reported lag and device strain — [DevForum: New Roblox Fishing Game (Fisch)](https://devforum.roblox.com/t/new-roblox-fishing-game-fisch/3183374)

**Fish It! (Fish Atelier, launched 21 Oct 2024)**
- Players spawn on Fisherman Island (formerly Stingray Shores), the starter island; it hosts the Rod Shop, Rod Skin Shop, Bobber Shop and Boat Shop together, plus 23 fish species — [Sportskeeda: where is Fisherman Island](https://www.sportskeeda.com/roblox-news/where-fisherman-island-fish-it); [Sportskeeda beginner's guide](https://www.sportskeeda.com/roblox-news/fish-it-a-beginner-s-guide)
- Note that cosmetics (rod skins, bobbers) get their own stalls in the starter hub, separate from power items — [Sportskeeda](https://www.sportskeeda.com/roblox-news/where-fisherman-island-fish-it)
- Growth: ~50K average CCU Aug 2025 -> 186K Sep 2025 -> passed 1M CCU Dec 2025; all-time peak 2,716,766; ~267K CCU and 4.2B visits in March 2026; average session 77.25 min. The same article also says "500K+" peak, an internal inconsistency; one creator questioned bot inflation — [RoWatcher, 2026](https://rowatcher.com/news/fish-it-reels-in-270k-players-inside-roblox-s-most-addictive-casual-game-of-2026)
- Odds displayed as "1 in X" per fish; core loop cast -> sell -> upgrade rod -> unlock islands; 8 islands — [RoWatcher](https://rowatcher.com/news/fish-it-reels-in-270k-players-inside-roblox-s-most-addictive-casual-game-of-2026)

**Grow a Garden (BMWLux / Jandel, launched 26 Mar 2025) and Grow a Garden 2**
- Original: square plots in a straight row; shops spread so players walked across the map; Seed shop (run by NPC Sam) and Gear shop (Eloise) — sources disagree on whether Gear sits opposite or in front of Seeds — [All Things How: GAG2 changes](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/); [Sportskeeda: all merchants](https://widgets.sportskeeda.com/roblox-news/all-merchants-in-grow-a-garden); [esports.gg gear shop](https://esports.gg/news/roblox/where-to-find-the-gear-shop-in-grow-a-garden)
- New players start with two empty dirt plots, a shovel and 20 Sheckles — [Sportskeeda beginner's guide](https://opera.sportskeeda.com/roblox-news/grow-garden-a-beginner-s-guide)
- Grow a Garden 2: circular map with player gardens arranged around a shared centre; Seeds, Sell, Gear, Props and Guild booth (with leaderboards) all in one central area "which cuts down on walking, especially in crowded servers"; pets now spawn randomly across the map for a limited time instead of being sold at a booth; on-screen day/night timer; art moved from blocky LEGO-style to smoother rounder shapes with crops that animate as they grow (page updated 13 Jun 2026) — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- Server-wide random weather events apply bonuses to every crop on the server and are shown on screen; admin-only weather is typically triggered just before the weekly update — [Sportskeeda weather guide](https://www.sportskeeda.com/roblox-news/grow-garden-weather-events-guide); [Pro Game Guides](https://progameguides.com/roblox/all-weather-types-in-grow-a-garden-roblox/)
- Numbers (Jandel, GamesBeat, 7 Sep 2025): ~500 CCU when Splitting Point joined, ~100K CCU in two weeks, ~1M in about a month, peak 22.3M CCU, ~60M DAU, ~30B plays; weekly updates; offline growth ("a novel concept for Roblox") — [GamesBeat interview](https://gamesbeat.com/janzen-madsen-interview/). PocketGamer.biz gives the peak as 21.3M (June 2025) and quotes 21.1M, so figures conflict — [PocketGamer.biz](https://www.pocketgamer.biz/robloxs-peak-concurrent-user-count-hits-record-474m-as-steal-a-brainrot-and-grow-a-garden-compete/)

**Steal a Brainrot (2025)**
- Layout: a central red conveyor ("red carpet") runs through the middle of the map between two tunnels; units spawn, walk along it and vanish if not bought; player bases are lined up on either side — [Sportskeeda map guide](https://www.sportskeeda.com/roblox-news/steal-brainrot-map-guide); [Of Zen and Computing red carpet guide](https://www.ofzenandcomputing.com/steal-a-brainrot-red-carpet-guide)
- Every unit on the belt carries a floating tag with name, rarity, income and price; boards above the belt count down to guaranteed Legendary and Mythic spawns; players spawn on their own base labelled "YOUR BASE", with a green Collect zone, a cash-multiplier readout, and per-unit floating "Collect" labels; other bases show the owner's name above — [All Things How: money loop](https://allthings.how/how-the-money-loop-works-in-steal-a-brainrot-belt-base-and-tool-shop/)
- Peak 20M CCU on 23 Aug 2025 (second game to hit that, after Grow a Garden) — [PocketGamer.biz](https://www.pocketgamer.biz/robloxs-peak-concurrent-user-count-hits-record-474m-as-steal-a-brainrot-and-grow-a-garden-compete/)

**Pet Simulator 99 / Pet Simulator X (BIG Games)**
- Fan-compiled lists put the following in the PS99 Spawn area: Shop, Mailbox, Social Rewards, VIP, Group Rewards, Pet Box, The Index, Leaderboard, Trading Plaza — i.e. every social and monetisation surface clusters at spawn — [Roblox Wiki: Pet Simulator 99](https://roblox.fandom.com/wiki/BIG_Games_Pets/Pet_Simulator_99) (fan wiki; unverified against the game)
- The Trading Plaza and its 60-second Auction Board make trading "arguably as central to PS99 as hatching"; a Pro Trading Plaza is gated behind owning 5 Huge pets or 1 Titanic (a status-gated room as a flex) — [RoWatcher: PS99 monetisation](https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine); [Sportskeeda trading guide](https://www.sportskeeda.com/roblox-news/pet-simulator-99-trading-packs-world-guide)

**Bee Swarm Simulator (Onett)**
- 6 hives per server, all in the Starter Zone where players spawn, so every player's hive (their collection) is side by side in public view; the Noob Shop (bags, tools, hats, boots, belt) sits next to the first field below the Star Hall entrance — [BSS Wiki: Hive](https://bee-swarm-simulator.fandom.com/wiki/Hive); [BSS Wiki: Starter Zone](https://bee-swarm-simulator.fandom.com/wiki/Starter_Zone); [BSS Wiki: Noob Shop](https://bee-swarm-simulator.fandom.com/wiki/Map:Noob_Shop)
- Hive slot expansion is sold at a separate, higher Mountain Top Shop (progression shops placed further up/out than the starter shop) — [BSS Wiki: Hive Slot](https://bee-swarm-simulator.fandom.com/wiki/Hive_Slot)
- A separate "Hive Hub" social location was added 12 Jan 2024 — [BSS Wiki: Hive Hub](https://bee-swarm-simulator.fandom.com/wiki/Hive_Hub)

**Blox Fruits starter islands**
- Pirate Starter: houses in a circle around a central grassy area; Marine Starter: a multi-tiered haven with a dock at the front. Both carry a Blox Fruit Dealer, quest giver, boat dealers (incl. luxury), sword dealer and a recruiter for the other faction — [Sportskeeda Pirate starter](https://sportskeeda.com/roblox-news/starter-island-pirate-guide-roblox-blox-fruits); [Sportskeeda Marine starter](https://www.sportskeeda.com/roblox-news/starter-island-marine-guide-roblox-blox-fruits); [Blox Fruits Wiki: Pirate Starter](https://blox-fruits.fandom.com/wiki/Pirate_Starter)

**Adopt Me! (Uplift Games)**
- Adoption Island gets full seasonal re-skins: a Halloween makeover with signposts pointing to new areas (Carnival, Hotel, Manor); a winter version placing an Ice Palace where the Neighborhood was — [All Things How: Halloween teaser](https://allthings.how/adopt-me-halloween-teaser-monster-mansion-house-and-the-new-island-map/); [Of Zen and Computing winter guide](https://www.ofzenandcomputing.com/adopt-me-winter-update-guide)
- Earlier record: 439,537 concurrent players during an update — [Medium/Roblox Developer, cited via search result](https://medium.com/roblox-developer/outstanding-achievement-developers-discuss-update-that-got-adopt-me-over-400k-concurrent-players-f3592d06a88) (page returned 403; figure from search snippet only)

**Dress to Impress**
- Players wait between rounds in a lobby (Lana's Salon), then go to the runway; makeup is changed by sitting near a mirror; a seasonal (spooky) update revamped the lobby, runway and dressing room — [BlueStacks theme guide](https://www.bluestacks.com/blog/game-guides/roblox/rl-dress-to-impress-theme-guide-outfit-ideas-en.html); [rblxguide beginner's guide](https://rblxguide.com/games/dress-to-impress/updates/beginners-guide); [Sportskeeda definitive guide](https://sportskeeda.com/roblox-news/dress-to-impress-a-definitive-guide) (sources conflict on some room details)

### Inferences
- Two hub archetypes dominate: (a) "spawn at your own base" with the shared space as a stage between bases (Steal a Brainrot, Grow a Garden, Bee Swarm hives); (b) "spawn on a dense starter island" where every vendor, a first fishing spot and the monetisation board live within a few seconds' walk (Fisch, Fish It, Blox Fruits, PS99). Reel It In already does (a) for ponds; its hub should borrow (b)'s density: all four vendor stalls within one camera frame of each other.
- Grow a Garden 2's move from a row to a ring with a central shop cluster is the closest structural analogue to Reel It In's basin (ponds on both sides, hub in the middle) and is evidence that a hit studio judged "everything central" better for crowded servers.
- Fishing hits put a fishable spot inside the starter hub (Moosewood pond and docks). A small decorative-but-fishable feature in or beside the hub would shorten spawn-to-first-cast.
- Fish It's separate cosmetics stalls (rod skins, bobbers) are a precedent for physically separating paid/cosmetic surfaces from earned-power vendors, which matches Reel It In's "paid items clearly distinguished" rule.

### Gaps
- No primary developer source describes why any of these hubs were laid out the way they were; layouts come from fan guides.
- PS99 spawn contents are from a fan wiki; the PSX Spawn World wiki page returned 402 and could not be read.
- Steal a Brainrot shop placement relative to the belt was not confirmed by any source.
- No reliable colour-palette descriptions were found for any hub; palette notes below are inference.
- Adopt Me developer write-up (Medium) was not readable (403).

## 2. What developers and Roblox say about hub/lobby design, FTUE and polish

### Takeaway
Roblox's official guidance is about the funnel, not the art: players decide "within minutes", so the spawn area must show the core loop and visible goals immediately and end the first minutes with a celebratory moment. Developer statements tie growth to events and trailers more than to hub art; community feedback on simulator lobbies consistently asks for a coherent palette, denser decor and less empty space.

### Cited Findings
- Roblox Creator Docs: onboarding is judged on Day 1 retention and onboarding goals; players often decide whether they're interested "within minutes"; keep early thresholds low; give free starter items; surface short, mid and long-term goals "in highly visible places", in the world or the UI; end onboarding with a deliberate moment of joy (rewards, animations, celebratory effects) — [Roblox Docs: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Roblox suggests A/B testing tutorial steps (e.g. shorter dialogue vs a guided arrow) via Experiments, and tracking drop-off as a funnel — [Roblox Docs: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding); [DevForum: Improving Onboarding through Funnel Events](https://devforum.roblox.com/t/improving-onboarding-through-funnel-events/3064458)
- Roblox staff mention visual elements that guide players and contextual tutorials shown when most relevant — [DevForum: Learn More About FTUE & Onboarding](https://devforum.roblox.com/t/learn-more-about-first-time-user-experience-onboarding/2621940)
- Roblox engagement docs: joining is low-friction, so get players into the fun part quickly; check whether a new intro step added friction — [Roblox Docs: Engagement](https://create.roblox.com/docs/en-us/production/analytics/engagement)
- Roblox environmental-art curriculum uses colour to signal territory (one team's spawn mint, the other carnation pink) and frames environment art as giving players contextual information about the world — [Roblox Docs: Construct your world](https://create.roblox.com/docs/tutorials/curriculums/environmental-art/construct-your-world); [Environmental art curriculum](https://create.roblox.com/docs/tutorials/curriculums/environmental-art)
- WoozyNate (Fisch): events should add a new challenge, feature or exclusive gift plus lore, "not just cosmetic changes"; multiple end goals (collecting, stats, competition) give reasons to return; the experience-page trailer drove much organic traction — [DevForum Creator Spotlight](https://devforum.roblox.com/t/creator-spotlight-woozynate-makes-a-splash-with-fisch/3269481)
- Jandel (Grow a Garden): broad, familiar theme ("Everyone likes to farm, to watch something grow"); persistent offline growth; weekly updates; player-first decisions — [GamesBeat](https://gamesbeat.com/janzen-madsen-interview/)
- DevForum community feedback on simulator lobbies: "the color scheme doesn't match", "the random colors dont fit", stay consistent with one style ("stay low poly themed"), bushes and borders "too basic", "there is still a lot of open area" (fill it or make the map smaller), add textures to grass/water, add lighting effects — [DevForum: How would you rate my Simulator Lobby](https://devforum.roblox.com/t/how-would-you-rate-my-simulator-lobby-so-far/1891111)
- Other DevForum lobby threads: add greenery and varied props, shrink spawn pads so they don't dominate the centre, add small secrets/activities, keep the spawn clear of hazards and positioned so the map's underside can't be seen, match the theme and colours — [DevForum: What should I add to my game spawn](https://devforum.roblox.com/t/what-so-i-add-to-my-game-spawn/1912057); [Looking for ideas to make spawn better](https://devforum.roblox.com/t/looking-for-ideas-to-help-make-spawn-better-and-appeal-to-players-more/395728); [Looking for lobby improvement tips](https://devforum.roblox.com/t/looking-for-lobby-improvement-tips/2458995)
- Off-platform reference: Epic's Fortnite Creative docs say a pregame lobby should offer players a fun environment while they wait — [Epic: Building pregame lobbies](https://dev.epicgames.com/documentation/en-us/fortnite/building-pregame-lobbies-in-fortnite-creative)
- Performance is part of first impression: Roblox retention docs say to test across devices and monitor crash rates and frame rates on every update — [Roblox Docs: Retention](https://create.roblox.com/docs/production/analytics/retention); Fisch launch-thread complaints were about lag and device strain despite praise for visuals — [DevForum Fisch thread](https://devforum.roblox.com/t/new-roblox-fishing-game-fisch/3183374)

### Inferences
- The hub's job per Roblox's own docs is to make goals visible in the world. For Reel It In that means the next purchasable things (rod tiers, pond slots, bait) should be physically displayed at stalls, not only in menus.
- Developers credit growth to events and content cadence rather than hub art; hub polish is a first-impression and retention multiplier, not a growth driver by itself. I found no quantitative evidence linking hub visual polish to retention.
- The community feedback pattern (one palette, one style, no empty ground, textured surfaces) is the practical bar reviewers apply to simulator lobbies.

### Gaps
- No RDC/GDC talk specifically on Roblox hub/lobby art was found in this pass.
- No studio statement quantifying the retention effect of visual polish in a spawn area was found.
- No primary statements from BIG Games, Uplift Games, Onett or Fish Atelier about their hubs were found.

## 3. Recurring "tricks" across hit games

### Takeaway
The patterns with evidence in more than one hit are: (1) every vendor clustered at spawn, (2) floating info tags above items/units, (3) physical countdown boards for timed stock or guaranteed rares, (4) rotating/traveling vendors, (5) players' collections displayed side by side in public view, (6) leaderboards in the spawn area, (7) server-wide events and seasonal re-skins that change the hub's look, (8) a giant visible landmark near spawn. Animated awnings, glowing ground paths and NPC idle animations are common in practice but I found no sourced write-up of them.

### Cited Findings
- **All vendors clustered at spawn**: Fisch Moosewood (merchant, appraiser, shipwright, gamepass board) — [Gamezebo](https://www.gamezebo.com/walkthroughs/fisch-map/); Fish It Fisherman Island (rod, rod skin, bobber, boat shops) — [Sportskeeda](https://www.sportskeeda.com/roblox-news/where-fisherman-island-fish-it); PS99 spawn (shop, VIP, index, leaderboard, trading plaza) — [Roblox Wiki](https://roblox.fandom.com/wiki/BIG_Games_Pets/Pet_Simulator_99); GAG2 central shop cluster — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- **Floating info tags**: Steal a Brainrot belt units carry name/rarity/income/price tags; bases show owner names and per-unit Collect labels — [All Things How](https://allthings.how/how-the-money-loop-works-in-steal-a-brainrot-belt-base-and-tool-shop/)
- **Countdown boards**: Steal a Brainrot boards over the belt count down to guaranteed Legendary/Mythic spawns — [All Things How](https://allthings.how/how-the-money-loop-works-in-steal-a-brainrot-belt-base-and-tool-shop/); PS99 60-second Auction Board — [RoWatcher](https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine)
- **Rotating/traveling vendors**: Fisch Traveling Merchant at the Moosewood docks or one of 4 islands — [VGC](https://videogameschronicle.com/guide/fisch-traveling-merchant-locations-and-stock); GAG2 pets spawn randomly across the map for a limited time — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- **Collections displayed publicly side by side**: 6 Bee Swarm hives in the starter zone — [BSS Wiki](https://bee-swarm-simulator.fandom.com/wiki/Hive); Steal a Brainrot bases lining the belt — [Sportskeeda](https://www.sportskeeda.com/roblox-news/steal-brainrot-map-guide); GAG gardens in a row (original) or ring (GAG2) — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- **Status-gated rooms**: PS99 Pro Trading Plaza needs 5 Huge or 1 Titanic pet — [Sportskeeda](https://www.sportskeeda.com/roblox-news/pet-simulator-99-trading-packs-world-guide)
- **Leaderboards at spawn**: PS99 spawn includes a Leaderboard — [Roblox Wiki](https://roblox.fandom.com/wiki/BIG_Games_Pets/Pet_Simulator_99); a Packt simulator book describes three leaderboards at the spawn area (lifetime currency, kills, strength) — [Packt](https://subscription.packtpub.com/book/game-development/9781803234670/11/ch11lvl1sec66/experience-systems); GAG2's Guild booth shows leaderboards — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- **Leaderboards with avatar "statues"**: a DevForum system puts the top 3 players' avatars on rigs beside each in-world board, looping emotes, re-applied only when rank changes — [DevForum: global leaderboards with top 3 avatars](https://devforum.roblox.com/t/roblox-leaderstats-global-leaderboards-system-tab-menu-in-world-boards-top-3-avatars/4567047); Roblox now supports registering an OrderedDataStore for platform Friends/Global leaderboards — [DevForum beta](https://devforum.roblox.com/t/beta-add-persistent-friends-and-global-leaderboards-easily/4832224)
- **Events that change the world's look**: Adopt Me Halloween and winter re-skins of Adoption Island — [All Things How](https://allthings.how/adopt-me-halloween-teaser-monster-mansion-house-and-the-new-island-map/); [Of Zen and Computing](https://www.ofzenandcomputing.com/adopt-me-winter-update-guide); Grow a Garden server-wide weather, admin weather before weekly updates — [Pro Game Guides](https://progameguides.com/roblox/all-weather-types-in-grow-a-garden-roblox/); Fisch FischFright with hidden ingredients respawning every 30-60 min — [Creator Spotlight](https://devforum.roblox.com/t/creator-spotlight-woozynate-makes-a-splash-with-fisch/3269481); Dress to Impress seasonal lobby revamp — [Sportskeeda](https://sportskeeda.com/roblox-news/dress-to-impress-a-definitive-guide)
- **Signposts teasing new areas**: Adopt Me's Halloween island had signposts pointing to areas not yet on the map — [All Things How](https://allthings.how/adopt-me-halloween-teaser-monster-mansion-house-and-the-new-island-map/)
- **Giant landmark near spawn**: Fisch's Statue of Sovereignty — [Destructoid](https://www.destructoid.com/fisch-map-with-all-islands-and-npcs/)
- **Monetisation as a physical object**: Fisch's Gamepass board on Moosewood — [Destructoid](https://www.destructoid.com/fisch-map-with-all-islands-and-npcs/)
- **Single signature colour accent**: Fisch's Moosewood uses red maples scattered around the starter island — [Creator Spotlight](https://devforum.roblox.com/t/creator-spotlight-woozynate-makes-a-splash-with-fisch/3269481)

### Inferences
- Transferable to Reel It In (most to least evidence):
  1. Keep all four stalls in one compact plaza with the boardwalk spokes leaving it; nothing a new player needs should be off-camera from spawn-to-hub arrival.
  2. Put floating tags (name, rarity colour, price) over displayed items at stalls: rods on racks at the Rod Shrine, bait jars at the counter, the featured Merchant deal on a pedestal with its real rotation timer.
  3. Add an in-hub countdown board (weather forecast from `WeatherNext`, live event, Merchant rotation, next update), which matches the truthful-countdown policy already in the project.
  4. A "catch of the server" showcase aquarium/pedestal driven by the existing Server Best Catches data, plus physical all-time boards with top-3 avatar rigs from `LeaderboardService` — the social-flex equivalent of PS99's spawn leaderboard and BSS's public hives.
  5. One giant, readable landmark visible from every pond (a lighthouse, giant bobber or totem fish) so players can orient across the ~480-stud basin.
  6. Seasonal/event skins of the hub (banners, lights, colour grading) driven by `LiveEvent` attributes, and Storm/Rain visibly changing the plaza.
  7. A small fishable feature in the hub (a fountain or dock edge) so the first cast is possible without walking.
- Animated awnings, bobbing signs, NPC idle loops and glowing paths are plausible from general observation of these games, but no source in this pass documents them; treat them as craft choices, not evidence-backed patterns. Reel It In already has the `AmbientBob`/`AmbientSway` decor contract that could drive them.

### Gaps
- No sourced descriptions of awning colours, sign animation, NPC idle animation or glowing ground paths in any named game.
- No source confirms showcase/aquarium displays of rare catches in the hub of any fishing hit (Fisch's Appraiser exists, but no public trophy display was documented).
- Whether Fisch or Fish It put leaderboards physically in the starter hub was not confirmed.

## 4. Mobile considerations for hubs

### Takeaway
About 80% of Roblox daily users play on mobile, so the hub must read at phone scale: few, large, high-contrast landmarks and signs, a short walk between vendors, and low part counts. Direct sources on mobile-specific hub design were not found; the guidance here is inferred from platform data and the centralisation trend.

### Cited Findings
- Roblox's annual report: mobile is 80% of DAU (82.9M in 2024), PC 17%, console 3%; mobile earns only 46% of Robux revenue — [PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue); GameAnalytics finds nearly half of players split time between PC and mobile, with mobile-only at 7-10% (methodology differs from Newzoo's ~25%) — [GameAnalytics 2025 Roblox report](https://www.gameanalytics.com/cn/reports/2025-roblox-report); [gamedevreports summary](https://gamedevreports.substack.com/p/gameanalytics-key-roblox-and-roblox)
- GameAnalytics: the game should feel seamless on a high-end desktop or a low-end phone — [GameAnalytics report](https://www.gameanalytics.com/cn/reports/2025-roblox-report)
- GAG2 centralised all shops explicitly to cut walking in crowded servers — [All Things How](https://allthings.how/grow-a-garden-2-every-major-change-in-the-roblox-sequel/)
- Fisch launch feedback flagged device strain and lag on older hardware despite praise for visuals — [DevForum Fisch thread](https://devforum.roblox.com/t/new-roblox-fishing-game-fisch/3183374)
- Jandel called Roblox's upcoming automatic LOD generation "massive" — [GamesBeat](https://gamesbeat.com/janzen-madsen-interview/)
- Roblox docs: test on different devices and monitor frame rates on every update — [Roblox Docs: Retention](https://create.roblox.com/docs/production/analytics/retention)

### Inferences
- On a phone the camera shows less and text is tiny: stall identity should come from silhouette and colour (one distinct awning colour and a large icon prop per stall: a giant rod, a bait jar, a scale, a pond/house), not from small text signs.
- Billboard tags should cap at 2-3 lines and use rarity colour as the main signal.
- Density should come from a few large chunky props rather than many small parts, to keep part counts within the mobile budget already set in `Config/Performance`.
- Keep the plaza compact so a phone player can see all stalls in one frame on arrival.

### Gaps
- No Roblox doc or developer post specifically about mobile hub scale, sign readability distances or prop density was found.
- No measurements (sign size vs readable distance on phone) were found.
