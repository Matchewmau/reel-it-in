# UI declutter pass (2026-12-19)

Branch `feat/audit-fixes-retention` (head c786a79), uncommitted. Owner ask: panels are overcrowded with words; put long text behind one consistent button that opens a clean sheet. Screenshots are in `research_notes/Build/ui_declutter/` (`before_*` / `mid_*` / `after_*`; phone = iPhone 7 preset, 666 x 374, AutoScale floor 0.72; desktop = 1526 x 721).

## The Details component (UI/Kit)

Built once, used on every screen that needs it.

- `Kit.DetailsButton(props?, text?) -> TextButton` (`src/client/UI/Kit.luau:1108`). Lagoon role button with a round "i" mark and a caption label (default "DETAILS"). Height 30 on desktop, `Kit.Compact.ButtonHeight` (46) on phones; width hugs the label.
- `Kit.DetailsSheet(host) -> { Open(title, sections), Close(), IsOpen(), Overlay }` (`Kit.luau:1166`). An overlay inside `host` (ZIndex 300) so it never closes the panel or modal below it (Modal.luau allows one modal at a time, so this is not a Modal). Abyss card with a Brass rim, max 440 x 460, a title, a close X, a scrolling body of Brass section headings and "•" Foam caption lines, and a GOT IT button. X, GOT IT and a tap on the backdrop close only the sheet; a gamepad selects GOT IT. The card fits its content (`fitCard`, `Kit.luau:1261`): short sheets are short, long ones stop at the host height and scroll.
- `export type DetailsSection = { heading: string?, lines: { string } }`.
- Panel rows: `ManagementPanel.Row.details: RowDetails?` (`ManagementPanel.luau:98`, `{ label?, title, sections }`) draws a DetailsButton under the row's subtitle and opens the panel's single shared sheet (`View.detailsSheet`, made on first use). `sameStructure` compares it, so live refreshes pick up new figures.
- Odds sheets: `OddsModal.OddsSheet.details` + `detailsLabel`; the sheet's one-line intro and the button share the first row (`addIntroRow`, `OddsModal.luau:470`).

Labels used: HOW PITY WORKS (Rod Shrine, Bait Crate, Blessings), WHAT CHANGES THESE (Catch Odds), HOW IT WORKS (Mutation Index, Challenge Tides), WHAT RESETS? (Tide Reset), TIER PERKS (baits), WHAT YOU GET (Angler's Club, rod finishes).

## Known issues from the brief

| # | Panel | Before | Fix | Where | Verified |
|---|---|---|---|---|---|
| 1a | Odds sheets | "0.29445%" crowded the Mythic pill; up to 5 decimals | `Format.Odds`: 3 significant figures, at most 2 decimals; under 0.005% one significant figure (0.0049 -> "0.005%"); trailing zeros trimmed | `src/shared/Util/Format.luau:83` | Lune: 52.38 -> 52.4%, 0.29445 -> 0.29%, 0.0021 -> 0.002%, 99.996 -> 100% |
| 1b | Rod Shrine / Bait Crate / Blessings odds | three pity meters, a pity notes block, long-run rates and boosts all on the sheet; the pip column squeezed names on phones | one PITY: GUARANTEED WITHIN card (per tier: bar + "n to go"), explanations behind HOW PITY WORKS, the subtitle strip folded into the first row, pip column dropped on phones, row height 28 -> 22, outcome names 15 -> 16 (15 drew 10.8 pt on phones) | `OddsModal.luau:398` (pity card), `:335` (pips), `:470` (intro row), `:586`; `CatchOdds.luau:233` | iPhone 7: `before`: `research_notes/Build/playtest_integrated/04_desktop_rod_shrine_odds_pity.jpg`; `mid_iphone7_shrine_odds_pity_card.jpg`; `after_iphone7_rod_shrine_odds.jpg` (outcome rows now on screen), `after_iphone7_how_pity_works_sheet.jpg`; scanner 0 issues |
| 2 | Deckhand Wren | speech bubble sat partly behind the weather chip | each frame near the player, the bubble and the name card are projected to the screen and tested against the top chips (`WeatherHolder`, `WeatherForecast`, `LiveEventChip`, rects cached 0.25 s, 10 px margin); a bubble that would land on a chip fades out, a name card that would is hidden | `HubNpcController.luau:1058`, `:1138` | phone + desktop: Wren's tag reported `Enabled = false` while under the chips (`after_desktop_wren_tag_hidden_under_chips.jpg`, `after_iphone7_hud_toasts_between_columns_wren_tag_hidden.jpg`); bubble path not seen live (the guide's bubble only shows while you stand next to Wren with the guide open) |
| 3 | One Water Challenge Tide refusal | "this run fishes only one water", no fix button | message is the rule ("Challenge Tide: Fish only in The Abyss, with Krill Paste or a bare hook."), server sends `suggestedTravel = <water>`, the client offers a one-tap "Go to The Abyss" (and "Fish with bare hook" when the rule refuses the bait) | `Prestige.luau:741`, `FishingService.luau:576`, `ReelController.luau:1241` | remote: Cast in Freshwater under OneWaterSaltwater returned `reason = ChallengeRule, suggestedTravel = Saltwater` and that message; phone screenshot `after_iphone7_one_water_refusal_go_button.jpg` (taken before the button was renamed from "Go fish"; the "Go to {water}" label is analyzer-clean but not re-screenshotted) |
| 4 | TideReset(true, NaN) | answered "Your Tide level changed…" | `expectedLevel` must be a finite, non-negative integer, else "Invalid request." | `PrestigeService.luau:173` | remote: NaN, 1.5, -1, inf, "3" all returned `Invalid request.` |
| 5 | Guide finale card | tapping PULL MY ROD! twice closed the card without pulling | Modal backdrop ignores taps for 0.45 s after opening (`SCRIM_GRACE_SECONDS`) and gained `SetScrimCloses`; the finale turns backdrop-close off (X still closes); the button text was 14 (Kit.Button default) and is now `Text.Button` | `Modal.luau:78`, `WelcomeBack.luau:229`, `:181` | iPhone 7: two backdrop taps left the card open (`after_iphone7_finale_scrim_taps_ignored.jpg`), then PULL MY ROD! closed it and the gacha reveal ran |

