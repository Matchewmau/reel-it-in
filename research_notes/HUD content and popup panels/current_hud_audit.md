# Current HUD content and pop-up panels (codebase audit, 2026-12-12)

Read-only audit of the working tree on branch `chore/creator-hub-catalog` (includes uncommitted UI-redesign edits). All sizes are design px at the 820 px-tall layout; `Kit.AutoScale` multiplies them by `min(H/820, W/1180)` clamped to [0.5 desktop | 0.72 compact, 1.15] and snapped to 0.05 ([Kit.luau:419-433](src/client/UI/Kit.luau)). "Compact" = touch-only, or viewport shorter than 520 px ([Kit.luau:400-417](src/client/UI/Kit.luau)). Line numbers are from the files as read; sources are repo paths relative to `D:/CODE/reel-it-in/`.

## 1. What the HUD shows at rest (desktop vs phone)

### Takeaway
At rest the screen carries four ScreenGuis: the Sidebar (DisplayOrder 5, top-left: NEXT GOALS / ACTIVE QUESTS / SERVER BEST CATCHES / leaderboards button), LiveEvent and Social (9, top-centre chips), and the HUD (10: Gold card, DAILY + "?", buff pill, TELEPORT, weather chip + forecast, toasts, CAST + loadout label, six-tile dock, Settings tile). On desktop the whole quest sidebar is open by default and occupies a 290 px-wide column from the top-left down to ~148 px above the bottom; on phones it collapses to a QUESTS pill + trophy + a "next step" card that shows the guide step.

### Cited Findings

**ScreenGui stack**
- Sidebar ScreenGui `"Sidebar"`, DisplayOrder 5 — [SidebarController.luau:630](src/client/Controllers/SidebarController.luau)
- LiveEvent chip ScreenGui DisplayOrder 9 ("Under the HUD (10)") — [LiveEventController.luau:203-206](src/client/Controllers/LiveEventController.luau); Social ScreenGui DisplayOrder 9 — [SocialController.luau:45,451](src/client/Controllers/SocialController.luau)
- HUD ScreenGui `"HUD"`, DisplayOrder 10; ManagementPanel, GuideModal, OddsModal, SettingsModal are all parented into this HUD gui — [HUDController.luau:2370,3380-3420](src/client/Controllers/HUDController.luau)
- All ScreenGuis keep the top-bar inset (`IgnoreGuiInset = false`) — [Kit.luau:341-349](src/client/UI/Kit.luau)

**Top-left: Sidebar column (SidebarController)**
- Column: x=20,y=16 desktop / x=10,y=10 compact; width `WIDTH + 8` = 290; height `1, -164` (full height minus 164) — [SidebarController.luau:46,634-640](src/client/Controllers/SidebarController.luau)
- Scrolling "Boards" frame holds, in LayoutOrder: NEXT GOALS (0, hidden until the guide is done), ACTIVE QUESTS (1), SERVER BEST CATCHES (2, hidden until a catch exists), "🏆 ALL-TIME LEADERBOARDS" button (10, 36 px tall, desktop) — [SidebarController.luau:655-709](src/client/Controllers/SidebarController.luau)
- Each section = Abyss panel with Brass `Kit.Trim`, a 28 px Driftwood header sign (title left, note right), and a Deep "Rows" well — [SidebarController.luau:137-216](src/client/Controllers/SidebarController.luau)
- ACTIVE QUESTS header note = "Reset <duration>" (daily reset countdown, refreshed on state and every 30 s) — [SidebarController.luau:622-627,668-670,844-849](src/client/Controllers/SidebarController.luau)
- Desktop scroll height = min(available, content height) so the column only grows as tall as its content — [SidebarController.luau:788-801](src/client/Controllers/SidebarController.luau)
- Phone: `collapsed = compact` at Init, so on phones the boards start hidden — [SidebarController.luau:632-633](src/client/Controllers/SidebarController.luau)

