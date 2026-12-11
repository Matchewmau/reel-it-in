# Trade the navy slab for lagoon colour

Reel It In's interface is already complete and phone-aware. It has about 20 surfaces, a compact layout and real motion. It looks dark and same-y for three reasons that can all be fixed: **colour is not a system**, **rarity barely reaches the screen**, and **there are no icons**. The theme is 14 navy, steel and brass tokens, but **782 of the client's 802 `Color3` constructors bypass them**. Rarity tints are lerped only **16% toward the rarity colour on cards and 22% on backpack slots**. And the whole client has **one `ImageLabel`**; every icon is built from Frames, emoji or ASCII letters ([current UI audit](../research_notes/Reel%20It%20In%20UI%20redesign/current_ui_audit.md)). The redesign below keeps the chunky, outlined "simulator" look that still dominates the genre ([GenGUI](https://getgengui.com/blog/roblox-ui-design-ideas)), and changes four things. Colour gets a job: Gold-yellow for earned value, green for "go", blue for neutral, coral for alerts, and a separate paid style that never borrows Gold-yellow. Rarity becomes the brightest, most redundant signal on screen: colour plus pips, name, frame treatment and motion for the top tiers. Each screen gets its own shape, built around one shared creature card. And the world gets two cheap fixes first: a single-layer pond water stack and expressive fish eyes. The work runs in six steps: tokens and Kit components, rarity and palette, an icon kit, screens, juice, then world art. Each step can ship and be checked on its own on the smallest phone preset. No screenshot or device capture informed this report; every judgement about the current look is inferred from code, so the first deliverable is a before-capture.

## Today's UI is complete but speaks in one dark navy voice

The structure is sound, so the redesign is a reskin, not a rebuild. There is one HUD ScreenGui with a gold card top-right, a weather banner top-centre, quests top-left, a big green CAST button and a six-tile tray. One shared ManagementPanel window hosts nine tabs: Backpack, Rods, Baits, Pond, Index, Shop, Travel, Tide and Store. Four modals and six overlays (reel meter, catch card, gacha reveal, spectacle banner and two others) complete the set. Layout positions already match `reference/HUD design.jpeg` closely ([HUDController.luau:2189-3104](../src/client/Controllers/HUDController.luau)). Phone handling is already better than most Roblox games. `Kit.AutoScale` scales an 820 px design height with a 0.72 floor on compact screens. Compact mode keeps 190 design px clear in each bottom corner, enforces a 46 px button height, and collapses the Teleport panel and the leaderboards behind toggles ([Kit.luau:311-352](../src/client/UI/Kit.luau)). That matches Roblox's own advice to design mobile-first and keep mobile HUDs minimal ([Roblox Creator Hub: UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)), and it matters because **about 80% of Roblox daily users are on mobile** ([PocketGamer.biz](https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue)).

The weaknesses are about appearance, and they share a cause. The base is navy slate, Panel (20,29,43), with steel gradients on nearly every surface, so bright colour is confined to the cast button and the gold card ([Kit.luau:9-24](../src/client/UI/Kit.luau)). Rarity, the thing this game is about, reaches the player as a 2 px stroke and a 3 px accent bar on a card whose background barely changes. Common, Uncommon and Rare cards therefore read as the same dark slab ([ManagementPanel.luau:1583-1597, 1946](../src/client/UI/ManagementPanel.luau)). Every tab renders the same `makeCard` row, so the Shop, Store, Tide, Travel, Rods, Baits and Pond tabs have no visual identity of their own ([ManagementPanel.luau:1561-1681](../src/client/UI/ManagementPanel.luau)). The icons are of three kinds:

- **Emoji** for weather (☀️ 🌧️ ⛈️) and the leaderboard (🏆). These render in each platform's emoji font, so they look different from device to device.
- **ASCII letters** on missing-art thumbnails ("H", "O", "#", "M") and a letter "X" on the close button.
- **Frame-drawn art** for the dock icons ([HUDController.luau:169-171](../src/client/Controllers/HUDController.luau); [ManagementPanel.luau:575, 1286-1294](../src/client/UI/ManagementPanel.luau); [DockArt.luau](../src/client/UI/DockArt.luau)).

None of it follows a scale: the code uses **16 distinct corner radii and 20 text sizes**, all as literals. The panel header alone fakes a wood sign with about 40 Frames of grain, rope strands and knots ([ManagementPanel.luau:306-509](../src/client/UI/ManagementPanel.luau)). The best-crafted moments, the gacha reveal and the catch card, show what the team can do. Their energy never reaches the everyday panels the player looks at most.

The references point the other way. `reference/fish backpack.jpeg`, `caught fish.jpeg` and `shop.jpeg` get their warmth from painted icons, glossy wood, per-category coloured frames and lit 3D renders, with panels light enough that the world shows through. The distance from the code to the references is assets and colour, not layout. That is good news: the fix mostly means consolidating styling the code already does in hundreds of places into a few builders, then repainting it.

## Give every colour a job and let rarity be the loudest one

Casual games that read well on small screens use a small palette in which each colour has one role. In Clash Royale, bright yellow marks the most important action, green marks secondary actions such as Buy and Upgrade, red is reserved for notifications, and blue is the background. The same analysis criticises a later update that made a *paid* button yellow, because players had learned that yellow meant a free reward ([The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)). Roblox's own art-style guidance adds two rules. Keep overlay UI on neutral or dark backings so it stays readable over a colourful 3D world, and remember that **"It's more important for your UI to be legible than aesthetically pleasing"** ([Roblox Creator Docs: Choose an art style](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)). For Reel It In, "more colourful" therefore means more hue in actions, icons and rarity, on a base that is lifted from slate toward deep water but stays dark enough for white text.

The proposed tokens replace `Kit.Theme`. Surfaces shift from grey-navy toward teal, so the panels feel like water rather than iron. Driftwood and brass stay as the frame language, which also matches the wood-and-brass vendor signs proposed for the hub ([hub redesign report](Reel%20It%20In%20hub%20redesign.md)). The `Wood` token, which is currently unused, finally gets used. All values are starting points to tune on the smallest phone preset, not measured optima.

| Token | Role (one job only) | Face RGB | Lip / dark RGB | Replaces |
| :--- | :--- | :--- | :--- | :--- |
| Ink | outlines, text strokes, drop shadows | 10,24,36 | | PanelDark 12,18,28 |
| Abyss | panel body | 18,44,64 | | Panel 20,29,43 |
| Deep | inset wells, list backgrounds | 24,60,84 | | ManagementPanel `emptyWellBg` |
| Shoal | raised card base before rarity tint | 38,92,118 | | Steel / PanelLight 74,90,112 |
| Foam | primary text on dark | 255,248,232 | | Text |
| Mist | secondary text | 190,214,226 | | SubText |
| Driftwood | header signs, frames | 158,102,48 | 96,58,28 | Wood (unused) and the private `woodDark` |
| Brass | trim, rivets, active-tab rim | 229,175,69 | 150,104,30 | Brass and ReelController's private brass 205,158,80 |
| Sun | the Gold counter and every button that earns or spends Gold (Sell, Claim, Gold pull) | 255,200,48, Ink text | 196,124,20 | Gold 255,208,68 |
| Kelp | "go" actions: Cast, Keep, Place, Equip | 72,206,96 | 30,128,52 | Good |
| Lagoon | neutral, secondary and navigation: Put Away, tabs, Travel, info | 40,178,226 | 20,102,150 | Accent 46,124,246 |
| Coral | alerts, count badges, NEW dots, close, destructive confirms | 255,94,86 | 176,44,44 | Bad / Danger |
| Pearl | Tide Reset and prestige only | 132,222,236 | 70,150,170 | TidePage `PEARL_COLOR` |
| Robux | paid items only: white face, Robux-green text and Robux icon | 255,255,255 face, 0,176,111 text | 0,120,76 | StorePage `ROBUX_COLOR` as a fill |

Three rules come with the table. First, **Sun never appears on anything bought with Robux**. Clash Royale's yellow-for-paid misstep is the cautionary example, and the project's own rule says paid items must be clearly distinct from earned ones. Paid buttons therefore use an inverted white face that no earned button uses, so they differ in value and shape, not only in hue. Second, red is reserved for Coral, which is why Mythic moves off red below. Third, panels stay near-opaque only where text sits. Decorative margins and the HUD's non-text plates can drop to 0.15-0.25 transparency, so the bright world shows through as it does in the references. Roblox exposes `GuiService.PreferredTransparency` for players who want more opacity ([GuiService reference](https://create.roblox.com/docs/reference/engine/classes/GuiService)).

### Rarity needs a conventional order, redundant cues and motion at the top

Players arrive knowing a rarity ladder. Diablo popularised colour-coded loot, and World of Warcraft (2004) standardised the order most games still use: grey or white, then green, blue, purple and orange ([Warcraft Wiki: Item Quality](https://warcraft.wiki.gg/wiki/Item_Quality); [Wikipedia: Loot](https://Www.wikipedia.org/wiki/Loot_system)). Reel It In inverts the middle: Uncommon is blue (64,156,255) and Rare is green (72,214,104) ([Rarities.luau:76-186](../src/shared/Config/Rarities.luau)). Mythic (255,72,88) also collides with every alert red, and Legendary (255,176,46) sits next to the Gold currency yellow. The recommended ladder restores the convention. It moves Legendary toward orange, away from currency gold, and moves Mythic to a hot rose-magenta. That echoes Fisch, which shows Mythical in pink at the bite ([Fischipedia: Rarity](https://fischipedia.org/wiki/Rarity)). It also leaves "rainbow" for Mythic's animated treatment, the convention players know from Grow a Garden, where the rarest Rainbow mutation cycles through the spectrum ([Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)). Because these colours live in `Config/Rarities` and also drive the world, the change belongs under "GDD deviations" with its reason.

| Tier | Colour (RGB) | Pips | Card frame | Motion |
| :--- | :--- | :--- | :--- | :--- |
| Common | 205,208,214 (unchanged) | 1 | flat rim, Shoal body | none |
| Uncommon | 88,212,96 (was blue) | 2 | rim plus 35% tinted top gradient | none |
| Rare | 56,150,255 (was green) | 3 | rim, tinted gradient, inner glow line | none |
| Epic | 178,92,255 (unchanged) | 4 | as Rare, plus corner gems | slow shine sweep every ~4 s, featured cards only |
| Legendary | 255,150,36 (was 255,176,46) | 5 | gold-brass outer rim plus orange inner rim | shine sweep plus soft radial glow behind the portrait |
| Mythic | 255,70,170 (was 255,72,88) | 6 | prismatic rim | animated rainbow `UIGradient` on the rim stroke, rotated by `Rotation`/`Offset` |

Colour must never carry rarity alone. Game Accessibility Guidelines say no essential information should be conveyed by colour alone ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=21)), and Roblox's docs say the same for colour-blind players ([Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)). Green, purple and orange are the classic confusable pairs in this ladder, so every rarity appearance carries **colour, the tier name or initial, a pip count and, from Epic up, motion**. Text on tinted backgrounds should meet **4.5:1 contrast for normal text and 3:1 for large text and UI elements**, measured against the worst part of a gradient ([Xbox Accessibility Guideline 102](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/102)). Foam text with an Ink stroke clears that on every tier.

Rarity, mutation and size are three independent axes, and each needs its own visual channel so they never compete for the same slot:

- **Rarity owns the frame:** rim colour, tinted gradient, pips and motion. Raise the card tint from 16-22% to about 35-45% at the top, fading to Abyss at the bottom, so a backpack grid reads as a colour-sorted collection at a glance.
- **Mutation owns a corner pill with its own icon:** coin for Golden, moon for Bioluminescent, bolt for Storm-Charged, a void swirl for Void-Touched, a pale pearl for Albino. The pill uses the existing `MUTATION_BADGE_COLORS` ([HUDController.luau:148-155](../src/client/Controllers/HUDController.luau)), which should move into `Config/Mutations` so the world and the UI share one source.
- **Colossal owns a crown badge and the weight number,** set in gold display type.

The same split already works in collection games, which add Golden, Rainbow and Shiny variants as a second axis on top of rarity ([BIG Games: Pet Simulator 99 update 60](https://biggames.io/post/pet-simulator-99-update-60)).

Rarity should also arrive earlier. Hearthstone lets a face-down card glow in its rarity colour before the flip ([Hearthstone Wiki](https://hearthstone.wiki.gg/wiki/Card_pack)). Fisch tints the bite "!" and changes the hook sound by rarity before the reel starts ([Fischipedia: Rarity](https://fischipedia.org/wiki/Rarity)). Reel It In's server already sends the rarity in the Bite payload, so the bite "!" ([FishingVisualController.luau:447-462](../src/client/Controllers/FishingVisualController.luau)) and the reel meter's frame can take the rarity colour for free. This only ever shows true information, consistent with the project's always-true weather forecast.

## Seven Kit components and four scales restyle twenty screens

The cheapest path to a consistent, colourful UI is to finish what Kit started. Today Kit offers low-level helpers (Corner, Stroke, Gradient, Gloss, Trim, Panel, Label, Button). The toast, pill, progress bar, card, badge, tab strip and ribbon banner are each rebuilt privately in ManagementPanel, HUDController and ReelController ([current UI audit](../research_notes/Reel%20It%20In%20UI%20redesign/current_ui_audit.md)). Roblox's guidance asks for a written style guide with consistent shapes, one close-button style in one place, greyed-out unusable buttons, lock icons on locked content and red for unaffordable prices ([Roblox Creator Hub: UI and UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)). In a code-built UI, the style guide *is* the Kit API.

### Tokens and scales come first

Create `Kit.Tokens` (or `UI/Tokens.luau`) holding the colour table above plus four scales, and make every builder take token names instead of literals:

| Scale | Values (design px at 820 px tall) | Replaces |
| :--- | :--- | :--- |
| Radius | XS 4 (chips), S 8 (buttons), M 12 (cards), L 18 (panels), Pill = `UDim.new(0.5, 0)` | 16 literal radii from 0 to 18 |
| Text | Caption 14 (floor), Body 18, Button 20, Title 26, Number 30, Display 40, Hero 64 | 20 literal sizes from 8 to 64 |
| Stroke | Hairline 1.5, Rim 2.5, Bold 4; text strokes use `StrokeSizingMode.ScaledSize` | ad hoc 1-3 px |
| Space | 4, 8, 12, 16, 24, 32 | pads of 4/6/7/10/12 and gaps of 5/6/8/10 |

The 14 px text floor exists because of the compact scale. At the 0.72 compact floor a 14 px caption renders at about 10 px. Roblox discourages `MinTextSize` values below 9 ([Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)), and many current labels sit at 11-13 design px, which falls under that line on phones. Text sizes should also multiply by a factor derived from `GuiService.PreferredTextSize` (Medium, Large, Larger or Largest; about 1.0, 1.15, 1.3 and 1.45), so players who asked Roblox for bigger text get it ([GuiService reference](https://create.roblox.com/docs/reference/engine/classes/GuiService)).

Fonts move from the legacy `Enum.Font` to `FontFace`. Use `Font.fromName("FredokaOne")` for display text and numbers, and Builder Sans with explicit `Enum.FontWeight` (Bold for labels, ExtraBold or Heavy for emphasis, Medium for body), which unlocks extra weights without new assets ([Font datatype reference](https://create.roblox.com/docs/reference/engine/datatypes/Font.md)). The world BillboardGuis still use `GothamBold` and `GothamBlack` in ten places. **Gotham was deprecated when Roblox introduced Builder Sans**, its platform font "designed for high readability in all sizes" ([DevForum: Introducing Builder Font](https://devforum.roblox.com/t/introducing-builder-font-deprecating-gotham-and-arial/2868222)). Moving those billboards onto the Kit fonts also unifies the pond cards with the HUD.

### The component set, built from engine primitives

Seven builders cover almost every surface:

1. **`Kit.Button(role)`** is the tactile "lip" button. A darker lip Frame sits 4-6 px below a face with a `UICorner`, a two- or three-stop vertical `UIGradient` (lighter top), a 2 px semi-transparent white highlight strip, and two border `UIStroke`s: an Inner rim plus an Outer Ink edge. Multiple border strokes and Inner/Center/Outer positioning reached full release on **4 December 2025** ([DevForum staff: UIStroke improvements](https://devforum.roblox.com/t/studio-beta-uistroke-improvements-scaling-offsets-and-more/3958036)). On press, the face drops onto the lip and scales to about 0.94; on release it springs back with Back easing. Roles are Sun, Kelp, Lagoon, Coral, Robux and Disabled. Disabled is a single grey style, replacing three hand-rolled versions, and it never has hover scale.
2. **`Kit.Card` / `Kit.RarityFrame`** implements the rarity table: tint gradient, rim, pips, corner gems and an optional shine.
3. **`Kit.Pill` and `Kit.Badge`** cover pills, NEW dots and Coral count badges. One builder for these is what makes "red means look here" consistent.
4. **`Kit.ProgressBar`** is always tweened, never snapped. It is built with the gradient-offset trick (a full-size fill whose `UIGradient` transparency edge is moved through `Offset`), which avoids CanvasGroup ([DevForum community](https://devforum.roblox.com/t/why-i-no-longer-recommend-canvas-groups-and-an-easy-alternative/3467057)).
5. **`Kit.Tabs`** uses `UIListLayout` with `HorizontalFlex`, so tabs share width whatever their count. Flex costs slightly more than a plain list, mostly when items change, which is fine for tabs ([List and flex layouts guide](https://create.roblox.com/docs/ui/list-flex-layouts)).
6. **`Kit.Modal`** is one shell for the ManagementPanel, the Odds, Settings, Guide and Leaderboard modals, and the opt-in card. It has a wood sign header, the close button always top-right in Coral with an icon (not the letter "X"), and the backdrop closes the modal on tap. Clash Royale's popups are partial-screen, close on a background tap and rarely go deeper than one level, and the same analysis recommends at most one popup at startup ([The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)).
7. **`Kit.Toast`** is a single queue for every transient message, so only one competes for attention at a time. The spectacle banner already queues up to 4; fold it into the same queue.

Alongside them, three helpers carry motion: `Kit.CountUp`, `Kit.Shine` and `Kit.Motion`.

A budget keeps all this affordable on low-end phones. Roblox staff recommend **"fewer than 300 total UIStrokes on screen for low-end devices"** ([DevForum staff](https://devforum.roblox.com/t/studio-beta-uistroke-improvements-scaling-offsets-and-more/3958036)). Plan for about 150 at rest, which means outlined text only on headline numbers and titles, not on every label inside a 30-card grid. Keep gradients to at most 6 colour stops, and animate their `Offset` or `Rotation` rather than rewriting the sequences ([UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)). Never tween the `Thickness` of a stroke on text, which forces glyph re-rendering and flicker ([UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke.md)). Avoid CanvasGroup except for brief fades of small panels. Its texture memory is capped by graphics quality, and when the cap is exceeded the group "renders as a blank texture" ([CanvasGroup reference](https://create.roblox.com/docs/reference/engine/classes/CanvasGroup.md)). Roblox staff advised in May 2026 to avoid CanvasGroups unless strictly necessary ([DevForum staff reply](https://devforum.roblox.com/t/ui-quality-is-affected-by-roblox-graphics-quality/4630198)).

### Use the native Styling system for states, not as a rewrite

Roblox's CSS-like UI Styling system (StyleSheet, StyleRule, StyleLink, tokens and themes) reached full release on **20 January 2026** and can be built entirely from Luau ([DevForum staff: UI Styling full release](https://devforum.roblox.com/t/full-release-ui-styling-is-officially-released/4275082); [UI styling guide](https://create.roblox.com/docs/ui/styling)). StyleQuery followed on 11 May 2026, adding built-in selectors such as `@PreferredInputTouch`, `@ViewportDisplaySizeSmall` and `@PreferredTextSizeLarger` plus a `ReducedMotionEnabled` condition ([StyleQuery full release](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519)). Engine-native Styling Transitions for hover and press arrived on 27 July 2026; they run natively and staff describe them as cheaper than Luau tweens ([Styling Transitions](https://devforum.roblox.com/t/full-release-styling-transitions/4646870)). The right adoption is narrow. Keep the strict Luau token table as the source of truth, because `--!strict` cannot check token strings such as `"$Sun"`. Generate one design StyleSheet from that table, and pilot it on the button tag for hover and press transitions and on text for `@PreferredTextSize*`. Only one StyleSheet can apply to a tree, so derive per-ScreenGui sheets from a shared one with `StyleDerive`. Two details were not confirmed from a primary page: the exact GuiState names beyond `Hover`, and whether a `StyleQuery` can be created from code. Verify both in Studio before relying on them. A framework migration to Fusion or React-Lua would put ~17 working UI files at risk for little visual gain, so it is not recommended.

### Motion tokens make juice consistent and switchable

Motion exists today (87 TweenService references) but every file picks its own timings, and `Kit.HoverScale` ignores the project's `reducedMotion` setting ([Kit.luau:156-210](../src/client/UI/Kit.luau); [ClientSettings.luau:16](../src/client/ClientSettings.luau)). Centralise motion as tokens: **Press** 0.07 s Quad-Out to 0.94; **Hover** 0.12 s Back-Out to 1.04 (mouse only); **Panel in** 0.24 s Back-Out from 0.85 scale with a fade; **Panel out** 0.14 s Quad-In; **Card slide** 0.35 s Back-Out; **Stamp** 0.18 s from 1.25 down to 1; **Count-up** 0.5-0.8 s Quad-Out with at most ~30 text writes per second; **Shine** every 2.5-4 s on featured items only. Animate a child `UIScale` rather than `Size`, so layouts do not recompute; UIScale scales strokes and corners too ([Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)). One `Kit.Motion.Reduced()` check combines the in-game setting with `GuiService.ReducedMotionEnabled` and turns pops, shakes, shines and particles into short fades. Primary buttons and rare reveals should also fire `HapticEffect` presets (`UIClick` and `UINotification`), which work on most modern iPhone, Pixel and Galaxy phones and supersede HapticService ([HapticEffect reference](https://create.roblox.com/docs/reference/engine/classes/HapticEffect.md)). Add a Settings toggle for them.

### A small icon kit replaces emoji, letters and 40-Frame ornaments

The single biggest visual gap to the references is painted icons. Roblox supports 9-slice images (`ScaleType.Slice`, `SliceCenter`, and `SliceScale` to resize edges) and sprite sheets through `ImageRectOffset`/`ImageRectSize`. The reference notes that sprite sheets make many small icons "load much quicker" ([ImageLabel reference](https://create.roblox.com/docs/reference/engine/classes/ImageLabel.md); [9-slice guide](https://create.roblox.com/docs/ui/9-slice)). Uploads are effectively capped at 1024×1024 ([Texture specifications](https://create.roblox.com/docs/art/modeling/texture-specifications.md)). The kit should be original art in the game's own shape language (rounded voxel, driftwood and brass), not a copy of any game:

- **One icon sheet:** 1024×1024 with 128 px cells, about 64 icons. It covers:
  - navigation: backpack, rods, baits, pond, index, shop, travel, settings, store, tide;
  - currency: a gold coin and a pearl (the Robux icon should be Roblox's own);
  - weather: sun, rain, storm, forecast, warning, siren;
  - the six mutations;
  - rarity gems;
  - actions: close, lock, check, star, crown, info, plus;
  - biome badges.
- **Five 9-slice pieces:** a wood sign plaque (replacing the ~40-Frame header), a bubbly panel, a pill, a starburst and a soft radial glow.

Monochrome icons can be tinted with `ImageColor3` instead of uploading recolours. Put the asset ids in a new `Config/UiAssets.luau` and fall back to the existing DockArt and glyph art whenever an id is 0. That mirrors how `Config/Monetization` ids and `Visual/CreatureModel` stand-ins already work, keeps the "UI built in code" rule intact, and makes the game playable before the art lands. Avoid EditableImage for HUD art: it holds RGBA in memory per instance (about 1 MB for a 512² image) and can fail against per-device memory budgets ([DevForum community](https://devforum.roblox.com/t/reducing-memory-consumption-of-editableimage-once-static/3639609); [Memory consumption docs](https://create.roblox.com/docs/projects/performance-optimization/memory)).

## Each screen earns its own shape around one creature card

Top Roblox collection games keep the chunky, saturated look but show few always-on elements. Much of their information lives in the world, on stands and billboards. Even the screen inventory has become a template: "Grow a Garden-style" UI kits are sold with the same seed shop, inventory, hotbar, quests and notification screens ([BuiltByBit](https://builtbybit.com/resources/grow-a-ui-pack.79298/)). Differentiation should therefore come from shape language, palette and motion, not from screen structure. Every screen below is assembled from the shared Kit parts, but each gets one signature element of its own.

### HUD: four always-on things, everything else one tap away

Keep only what the player acts on every few seconds:

- **The Gold card**, with a live income ticker and count-up.
- **The CAST button.** Kelp lip button with a rope border, which is the reference look. On compact screens it moves above the jump area, as today.
- **One NEXT GOAL chip.** Icon, one line and a progress bar, fed by the existing GoalTracker.
- **A weather chip** with icons instead of emoji, and the forecast shown as a smaller second icon.

The right-side TELEPORT panel with five gradient buttons is always on today ([HUDController.luau:2430-2566](../src/client/Controllers/HUDController.luau)). It should collapse on every screen size to one Lagoon "Travel" button in the utility row. That follows Roblox's example of a minimal mobile HUD that expands options only when tapped ([Roblox Creator Hub](https://create.roblox.com/docs/production/game-design/ui-ux-design)).

The tray keeps six tiles, because compact phones have no room for a seventh between thumbstick and jump. Each tile gets a painted icon on a tile hue that matches the world, so the HUD and the hub teach one colour code:

- **Backpack** in the Appraiser's amber.
- **Baits** in the bait vendor's green.
- **Shop** in the Rod Shrine's cyan-to-magenta (the vendor hues come from the hub report).
- **Rods** in ocean blue.
- **Index** in logbook parchment.
- **My Pond** in the player's own plot colour, a free bit of personalisation.

Count badges become Coral dots with Ink outlines, and a tile with something new gets a 1.04 pulse once, not a loop. The quest sidebar's rows get icons and Lagoon progress bars, as in `reference/HUD design.jpeg`. A Robux gem counter like the one in the reference is not recommended: there is no premium currency, and a store entry should never sit beside the Gold counter, where it could borrow earned-value colour.

### Backpack: a colour-sorted grid with one living portrait

The backpack becomes grid-first. A tap opens the featured inspector, which already exists. Columns derive from width: about 3 on a compact phone and 5-6 on desktop. Each slot is a square `Kit.RarityFrame` with:

- a static ViewportFrame portrait through `ModelPreview`;
- the weight in Number type (a crown marks Colossal or a personal best);
- the mutation icon pill in one corner;
- a lock icon, not the word "LOCK";
- a Coral NEW dot until the creature has been viewed once.

Only the featured inspector's portrait spins. Community benchmarks consistently warn against more than one animated ViewportFrame at a time ([DevForum community](https://devforum.roblox.com/t/viewportframe-performance-issues-for-displaying-items/1798310)), and today spin is already opt-in ([ModelPreview.luau:146](../src/client/UI/ModelPreview.luau); [ManagementPanel.luau:1369-1370, 1769](../src/client/UI/ManagementPanel.luau)). ViewportFrames render no post-processing and show Neon at lowest quality, and their default lighting is dim ([ViewportFrame reference](https://create.roblox.com/docs/reference/engine/classes/ViewportFrame.md)). So brighten `Ambient`, and put the radial-glow image in the rarity colour behind the portrait rather than relying on Neon to glow.

Sort and filter controls become one row of chips (Rarity, Weight, Value, Newest). Action buttons follow the colour roles and match `reference/fish backpack.jpeg`: Put Away in Lagoon, Place in Kelp, and Sell in Sun with a coin icon and the price. Cards should be reused between StateSyncs rather than rebuilt, so a 30-creature grid does not churn instances. Dredge's team found that moving and swapping items was "such a big part of the gameplay" on mobile that they reworked controls and layouts across devices ([Black Salt Games](https://www.blacksaltgames.com/dredge-mobile-interview/)). Backpack interactions deserve the same device-simulator pass.

### Fish Index: a logbook where every blank is a goal

The Index should look different from the backpack. Use a cream logbook page (Foam paper with Ink text) inside the Driftwood frame, with a ring or bar per biome ("Freshwater 9/12") and the next milestone's reward on the same screen, so the goal and its payoff are seen together. Undiscovered species show as dark silhouettes, which needs no art: clone the model, tint it near-black, and set the ViewportFrame's `Ambient` and `LightColor` to black. Each blank also carries a hint line with the bait, place and time that it bites. Animal Crossing catalogues fish by season, time and location, and its curator gives each donation a species-specific line ([Nookipedia: Blathers](https://nookipedia.com/wiki/Blathers)). That pattern maps onto a "LOGGED!" stamp plus a one-line quip per species on first catch, with the quips kept in config so they can be localised. The Mutation Index grid is Dredge's best idea. One reviewer skipped quests to fill the encyclopedia with each fish *and its aberrations* ([PC Gamer](https://pcgamer.com/this-fishing-game-is-wonderfully-therapeuticuntil-you-find-a-lovecraftian-abomination-in-your-net)). Give each grid cell its mutation icon and colour, and let a newly filled cell fill in visibly with a stamp. Today's 34 px rows and 40 px chips should grow to at least the compact button height on phones ([ManagementPanel.luau:2223-2350](../src/client/UI/ManagementPanel.luau)).

### Shop and Store: distinct offers, visible odds, honest paid styling

Replace the uniform shop rows with three distinct offer cards, as `reference/shop.jpeg` does:

- **The Rod Shrine:** a cyan-to-magenta frame that matches the world brazier, with shrine art.
- **The Bait Crate:** a Kelp-and-wood frame.
- **The Merchant deal:** a Sun ribbon with its real rotation timer.

Odds become rarity chips (colour, pips and percentage) rather than a " · "-joined subtitle ([HUDController.luau:1101-1160](../src/client/Controllers/HUDController.luau)), and the pity counter becomes a visible progress bar labelled "Epic+ in 12". Prices sit on Sun buttons with coin icons. An unaffordable price shows in Coral with the button disabled, and the 10-pull gets the extra padding Roblox recommends for the best-value bundle ([Roblox Creator Hub](https://create.roblox.com/docs/production/game-design/ui-ux-design)).

The Robux Store keeps its own visual identity: white or silver frames, a "ROBUX" ribbon, the Robux icon and the inverted Robux button. It is never Sun and never juicier than an earned reward. Tide Reset gets its own look too, Pearl with a soft iridescent gradient, so prestige feels like a different place. The Rods tab reuses the gacha card's four-stat bar, and Baits shows biome badge icons in the `Config/Biomes` colours.

### Reel meter: keep the proven bar, add true foreshadowing and graded callouts

The reference sketches an arc tension gauge, but the horizontal bar is the proven pattern. Fisch's reel is a horizontal bar with a catch zone and a separate progress bar ([Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)), and Reel It In's server validation is built around the current minigame. Restyle the bar instead:

- Tint the frame with the hooked rarity's colour.
- Draw the zone in Kelp, and swap the Frame-drawn fish and hook for sprite icons.
- Add one modifier line under the bar for weather, bait and assist effects, as Fisch shows active modifiers.
- Replace the private brass and dark colours with tokens ([ReelController.luau:1185-1188](../src/client/Controllers/ReelController.luau)).

Fisch's cast meter grades every cast with escalating callouts, from "Meh.." through "Good!" to "PERFECT!!", which appear to be pure feel ([Fischipedia: Fishing](https://fischipedia.org/wiki/Fishing)). Reel It In's Perfect and combo system deserves the same: big, stroked, bouncing words near the bar. A tap outside the bar must never cancel the cast; Fisch added a setting for exactly that misclick problem on mobile.

### Catch card and gacha: ceremony scales with rarity, and stays honest

Ceremony should scale with rarity, not apply uniformly. The best evidence is a pre-registered experiment with 1,699 players (Kao et al., CHI 2024). Feedback that depended on the player's success raised curiosity, competence and effectance. **Amplification for its own sake reduced them**, possibly by weakening the player's sense of agency ([Imperial College Spiral](https://spiral.imperial.ac.uk/entities/publication/253c32f5-d124-4a23-88b5-9aaaf114608d)). Clash Royale likewise offers a fast mode for repeat chest openings ([The Rookies](https://www.therookies.co/blog/game-design-ux-best-practices-detailed-breakdown-of-clash-royale/)). So:

- **Common and Uncommon** keep today's compact card docked right, its 0.8 s reveal and its 2.2 s auto-stow, so the loop stays fast.
- **Rare and above** move to a centred card like `reference/caught fish.jpeg`. The weight counts up from zero and ends in a punch-scale, and a NEW or PERSONAL BEST stamp slams in, for example "4.2 kg (PB 3.9 ▲)".
- **On Sell,** 6-10 pooled coin icons fly along a Bezier or `Path2D` to the Gold counter, which ticks up and bounces ([2D paths guide](https://create.roblox.com/docs/en-us/ui/2D-paths)).
- **Every reveal** can be skipped with a tap.

The gacha reveal is already the strongest screen. Add one beat: the crystal's light takes the colour of the highest rarity in the pull before the flip, as Wuthering Waves keeps one colour for the whole animation ([Samurai Gamers](https://samurai-gamers.com/wuthering-waves/wuwa-wish-rarity-indicator-guide/)). Add a "reveal all" button for 10-pulls.

Two hard limits apply to an audience aged 9-15. First, **no fake near-misses**: never show a Mythic sliding past or a reel that "almost" landed something rarer. A UK university study found near-miss presentation led some children and young people to spend more on loot boxes than they intended ([Bournemouth University](https://eprints.bournemouth.ac.uk/42451/1/PACMHCIv10i7-4290.pdf)). Second, Robux purchases never get stronger juice than earned rewards. Separately, the stale "no audio assets yet" comment in the gacha controller should go, since the function now plays sounds ([GachaRevealController.luau:363-372](../src/client/Controllers/GachaRevealController.luau)).

### Device handling details

Read safe areas instead of hard-coding them. `ScreenGui.ScreenInsets` with `CoreUISafeInsets` keeps UI clear of Roblox's top-bar buttons and notches. `GuiService.TopbarInset` and `GetInsetArea` report the real numbers at runtime ([ScreenGui reference](https://create.roblox.com/docs/reference/engine/classes/ScreenGui.md); [GuiService reference](https://create.roblox.com/docs/reference/engine/classes/GuiService)). A Roblox Engine UI designer noted the top bar had grown from 36 to 58 px ([DevForum](https://devforum.roblox.com/t/3074034)). `Kit.AutoScale` should therefore scale against the safe inset height, not the raw viewport. Input hints ("[E] CAST" versus a bare tap button) should branch on `UserInputService.PreferredInput`, which replaces the TouchEnabled and LastInputType checks ([DevForum: PreferredInput full release](https://devforum.roblox.com/t/full-release-introducing-preferredinput-and-improved-touch-capabilities/3750890)). Touch targets stay at or above the 46 px compact height, consistent with Roblox's citation of a WCAG 9×9 mm minimum ([Roblox Creator Docs](https://create.roblox.com/docs/tutorials/curriculums/user-interface-design/choose-an-art-style)).

## Ponds and fish need fixes before flourishes

The world is where the bright HUD palette will be judged, and two cheap corrections come before any new art.

**The pond water renders wrong by construction.** Each pond stacks a 0.78-transparent `Water` swim volume and a 0.6-transparent `WaterSurface` slab only **0.15 studs apart** ([BuildGreybox.luau:963-993](../tools/studio/BuildGreybox.luau)). Roblox sorts transparent parts per object by distance, so nearly coplanar layers swap order at steep camera angles; a DevForum answer from April 2026 calls this an intended engine limitation, fixed by making one layer opaque or removing it ([DevForum](https://devforum.roblox.com/t/water-parts-transparency-render-issue/4587040)). The double layer also doubles overdraw ([Roblox docs: Improve performance](https://create.roblox.com/docs/performance-optimization/improve)). The fix has four parts:

1. **Make the `Water` swim volume fully invisible** (Transparency 1). It is only a volume, and it is already `CanQuery = false`.
2. **Keep one bright turquoise surface slab** at about 0.55-0.7 transparency.
3. **Move the depth into an opaque, coloured bed.** A light sand shelf ring drops to a saturated teal-blue centre (about 24,120,170), where the dark stone floor is today; fish against grey stone read as silhouettes.
4. **Add one tileable caustic `Texture`** on the bed's top face, scrolled through `OffsetStudsU/V` for ponds within about 70-150 studs ([Texture API](https://create.roblox.com/docs/reference/engine/classes/Texture.md)).

Never use Glass or Terrain water for ponds. Beams, BillboardGuis and SurfaceGuis do not render behind them ([DevForum](https://devforum.roblox.com/t/beams-invisible-under-water/3028094)), and Glass refraction is unsupported on mobile ([Roblox docs: Materials](https://create.roblox.com/docs/parts/materials)). Lily pads, a pale foam ring just inside the rim, and one bubble emitter at Rate 1-2 per pond add life cheaply; AbyssRium's "healing" mood comes as much from light and calm sound as from detail ([Pocket Gamer](https://www.pocketgamer.com/tap-tap-fish-abyssrium/how-to-play-tap-tap-fish-abyssrium-the-relaxing-aquarium-building-game-currently)).

**Fish need faces and idle life more than more parts.** Community pet-modelling advice is blunt: big expressive eyes are what turn a model into "an actual pet instead of a floating block" ([DevForum](https://devforum.roblox.com/t/how-are-modern-simulator-pets-made/2882620)). For each `fish{}` spec in BuildCreatures:

- **Eyes:** a near-black navy iris plus a small white **Neon catchlight voxel**, which survives night and storm grades and twinkles under Bloom. Make eyes about 25-35% of head height on Common and Uncommon species; predators keep small or slit eyes so silhouettes stay distinct.
- **Body:** three-tone vertical banding (lighter belly, darker back) from a small shared colour set, which fakes the gradient lighting of simulator pets without textures and keeps draw calls batched.
- **Idle charm:** a slow bob, an occasional head "look", and a blink made by squashing the eye voxel. All of it runs through `Motor6D.Transform` or one-part writes inside the existing near LOD tier.

Rarity should also show in the pond, on a ladder:

| Tier | In-pond treatment |
| :--- | :--- |
| Common, Uncommon | nothing extra |
| Rare | a rarity-coloured Highlight outline when near |
| Epic | outline plus a few sparkles |
| Legendary | outline, sparkles and a translucent glow disc |
| Mythic | a rainbow-cycling outline, written to `Highlight.OutlineColor` at about 10 Hz |

This ladder echoes the Grow a Garden rainbow and the way Fisch's mutations pair a body recolour with a bold aura ([Pocket Tactics: Fisch mutations](https://www.pockettactics.com/fisch-mutations)). The Highlight budget changed under the code. **The engine limit rose from 31 to 255 on 10 November 2025** ([DevForum: Lights, Camera, More Highlights](https://devforum.roblox.com/t/lights-camera-more-highlights/4061534)). Yet `HighlightPool` still cites "Roblox's 31-Highlight engine limit" and caps at 18 ([HighlightPool.luau:2, 22](../src/client/Visual/HighlightPool.luau)). The real mobile cost is the first visible highlight, **up to about 1 ms of GPU time**, plus screen coverage; adding or removing highlights can trigger geometry rebuilds ([Roblox docs: Highlighting](https://create.roblox.com/docs/effects/highlighting)). So keep the pool, raise its cap modestly, and spend it on Rare and above only. A mutation must stay readable with particles off (Low VFX): give Albino a pale-pink neon fin, since a white tint alone disappears. Cap auras to the 8 nearest mutated fish on phones. Particle emitters are limited to 100 per second each on mobile, and their cost scales with size and overlap ([Roblox docs: Particle emitters](https://create.roblox.com/docs/effects/particle-emitters)).

**Ponds should visibly grow with the player.** Map slot count to four client-drawn cosmetic tiers:

- **T1:** bare stone rim.
- **T2:** reeds, lanterns and lily pads.
- **T3:** an owner-colour tile band, kelp and bubbles.
- **T4:** a carved arch and glowing floor runes.

Tide Level adds a pearl trim. Each tier is a one-off rebuild of static, opaque parts. Budget a T4 pond at about 150 decor parts, and keep these free tiers clearly different from the paid Gold Aura. Fish name cards should get a double outline (rarity rim plus Ink) and Kit fonts. Show them only for the nearest few or Rare-and-above fish, and keep `AlwaysOnTop` for owner markers and the bite "!" alone ([BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)).

**The catch moment** should use a celebration ladder in the world that matches the UI one:

- **Common:** splash and leap.
- **Rare:** a rarity-coloured ring and a small field-of-view kick.
- **Epic:** a brief `ColorCorrection` tint flash and a light shake.
- **Legendary and Mythic:** a light pillar and confetti, using `Emit` bursts, with Mythic in rainbow colours.

The pillar should become two `Beam`s with a gradient `ColorSequence` and additive light, replacing today's 140-stud Neon cylinders. Beams are flat textured quads, cheaper to draw and tween than a tall transparent Neon part ([Roblox docs: Beams](https://create.roblox.com/docs/effects/beams); [Effects.luau](../src/client/Visual/Effects.luau)). Vlambeer's "Art of Screenshake" codifies hit-pause and camera kick ([Uni Bayreuth handout](https://medienwissenschaft.uni-bayreuth.de/wp-content/uploads/GxD-10-Game-Feel.pdf)). Use them sparingly here, behind the Low VFX and reduced-motion settings, and never for other players' catches, which get only the pillar.

## Ship it in six measured steps

No credible first-party data quantifies a UI redesign's effect on Roblox retention. The figures in circulation come from unsourced blogs ([rolearn.dev](https://rolearn.dev/insights/mobile-first-design-roblox-engagement/)). Treat the redesign as a hypothesis, then: capture before and after, and compare the first-session funnel that `AnalyticsBridgeService` already records (spawn, first cast, first catch, first place). The order below front-loads the changes that touch every screen and cost little art, and lets each step ship on its own.

| Step | Work | Why this order | Done when |
| :--- | :--- | :--- | :--- |
| 0. Baseline | Screenshots of every surface on desktop and the smallest phone preset; UIStroke and instance counts per panel; funnel baseline | No capture of the current UI exists anywhere in the repo | captures saved; counts recorded |
| 1. Foundation | `Kit.Tokens` (palette, radius, text, stroke, space, motion); FontFace migration; `Kit.Motion.Reduced()`; the seven components; migrate Kit, then HUDController and ManagementPanel, which hold 257 of the 782 literals | every later step depends on it, and 70% of colour bypasses Kit today | no colour literals in the migrated files; luau-lsp, selene and stylua pass |
| 2. Colour and rarity | the palette lift; the rarity ladder swap with pips, names and Mythic prismatic; card tint at 35-45%; mutation colours moved to config; bite "!" and reel frame tinted by rarity; GDD deviation logged | the largest perceived change per hour of work | a backpack grid sorts by colour at a glance on the phone preset |
| 3. Icon kit | `Config/UiAssets` with fallbacks; 64-icon sheet; 9-slice sign, panel, pill, burst and glow; emoji and ASCII removed | needs Creator Hub uploads, so it can run in parallel with step 2 | no emoji or letter icons left; fallbacks work with every id at 0 |
| 4. Screens | Backpack, then catch card and reel, then Shop and Store, then Index, then HUD tray, goal chip and Travel collapse, then modals | ordered by how often players see each screen | each screen checked with `rbx-device-simulator-lua` on the smallest preset |
| 5. Juice | count-ups, coin flight, stamps, graded callouts, haptics, gacha colour foreshadow, rarity-scaled ceremony | juice amplifies a finished look; done earlier, it amplifies the old one | reduced motion turns every effect into a fade; UIStrokes at rest ≤ ~150 |
| World (parallel) | water stack fix first, then fish eyes and idle, HighlightPool update, pond rarity ladder, Beam pillar, pond tiers, billboard fonts | the water fix is a correctness bug and nearly free | dry runs pass; MicroProfiler `RII.*` and Render Stats captured on a phone before and after |

The verification bar is the project's own: `[ReelItIn] Server ready` with no errors, real remotes exercised from the Client datamodel, and screenshots of what a player sees. Remember that `screen_capture` does not draw `AlwaysOnTop` BillboardGuis, so check the bite "!" and owner markers with `AlwaysOnTop` temporarily off. Add `debug.profilebegin("RII.UI.*")` scopes around panel refreshes, so the redesign's cost appears next to the existing profiler tags.

## Conclusion

The striking finding is that Reel It In's dullness is mostly not an art problem. It is the absence of a system. The game already has the hard parts that many Roblox UIs lack: a compact layout that respects thumbs, a server-authoritative bite that reveals rarity early, a two-axis collection of rarity and mutation, and an excellent gacha sequence. What it lacks is a way for colour to mean something. Once Gold-yellow means only "earned value", red means only "look here", and rarity becomes the boldest, most redundant signal on every card, the same layouts will look both more colourful and calmer. The research also sets a limit. More amplification does not make players happier; success-dependent, honest, rarity-scaled feedback does. So the redesign should spend its brightest colours and longest moments on the rare catches the player earned, never on near-misses or Robux.

Two implications reach beyond this redesign. First, the engine has moved under the code: Highlight's 255 limit, deprecated Gotham, Styling Transitions, StyleQuery accessibility selectors and scalable multi-strokes all landed in 2025-2026, so parts of the current Kit and HighlightPool encode limits that no longer exist. Second, because every Roblox collection game now ships the same screen inventory, Reel It In's identity has to come from its own tokens: water-toned surfaces, driftwood-and-brass frames, and a rarity ladder players can read in one glance. A capture-first, token-first sequence is what lets that identity be tuned on a real phone rather than guessed from code.