## Sweep findings and fixes

Scanner: a Client-side walk of every visible TextLabel/TextButton flagging `TextFits = false`, effective size under 11 pt (TextSize x every UIScale), and text over 110 characters. Run per panel, scrolling every list.

| Panel | Before | Fix | Where |
|---|---|---|---|
| All panels, phone | the centred panel (84% height) covered the dock, so tab icons sat under the panel | phones: the panel anchors just above the dock (`Const.PANEL_DOCK_GAP`, `PANEL_COMPACT_HEIGHT`) | `HUDController.luau:4272`; `before_iphone7_panel_covers_dock.jpg` vs any `after_iphone7_*` panel shot |
| Toasts | desktop: the handbook toast covered the Shop sign; phone: 420-wide toasts ran over the guide card | while a panel is open toasts sit on the panel's bottom edge (`Fn.placeToasts`); 330 wide on phones | `HUDController.luau:433`, `:325`; `before_desktop_shop_toast_over_sign.jpg`, `after_desktop_shop_toast_at_panel_bottom.jpg` |
| Backpack featured card | "Sell 289,630 Gold" clipped to "Sell..." (phone and desktop) | `Format.Compact` ("Sell 290K"; exact value stays on the card and in the sell toast) | `Format.luau:36`, `HUDController.luau:897`; `after_desktop_backpack_sell_compact.jpg` |
| Count badges (dock NEW) | 20 px tall for a 16 px caption | height `max(20, Caption + 6)` | `Kit.luau:814` (the scanner still flags NEW: AutomaticSize rounding, looks fine) |
| Shop rows | Rod Shrine / Bait Crate subtitles were sentences about the odds sheet | "A random rod per pull. Epic+ guaranteed within 50." / "Random bait, up to Starlight Roe. Restocks in m:ss." (odds stay one tap away on Odds & Pity) | `HUDController.luau:1571` |
| Baits | 117-164 char cards (description + "Rare tier: Uncommon+ only · +10% mutations · heavier ×1.10 · fish 10% slower"); the merchant deal said 20% three times | card = the bait's own effect; tier perks behind TIER PERKS; merchant: no "% OFF" pill (ribbon keeps it), "Now 32,000 Gold (was 40,000) · New deal in 13:52"; Catch Odds row "Your chances on the next cast, right now." | `HUDController.luau:1148`, `:1212`; `before_iphone7_baits_merchant_triple_discount.jpg`, `after_iphone7_baits_tier_perks_button.jpg` |
| Pond | footer, header and slot rows repeated income and counts in long sentences | "Fish 1/8 · Slots 8/14 · 1 species", "Place a fish here to earn Gold/s.", "Pond passes: +2 slots each. In the Robux Store.", footer "1 species in your pond · Epic+ fish glow"; travel footer "Reel in your line first. 3 s between trips." | `HUDController.luau:1544` and neighbours; `after_iphone7_pond_panel.jpg` |
| Fish Index | the count appeared four times (tag, pill, bar, footer) plus a two-line paragraph | bar "2 / 64 species", one line "Milestones pay Gold and permanent Luck. Secret fish: 1/3.", Luck pill only once earned, footer "2/64 discovered" | `HUDController.luau:1811`; `before_iphone7_fish_index_count_x4.jpg`, `after_iphone7_fish_index_summary.jpg` |
| Index milestones | quality tag and bar both "2/3"; the Secret Keeper card was 248 characters and clipped | count only on the bar; secret note "Secrets don't count toward other milestones." | `HUDController.luau:1894`; `before_iphone7_index_milestone_count_x2.jpg` |
| Mutation Index | five caption lines, one 119 characters | two lines (Permanent Luck +x%, Title) and HOW IT WORKS (tiers, Luck split and cap, next title); "?" marks on the phone picker were 10 pt, now Caption | `ManagementPanel.luau:3291`, `:2868`; `after_iphone7_mutation_index_how_it_works.jpg`, `after_iphone7_details_sheet_mutation_index.jpg` |
| Tide Reset | 297-character "What a Tide Reset does" card (clipped) and a three-sentence status | card: "Needs 10 Gold pond slots. This run is worth N Tide Pearls so far. / Next Pearl: X more Gold." + WHAT RESETS? (Resets / Keeps incl. Keepsake, Seed Purse, Foundations / You get); the armed confirm still names the loss in place | `TidePage.luau:428`; `before_iphone7_tide_reset_card.jpg`, `after_iphone7_tide_reset_card.jpg`, `after_iphone7_what_resets_sheet.jpg`, `after_desktop_tide_details_sheet_fitted.jpg` |
| Challenge Tides | header was two long sentences + rules | "Pick one rule for a whole run." + HOW IT WORKS; rule rows "Reward: "X" title + trim." | `TidePage.luau:358` |
| Tidekeeper's Exchange / upgrades | "Not bought yet." / "not bought yet" next to a Lv 0/N pill; 119-char Keepsake and Auto-Appraiser text | dropped the duplicate; shorter Keepsake / Auto-Appraiser / header copy | `TidePage.luau:554` and `shopEffectText` |
| Robux Store | Angler's Club card 402 characters (clipped), finish cards ~205 | Club: "Club tag, the Aurora Spire rod and daily bait. No Gold, Luck or odds. / Renews monthly until you cancel." + WHAT YOU GET (full text, perks, billing); finishes: the short finish line + "Cosmetic only: no stat changes." + WHAT YOU GET. Price, "Robux · monthly", renewal and random-item odds stay on the card | `StorePage.luau:342`, `:368`; `before_iphone7_store_club_402_chars.jpg`, `after_desktop_store_club_summary.jpg`, `after_desktop_store_what_you_get_sheet.jpg` |
| Guide finale | copy | "You know the loop: catch, place, sell, grow." | `WelcomeBack.luau` |

