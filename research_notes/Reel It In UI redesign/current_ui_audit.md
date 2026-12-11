# Reel It In: audit of the current UI and visual presentation

Scope: a read-only codebase audit of `D:/CODE/reel-it-in` (branch `chore/creator-hub-catalog`, 2026-12-11). Sources are repo files cited as `path:line`; paths are relative to the repo root. Counts come from grep over `src/client` and were run during this audit. Studio was not run, so nothing here was checked against a live render.

## 1. What is the current theme (palette, fonts, radii, strokes, gradients, spacing, text sizes, tokens)?

### Takeaway
The theme is a dark navy and steel "nautical riveted iron" look with brass/gold accents, set by 14 Color3 tokens in `Kit.Theme` and 3 fonts. Most colour lives outside the tokens: 782 of 802 Color3 constructors in `src/client` are hard-coded outside Kit. Radii, text sizes and stroke widths are ad hoc literals, with no spacing or typography scale.

### Cited Findings
- **Theme tokens** (`src/client/UI/Kit.luau:9-24`). Reference counts are `Theme.X`/`theme.X` across `src/client`:

  | Token | RGB | Note | Refs |
  | :--- | :--- | :--- | :--- |
  | Panel | (20,29,43) | #141D2B "deep navy-slate" | 8 |
  | PanelLight | (74,90,112) | | 10 |
  | PanelDark | (12,18,28) | the universal dark stroke/ink | 74 |
  | Stroke | (108,122,140) | | 3 |
  | Brass | (229,175,69) | #E5AF45 | 50 |
  | Wood | (158,102,48) | | **0, never used** |
  | Steel | (74,90,112) | duplicate of PanelLight | 14 |
  | Text | (255,250,238) | | 17 |
  | SubText | (196,206,218) | | 12 |
  | Gold | (255,208,68) | | 89 |
  | Good | (46,196,77) | | 33 |
  | Bad | (240,84,78) | | 2 |
  | Accent | (46,124,246) | royal blue | 15 |
  | Danger | (217,59,50) | | 6 |

  Total theme references: about 333. — `src/client/UI/Kit.luau:9-24`
- **Fonts** (`src/client/UI/Kit.luau:26-28`): `Kit.Font = BuilderSansBold`, `Kit.FontHeavy = FredokaOne` (headings, buttons, numbers) and `Kit.FontBody = BuilderSansMedium`. World BillboardGuis bypass Kit and use `Enum.Font.GothamBold`/`GothamBlack` 10 times: `FishingVisualController.luau:457`, `HoldVisualController.luau:228,256`, `HubNpcController.luau:456,469,520`, `PondVisualController.luau:193,522,535,547`.
- **Hard-coded colour count.** `Color3.fromRGB/new/fromHex/fromHSV` appears 802 times in `src/client`, 20 of them in Kit. By file: ManagementPanel 139, HUDController 118, ReelController 78, SettingsModal 49, GuideModal 44, SidebarController 40, WaterfallVisual 34, HubNpc 33, GachaReveal 29, PondVisual 18, CreatureModel 15, FishingVisual 15, Leaderboard 14, Effects 13, HoldVisual 11. `fromHex` accounts for 28 of the 802. Modules also define private palettes:
  - ManagementPanel: `woodDark` (64,38,22), `metal` (92,108,128), `cream` (255,240,194), `subtitleColor` #DCE6F2, `emptyWellBg` #0E1624 and others (`src/client/UI/ManagementPanel.luau:141-153`).
  - SidebarController: `SKY/GOLD/GOOD_TOP/BOT` pairs and medal gradients (`src/client/Controllers/SidebarController.luau:52-67`).
  - ReelController: a second `brass` (205,158,80), different from `Theme.Brass` (229,175,69), plus its own `dark` (19,25,37) (`src/client/Controllers/ReelController.luau:1185-1188`).
- **Gradients are the main surface treatment.** `Kit.Gradient` sets the background to white and applies a 90° two-stop `UIGradient` (`src/client/UI/Kit.luau:130-137`). It is called 97 times, and almost every panel and button is a top-to-bottom gradient, for example the gold card (146,102,42)→(48,34,24) at `HUDController.luau:2206`. Raw `UIGradient` appears 27 more times, for multi-stop bars such as `ReelController.luau:88-110`.
- **Strokes.** `Kit.Stroke` defaults to `Theme.Stroke` at 2 px with Border mode (`Kit.luau:73-80`) and is called 138 times. Widths range from 1 to 3 px with no scale. `Kit.TextStroke` gives text a Contextual outline, default (14,19,28) at 1.4 (`Kit.luau:82-99`), and is called 82 times.
- **Corner radii** (`Kit.Corner`, 181 calls, all pixel literals). 16 distinct values from 0 to 18: 8 px ×33, 6 ×27, 5 ×19, 4 ×17, 10 ×16, 2 ×14, 7 ×11, 12 ×9, 9 ×7, 11 ×7, 1 ×7, 3/14/15 ×3 each, 18 and 0 ×1. `Kit.Panel` uses 10 (`Kit.luau:251-256`) and `Kit.Button` uses 8 (`Kit.luau:280`).
- **Text sizes.** Literal `TextSize = N` has 20 distinct values from 8 to 64: 13 ×27, 14 ×19, 11 ×13, 12 ×9, 15 ×8, 10 ×5, 16 ×5, plus 9, 17, 18, 19, 20, 22, 26, 27, 30, 32, 64. About 30 more are `if compact then A else B` pairs, such as the cast button at 27/36 (`HUDController.luau:2805`). Kit defaults: Label 16 (`Kit.luau:264`), Button 14 (`Kit.luau:278`).
- **Spacing.** `Kit.Padding` (34 calls) and `Kit.List` (40 calls) take pixel literals. Common values are pads of 4, 6, 7, 10 and 12, and gaps of 5, 6, 8 and 10 (e.g. `HUDController.luau:2450-2451`, `ManagementPanel.luau:616-617`). Right-stack layout constants are `rightMargin` 20/12, `rightWidth` 226/204 and `stackGap` 10/8 (`HUDController.luau:2193-2196`).
- **Decorative helpers.** `Kit.Gloss` is a white overlay at 0.86 transparency on the top 46% (`Kit.luau:140-153`, 40 calls). `Kit.Trim` adds a brass edge stroke of 2.5 plus four 9×9 corner plates, each with a 3×3 rivet (`Kit.luau:213-248`, 24 calls).