**Top-right: Gold / utility / buffs / teleport (HUDController.build)**
- Margins: right 20 desktop / 12 compact; top 16 / 10; right column width 226 / 204; stack gap 10 / 8 — [HUDController.luau:2373-2376](src/client/Controllers/HUDController.luau)
- GoldPanel 226x68 (204x68 compact): "GOLD" tag, Sun gold number, income RateBar 20 px with "+0.0/s" label — [HUDController.luau:2380-2481](src/client/Controllers/HUDController.luau)
- UtilityRow under it: DAILY claim button (Driftwood countdown sign, or Sun when claimable, with Sun glow) + "?" Guide button (opens/closes GuideModal). Height 32 desktop / 46 compact; "?" width 38 / 44 — [HUDController.luau:2483-2573](src/client/Controllers/HUDController.luau)
- BuffPill (hidden unless a buff is active): lines "+15% LUCK mm:ss", "STARFALL x2 …", "+N% SOCIAL"; height grows per line — [HUDController.luau:2575-2598,2290-2317](src/client/Controllers/HUDController.luau)
- TeleportPanel: one "TELEPORT +" toggle (32 px desktop / 46 compact), starts collapsed on every layout. Desktop opens 5 destinations under it (My Pond, Player Hub, Freshwater, The Abyss, Hot Springs 🔒 until Tide 1); phones open a flyout to the left of the column, capped above the dock — [HUDController.luau:2600-2814](src/client/Controllers/HUDController.luau)
- Stack re-layout (buff pill pushes teleport down) — [HUDController.luau:1966-1977](src/client/Controllers/HUDController.luau)

**Top-centre: weather chip, forecast, live-event chip, social pills, toasts**
- WeatherHolder at y=topMargin, 58 tall; chip 300 wide desktop / 224 compact (grows to 440 / 300 max to fit the buff note), flanked by ⚠ and 🚨 wings during Rain/Storm (46 / 34 px wide) — [HUDController.luau:2816-2892,197-198,1895-1929](src/client/Controllers/HUDController.luau)
- Chip text: "WEATHER: CLEAR" desktop, just "CLEAR" compact; second line = `Weather.hudNote` uppercased (e.g. Storm/Rain notes "Storm-Charged & +50% Mutations!", "Rare+ & 2.5x Mutations!"); a 48 px timer chip on the right — [HUDController.luau:2904-2958,1931-1949](src/client/Controllers/HUDController.luau); [Weather.luau:115,146](src/shared/Config/Weather.luau)
- WeatherForecast chip ("Storm in ~4 min"), 22 px tall at topMargin+60, min width centreWidth−24, auto-widens — [HUDController.luau:2961-2985](src/client/Controllers/HUDController.luau)
- Live-event chip at topMargin+86, 22 px (36 px two-line), width 276 → max 420 desktop / 300 compact; shows running event + boost + featured, else "Next: X in 2d 4h" or "Next update in …"; non-interactive — [LiveEventController.luau:1-8,29-41,126-201](src/client/Controllers/LiveEventController.luau)
- Social pills (ride-along Luck, storm-summon progress) at PILL_TOP = 98, two pill rows — [SocialController.luau:45-46,157-158,451-457](src/client/Controllers/SocialController.luau)
- Toast holder: centred, y=146, 420x300; each toast Body text on Abyss with a kind-coloured rim, fades after 3.5 s — [HUDController.luau:2987-2995,280-309](src/client/Controllers/HUDController.luau)

**Bottom: CAST, loadout label, dock tray, Settings**
- CAST: desktop bottom-left (x=20, 50 above bottom) 244x68, "[E] CAST"; compact bottom-right, anchored above `Kit.Compact.JumpClearance` (190), 172x52, "CAST". States: Kelp idle, Coral "CANCEL" while waiting, Disabled "REELING" while biting, Disabled while any panel tab is open — [HUDController.luau:2997-3130](src/client/Controllers/HUDController.luau); [Kit.luau:404-406](src/client/UI/Kit.luau)
- Loadout label under CAST (rod + bait, auto-width, 24 px) — [HUDController.luau:3063-3086](src/client/Controllers/HUDController.luau)
- Dock "Menu" tray bottom-centre: 6 tiles BACKPACK/RODS/BAITS/MY POND/INDEX/SHOP (phone: BAG/RODS/BAIT/POND/INDEX/SHOP); tiles 74 px min desktop / 52 px fixed compact; tray height 92 / 68, bottom offset 18 / 12; count badges on Backpack, Pond, Index; Coral "!" alert dot on Backpack and Index — [HUDController.luau:3132-3305,184-188,1625](src/client/Controllers/HUDController.luau)
- Settings dock tile: desktop bottom-right corner; compact sits immediately right of the tray (icon only) — [HUDController.luau:3307-3377](src/client/Controllers/HUDController.luau)

