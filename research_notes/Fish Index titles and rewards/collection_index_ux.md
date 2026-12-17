# Collection index ("Fish Index") UX: mystery entries, first-catch reveal, and icon+label buttons on mobile

Scope: how creature-collecting and fishing games present undiscovered vs discovered log entries, "seen but not caught" states, first-catch staging, detail-panel stats, and evidence on icon+text action buttons for a phones-first Roblox UI. Research pass of 2026-12-18; 20 tool calls. Several primary pages (Stardew wiki, Apple HIG, a 2026 Fisch list) returned 403 or empty and are listed under Gaps.

## 1. How well-known collection logs present undiscovered entries (what is hidden vs shown)

### Takeaway
The dominant pattern is a dark silhouette in the slot (Fisch, WEBFISHING, Pokémon GO for seen species), with the name and lore withheld but some hint kept: Fisch replaces the description with a "Bestiary Hint", Pokémon regional dexes can reveal a silhouette plus location, and Dredge's encyclopedia tells you where to look and what gear you need. Fully blank slots (number only) are reserved for species the player has never encountered at all. Hidden "secret" species are usually left out of the visible grid and the completion percentage.

### Cited Findings
- **Fisch (Roblox, current wiki):** uncaught fish appear as a **dark silhouette**, and the description is replaced by a **Bestiary Hint**. The wiki does not describe a "???" name label. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Fisch groups entries by location/sub-location (navigated from a left-side list), indexes rarity from Common upward, and separates Permanent and Limited fish by a tab at the top of the menu. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary)
- Fisch: Secret, Apex, Divine Secret and Limited fish **do not count** toward total Bestiary completion. — [Fischipedia: Bestiary](https://fischipedia.org/wiki/Bestiary); Limited/Secret/Apex are "recorded in the Bestiary but left out of the completion percentage" — [Propel RC Fisch Bestiary List (Dec 2026)](https://www.propelrc.com/fisch-bestiary-list/) (search snippet only; page returned 403 to fetch)
- Fisch: Secret fish "don't show up in your bestiary", so they cannot be tracked there. — [Dot Esports: all secret fish in Fisch](https://dotesports.com/roblox/news/all-secret-fish-in-fisch)
- Fisch: limited-event entries you missed "stay locked until the event returns"; caught ones stay viewable. — [Propel RC (snippet)](https://www.propelrc.com/fisch-bestiary-list/); [Gamezebo: Winter's Edge bestiary](https://www.gamezebo.com/walkthroughs/fisch-winters-edge-bestiary/)
- **Pokémon GO:** caught species show full colour art; seen-but-uncaught species appear as **silhouettes**; species never seen show **only their Pokédex number**. — [Niantic help: viewing the Pokédex](https://niantic.helpshift.com/hc/en/6-pokemon-go/faq/124-viewing-the-pokedex); [Pokémon GO Wiki (Fandom)](https://pokemongo.fandom.com/wiki/Pok%C3%A9dex)
- Pokémon GO seen-only entries show the seen/caught/lucky/shadow counters with only "seen" above 0; all other information is blank or unknown. — [Pokémon GO Wiki (Fandom)](https://pokemongo.fandom.com/wiki/Pok%C3%A9dex)
- **Core-series Pokédex:** detailed entries are not recorded until the player obtains the Pokémon (catch, evolve, breed, gift, trade); the list shows seen and caught counts together. In some regional dexes, blank spaces next to seen Pokémon can be selected to reveal a **silhouette and the location**. — [Bulbapedia: Pokédex](https://bulbapedia.bulbagarden.net/wiki/Pok%C3%A9dex)
- **Pokémon Legends: Arceus:** each species has research tasks (10 "check marks" to complete an entry); the entry page **fills out gradually** as research level rises and the full entry is viewable at level 10. A species stays at research level 0 until captured once, even if tasks are done. — [Bulbapedia: Research task](https://bulbapedia.bulbagarden.net/wiki/Research_task_(Legends:_Arceus)); [Game Rant](https://gamerant.com/pokemon-legends-arceus-hardest-research-tasks/); [Digital Trends](https://digitaltrends.com/?p=2984390)
- **WEBFISHING:** fish you haven't caught show **blacked out** in the journal, so you can see what is missing; journal progress is also tracked **by quality tier**, each tier with its own "Journal Full!" achievement, and the highest tiers take longest. — [Bloxodes WEBFISHING fish wiki](https://bloxodes.com/wiki/webfishing/fish)
- **Dredge:** the encyclopedia shows which fish you are missing, **where to find them, and what gear/fishing style** is needed (cited as the tool for the Master Angler achievement). — [TrueAchievements: Master Angler](https://www.trueachievements.com/a385014/master-angler-achievement)
- Dredge's hint text can be deliberately or accidentally misleading: the Ghost Shark's entry lists Devil's Spine, but it is found far to the south. — [Pro Game Guides: Ghost Shark](https://progameguides.com/dredge/how-to-get-a-ghost-shark-in-dredge-location-guide/)
- Dredge's "Recording Rarities" exotic-fish quest asks the player to identify fish **by silhouette** (e.g. Gulper Eel: curved tail, large shape at the front). — [GamesRadar: Recording Rarities](https://gamesradar.com/dredge-recording-rarities-exotic-fish)
- **Animal Crossing:** each fish has a fixed **shadow size** in the water regardless of the caught specimen's size, so shadow size works as a public identification hint. — [Nookipedia: List of fish by shadow size](https://nookipedia.com/wiki/List_of_fish_by_shadow_size); [Animal Crossing Wiki: Shadow](https://animalcrossing.fandom.com/wiki/Shadow)
- Animal Crossing Critterpedia entries for caught creatures show seasonality, active hours, location and whether donated; list vs pictures view toggled with X. — [Nookipedia: Critterpedia](https://nookipedia.com/wiki/Critterpedia)
- **Stardew Valley:** the Collections fish page tracks type and number of fish caught (rod or crab pot); an entry is added on catching, shipping is not required. — [Stardew Valley Wiki: Collections](https://stardewvalleywiki.com/Collections) (search snippet; page returned 403 to fetch)

### Inferences
- Three tiers recur: **unknown** (number/blank), **seen** (silhouette), **caught** (full art + data). Pokémon GO is the clearest model of this.
- Nearly every log keeps **one actionable hint** on a locked entry (location, bait/weather, gear). The mystery is about *what* the creature is, not *how to find it*; hiding the hint too would make the grid a wall, not a goal. For Reel It In, showing the **biome/water** (Freshwater / Saltwater / Thermal) and probably the **rarity frame** on a silhouette is consistent with the genre; Fisch indexes by rarity and location publicly.
- Showing rarity on a locked entry is a design choice with a trade-off: it tells the player how hard the chase is (a Mythic silhouette is aspirational) but reduces surprise. No source found argues for hiding it; Fisch's grid exposes rarity groupings. A reasonable split: show rarity frame on the silhouette, keep the name "???" and the lore/value hidden.
- Secret/limited species are excluded from the completion % in Fisch so the percentage never becomes unattainable; this matches the project's rule that seasonal species are never needed for milestones.
- Animal Crossing's shadow-size idea maps neatly to the silhouette: a silhouette drawn at the species' true proportions gives an honest size/shape hint (the project's creature models are already authored at real proportions).

### Gaps
- Could not confirm how the ACNH Critterpedia draws uncaught slots (blank vs silhouette); Nookipedia page did not say.
- Could not confirm whether vanilla Stardew shows uncaught fish as a dark silhouette or "???" (wiki 403). A third-party mod adds "???" names for uncaught fish per search snippets, which suggests vanilla does not.
- No first-hand info found for Monster Hunter's Hunter's Notes, Cat Goes Fishing, or Fishing Simulator (Roblox) undiscovered-entry display.
- No developer talk (GDC) found explaining *why* a game reveals rarity or habitat on locked entries.

## 2. "Seen but not caught" states and what happens when the fish escapes

### Takeaway
Pokémon is the reference: an encounter alone registers "seen" (silhouette + seen counter), and catching registers "caught" (full entry). In Pokémon GO a fled encounter still leaves the species "seen". Legends: Arceus goes further and lets pre-capture observation progress count, but still holds the entry at level 0 until one capture. Fishing games found here did not document a hooked-but-lost state.

### Cited Findings
- Pokémon GO: seen-but-uncaught species, "including Pokémon seen during encounters as well as at Gyms", appear as silhouettes. — [Niantic help](https://niantic.helpshift.com/hc/en/6-pokemon-go/faq/124-viewing-the-pokedex)
- Pokémon Pinball: a Pokémon counts as "seen" the moment its silhouette appears in Catch 'Em Mode, and "caught" only on a successful capture. — [Bulbapedia: Pokédex (Pinball)](https://bulbapedia.bulbagarden.net/wiki/Pok%C3%A9dex_(Pinball))
- Legends: Arceus: research tasks include observation (e.g. times seen using a move), and progress accrues before capture, but the species stays at research level 0 until caught once. — [Nintendo Play tips](https://play.nintendo.com/news-tips/tips-tricks/pok%C3%A9mon-legends-arceus-gameplay-tips/); [Digital Trends](https://digitaltrends.com/?p=2984390)

### Inferences
- For Reel It In's request (2), "???" on the reel for a never-caught species, a natural extension is: a species becomes **Seen** when it bites, so a lost fish upgrades its Index slot from blank to silhouette (or adds a "Seen" stamp), and the name reveals only on landing. That turns a lost fish into partial progress rather than pure loss, consistent with the project's "losing the fish is the penalty, not the bait" stance.
- Since the bite already reveals rarity (per CLAUDE.md, premium bait is not refunded "because the bite reveals the rarity"), the reel UI can keep the rarity colour/frame while masking the name with "???": players still know how hard the reel is, and the name is the reward for landing it.
- Server-authority note (design, not code): the "seen" flag must be set by the server on a validated bite, like every other Index field.

### Gaps
- No source found on how Fisch, Dredge, Stardew or ACNH treat a fish that escapes (whether anything is logged).
- No data on whether a "seen" tier increases completion rates versus a two-state log.

## 3. Staging the first-catch reveal, and evidence on mystery entries and completion motivation

### Takeaway
Solid evidence exists for the endowed-progress and goal-gradient side (pre-filled progress and visible near-completion raise completion), and for an "incompleteness effect" around unfinished collections. The classic Zeigarnik memory effect is contested. No primary source documenting specific first-catch reveal staging (NEW badge, card flip, sound) was found in this pass.

### Cited Findings
- **Endowed progress (Nunes & Drèze 2006, J. Consumer Research 32(4):504-512):** car-wash field experiment, 300 cards; an 8-stamp empty card vs a 10-stamp card with 2 pre-stamped (same 8 purchases needed). Redemption over nine months: **34% vs 19%**. Effect depends on giving a reason for the endowment and on the "currency" of progress. — [IDEAS/RePEc abstract](https://ideas.repec.org/a/oup/jconrs/v32y2006i4p504-512.html); [paper PDF (USC)](https://msbfile03.usc.edu/digitalmeasures/jnunes/intellcont/Endowed%20Progress%20Effect-1.pdf)
- **Incompleteness effect:** a Journal of the Academy of Marketing Science paper links the tension of an incomplete collection or unfinished jigsaw to a drive to complete; showing people a collection they were inspired to finish increased cross-buying in configurator studies. — [Springer (2021)](https://link.springer.com/article/10.1007/s11747-021-00835-6)
- **Zeigarnik effect:** incomplete tasks are recalled better than completed ones (Zeigarnik, 1920s), commonly cited for progress bars and unfinished lists. — [Laws of UX: Zeigarnik Effect](https://lawsofux.com/zeigarnik-effect/). Replications are mixed; the effect is "far from being the invariable result" and sometimes completed tasks are recalled better. — [Wikiversity review](https://en.wikiversity.org/wiki/Motivation_and_emotion/Book/2015/Zeigarnik_effect); [Simply Psychology](https://www.simplypsychology.org/zeigarnik-effect.html)
- Fisch's completion visuals: each location page shows its own %; a finished location's text turns yellow; the physical Bestiary bookmark is **red below 70%, yellow above 70%, neon yellow at 100%**. — [Fischipedia](https://fischipedia.org/wiki/Bestiary)
- Fisch rewards per completed location (coins, XP, a cosmetic Bobber; e.g. Collapsed Ruins: Brazier Bobber, 50,000 C$, 175,000 XP); 100% "All" gives 50,000 C$, 100,000 XP and the Aurora Bobber; some gear gates on Bestiary progress (Destiny Rod at 350 fish discovered; items at 75% / 100% of specific locations). — [Fischipedia](https://fischipedia.org/wiki/Bestiary)
- Legends: Arceus uses per-species task checklists that fill gradually (10 check marks), so every catch visibly advances a specific entry. — [Bulbapedia: Research task](https://bulbapedia.bulbagarden.net/wiki/Research_task_(Legends:_Arceus))

### Inferences
- Silhouettes do double duty: they make the **size of the remaining set visible** (the incompleteness/goal-gradient lever) and they make each reveal a small payoff (silhouette -> art + name). The grid should therefore show all 30 slots up front (minus any secret species), not only caught ones.
- Per-biome sub-percentages (Fisch-style) create several near goals instead of one far one (goal-gradient); the project already has per-water milestones (DiscoverHalf, ThermalMaster), so a per-biome % on each tab fits.
- For the first-catch moment, a defensible staging (not sourced, genre-typical): reel UI shows "???" -> on land, name types in / silhouette fills with colour, a "NEW!" or "First catch" stamp on the catch card, a distinct sting, and a NEW dot on the Index button until viewed. This should be scaled by rarity like the project's existing rarity-escalated catch reveal.
- Use the endowed-progress result cautiously: pre-filling Index progress needs a stated reason (e.g. the starter fish from the guide counts), per Nunes & Drèze's moderator finding.

### Gaps
- No primary source (GDC talk, postmortem, wiki) found describing the exact first-registration presentation in Pokémon, ACNH ("I caught a ...!" line), Stardew or Fisch. Treat the staging above as untested design.
- No game-specific data on whether silhouettes vs blank slots change completion rates.

## 4. Detail panel for a discovered entry: standard stats

### Takeaway
The common core across logs is: art, name, rarity, where (location/biome), when (season, time of day, weather), how (bait/gear), and personal records (largest caught with date, discovery date, counts). Variant/quality tracking (Fisch's Shiny/Sparkling discovery dates, WEBFISHING quality tiers, Pokémon GO lucky/shadow counters) is the genre's version of a mutation grid.

### Cited Findings
- Fisch caught entry: preferred **weather, bait, time of day, season**; **discovery dates** for normal, Shiny and Sparkling variants; **Largest Caught** weight in kg with the date of the record. — [Fischipedia](https://fischipedia.org/wiki/Bestiary)
- ACNH Critterpedia: **seasonality, active hours, location, donated** marker. — [Nookipedia: Critterpedia](https://nookipedia.com/wiki/Critterpedia)
- Pokémon GO: **seen, caught, lucky, shadow** counters per species. — [Pokémon GO Wiki (Fandom)](https://pokemongo.fandom.com/wiki/Pok%C3%A9dex)
- Stardew: **number caught** per fish. — [Stardew Valley Wiki: Collections](https://stardewvalleywiki.com/Collections) (snippet)
- WEBFISHING: per-**quality tier** completion. — [Bloxodes](https://bloxodes.com/wiki/webfishing/fish)
- Dredge: **location and required gear / fishing style**. — [TrueAchievements](https://www.trueachievements.com/a385014/master-angler-achievement)

### Inferences
- A complete Reel It In detail card can use the fields the game already tracks: biome, rarity, best weight (kg + date), times caught, first-caught date, mutation cells found (the existing 6-cell Mutation Index row plus Colossal mark), and conditions (weather / day-night unlocks already exist in the Mutation Index conditions). Fisch is the closest current Roblox precedent for "largest caught with date".
- For locked entries, keep the condition hint (biome, bait or weather) but blank the personal-record fields ("--"), as Pokémon GO does with counters.

### Gaps
- No sourced UX guidance on ordering or density of these fields on a phone-sized card.

## 5. Icon + label buttons on mobile, icon sizing, and metaphors

### Takeaway
NN/g's position is unambiguous: icons need a **visible text label** (not hover-only), because only a handful of icons are universal (home, print, search magnifier). A test reported by UserTesting found users predicted an icon's action correctly 88% of the time with labels vs 60% without. So for Quests / Place / Lock / Unlock / Show Off, use icon + text, with the icon as a fast visual anchor, not a replacement. Material's system-icon size is 24x24 dp.

### Cited Findings
- NN/g: "a text label must be present alongside an icon"; labels must be visible at all times because hover adds cost and fails on touch; "Obscure icon = wasted feature". Universal icons are rare (home, print, search); even the hamburger and heart/star are inconsistent. — [NN/g: Icon Usability](https://www.nngroup.com/articles/icon-usability/)
- NN/g **5-second rule**: if it takes more than 5 seconds to think of an icon for a concept, the icon is unlikely to communicate it. Test icons for recognisability (ask what users expect) and memorability (recall a couple of weeks later). — [NN/g: Icon Usability](https://www.nngroup.com/articles/icon-usability/)
- NN/g: icons are usually large enough to be easily touched; a mobile hamburger takes ~20-25% of header width vs ~3.5% on desktop, so icons are more noticeable on mobile. — [NN/g: Icon Usability](https://www.nngroup.com/articles/icon-usability/)
- NN/g video "Yes, Icons Need Text Labels". — [NN/g](https://www.nngroup.com/videos/icon-text-labels/)
- UserTesting: with labels, users correctly predicted what tapping an icon would do **88%** of the time; without labels, **60%**. — [UserTesting blog](https://www.usertesting.com/blog/user-friendly-ui-icons/)
- Counterpoint: experienced users may see labels everywhere as clutter (argument for icon-only, not endorsed by NN/g). — [UX Movement](https://uxmovement.com/mobile/why-you-shouldnt-always-label-your-icons/)
- Material: system icons are displayed at **24x24 dp** (may scale to 20 dp for mouse/keyboard desktop). — [Material Design: System icons](https://material.io/design/iconography/system-icons.html). Legacy Material bottom navigation: 56 dp bar, 24 dp icon; avoid wrapped labels. — [Material 1: Bottom navigation](https://m1.material.io/components/bottom-navigation.html)
- M3 navigation-bar guidance (via SAP Fiori's M3 docs): keep destination labels short; avoid wrapping, truncating or shrinking text. — [SAP Fiori for Android: M3 navigation bar](https://www.sap.com/design-system/fiori-design-android/v26-1/components/m3-standard-components/navigation-bar/usage)

### Inferences
- Ratio check: 24 dp icon in a 56 dp bar = ~43% of the control height. For Reel It In's compact rows (48 design px, per CLAUDE.md `Kit.HudRow.CompactHeight`), an icon of ~20-24 design px (~45-50% of row height) left of a one-word label is in line with that ratio. This is derived, not a published rule for game HUDs.
- Metaphors (genre/OS convention, unsourced in this pass): Lock = closed padlock, Unlock = open padlock (pair them, same glyph with shackle open, and always keep the word since the two states are easy to confuse at small size); Place = arrow into a tray / fish-into-pond glyph; Show Off = sparkle/star burst or raised-hands; Quests = scroll or checklist (the exclamation mark is better reserved for "new/attention" badges, since the project gives Coral the single "alert" job). Each fails NN/g's universality test except the padlock, so labels stay.
- Toggle buttons (Lock/Unlock) should show the **current state plus the action** clearly; a label change alone with a near-identical icon is the riskiest pair.

### Gaps
- Apple HIG Buttons page returned no content; the 44x44 pt minimum hit target could not be re-verified from source in this pass (the project already uses it as `Kit.Compact.TouchFloor`).
- Current M3 navigation-bar dimensions not retrieved directly from m3.material.io.
- No sourced study on icon recognisability for padlock, scroll/checklist, or "show off" glyphs specifically, nor on game HUDs (vs apps).
- No Roblox DevForum source on index/bestiary UI was reached.

## 6. Accessibility: silhouettes, colour, and contrast

### Takeaway
WCAG 2.2 SC 1.4.11 requires **3:1** contrast against adjacent colours for graphical objects needed to understand content and for the visual parts that identify UI components and states; stand-alone informative icons and text-as-symbol (like an "X" or "???") fall under it. A dark silhouette on a dark panel can fail this, so the silhouette needs a lighter rim/backing or panel tone, and its locked state must also be conveyed by text ("???") rather than darkness alone.

### Cited Findings
- SC 1.4.11 (AA): visual information to identify UI components and states, and parts of graphics required to understand content, need at least **3:1** against adjacent colours; not rounded (2.999:1 fails). Exempt: inactive components, purely decorative graphics, graphics whose information is also given in text. — [W3C: Understanding Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- Informative icons need 3:1 (technique G207); text characters used as symbols (e.g. "X" close) count as non-text. — [W3C: Understanding Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)

### Inferences
- A silhouette's *shape* is the informative part (it is the hint), so its edge should hit 3:1 against the slot background: e.g. a near-black silhouette on a mid-tone slot, or a light 1-2 px rim. Pure black on the game's dark navy panel likely fails; measure with the actual `UI/Tokens` colours.
- Locked state should be redundant: silhouette + "???" name + (optionally) a small lock/question glyph, so it is not carried by darkness or desaturation alone. This matches the project's existing rule that colour never carries rarity alone (rarity name and pips also shown).
- If rarity is shown on locked entries, keep the rarity **name** or pip count with the frame colour, as on discovered entries.

### Gaps
- WCAG 1.4.1 (Use of Color) and 2.5.8 (Target Size, 24x24 CSS px minimum) pages were not fetched in this pass; cite them from W3C directly if needed.
- No game-accessibility-guideline source on silhouette rendering specifically.