### Inferences
- In practice the "theme" is a style convention, not a token system. A palette change would mean editing hundreds of call sites, because about 70% of colour decisions (782 literals against about 333 token references) bypass `Kit.Theme`.
- The `Wood` token is unused, yet wood colours are hard-coded in at least ManagementPanel, ReelController and GachaReveal (`GachaRevealController.luau:170-177`). The design intent and the tokens have drifted apart.

### Gaps
- `GuideModal.luau` and `SettingsModal.luau` (93 hard-coded colours between them) were counted but not read line by line.

## 2. Which reusable UI builders exist in Kit, what button states exist, and is there motion or sound?

### Takeaway
Kit is a thin, low-level kit: Corner, Stroke, TextStroke, Padding, List, Frame, Gradient, Gloss, Trim, Panel, Label, Button, ActionButton, ScreenGui and AutoScale. It has no card, tab, toast, progress-bar, icon or modal builders; each screen rebuilds those itself. Buttons get hover and press scale tweens plus hover and click sounds. Disabled styling is hand-rolled per screen.

### Cited Findings
- **Builder list and usage** (`src/client/UI/Kit.luau:66-390`). Counts across `src/client`: Frame 207, Corner 181, Stroke 138, Label 112, Gradient 97, TextStroke 82, Gloss 40, List 40, Button 35, Padding 34, IsCompact 25, Trim 24, HoverScale 24, ActionButton 11, AutoScale 9, Panel 8, ScreenGui 8.
- **`Kit.Button`** (`Kit.luau:271-292`): `AutoButtonColor = true`, Accent background, corner 8. It plays the `UiHover` sound on MouseEnter (mouse only) and `UiClick` on Activated, through a handler that HUDController registers (`HUDController.luau:3145`). The handler is mapped to sound assets in `src/shared/Config/Audio.luau`.
- **`Kit.HoverScale`** (`Kit.luau:156-210`): UIScale tween to 1.04 on hover (0.12 s Quad), 0.96 on press (0.08 s), and reset when `Interactable` becomes false.
- **`Kit.ActionButton`** (`Kit.luau:370-390`): a FredokaOne button with a gradient from `base` to `base:Lerp(PanelDark, 0.45)`, a lightened rim stroke and a text stroke. It is at least `Kit.Compact.ButtonHeight` tall on compact screens.
- **Disabled state is per screen.**
  - ManagementPanel's `createActionButton` uses a grey gradient (54,62,74)→(32,38,48), stroke (72,82,96) and text (154,164,178), with no gloss or hover scale (`src/client/UI/ManagementPanel.luau:1509-1536`).
  - Bulk sell repeats the same greys inline (`ManagementPanel.luau:235-259`).
  - The cast button's "REELING" state swaps in `Theme.PanelLight` and disables its gradient (`HUDController.luau:2841-2847`).
- **Hand-built components outside Kit:**
  - **Toast:** a label with corner 8, a 2 px coloured stroke and a 3.5 s fade (`HUDController.luau:195-221`).
  - **Pill:** `ManagementPanel.luau:1410-1460`.
  - **Progress bar:** 18 px, corner 5, gradient fill, no animation (`ManagementPanel.luau:1462-1500`).
  - **Card:** `ManagementPanel.luau:1561-1681`.
  - **Badges:** `ManagementPanel.luau:1297-1322`, `HUDController.luau:2956-2977`.
  - **Tab strip:** `ManagementPanel.luau:588-601`.
  - **Ribbon banner and brass brackets:** `ReelController.luau:1087-1180`.
  - **Spectacle banner:** `src/client/UI/SpectacleBanner.luau`.
- **Motion exists.** `TweenService` appears 87 times. Examples:
  - Panel pop-in with Back easing over 0.22 s (`ManagementPanel.luau:155`).
  - Gold label pop and rate-bar fill tweens (`HUDController.luau:158-159`).
  - Catch card slide with Back easing over 0.38 s (`ReelController.luau:69`).
  - Spectacle banner enter, exit, shimmer and glow tweens (`SpectacleBanner.luau:34-38`).
  - UI confetti on the daily claim (`HUDController.luau:1950`).
  - Confetti and PERFECT/SNAP stamps (`ReelController.luau:315-366, 597`).
  - A full gacha sequence: crystal shake, tier tease, burst rings, god-rays and card flips (`GachaRevealController.luau:93-209, 587-680`).
- **Gacha audio.** The header comment says "There are no audio assets yet, so this deliberately does nothing" (`GachaRevealController.luau:363-368`). The function below it now forwards to `AudioController.Play(Audio.GachaSoundMap[name] or name)` (`GachaRevealController.luau:369-372`), so the comment is stale.
- **Reduced motion.** There is a `reducedMotion` setting (`src/client/ClientSettings.luau:16,45`), and the camera honours it (`ReelController.luau:498` comment; `CameraController.luau`). Kit's HoverScale does not check it (`Kit.luau:156-210`).

### Inferences
- The juice is real but scattered: each screen has its own tween timings and easing. There is no shared motion token set beyond Kit's two hover/press tweens.
- A redesign that wants consistent components (card, pill, progress bar, tab, modal shell, icon button) would mostly be extracting what ManagementPanel already builds privately into Kit.