**World-space (not ScreenGui)**
- Deckhand Wren stands at the player's own pond during the guide; vendor NPCs have approach speech bubbles (BillboardGui) within 16 studs; Wren's bubble is off on phones because the sidebar next-step card shows the same hint — [HubNpcController.luau:7-11,117,481-487,1049](src/client/Controllers/HubNpcController.luau); [reports/ui-before/README.md:83](reports/ui-before/README.md)

**Screenshots**
- At rest: `01-desktop-hud.jpg` (fresh join: quests, weather stack, Gold card, teleport list, Cast, dock), `02-desktop-hud-pond-stocked.jpg`, `20-desktop-hud-after-catch.jpg` (with Server Best Catches), `30-phone-iphone7-hud.jpg` (compact). Shop: `10-desktop-shop.jpg`, `11-desktop-shop-scrolled.jpg`, `33-phone-iphone7-shop.jpg`. Odds pop-up: `14-desktop-odds-modal.jpg`. Leaderboards modal: `18-desktop-leaderboards.jpg`. Captures predate the 2026-12-12 redesign pass (teleport now starts collapsed on every layout); after-fix captures are in `reports/ui-before/bugfix-check/` — [reports/ui-before/README.md:13-40,88-99](reports/ui-before/README.md)

### Inferences
- Desktop sidebar vertical budget: column bottom = viewport − 164 + 16 → ends ~148 design px above the bottom; desktop CAST top is 820−50−68 = 702, so the sidebar can extend to y≈672 and the two only clear by ~30 px when the quest list is long (inferred from the offsets above, not measured).
- With the guide running and 3 dailies, ACTIVE QUESTS on desktop holds 4 row cards; each row is ~objective line + 18 px bar + reward line (+30 px GO FISH button on the guide row), so the panel alone is roughly 300+ px tall (estimate from authored sizes; AutomaticSize text heights not measured).
- The weather + forecast + live-event + social stack occupies y≈16-134 top-centre on desktop before toasts begin at 146 (sum of authored offsets).

### Gaps
- No runtime measurement of the actual sidebar height on desktop at rest; screenshot 01 is the only evidence and predates the redesign pass.

## 2. Where odds text is built and rendered inline

### Takeaway
Inline odds are printed in exactly two places, both in the Shop tab rows built by `HUDController.shopRows`: the Rod Gacha Shrine subtitle (rarity %, pity sentence, long-run Epic+ rate) and the Bait Crate subtitle (every bundle with its %). Both cards already have an "Odds" button that opens `OddsModal`. No screen shows per-bait or per-rarity fish catch percentages anywhere; catch odds appear only as multiplier prose ("2x Epic and Legendary odds", "4x Mythic odds") in bait/rod descriptions, the Handbook, NPC lines and the weather note. OddsModal covers rod pulls (Gold), Robux Shrine Blessings and the Bait Crate, but not fish/catch rarity.

### Cited Findings

