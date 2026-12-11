# HUD and UI/UX visual design of top Roblox games (inspiration for the Reel It In HUD redesign)

Research date: 2026-12-11. Coverage caveat: web search surfaced very little first-party or screenshot-level documentation of specific games' HUDs (no source described, for example, Pet Simulator 99's egg animation or 99 Nights in the Forest's hotbar). Most citable material is platform data, Roblox's own UI guidance, fan-wiki mechanics pages (Fisch) and content-marketing style guides. Where I add descriptions from prior knowledge of these games they are in "Inferences" and labelled as unverified and probably dated (2024-2025 builds). The newest dated data found is Q4 2025 / February 2026; nothing from mid-to-late 2026 surfaced.

## 1. Which games are at the top in 2025-2026, and what do their HUDs look like?

### Takeaway
The 2025-2026 chart is led by short-loop collection/tycoon games (Grow a Garden, Steal a Brainrot) plus evergreen Brookhaven, Blox Fruits and the fishing game Fish It!. Concurrency records were set by exactly the genre Reel It In is in, but no source found documents those games' HUDs in detail; the visual descriptions have to come from playing them or from video.

### Cited Findings
- Steal a Brainrot set the single-experience concurrency record at 25,868,678 concurrent players on 11 Oct 2025 (Guinness-verified); Grow a Garden held the title before it at ~21.6M concurrent in July 2025 — [Guinness World Records](https://www.guinnessworldrecords.com/world-records/503322-most-concurrent-players-for-a-videogame-made-in-roblox); [PocketGamer.biz](https://www.pocketgamer.biz/robloxs-peak-concurrent-user-count-hits-record-474m-as-steal-a-brainrot-and-grow-a-garden-compete)
- Platform-wide record ~47.3-47.4M concurrent users (Aug 2025), driven by Grow a Garden and Steal a Brainrot competing — [PocketGamer.biz](https://www.pocketgamer.biz/robloxs-peak-concurrent-user-count-hits-record-474m-as-steal-a-brainrot-and-grow-a-garden-compete); [Express Tribune, Feb 2026](https://tribune.com.pk/story/2563322/roblox-breaks-concurrent-user-record-after-grow-a-garden-and-steal-a-brainrot-player-surge)
- February 2026 snapshot: Brookhaven RP leads "Top Playing Now" with ~462k concurrent; Fish It! and Steal a Brainrot are among the top active games — [Express Tribune](https://tribune.com.pk/story/2563322/roblox-breaks-concurrent-user-record-after-grow-a-garden-and-steal-a-brainrot-player-surge)
- All-time visits (Jan 2026): Brookhaven RP ~78.19B, Blox Fruits ~58.49B — [Statista](https://www.statista.com/statistics/1220905/roblox-most-visited-games)
- Grow a Garden launched March 2025 and reached top-six within three months — [RoWatcher](https://rowatcher.com/news/mobile-vs-desktop-on-roblox-who-s-playing-what-in-2026)
- Grow a Garden's core loop is buying seeds and harvesting crops for money; a design analysis credits its rise to a very simple onboarding, being able to see other players' gardens (so mechanics are learned by watching), and fast early progression — [Medium, "The Design Tactics of Grow A Garden"](https://medium.com/@rtxhyperion/the-design-tactics-of-grow-a-garden-rob-c48e9e2dc7fd) (search snippet only; page returned 403 on fetch); [Wikipedia](https://en.wikipedia.org/wiki/Grow_a_Garden)
- Third-party "Grow a Garden-style" UI kits sold to developers enumerate the genre's standard screens: Seed Shop, Confirmation, Codes, Limited Shop, Pet/Cosmetic Shop, HUD, Inventory, Hotbar, Notification, Quests, Settings — i.e. the look has become a copied template — [BuiltByBit "Grow a UI Pack"](https://builtbybit.com/resources/grow-a-ui-pack.79298/); [Payhip "Grow a Garden UI"](https://payhip.com/b/BCgDE); a DevForum help thread asks how to replicate its dialog UI — [DevForum](https://devforum.roblox.com/t/grow-a-garden-dialog-ui/3736124)
- Pet Simulator 99 inventory: hovering a pet shows what it can drop; the inventory shows current storage amount; enchant/pet inventories are paged (a few hundred items per page depending on device; page control at the bottom of the scroll); rarity is signalled by colour (a patch fixed vending machines showing wrong rarity colours); eggs can roll Golden / Rainbow / Shiny variants — [BIG Games update 61](https://www.biggames.io/post/pet-simulator-99-update-61); [Pro Game Guides patch summary](https://progameguides.com/?p=742298); [BIG Games update 60](https://biggames.io/post/pet-simulator-99-update-60)
- PS99 egg presentation surfaces odds-boost numbers in the world/UI (e.g. Huge Party egg numbers indicate up to 12x greater Huge odds) — [The Nerd Stash](https://thenerdstash.com/how-to-get-huge-pets-in-pet-simulator-99)

### Inferences
- Unverified, from prior knowledge of 2024-2025 builds (verify by playing): the dominant top-game HUD template is (a) currency counters top-left or top-centre as pill-shaped plates with an icon overlapping the left end and a "+" buy button on the right end; (b) a vertical rail of 4-8 square/rounded-square icon buttons on the left edge (Shop, Inventory/Pets, Quests, Codes, Settings), each with a short label under or on the icon and a red circular notification dot/count in a corner; (c) a bottom-centre hotbar of slots for held items/tools; (d) toasts/announcements centre-top that slide in and fade. Grow a Garden and Steal a Brainrot are notably sparse: few always-on elements, with shops opened by walking to an in-world stand rather than via a HUD button, and world-space billboards (stock/restock timers, per-item price/income labels above plants/brainrots) carrying much of the information.
- Unverified: Steal a Brainrot's and Grow a Garden's most important "UI" is diegetic: income-per-second and rarity labels floating above each owned unit in the base, visible to every player. This is directly transferable to Reel It In ponds (per-creature income/rarity billboards visible to visitors) and supports the "flex" pillar.
- The UI-kit market for "Grow a Garden-style" screens shows that the screen inventory is standardised; an original design should differentiate on shape language, palette and motion, not on screen structure.

### Gaps
- No source describing per-game HUD specifics (button outline widths, fonts, exact colours) for Grow a Garden, Steal a Brainrot, 99 Nights in the Forest, Adopt Me!, Blox Fruits, Bee Swarm Simulator, Dress to Impress or MM2 was found. Recommended follow-up: screenshot study from each game's Fandom wiki galleries or recent gameplay videos.
- No late-2026 chart snapshot found (latest is Feb 2026).

## 2. Fishing games: reel minigame, catch reveal, rarity, bestiary, backpack, sell screen

### Takeaway
Fisch's fishing is a three-phase flow (graded cast meter -> optional "shake" button-chase -> horizontal reel bar with a white catch zone and a separate progress bar), and it encodes rarity mostly through the bite indicator colour and sound rather than a big reveal screen. Bestiaries are per-location logbooks with condition hints and a "New Catch!" toast. Fish It! leans on extreme-rarity tiers (Secret 1-in-millions, Forgotten) as its spectacle.

### Cited Findings
- Fisch cast: hold to charge a slider; release position sets distance; the meter grades the cast with escalating callouts "Meh..", "Fine.", "Good!", "Great!", "Amazing!", "PERFECT!!", green marks a perfect cast (the grade appears to have no gameplay effect — pure juice) — [Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)
- Fisch shake phase: an on-screen "Shake" button that jumps to a new position after each press; each shake removes 0.5-1.5 s of waiting; a bite is shown by an exclamation mark above the character's head; a rod passive doubles the button size — [Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)
- Fisch reel: horizontal bar; a white slider is the zone the fish must stay in; hold to move it right, release to drift left; a separate progress bar fills/drains at 12%/s; starts locked for 1.2 s or until 20% progress; a text notice below shows active progress-speed modifiers; the rod "Control" stat widens the white bar (30% of width at zero Control); a "perfect catch" (no progress lost) gives bonus currency and +50% XP; stats track "Total Fish caught" and "Reels snapped" — [Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)
- Fisch's first reel shows a five-page tutorial overlaid on the reel bar; the reel bar can appear in the middle or near the left/bottom-left — [AllThings.how](https://allthings.how/fisch-roblox-how-to-fish-with-cast-shake-and-reel/); the progress bar is at the bottom ("when the progress bar on the bottom is full, you'll reel in your catch") — [Fisch Roblox page](https://www.roblox.com/games/16732694052/Fisch)
- Fisch rarity signalling at the bite: the exclamation mark's colour and the hook sound change with rarity (common tiers red, Legendary yellow, Mythical pink, Exotic pastel rainbow, Secret black-to-white, Limited blue, Relic greenish cyan, Gemstone purple, Divine Secret light purple); some boss/special fish have unique indicator and control-bar colours. The game lists ~24 rarities (Trash, Common, Uncommon, Unusual, Rare, Legendary, Mythical, Exotic, Secret, Limited, ... ) — [Fischipedia: Rarity](https://fischipedia.org/wiki/Rarity)
- Fisch Bestiary: per-location logbook; entries show rarity, preferred bait, weather, season and time of day; a "Bestiary: New Catch!" message appears the moment a new species is reeled in and the slot fills in — [AllThings.how bestiary guide](https://allthings.how/fisch-gloomy-crevice-bestiary-how-to-catch-all-21-fish/); [Beebom Fisch wiki](https://beebom.com/fisch-wiki/amp/)
- Fish It! uses ultra-rare tiers as headline content: "Secret" (~1 in 4M) and a newer "Forgotten" tier (~1 in 25M); odds quoted vary by site — [GosuGamers](https://www.gosugamers.net/entertainment/news/78347-roblox-fish-it-launches-retro-island-update-with-new-forgotten-and-secret-species); [Gamezebo](https://www.gamezebo.com/walkthroughs/fish-it-secret-fish/)

### Inferences
- Rarity should be legible at the bite, not only at the reveal: Fisch shows it via the "!" colour + sound before the reel. Reel It In already sends rarity at the bite (the Bite payload); the HUD could tint the bite "!" and the reel bar frame by rarity, which is cheap and high-signal.
- Graded callouts with escalating punctuation ("Good!" -> "PERFECT!!") are pure feel and map onto Reel It In's Perfect / combo system; show them as large, stroked, bouncing text near the bar.
- A modifier notice line under the reel bar (Fisch) is a clean way to show weather/bait/assist effects without cluttering the HUD.
- Unverified, prior knowledge: Fisch's catch result is a compact popup/toast (fish name, rarity in rarity colour, weight, mutation tag) rather than a full-screen reveal, and server-wide chat/announcement lines fire for very rare catches. Fish It! (2025) uses a large centre-screen catch card with the fish image, name, weight and a rarity banner, plus server announcements for Secret catches. Worth verifying from video before relying on it.
- For a 6-player social game, the "rarity at a glance in the world" (overhead "!" colour, catch announcements) does social work that a private reveal screen does not.

### Gaps
- No source describing Fisch / Fish It! / Fishing Simulator / Go Fishing sell screens, backpack layouts or catch-reveal screens was found (Fischipedia's pages are long; the parts read did not cover them).
- No 2026 fishing hits beyond Fish It! were identified.

## 3. Pet/creature collection: inventory grids, item cards, rarity frames, "new" badges, equip states, egg/gacha openings

### Takeaway
Little first-party documentation exists; what is citable shows rarity encoded by colour, variant tiers (Golden/Rainbow/Shiny) as a second axis on top of rarity, paged/large inventories with storage counters, and hover/tap detail cards. Odds and boosts are surfaced explicitly.

### Cited Findings
- PS99: hover-detail on inventory items, visible storage count, paged inventories sized by device, rarity colours, variant tiers (Golden/Rainbow/Shiny) — [BIG Games update 61](https://www.biggames.io/post/pet-simulator-99-update-61); [Pro Game Guides](https://progameguides.com/?p=742298); [BIG Games update 60](https://biggames.io/post/pet-simulator-99-update-60)
- PS99 eggs differ in obtainable type/rarity/size; event eggs show odds multipliers — [GameWith](https://gamewith.net/roblox/57440); [The Nerd Stash](https://thenerdstash.com/how-to-get-huge-pets-in-pet-simulator-99)
- Roblox's own guidance: overlay a lock icon on locked content; grey out unusable buttons; show unaffordable prices in red; use a gold stripe (Jailbreak example) to separate premium from free rewards — [Roblox Creator Hub: UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- "Glossy candy" style (highlights, gradients, soft shadows, bouncy shapes) is described as the fit for pet and clicker games — [GenGUI blog](https://getgengui.com/blog/roblox-ui-design-ideas) (marketing content)

### Inferences
- Unverified, prior knowledge (2024-2025 builds): the common grid card is a rounded square with a rarity-coloured border or gradient background, the 3D/2D pet render centred, a small corner tag (variant star, "x3" stack count, level/★), an "Equipped" check or green outline, a red "NEW" or dot badge until viewed, and a lock/heart icon for protected items. Egg openings: camera-facing egg shakes with increasing intensity (2-3 wobbles), flash/burst to white, pet pops out with a rarity banner and radial rays/sparkles; rare results add screen shake, longer hold and a server-wide announcement; multi-hatch shows several eggs side by side. Adopt Me! uses a softer pastel, rounded, low-outline style; PS99 uses saturated gradients and heavy outlines.
- For Reel It In: two independent visual axes already exist (rarity + mutation, plus Colossal); give each its own channel (rarity = frame colour, mutation = tint/particle tag, Colossal = size badge) so they never fight for the same visual slot.
- Escalating reveal length by rarity (already in the GDD deviations) matches the genre convention: commons fast and skippable, rare tiers get ceremony.

### Gaps
- No source on Adopt Me!, Grow a Garden pets or Steal a Brainrot inventory UI; no measured data on badge/reveal design effects.

## 4. The "simulator UI" style vs newer cleaner trends: why it works for 9-15, and is the trend toward or away from clutter?

### Takeaway
Bold-cartoon/glossy (thick dark outlines, chunky rounded plates, saturated fills, gradients, soft shadows, bouncy motion) remains the dominant and still-commissioned look for simulators/pet games, explained as the fastest read for younger players; minimal/flat styles are pitched for competitive or text-heavy games. Evidence that top games are moving toward less always-on UI is indirect (Roblox guidance + Grow a Garden's success), not measured.

### Cited Findings
- Style taxonomy: "Bold cartoon" = thick dark outlines, chunky rounded plates, saturated fills (simulators, obbies); "Glossy candy" = highlights, gradients, soft shadows, bouncy shapes (pet and clicker games); "Clean minimal" = flat panels, generous spacing, one accent colour (competitive/utility); "Pastel cozy" = soft pastels, rounded type, gentle shadows (roleplay/life sims). Claims bold cartoon and glossy dominate the largest genres, and that consistency of shapes, palette and fonts is the strongest quality signal — [GenGUI](https://getgengui.com/blog/roblox-ui-design-ideas) (content marketing, unsourced)
- Chunky cartoon is "the fastest read for younger players"; clean minimal and premium dark suit older, text-heavier games; minimal is the hardest to execute — [Vizzbees](https://vizzbees.com/blog/roblox-ui-design-ideas) (content marketing)
- March 2025: a released simulator studio commissioning UI to match its existing style asked for animated glows, sheens and bouncy motion built in Studio — [RB Battles on X](https://x.com/RobloxBattles/status/1901717671671898339)
- DevForum minimal style guide: flat, few colours, no effects; framed as an alternative to "cartoony cash-grab simulator UI" — [DevForum UI Style Guide Series: Minimalistic](https://devforum.roblox.com/t/ui-style-guide-series-minimalistic-simplistic/2578826)
- Community tips for simulator GUIs: add shadows; pick round or square and do not mix; study Adopt Me / Pet Simulator GUIs — [DevForum "How to design UI properly?"](https://devforum.roblox.com/t/how-to-design-ui-properly/895632); [DevForum UI Design Starter Guide](https://devforum.roblox.com/t/topic/53461/1) (older, pre-2023)
- Roblox official: show only contextually relevant UI (swap buttons by role/location/held item; Super Striker League example), keep mobile UIs minimal, use colour/size/space/proximity/movement for attention and use movement sparingly — [Roblox Creator Hub](https://create.roblox.com/docs/production/game-design/ui-ux-design)

### Inferences
- The style is not the problem; density is. The winning 2025 pattern (Grow a Garden, Steal a Brainrot) keeps the chunky, saturated cartoon look but shows few always-on elements and moves information into the world (stands, billboards). So "toward less clutter, not toward less chunk".
- Why chunky works for 9-15 (reasoned, not sourced): thick outlines keep shapes readable over any 3D background and on small, bright phone screens; saturated fills and icon-first buttons reduce reading load for younger/ESL players; bouncy motion supplies "juice" feedback.
- Reel It In's existing Kit theme can keep a chunky look while giving the HUD a distinct identity via shape language (e.g. a nautical/pond motif) rather than another generic rounded-square plate.

### Gaps
- No quantitative evidence (A/B tests) comparing chunky vs minimal UI in Roblox games was found.

## 5. Mobile-first: button sizes, hidden panels, thumbstick/jump clearance, share of mobile players

### Takeaway
About 80% of Roblox users/sessions are on mobile and mobile accounts for the large majority of hours, but most players are cross-device. Practical rules: keep the lower ~30% (thumbstick bottom-left, jump bottom-right) clear, tap targets >= ~44x44 px, respect the top bar/safe area, scale-based layout, collapse secondary panels.

### Cited Findings
- Mobile = 80% of DAU in 2024 (PC 17%, console 3%) per Roblox's annual report; Newzoo 2025 gives the same 80%. Mobile-only players: 24% (Newzoo, ages 10-65) vs 7-10% (GameAnalytics, any device used once) — [PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue); [GameDevReports / Newzoo](https://gamedevreports.substack.com/p/newzoo-roblox-as-a-platform-in-2025); [GameAnalytics 2025 Roblox report](https://www.gameanalytics.com/cn/reports/2025-roblox-report)
- Mobile contributed 46% of Robux revenue (earlier figure) — [PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue); a 2026 article claims >52% of revenue from mobile, unsourced — [RoWatcher](https://rowatcher.com/news/mobile-vs-desktop-on-roblox-who-s-playing-what-in-2026)
- Q3 2025 engagement: of ~14B hours, ~11.5B were from mobile users — per the search summary of [PC Gamer](https://www.pcgamer.com/gaming-industry/players-spent-roughly-10-250-000-000-monthly-hours-in-roblox-in-2025-analyst-says-more-than-steam-playstation-and-fortnite-combined) / [Newzoo via GameDevReports](https://gamedevreports.substack.com/p/newzoo-roblox-as-a-platform-in-2025) (not verified on the page)
- Genres that skew mobile: roleplay/avatar sims, simulators, tycoons, obbies, short-loop farming sims (Grow a Garden); keep custom UI out of the bottom ~30%; test at 390x844; tap targets >= ~44x44 px; Scale for layout, Offset for fixed tap targets; short 5-10 min loops suit mobile; monetization favours cosmetics, convenience passes, auto-collect/idle — [RoWatcher](https://rowatcher.com/news/mobile-vs-desktop-on-roblox-who-s-playing-what-in-2026) (secondary, no primary data source named)
- Roblox staff (Engine UI team designer, July 2024): design mobile-first; top bar was 36 px, a Nov 2024 reply says now 58 px; ScreenGui `ScreenInsets` keeps UI in the safe area, and turning it off can let the Dynamic Island cover interactive UI; use Scale for size/position and UICorner, Offset for UIStroke (UIStroke has no scale support), test in the Device Emulator — [DevForum "Designing UI - Tips and Best Practices"](https://devforum.roblox.com/t/3074034)
- Roblox official example: Spellbound RPG keeps a minimal mobile HUD where an Items button expands into sub-options only when tapped — [Roblox Creator Hub](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Fisch on mobile uses an on-screen cast button and a "Shake" button; a setting allows misclicks so taps elsewhere do not cancel fishing — [Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)

### Inferences
- For Reel It In, the existing `Kit.IsCompact()` rules (nothing bottom-left/bottom-right, ButtonHeight floor, collapsed secondary panels) match the sourced guidance; the one sourced number worth adding as a check is a ~44 px minimum tap target at the smallest preset, and a top-bar clearance of 58 px (current) rather than 36.
- Because UIStroke does not scale, outline thickness must be chosen per Kit.AutoScale step (or recomputed on scale change) or chunky outlines will look thin on tablets and fat on phones.
- Fisch's misclick-tolerance setting is a good mobile pattern for the reel: a tap outside the reel bar should never cancel a cast.

### Gaps
- No sourced measurements of thumbstick/jump button dimensions; Roblox's Mobile Input docs were not fetched.

## 6. What Roblox UI designers say are hallmarks of good Roblox UI (2025-2026)

### Takeaway
Consistency (shape, palette, font, close-button position), clear hierarchy with only contextual elements visible, strong feedback on every press, scale-based responsive layout, and animated polish (glow, sheen, bounce) for simulators.

### Cited Findings
- Roblox official: hierarchy (most important first), contextual UI, colour/size/space/proximity/movement as attention tools; icons for related stats share a palette and shape family; buttons sit in coloured containers with highlights/shadows to read as tappable (BotClash Simulator example); headers larger/bolder; X to close, always in the same style and place; grey out unusable, lock icon on locked, red for unaffordable; a style guide document; feedback via button states (hover/pressed/released), purchase sounds, progress bars; reduce friction to the fewest steps (Berry Avenue 5-step customisation flow example); bigger padding on the best-value bundle (Dragon Adventures) — [Roblox Creator Hub: UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Wireframe with basic shapes and test against Roblox core UI and touch controls across screen sizes before art — [Roblox Creator Hub: Wireframe your layouts](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/wireframe-your-layouts)
- Community: Scale not Offset, AnchorPoint 0.5/0.5, UIListLayout/UIGridLayout, sketch then Figma — [DevForum "How to design UI properly?"](https://devforum.roblox.com/t/how-to-design-ui-properly/895632); "ten-foot" console legibility — [DevForum UI Design Starter Guide](https://devforum.roblox.com/t/topic/53461/1)
- Commissioned simulator UI in 2025 explicitly includes animated glows, sheens and bouncy motion — [RB Battles on X](https://x.com/RobloxBattles/status/1901717671671898339); freelancers specialise in "Simulator-style" UI priced per frame or per hub — search summary of DevForum portfolios, e.g. [A-TR41N Portfolio](https://devforum.roblox.com/t/a-tr41n-portfolio-ui-designer-scripter/3921644)

### Inferences
- A short in-repo style guide (shape radius, stroke widths per scale, rarity palette, icon family, close-button spec, motion durations) is both Roblox's advice and the cheapest way to keep a code-built UI consistent; `UI/Kit` is the natural home.

### Gaps
- No 2025-2026 RDC talk specifically on HUD/UI design was found; designer Twitter/X threads on hallmarks were not found by search.

## 7. Published data on UI changes improving retention/conversion

### Takeaway
I found no credible first-party postmortem or RDC data quantifying a UI redesign's effect on retention or conversion. Figures in circulation come from unsourced blogs.

### Cited Findings
- Claims of +25-40% D1 retention and doubled gamepass conversion after mobile UI changes, with no cited study — [rolearn.dev](https://rolearn.dev/insights/mobile-first-design-roblox-engagement/) (treat as unverified)
- "Double-digit" retention lifts from A/B testing menus, no data — [tahwla.org](https://tahwla.org/the-roblox-gui-revolution-crafting-immersive-interfaces-that-players-love/) (unverified)
- Advice to cut upfront tutorials/text walls in the first ~90 s and track D1/D7 to confirm — [RoWatcher](https://rowatcher.com/news/your-first-90-seconds-are-destroying-roblox-retention); claims D7 > ~15-20% improves recommendation placement based on unnamed tests — [RoWatcher](https://rowatcher.com/news/why-roblox-rewards-retention-not-launch-traffic) (unverified)
- Roblox does let creators A/B test experience settings and exposes D1/D7/D30 retention and conversion in Creator Analytics — [Exclusible](https://www.exclusible.com/resources/decoding-data-a-guide-to-metrics-and-kpis-for-roblox-developers-xuzlh)

### Inferences
- Treat any HUD redesign as a hypothesis: instrument it (Reel It In already has AnalyticsBridgeService funnels) and compare first-session funnel steps (spawn -> first cast -> first catch -> first place) before and after, rather than citing blog numbers.

### Gaps
- No RDC 2024/2025 talk transcript, Roblox creator-blog case study, or named-studio DevForum postmortem with UI-attributed metrics was found.
