# Studio test pass 2 (2026-12-19)

Branch `feat/audit-fixes-retention` (head 31c3915 plus the uncommitted edits below). Studio place
"Reel it in" (placeId 82051242749395), `rojo serve` connected, edits confirmed synced before each
play. Phone checks on the iPhone 7 Device Simulator preset (667 x 375, low-end profile, so Low VFX
is forced on), desktop checks at 1526 x 721. Screenshots: `research_notes/Build/studio_pass2/`.
Text checks were done with a script that walks every visible TextLabel / TextButton and flags
text that does not fit (`TextFits`), text drawn under 11 pt after every UIScale, and lines over
110 characters. The place was not saved; `StudioSavesEnabled` stayed off; nothing was committed.

## Results

### 1. Declutter

| Panel | Result | Evidence |
| :--- | :--- | :--- |
| Handbook toast after the guide is done | FAIL -> FIXED | `HUDController` `Fn.maybeShowHandbook` returns once `GoalTracker.GuideComplete`. After `CompleteGuide`, opening Baits shows no "Tap ? for Step 7" toast (`p2_iphone7_baits_after_guide_no_handbook_toast.jpg`). |
| Deckhand Wren name card flicker | FIXED, NOT OBSERVED | `HubNpcController`: 14 px hysteresis on the chip-overlap test while hidden, and a 0.4 s minimum hold between show/hide. Code and analyzer only; no camera sweep was run past the chips. |
| Pond Full window | FAIL -> FIXED | Option buttons drew at 10.1 pt; now `T.Text.Button` (14 pt on the phone) with compact figures: "Unlock slot 5: 150K Gold", "Pond Expansion I: +2 slots · 99 Robux", "Master Aquarium: +2 slots · 199 Robux", "Swap a fish out". No issues in the scan (`p2_iphone7_pond_full_before.jpg` / `_after.jpg`). |
| Learn the Ropes pages | FAIL -> FIXED | Page bodies cut to two short lines; long help moved behind a Details button (HOW TO REEL on page 1, BAIT & WATER on page 6). First placement (a row under the reward) fell below the fold on the phone, half drawn and not tappable, so the button now sits in the step row next to the state chip. Verified on iPhone 7 and desktop: button visible, tap opens the sheet, GOT IT closes it (`p2_iphone7_guide_after.jpg`, `p2_iphone7_guide_how_to_reel_sheet.jpg`, `p2_desktop_guide_after.jpg`). |
| Logbook page | FAIL -> FIXED (re-scan NOT TESTED) | 208-character footer replaced by one line plus a HOW IT WORKS Details sheet (stamps, pages, seasons). Before: `p2_iphone7_logbook_*.jpg`. A fresh Studio profile hides the Logbook, so the after state was not re-screened. |
| Expedition page | FAIL -> FIXED (re-scan NOT TESTED) | 267-character footer replaced by a HOW IT WORKS sheet (steps; Secret Compass with the guaranteed-bite count); locked text and subtitle shortened. Before: `p2_iphone7_expeditions_before.jpg`. Not re-screened (needs Tide 3 state again). |
| Creature detail card (Backpack) | FAIL -> FIXED | A stacked name ("Void-Touched Golden Albino Abyssal Angler") was cut off, losing the species. Rows now carry `shortTitle` (the species); the featured card falls back to it when the full name does not fit; mutation icons and the multiplier stay on the card. The grid "+2" mutation badge drew at 7.2 pt; now Caption size. Verified on iPhone 7 (`p2_iphone7_backpack_stacked_after.jpg`). |
| Catch card | FAIL -> FIXED | Worst case forced into the card on iPhone 7: name cut, detail line cut, "SELL FOR 999,999g" lost its first letters (`p2_iphone7_catch_card_worstcase_before.jpg`). Now: the name shrinks to the Caption floor (was 11, about 8 pt) and falls back to the species when a stacked name still does not fit; the detail line drops the rarity (it is on the pill) and, when a Perfect bonus shares the line, shows the mutation value only; the sell button reads "SELL 999.9K" / "SOLD +1.2K" (exact sum stays in the toast). Forced strings re-checked on iPhone 7 and desktop: all fit (`p2_desktop_catch_card_forced.jpg`). The fallback runs inside `showCatch`; a real catch with a long stacked name was not reeled in play (NOT TESTED end to end). Share button fits (33 x 33). |
| Welcome-back card | PASS | `SetAway` 5 h 20 m / 123.46M Gold: every line fits, nothing under 12 pt (`p2_iphone7_welcome_back_before.jpg`). |
| Notification opt-in card | FAIL -> FIXED (re-run NOT TESTED) | Body was 122 characters on three lines; now 94 on two. It also opened behind the welcome-back card and could time out unseen; it now waits while any Modal pop-up is open (`SocialController`, `Modal.IsAnyOpen`). |
| Shoal chip + haul bar | PASS | "SHOAL RUN at the River · 2:58" / "Haul 0/8 · Bites come sooner there", 12 pt, no overlap with the weather chip (`p2_iphone7_shoal_chip_optin.jpg`). |
| Bait Crate odds | PASS | Every row 12 pt, rarity pills, both tables total 100%, pity "Epic+ guaranteed in 20 crates" and the rounding note visible (`p2_iphone7_bait_crate_odds*.jpg`). |
| Bait descriptions | FIXED | Bait rows and the Merchant deal drop the leading "Any water." / "Freshwater only." (the water pill already says it); the TIER PERKS sheet keeps the full text. |
| Index milestone cards | FAIL -> FIXED (re-scan NOT TESTED) | Four-item rewards ran to three lines (up to 150 characters). Cards now list two reward items and "+N more", with a WHAT YOU GET sheet holding the full list. The fresh Studio profile hides the Index dock button, so the after state was not re-screened. |
| Cast refusal prompt | FAIL -> FIXED | Message drew at 10.1 pt; now Caption on phones (12 pt), verified with the Earthworm-in-the-Abyss refusal (`p2_iphone7_cast_help_after.jpg`). |