### Gaps
- I did not trace every TweenInfo, so the count of distinct easing and duration combinations is unknown.

## 3. How is each screen laid out, what colours, how is rarity shown, what is missing?

### Takeaway
There are about 20 distinct surfaces:
- **ManagementPanel tabs (9):** Backpack, Rods, Baits, Pond, Index, Shop, Travel, Tide, Store.
- **Modals (4):** Guide, Settings, Odds, Leaderboard.
- **Overlays (6):** reel meter, catch card, gacha reveal, spectacle banner, social opt-in card, cast-help prompt.
- **Persistent HUD regions (3):** weather banner, right stack, and the nav tray with cast button.

Rarity is shown almost only through colour: stroke and accent-bar tints, title lerps and pills. There are no rarity frames, icons or backgrounds.

### Cited Findings
**HUD (HUDController.build, `src/client/Controllers/HUDController.luau:2189-3104`).** One ScreenGui "HUD" at DisplayOrder 10 with AutoScale (`:2190-2191`). Elements:
- **Top right, gold card:**
  - 226×68 px (204 compact), brown gradient (146,102,42)→(48,34,24), Trim and Gloss. "GOLD" tag in (255,226,132).
  - Value in FredokaOne 27 `Theme.Gold`, stroke (46,26,8).
  - A 20 px income bar with a teal→green gradient (28,168,196)→(42,198,132) and a "+x/s" label (`:2199-2302`).
- **Under the gold card, utility row:**
  - DAILY pill: steel gradient (66,82,104)→(28,38,54), brass stroke, gold glow when claimable.
  - "?" Guide button: blue gradient (62,140,206)→(26,62,108) (`:2304-2403`).
- **Buff pill:** green text (112,236,168) (`:2405-2428`).
- **TELEPORT panel:** steel; 5 gradient buttons in hard-coded destination colours (My Pond (217,155,46), Hub (184,120,58), Freshwater (46,150,230), Abyss (90,70,200), Hot Springs from `Biomes`). It collapses to a "TELEPORT +" toggle on compact (`:2430-2566`).
- **Top centre, weather banner:**
  - 300×56 steel panel with Trim and an interior gradient per weather. Clear (86,174,238)→(168,218,248), Rain (54,82,118)→(26,40,64), Storm (36,48,72)→(16,23,38) (`:161-166`).
  - Weather glyph is an emoji label (☀️/🌧️/⛈️, `:168-172`).
  - Wings: "⚠" in a brass wing and "🚨" in a red wing (`:2580-2631`). Timer chip and forecast chip (`:2685-2721`).
  - Toasts stack under it, 420 px wide at y=146 (`:2723-2731`).
- **Bottom left, CAST button:**
  - 244×68, or 172×52 on compact, moved to the right above the jump button (`:2736-2746`).
  - Green gradient (96,232,92)→(22,146,56), gold Trim, gold "braid" bars top and bottom, inner rim (174,255,186).
  - Title "[E] CAST" in FredokaOne 36. Sub-label shows rod and bait.
  - States: Waiting = orange "CANCEL"; Biting = grey "REELING" (`:2747-2865`).
- **Bottom centre, nav tray:**
  - 6 tiles (Backpack, Rods, Baits, Pond, Index, Shop), 74 px wide (52 compact), tray 92 px tall (68 compact) (`:2867-2880`).
  - Each tile is a gradient from its own colour (`:2894-2901`), with procedural DockArt (`:2933-2941`) and a FredokaOne 11 label.
  - Active tab = gold 3 px rim (`:2927-2931`). Count badges on Backpack/Pond/Index (`:2956-2977`).
- **Bottom right, Settings dock tile:** same style as the tray. On compact it sits right of the tray (`:2987-3055`).

**ManagementPanel (`src/client/UI/ManagementPanel.luau`)** is one shared window for every tab.
- **Shell:**
  - Size 0.82×0.70 of the screen (0.92×0.84 compact), capped at 664×520 (`:274-287`).
  - Steel gradient (56,68,86)→(26,33,44) with brass Trim, and an inset well (`:291-304`).
- **Header:**
  - Wood "HeaderRail", angled ribbon wings with swallowtail steps, grain strips and fold shadows.
  - A "CarvedSign" plaque with 4 grain strips, an inner rope border, and rope posts with knots and 4 twisted strands per side.
  - About 40 Frames, all procedural (`:306-509`). Title in FredokaOne 26 cream.
  - Gold "★ EQUIP BEST", a count chip, and a red gradient close button showing the letter "X" (`:511-585`).
- **Body:**
  - Quick-tab strip with 7 tabs, Backpack…Tide (`:157-165, 588-601`).
  - A ScrollingFrame list with a brass scrollbar (`:603-617`).
  - Backpack only: featured inspector card, a search/sort/filter bar with gold-active control pills (`:193-203`), and a grid of fish slots (`:619-669`).
- **Row card** (`makeCard`, `:1561-1681`):
  - Gradient from Panel lerped 16% toward the row colour, down to (16,22,34). Stroke is metal lerped 62% toward the row colour.
  - 3 px left accent bar in the row colour.
  - Optional gold "highlight" ribbon. "Gold cards" get a brown gradient and a gold stroke.
  - 60 px thumbnail (76 px on Shop). Title in FredokaOne 17, lerped 45% to white. Pills strip, progress bar, subtitle in FontBody 13 (`:1646-1655`).
  - Buttons from `createActionButton`, 32 px tall (46 compact).
- **Thumbnails** (`:1324-1383`):
  - A housing panel with a 3D `ModelPreview` ViewportFrame or a `PlacePreview`.
  - Without art, an ASCII glyph from `GLYPHS` (Pond "~", Hub "H", Saltwater "O", Crate "#", Merchant "M", Shrine "★"; `:1286-1294`).
  - Undiscovered species show a grey "?" (`:1336-1345`).
