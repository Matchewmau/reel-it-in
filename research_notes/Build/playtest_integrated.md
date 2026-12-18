# Integrated Studio playtest: feat/audit-fixes-retention

Date: 2026-12-19. Branch `feat/audit-fixes-retention`, head 3490531 plus the fix below (uncommitted).
Place "Reel it in" (placeId 82051242749395), Studio playtests driven through Studio MCP; Rojo was
connected and the synced sources matched disk (ShoalService, Glossary, GearStyles present;
HUDController 4536 lines, PondService 983 lines). Studio in-memory profiles only:
`StudioSavesEnabled` was never set and the place was not saved.

Four playtests: one desktop session (all remote and UI checks), then three on the **iPhone 7**
Device Simulator preset (666 x 374, the smallest phone in the list), set in Edit mode before play.
After the last one: `StopSimulationAsync()` (device back to `default`; quality was Automatic before
and after).

Screenshots are in `research_notes/Build/playtest_integrated/` (named below).

## Totals

| Result | Count |
| :--- | :--- |
| PASS | 41 |
| FAIL (fixed and verified again) | 1 |
| NOT TESTED in Studio | 9 |

## Bug found and fixed

**B1. Non-finite numbers (NaN, inf) got through the admin and QA commands and reached save data.**
In Luau `tonumber("nan")` is NaN and `tonumber("inf")` / `tonumber("1e999")` is inf. Every range
check like `amount <= 0 or amount > 1e12` is false for NaN, so it passed. Seen in play:
- `DevCommand GrantCreature { ratio = NaN }` -> ok, and the saved creature had `weight = nan`.
- `DevCommand SetTide { level = NaN }` -> ok, and the Tide level went to 0 (`math.max(0, NaN)` = 0).
- `DevCommand SetOffline { gold = NaN }` -> ok. `GrantGold { amount = NaN }` -> ok, and it fired
  `AdminGrant` with `gold = NaN` (DataService.AddGold refused the Gold itself).
- Live servers too: `AdminService.parseNumber` passed `tonumber(token)` straight through, so
  `/admin fish X nan`, `/admin tide nan`, `/admin clock nan`, `/admin weather Storm inf` and
  `/admin offline nan` would write the same values into real saves.

Fix (two layers, no economy value changed):
- `src/server/Services/AdminService.luau:63`: `parseNumber` returns nil for a NaN or infinite
  number, so the chat command gets its normal "bad number" answer.
- `src/server/Services/DevService.luau:94` (new `hasNonFiniteNumber`) and `:203`: `DevService.Run`
  refuses any options table that holds a NaN or infinite number ("Numbers must be finite.") before
  any command runs. This covers the remote and the `/admin` path, and any command added later.

Verified after the fix (iPhone 7 playtest): `GrantGold {amount = NaN}`, `SetTide {level = NaN}`,
`GrantCreature {ratio = inf}` each return "Numbers must be finite."; `GrantCreature {ratio = 2}`
still ok. Toolchain: `rojo sourcemap` ok; `luau-lsp analyze` 0 errors, 0 warnings; `selene src`
clean; `stylua --check` clean on both files; `lune run tools/sim/economy.luau` "All config checks
passed." The `/admin` chat path itself was not typed in chat (no TextChatService input from MCP);
its parser change is covered by the analyzer and by the DevService guard it calls into.

## Checklist

### 1. Server start and HUD
| Item | Result | Evidence |
| :--- | :--- | :--- |
| Server starts, no script errors | PASS | `[ReelItIn] Server ready`, no errors in all four sessions |
| HUD loads | PASS | `01_desktop_hud_fresh.jpg`, `12_iphone7_hud_fresh.jpg` |
| Warnings recorded | PASS | ConfigService "Config value not found" for LuckMultiplier, GoldMultiplier, MutationMultiplier, EventCalendar, UpdateSchedule, HudQuestsMode (expected: no Configs published); `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` x6 (not referenced in src/; avatar or plugin side, as the audit noted); `assetdelivery ... hash=bc3cfb0b... No asset content representation found` x3 (same); `[FishingService] ... impossible reel time (0.73s)` came from my own too-fast reel test |

