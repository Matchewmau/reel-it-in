# Game UI/UX principles, colour and juice for a cozy, colourful collection game (beyond Roblox)

Researched 2026-12-11 for the Reel It In HUD and menu redesign. Audience: Roblox players aged 9-15, mostly on phones. Each section follows researcher format: takeaway, cited findings, inferences (design recommendations drawn from the findings plus Roblox implementation notes), gaps.

Source quality note: some fetches failed. The N3TWORK "Choreographed Emotion" card-reveal article returned 403. The PC Gamer loot-box art article and the Creative Bloq Hodent article came back truncated. Their claims below rely on search-result excerpts only, and are flagged where that matters. Where a classic principle could not be verified with a source this session, it is listed under Gaps or labelled as an inference, not stated as a cited fact.

---

## 1. Colour: bright, cohesive, readable palettes, currency colour, aquatic palettes and rarity conventions

### Takeaway
Successful casual games (Clash Royale is the best documented here) use a small, strictly role-based colour system: one "hero" action colour (yellow), one secondary action colour (green), red only for alerts, and a cool blue base. Bright, saturated colour stays readable through strong value contrast and distinct silhouettes. Rarity colours follow a de facto industry standard inherited from Diablo and World of Warcraft (grey/white, green, blue, purple, orange/gold). Colour must never be the only rarity cue.