- **Fish slot** (Backpack grid, `:1935-2034`): gradient from navy lerped 22% toward the rarity colour, down to dark. Rarity stroke 1.8 px, weight tag at 11 px, badge, and a "LOCK" text badge.

**StorePage, TidePage, OddsModal.**
- StorePage and TidePage render as ManagementPanel rows, not custom layouts (`src/client/UI/StorePage.luau:2-3`, `src/client/UI/TidePage.luau:11-12`).
  - StorePage uses `ROBUX_COLOR` (0,176,111) for Robux buttons (`StorePage.luau:61`) and Steel/Good pills for COMING SOON/OWNED/MEMBER (`:257-298`).
  - TidePage uses `PEARL_COLOR` (132,222,236) and `LOCKED_COLOR` (96,110,130) (`TidePage.luau:38-39`).
- OddsModal is a full-screen backdrop plus a centred steel gradient (54,66,86)→(22,30,42) sheet with a text list (`src/client/UI/OddsModal.luau:146-209`).

**Shop tab:** rows come from `shopRows`. Odds are a text subtitle joined with " · " (`HUDController.luau:1101-1160`). Merchant deals get a "★ x% OFF DEAL" highlight ribbon (`:771-777`).

**Fish Index:**
- `indexRows` gives a header progress row ("x / y Species Discovered · +z% Permanent Luck", `HUDController.luau:1337`) and milestone rows with a "★ Claim Reward" button, a "★ READY!" highlight and "CLAIMED ✓" (`:1393-1418`).
- Species rows show stats plus the description. Undiscovered rows are silhouettes (`:1466-1477`).
- The Mutation Index grid: rows 34 px, chips 40 px wide, name column 128, with medals and season colours (150,236,190) / (150,160,178) (`ManagementPanel.luau:2223-2350`).

**ModelPreview (`src/client/UI/ModelPreview.luau`):**
- ViewportFrame with a transparent background, Ambient (190,190,200), LightColor (255,250,240), a fixed light direction and spin at 50°/s (`:40, 111-131`).
- It is used in Backpack, Index, Rods, Baits, the catch card and gacha (header comment `:2-10`).

**ReelController (`src/client/Controllers/ReelController.luau`):**
- **Reel meter:**
  - 520×144 (356×118 compact) at screen (0.5, 0.78), steel gradient (48,60,78)→(17,23,35) with steel Trim, and a ribbon title banner (`:1207-1230`).
  - Progress bar with a procedural fish icon and J-hook made of Frames (`:1237-1305`). Healthy gradient is cyan-white (238,253,255)→(58,178,224); low gradient is red (`:88-98`).
  - Tension track gradient #2E141A/#0D1420. Catch zone green #52FF88→#1ED65A inside, #26D45C→#138A38 outside (`:100-112`).
  - "PERFECT" pip and combo label in (150,232,255) (`:1339-1354`).
- **Catch card:**
  - 356×348 (278×246 compact), docked right at (1,-22, 0.5) (`:1517-1527`).
  - Steel gradient with brass Trim and corner brackets, a ribbon banner and a spinning specimen ViewportFrame with a rarity glow.
  - Banner text: "YOU CAUGHT A NEW CREATURE!", "★ COLOSSAL CATCH! ★", "★ PERFECT CATCH! ★" (`:417-423`).
  - Rarity tag, name, details, income line, and a KEEP / "SELL FOR Ng" pair (`:426-463`).
  - The background tint uses the rarity colour lerped 55% toward grey (`:453-455`). Epic+ get a breathing glow (`:542-551`).

**GachaRevealController (`src/client/Controllers/GachaRevealController.luau`):**
- Full-screen dim (3,7,16) (`:68`).
- Single pull: a sealed "?" crystal that shakes and climbs rarity tiers, then a burst with rings, rays and blocky confetti, god-rays for Legendary+, and a big riveted brass card with 3D preview, stars and a 4-stat bar (`:794-957`).
- Multi pull: a grid with flips and a summary header such as "ROD GACHA SHRINE · N PULLS" and "BEST PULL · name · RARITY" (`:1549, 1630`).
- Crate: wood planks (176,122,68)/(106,66,34) (`:168-177`).
- Rays are built from rotated Frames, "without image assets" (`:480-546`). Intensity is per rarity: Common 2.5 s up to Mythic 5.0 s total (`:206-209`).

**SidebarController (`src/client/Controllers/SidebarController.luau`):**
- Top-left column, 282 px wide (`:45`): steel gradient panels (76,90,110)→(36,44,58) (`:136`), a header gradient (`:157`), row background #101622 (`:52`).
- The guide row is tinted (134,104,46) (`:257`). There is a NEXT GOALS block.
- Server best catches have medal gradients gold, silver and bronze (`:65-67`).
- The leaderboard button header uses the emoji "🏆 ALL-TIME LEADERBOARDS" (`:704, 720`).
- On phones the boards collapse behind a QUESTS toggle and a next-step card (`:9-11, 628-745`).

**LeaderboardController** (`src/client/Controllers/LeaderboardController.luau:1-7, 163-206`): tabbed panel with rows; rank chip 40 px wide, value column 110 px; the player's own row is highlighted.

**LiveEventController** (`src/client/Controllers/LiveEventController.luau:1-7, 100-219`): a non-interactive chip under the forecast. Brown gradient (196,132,34)→(92,52,18) when active, steel stroke otherwise. Text such as "★ Winter Storm Weekend · 1d 4h left".

**SocialController** (`src/client/Controllers/SocialController.luau:1-12, 51-90, 319-336`): status pills under the forecast in `PanelDark`; storm colour (150,176,255), ride-along colour (120,232,170); an opt-in card centred in `Theme.Panel` with a Gold title.