### 2. Core loop
| Item | Result | Evidence |
| :--- | :--- | :--- |
| Travel, cast, bite, reel, catch | PASS | Teleport Freshwater ok; Cast ok; ReelFinish caught WhiskeredBullhead (c1), AlligatorGar (c3) |
| Bite carries no `speciesId` for an undiscovered fish | PASS | Bite keys: castId, rarity, combo, known=false, reel, motion. Also a forced Secret bite (`SetSecretPity Freshwater 999`): rarity Secret, known=false, speciesId nil; the catch was AuraFarmer and reset Freshwater pity to 0 |
| Place, sell, refusals | PASS | PondPlace ok; selling a placed fish "Remove it from your pond before selling."; resell "You don't own that fish."; NaN uid or slot "Invalid request."; slot 99 "That slot is locked." |
| Cancel at the bite (race) | PASS | CancelCast while Biting -> `{ok, baitRefunded=true, lostBite=true}` (Common bait), FishingState Idle, late ReelFinish "No fish on the line.", next Cast ok. With Amethyst Lure (premium): `baitRefunded=false, lostBite=true`, bait count dropped by one, as the bait rule says |
| Cancel while Waiting | PASS | ok, baitRefunded=true |
| Reel anti-cheat | PASS | ReelFinish before the bite / wrong castId "No fish on the line."; too fast -> outcome "Rejected"; repeat refused |

### 3. Economy (owner retune)
| Item | Result | Evidence |
| :--- | :--- | :--- |
| 4 free slots | PASS | fresh snapshot slotsUnlocked = 4 |
| Slot prices to 14 | PASS | measured 5:150k (guide run), 6:600k (Next Goals "Pond slot 6 (600,000)"), 7:~4M, 8:12M, 9:38M, 10:300M, 11:1.2B, 12:3.5B, 13:8.5B, 14:19B |
| Cap at 14 Gold slots | PASS | 15th BuySlot "All Gold slots are unlocked." |
| Passes to 18 | PASS | both passes 18; MasterAquarium off 16; PondExpansionI off 14; both on 18; unknown key "Unknown pass or subscription key." 18 fish placed: `02_desktop_pond_18_slots.jpg` (83,604 Gold/s) |
| 35M pull, 315M 10-pull | PASS | first pull free (welcome), then Gold dropped 35M per pull and 315M per 10-pull |
| RodPull bad input | PASS | "x", NaN, 0, -1, 2, 11, 1.5, inf -> "Invalid request." |
| Three pity meters | PASS | Epic+ reset to 0 after an Epic while Legendary+/Mythic kept counting (13); Rod Shrine odds modal shows 0/50, 13/100, 13/200 with "guaranteed in N pulls": `04_desktop_rod_shrine_odds_pity.jpg`; pity survived a Tide Reset |

### 4. Onboarding
| Item | Result | Evidence |
| :--- | :--- | :--- |
| Fresh profile tray shows only Backpack + Baits | PASS | desktop `01_desktop_hud_fresh.jpg`; iPhone 7 tray = Backpack, Baits, Settings (`12_iphone7_hud_fresh.jpg`); Pond / Index / Shop / Rods tiles appear as steps unlock, with NEW badges |
| Guide chain, step 6 = FirstAbyss | PASS | driven by real remotes on iPhone 7: Catch -> Place -> Catch 5 -> Fill 3 -> Sell (+10 Krill Paste) -> card "LEARN THE ROPES 6/7 - Catch a fish in the Abyss", GO TO ABYSS (equipped Krill Paste and travelled) -> Abyss catch completed it (+5 Squid Ink) -> 7/7 "Unlock a pond slot" -> BuySlot -> "+ your free welcome rod pull" |
| Finale pull | PASS | finale card "LEARN THE ROPES: DONE!" `13_iphone7_guide_finale.jpg`; PULL MY ROD! -> `rodPullsBought` 1, GachaReveal enabled, Rods tile appears. Two earlier taps through MCP closed the card without a pull; an event log on the third run showed `InputBegan Pull` -> `Activated Pull` -> pull, so the misses look like MCP clicks landing on the backdrop, not a game bug. Worth one manual tap on a phone. The Next Goals "PULL!" row also delivered the welcome pull (AbyssalTrident) |
| Welcome-back card (SetAway) | PASS | bad input refused (-1, 1.5, 31 days, NaN seconds, gold -5, gold NaN); valid call shows "You were away 5h 0m.", offline Gold, Claim day N, weather forecast, next shoal, Logbook goals, GO FISH: `05_desktop_welcome_back.jpg`, `14_iphone7_welcome_back.jpg`. It waits while another modal is open (by design). Claim day 1 from the card claimed the daily. Once per session, and not on a session with no catches yet (by design) |
| Presence gate | NOT TESTED | Presence exists and is Connected in Studio; the pre-roll / loading gate needs a live client |

