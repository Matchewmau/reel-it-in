# Collection-completion reward ladders (bestiary / Pokédex / museum) and how big they should be

Scope note: researched 2026-12-18. Several primary wikis (Bulbapedia, stardewvalleywiki.com, Columbia's goal-gradient page) returned HTTP 403 to automated fetches, so some figures come from search-result summaries of those pages and are marked as such. Reel It In's current ladder (read from `src/shared/Config/IndexRewards.luau`) is included at the end of section 1 for comparison.

## 1. Concrete examples: what each step and full completion pay

### Takeaway
Across the genre, full completion almost never pays a big lump of currency. It pays one **unique, visible, permanent thing**: a rod, a charm, a title, a Stardrop, an achievement. The intermediate steps pay modest currency, XP or consumables. Fisch, the closest Roblox comparison, pays region pages in coins + XP + a cosmetic bobber, and full completion in a cosmetic bobber plus (with the Rod Journal) a unique rod. Luck or odds boosts appear only where the game is itself a luck/RNG game (Pokémon's Shiny Charm, Slime RNG), and they are aimed at the post-completion chase (shinies), not at finishing the collection.

### Cited Findings
**Fisch (Roblox, Fischipedia "Bestiary")**
- No reward for discovering an individual fish. The bestiary only tracks discovery dates for normal, Shiny and Sparkling variants. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Rewards are per region page and scale with the region's difficulty: Keepers Altar pays Skeleton Bobber + 1,750 C$ + 1,750 XP; Above The Clouds 5,000 C$ + 3,500 XP; Collapsed Ruins Brazier Bobber + 50,000 C$ + 175,000 XP; Cultist Lair 50,000 C$ + 175,000 XP; Tidefall Obelisk Bobber + 80,000 C$ + 215,000 XP; Regionless 5,000 C$ + 12,500 XP. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Full ("All") 100%: 50,000 C$ + 100,000 XP + **Aurora Bobber** (cosmetic), and the **Masterline Rod** if the Rod Journal is also 100%. The full-completion currency is *smaller* than the largest region page (Tidefall 80k C$ / 215k XP): the capstone's value is the unique items. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Rod Journal: each non-limited rod gives XP when unlocked; 100% of a rod location gives the Aurora Glow Lantern. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Secret, Apex, Divine Secret and Limited fish do not count toward completion (completion is kept reachable). Completing a page plays a jingle the first time it is opened, and the bookmark colour changes. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- No titles, Luck boosts or badges are listed as bestiary rewards. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)

**Stardew Valley museum (95 items: 42 artifacts, 53 minerals)**
- Full collection (95) pays a **Stardrop** (a permanent max-energy upgrade, one of a handful in the game) plus the "A Complete Collection" achievement; "Treasure Trove" is the achievement for 40 donations. — search summary of [Stardew Valley Wiki: Museum](https://stardewvalleywiki.com/museum) (direct fetch was 403)
- Mineral sub-ladder: 11 minerals → Standing Geode, 21 minerals → Singing Stone (decor). — same wiki summary
- 60 total donations → **Rusty Key** (unlocks the Sewers and Krobus's shop), delivered by Gunther next morning. A guide titled "the real reward comes at the 60th donation, not the 95th" argues the mid-ladder unlock is the most useful reward. — [Playnews](https://www.playnews.gg/en/guides/stardew-valley-the-museum-is-42-artifacts-and-53-minerals-and-the-real-reward-comes-at-the-60th-donation-not-the-95th) (headline via search; page 403)
- The 50-90 assignments conflict between sources: TheGamer lists Rarecrow 50, Bear Statue 60, Rusty Key 70, 3x Triple Shot Espresso 70, 5x Farm Warp Totems 80, Magic Rock Candy 90; the wiki gives Magic Rock Candy at 90; another guide puts Warp Totems at 90. Treat the 50-90 table as unverified. — [TheGamer](https://www.thegamer.com/stardew-valley-museum-complete-list-artifacts-minerals/); [Wonderful Museums guide](https://www.wonderfulmuseums.com/museum/all-museum-items-stardew/)
- Shape worth noting even with the conflict: Stardew's ladder pays mostly *decor and consumables* at frequent steps, *one functional unlock* mid-way, and *one permanent stat upgrade* at 100%.

**Pokémon (Shiny Charm, diploma)**
- The Shiny Charm is given for completing a Pokédex: the National Dex in Black 2 / White 2 (event-only Mythicals excluded; talk to Professor Juniper), only the Paldea Dex in Scarlet / Violet, where Professor Jacq gives **both the diploma and the Shiny Charm**. — search summary of [Bulbapedia: Shiny Charm](https://bulbapedia.bulbagarden.net/wiki/Shiny%20Charm) and [Pro Game Guides](https://progameguides.com/?p=469031)
- Effect: base shiny rate 1/4096 (Gen VI+); the charm adds two extra rolls, about 1/1365 (B2W2 listed as 1/2731 at the older 1/8192 base). Bulbapedia's tables also show a 1/512 figure for the charm combined with other methods; the summaries did not reconcile these, so quote ~3x on the base rate. In Brilliant Diamond / Shining Pearl the charm only affects breeding; in Legends: Z-A it gives three extra rerolls. — search summary of [Bulbapedia: Shiny Pokémon](https://bulbapedia.bulbagarden.net/wiki/Shiny_Pok%C3%A9mon); [Serebii BDSP](https://serebii.net/brilliantdiamondshiningpearl/shinypokemon.shtml)
- Design point: the completion reward is a *permanent odds multiplier that only matters for a cosmetic variant* (shininess), i.e. it fuels the post-completion chase without making the completed collection easier. The diploma is a pure status object.

**Animal Crossing: New Horizons**
- The only Blathers "golden plaque" rewards found are from the 2020 International Museum Day stamp rally (18-31 May): a plaque per gallery (fish, bug, fossil; sources disagree on the fourth, art vs statue). That is an event, not a completion reward. — [GameSpot](https://www.gamespot.com/articles/animal-crossing-new-horizons-guide-to-museum-day-s/1100-6477360/); [ComicBook](https://comicbook.com/gaming/news/animal-crossing-new-horizons-international-museum-day-guide); [GamesRadar](https://www.gamesradar.com/uk/animal-crossing-new-horizons-international-museum-day-is-back-until-may-31)

**Dredge**
- Filling the encyclopedia pays only the **Master Angler** achievement ("catch all known species of fish", aberrations excluded; one guide counts 67). — [TrueAchievements](https://www.trueachievements.com/a385014/master-angler-achievement); [Gamepressure](https://www.gamepressure.com/dredge-pc/trophiesachievements/ze10a48)
- The "Recording Rarities" pursuit pays 2 Research Parts per unique fish (8 total) and *nothing* for finishing it. — [Gamepressure](https://www.gamepressure.com/dredge-pc/recording-rarities/z910adc)

**Destiny 2 (seals and titles)**
- A seal is a group of Triumphs; completing it awards a title shown under the player's name. Titles are cosmetic text. — [Destinypedia: Triumph](https://www.destinypedia.com/Triumph); [DestinyTracker](https://destinytracker.com/destiny-2/articles/season-13-title-changes-gives-guardians-more-way-to-show-off-destiny-2-achievements)
- Gilding (Season of the Chosen, Feb 2021): extra objectives give the title a gold border and a count of times gilded; gilding is per season and must be redone to keep the gold status. — [GameRant](https://gamerant.com/destiny-2-season-13-title-gilding/); [Sportskeeda](https://widgets.sportskeeda.com/mmo/destiny-2-conqueror-seal-guide)
- Titles are described as "the more engaging and rewarding goals" players work toward over a season; some players asked for cosmetic items in addition to the title (a sign that a bare title can feel thin). — [GameRant](https://gamerant.com/destiny-2-season-13-title-gilding/); [Sportskeeda](https://www.sportskeeda.com/esports/news-destiny-2-community-wants-cosmetic-rewards-obtaining-seals-gilding)

**Roblox index systems**
- Slime RNG: each Index section (regular, Big, Huge, Shiny, Inverted) pays permanent Luck at completion thresholds, and every new slime crafted or rolled for the first time gives **+5% Luck**. Exact thresholds and amounts were not published in the guides found. — [Pro Game Guides](https://progameguides.com/roblox/how-to-increase-luck-in-slime-rng-roblox/); [AllThings.How](https://allthings.how/how-to-increase-luck-in-slime-rng-on-roblox/)
- Pet Simulator 99: each newly indexed pet pays Index Tokens (normal pet 1, Huge 5, Titanic 10); Index Rewards sit in the Pet Collection and unlock at Rebirth 3. — [Pro Game Guides](https://progameguides.com/roblox/how-to-get-index-tokens-in-pet-simulator-99-roblox/); [Bloxodes](https://bloxodes.com/wiki/pet-simulator-99/rebirths)

**Reel It In today (for comparison; from `src/shared/Config/IndexRewards.luau`)**
- Discover3: max(10k, 60 s income) + 5 Glowing Firefly. Discover6: max(35k, 90 s) + 5 Squid Ink. DiscoverHalf (12): max(150k, 240 s) + 3 Phoenix Ember. DiscoverMost (18): max(250k, 360 s) + 2 Starlight Roe. Freshwater / Saltwater Master: max(200k, 300 s) + 10 common-premium bait + 5% Luck each. CompleteAll (24): max(500k, 600 s) + **3 Starlight Roe** + 10% Luck + Free Rod Pull. ThermalMaster: max(200k, 240 s) + 10 Mineral Geode + 5% Luck. The whole Bestiary is a median ~8 h of play.

### Inferences
- Reel It In's completion reward **already includes 3 Starlight Roe** (about 9 h of Merchant supply at ~0.33/h) plus 2 more at DiscoverMost. The owner's complaint is therefore probably not the *size* of the payout but that it is consumable, invisible and arrives as a list of generic items. Every reference game makes the capstone a single named, permanent, visible thing (Masterline Rod + Aurora Bobber, Stardrop, Shiny Charm + diploma, title).
- Fisch is the strongest direct precedent: currency at 100% is *less* than the biggest region page, and the prestige is carried by a unique rod and a cosmetic. Reel It In already has the parts for that: a unique rod finish model (the `RodFinishes` pipeline) or a unique bobber/aura would fit, and both are cosmetic so they cost nothing in balance.
- A "Mythic bait" capstone fits Pokémon's pattern only if it serves the *post-completion* chase (mutations, Colossal weights, the Mutation Index) rather than finishing the Index; see section 4.

### Gaps
- Pokémon Oval Charm unlock and effect: not found in fetched sources (Bulbapedia blocked). Do not cite from memory.
- Animal Crossing: no source found for a reward for completing the museum itself (outside the 2020 event).
- Monster Hunter (e.g. large/small crown or monster-field-guide rewards) was not researched within the tool budget.
- Pet Simulator 99 index milestone list (what Index Tokens buy, and any permanent boosts) was not found in a reliable source; Sol's RNG and Grow a Garden index rewards were not found either.
- Stardew Valley's fish-collection completion reward (Master Angler) was not checked.

## 2. Reward types and their motivational effects (permanent boosts vs consumables vs cosmetics vs titles vs unique items)

### Takeaway
The evidence base is thin on *which* reward type works best for completion specifically, but the practice is clear and consistent: capstones are unique, permanent and visible (rod, charm, title, stat upgrade), while consumables and currency fill the small steps. The best experimental evidence is that badges/achievements (status markers with no economic value) do raise activity.

### Cited Findings
- Hamari (2015), a field experiment in *Computers in Human Behavior* ("Do Badges Increase User Activity?"), found that adding badges to a service increased user activity as intended. — [Psychology of Games summary](https://www.psychologyofgames.com/2016/07/why-do-achievements-trophies-and-badges-work/) (secondary source; the original paper was not fetched)
- Proposed mechanisms: goals raise self-efficacy, and commitment starts once progress toward an achievement begins. — [Psychology of Games](https://www.psychologyofgames.com/2016/07/why-do-achievements-trophies-and-badges-work/)
- Achievements are usually framed as offering intrinsic and extrinsic motivation at once, with mixed player responses (Cruz et al., 2017, as cited). — [arXiv 2205.15163 (Kwak 2022, PlayStation trophy dataset)](https://ar5iv.labs.arxiv.org/html/2205.15163)
- Hamari and Eranti (2011) built an achievement-design framework from a review of achievement systems, developer and player interviews, and an observational study. — [Tampere gamification group](https://webpages.tuni.fi/gamification/wp-json/wp/v2/posts/830)
- Destiny 2 titles (pure status text) are treated as a primary seasonal goal, and gilding adds a visible, countable upgrade to the same title. Some players still asked for an item alongside the title. — [GameRant](https://gamerant.com/destiny-2-season-13-title-gilding/); [Sportskeeda](https://www.sportskeeda.com/esports/news-destiny-2-community-wants-cosmetic-rewards-obtaining-seals-gilding)
- Fisch attaches an audio cue (a jingle on first opening a completed page) and a bookmark colour change to completion: cheap, visible feedback in addition to the reward. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Dredge pays only an achievement for the full encyclopedia and nothing for finishing its fish pursuit; no source found shows this hurt the game, but it is the minimal end of the range. — [Gamepressure](https://www.gamepressure.com/dredge-pc/recording-rarities/z910adc)

### Inferences
- For Reel It In, the capstone should combine (a) a permanent, visible, unique cosmetic shown to other players (the game's own "flex" pillar and the existing `IndexTitle` / rod-finish / aura rendering paths make this cheap) and (b) a title. The `IndexTitle` attribute is set but CLAUDE.md notes "nothing renders it in the world yet": rendering titles over heads or on pond signs would make every existing milestone feel bigger at no balance cost.
- Consumables (Roe, Phoenix) are fine as the "loot" part of a milestone but are a weak capstone on their own: once spent, nothing remains to show the achievement.
- Add Fisch-style feedback: a completion fanfare, a gold border on the completed Index page, and a server-wide announcement (social proof, like the existing Mythic/Colossal ride-along).

### Gaps
- No controlled study found comparing cosmetic vs functional vs consumable completion rewards on retention. The "capstone should be unique and visible" claim rests on industry practice (examples in section 1), not on experiments.
- The Hamari 2015 results (effect sizes) were not read in the original.

## 3. Reward pacing: escalation, goal-gradient, endowed progress, milestone frequency, sub-completions

### Takeaway
Effort accelerates as people near a goal (goal-gradient), and giving a head start raises completion (endowed progress: 34% vs 19% in the car-wash study). Games put small, frequent rewards early, regional/biome sub-completions in the middle, and one large capstone at the end; reward size tracks the effort of the step (Fisch's region pages range from 1,750 to 80,000 C$ by difficulty). No source gives a universal escalation ratio such as "2-3x per step".

### Cited Findings
- Kivetz, Urminsky and Zheng (2006, *Journal of Marketing Research* 43(1)): customers given a 12-stamp coffee card with 2 bonus stamps completed the 10 required purchases faster than customers with a plain 10-stamp card; the "illusionary goal progress" effect is not explained by rival accounts such as sunk cost. Reported medians differ between summaries (10 vs 15 days in one; 12.7 vs 15.6 days in another). — [Columbia Business School research page](https://business.columbia.edu/faculty/research/goal-gradient-hypothesis-resurrected-purchase-acceleration-illusionary-goal) (search summary; the PDF could not be parsed); [Chicago Booth Review](https://www.chicagobooth.edu/review/going-goal)
- The same paper's title names "purchase acceleration" as people near the reward and links it to customer retention. — [Columbia Business School](https://business.columbia.edu/faculty/research/goal-gradient-hypothesis-resurrected-purchase-acceleration-illusionary-goal)
- Nunes and Drèze (2006, *Journal of Consumer Research* 32(4)) car-wash field experiment: 300 cards; 34% of customers with a 10-stamp card pre-stamped twice redeemed, vs 19% with a blank 8-stamp card (both needed 8 washes); the endowed group also waited less between washes. — [Psychology of Games](https://www.psychologyofgames.com/2010/11/endowed-progress-effect-and-game-quests/); [RePEc record](https://ideas.repec.org/a/oup/jconrs/v32y2006i4p504-512.html) (34/19 figures from secondary summaries only)
- The effect depends on framing the task as already under way; the stated value of the free stamps did not change persistence in the follow-up study, so loss aversion does not explain it. Game advice drawn from it: start players at "2 of 12" rather than "0 of 10", grant one part of a multi-part collection. — [Psychology of Games](https://www.psychologyofgames.com/2010/11/endowed-progress-effect-and-game-quests/)
- Fisch's region rewards scale with region difficulty (from 1,750 C$ / 1,750 XP to 80,000 C$ / 215,000 XP), i.e. payout follows effort, not a fixed multiplier. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Sub-completions are standard: Fisch pays per region, Slime RNG per Index section, Stardew has a mineral sub-ladder (11, 21) alongside total-count steps. — [Fischipedia](https://fischipedia.org/wiki/Bestiary); [Pro Game Guides](https://progameguides.com/roblox/how-to-increase-luck-in-slime-rng-roblox/); [Stardew wiki summary](https://stardewvalleywiki.com/museum)
- Stardew's most useful museum reward sits at 60 of 95 donations (Rusty Key), not at 100%. — [Playnews](https://www.playnews.gg/en/guides/stardew-valley-the-museum-is-42-artifacts-and-53-minerals-and-the-real-reward-comes-at-the-60th-donation-not-the-95th)

### Inferences
- Reel It In's ladder (3, 6, 12, 18, biome masters, 24) already has early hooks and sub-completions. The gap the goal-gradient predicts is the long stretch from 18 to 24 species, which is the hardest part (the last ones are the Mythics). Options: show a "X of 24, Y left" counter with the remaining silhouettes, and reward the *last few* entries individually (see section 5) so the final stretch accelerates instead of stalling.
- Endowed progress: count the first catch of the guide quest toward the Index and show the counter from the very first screen ("1 / 24" not "0 / 24"); the paper's framing caveat means the head start must look like real progress, not a fake bonus.
- Gold escalation in the current ladder (60 → 90 → 240 → 360 → 600 s of income) is roughly 1.5-2.5x per step, in line with Fisch's effort-scaled pattern. Because it is income-scaled, it already keeps its meaning; no need to raise it.

### Gaps
- No primary-source escalation ratio ("each step 2-3x the last") was found; it remains a rule of thumb.
- The goal-gradient paper's post-reward resetting result (behaviour right after a reward) and its retention figures could not be read in the original PDF.

## 4. Risk: rewards that feed the same loop vs rewards that end it; one-off vs repeatable

### Takeaway
The reference games give the capstone something that points *past* the collection: Pokémon's Shiny Charm boosts the cosmetic shiny chase, Fisch's Masterline Rod is a rod for continued fishing, Stardew's Stardrop is a permanent stat. None of them hands out a tool that finishes the collection itself, because by then it is finished. Repeatability comes from separate systems (Destiny's per-season gilding), not from re-paying the completion reward.

### Cited Findings
- Shiny Charm: given at Dex completion and raises shiny odds about 3x (1/4096 → ~1/1365); shininess is cosmetic, so the reward fuels a new chase rather than the completed one. — [Bulbapedia: Shiny Pokémon](https://bulbapedia.bulbagarden.net/wiki/Shiny_Pok%C3%A9mon) (search summary)
- Fisch's 100% reward is a unique rod (Masterline) and a cosmetic bobber; currency at 100% is below the largest region page. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Destiny 2's repeatable layer is gilding: per-season objectives that refresh the title's gold status and increment a visible counter; the title itself is earned once. — [GameRant](https://gamerant.com/destiny-2-season-13-title-gilding/); [Sportskeeda](https://widgets.sportskeeda.com/mmo/destiny-2-conqueror-seal-guide)
- Fisch excludes Secret, Apex, Divine Secret and Limited fish from completion, so time-limited content never blocks 100%. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)

### Inferences (applied to Reel It In's constraints)
- A guaranteed-Legendary bait (Starlight Roe) given *before* completion (DiscoverMost) does help finish the Index, since the last species are Legendary/Mythic. That is a deliberate catch-up aid and is fine in small numbers (2 Roe ≈ 6 h of Merchant supply). Given *at* completion, Roe can only serve the post-completion chase (heavier fish, Void-Touched mutations via its x2 affinity, the Mutation Index), which is the Shiny Charm pattern. So 3 Roe at CompleteAll is the right *kind* of reward; it just needs a visible, permanent companion.
- Do **not** answer "not rewarding enough" with more Luck: Index Luck is capped at +50% and must stay under a Rare rod's x1.5. The capstone's +10% is already the largest single step. Shiny Charm-style power, if wanted, should go to a cosmetic or secondary roll (e.g. a small boost to mutation chance on species already in the Index, or to Colossal chance), not to rarity odds; and even that should be simulated in `longhorizon.luau` first.
- Repeatable: a periodic post-completion stipend (for example one Starlight Roe per week for completed players) is a Destiny-style "keep the status alive" reward, but it adds a permanent Mythic-bait faucet about as large as half an hour of Merchant supply per week. It also gives completed players a reason to log in weekly, which suits the existing Saturday update beat. If used, tie it to an action (e.g. "catch any Index species this week") rather than pure login, and count it in the chase-bait supply checks in `economy.luau` section 6c.
- Seasonal species (Bramble Sturgeon, Aurora Jelly) already rotate at most a week out; Fisch's exclusion of limited fish supports keeping rotating species out of any *repeatable* requirement that could lapse.

### Gaps
- No source quantifies the retention effect of a post-completion stipend vs a one-off capstone.
- No source found on players hoarding completion consumables instead of using them (a known risk with scarce bait); this would need live data.

## 5. Per-species ("first catch") rewards: how common and how big

### Takeaway
Per-entry rewards are common in Roblox collection games and small per entry: Pet Simulator 99 pays 1 / 5 / 10 Index Tokens by pet rarity, Slime RNG gives +5% Luck per new slime, Dredge pays 2 Research Parts per pursuit fish, Fisch pays nothing per fish (only per region page). They work as a constant drip that makes every new entry feel noticed.

### Cited Findings
- Pet Simulator 99: Index Tokens per new indexed pet; normal 1, Huge 5, Titanic 10 (scaled by rarity). — [Pro Game Guides](https://progameguides.com/roblox/how-to-get-index-tokens-in-pet-simulator-99-roblox/)
- Slime RNG: +5% Luck the first time each slime is crafted or rolled, on top of section-completion Luck. — [Pro Game Guides](https://progameguides.com/roblox/how-to-increase-luck-in-slime-rng-roblox/); [AllThings.How](https://allthings.how/how-to-increase-luck-in-slime-rng-on-roblox/)
- Dredge "Recording Rarities": 2 Research Parts per unique fish (8 total), no completion bonus. — [Gamepressure](https://www.gamepressure.com/dredge-pc/recording-rarities/z910adc)
- Fisch: no per-fish reward; rewards are per region page. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)

### Inferences
- Slime RNG's per-entry Luck is not transferable: Reel It In's Luck is capped and rod-protected. Per-species rewards here should be Gold (income-scaled, e.g. 15-30 s of income, scaled by the species' rarity like PS99's 1/5/10), a "NEW SPECIES" card, and maybe a Mutation-Index-style "first catch" stamp. Total per-species Gold across 24 species at ~20 s each is ~8 min of income, under the 10-min capstone, so it would not double the Index economy.
- If only one change is made, a rarity-scaled per-entry reward for the Legendary and Mythic species (the final, slowest entries) targets the goal-gradient slowdown between DiscoverMost and CompleteAll.

### Gaps
- No source gives player-retention data for per-entry vs milestone-only reward structures.
- Fisch's XP/coin value of a typical catch was not found, so its region-page rewards could not be expressed as "minutes of play".