### Cited Findings
- **Clash Royale's colour roles** (Maciej Górnicki, The Rookies, 24 Feb 2020): bright yellow marks the most important actions (Enter Battle, Use Card), often with an animated highlight. Green marks secondary actions (Donate, Buy, Upgrade). Red is reserved for notifications, and blue is the background and the colour of less important elements. — [The Rookies: Clash Royale UX breakdown](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- The same author criticises a later Clash Royale update that made a **paid** item's button yellow, because yellow had come to mean "free reward". He argues free rewards must look visually distinct from paid items and colour coding must stay consistent. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- Clash Royale's art uses strong contrast, bright colours and distinct silhouettes so units read on small screens. Colour also signals state: a red outline when time runs out, a glowing full elixir bar when ready, and radial progress on cards until they become playable. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Roblox's own UI art-style guidance:** keep the palette focused and limit it to highlighting key information. Use complementary colours for team or category cues; the sample game uses mint and pink. Favour **neutral (black/white) backings** for overlay UI so it stays readable over a colourful 3D world. "It's more important for your UI to be legible than aesthetically pleasing." — [Roblox Creator Docs: Choose an art style](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)
- **Rarity colour lineage:** colour-coded loot was popularised by Diablo (1996) and Diablo II (2000). Designer David Brevik took the idea from the roguelike Angband. Diablo II used grey (inferior), white (common), blue (magic), yellow (rare), orange (unique) and green (set). — [Wikipedia: Loot (video games)](https://Www.wikipedia.org/wiki/Loot_system); see also [Game Informer: the surprising origins of loot rarity colors (2019)](https://www.gameinformer.com/2019/05/18/the-surprising-origins-of-loot-rarity-colors)
- **World of Warcraft (2004)** standardised the order most games now use: grey (poor), white (common), green (uncommon), blue (rare), purple (epic), orange (legendary). — [Wikipedia: Loot](https://Www.wikipedia.org/wiki/Loot_system); [Warcraft Wiki: Item Quality](https://warcraft.wiki.gg/wiki/Item_Quality)
- Variations exist. Torchlight II uses white > green > blue > orange and reserves purple for quest items. A games-press column argues the industry should settle on one rarity system because schemes conflict. — [Wikipedia: Loot](https://Www.wikipedia.org/wiki/Loot_system); [GGRecon opinion](https://ggrecon.com/articles/i-want-games-to-decide-on-a-rarity-system)
- **Hearthstone rarity glow:** hovering over a face-down card in a pack shows a glow in its rarity colour: none = common, blue = rare, purple = epic, orange = legendary. This gives a hint of how lucky the pack is before the flip. — [Hearthstone Wiki: Card pack](https://hearthstone.wiki.gg/wiki/Card_pack); [ThatGameSux review](https://www.thatgamesux.com/hearthstone-new-card-smell)
- **Gacha colour = rarity ceiling:** in Wuthering Waves, the colour of the pull animation signals the highest rarity in the pull (gold 5★, purple 4★, blue 3★) and stays fixed for the whole animation. — [Samurai Gamers: Wuthering Waves rarity indicator](https://samurai-gamers.com/wuthering-waves/wuwa-wish-rarity-indicator-guide/). I could not confirm the equivalent mapping for Genshin Impact from a reliable source this session.
- **Cozy underwater palettes (AbyssRium):** store listings show pastel rainbow skies, deep-sea scenes with sunlight pouring down and glowing whales, plus themed tanks (a warm orange theme park, a snowy winter tank, a tea-party garden). The developer describes it as a stress-free game about building a cozy underwater world. — [App Store listing](https://apps.apple.com/nz/app/abyssrium/id1068366937); [Pocket Gamer](https://www.pocketgamer.com/tap-tap-fish-abyssrium/how-to-play-tap-tap-fish-abyssrium-the-relaxing-aquarium-building-game-currently)
- **Dredge** keeps its UI inside the game's theme. The developers cite Frostpunk's commitment to "the cold" running through every screen as the model for their boat-shaped inventory. — [Well Played: Black Salt Games on Dredge](https://www.well-played.com.au/black-salt-games-on-night-fishing-and-cosmic-horror-in-dredge/)

### Inferences
- **Role-based palette for Reel It In.** Assign each colour one job and never reuse it:
  - Sunny yellow/gold: the single primary CTA ("Cast", "Claim") and Gold currency. Yellow keeps one meaning: free or earned value, never a Robux purchase.
  - Sea-glass green: secondary positive actions (Buy with Gold, Upgrade, Place).
  - Coral red: alerts, "new" dots and destructive confirms only.
  - Deep teal/navy: panel backgrounds.
  - Robux purchases get a separate colour, e.g. the Roblox-green Robux icon on a distinct frame. Clash Royale's yellow-for-paid misstep is the cautionary example, and the project's own rule is "paid items are clearly distinguished from earned ones".
- **Aquatic palette that stays readable:** use saturated mid-value hues (teal, coral, sunset orange, sand) for accents and icons. Put text and numbers on darker deep-water panels with white text and a dark `UIStroke`, since the docs say legibility beats looks. Warm accents (coral, sand, sunset gold) against cool panels give a "cozy" warmth without hurting contrast. This is an inference: no source this session measured warm vs cool.
- **Rarity ladder:** keep the conventional order players already know (grey/white Common → green Uncommon → blue Rare → purple Epic → orange/gold Legendary). Make the top tier special with motion rather than a new hue: an animated `UIGradient` rotation or offset for a prismatic/rainbow Mythic, plus a glow `ImageLabel` behind the card. Motion is a cue that survives colour blindness (see §8). A Mythic gradient needs no custom art in Roblox: a `UIGradient` with a multi-key `ColorSequence`, animated each frame through `Rotation` or `Offset`.
- **Foreshadow with the rarity colour** (Hearthstone glow, gacha flash colour): tint the bite "!" and the reel bar's frame with the hooked creature's rarity colour, since the server already reveals rarity at the bite. Players then get a Hearthstone-style hint of how lucky the catch is before they land it. Only show true information, as the forecast system already does.

### Gaps
- No primary source this session gave numeric saturation or value rules (e.g. "UI accents at 70-90% saturation") from Supercell, Nintendo or ConcernedApe. Any such numbers would be practitioner folklore.
- No official Supercell talk or document on Clash Royale or Brawl Stars palette construction was found; only a third-party breakdown and job postings.
- No colour-design sources were found for Animal Crossing: New Horizons, Stardew Valley, Cast n Chill or Webfishing.
- Genshin's wish-meteor colour mapping is commonly cited by players but was not verified here.

---

## 2. HUD hierarchy and clutter: what is always on screen vs one tap away; diegetic vs non-diegetic

### Takeaway
Keep the persistent HUD to what the player acts on every few seconds: primary action, currency, current goal. Put everything else behind one shallow tap in a bottom-anchored navigation or side buttons. Popups should be partial-screen and dismiss on a background tap. Hodent's "signs and feedback" pillar (cues before an action, confirmation after it) is the core cognitive-science frame. Placing UI by thumb reach is a proven mobile pattern.

### Cited Findings
- **One-handed, bottom-weighted layout:** in Clash Royale the menu bar, card deck, chests and donations all sit in the lower half so the game is playable one-handed. A persistent bottom menu groups navigation by player need: social, battle, shop, cards, events. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Shallow, dismissible menus:** Clash Royale's popups are not full-screen, close when the player taps the background, and rarely go deeper than one level. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Popup restraint:** the same author recommends at most one popup at startup, with a notification badge for anything else. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Tooltips on demand:** Clash Royale uses a consistent info icon at confusing spots, so players learn through interaction rather than walls of text. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Celia Hodent (The Gamer's Brain; former UX director at Epic Games):** her usability pillars are adapted from Jakob Nielsen's 1994 heuristics. "Signs and Feedback" is the pillar closest to "form follows function": signs are cues that steer players toward an action, and feedback confirms the action and helps learning. She argues good signposting reduces the need for tutorial text. Her Fortnite example is a player who spent minutes connecting a device with no feedback that it was working. — search-result excerpts of [Game Developer: a quick UX lesson from Celia Hodent (2020)](https://www.gamedeveloper.com/design/a-quick-ux-lesson-from-gdc-masterclass-teacher-celia-hodent) and [Creative Bloq: How neuroscience and UX impacts video game design](https://www.creativebloq.com/features/how-neuroscience-and-ux-impacts-video-game-design) (full article text could not be fetched)
- **Roblox hierarchy guidance:** size buttons by likelihood of use (primary biggest, tertiary smaller and subtler), arrange by natural scan direction (top-down, left-to-right), give visible focus feedback (outline, size, colour or animation), and use short, distinct labels. — [Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)
- **Diegetic UI in a fishing game:** Dredge's developers modelled the inventory on the layout and function of an actual boat, inspired by how Frostpunk's theme carries into its UI and settings screens. — [Well Played](https://www.well-played.com.au/black-salt-games-on-night-fishing-and-cosmic-horror-in-dredge/)
- **Onboarding without restriction:** Clash Royale puts players in the arena within seconds, suggests actions without locking movement, and keeps guiding them after the first battle. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)

### Inferences
- **Always on screen:** Gold (with a live income ticker), the Cast/Reel primary button, one current goal line (the existing NEXT GOALS / guide step), and a compact weather and forecast chip.
- **One tap away:** Backpack, Index, Shop, Rods, Tide, Store, Leaderboards and Settings. Put them in one vertical icon rail on the right edge, kept clear of the jump-button corner per the project's phone-first rule, or a top-centre strip. Red "new" badges replace popups.
- **Contextual, then gone:** catch cards, quest-complete toasts and social pills. Use a single toast queue so only one transient element competes at a time, applying Clash Royale's one-popup rule.
- **Diegetic opportunities that cost no HUD space:** the pond sign (already diegetic), the bobber colour, the bait dangling from the rod tip, and weather in the sky. Also a rarity-tinted bobber splash on a bite. Push information into the world when the player is already looking there; keep numbers non-diegetic.
- **Signs before, feedback after** (Hodent): every button press needs an immediate visual response within one frame (press-scale, sound). Every long server action needs a "working" state so the player never has Hodent's Fortnite moment of no feedback.

### Gaps
- No Supercell-authored GDC talk on mobile HUD hierarchy was retrieved; the Clash Royale points come from one third-party analysis.
- The *Game UI Discoveries* book and the Game UI Database were not accessed, so no screenshot-level citations.
- Hodent's full list of seven usability pillars and her engage-ability pillars could not be verified this session because the article fetch was truncated.

---

## 3. Buttons, components, typography and number formatting

### Takeaway
Casual mobile games use chunky, cartoon display type with heavy outlines (Clash Royale's lettering is commonly identified as "You Blockhead" by John Roshell). Icons are simple enough to read at phone size, and buttons are sized by priority. Display fonts belong in titles and alerts only, not body copy.

### Cited Findings
- Clash Royale's lettering is commonly identified as **"You Blockhead" (John Roshell / Comicraft)**: chunky, cartoon letterforms with bold outlines and a bouncy feel. It is a commercial font. — [Fonts In Use: Clash Royale](https://www.fontsinuse.com/uses/66357/clash-royale-mobile-game); [Designbeep (Jan 2026)](https://designbeep.com/2026/01/09/clash-royale-font/)
- Supercell describes its UI art roles as maintaining and evolving each game's "UI visual language" within the existing art direction. A coherent component language is treated as a dedicated craft. — [Supercell careers: Senior UX/UI Artist, Clash Royale](https://supercell.com/en/careers/senior-uxui-artist-clash-royale/54dd1d43-0075-496a-8948-a5f9375f5960/)
- **Roblox guidance on type and icons:** define a text system (fonts plus style rules applied consistently). Use stylised fonts sparingly (titles, alerts) because they are hard to read at length. Scale text per device and test on several. Leave room for longer translations. Keep icons simple enough for small mobile sizes. Replace text with icons where meaning stays clear. Use genre-familiar symbols. Give icons a shape language distinct from the 3D world but in keeping with it (the sample pairs soft environment forms with hexagon and circle icons). — [Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)
- **Touch targets:** the Roblox docs cite the WCAG recommendation of at least 9x9 mm for mobile touch targets. Game Accessibility Guidelines say interactive elements and virtual controls should be large and well spaced, particularly on small or touch screens. — [Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style); [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=21)
- **Primary-action animation:** Clash Royale's most important yellow buttons often carry an animated highlight. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)

### Inferences
- **The tactile button recipe in Roblox, no custom art needed.** A `Frame` "lip" in a darker shade of the button colour, offset 4-6 px down; on top, the face `TextButton` with:
  - `UICorner` (8-12 px)
  - a vertical `UIGradient`, lighter top to base colour
  - a thin inner highlight (a 2 px semi-transparent white `Frame` along the top)
  - a dark `UIStroke` (2-3 px)

  Press state: tween the face down onto the lip (y +4 px) and scale to about 0.95 over 60-80 ms, release with a slight overshoot (`Enum.EasingStyle.Back`). One recipe, recoloured per role (§1), gives a consistent shape language.
- **Typography:** Roblox ships rounded, heavy faces (e.g. `Enum.Font.FredokaOne`, `GothamBlack` / Builder Sans Heavy). Use one display face for titles, numbers and buttons, with a 2-3 px dark `UIStroke` and `LineJoinMode.Round`. Use one plain rounded sans for body copy. Do not use a commercial game font without a licence.
- **Number formatting:** use abbreviated suffixes (1.2K, 3.4M, 2.5B) with at most three significant figures on the HUD, exact values in tooltips or detail cards. Use tabular-feeling fixed widths to avoid jitter while counting up, and colour Gold numbers with the currency yellow. The repo already centralises this in `Util/Format`. No external source on number formatting was retrieved; this reflects common practice.
- **Icon-first:** for 9-15 year olds and localisation, put an icon plus a one-word label on rail buttons, and use icons alone only for universal symbols (X, gear, ?).

### Gaps
- No primary source (GDC talk or article) was retrieved detailing bevel, inner-highlight or drop-shadow construction in Supercell or King buttons. The recipe above is a standard practitioner pattern, not a cited one.
- No research was found on optimal font size or readability specifically for 9-15 year olds on phones beyond the general accessibility minimums in §8.

---

## 4. Inventory/backpack and collection log (bestiary) UX

### Takeaway
Collection logs work when each entry is a small celebration: a reaction or line when it is logged, a visible board filling up, and variant tracking (Dredge's aberrations). The evidence is mostly qualitative. Dredge shows that inventory interaction on mobile needs dedicated layout work. Animal Crossing shows that completion alone, with no reward, still motivates.

### Cited Findings
- **Animal Crossing: New Horizons museum:** Blathers accepts fish, bugs, sea creatures, fossils and art. Each donation gets a species-specific line from Blathers, and the information is written onto a board in the museum. Completing the fish gallery needs seasonal waiting (or time travel). There is no reward for completing the museum, yet it is a core long-term goal. — [Nookipedia: Blathers](https://nookipedia.com/wiki/Blathers); [Screen Rant: complete fish museum guide](https://screenrant.com/animal-crossing-complete-fish-museum-guide/)
- ACNH has 80 fish, catalogued by season, time and location. That availability metadata is part of the collection appeal. — [GamesRadar: ACNH fish](https://www.gamesradar.com/animal-crossing-new-horizons-fish/)
- **Dredge encyclopedia:** a PC Gamer reviewer says filling the encyclopedia with each fish *and its mutations* (aberrations) was a draw strong enough that they sometimes skipped quests to find the next strange creature. This is player testimony, not data. — [PC Gamer review](https://pcgamer.com/this-fishing-game-is-wonderfully-therapeuticuntil-you-find-a-lovecraftian-abomination-in-your-net)
- **Dredge on mobile:** moving and swapping fish and items is "such a big part of the gameplay" that it had to work smoothly on mobile, so the team tested various controls and layouts and updated the UI to display properly across devices. — [Black Salt Games: Dredge mobile interview](https://www.blacksaltgames.com/dredge-mobile-interview/)
- **Dredge's inventory** is modelled on the physical layout of a boat (a spatial grid). — [Well Played](https://www.well-played.com.au/black-salt-games-on-night-fishing-and-cosmic-horror-in-dredge/)

### Inferences
- **Creature card anatomy (Backpack and Index):**
  - Square card with a `ViewportFrame` portrait via `UI/ModelPreview`.
  - Rarity-coloured frame: `UIStroke` plus a `UIGradient` background that is darker at the bottom.
  - Weight in large display type, with a crown for personal best or Colossal.
  - Mutation badge as a small pill in the corner, with icon and colour (not colour alone).
  - A lock icon.
  - A red "new" dot until the card is viewed once.
- **Grid vs list:** use a grid for browsing and collecting (visual scan of portraits) and a detail sheet on tap. Keep sort and filter chips (Rarity, Weight, Value, Newest) in a single row above the grid. Grid columns should derive from width, about 3 on a compact phone and 5-6 on desktop.
- **Undiscovered entries:** dark silhouette (the model's parts tinted near-black with no stroke) plus a "?" name and a hint line ("Bites at night in the Abyss"). This keeps the ACNH-style availability metadata, so every blank cell is a goal. ViewportFrame silhouettes need no custom art: set the cloned model's parts to one dark colour, and use `ViewportFrame.Ambient`/`LightColor` black. The Pokédex-style silhouette convention is common knowledge; see Gaps.
- **Per-entry celebration:** when an entry is first logged, play a stamp or "Logged!" pop, a one-line flavour quote (the Blathers pattern), and a progress-meter tick. The existing Mutation Index grid is the Dredge aberration pattern, so show variant cells visibly filling in on the species page.
- **Completion meters:** show a per-biome ring or bar ("Freshwater 9/12") and the next milestone reward on the same screen, so the goal and its reward are seen together.
- **Empty states:** never show a blank panel. Show "Your pond is empty: place a fish from your Backpack" with the one-tap action (consistent with the existing guide-step one-tap actions).

### Gaps
- No quantitative data was found linking collection logs or bestiary completion meters to retention in any named game.
- No primary source was found for the Pokédex silhouette convention or Pokémon's "seen vs caught" design rationale. It is widely known, but no source was fetched this session.
- No source was found on Stardew Valley's collections tab design.

---

## 5. Reward moments, reveal anatomy and juice (with evidence and ethics)

### Takeaway
Great reveals are choreographed in discrete beats: tease, build, burst, settle. Rarity is foreshadowed with colour before the payoff (Hearthstone glow, gacha flash colour), and repeat openings offer a fast mode. Vlambeer's "Art of Screenshake" codifies hit-pause, camera kick and persistent debris. The academic evidence on juice is mixed. Juice tied to the player's success and to uncertain outcomes helps. Amplification for its own sake can *reduce* motivation, possibly by weakening agency (Kao et al., CHI 2024, n=1,699). Near-miss presentation in paid random rewards has documented harm to children.

### Cited Findings
- **Hearthstone pack opening:** PC Gamer reports that the opening animation was engineered to build anticipation and to make cards feel like valuable, desirable objects. A Blizzard designer is quoted on breaking the sequence into **discrete steps** that maximised excitement and anticipation. — [PC Gamer: Behind the addictive psychology and seductive art of loot boxes](https://www.pcgamer.com/behind-the-addictive-psychology-and-seductive-art-of-loot-boxes) (search excerpt; full text not retrievable)
- Hearthstone pack openings are storyboarded per expansion, and each gets its own opening animation built with the concept artist (art director Ben Thompson, 2017). — [TouchArcade: Designing Hearthstone card packs (2017)](https://toucharcade.com/2017/04/04/designing-hearthstone-card-packs-animations-iterations-ungoro-and-more-with-art-director-ben-thompson)
- Hearthstone's face-down cards glow in their rarity colour on hover before the flip. This lets the player sense the pack's luck and choose which card to flip last. — [Hearthstone Wiki](https://hearthstone.wiki.gg/wiki/Card_pack); [ThatGameSux](https://www.thatgamesux.com/hearthstone-new-card-smell)
- **Fast mode for repeat reveals:** Clash Royale offers slow and fast chest-opening modes to reduce frustration when opening many chests. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- Clash Royale's chest drops follow a predefined order that looks random. The author argues perceived randomness matters more than true randomness. — [The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)
- **Vlambeer, "The Art of Screenshake" (Jan Willem Nijman, c. 2013; the venue is reported variously as INDIGO Classes at Dutch Game Garden and the Control Conference in Amsterdam):** a course handout reproduces the technique list: pause on hit, camera kick opposite the firing direction, bullet shells and smoke as lasting effects, slow motion, and a game-over screen. A summary reports Nijman describing a hit pause of about 20 ms and presenting his explanation of why it works as his own theory. — [Uni Bayreuth GxD 10 Game Feel handout (PDF)](https://medienwissenschaft.uni-bayreuth.de/wp-content/uploads/GxD-10-Game-Feel.pdf); [Game Developer: Vlambeer co-founder shares advice](https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games); [DK Liao recreation devlog](https://dkliao.itch.io/the-art-of-screenshake-recreation/devlog/451576/quick-breakdown-of-all-the-effects)
- **Evidence: Kao, Ballou, Gerling, Breitsohl & Deterding, "How does juicy game feedback motivate? Testing curiosity, competence, and effectance," CHI 2024.** A pre-registered online experiment (n = 1,699) in a purpose-built action RPG varied feedback **amplification**, **success-dependence** and **variability**. Findings:
  - Curiosity was the strongest predictor of enjoyment and the only predictor of playtime.
  - Success-dependent feedback increased all three motives (curiosity, competence, effectance).
  - Amplification unexpectedly *reduced* them, possibly by weakening agency.
  - The authors conclude that uncertain success fosters curiosity, an underappreciated engagement driver.

  — [Imperial College Spiral record](https://spiral.imperial.ac.uk/entities/publication/253c32f5-d124-4a23-88b5-9aaaf114608d)
- **Hicks et al. (2019), "Juicy Game Design":** they note that academia and industry assume juiciness improves player experience while empirical evidence is lacking. They ran two studies: 40 participants with visual embellishments in two research games, and 32 participants with juiciness in Quake 3 Arena. Hicks et al. (2018) "Good Game Feel" lists 13 heuristic characteristics of juiciness. — search excerpts via [CORE (PDF)](https://core.ac.uk/download/228131996.pdf) / [Unpaywall DOI 10.1145/3311350.3347171](https://unpaywall.org/10.1145%2F3311350.3347171). The effect sizes were not retrieved.
- A 2025 study (Meiners, Reich, Hicks et al.) on *non-interactive* embellishment could not support the expected benefits. A separate arXiv study reports that onomatopoeic "juicy text" plus particles improved player experience without hurting performance versus a control. — search excerpts via [KIT repository](https://publikationen.bibliothek.kit.edu/1000180225/158028424) and [arXiv 2512.13695](https://arxiv.org/html/2512.13695)
- **Ethics, near misses and children:** a UK university report found that many loot-box mechanisms show near misses, giving the illusion of just missing an item. For some children and young people this led to spending more on loot boxes than they intended. — search excerpt via [Bournemouth University eprint](https://eprints.bournemouth.ac.uk/42451/1/PACMHCIv10i7-4290.pdf)
- The UK industry loot-box principles (Ukie, July 2023) commit to technological controls stopping under-18s from buying paid loot boxes without parental consent, and reference the best interests of the child. A December 2026 UK government report found child loot-box purchasing appears commonplace and controls can sometimes be circumvented. — [GOV.UK: independent research into industry-led principles](https://www.gov.uk/guidance/loot-boxes-independent-research-into-industry-led-principles); [GOV.UK: player experiences of loot box protections](https://www.gov.uk/government/publications/understanding-player-experiences-of-loot-box-protections/understanding-player-experiences-of-loot-box-protections-report)
- 5Rights / Ofcom-linked research groups persuasive design aimed at children into five categories. Children and parents likened loot boxes to gambling. — [5Rights Foundation](https://5rightsfoundation.com/new-research-reveals-how-children-face-financial-harm-online/)

### Inferences
- **Reveal anatomy for a catch** (scale by rarity; Commons stay short, as the existing 0.8 s rule does):
  1. **Tease (bite):** a rarity-tinted "!" and bobber splash (the Hearthstone glow pattern). True information only.
  2. **Build (reel):** the reel bar's tension and the rod bend are the build-up. The minigame makes the outcome success-dependent, the condition Kao et al. found boosts motivation.
  3. **Burst (land):** a 40-80 ms hit-pause, then the creature leaps out (squash on exit, stretch in the air), a rarity-coloured particle burst, a short camera kick, and a layered sound (splash + chime + rarity sting).
  4. **Settle:** the catch card slides in with the weight counting up from 0 to its final kg over 0.4-0.8 s, ending with a punch-scale. "NEW!" or "PERSONAL BEST" stamps slam in. Gold coins fly from the card to the HUD counter, which ticks up and bounces.
- **Escalate by tier, not uniformly.** Amplification alone can backfire (Kao et al.), and repeated long reveals frustrate (Clash Royale's fast mode). Keep Common reveals snappy, reserve camera shake, slow-mo and screen flash for Epic and above, and make every reveal skippable with a tap.
- **Gacha (Rod Shrine):** use a discrete-step choreography (shrine charge → light colour = highest rarity in the pull → per-item flip) and a "skip / reveal all" button for 10-pulls. Colour foreshadowing must reflect the real result.
- **Ethical limits (hard rules for a 9-15 audience):**
  - No fake near-misses: no reels that visually "almost" landed a Mythic, and no showing the jackpot item sliding past.
  - No slot-machine spinners that decelerate past rare items.
  - Odds and pity are always visible (already a project rule).
  - Juice on Robux purchases is never stronger than juice on earned rewards.
  - Juice should celebrate the player's skill and discovery (success-dependence, curiosity), not pressure spending.
- **Roblox implementation:**
  - Hit-pause: briefly anchor or freeze the client visual model, or set `workspace.CurrentCamera` motion to hold for N ms.
  - Shake: a camera CFrame offset from Perlin noise in `RenderStepped`, decaying, and respecting the Low VFX setting.
  - Squash and stretch: tween `Model:ScaleTo` or the part `Size`.
  - Count-ups: a NumberValue tween bound to the label text.
  - Coin flight: small `ImageLabel`s tweened on a quadratic Bézier in screen space to the Gold counter's `AbsolutePosition`.

  No custom art is needed except an optional coin sprite (an emoji-free vector coin image would need upload).

### Gaps
- Petri Purho & Martin Jonasson's "Juice it or lose it" (GDC Europe 2012, Breakout demo) and Steve Swink's *Game Feel* (2008) are canonical, but no source for their content was retrieved this session (the search returned nothing relevant). Their specifics (e.g. Swink's real-time control / simulated space / polish model) are not cited here.
- The N3TWORK "Choreographed Emotion: 6 steps to a great card reveal" article was blocked (HTTP 403), so its six steps are not reported.
- No numeric effect sizes were retrieved for Hicks et al. or Kao et al.
- No public A/B data from a commercial casual game showing a retention lift from juice was found.
- Genshin Impact wish-animation specifics were not verified.

---

## 6. Fishing-specific presentation: catches, records, journals, the "show off" moment

### Takeaway
Fishing games make each catch a named, logged, often humorous event: ACNH's catch line and museum log, Dredge's encyclopedia with mutation variants. The pull to complete the journal can outweigh quest rewards. The retrieved sources say little about weight records or show-off moments; that remains largely uncited.

### Cited Findings
- ACNH ties each fish to a curator reaction and a museum board entry, and catalogues availability by season, time and location. — [Nookipedia: Blathers](https://nookipedia.com/wiki/Blathers); [GamesRadar](https://www.gamesradar.com/animal-crossing-new-horizons-fish/)
- A GamesRadar feature describes catching a rare Barreleye in ACNH as the moment that reminded the writer what they love about the series. Rare catches are memorable events. — [GamesRadar: Barreleye](https://gamesradar.com/how-catching-a-barreleye-fish-in-animal-crossing-new-horizons-reminded-me-what-i-love-most-about-the-series)
- Dredge's encyclopedia logs each fish and its aberrations. A reviewer skipped quests to fill it. — [PC Gamer](https://pcgamer.com/this-fishing-game-is-wonderfully-therapeuticuntil-you-find-a-lovecraftian-abomination-in-your-net)
- Dredge's tone mixes cozy and unsettling. Art direction deliberately aimed at "unsettling" rather than jump-scare horror (GCAP 2023). — [Unity: Crafting Dredge's cozy atmospheric horror](https://unity.com/resources/crafting-dredge-cozy-atmospheric-horror); [Game Developer: Dredge postmortem-style feature](https://www.gamedeveloper.com/design/trawling-in-the-deep-how-black-salt-games-made-spooky-fishing-rpg-i-dredge-i-)

### Inferences
- **The show-off moment:** after the burst, hold the creature overhead in a 3D catch pose (already built: the HoldVisual system). Add a world-space name/rarity/weight card that other players can see, and a one-tap "Show Off" that keeps it. The ACNH catch line is a model for a short, funny one-line quip per species on first catch (localisable text in config).
- **Records:** show the species' personal best on the catch card, e.g. "4.2 kg (PB 3.9 kg ▲)" with a gold "NEW PB" stamp. Server-best and friends-best rows already exist; link them from the card.
- **Journal entries** should list where, when, which bait and the conditions for mutations (the ACNH metadata pattern), so the journal doubles as a strategy guide.
- Keep tone cozy-whimsical rather than Dredge-horror for this audience. Dredge's lesson is *mutation variants as collectibles*, not its palette.

### Gaps
- No sources were retrieved on Stardew Valley's catch presentation, Ridiculous Fishing, Cat Goes Fishing, Fishing Planet, Webfishing or Cast n Chill UI. Their patterns (e.g. Stardew's "caught fish held overhead with size", Ridiculous Fishing's shoot-the-catch mechanic) are well known but not cited here.
- No data on how weight or size leaderboards in fishing games affect retention.

---

## 7. Making a pond/aquarium look lush, colourful and alive

### Takeaway
Cozy aquarium games (AbyssRium) sell a calm "healing" mood through light shafts, glowing creatures, themed environments and ambient sound as much as through visuals. The available sources describe the result but not the techniques.

### Cited Findings
- AbyssRium is positioned as a stress-free, healing game about bringing a silent ocean to life from a lonely coral. Its imagery includes sunlight pouring into deep water, glowing whales, pastel rainbow skies and themed tanks. — [App Store](https://apps.apple.com/nz/app/abyssrium/id1068366937); [Pocket Gamer](https://www.pocketgamer.com/tap-tap-fish-abyssrium/how-to-play-tap-tap-fish-abyssrium-the-relaxing-aquarium-building-game-currently)
- Calming whale calls, water droplets and relaxing music are central to AbyssRium's experience. — [Pocket Gamer](https://www.pocketgamer.com/tap-tap-fish-abyssrium/how-to-play-tap-tap-fish-abyssrium-the-relaxing-aquarium-building-game-currently)
- TouchArcade's reviewer credits the zen-like feel largely to its "spooky yet majestic" art (one reviewer's view). — [TouchArcade review](https://toucharcade.com/?p=201118)

### Inferences (Roblox-implementable)
- **Light:** `Beam` light shafts from the surface (a soft gradient texture), a `SurfaceLight`/`PointLight` under the water tinted teal, and night-time `Neon` glow on Bioluminescent creatures (the existing NightLight attribute).
- **Caustics:** an animated `Texture` on the pond floor (scrolling `OffsetStudsU/V`) needs one uploaded caustic image (custom art).
- **Life and motion:** rising bubble `ParticleEmitter`s, swaying plants (the existing AmbientSway), and varied fish idle (speed jitter, pauses, depth changes along the Bezier paths). Rarity auras on Epic+ fish in the pond, so the pond itself shows off rarity.
- **Depth:** water tinted darker toward the bottom (layered translucent parts, or a gradient-decal floor) gives depth without fog.
- **Sound:** gentle water-ambience loops per pond and a soft "plip" when a creature is placed (the AbyssRium audio-first lesson).
- Respect the project's Low VFX profile; light shafts and particles are the first things to cut on phones.

### Gaps
- No sources were retrieved for Fish Tycoon, Megaquarium or Two Point aquarium/visual design, and no technical art talk on underwater lighting for stylised games.
- No developer statement on AbyssRium's art direction was found.

---

## 8. Accessibility: colour-blind-safe rarity cues, contrast and text size on phones

### Takeaway
Never encode essential information by colour alone. Pair every rarity colour with a shape, icon, label or motion. Meet a 4.5:1 contrast ratio for normal text and 3:1 for large text and UI elements, measured against the worst part of a busy background. Make touch targets large and well spaced (about 9 mm minimum).

### Cited Findings
- "Ensure no essential information is conveyed by a colour alone." — [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=21)
- Xbox Accessibility Guideline 102 sets minimum contrast of **4.5:1** for standard text or visual elements and **3:1** for large text and visual elements. Measure against the lowest-contrast part of a non-solid background. Offer player-selectable colours when colour carries information. — [Xbox Accessibility Guideline 102: Contrast](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/102)
- Unity suggests aiming for 7:1 or higher in a high-contrast mode, and offering a readable default font size that players can increase. — [Unity: video game accessibility basics](https://unity.com/blog/video-game-accessibility-basics)
- Interactive elements and virtual controls should be large and well spaced, particularly on small or touch screens. — [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=21)
- Roblox docs: pair colour with icons, shapes or animation for colour-blind players; keep text readable over both light and dark parts of the 3D scene with a contrasting backing or a stroke; touch targets at least 9x9 mm. — [Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)
- RNIB: text, icons and buttons should be large enough to read on every device, from PC to mobile. — [RNIB Best Practice in Accessible Gaming (PDF)](https://app2top.ru/wp-content/uploads/2024/12/RNIB_Best_Practice_in_Accessible_Gaming.pdf)
- Xbox's guidance includes a mobile table of minimum pixel sizes that scale with DPI (e.g. 36 px at 100 DPI). — [Xbox Accessibility Guidelines](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/102) (from search summary; table not inspected directly)

### Inferences
- **Redundant rarity cues:** each tier gets colour + a tier name or letter on the card + a frame shape or gem count (e.g. 1-6 pips or gems) + motion for the top tiers (shimmer for Legendary, animated prismatic gradient for Mythic). Green vs purple vs orange pairs are the classic colour-vision-deficiency confusions in the standard ladder. Pips and labels make the ladder survive them; this is an inference from common CVD knowledge, not from a source fetched this session.
- **Mutation badges** need an icon per mutation (bolt for Storm-Charged, moon for Bioluminescent, etc.), not just a tint.
- **Contrast:** white text with a 2-3 px dark `UIStroke` on dark-teal panels easily clears 4.5:1. Check any yellow-on-white or white-on-yellow buttons; yellow buttons should carry dark text or a dark-outlined white label.
- **Text size:** with the project's 820-pixel design height and `Kit.AutoScale`, keep body text no smaller than about 18-20 design px and numbers on the HUD at 24+ so the compact-scale floor still yields readable type. This is an inference; verify with the Device Simulator on the smallest phone preset.
- **Motion sensitivity:** a setting (the existing Low VFX) should disable screen shake, flashes and the prismatic animation.

### Gaps
- No study specifically on colour-blind-safe rarity palettes in games was found.
- No source gave readable minimum point sizes for children on phones specifically.