**SpectacleBanner** (`src/client/UI/SpectacleBanner.luau:2-4, 34-38`): top-centre brass/navy banner for rare catches, queued to a maximum of 4. HUD calls it with "★ RARITY CATCH! ★" and also fires a world `Effects.Skybeam` (`HUDController.luau:223-246`).

### Inferences
- Rarity only reaches the player as a tint that is lerped heavily toward navy or grey: 16% in cards, 22% in slots, 55% toward grey on the catch card. So Common, Uncommon and Rare cards look almost the same dark slab. Only the 1.8-2 px stroke and 3 px accent bar carry the hue.
- Everything inside the panel is a list of uniform dark row cards. Shop, Store, Tide, Travel, Pond, Rods and Baits all share `makeCard`, so the tabs have no distinct visual identity.
- The best-crafted surfaces are the gacha reveal and catch card. Their energy is not carried into the everyday panel.

### Gaps
- GuideModal (620 lines), SettingsModal (677 lines), HubNpcController billboards and WaypointController were not audited in detail.
- No screenshot exists to confirm the exact on-screen result. All of the above is inferred from code.

## 4. How is the compact (phone) layout handled, and what constraints must a redesign keep?

### Takeaway
Layouts are authored at 820 px of height and scaled by `Kit.AutoScale`. Compact mode, meaning touch-only or a viewport under 520 px tall, raises the scale floor to 0.72 and makes controllers use a sparser layout that keeps 190 design px clear in each bottom corner. These are hard project rules.

### Cited Findings
- **`Kit.Compact`** (`src/client/UI/Kit.luau:311-318`): `MaxViewportHeight = 520`, `MinPlausibleHeight = 100`, `MinScale = 0.72`, `ThumbstickClearance = 190`, `JumpClearance = 190`, `ButtonHeight = 46`.
- **`Kit.IsCompact()`** returns true for touch without a keyboard, or for a known viewport under 520 tall (`Kit.luau:320-328`).
- **`Kit.AutoScale`** computes scale = clamp(min(Y/820, X/1180), 0.5 or 0.72 on compact, 1.15), snapped to 0.05 steps; anything within ±0.05 of 1 becomes 1 (`Kit.luau:330-352`). It is used by 9 ScreenGuis.
- **Compact switches in the HUD:**
  - Cast button moves to the bottom right above the jump area (`HUDController.luau:2734-2746`).
  - Teleport collapses behind a toggle (`:2453-2487`).
  - Tray tiles shrink to 52 px (`:2868-2878`). Settings dock moves beside the tray (`:2990-2998`).
  - Text sizes drop by 1-9 px via `if compact` pairs.
- **ManagementPanel on compact:** 0.92×0.84 of the screen, featured card 100 px, controls 84 px (`ManagementPanel.luau:270-278`). Row buttons use `Kit.Compact.ButtonHeight` (`:1565`).
- **Project rules** (`CLAUDE.md` "Phones first"):
  - Layouts authored for an 820 px tall viewport.
  - Nothing in the bottom-left (thumbstick) or bottom-right (jump) corners.
  - Buttons at least `Kit.Compact.ButtonHeight` tall.
  - Secondary panels collapsed behind a toggle.
  - Every new screen checked on the smallest phone preset with the `rbx-device-simulator-lua` skill.
  - `StarterGui.ScreenOrientation = LandscapeSensor` (HUD is landscape-only).
  - UI is built in code under `src/client`, with no Studio-authored ScreenGuis.
- **ScreenGui defaults:** `IgnoreGuiInset = false` and `ZIndexBehavior.Sibling` (`Kit.luau:294-302`). This differs from the reference spec, which says `IgnoreGuiInset = True` (`reference/HUD design assets (dont do panel 5).jpeg`, top-left panel).

### Inferences
- Any new art (9-slice frames, icon images) has to read at a scale of 0.72, which is roughly a 34 px dock icon on phones. Detailed painted icons need to be legible at that size.
- With 6 tray tiles and a separate settings dock, the bottom centre is already full on phones. A redesign that adds a Travel tile, as the reference does, must drop or merge one.

### Gaps
- No device-simulator capture of the current compact layout exists in the repo.

## 5. Are images, icons, emoji or 9-slice used?

### Takeaway
The UI uses almost no images. There is one ImageLabel in the whole client (a Roblox avatar headshot on pond markers), no ImageButtons, no uploaded UI image assets and no 9-slice. Every icon is built from coloured Frames, an emoji, a Unicode glyph, an ASCII letter or a 3D ViewportFrame.

### Cited Findings
- **The only ImageLabel** is `PondVisualController.luau:503-511`, using `rbxthumb://type=AvatarHeadShot`. There are 0 `ImageButton`, 0 `SliceCenter` and 0 `CanvasGroup` instances in `src/client` (grep count).
- **Assets.** The only `rbxasset` textures are the built-in particle textures `sparkles_main.dds` and `smoke_main.dds` (`CreatureModel.luau:40-41`, `Effects.luau:20-21`, `WaterfallVisualController.luau:67-68`). Every `rbxassetid` in `src/shared` is audio (`src/shared/Config/Audio.luau:94-349`).
- **DockArt** draws the 7 dock icons (Backpack, Rods, Baits, Pond, Index, Shop, Settings, plus an unused Travel) from rotated and gradient Frames in a 48×48 virtual grid (`src/client/UI/DockArt.luau:1-60, 65-470`). The reel meter's fish and hook icons are also Frames (`ReelController.luau:1039-1305`).
- **Emoji in UI text:**
  - Weather ☀️ 🌧️ ⛈️ (`HUDController.luau:169-171`), ⚠ (`:2592`), 🚨 (`:2624`).
  - 🏆 (`SidebarController.luau:704, 720`).
  - World float text "✨ STARFALL x2!", "⚡ STATIC SURGE!", "✨ BLESSED!" (`PondVisualController.luau:1085-1110`).