### 5. Retention systems
| Item | Result | Evidence |
| :--- | :--- | :--- |
| StartShoal | PASS | bad zone lists the zones; number "zone must be a fishing zone name."; SaltwaterAbyss ok; Workspace ShoalZone / ShoalGoal 8 / ShoalProgress / ShoalEndsAt / ShoalNextAt set; chip "SHOAL RUN at the Abyss", marker beams: `06_desktop_shoal_running.jpg`, `07_desktop_shoal_marker.jpg`; 8 Abyss catches -> "Shoal Haul! +5,000 Gold + 3x Squid Ink Capsule" |
| Logbook and Expeditions rows open pages | PASS | rows hidden until the guide is done; after it: "Angler's Logbook ... weekly goals", "Expeditions ... step 1 of 5"; OPEN opens each page: `09_desktop_quests_longloops.jpg`, `10_desktop_logbook_page.jpg`, `11_desktop_expeditions_page.jpg`, phone `16_iphone7_quests_longloops.jpg` |
| SetSecretPity + odds pity line | PASS | bad biome "Unknown biome."; NaN / -1 refused; Thermal 600 -> odds sheet "A Secret guaranteed in 400 casts, pity 600/1000": `03_desktop_catch_odds_secret_pity.jpg` |
| ChooseChallengeTide below Tide 3 | PASS | "Challenge Tides open at Tide level 3."; nil / number / 200 chars "Invalid request."; unknown "Unknown Challenge Tide"; rapid "Slow down!"; abandon with none "No Challenge Tide to drop." |
| ChooseChallengeTide at Tide 3 | PASS | OneWaterThermal accepted (armed, started=false), second choose refused, TideReset(true, 3) -> level 4 with the rule started |
| ChallengeRule refusals | PASS | One Water: Freshwater cast refused `reason = ChallengeRule`, Thermal cast ok. StarterRod: equipping Tidebreaker refused, Driftwood ok. BareHook: cast with bait refused (suggestedBait ""), bare hook ok; run finished -> BareHookLegend title owned |
| EquipStyle | PASS | unowned "You haven't earned that style yet."; bad kind / number / 65 chars / NaN / nil "Invalid request."; wrong kind "Unknown style."; rapid "Slow down!"; PondTrim BareHookTrim on -> attribute `PondTrimStyle = BareHookTrim`, off -> nil |
| SocialAction bad input | PASS | bad kind / result / NaN / spaces / 33 chars / table "Invalid request."; FavoriteResult before the ask "Nothing to answer."; FavoriteAsk twice "Already answered."; ShareResult ok; rapid "Slow down!" |

### 6. Bad input and rate limits (other remotes)
PASS. GetCatchOdds (NaN, table, NaN bait "Invalid request."; "Lava" "Unknown water."; unowned bait
"You don't own that bait."; Saltwater + Firefly BaitMismatch; rapid "Slow down!"); Teleport (NaN,
Pond NaN / 99 / 1.5); Equip (NaN, unowned); TideReset(false, 5); BuyTideShopItem NaN; BuyTideUpgrade
"Unknown upgrade."; SetTideToggle NaN; SellBulk junk and 5,000 entries (capped); ClaimTitle NaN;
EquipTitle unowned; EquipRodSkin "Unknown finish."; PurchaseIntent "That item isn't sold here.";
BaitCrate / BuyBait / BuyMerchantBait / FuseRod NaN; SaveSettings unknown key; DevCommand unknown
and nil. The one failure was DevCommand with NaN numbers (B1, fixed).

### 7. Screens and phone layout
| Item | Result | Evidence |
| :--- | :--- | :--- |
| Desktop HUD, Quests pop-up, Logbook page, odds sheet with pity, pond 18 slots | PASS | files 01 to 11 |
| iPhone 7: thumbstick and jump corners clear | PASS | `Kit.IsCompact()` true. Tray x 185-480 at y 258-307; jump button x 571-641 at y 226-296; thumbstick start x 29-103; CAST x 533-656 at y 141-178. No text label reported as not fitting |
| iPhone 7: HUD tray, welcome-back card | PASS | `12`, `14`, `15_iphone7_hud_after_guide.jpg` (7 tiles) |

## Minor notes (not fixed: wording or layout, no wrong behaviour)
- Deckhand Wren's speech bubble sits partly behind the weather chip (desktop and phone).
- One Water refusal text names the rule but not where to fish ("... this run fishes only one water.").
- Odds sheet: the "0.29445%" figure crowds the Mythic pill.
- `TideReset(true, NaN)` answers "Your Tide level changed..." (refused, but the wording assumes a
  stale level rather than bad input).
- Expeditions page showed River / Grotto as COMPLETE in session 1 because SetSecretPity dev-marks
  those expeditions finished; expected for the QA command.
- Gear style rendering for Bobber / Line pieces was not drawn (needs Logbook pages 8 / 16).

## Needs a published place and/or two accounts
- Presence / pre-roll ad gate (live client only).
- Invite join routing (launchData), party and friend shoal bonus, ride-along between two players.
- Share sheet and Favorite prompt (real platform UI), FriendRecord notification.
- A second client seeing another player's gear styles, pond trim and title.
- Old-save migration (needs `StudioSavesEnabled` or a live save; forbidden here).
- Real receipts and the pass re-check on join (DevCommand stands in for both).
- `/admin` typed in live chat after the parser fix.
- Pond aura cap with 12+ auras was not measured; no Shift+F2 profile on a real phone.