**Inline odds (to be removed per owner)**
- `oddsText(weights)` joins `"<Rarity> <weight>%"` with " · " — [HUDController.luau:1199-1207](src/client/Controllers/HUDController.luau)
- `shopRows`: `crateOdds` list built from `Baits.GetCrateOdds()` as "<Bait> x<amount> <pct>" — [HUDController.luau:1209-1217](src/client/Controllers/HUDController.luau)
- Rod Gacha Shrine subtitle: `` `Odds: {oddsText(gacha.RarityWeights)}\n…Epic+ guaranteed in {untilPity} pulls. Long-run Epic+ rate with pity: …per pull.` `` — [HUDController.luau:1227-1237](src/client/Controllers/HUDController.luau)
- Shrine buttons: "Odds" (Lagoon, opens `OddsModal.ShrineSheet(current pity)`), "1 Pull (price)", "10 Pulls (price)" — [HUDController.luau:1238-1264](src/client/Controllers/HUDController.luau)
- Bait Crate subtitle: `"Odds: " .. table.concat(crateOdds, " · ")`; buttons "Odds" (opens `OddsModal.CrateSheet`) and "Open (20k Gold)" — [HUDController.luau:1266-1290](src/client/Controllers/HUDController.luau)
- Shop footer: "Tap Odds for every outcome. Shrine and crate use Gold only." — [HUDController.luau:1322](src/client/Controllers/HUDController.luau)
- Bait Merchant card (Shop) has no odds: "Buy everyday bait by the bundle." + "Browse Baits" — [HUDController.luau:1291-1305](src/client/Controllers/HUDController.luau)
- Robux Store entry card text "Robux never buys Gold, Luck or odds." — [HUDController.luau:1306-1320](src/client/Controllers/HUDController.luau)

**Odds-adjacent prose (catch-rarity multipliers, no percentages)**
- Bait descriptions shown as the Baits-tab row subtitle (`subtitle = def.description`) and in the Merchant Special card — [HUDController.luau:956-966,876-878](src/client/Controllers/HUDController.luau): Glowing Firefly "Freshwater only. 2x Epic and Legendary odds.", Squid Ink "2x Bioluminescent odds", Mineral Geode "2x Golden odds…", Starlight Roe "Any water. 4x Mythic odds, minimum 1.5x weight…" — [Baits.luau:44,54,65,77,92,106,117](src/shared/Config/Baits.luau)
- Rods tab subtitle: "%.2fx Luck · %.2fx Weight · +%d%% Mutation · +N% Catch Bar (+N% ★ boost)" + description; progress label "+8% Luck & +4% Weight per ★" — [HUDController.luau:763-767,816-834](src/client/Controllers/HUDController.luau); rod description "doubled Golden mutation odds" — [Rods.luau:87](src/shared/Config/Rods.luau)
- Handbook (GuideModal) pages: "Starlight Roe works in ANY water with 4x Mythic odds!", "Storms double mutation odds…", "(Epic+ guaranteed within 40 pulls)" — [GuideModal.luau:56,87,96](src/client/UI/GuideModal.luau)
- NPC lines: "Mythic rods … bend the odds.", "Starlight Roe … 4x Mythic odds!" — [HubNpcController.luau:143,157](src/client/Controllers/HubNpcController.luau)
- Co-op storm toast "Rare+ and mutation odds up for …" — [SocialController.luau:221](src/client/Controllers/SocialController.luau)
- Weather chip note (mutation/Rare+ boosts) — [Weather.luau:115,146](src/shared/Config/Weather.luau)
- Index tab per-species rows show Best weight / Caught count / description, no catch odds — [HUDController.luau:1558-1588](src/client/Controllers/HUDController.luau); Mutation Index shows per-species *conditions* text, not chances — [ManagementPanel.luau:3047-3048](src/client/UI/ManagementPanel.luau)
- No `odds`/`chance` text in GachaRevealController (grep of src/client returned none) — grep result, this audit.

**Robux Store (StorePage)**
- Random items get an "Odds" button first (opens `OddsModal.BlessingSheet(name, pulls, pity)`) and append the line "Random item: tap Odds for every outcome and its chance before buying." — no inline percentages — [StorePage.luau:356-377](src/client/UI/StorePage.luau)
- Store footer: "Robux never buys Gold, Luck or better odds…" — [StorePage.luau:507](src/client/UI/StorePage.luau); Blessing descriptions "See Odds before buying." — [Monetization.luau:195,209](src/shared/Config/Monetization.luau)