- **Glyphs.** ★, ☆, ▲, ✓, →, • and · are used heavily for stars, deltas and separators (about 140 non-ASCII code lines in `src/client`, e.g. `HUDController.luau:675, 714, 1415`).
- **ASCII placeholders:** the ManagementPanel close button is the letter "X" (`ManagementPanel.luau:575`), and missing-art thumbnails are ASCII glyphs (`:1286-1294`).
- **ViewportFrames** (14 references) give real 3D previews of creatures, rods and baits (`ModelPreview.luau`; `ManagementPanel.luau:1361-1371`).

### Inferences
- Emoji render with the platform's emoji font, so they differ between devices and clash with the flat Frame art. The reference images use custom painted icons in every slot.
- The "9-Slice" framing the reference spec asks for (`reference/HUD design assets...jpeg`, Panel 1 "Backing Style") is faked here with dozens of small Frames per panel. That is costly in instances (the panel header alone is about 40 Frames) and harder to restyle.

### Gaps
- Whether the project can upload image assets: the publishing README describes uploading pass/product icons in Creator Hub (`assets/publish/README.md:17-44`). No UI image pipeline exists yet.

## 6. How are rarities coloured and mutations shown?

### Takeaway
Six rarity colours live in `Config/Rarities` and are the only shared colour source the UI reads from config. Mutations have world visuals in `Config/Mutations` (tint, material, neon fins, light, particles). The HUD keeps a separate hard-coded mutation badge palette.

### Cited Findings
- **Rarity colours** (`src/shared/Config/Rarities.luau`):

  | Rarity | RGB | Line | hasAura |
  | :--- | :--- | :--- | :--- |
  | Common | (205,208,214) | 76 | false |
  | Uncommon | (64,156,255) blue | 98 | false |
  | Rare | (72,214,104) green | 120 | false |
  | Epic | (178,92,255) | 142 | true |
  | Legendary | (255,176,46) | 164 | true |
  | Mythic | (255,72,88) | 186 | true |

- **Mutation visuals** (`src/shared/Config/Mutations.luau:14-19, 56-127`):

  | Mutation | Tint (strength) | Other |
  | :--- | :--- | :--- |
  | Normal | none (0) | |
  | Albino | (250,246,255) (0.85) | white particles |
  | Golden | (255,200,40) (0.9) | `Material.Metal`, coin particles |
  | Bioluminescent | none | neon fins (0,240,255), light (80,220,255), particles (255,80,230) |
  | StormCharged | (120,170,255) (0.35) | neon fins (255,244,120) |
  | VoidTouched | (22,12,34) (0.92) | neon (190,70,255) |

- **HUD badge palette** `MUTATION_BADGE_COLORS` (`HUDController.luau:148-155`) duplicates these as UI colours, e.g. Bioluminescent (62,234,255), VoidTouched (196,104,255).
- **Biome colours** (Freshwater (56,186,248), Saltwater (122,108,255), Thermal (250,132,72)) are used for pills, filters and travel (`src/shared/Config/Biomes.luau:20-53`). HUD's `TRAVEL_COLORS` and the quick-destination colours re-hard-code some of them (`HUDController.luau:186-191, 2524-2532`).
- **Mutation and rarity in the UI:**
  - As text, e.g. "[Rare] · ★ COLOSSAL · Golden" (`HUDController.luau:265-279`).
  - As pills (`collectMutationBadges`, `HUDController.luau:1275`).
  - The catch card adds "{mutation} ×{multiplier}" detail text (`ReelController.luau:434`).
  - ModelPreview shows the mutation tint in 3D.

### Inferences
- The Uncommon = blue, Rare = green ordering inverts the common genre convention (Uncommon green, Rare blue). This is an observation, not a sourced industry fact; a redesign should decide deliberately.
- There is no rarity treatment beyond colour: no frame shapes, gem icons, shine or animated borders per tier.

### Gaps
- None material.

## 7. In-world visuals: fish, ponds, effects, BillboardGuis

### Takeaway
Fish are voxel rigs of 8-64 SmoothPlastic cubes (Neon only for authored glow such as eyes). They swim procedurally along Bezier paths and get particle auras per mutation. Ponds are square greybox holes filled with a flat translucent blue SmoothPlastic slab, not Terrain water. The whole map uses SmoothPlastic and Neon parts. World labels use Gotham fonts and their own colours.

### Cited Findings
- **CreatureModel** (`src/client/Visual/CreatureModel.luau`):
  - Single factory. Scale = (weight/baseWeight)^0.65 (`:2-6`).
  - Mutation recolour switches fins and lure to Neon, applies the material override and adds a PointLight (`:382-420`).
  - Per-mutation ParticleEmitter auras, budgeted at a combined Rate of 14 or less per creature, using built-in sparkle/smoke textures (`:40-41, 88-380`).
  - Swimming is a procedural sine wave through the Motor6D chain (`:511-514`).
- **Creature rigs** (`tools/studio/BuildCreatures.luau`):
  - 29 species as `fish{}` specs with a 3-4 colour palette (P/S/A/D) per species, e.g. RiverMinnow P (160,178,190), S (226,232,236), A (90,120,140) (`:207-211`).
  - Every voxel is `SmoothPlastic` unless flagged Neon (`:1354`). Neon is mainly used for eyes (`:348, 385, 627...`).
  - The Abyssal Angler is hand-built (`tools/studio/BuildAbyssalAngler.luau`).
  - CLAUDE.md calls the models "a first design pass (blocky, 8-64 parts each)".
