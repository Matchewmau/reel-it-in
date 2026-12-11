# HUD layout and quest presentation in popular Roblox games (simulators, tycoons, fishing, collecting)

Research date: 2026-12-12. Method: web search plus direct fetches of the Roblox Creator Hub pages (onboarding, onboarding techniques, UI/UX design) and one community UI guide. Game-specific HUD details come mostly from third-party guide sites (allthings.how, Destructoid, Beebom, Sportskeeda, Ginx, Try Hard Guides) as surfaced in search results; the Fandom wikis for Pet Simulator 99 refused automated fetching (HTTP 402), and no official HUD spec exists for any of these games. Treat per-game layout claims as "as described by guides in 2024-2026" and check them in game before copying a specific placement.

## Q1. Where do HUD elements sit in top Roblox games, how much is visible at rest, and what is behind buttons?

### Takeaway
The successful collecting/tycoon games keep the resting HUD small: currency in one corner, a short column or row of 3-4 big square menu buttons (shop, rebirth/progression, index/collection, codes, or teleports), and everything else (index, quests, rebirth details, settings) behind those buttons as pop-up panels. A persistent quest card appears on screen only while a quest is actually active (Blox Fruits, Pet Simulator 99, Fisch's Angler quest), and disappears when it is done.

### Cited Findings
Per-game layout (as described in guides):

| Game | Resting HUD (as described) | Behind buttons / panels | Quest display |
| :--- | :--- | :--- | :--- |
| Steal a Brainrot (tycoon/collect) | Four square buttons down the left edge in order Shop, Rebirth, Index, Codes; cash counter bottom-left | Index panel ("Index / All Brainrots", search field, counter, mutation tabs); Rebirth panel showing only the *next* requirement | No quest screen found in any guide |
| Grow a Garden (farming tycoon) | Three teleport buttons across the top ("SEEDS", "GARDEN", "SELL"); cash readout in a corner (one guide: bottom-left); a yellow "Pass" button on the left | Daily quests live inside the Garden Guide (opened from inventory/hotbar), not on the HUD | Daily quests behind a menu; earlier they were checked at the Gear Shop until removed in the Beanstalk event |
| Pet Simulator 99 (collecting sim) | Rank quests listed on the right side of the screen | Rank reward path; each objective has a Rewards button for details | Persistent right-side quest list (rank quests: complete quests -> stars -> rank rewards) |
| Blox Fruits (RPG/grind) | Compass on HUD normally; when a quest is accepted, a quest card on the left replaces it | Quests taken from NPCs via dialogue ("Please select a quest": Quest / Nevermind) | Card on the left: quest name, "Bandits 0/5", progress bar, rewards; disappears on completion and the compass returns |
| Fisch (fishing) | Menu button at the top for settings; hotkeys Rod 1, Equipment 2, Bestiary 3, Inventory backtick | Bestiary is a per-location in-game logbook (rarity, bait, weather, season, time) | Current quest shown on the right / top-right (which fish the Angler wants); quests are taken from NPCs; Angler quests repeat with a cooldown |
| Adopt Me! (pet collecting) | Task Board button on the left side of the screen | Task Board: 3 daily tasks (reset every 24 h), refresh button per task, bonus tasks after all 3, themed per event | Behind a button (pop-up board), not a persistent tracker |
| Bee Swarm Simulator (collecting sim) | Quest objectives listed on the left with a progress bar per line; completed lines turn green | Quest Menu to see what is next | Quests from in-world Bear NPCs (9 quest bears per a 2026 guide) |
| Anime Vanguards (tower defense) | (not found) | Quests menu exists (screenshot caption only); Wartorn Warfront missions menu where you claim all five rewards at once, reset daily | Behind a menu; claimed in a panel |

- Steal a Brainrot: four square buttons down the left edge (Shop, Rebirth, Index, Codes); cash counter bottom-left; Index panel with search and mutation tabs; Rebirth panel shows only the next requirement — [allthings.how Steal a Brainrot index guide](https://allthings.how/steal-a-brainrot-index-guide-what-each-mutation-tab-rewards-at-75-and-50/); [allthings.how rebirth guide](https://allthings.how/steal-a-brainrot-rebirth-guide-first-rebirth-requirements-and-rewards/); [allthings.how money loop](https://allthings.how/how-the-money-loop-works-in-steal-a-brainrot-belt-base-and-tool-shop/)
- Grow a Garden: the top bar holds three teleport buttons (SEEDS, GARDEN, SELL); cash shown with the ¢ sign in a corner; a yellow "Pass" button on the left — [allthings.how beginner guide](https://allthings.how/how-to-play-grow-a-garden-beginners/); [Gamezebo beginner guide](https://www.gamezebo.com/walkthroughs/grow-a-garden-beginners-guide/); [gamertweak](https://gamertweak.com/how-to-play-grow-a-garden/). Grow a Garden 2 keeps free Sell / Garden / Seed Shop buttons at the very top — [nerdschalk](https://nerdschalk.com/how-to-teleport-in-grow-a-garden-2/)
- Grow a Garden daily quests are opened through the Garden Guide (inventory/hotbar), refresh every 24 h; sources disagree on 3 vs up to 6 per day — [rblxguide daily quests](https://rblxguide.com/games/grow-a-garden/gears/daily-quests); [roonby daily quest guide](https://roonby.com/2025/09/06/daily-quest-grow-a-garden-guide-all-things-you-need-to-know/); [Gamezebo quests](https://www.gamezebo.com/walkthroughs/grow-a-garden-quests/)
- Pet Simulator 99: quests show on the right side of the screen, with a Rewards button under each objective; rank rewards unlock as stars are collected from quests; max rank 35 as of Update 59 (older guides say 30 or 32) — [Ginx max rank](https://www.ginx.tv/en/pet-sim-99-max-rank); [Try Hard Guides rank guide](https://tryhardguides.com/pet-simulator-99-rank-guide/); [PS99 Ranks wiki](https://pet-simulator.fandom.com/wiki/Ranks_(Pet_Simulator_99)) (wiki not fetchable; figure from search excerpt)
- Blox Fruits: accepted quest appears as a card on the left of the HUD with "Defeat 5 Bandits", "Bandits 0/5", a progress bar and the reward ($350, 300 EXP); the card disappears on completion and the compass comes back; quest givers marked with a yellow marker — [allthings.how Blox Fruits beginner guide](https://allthings.how/blox-fruits-beginner-guide-from-pick-a-side-to-the-sword-dealer/); [techwiser NPC locations](https://techwiser.com/blox-fruits-npc-locations-guide/) (sources disagree "!" vs "?" marker)
- Fisch: current quests on the right-hand side; the top-right shows which fish the Angler quest needs; Angler quests repeat with a cooldown — [droidgamers Fisch quests](https://www.droidgamers.com/guides/fisch-quests-guide/); [Sportskeeda Angler quest guide](https://www.sportskeeda.com/roblox-news/roblox-fisch-angler-quest-guide). Hotkeys and a top Menu button — [Destructoid beginner guide](https://www.destructoid.com/fisch-roblox-beginners-guide/). Bestiary as per-location logbook — [Beebom Fisch wiki](https://beebom.com/fisch-wiki/)
- Adopt Me!: Task Board button on the left; 3 daily tasks, reset every 24 h, per-task refresh button, bonus tasks after all 3, themed per event — [progameguides Task Board](https://progameguides.com/roblox/everything-we-know-about-the-task-board-update-in-roblox-adopt-me/); [Uplift Games help: what is the task board](https://upliftgames.helpshift.com/hc/en/3-adopt-me/faq/83-what-is-the-task-board-for); [bloxodes Task Board](https://bloxodes.com/wiki/adopt-me/task-board-tasks)
- Bee Swarm Simulator: quest screen lists each objective with a progress bar on the left, completed lines turn green (single third-party guide, Spirit Bear); a Quest Menu shows what is next — [positioniseverything Spirit Bear guide](https://www.positioniseverything.net/spirit-bear-quest-guide-how-to-complete-them-all-rewards/); [BSS wiki Brown Bear](https://bee-swarm-simulator.fandom.com/wiki/Brown_Bear); bear count — [ofzenandcomputing](https://www.ofzenandcomputing.com/all-bears-in-bee-swarm-simulator)
- Anime Vanguards: a Quests menu exists; Wartorn Warfront missions are claimed in a menu after talking to an NPC, reset daily — [itemlevel beginners guide](https://itemlevel.net/anime-vanguards-complete-beginners-guide-tips-tricks/); [allthings.how Wartorn Warfront](https://allthings.how/anime-vanguards-how-to-get-gems-fast-with-wartorn-warfront/)

### Inferences
- Resting element count in the top collecting games is low: Steal a Brainrot shows about 5 things (4 buttons + cash) plus Roblox's own top bar; Grow a Garden shows about 4-5 (3 teleports + cash + pass). Neither shows a quest list at rest.
- The "big three or four square buttons on one edge" pattern (Steal a Brainrot left column, Grow a Garden top row) is the de facto simulator/tycoon convention; quests, index, rebirth details live in pop-ups from those buttons.
- Persistent quest UI appears in games where the quest *is* the moment-to-moment activity (Blox Fruits kill quests, PS99 rank quests, Bee Swarm bear quests, Fisch Angler fish). Even then Blox Fruits shows one active quest card and removes it when done. None of the sources describe a multi-quest sidebar shown at all times alongside dailies.

### Gaps
- No source described the full resting HUD of Fisch, Dress to Impress, 99 Nights in the Forest, Fishing Simulator, Build a Boat, Restaurant Tycoon 2 or Lumber Tycoon 2; searches for 99 Nights in the Forest's objective UI returned nothing relevant ([Destructoid walkthrough](https://www.destructoid.com/99-nights-in-the-forest-walkthrough/) covers strategy only).
- Exact screen positions are from single guides and may have changed with updates (Grow a Garden and Steal a Brainrot update weekly).
- The Fandom wikis (PS99, Bee Swarm, Fisch) were not fetchable; Fisch's official wiki (fischipedia.org, per [Roblox Wiki](https://roblox.fandom.com/wiki/Fisching/Fisch)) did not appear in results.

## Q2. How do these games show quests and the first-time tutorial step?

### Takeaway
Four delivery styles coexist: (1) NPC quest givers in the world with a marker above them (Blox Fruits, Bee Swarm, Fisch Angler), (2) a single active-quest card/line on the HUD with an X/N counter and progress bar while a quest runs, (3) a button that opens a quest/task board pop-up for dailies (Adopt Me Task Board, Grow a Garden's Garden Guide, Anime Vanguards Quests menu), and (4) in-world guidance (arrows, trails, highlights) for the tutorial. Roblox's own guidance favours temporary visual cues that stay only until the tutorial step is done.

### Cited Findings
- NPC quest giver with marker plus dialogue ("Please select a quest" with Quest/Nevermind), then a HUD card — [allthings.how Blox Fruits beginner guide](https://allthings.how/blox-fruits-beginner-guide-from-pick-a-side-to-the-sword-dealer/)
- Quest NPCs colour-coded (yellow marker) distinct from shop NPCs — [techwiser Blox Fruits NPCs](https://techwiser.com/blox-fruits-npc-locations-guide/)
- Bee Swarm quests come from in-world Quest Bears; shop bears cannot give quests — [BSS wiki Bears category](https://bee-swarm-simulator.fandom.com/wiki/Category:Bears)
- Daily-quest boards behind a button: Adopt Me Task Board (3 tasks/day, completing all 3 gives an egg) — [progameguides](https://progameguides.com/roblox/everything-we-know-about-the-task-board-update-in-roblox-adopt-me/); Grow a Garden daily quests in the Garden Guide — [rblxguide](https://rblxguide.com/games/grow-a-garden/gears/daily-quests)
- Roblox Creator Hub: visual hints "can stay on screen until a tutorial step is complete" so players are not distracted and can return to the task; such visuals are usually temporary — [Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- Same page: directional arrows to buttons/items (Creatures of Sonaria, Winds of Fortune); glowing trails toward destinations that still allow free exploration (Hello Kitty Cafe); spotlight-and-dim highlighting with outline and arrow is called more effective than text (Hello Kitty Cafe); real-time quest counter updates as feedback (Winds of Fortune); in-world sign in line of sight beats pop-up text (Color or Die) — [Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- Contextual (just-in-time) tutorials triggered by play, e.g. Squishmallows shows a combine tutorial when the player holds two identical items — [Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- Timed hints: show only to players who are stuck, once per task; hypothetical example of highlighting a button at 11 s because most players press it within 10 s — [Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- Roblox suggests A/B testing tutorial steps, e.g. "a shorter dialogue sequence versus a guided arrow", using Experiments — [Onboarding (FTUE)](https://create.roblox.com/docs/production/game-design/onboarding)

### Inferences
- For Reel It In, the closest analogues are Blox Fruits (one active card that vanishes on completion) for the guide step, and Adopt Me / Grow a Garden (a board behind a button) for dailies. That is exactly the owner's requested split.
- The existing Deckhand Wren + waypoint beam already matches Roblox's recommended "temporary in-world visual until step complete" pattern; the pinned HUD card is the UI half of it.

### Gaps
- No source described how Fisch, Grow a Garden or PS99 run their very first tutorial step on screen (arrow vs pinned card vs NPC dialogue); YouTube first-join videos would answer this but were not reviewed.
- No source confirmed whether any of these games auto-open the quest panel on first join.

## Q3. Patterns for "pin one objective, hide the rest" and notification badges

### Takeaway
The general game-UX pattern is a split: a HUD tracker that shows only the pinned/current objective, a full quest book behind a button, and a notification marker for new or claimable items that clears once seen. Critics warn that running a tracker and a log with different options confuses players, so the pinned item should be a strict subset of the panel.

### Cited Findings
- Blox Fruits shows only the one accepted quest as a card and removes it on completion — [allthings.how](https://allthings.how/blox-fruits-beginner-guide-from-pick-a-side-to-the-sword-dealer/)
- Steal a Brainrot's Rebirth panel shows only the next requirement, not the whole ladder — [allthings.how rebirth guide](https://allthings.how/steal-a-brainrot-rebirth-guide-first-rebirth-requirements-and-rewards/)
- A quest system design where the HUD shows only pinned quests and a full Quest Book shows all; a corner notification flags new unopened quests and disappears once seen — [Ink Quest docs, player interface](https://k4k-is-me.github.io/ink-quest-docs/player-view/player-interface/)
- A quest log gives players a reference when they forget what to do; a "New Quest" pop-up makes a new task unambiguous — [Greg Lobanov, Game musings: quest logs](https://greglobanov.substack.com/p/game-musings-quest-logs)
- WoW's Objectives tracker and Quest Log overlap but offer different options, forcing players to remember which does what — [BlizzardWatch](https://blizzardwatch.com/2017/06/16/small-annoyances-wow)
- Xbox Accessibility Guidelines: players can postpone or suppress side-quest prompts unrelated to the current objective — [Xbox XAG 109](https://devdocs.xbox.com/gaming/accessibility/xbox-accessibility-guidelines/109)
- Uncleared quest entries accumulating in a log clutter the UI (Skyrim) — [Nexus Mods article](https://www.nexusmods.com/skyrimspecialedition/articles/5169)
- PS99 puts a Rewards button under each objective rather than printing rewards inline — [Ginx](https://www.ginx.tv/en/pet-sim-99-max-rank)

### Inferences
- Recommended shape for Reel It In: one compact pinned card (current guide step: text, X/N, one-tap action) under or near the currency; a Quests button with a count badge when a daily is claimable or completed; the pop-up panel holds the guide chain, dailies and progress. After the guide finishes, the pinned slot can show nothing or the single NEXT GOAL line, which matches Blox Fruits' "card disappears, normal HUD returns".
- The badge should clear on open (Ink Quest pattern) and dailies in this game auto-grant rewards, so a "!" for "reward granted / new dailies rolled" is the honest equivalent of the "claimable" dot.

### Gaps
- No Roblox-specific source documents notification-dot conventions on quest buttons (e.g. red count badges in PS99 or Grow a Garden); this is a common mobile-game convention but I found no citable Roblox example.
- No source documents a collapsible tracker in a Roblox game.

## Q4. Mobile considerations: thumb zones and button counts

### Takeaway
Guidance converges on: status (currency) in the top corners, actions at bottom centre, large touch targets (44 px minimum), safe-area insets, few persistent elements (a rule of thumb of five), one menu open at a time. Roblox's own docs ask for a minimalist mobile UI and contextual buttons but give no pixel numbers.

### Cited Findings
- "Show only the information players need at any given moment"; more than five persistent UI elements is a signal to remove or hide some; quest trackers listed among clutter sources; secondary systems including quests belong in menus the player opens on purpose; one menu open at a time; tabs when a menu has more than five sections (creation.dev, 2026-02-16) — [creation.dev Roblox UI best practices](https://www.creation.dev/blog/roblox-ui-design-best-practices)
- Same source: minimum touch target 44x44 px (~0.06 scale at 1080p); action buttons bottom centre, larger than status elements; health/currency in top corners; use ScreenInsets for notches and rounded corners — [creation.dev](https://www.creation.dev/blog/roblox-ui-design-best-practices)
- Roblox: small screens get overwhelmed with buttons, screens and text, so mobile needs a clean, minimalist design (Spellbound RPG cited); show contextually relevant controls only (Super Striker League swaps buttons on possession; Spellbound RPG shows item buttons only after Items is tapped) — [Roblox UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Roblox lists quest objectives among essential HUD information and suggests a progress bar that fills as objectives complete — [Roblox UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Roblox wireframing tutorial: block out layouts and check them against core UI (top bar) and touch controls — [Wireframe your layouts](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/wireframe-your-layouts)
- DevForum guide recommends designing mobile first when supporting phones — [Designing UI - Tips and Best Practices](https://devforum.roblox.com/t/3074034)

### Inferences
- The top games' 3-4 large square buttons on one edge satisfy both the 5-element budget and the 44 px target on phones; a persistent multi-quest sidebar on a phone consumes a full screen edge that those games keep for navigation buttons.
- "Quest objectives are essential HUD info" (Roblox) and "quest trackers are clutter" (creation.dev) reconcile as: the *current* objective is essential, the rest of the list is not.

### Gaps
- No source gave actual measured button counts on phones for specific games (Fisch, Grow a Garden mobile layouts), nor whether they switch to a compact layout on touch devices.
- The creation.dev numbers (five elements, 44 px) are one community author's rules of thumb, not Roblox data; 44 px matches Apple's HIG minimum but I did not fetch Apple's page.

## Q5. Developer guidance and evidence on moving quests off-screen / retention

### Takeaway
Roblox's official docs support showing the current goal prominently and keeping tutorial visuals temporary, and recommend A/B testing tutorial steps against D1 retention, but they publish no measured results. I found no postmortem or DevForum thread from a top game explaining a move of quests behind a button, and no retention numbers for tracker vs pop-up.

### Cited Findings
- FTUE success is judged by Day 1 retention measured through a Player Funnel of FTUE steps; A/B test individual steps (e.g. shorter dialogue vs guided arrow) — [Roblox Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Long-term goals (skill trees, season passes, quests, collections) should be shown "in highly visible places, either in the game-world or the UI" as a regular reminder — [Roblox Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Onboarding goals: teach the essentials, get to the fun quickly, leave players wanting more; end the FTUE with a "moment of joy" — [Roblox Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Onboarding techniques page cites no measured results; its timings are hypothetical; tuning via Configs and Experiments (e.g. 5 s vs 10 s hint delay) — [Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- DevForum announcement pointing developers to the FTUE/onboarding article — [Learn More About First-Time User Experience & Onboarding](https://devforum.roblox.com/t/learn-more-about-first-time-user-experience-onboarding/2621940)
- Grow a Garden moved quest checking out of the Gear Shop during the Beanstalk event (into the Garden Guide), i.e. quests are a menu destination, not a HUD fixture — [rblxguide (pt) daily quests](https://rblxguide.com/pt/games/grow-a-garden/crops/daily-quests) (single Portuguese-language guide)

### Inferences
- "Highly visible" does not require a full list: a visible Quests button with a badge plus one pinned objective satisfies Roblox's reminder guidance while respecting the minimalist mobile guidance.
- Reel It In already has ConfigService/Experiments wiring; the tracker-vs-button choice (e.g. pinned card + button vs full sidebar) is a natural candidate for the A/B test Roblox recommends, measuring guide completion and D1.

### Gaps
- No developer talk, DevForum postmortem or GDC talk found that documents a Roblox game moving quests behind a button and the retention effect.
- No public retention or click-through numbers for quest trackers vs quest pop-ups on Roblox.
- Game UI Database (gameuidatabase.com) was not searched successfully for these titles.