**OddsModal (the existing pop-up)**
- Purpose stated in header: disclosure for every randomized purchase (Rod Shrine, Bait Crate, Shrine Blessings), every outcome with its chance, summing to 100%, "shown before purchase behind a labelled button", kept current via `Refresh()`; sheets come from the same config the server rolls with (`Rods.GetPullOdds`, `Baits.GetCrateOdds`) — [OddsModal.luau:1-13](src/client/UI/OddsModal.luau)
- Sheets: `ShrineSheet(pity)` "ROD SHRINE ODDS" (this pull + a "Pity pull (guaranteed Epic+)" section, pity notes, pity bar); `BlessingSheet(name, pulls, pity)`; `CrateSheet()` "BAIT CRATE ODDS" with a Total row and notes "No boosts apply: Luck, weather and live events never change these odds." / rounding note — [OddsModal.luau:58-59,64-152](src/client/UI/OddsModal.luau)
- Pity text inside the modal: "Epic+ guaranteed in N pulls (pity x/40)", long-run Epic+ rate, "Pity is shared by Gold pulls and Shrine Blessings, and resets on any Epic+." — [OddsModal.luau:80-91](src/client/UI/OddsModal.luau)
- Layout: overlay ZIndex 50 with backdrop-dismiss, `Kit.CoverTopInset`; window 0.5x0.74 desktop / 0.88x0.86 compact, max 480x520; Driftwood header rail, `Kit.CloseButton` (34 / 46 px), 2-line subtitle, scrolling table; rows show rarity stripe + pips + tier pill + % (rarity never by colour alone); a Shoal "PityMeter" card on top — [OddsModal.luau:179-475](src/client/UI/OddsModal.luau)
- Opened by: Shop "Odds" buttons — [HUDController.luau:1243,1276](src/client/Controllers/HUDController.luau); StorePage via `handlers.openOdds` — [HUDController.luau:3416-3418](src/client/Controllers/HUDController.luau); refreshed when state (pity) changes — [HUDController.luau:3498-3500](src/client/Controllers/HUDController.luau)
- Catch rarity weights exist as a shared function `Creatures.GetRarityWeights(ctx)` — [Creatures.luau:487](src/shared/Config/Creatures.luau)

### Inferences
- Removing the two inline `subtitle` odds strings leaves the Shop compliant with the project rule as long as the "Odds" button stays on the same card: OddsModal's own contract is "behind a labelled button" (OddsModal.luau:4). The pity line ("Epic+ guaranteed in N pulls") is progress, not odds; a plan must decide whether it stays inline (it is the one piece of Shrine status that changes per pull) or moves only to the modal's PityMeter.
- `oddsText` and `crateOdds` become dead code once the subtitles go; the footer at 1322 already points players to the Odds button.
- A "catch odds per bait" sheet is not built; if wanted it would be a new `OddsModal` sheet fed from `Creatures.GetRarityWeights` (base weights; Luck/weather/live events change the real catch odds, unlike crate/pull odds).
- The UI-redesign report recommended the opposite of the owner's new ask: odds as on-card rarity chips and a visible "Epic+ in 12" pity bar on the Shrine card — [reports/Reel It In UI redesign.md:172-180](reports/Reel%20It%20In%20UI%20redesign.md). The new plan should record that it supersedes that line.

### Gaps
- Roblox's paid-random-items policy text was not consulted (code audit only); whether a Gold-only gacha must show odds on the card versus behind a button is not established here. CLAUDE.md only says "disclose odds on every randomized purchase and give it a pity system".

## 3. How SidebarController builds the quest list

### Takeaway
The quest list is a server-built `snapshot.quests` array: at most one Guide step (while the 7-step chain runs) plus 3 Daily quests, rendered as row cards in ACTIVE QUESTS; only the guide row gets the "GUIDE n/7" prefix and its one-tap action button. On desktop the whole sidebar is open and the "-" button hides every list (including the guide row); on phones the boards are collapsed behind a "QUESTS (n) +" pill and a separate next-step card shows the guide step (or, after the guide, the top NEXT GOAL) with its action. So today only phones have an always-visible guide card; desktop has none outside the sidebar.

