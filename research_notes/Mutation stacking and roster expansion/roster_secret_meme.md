# Roster expansion and a meme-themed "Secret" tier (Reel It In)

Research date: 2026-12-18. Scope: how top Roblox fishing games structure tiers above Mythic, meme fish and IP risk, roster naming and pacing, and 36 proposed original species. Project context read from `src/shared/Config/Creatures.luau` and `src/shared/Config/Rarities.luau`. Rarity drop weights there: Common 52, Uncommon 28, Rare 13, Epic 5, Legendary 1.7, Mythic 0.3 (sum ~100, so Mythic ~0.3% of base casts). Legendary and Mythic have `announce = true`. Odds inside a tier are split equally among in-season species (`CLAUDE.md`, GetCatchOdds contract).

Several big sources did not load (Dot Esports HTTP 451; Gamezebo, DroidGamers, GamesBeat and Roblox Help Center 403; NPR timed out). Where a fact rests on a search-result summary and not a fetched page, it is marked "(search summary)".

## 1. How top Roblox fishing games structure tiers above Mythic

### Takeaway
Fisch and Fish It both put a **Secret** tier above Mythic(al), and both later added an even rarer tier on top (Fisch: Divine Secret; Fish It: Forgotten). Secret odds cover a huge range: Fisch's top tier runs from 1 in 10k to 1 in 250k per fish, and Fish It's Secrets run from 1 in 250k to 1 in 4M. These games are built around high cast rates and AFK fishing, which Reel It In is not. Secret fish are found through per-fish conditions (bait, time, weather, season, event, location) and a low reel-progress speed, not through odds alone.