- **PondVisualController** (`src/client/Controllers/PondVisualController.luau`):
  - Bezier swim inside each pond's Water part, with LOD tiers (`:2-20`).
  - Inspection cards are BillboardGuis, 7.5×3.4 studs, `MaxDistance` 55, gradient (28,40,62)→(12,18,30), rarity or Colossal-gold stroke, GothamBold `TextScaled` (`:107-119, 153-200`).
  - Owner marker is 190×78 px, 36 studs above the water, with the avatar headshot ImageLabel (`:110-111, 503-547`).
  - Floating gold ticks in (255,224,96) every 5 s; pond event texts with emoji (`:121-129, 1085-1110`).
  - Void and Storm Highlights from a pool (`:125-126`; `src/client/Visual/HighlightPool.luau`).
- **Pond geometry** (`tools/studio/BuildGreybox.luau:939-1010`):
  - Rounded-square holes (`POND_HALF` 26, superellipse power 8, `:70-73`) with a stone rim.
  - `Water` is a 46×46 SmoothPlastic part in `COLOR.Pond` (70,170,220) at 0.78 transparency, plus a `WaterSurface` slab at 0.6 (`:963-993`).
  - The map uses only `Material.SmoothPlastic` (via `part()` at `:163-169`) and `Material.Neon` (7 uses: falls, vents; `:568-751`).
  - Terrain is a folder of parts, not Roblox Terrain (`:377-382`).
- **Effects** (`src/client/Visual/Effects.luau`): `Splash`, `Burst`, `Ripple`, `Skybeam`, `LineSnap`, `VoxelBurst` (24 max) and `AttachTrail` (`:130-584`). Water colours (238,250,255), (150,214,255) and (86,190,236) (`:22-24`).
- **Bite "!"** (`src/client/Controllers/FishingVisualController.luau:447-462`): an `AlwaysOnTop` BillboardGui, 2.4×2.4 studs, with a TextScaled "!" in GothamBlack (255,220,60).
- **Held-fish card** (`HoldVisualController.luau:228-258`): a GothamBlack name with "★ name ★" for specials and "★ COLOSSAL" in gold.

### Inferences
- Flat SmoothPlastic water with no Terrain, normal maps, caustics or SurfaceAppearance is probably the biggest gap between the code and the painted references, which show glossy, glowing, deep-blue pools with rims of light.
- World BillboardGuis use their own font family (Gotham) and palette, so they do not match the HUD's Fredoka and BuilderSans.

### Gaps
- The hub redesign notes (`research_notes/Reel It In hub redesign/current_hub_audit.md`) cover the world in depth and were not re-audited here.

## 8. What visual target do the reference images and GDD set, and how far is the code from it?

### Takeaway
The references show a bright, painterly, high-saturation Roblox simulator HUD: wood-and-brass framed panels, chunky Fredoka-style lettering and painted icons in every slot. The code reproduces the layout and the frame language closely but without image assets. It reads as darker, flatter and more monochrome navy. The GDD itself barely specifies UI.

### Cited Findings
- **`reference/HUD design.jpeg`:**
  - Top left: ACTIVE QUESTS and SERVER BEST CATCHES on dark steel with brass corner caps, quest rows with painted item icons and blue progress bars.
  - Top centre: WEATHER: STORM steel banner with a painted cloud icon, a yellow ⚠ wing and a red siren wing.
  - Top right: GOLD wood-and-brass card and a cyan GEM/ROBUX bar with a diamond icon.
  - Bottom left: a big green "[E] CAST" with a rope border and a "[Driftwood Rod + Earthworm x24]" sub-label.
  - Bottom centre: a 6-tile nav tray (BACKPACK, RODS, BAITS, MY POND, SHOP, TRAVEL) with painted icons (leather backpack, crossed rods, orange worm, pond, striped market stall, globe) and red count badges ("1/30", "0/3").
  - A speech-bubble name tag over the fish ("River Minnow [Common] 0.27kg").
- **`reference/HUD design assets (dont do panel 5).jpeg`:**
  - Spec sheet asking for 9-slice backings, UIGradient, FredokaOne/GothamBold with `TextScaled`, and ImageLabels for icons and the CTA.
  - Weather overlay icon art, a gem counter, and a "+0.1x Luck" chip.
  - Tween-based motion triggers and a 1.05x hover on tray tiles.
  - The file name tells implementers not to build Panel 5, the plain-text tray.
- **`reference/UIUX.jpeg`:**
  - Quests with icons and coloured progress bars, a gold coin and gem counter, and a 6-tile menu with icons including a SETTINGS gear.
  - A reeling HUD with a curved arc tension gauge (red/orange tension band over a green safe zone with a fish marker), a "DISTANCE: 14m" danger dial, "TAP FAST!" ring button and status chips (LUCK BOOST ACTIVE, TUG-OF-WAR 72%).
  - A pond view with slot cards showing a fish image, an "[E] FEED" button and padlock icons for locked slots.