### Cited Findings
- Server view: one Guide entry `{kind="Guide", title, progress, goal, done=false, reward}` if `Quests.Guide[quests.step]` exists, then each daily `{kind="Daily", …, done}` — [QuestService.luau:188-218](src/server/Services/QuestService.luau); `Quests.DailyCount = 3` — [Quests.luau:44](src/shared/Config/Quests.luau); `snapshot.questResetIn` — [QuestService.luau:234](src/server/Services/QuestService.luau)
- Guide step specs (7): GO FISH (travel Freshwater), PLACE IT (Backpack), GO FISH (Fishing), MY POND, SELL, SHRINE, MY POND, each with a hint — [GoalTracker.luau:67-99](src/client/GoalTracker.luau); `GoalTracker.GuideStep(snapshot)` → `{index, count, quest, action, hint}` — [GoalTracker.luau:41-48,185-208](src/client/GoalTracker.luau)
- `renderQuests`: one `rowCard` per quest; guide row rim Brass when open, done rows sink toward Deep; title "GUIDE i/n - <title>" in RichText Brass for the guide; 10 px Kelp progress bar + "x/y" or "DONE"; "Reward: <reward>" line (reward in Sun) while not done; guide row adds a 30 px `GuideAction` RoleButton (Kelp, Sun for SELL) — [SidebarController.luau:255-358](src/client/Controllers/SidebarController.luau)
- Plays `QuestComplete` audio when a quest flips to done or the guide step advances — [SidebarController.luau:259-367](src/client/Controllers/SidebarController.luau)
- `openQuests` counts not-done quests, used in the phone pill text `QUESTS  (n)  +` / `CLOSE QUESTS  -` — [SidebarController.luau:226-229,269-271](src/client/Controllers/SidebarController.luau)
- Collapse logic `updateToggle()`: toggle visible only on compact; scroll visible unless compact & collapsed; desktop "-"/"+" button (22x22, in the ACTIVE QUESTS header) hides questList, bestPanel and goalsList (headers stay); nextCard visible only when compact and collapsed and a card exists; trophy only on compact — [SidebarController.luau:226-253,672-681,802-806](src/client/Controllers/SidebarController.luau)
- Phone controls: QUESTS toggle 156x46 Lagoon; trophy 46x46 at x=164 — [SidebarController.luau:642-653,711-726](src/client/Controllers/SidebarController.luau)
- Phone next-step card at y=52, Abyss + Brass trim, title (RichText), Mist detail, full-width 46 px action button; content in an inner frame because `Kit.Trim` corner plates broke the list layout — [SidebarController.luau:728-786](src/client/Controllers/SidebarController.luau); [reports/ui-before/README.md:81](reports/ui-before/README.md)
- `renderNextCard`: shows "GUIDE i/n - <title>" + step hint + step action while the guide runs, else "NEXT GOAL - <title>" + detail + action of `Goals()[1]`, else hidden — [SidebarController.luau:601-620](src/client/Controllers/SidebarController.luau)
- NEXT GOALS panel ("closest first"): `GoalTracker.Goals` returns `{}` until the guide is complete, then up to 2 goals (Medium: next Gold purchase with Gold-to-go + ETA; Long: nearest Index milestone), sorted by progress; rows rebuilt only when the goal-id signature changes, text refreshed each second — [GoalTracker.luau:404-426,389-401](src/client/GoalTracker.luau); [SidebarController.luau:461-599,688-692,827-836](src/client/Controllers/SidebarController.luau)
- SERVER BEST CATCHES: top-5 rows (42 px) with medal #1-#3, player name, species name in rarity colour + pips, weight; own row tinted Lagoon; hidden when empty; fed by `Net.Event("BestCatches")` and an initial `GetBestCatches` invoke — [SidebarController.luau:371-459,683-686,837-843](src/client/Controllers/SidebarController.luau)
- Data feeds: `ClientState.OnState` → renderQuests/renderGoals/renderNextCard/refreshReset; actions and leaderboard opening come through `SidebarController.SetHandlers({runAction, openLeaderboard})`, wired by the client bootstrap to `HUDController.RunAction` (inferred from the comment) — [SidebarController.luau:814-826](src/client/Controllers/SidebarController.luau); [HUDController.luau:1772](src/client/Controllers/HUDController.luau)