### 2. One Water "Go to {water}"

PASS. Tide 3 -> `ChooseChallengeTide("OneWaterSaltwater")` -> `TideReset(true, 3)` (Tide 4, 70 Pearls, rule
active). At the River, CAST showed "Challenge Tide: Fish only in The Abyss, with Krill Paste or a bare
hook." with "Go to The Abyss" (`p2_iphone7_one_water_refusal_go_to_abyss.jpg`). Tapping it fired the
button and the toast "Welcome to The Abyss! Walk to the water and cast."; the character ended 4.2 studs
from `TravelPoints.Saltwater`. The next CAST there was refused for the equipped Earthworm with an
"Equip Krill Paste" one-tap fix, so the rule takes two taps (travel, then equip). One earlier tap did not
move the player and left no toast; it was not reproduced (possibly the 3 s travel cooldown after a
scripted teleport a few seconds before). Follow-up idea, not built: send `suggestedBait` with the One
Water refusal so one tap can equip and travel.

### 3. Pond trims

PASS. New Studio-only QA command `DevCommand GrantStyle { styleId }` (Logbook pieces into
`profile.logbook.cosmetics`, Challenge trims into `profile.titles.owned[titleId]`; unknown or non-string
ids refused). All six trims granted and worn with `EquipStyle`. Bad input refused: unknown style,
a trim id under the Bobber kind ("Unknown style."), a table kind ("Invalid request.").

| Total slots | Style | Water | Trim | Shot |
| :--- | :--- | :--- | :--- | :--- |
| 4 | MistTrim | 46.0 | 48.8 (8 parts, Low VFX) | `p2_iphone7_trim_mist_4slots_lowvfx.jpg` |
| 9 | SunTrim | 70.0 | 72.8 | `p2_iphone7_trim_sun_9slots_lowvfx.jpg` |
| 14 | FrostTrim | 70.0 | 72.8 | `p2_iphone7_trim_frost_14slots_lowvfx.jpg` |
| 18 (both passes) | DriftwoodTrim | 70.0 | 72.8 | `p2_iphone7_trim_driftwood_18slots_lowvfx.jpg` |
| 9, desktop | SunTrim | 70.0 | 16 parts (full look) | `p2_desktop_trim_sun_9slots_full.jpg` |

The trim follows the growth tween: sampled mid-tween at 50.7 / 53.5 and 64.8 / 67.6 (water / trim),
always water + 2.8. `EquipStyle("PondTrim", "")` removes the model; wearing another style rebuilds
it. Low VFX on is the phone run (8 parts: band and caps), off is the desktop run (16 parts); the live
toggle was not flipped in one session because the iPhone preset forces Low VFX.

### 4. Two-player test

NOT TESTED. The Studio MCP can start only a solo playtest (`start_stop_play` has no player count) and
`StudioTestService` offers no multi-client start from Luau, so a Clients and Servers session has to be
started by hand: Test tab > Clients and Servers > Players: 2 > Start. Then, with `/admin` from either
client (Studio makes everyone admin):

1. Each client sees the other's rod (and finish), bobber and line style, title tag over the head, and
   pond trim (`/admin` has no style grant; use `DevCommand GrantStyle` from the client's command bar,
   then `EquipStyle`).
2. Show Off a fish on client A: client B sees the fish in A's hands and the card over it.
3. `DevCommand StartShoal { zone = "FreshwaterRiver" }`, both fish the River: the haul bar counts both
   players' catches.
