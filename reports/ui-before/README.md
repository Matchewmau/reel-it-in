# UI "before" captures (2026-12-11)

Baseline screenshots of the current HUD and screens, taken before the UI redesign in
`reports/Reel It In UI redesign.md` (step 0). Captured in a Studio playtest with Rojo synced
(Studio's `Kit` and `HUDController` sources match disk byte-for-byte), using the in-memory Studio
profile (nothing saved). Test state was set with `DevCommand`: `GrantGold`, `SetSlots 5`, and a dozen
`GrantCreature` grants across all six rarities and several mutations.

Desktop captures are the Studio viewport at 1528x772. Phone captures use the Device Simulator's
smallest phone preset, iPhone 7 (667x375 landscape, 666x374 viewport), in FitToWindow scaling, so
they come out at 450x253; the scaling mode can't be changed during Play.

| File | What |
| :--- | :--- |
| 01-desktop-hud.jpg | Fresh join at own pond: quests, weather stack, Gold card, teleport list, Cast, dock tray |
| 02-desktop-hud-pond-stocked.jpg | Same HUD with a stocked pond: creature nameplates over the water |
| 03-desktop-backpack.jpg | Backpack tab: featured creature, sort/filter bars, rarity-bordered grid |
| 04-desktop-handbook-modal.jpg | Angler's Handbook page that auto-opens over a tab the first time |
| 05-desktop-rods.jpg | Rods tab |
| 06-desktop-baits.jpg | Baits tab with the Merchant Special |
| 07-desktop-pond-tab.jpg | My Pond tab (slot rows) |
| 08-desktop-index.jpg | Fish Index header and Mutation Index |
| 09-desktop-index-scrolled.jpg | Index species rows ("???" for undiscovered) |
| 10-desktop-shop.jpg | Shop: Rod Gacha Shrine, Bait Crate, Bait Merchant |
| 11-desktop-shop-scrolled.jpg | Shop bottom with the Robux Store entry |
| 12-desktop-tide.jpg | Tide Reset tab |
| 13-desktop-robux-store.jpg | Robux Store page |
| 14-desktop-odds-modal.jpg | Rod Shrine odds and pity modal |
| 15-desktop-gacha-anticipation.jpg | Gacha reveal, before the flip |
| 16-desktop-gacha-result.jpg | Gacha reveal, result card (Common) |
| 17-desktop-settings.jpg | Settings modal |
| 18-desktop-leaderboards.jpg | All-time leaderboards modal (empty in Studio) |
| 19-desktop-casting.jpg | Line out at the river |
| 20-desktop-hud-after-catch.jpg | HUD after a catch, with the Server Best Catches panel |
| 21-desktop-reel-meter-storm.jpg | Reel meter mid-fight, plus the Storm weather banner |
| 22-desktop-notification-optin.jpg | Experience Notification opt-in card after a Rare catch |
| 30-phone-iphone7-hud.jpg | Phone HUD (compact layout, thumbstick and jump visible) |
| 31-phone-iphone7-backpack.jpg | Phone Backpack |
| 32-phone-iphone7-handbook.jpg | Phone handbook modal |
| 33-phone-iphone7-shop.jpg | Phone Shop |

Not captured: the post-catch KEEP/SELL catch card (it was hidden again before a screenshot could be
taken), the rare-catch spectacle banner, and a Legendary or Mythic gacha result.

## What the screens show that the code-only report missed

- **The dock icons are good.** The `DockArt` frame drawings read as painted icons at desktop size.
  The "no icons" problem is the emoji (weather), the letters and the "X" close glyphs, not the dock.
- **Item thumbnails are 3D renders**, not letters, wherever a model exists (backpack, rods, baits,
  shop, gacha).
- **The Shop tab already has per-offer colours** (purple shrine, green crate, blue merchant, teal
  Robux). The other tabs do share one dark card.
- **Rarity does show** on backpack slot borders and Index names. Inside cards it is still weak.

## Visual bugs seen in the captures

1. **The weather / forecast / "Next: Update" stack draws above the panel and every modal.** On
   desktop it covers the panel title (03, 05-13) and sits on top of modal dimmers (04, 14, 17, 18).
   On phone it covers most of the panel's tab bar (31, 33) and the handbook title (32).
2. **The reel meter overlaps the dock tray** (21).
3. **The Robux Store subscription button reads "50 Robux / /month"**, with a doubled slash (13).
4. **An empty green-outlined toast box** shows at the top while the line is out (19).
5. **The notification opt-in card has a column of four stray rivets** down its left edge (22).
6. **Phone:** Deckhand Wren's speech bubble overlaps the weather banner. The next-step card covers
   the quest panel header (30). The backpack shows only a sliver of one grid row (31).
7. **Console:** `rbxassetid://203785492 failed due to: Asset type does not match requested type`
   (six times at startup). The id is not in `src/` or `tools/`, so it comes from an instance in the
   place (Studio-built content), not from code.
8. The Mutation Index showed 0/180 although mutated creatures were owned. This is most likely
   because `DevCommand GrantCreature` skips the Index bookkeeping, so it is probably a test
   artifact, not a bug.

## Bug fixes (2026-12-11)

These were verified in a Studio playtest at 1528x772 and on the iPhone 7 preset. Each line gives the cause, the file and the after-capture in `bugfix-check/`.

1. **Weather/forecast/"Next: Update" stack over the panel and modals.** The LiveEvent ScreenGui shared the HUD's DisplayOrder 10 and is now 9 (`LiveEventController.luau`). Captures: `a`, `b`.
2. **Reel meter on the dock tray.** The meter was centred at 78% of the screen height; it is now anchored 10 px above the tray (`ReelController.luau`; measured meter bottom 600, tray top 610). Capture: `f`.
3. **"50 Robux / /month".** `DisplaySubscriptionPeriod` already includes the slash, which is now stripped (`StorePage.luau`). Capture: `c`.
4. **Empty outlined toast box.** The toast's UIStroke never faded; it now fades with the text (`HUDController.luau`). Captures: `d`, `e`.
5. **Stray rivets down the opt-in card.** `Kit.Trim`'s four corner plates were laid out by the card's UIListLayout. The content now sits in an inner frame. The same fix was made to the phone next-step card in `SidebarController.luau`, where the plates had pushed the title down; that was the "next-step card over quest header" overlap. Capture: `g`.
6. **Phone overlaps.**
   - Wren's world speech bubble is off on phones, because the sidebar card already shows the same hint (`HubNpcController.luau`). Her name tag can still sit near the weather banner depending on the camera. Capture: `h`.
   - The backpack grid went from 34 to 100 design px (a full row plus part of the next). The sort/filter bar is two rows on phones, and the footer strip is hidden on the Backpack tab only (`ManagementPanel.luau`). Captures: `i`, `j`.

Still open: the `rbxassetid://203785492` "Asset type does not match" error. No instance in the Server or Client tree references that id, so it is probably loaded by a plugin or core script rather than by the place.

## Redesign pass and review fixes (2026-12-12)

The lagoon redesign (`reports/Reel It In UI redesign.md`, steps 1-2 plus the screen migration) is in: `UI/Tokens.luau`, the role-painted lip buttons and rarity frames in `UI/Kit.luau`, and every HUD, panel, modal and social screen moved onto them. An independent design review (fresh reviewer, given the code, the plan and the captures) then found 18 issues; the fixes:

- **Button text was tinted into its own button.** A UIGradient on a TextButton multiplies its text too, so the lip gradient turned white labels into the face colour (small labels looked smeared). `Kit` now puts the face colour in `BackgroundColor3` and keeps the gradient to brightness multipliers; the outline thins with text size.
- **Backdrops left a strip under the top bar.** `Kit.CoverTopInset` stretches modal and leaderboard backdrops over the inset, re-measured when the top bar loads.
- **Sun only for Gold.** Active tabs and the selected slot moved off Sun (Lagoon tab with an underline; Foam/Ink ring that keeps the rarity rim visible); the Shop tile is Sun (it is where Gold is spent); Brass is trim only.
- **Rarity never by colour alone.** Backpack slots show a tier letter and 7-8 px pips (pips at the slot bottom, clear of the model); rarity and mutation are separate pills; the Rod Shrine card no longer gets Epic pips from its colour; mutation badge colours moved off the rarity hues; the bite "!" is always Foam with a rarity-coloured glow.
- **Phones.** Tabs, chips, featured actions and close buttons are at least 46 px; dock labels are 14 px (BAG / RODS / BAIT / POND / INDEX / SHOP); the filter chips fold behind a Filter toggle; Teleport collapses everywhere and opens as a flyout on phones; CAST greys out while a panel is open.
- **One close button** (`Kit.CloseButton`) on every panel and modal; Handbook body text 18 px on desktop; prices read "1.14M Gold".

Verified in playtests on desktop (1528x772) and the iPhone 7 preset (666x374): `[ReelItIn] Server ready`, no script errors; a code scan found no clipped text and no button under 46 px on the phone backpack; the bite "!" colour and the reel meter's rarity chip checked on a real Epic bite. Not covered: Reduced Motion, the gacha reveal, the Odds and Settings modals after the close-button swap, and the full-backpack / Hot Springs unlock states.