### Inferences
- For the owner's ask, the existing phone next-step card is already the "always-visible guide card"; the plan can extend it to desktop (drop the `compact and` condition at SidebarController.luau:248) and turn ACTIVE QUESTS + BEST CATCHES + NEXT GOALS into a pop-up opened from the QUESTS pill on both layouts.
- After the guide chain ends, the next-step card switches to the top NEXT GOAL; the owner only asked that the guide mission stay visible, so whether a post-guide NEXT GOAL card stays on screen is a decision for the plan (the redesign report's "One NEXT GOAL chip" says yes — [reports/Reel It In UI redesign.md:132-140](reports/Reel%20It%20In%20UI%20redesign.md)).
- The guide row also lives inside ACTIVE QUESTS today; if the list moves to a pop-up, the guide row would be duplicated in the card and the pop-up (acceptable, or filtered out).
- A Quests pop-up built inside the Sidebar ScreenGui (DisplayOrder 5) would draw under the HUD (10) dock and Gold card; OddsModal/GuideModal/SettingsModal avoid this by living in the HUD gui at ZIndex 50+.
- Phone geometry: at the 0.72 floor an iPhone 7 (374 px tall) is ~519 design px tall; the column ends ~355 design px down, while the thumbstick keeps 190 design px free at the bottom-left (329 down), so a tall next-step card could reach the thumbstick zone (arithmetic from the constants, not measured).

### Gaps
- Not verified at runtime which quest rewards strings look like (`rewardText` not read).

## 4. Modal / pop-up infrastructure to reuse

### Takeaway
There is no shared `Kit.Modal`; three modals (GuideModal, SettingsModal, OddsModal) each copy the same overlay + window + Driftwood header + `Kit.CloseButton` pattern and carry identical file-local `paintBody`/`paintSign` helpers. `Kit.CoverTopInset` and `Kit.CloseButton` are the shared pieces. LeaderboardController builds a fourth modal with the same two Kit helpers.

### Cited Findings
- Duplicated helpers: `paintBody` (Corner L, Abyss→Shoal gradient, Brass Trim) and `paintSign` (Driftwood gradient, Brass rim, Gloss) in GuideModal.luau:113,120; SettingsModal.luau:37,44; OddsModal.luau:161-173, each with the comment "file-local until Kit grows a Kit.Modal" — [OddsModal.luau:154-173](src/client/UI/OddsModal.luau); [GuideModal.luau:108-125](src/client/UI/GuideModal.luau); [SettingsModal.luau:32-48](src/client/UI/SettingsModal.luau)
- Shared `OVERLAY_TRANSPARENCY = 0.42` in all three — [GuideModal.luau:39](src/client/UI/GuideModal.luau); [SettingsModal.luau:28](src/client/UI/SettingsModal.luau); [OddsModal.luau:60](src/client/UI/OddsModal.luau)
- Window sizes: Guide 0.76x0.74 desktop / 0.88x0.84 compact, max 560x446; Settings 0.70x0.76 / 0.86x0.84, max 500x480; Odds 0.5x0.74 / 0.88x0.86, max 480x520 — [GuideModal.luau:179-186](src/client/UI/GuideModal.luau); [SettingsModal.luau:82-89](src/client/UI/SettingsModal.luau); [OddsModal.luau:208-216](src/client/UI/OddsModal.luau)
- Handle API pattern: `Create(parentGui) -> {Open, Refresh?, Close, IsOpen}` — [OddsModal.luau:46-53,486-502](src/client/UI/OddsModal.luau); GuideModal/SettingsModal export `Handle` — [GuideModal.luau:20,146](src/client/UI/GuideModal.luau); [SettingsModal.luau:17,51](src/client/UI/SettingsModal.luau)
- `Kit.CoverTopInset(frame)`: stretches a backdrop over the top-bar inset and pads content, re-measured on show / TopbarInset / scale change — [Kit.luau:351-391](src/client/UI/Kit.luau); used by OddsModal:193, GuideModal:164, SettingsModal:67, LeaderboardController:410 (grep)
- `Kit.CloseButton(props, size)` — [Kit.luau:622](src/client/UI/Kit.luau); used by OddsModal:246, GuideModal:238, SettingsModal:124, ManagementPanel:864, LeaderboardController:458 (grep)
- HUD toggles modals from buttons (`guideModal.IsOpen()` / `Close()`), e.g. "?" button and Settings tile — [HUDController.luau:2567-2573,3371-3377](src/client/Controllers/HUDController.luau)

### Inferences
- A Quests pop-up would be the fourth copy of the shell; it is a natural moment to lift `paintBody`/`paintSign`/overlay into a `Kit.Modal` (or a `UI/Modal.luau`) and migrate the three existing modals.

### Gaps
- LeaderboardController's modal internals were not read beyond the two Kit calls.

## 5. Policy and design constraints that touch this work

### Takeaway
CLAUDE.md requires odds disclosure plus pity on every randomized purchase, a complete free experience with no fake urgency, phones-first layout (nothing bottom-left/bottom-right on compact, 46 px buttons, secondary panels collapsed behind a toggle), and rarity never by colour alone. OddsModal already satisfies "every outcome, sums to 100%, behind a labelled button, live pity".

### Cited Findings
- Economy Designer rule: "disclose odds on every randomized purchase and give it a pity system" — [CLAUDE.md](CLAUDE.md) ("Rules adopted from them")
- Experience Designer rule: "the free experience must be complete; no fake urgency; paid items are clearly distinguished from earned ones" — [CLAUDE.md](CLAUDE.md)
- Phones first: layouts authored for 820 px, `Kit.AutoScale`; on compact "nothing in the bottom-left (thumbstick) or bottom-right (jump) corners, buttons at least `Kit.Compact.ButtonHeight` tall, secondary panels collapsed behind a toggle"; check every new screen on the smallest phone preset with `rbx-device-simulator-lua` — [CLAUDE.md](CLAUDE.md) ("Client-side visual interpolation"); constants 46 px / 190 px clearances — [Kit.luau:400-407](src/client/UI/Kit.luau)
- UI built in code under src/client, no Studio-authored ScreenGuis — [CLAUDE.md](CLAUDE.md)
- Rarity colours deviation: "every rarity also shows its name and a pip count (1-6)… Colour never carries rarity alone" — [CLAUDE.md](CLAUDE.md) (GDD deviations, "Rarity colours"); OddsModal rows follow it (stripe + pips + tier pill) — [OddsModal.luau:375-406](src/client/UI/OddsModal.luau)
- Monetization rule in config/UI text: Robux never buys Gold, Luck or odds — [HUDController.luau:1310](src/client/Controllers/HUDController.luau); [StorePage.luau:507](src/client/UI/StorePage.luau)
- Redesign plan principle "HUD: four always-on things, everything else one tap away" (Gold card, CAST, one NEXT GOAL chip, weather chip) — [reports/Reel It In UI redesign.md:132-140](reports/Reel%20It%20In%20UI%20redesign.md)
- Verification bar: rojo/luau-lsp/selene/stylua/sims, then a Studio playtest with screenshots; known gaps not yet re-verified after the redesign: Odds and Settings modals after the close-button swap — [reports/ui-before/README.md:99](reports/ui-before/README.md)

### Inferences
- Moving quests behind a pop-up is consistent with "secondary panels collapsed behind a toggle" (already true on phones); the desktop change is the new part.
- The desktop "-" collapse button is 22x22 (desktop-only, so the 46 px rule does not apply), but a QUESTS button shared by both layouts should be 46 px on compact.

### Gaps
- None beyond the policy-text gap noted in section 2.