- **`reference/fish backpack.jpeg`:** a carved wood "BACKPACK" sign plaque with rope, a red round X close button, "1/30" counter, featured card with a framed silver-lit fish render, "[Common]" pill, a "+0.7 Gold/s" line in gold, and Put Away (blue), Place (green with reeds) and Sell 28g (gold with coin icon) buttons over a faded fish-silhouette grid.
- **`reference/caught fish.jpeg`:** a wood ribbon banner reading "YOU CAUGHT A NEW CREATURE!", confetti and a golden radial glow, centred framed specimen with a COMMON plate, a big yellow name, a "+0.8/s in your pond" coin pill, and KEEP (green, backpack icon) / SELL FOR 28g (orange) buttons.
- **`reference/shop.jpeg`:** a wood SHOP sign. A Rod Gacha Shrine card has a purple ornate frame, painted shrine art, odds coloured per rarity in the text, and "1 Pull / 10 Pulls" gold buttons with coin icons. A Bait Crate card has a green frame and crate art. A Bait Merchant card has a blue frame and cart art. The footer note half-highlights "Gold pulls only" in gold.
- **GDD.** The only visual direction is "Crisp, vibrant blocky voxel aesthetic built using VoxelMorph rigs" (`docs/GDD.md:6`) plus a mutation visual-effect table (`docs/GDD.md:62-71`). §6 is rig standards (`docs/GDD.md:115+`). There is no UI or HUD section.
- **Code against references:**
  - **Matching:**
    - Layout positions: gold top right, weather top centre, cast bottom left, tray bottom centre, quests top left (`HUDController.luau:2198-2880`; `SidebarController.luau:628`).
    - Brass trim and rivets (`Kit.luau:213-248`), the carved sign header (`ManagementPanel.luau:376-509`), rope braids on the cast button (`HUDController.luau:2753-2768`).
    - Catch-card banner and KEEP/SELL copy (`ReelController.luau:417-463`).
  - **Diverging:**
    - No gem/Robux counter in the HUD (the Store is a panel tab, `HUDController.luau:1510`).
    - The tray has INDEX instead of TRAVEL, plus a separate Teleport stack and Settings dock (`:1515, 2430-2566, 2987`).
    - Icons are Frame-drawn or emoji instead of painted (`DockArt.luau:1-3`).
    - No icons on quest rows.
    - The reel minigame is a horizontal bar, not an arc gauge (`ReelController.luau:1207-1500`).
    - The catch card is docked right (`:1517-1524`), not centred.
    - Shop cards are uniform `makeCard` rows, not per-item coloured ornate frames; odds are plain subtitle text (`HUDController.luau:1101-1160`).
- **Screenshots.** No current in-game screenshots exist in the repo. Everything in `assets/publish` is painted marketing art or Studio rod renders: thumbnails are "painted originals … hand-made art" (`assets/publish/README.md:24-27, 145`), and `renders/*.jpg` are rod-finish captures (`assets/publish/README.md:143-155`). No images are in `reports/` or `research_notes/`.

### Inferences
- The main distance from the references is assets, not layout. The references get their warmth from painted icons, a glossy textured wood grain, bright per-category coloured frames and lit 3D renders. The code approximates these with gradients on dark navy, which reads monochrome.
- The references keep panels fairly translucent and the world visible and bright. The code's panels are near-opaque dark navy, e.g. Panel (20,29,43) at 0.05 transparency for toasts (`HUDController.luau:204-205`).

### Gaps
- Without a current screenshot, the actual rendered contrast and saturation cannot be compared side by side with the references. A Studio capture (desktop and the smallest phone preset) should be the first step of the redesign.

## 9. Top 10 inferred visual weaknesses, each tied to code

### Takeaway
The current UI is structurally complete and phone-aware, but visually it is dark, uniform and icon-poor, and its styling is too decentralised to restyle cheaply.

### Cited Findings
1. **Colour outside the tokens.** 782 hard-coded Color3 literals against about 333 token references; a private brass duplicate in ReelController (`ReelController.luau:1185`); the `Theme.Wood` token is never used (`Kit.luau:15`).
2. **No image icons.** One ImageLabel in the client (`PondVisualController.luau:503`); dock icons are Frame art (`DockArt.luau`); missing-art thumbnails are ASCII "H", "O", "#", "M" (`ManagementPanel.luau:1286-1294`); close button is the letter "X" (`:575`).
3. **Inconsistent emoji.** Emoji as icons render differently per platform (`HUDController.luau:169-171, 2592, 2624`; `SidebarController.luau:704`).
4. **Weak rarity read.** Card gradients lerp only 16% toward the rarity colour (`ManagementPanel.luau:1583`) and slots 22% (`:1946`); rarity is mostly a 2 px stroke and a 3 px bar (`:1586-1597`).
5. **One template for every tab.** Shop, Store, Tide, Travel, Rods, Baits and Pond all share `makeCard` (`ManagementPanel.luau:1561`); store and tide pages are "plain panel rows" (`TidePage.luau:11-12`).
6. **Dark, low-saturation base.** Panels are navy and steel throughout (`Kit.luau:10-13`; `ManagementPanel.luau:292`; `SidebarController.luau:136`; `ReelController.luau:1220`). The bright accents are confined to the cast button and gold card.
7. **No scales.** 16 corner radii and 20 text sizes, all literals (grep counts above). Stroke widths run from 1 to 3 px ad hoc.
8. **Heavy procedural ornament.** The panel header is about 40 Frames of wood grain, rope strands and knots (`ManagementPanel.luau:306-509`). It is expensive to restyle and imitates a 9-slice the reference asks for.
9. **Inconsistent motion.** Tweens are scattered per file (87 TweenService references), with no shared motion tokens. HoverScale ignores the `reducedMotion` setting (`Kit.luau:156-210` against `ClientSettings.luau:16`). Progress bars snap without animation (`ManagementPanel.luau:1476-1486`).
10. **Flat world materials.**
    - Ponds are flat translucent SmoothPlastic slabs (`BuildGreybox.luau:963-993`).
    - Creatures are all SmoothPlastic cubes with Neon only for eyes (`BuildCreatures.luau:1354`).
    - World billboards use Gotham, not the HUD's fonts (`PondVisualController.luau:193`).
    - So the 3D side looks plain next to the painted references.

### Inferences
- **Order of work.** The fastest visual win is probably to introduce a real token and component layer first (palette, radii, type scale, card/pill/progress/icon builders in Kit), then swap Frame and emoji icons for uploaded image icons, then raise the rarity saturation in cards. World materials and water are a separate track.

### Gaps
- Without a screenshot, the relative severity of these weaknesses is a code-based judgement.
- Performance cost (instance counts per panel) was not measured.