Checked and clean on the iPhone 7 preset (scanner 0 issues, screenshot): HUD, Quests pop-up (Next Goals, Daily), Settings, Leaderboards, Travel flyout, Shop, Baits, Pond, Fish Index (summary, Mutation Index, milestones, Titles, Gear Style), Tide page, Store, Rod Shrine odds + HOW PITY WORKS. Desktop: finale card, Backpack, Store + sheet, Shop, Tide + sheet, HUD with Wren.

## Disclosures kept in view

Odds and pity remain on the purchase screens: every odds sheet still lists every outcome with its chance and the per-tier pity counters on the sheet itself; only the explanation of how pity works moved behind HOW PITY WORKS. Shop prices, the Robux price, "monthly" and the renewal line stay on the cards.

## Verification

- `rojo sourcemap`, `luau-lsp analyze` (strict): 0 errors. `selene src`: 0 errors, 0 warnings. `stylua` on the 15 changed files; `stylua --check` clean.
- Lune `luau.compile` over all of `src/`: "All files compile." No new top-level locals in HUDController (new values went into `Const` / `Fn`); ReelController's new lookup is inline for the same reason.
- `lune run tools/sim/economy.luau`: "All config checks passed." (including the Challenge Tide `ChallengeAllows` checks; only the refusal message text changed).
- Playtests: iPhone 7 preset (set in Edit before play) and desktop; every playtest stopped; `StopSimulationAsync()` run, device back to `default`. Place not saved, `StudioSavesEnabled` untouched.

## Left / not done

- Not swept: PondFullModal, Learn the Ropes pages, Logbook and Expedition pages, creature detail card beyond the featured card, catch card, welcome-back (offline) card, Shoal chip, Bait Crate odds sheet (shares the shrine sheet code), Titles Wear/Claim flows. No changes were made to them.
- The "Go to {water}" button label was not re-screenshotted after the rename; one tap of the old "Go fish" label during the test did not appear to move the character (possibly the travel cooldown), so the one-tap travel itself is unverified.
- Wren's name card toggles at 4 Hz with no hysteresis; at the exact edge of a chip it could blink while the camera moves. Not seen in testing.
- Some config descriptions still run long on phones (bait descriptions up to ~160 characters, Pond Expansion 125, Index milestone descriptions); they are server/config text and were left as is. "Any water." in bait text repeats the water pill.
- The scanner still flags the dock NEW badge as not fitting; visually it is fine.
- The handbook toast ("New here? Tap ? for Step 7...") still appears after the guide is finished (pre-existing logic, not changed).