### Cited Findings
- Fisch's wiki lists 19 rarity tiers in this order: Trash, Common, Uncommon, Unusual, Rare, Legendary, Mythical, Exotic, Secret, Limited, Limited+, Relic, Fragment, Seed, Gemstone, Apex, Extinct, Special, Divine Secret. Several of these are event or collection categories, not steps on a luck ladder. — [Fischipedia: Fish](https://fischipedia.org/wiki/Fish)
- An older community wiki lists 13 tiers (Trash ... Mythical, Exotic, Secret, Relic, Fragment, Gemstone, Limited, Value). The tier list has grown over time. — [Fisch values wiki](https://fischvalue.simdif.com/fish_rarity%20.html) (search summary)
- Fisch says a fish's preferences (weather, season, time of day, bait, location) "generally increase catch chances" but are **not requirements**. Rarity decides how Luck affects a fish's catch rate. Completing a Bestiary page usually gives a location-themed Bobber. — [Fischipedia: Fish](https://fischipedia.org/wiki/Fish)
- Fisch had 28 Secret fish after the Lego update (article updated 2025-10-05). Each has bait / time / weather / season / event conditions, for example Mustard (Ocean, Seaweed, Rain, Summer), Long Pike (Ocean, Insect, Rain, Spring and Autumn), Dogefin (regionless, Mist Worms, Night, Clear, Winter) and Toilet Fish (regionless, Mist Worms, Day, Clear, Summer). Event Secrets (Ancient Kraken, Ancient Orca, Scylla, Moby) need a world event. Guides recommend a "Steady" enchant because Secret progress speed is very low. — [Beebom: All Secret Fish in Fisch](https://beebom.com/all-secret-fish-in-fisch)
- Fisch Divine Secret (updated 2026-01-12) is the top tier, above Apex and Secret. Odds: Cataclysm Carp and Aetherfin 1/10,000; Crustal Colossus, Tuskmaw and Lumilotl 1/15,000; Paradox Piranha 1/20,000; Razorfin 1/25,000; Seraphfin 1/250,000 (regionless). They have no weather, time or bait requirement, must be unlocked in the bestiary, and share a -45% progress-speed penalty. — [AllThings.How: Divine Secret fish](https://allthings.how/every-divine-secret-fish-in-fisch-and-how-to-boost-your-odds/)
- Older Fisch guides gave Secret fish roughly a 0.5% catch chance, varying by fish. One later guide lists Divine odds up to 1/4,500,000 for Seraphfin, which conflicts with the 1/250,000 above (different update or server type). — [Dot Esports / Destructoid / Beebom search results](https://www.destructoid.com/how-to-get-all-secret-fishes-in-fisch/) (search summary; numbers conflict between sources)
- Fish It tiers: Common, Uncommon, Rare, Epic, Legendary, Mythic, Secret (updated 2026-01-05), with 25+ Secrets: Lochness Monster, Orca, Megalodon, Kraken, Robot Kraken, Ghost Shark, Bone Whale, Hacker Shark and others. — [Pocket Tactics: Fish It fish](https://www.pockettactics.com/fish-it-fish)
- Fish It Secret odds as published by guides: Orca 1 in 1.5M, Monster Shark 1 in 2.5M, Eerie Shark 1 in 250k, Crystal Crab 1 in 750k, Armored Shark 1 in 300k, Robot Kraken 1 in 3.5M, King Crab 1 in 1.2M, Kraken 1 in 800k. One guide says a Secret needs at least the Midnight or Lucky Rod. — [Roonby, Nov 2025](https://roonby.com/2025/11/17/all-secret-fish-locations-in-fish-it-roblox-best-rods-to-catch-them-guide/amp/) (search summary)
- Fish It's Retro Island update added a "Forgotten" tier at 1 in 25M ("six times rarer than Secret"), with Secret at 1 in 4M there. It used a Restricted Fishing Area that needs a quest-exclusive rod, and weather events that roll every two hours. — [GosuGamers](https://www.gosugamers.net/entertainment/news/78347-roblox-fish-it-launches-retro-island-update-with-new-forgotten-and-secret-species)
- Fish It devs list a Secret's odds as "not published" in some cases (Bloodmoon Whale). — (search summary of Fish It guides; unverified)

### Inferences
- The genre pattern for Secret is a **named tier above Mythic** plus **conditions** plus **a harder reel** plus a **separate unlock or discovery step**. Raw odds are not what makes a Secret feel special.
- Fish It's 1-in-millions only work because players cast very fast or AFK for hours. Reel It In has a skill reel, a `MinReelTime` floor and no AFK fishing, so it needs much gentler odds. Suggestion: Secret `dropWeight` about **0.01-0.03**, which is about 1 in 3,300 to 1 in 10,000 base casts, with Luck able to raise it (`luckScaling = 1`). That is 10-30x rarer than Mythic today (0.3). It is a placeholder to run through `tools/sim/longhorizon.luau`, not a sourced value.
- Fisch's "preferences boost, not gate" model suits most of the roster. Hard gates (an event, a specific weather) fit Secret-like fish only.
- A tier above Secret (Divine / Forgotten) is how both games extended the ladder later. Leave room in `Rarities.Order` and the UI colour ladder for one more tier.

### Gaps
- No source found on **server-wide announcements** for Secret catches in Fisch or Fish It (chat or global banner). Several fetches failed. Reel It In already sets `announce = true` for Legendary and Mythic. Whether a Secret should get a cross-server announcement (MessagingService) is a design call with no evidence here.
- No source on how Secret fish are **hinted** before discovery (riddles, NPC hints, bestiary silhouettes) in these games.
- Exact current Fisch Secret odds are not public on the fetched pages. The 0.5% figure is old and unverified.

## 2. Meme-themed fish in Roblox games and IP risk

### Takeaway
Meme fish are established in the genre. Fisch already ships meme Secrets (Dogefin, Toilet Fish, Him, Friend Fish, emoji-named fish), so those names and ideas are taken. The **Italian brainrot** characters are under active US legal dispute, and a Roblox game (Steal a Brainrot) is a party to it. Named meme characters (Nyan Cat, Keyboard Cat, brainrot characters) carry real IP risk. Slang **concepts** ("aura farming", "6-7", "rizz") are low risk when used only as wordplay on an original fish, though "6 7" has pending US trademark applications.

### Cited Findings
**Meme fish already in Fisch (names to avoid)**
- Fisch Secrets include Dogefin, Toilet Fish, Friend Fish, Banana, Mustard and the emoji fish 🐋 🦑 🐟 🦈 🐡. — [Beebom](https://beebom.com/all-secret-fish-in-fisch)
- Fischipedia lists "Him" as Divine Secret and 🦋 as another emoji Secret. Other playful names: Wiifish, Rubber Ducky, DJ Spinopus, Whisker Bill, Shrimpanzee, Octophant, Gollum Snakehead. — [Fischipedia: Fish](https://fischipedia.org/wiki/Fish)

**Italian brainrot legal status (2025-2026)**
- Innovatex Labs LLC filed to trademark TUNG TUNG TUNG SAHUR in May 2025 for toys, and filed separate applications for other brainrot names **including Tralalero Tralala**. USPTO published the Innovatex application for opposition on 15 Sept (2026). Mementum Lab, which represents the creator Noxa, got an extension to oppose until 13 Jan 2027. No registrations granted as of 11 Oct 2026. Mementum has its own pending application for a stylised Tung Tung Sahur. — [The Mary Sue, 2026-10-11](https://www.themarysue.com/someone-else-is-trying-to-trademark-tung-tung-tung-sahur-and-the-viral-memes-ownership-fight-is-getting-messier/)
- **Spyder Games v. Mementum Lab** (N.D. Cal., 5:25-cv-10248): Mementum sent Steal a Brainrot's developers a cease-and-desist in Sept 2025 over Tung Tung Sahur. The developers removed the character, licensing talks failed, and they sued for a ruling that Mementum has no valid copyright. Mementum countersued for trademark infringement and gave a covenant not to sue over US copyright for 17 characters. Spyder argues that AI-generated characters lack human authorship. Sources disagree on the next hearing date (16 vs 23 Sept 2026). — [Dexerto](https://www.dexerto.com/roblox/tung-tung-tung-sahur-is-at-the-center-of-a-bizarre-federal-custody-battle-over-brainrot-characters-3381733/), [GamesBeat](https://gamesbeat.com/the-battle-over-tung-tung-tung-sahur-is-testing-the-limits-of-copyright-and-trademark-law/), [Law360](https://www.law360.com/articles/2527463/ai-brainrot-fight-tests-copyright-tm-reach-of-viral-memes) (search summaries; pages did not load)
- The character was made in 2025 by an Indonesian teen, "Noxa", with OpenAI's image tool. — [The Mary Sue](https://www.themarysue.com/someone-else-is-trying-to-trademark-tung-tung-tung-sahur-and-the-viral-memes-ownership-fight-is-getting-messier/)
- Tralalero Tralala's sound is AI-generated and was first uploaded by TikToker @eZburger401. — (search summary citing [Know Your Meme](https://knowyourmeme.com/memes/tralalero-tralala) / [Distractify](https://www.distractify.com/p/what-does-tralalero-tralala-mean))
- Steal a Brainrot's developer has also sued imitators, including a Fortnite map "Stealing Brainrots". — [PC Gamer](https://www.pcgamer.com/games/a-brainrot-themed-roblox-game-is-taking-a-brainrot-themed-fortnite-game-to-court-for-being-a-copy/) (search summary). Bloomberg (2026-03-24): "Roblox's Hit Game 'Steal A Brainrot' Battles Its Many Imitators." — [Bloomberg](https://www.bloomberg.com/news/articles/2026-03-24/roblox-s-hit-game-steal-a-brainrot-battles-its-many-imitators) (title only)

**Other named memes**
- Nyan Cat: Chris Torres says he owns the copyright to the animation but not the song (by Momo Momone / Daniwell-P, who do not want it used commercially). In 2013 Torres and Keyboard Cat's owner Charles Schmidt sued Warner Bros. and 5th Cell over the characters' use in Scribblenauts, and settled in Sept 2013 (paid). Torres is not against Nyan Cat in games, only against unlicensed commercial use. — [Wikipedia: Nyan Cat](https://en.wikipedia.org/wiki/Nyan_Cat), [Game Informer 2013](https://www.gameinformer.com/b/news/archive/2013/05/02/nyan-cat-and-keyboard-cat-creators-sue-warner-bros-and-5th-cell.aspx), [Know Your Meme Q&A](https://knowyourmeme.com/editorials/interviews/qa-with-chris-torres-the-creator-of-nyan-cat)

**Trending slang (low IP risk as concepts)**
- Dictionary.com named "6-7" ("67", "six-seven") its 2025 Word of the Year on 29 Oct 2025: Gen Alpha slang from Skrilla's "Doot Doot (6 7)", spread by the "6-7 Kid" video (a hand-juggling gesture), with no fixed meaning. Finalists included "aura farming" and "Gen Z stare". — [CBS News](https://www.cbsnews.com/news/dictionary-67-2025-word-of-the-year-meaning), [Smithsonian](https://www.smithsonianmag.com/smart-news/the-term-67-is-impossible-to-define-it-just-became-dictionary-coms-word-of-the-year-for-2025-180987650/)
- USPTO has at least two pending "6 7" applications: serial 99580852 (word mark, classes 016/025/041, applicant an LLC, not yet assigned to an examiner) and 99796671 (stylised "6" and "7" above two hands, filed 2026-04-30). Owners not shown; no link to Skrilla confirmed. — [Justia 99580852](https://trademarks.justia.com/995/80/6-99580852.html), [Justia 99796671](https://trademarks.justia.com/997/96/6-99796671.html) (search summary)

**Trend health on Roblox**
- Steal a Brainrot reached 25.4M concurrent users in Jan 2026, passing Grow a Garden. "Catch a Brainrot" was set to launch 26 June 2026. Google interest in "brainrot memes" peaked in May 2025 and has fallen since. — [Rowatcher / Think with Google trend card / KYM](https://rowatcher.com/news/is-the-brainrot-trend-dying-what-ccu-data-from-three-top-games-reveals) (search summary)
- Mid-2026 Roblox creator trends: "code rotting" videos, and characters acting out trending audios and reels. — [Know Your Meme: Roblox code rotting](https://knowyourmeme.com/memes/roblox-code-rotting) (search summary)

**Roblox Community Standards**
- "We expect you to respect the intellectual property rights of others." Content comes down after a valid rights-holder takedown, and Roblox "may also proactively delete or archive assets" it suspects infringe. The Standards don't mention memes. Relevant rules: no profanity in any language, including evasion through misspellings; no impersonating people or entities in ways that may damage their reputation; no singling people out for ridicule. — [Roblox Community Standards](https://about.roblox.com/community-standards)

### Inferences
- **High risk; do not use:** brainrot character names or designs (Tralalero Tralala = a shark in sneakers, Tung Tung Tung Sahur, Ballerina Cappuccina and others). Trademark filings and litigation are live, a Roblox game is a party, and the claimant enforces against Roblox games. Same for Nyan Cat, Keyboard Cat, Skibidi Toilet (a named web-series property; see Gaps), Big Floppa and Doge (photos of real pets) and any real person (the "6-7 Kid", the aura-farming boat kid).
- **Taken by Fisch:** Dogefin, Toilet Fish, Him, Friend Fish, emoji names, Banana, Mustard. Copying them reads as derivative even where it is legal.
- **Low risk:** an original fish whose name or behaviour is a nod to a slang **concept** (aura, 6-7, rizz, "Gen Z stare"). Never copy artwork, audio, a character design or a real person. Even so, "6 7" has pending US trademark applications (classes 016/025/041; 041 covers entertainment services). Have a fallback name ready and keep "67" out of product names and any Robux item.
- **Shelf life:** brainrot interest peaked in 2025. A meme Secret dates fast, so build it so the name and joke can be swapped in a content update without breaking saves (keep the `id` stable and change `name`, as was done with `GeyserEel`).
- Avoid "sigma" (it carries "sigma male" baggage) and toilet humour (Fisch did it, and it is a parent-complaint magnet). Not sourced; editorial judgement.

### Gaps
- Skibidi Toilet ownership and its 2023 DMCA history were not verified this session. Treat it as owned IP.
- Doge / Kabosu image rights were not found (the search returned nothing).
- Whether either "6 7" trademark application belongs to Skrilla, and its goods and services in detail, is unverified.
- No sourced list of "what Roblox's audience finds trending in late 2026". The newest sourced items are mid-2026.

## 3. Naming and theming patterns per rarity, and keeping big rosters memorable

### Takeaway
In both reference games, low tiers are real species (often plain names: Trout, Perch, Bluegill, Clownfish, Herring). Mid tiers are real species with a fantasy adjective (Hoarfrost Pike, Crystal Frilled Shark). Top tiers are monsters, myth or famous creatures (Megalodon, Kraken, Scylla, Lochness Monster, Seraphfin). Big rosters stay memorable through location, condition and event identity and through themed variants.

### Cited Findings
- Fisch Commons are plain real species (Anchovy, Bluegill, Bream, Chub, Haddock, Herring, Mackerel, Minnow, Perch, Pollock, Piranha), mixed with a few biome-flavoured names (Basalt Loach, Frostpetal Minnow, Hellfire Haddock). — [Fischipedia](https://fischipedia.org/wiki/Fish)
- Fisch mid tiers add a modifier to a real species (Hoarfrost Pike, Lightning Pike, Rockstar Hermit Crab, Magmatic Hermit Crab, Crystal Frilled Shark, Goldfin Octopus). Seasonal reskins reuse a base species (Peppermint Pike, Popsicle Pike, Santa Whale Shark, Patriot Whale Shark). — [Fischipedia](https://fischipedia.org/wiki/Fish)
- Fish It ladder: Commons are reef species (Azure Damsel, Clownfish, Reef Chromis); Mythic are big famous animals (Manta Ray, Hammerhead, Thresher Shark); Secrets are monsters and prehistoric animals (Megalodon, Mosasaur Shark, Kraken, Lochness Monster, Bone Whale) plus "Robot"/"Hacker"/"Retro" variants. — [Pocket Tactics](https://www.pockettactics.com/fish-it-fish)
- Fisch gives every fish preferences in five dimensions (weather, season, time, bait, location) and a bestiary page per location with a cosmetic reward. — [Fischipedia](https://fischipedia.org/wiki/Fish)

### Inferences
- Reel It In already follows this ladder (River Minnow, then Spotted Koi, then Alligator Gar, then Crystal Axolotl, then Thunderhead Catfish, then Jade River Dragon). Keep it: Common and Uncommon are real species with at most one adjective; Rare is a striking real animal; Epic adds a fantasy material or light (glass, moss, lantern); Legendary is a legend or weather spirit; Mythic is a named myth-scale beast; Secret is a joke or anomaly.
- With 5 species per tier per water, **silhouette is the main way to tell them apart**. That matters more here because the Index shows a solid silhouette for uncaught species (`CLAUDE.md`, Index mystery). Each new species below is given a silhouette hook that differs from its tier-mates: tall/flat, long/serpentine, round/puffed, armoured/spiky, or winged/frilled.
- Use the condition dimensions Reel It In already has (weather Clear/Rain/Storm, day/night clock, bait, the mutation set) as **soft boosts** in Fisch's style, not gates, below Secret.

### Gaps
- No published design writing (GDC talk, dev blog) from Fisch or Fish It developers on naming or roster strategy was found. The patterns above are read from the rosters themselves.

## 4. Collection pacing with 30+ species: odds dilution and conditions

### Takeaway
Reel It In picks a rarity, then splits that tier's odds **equally** across in-season species. Going from 2 to 5 species per tier cuts each species' chance by 60%, and from 2 to 4 per Mythic tier halves it. Completion time for the Index grows to match. Fisch avoids this with per-fish chances and per-fish preferences (conditions raise a specific fish's chance). Options for Reel It In: per-species weights inside a tier, condition boosts that move weight onto a fish, and discovery assists (first-catch bias).

### Cited Findings
- Fisch: preferences "generally increase catch chances" and are not requirements; rarity controls Luck scaling. — [Fischipedia](https://fischipedia.org/wiki/Fish)
- Fisch Divine Secrets each have their own fixed per-fish odds (1/10k to 1/250k) by region. — [AllThings.How](https://allthings.how/every-divine-secret-fish-in-fisch-and-how-to-boost-your-odds/)
- Fish It publishes per-fish "1 in N" odds for Secrets, which differ by fish and location (1 in 250k Eerie Shark to 1 in 3.5M Robot Kraken). — [Roonby](https://roonby.com/2025/11/17/all-secret-fish-locations-in-fish-it-roblox-best-rods-to-catch-them-guide/amp/) (search summary)
- Reel It In today: base weights C 52 / U 28 / R 13 / E 5 / L 1.7 / M 0.3. — `D:/CODE/reel-it-in/src/shared/Config/Rarities.luau`

### Inferences (arithmetic on the project's own numbers; base Luck, no bait)
- Per-species base chance in one water, before and after (equal split): Common 26% to 10.4%; Uncommon 14% to 5.6%; Rare 6.5% to 2.6%; Epic 2.5% to 1.0%; Legendary 0.85% to 0.34%; Mythic 0.15% to 0.075% (2 to 4 species).
- Expected casts to see one **specific** Mythic species at base rises from about 667 to about 1,333. The slowest-to-find species sets Index completion time, so collecting the full set gets slower too (coupon-collector effect). `CompleteAll` and DiscoverHalf / DiscoverMost are derived from the starting waters (`CLAUDE.md`, Index milestones), so they will move from 24 to 60 species and their timing changes. Re-run `longhorizon.luau --strict` (it currently has all 24 starting species at ~7.6 h).
- Options, with the trade-offs:
  1. **Per-species weight inside a tier** (for example the 2 originals 1.0 and the 3 new ones 0.67). This keeps the old fish familiar. It is not shown in `GetCatchOdds` today, which shows an equal split, so the odds sheet must change to keep disclosure honest.
  2. **Condition boosts** (Fisch's model): each new fish gets a x2-x3 weight multiplier in one weather or at one time of day. Rain and Storm cover about 31% of server time and night about half (`Weather.TimeShares`). Spread the boosts so every condition favours some fish and none is locked out.
  3. **Undiscovered-first nudge**: give species the player has not discovered a modest weight bump within the rolled tier. This speeds up completion without touching rarity odds. It changes no rarity odds, so tier disclosure stays exact, but the species split must be disclosed.
  4. **Seasons**: `Config/Seasons` already rotates species. Rotating 1 of the 5 in each tier keeps the active pool at 4 and per-species odds higher. The project rule is that a seasonal species is never out more than a week, so no milestone is locked behind a rotation.
- Secret should **not** count toward `CompleteAll`, or should have its own milestone. Fisch keeps Secrets as a prestige bestiary layer; making 1-in-10k fish a completion requirement makes the capstone feel luck-gated. Not sourced; design inference.

### Gaps
- No primary data (dev blog, analytics) on how Fisch or Fish It tuned per-species weights for retention. The mechanics are only what the wiki and guides describe.

## 5. Proposed 36 original species (18 Freshwater, 18 Saltwater)

### Takeaway
Every name below was checked against the Fischipedia full fish list (all ~555k chars read in 5 passes) and the Pocket Tactics Fish It list (2026-01-05). Exact clashes found in the first draft were replaced: Bowfin, Kelpie, Yellow Boxfish, Frilled Shark, Barreleye (Fish), Sailfish, Sawfish, Nautilus, Whale Shark and Narwhal are Fisch and/or Fish It fish. Where a real-species base word is shared (Pike, Octopus, Hermit Crab and others), the name is qualified, which is the normal genre practice. Real species names are generic and not ownable.

### Cited Findings (conflict check)
- Fisch fish found that matched draft names: Bowfin (Uncommon), Pike variants (Hoarfrost, Lightning, Northern, Long Pike = Secret, Peppermint, Popsicle, Tidal), Harvest Sunfish, Sunleaf Sunfish, Sunfish (Legendary), Trout (Common), Red Spotted Blenny, Tompot Blenny, Crab, Snow Crab, Rockstar / Magmatic Hermit Crab, Frilled Shark, Crystal Frilled Shark, Sailfish (Rare), Moray Eel, Yellow Boxfish, Ice / Depth / Dumbo / Goldfin / Blue Galapagos Octopus, Cuttlefish (Mythical), Barreleye Fish (Mythical), Flying Fish (Legendary), Flying Pufferfish, Sawfish (Legendary), Nautilus (Legendary), St. Nautilus, Whale Shark (Mythical), Colossal Whale Shark (Apex), Narwhal (Apex), Kelpie, Kerauno Wyrm (Exotic), Crystallized Seadragon (Exotic), Burnt Betta, Pink Betta, Noodle Newt, Hydra Haddock, Petrified Ammonite, Pink-Spotted Shrimpgoby. — [Fischipedia: Fish](https://fischipedia.org/wiki/Fish)
- Not found in Fisch: Muskie, Paddlefish, Crayfish, Glass Catfish, Wisp Eel, Kelpie-alternatives, Aspidochelone, Hydra (as a fish), Aura, Six Seven / 67, Sigma, Rizz, Shiner, Darter, Bullhead. — [Fischipedia: Fish](https://fischipedia.org/wiki/Fish)
- Fish It names to avoid: Narwhal (Epic), Sail fish, Flying fish, Swordfish, Lochness Monster, Megalodon, Orca, Kraken, Arowana / Ancient Arapaima, Axolotl, Lake Sturgeon, Gar, Catfish, Blue-Banded Goby, Shrimp Goby. Not found in Fish It: Muskie, Paddlefish, Bowfin, Kelpie, Aspidochelone, Nautilus, Cuttlefish, Barreleye, Sawfish, Hydra, Aura, 67, Sigma. — [Pocket Tactics](https://www.pockettactics.com/fish-it-fish)
- Reel It In already has Arowana (Auric Arowana), Axolotl, Gar, Catfish, Sturgeon, Turtle and Leviathan names, so new names avoid repeating those base words inside the same water where possible.

### Proposed roster (conditions are soft boosts unless marked GATE; silhouette hook in brackets)

**Freshwater (river, falls, lagoon)**

| Tier | Name (id) | Silhouette / colour hook | Condition boost | Conflict note |
| :--- | :--- | :--- | :--- | :--- |
| Common | Pebble Darter (`PebbleDarter`) | tiny, props itself up on its pelvic fins; sand with blue bars | Day | none found |
| Common | Silverstreak Shiner (`SilverstreakShiner`) | slim, mirror-bright side stripe that flashes | Clear | none found ("Shiner" absent) |
| Common | Whiskered Bullhead (`WhiskeredBullhead`) | squat head, long barbels; mud brown | Rain | none found |
| Uncommon | Lilypad Pumpkinseed (`LilypadPumpkinseed`) | round, flat disc; orange belly, lily-green back | Day | Fisch has Harvest / Sunleaf Sunfish (sunfish family, different name); "Pumpkinseed" not checked by exact search |
| Uncommon | Freckled Brook Trout (`FreckledBrookTrout`) | classic trout with red-and-blue freckles | Rain | Fisch "Trout" (Common) is a base-word overlap only |
| Uncommon | Copperback Crayfish (`CopperbackCrayfish`) | claws forward, segmented tail (first crustacean in Freshwater) | Night | none found |
| Rare | Tigerstripe Muskie (`TigerstripeMuskie`) | long torpedo, vertical tiger bars, duckbill jaw | Storm | none found (Fisch has many Pikes; "Muskie" absent) |
| Rare | Spoonbill Paddlefish (`SpoonbillPaddlefish`) | huge paddle snout, shark-like tail | Rain | none found |
| Rare | Ghostglass Catfish (`GhostglassCatfish`) | transparent body with visible spine (Neon bones) | Night | Fisch has several Catfish (none glass); RII has Thunderhead Catfish, so consider "Ghostglass Knifefish" |
| Epic | Moonpetal Betta (`MoonpetalBetta`) | trailing petal fins, pearl-lilac | Night | Fisch Burnt / Pink Betta (base word) |
| Epic | Wisplight Eel (`WisplightEel`) | serpentine (uses `Tail2`/`Tail3`), tail-tip wisp light | Night + Fog-free | none found |
| Epic | Mossdrake Newt (`MossdrakeNewt`) | four legs, moss frill along the back | Rain | Fisch Noodle Newt (base word) |
| Legendary | Dragongate Carp (`DragongateCarp`) | golden carp with whisker-horns (Chinese "carp leaps the Dragon Gate" legend, public domain); lives at The Falls | Storm | none found |
| Legendary | Elderbark Pike (`ElderbarkPike`) | bark-plated armour, branch-like dorsal | Day | Fisch has many "... Pike" names; rename to "Elderbark Muskellunge" if a closer distinction is wanted |
| Legendary | Rainvein Lungfish (`RainveinLungfish`) | eel-lungfish with glowing vein lines; "wakes when it rains" (real lungfish drought behaviour) | Rain (x3) | not checked exactly; no "Lungfish" seen in either list |
| Mythic | Mistmane Waterhorse (`MistmaneWaterhorse`) | horse-headed serpent with a mane of mist (generic Celtic water-horse folklore) | Storm, Night | Fisch has "Kelpie"; this avoids that word |
| Mythic | Thousand-Year Salamander (`ThousandYearSalamander`) | giant flat salamander, lantern eyes (giant salamander legend) | Night | none found |
| **Secret** | **Aura Farmer** (`AuraFarmer`) | a koi standing upright on its tail and swaying calmly, with a visible aura ring | GATE idea: bites only while the angler has not moved for N seconds before the bite ("farming aura"); boosted at sunset | concept nod to "aura farming" (Dictionary.com 2025 finalist); no character, image, audio or person copied; "Aura" absent from Fisch and Fish It |

**Saltwater (the Abyss)**

| Tier | Name (id) | Silhouette / colour hook | Condition boost | Conflict note |
| :--- | :--- | :--- | :--- | :--- |
| Common | Tidepool Sculpin (`TidepoolSculpin`) | big head, fan pectorals, mottled red-brown | Day | replaces "Tidepool Blenny" (Fisch Red Spotted / Tompot Blenny) |
| Common | Candystripe Goby (`CandystripeGoby`) | small, peppermint stripes | Clear | Fisch Pink-Spotted Shrimpgoby, Fish It Blue-Banded / Shrimp Goby (base word) |
| Common | Bottlecap Hermit Crab (`BottlecapHermitCrab`) | lives in a bottle cap instead of a shell (litter-pickup gag) | Rain | Fisch Rockstar / Magmatic Hermit Crab (base word) |
| Uncommon | Flamboyant Cuttlefish (`FlamboyantCuttlefish`) | real species: pulsing purple-yellow skin (cheap colour-cycle) | Night | Fisch "Cuttlefish" (Mythical) is a base-word overlap |
| Uncommon | Speckled Moray (`SpeckledMoray`) | serpentine, gaping jaw | Night | Fisch "Moray Eel" (base word) |
| Uncommon | Longhorn Cowfish (`LonghornCowfish`) | boxy body with two horns | Day | replaces "Yellow Boxfish" (exact Fisch name) |
| Rare | Lanterneye Spookfish (`LanterneyeSpookfish`) | transparent dome head with up-pointed eyes | Night | replaces "Barreleye" (Fisch "Barreleye Fish") |
| Rare | Pelican Gulper (`PelicanGulper`) | enormous hinged jaw, whip tail | Storm | replaces "Frilled Shark" (exact Fisch name) |
| Rare | Trench Isopod (`TrenchIsopod`) | armoured pill-bug plates (popular "giant isopod" creature) | any; deep cast | not checked by exact search |
| Epic | Lanternwing Glider (`LanternwingGlider`) | flying fish with lantern-lit wing fins | Clear, Day | avoids "Flying Fish" (Fisch Legendary, Fish It Uncommon) |
| Epic | Coralcrown Octopus (`CoralcrownOctopus`) | octopus wearing a living coral crown | Day | Fisch has 5+ "... Octopus" names (base word) |
| Epic | Mirage Seadragon (`MirageSeadragon`) | leafy seadragon whose fins shimmer and fade | Clear | Fisch "Crystallized Seadragon" (Exotic): consider "Mirage Leafdragon" |
| Legendary | Monsoon Sawshark (`MonsoonSawshark`) | saw snout with lightning teeth | Storm (x3) | avoids "Sawfish" (Fisch Legendary); "Sawshark" not checked |
| Legendary | Pearlking Ammonite (`PearlkingAmmonite`) | coiled spiral shell with a pearl crown | Night | avoids "Nautilus" (Fisch Legendary); Fisch "Petrified Ammonite" is a low-tier item (base word) |
| Legendary | Lighthouse Oarfish (`LighthouseOarfish`) | very long ribbon with red crest; a "beacon" light on its head | Storm | "Oarfish" not checked by exact search (likely exists in Fisch; check) |
| Mythic | Aspidochelone (`Aspidochelone`) | island-sized turtle with a tiny island and palm on its back (medieval bestiary legend, public domain) | Clear, Day | none found |
| Mythic | Benthic Hydra (`BenthicHydra`) | three heads on serpentine necks | Storm, Night | Fisch "Hydra Haddock" (Common) is a base-word overlap only |
| **Secret** | **Six-Seven Snapper** (`SixSevenSnapper`) | a red snapper with 6 fins on one side and 7 on the other; its pectorals "juggle" up and down | GATE idea: bites only between 6:00 and 7:00 on the in-game clock, or the card shows weights ending in .67 | concept nod to "6-7" (Dictionary.com 2025 Word of the Year); copies no song, audio or person. **Risk:** pending US "6 7" trademark applications (classes 016/025/041); fallback name "Juggling Snapper" |

Alternate Secret ideas (concept nods, low IP risk): "Gen Z Starefish" (a starfish with a blank, unblinking stare; Dictionary.com 2025 finalist "Gen Z stare"); "Rizzling Ray" ("rizz" slang); "Plot Armour Pufferfish". Avoid: anything brainrot-named, any shark in sneakers, Doge-face, toilets, Nyan-style rainbow-trail cats, "Him", "Friend Fish", emoji names.

### Inferences
- The two Secrets give each water a "you had to be there" story that players repeat (stand still to catch Aura Farmer; fish at 6-7 for the Snapper). A condition-driven Secret is easier to share as a rumour than a pure 1-in-N fish, which matches how Fisch's Secrets are known by their conditions.
- Keep Secret ids stable and names swappable (the project has done this before: `GeyserEel` became "Smokestack Eelpout") so a dated meme can be renamed in a weekly update without touching saves.
- New Secret tier UI: Reel It In's rarity colour ladder already uses grey, green, blue, purple, orange and rose-magenta, with red reserved for alerts. A Secret tier needs a non-red, non-Gold signature, such as black / void with an animated rainbow or "glitch" rim, plus its tier name and a 7th pip, because colour never carries rarity alone. Not sourced; follows `CLAUDE.md` rarity-colour rules.

### Gaps
- Names were checked against Fisch and Fish It only. Fishing Simulator, Go Fishing and Hooked! rosters were not checked (no lists fetched).
- Several replacement names were not exactly searched: Pumpkinseed, Lungfish, Sawshark, Oarfish, Isopod, Sculpin. Check them against Fischipedia before shipping.
- No legal advice was obtained. The "low risk" judgements are an inference from the sourced disputes, not a legal opinion.