4. `/admin fish AbyssalAngler 8 Golden` is a grant, not a catch; for the ride-along a real Mythic or
   Colossal catch is needed (Starlight Roe raises the odds): the other player within 60 studs gets
   `RideAlongLuckPct` and the pill.
5. Travel > Player Hub > the other player's pond: arrive at their Spawn facing the water.
6. Both players in one zone for 20 s: `CoopAnglers` / `CoopSummonProgress` rise; a third player is
   needed for the Storm summon (3 anglers), so run it with Players: 3.

### 5. Performance (iPhone 7 preset)

Scene: Storm, a shoal running, my pond at 18 slots with 18 mutated Mythic / Legendary fish (up to
three mutations each), camera 39 studs from the water. Studio runs server and client in one process on
the desktop CPU, and the Device Simulator emulates the screen and the low-end profile, not a phone
CPU or GPU, so these are relative numbers, not device frame times.

- LibMP capture (MicroProfiler): CPU frame avg 18.4 ms, p50 17.0, p95 28.2, max 29.3 ms (32 frames; the
  unfocused Studio window captured only ~8 frames/s).
- Game scopes per frame: `RII.PondSwim` 1.65 ms (includes `RII.CreatureJoints` 0.21), `RII.Waterfall`
  0.18, `RII.FishingVisual` 0.16, `RII.AmbientDecor` 0.09, everything else under 0.05; about 2.4 ms in
  all. The pond loop already batches moves with BulkMoveTo.
- Aura cap holds: 12 of 18 fish draw auras (`MaxAuraFishPerPond`), 119 particles/s for the pond. With
  the camera 94 studs away no pond aura draws (Low VFX distance 45).
- Whole scene: 3,540 parts in Workspace, 77 enabled emitters at 478 particles/s (storm, shoal, falls,
  pond), 61 lights, 77.9k instances.

No change made: nothing was a clear, safe win. Two candidates for the owner: the pond's 119/s sits a
little over the ~100/s mobile budget used for the Ember Grotto (a Low VFX cap of 8 aura fish would give
about 80/s), and the 18 pond fish name cards crowd the phone screen at close range
(`p2_iphone7_busy_pond_18fish_storm.jpg`). A real device check is still needed (Shift+F2 / MicroProfiler
on a low-end Android and an older iPhone).

## Files changed

- `src/client/Controllers/HUDController.luau`: handbook toast after the guide; `Fn.baitCardText`;
  milestone cards cap rewards at `Const.MILESTONE_REWARD_PARTS` (2) with a WHAT YOU GET sheet;
  Backpack rows carry `shortTitle` (`Fn.speciesName`). No new top-level locals.
- `src/client/UI/ManagementPanel.luau`: `Row.shortTitle`; the featured card falls back to it.
- `src/client/UI/MutationIcon.luau`: "+N" badge at Caption size.
- `src/client/Controllers/HubNpcController.luau`: Wren title-card hysteresis.
- `src/client/UI/PondFullModal.luau`: shorter options, button text size.
- `src/client/UI/GuideModal.luau`: shorter pages, `more` Details sheets, Details button in the step row.
- `src/client/UI/LogbookPage.luau`, `src/client/UI/ExpeditionPage.luau`: HOW IT WORKS sheets.
- `src/client/Controllers/ReelController.luau`: catch card name fallback and Caption floor, shorter
  detail line, compact SELL / SOLD caption, cast-help message size.
- `src/client/Controllers/SocialController.luau`: shorter opt-in text; waits out open pop-ups.
- `src/server/Services/DevService.luau`: Studio-only `GrantStyle` (not in `Admin.LiveCommands`).

## Checks run

`rojo sourcemap`, `luau-lsp analyze` (0 errors), `selene src` (0 / 0 / 0), `stylua` on the changed
files (check passes), Lune compile of all 11 changed files, `tools/test/*.luau` (datasession, gearstyles
37, migration 82, presence 11, receipts 82, referral 54, social 34: all pass),
`lune run tools/sim/economy.luau` (exit 0, 562 checks ok, "All config checks passed."). Console in every playtest: `[ReelItIn] Server ready`, no
script errors (only the expected ConfigService "not found" lines and the pre-existing
`rbxassetid://203785492` asset-type warnings, which are not in `src/`). Playtests stopped; the Device
Simulator was stopped (`StopSimulationAsync`; QualityLevel / EditQualityLevel still Level12).

## Owner steps that need a published place or real accounts

- Run the two-player checklist above (Clients and Servers, 2 then 3 players).
- Profile on a real low-end phone (pond at 18 fish with auras, Storm, shoal).
- Re-check the Logbook, Expedition and Index milestone pages on a phone with a progressed save (the
  Studio in-memory profile hides them).
- Notification opt-in after a welcome-back card in a live server (Studio shows the card without Roblox's
  prompt).
