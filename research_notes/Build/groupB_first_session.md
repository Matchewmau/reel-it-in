# Retention build Group B: F2 "First 3 minutes and every return"

Branch: `worktree-agent-a5ad925b6937baeed`. It was fast-forwarded to `feat/audit-fixes-retention` (`627bf59`, Step 0), given the F2 commit, then merged with `feat/audit-fixes-retention` again (Group A's F1/F4 and the economy work, clean merge) for one follow-up commit: the Group A requests (ShoalHaul economy SKU, INVITE through a normal require) and Shoal zone names on the welcome-back card. Not pushed. Plan: `research_notes/Reel It In retention build plan/retention_build_plan.md` (F2, section 1.3). Audit: P2-2 (UX-3, UX-9, UX-10, UX-11, ECO-6), PERF-15.

## Checks run

- `rojo sourcemap default.project.json -o sourcemap.json`
- `luau-lsp analyze ... src`: 0 errors, 0 warnings.
- `selene src`: 0 errors, 0 warnings.
- `stylua` on the 14 changed and new files.
- `lune run tools/sim/economy.luau`: "All config checks passed." This includes the new section 7b, 20 checks (guide chain, welcome pull last, saltwater bait before the Abyss step, the dock rules, the vocabulary, the welcome-back threshold).
- `lune run tools/sim/longhorizon.luau --strict`: all pacing targets met, both before the merge (Mythic rod 8.9 h, slot 8 2.1 h) and after it (Mythic rod 8.80 h, slot 8 2.24 h, longest slot 4-7 gap 23.2 min, welcome pull / guide finished at 2.6 min). F2 changes no economy value: guide Gold is the same and the welcome pull is still the first Gold pull.
- **`tools/sim/model.luau` (economy agent's file) needed a two-part fix after the merge.** Its guided player fired no `SaltwaterCatch`, so it stuck on the new step 6 forever ("guide finished at never"), lost the step 6-7 rewards, and missed the slot 4-7 gap target (26.2 min). The model now fires `SaltwaterCatch` after a Saltwater catch, as FishingService does. It also takes the welcome pull at the guide's finale (the last step has `rewardWelcomePull`), and still at a RodPull step for the old chain. The economy agent should keep both when retuning.

Not run in Studio (the brief said no playtests). Everything below is **UNTESTED in a playtest**. The checklist is at the end.

**Pre-existing finding, not caused by F2.** `luau.compile` under Lune 0.11.1 rejects `src/client/Controllers/HUDController.luau` with "Out of local registers ... exceeded limit 200". The same happens at `627bf59` and at every HUD commit back to `012a514`. Roblox evidently accepts the file, since many playtests ran with it, so Roblox's compiler limit differs from Lune's. Even so, F2 adds only 4 top-level locals to the HUD (`Onboarding`, `Glossary`, `WelcomeBack`, `onboard`); its other helpers are fields of `onboard`. **First playtest item:** confirm the HUD still loads. If it reports an out-of-registers error, move the `onboard` functions or a few constants into a table.

## What was built

| Piece | Where | What |
| :--- | :--- | :--- |
| Guide step 6 | `Config/Quests.luau` (Guide only) | `FirstWish` ("Pull a rod at the Shrine", event `RodPull`) became `FirstAbyss`: "Catch a fish in the Abyss", event `SaltwaterCatch`, goal 1. It keeps FirstWish's 10,000 Gold / 60 s and 5 Squid Ink. `FirstSale` now also pays **10 Krill Paste**, so the Abyss step never ends in a refused cast. `ExpandPond` gets `rewardWelcomePull = true`: the guide ends on the free welcome rod pull. Gold floors are unchanged (50,000 total). A new optional `QuestDef.rewardWelcomePull` field is asserted to sit on the last step only. |
| Welcome pull as the finale | `QuestService`, `HUDController`, `UI/WelcomeBack` | It is **not granted by QuestService**. It stays the Rod Shrine's existing free first pull (`Rods.IsWelcomePull`: the first single Gold pull, Uncommon or better), so it cannot be paid twice. The ExpandPond reward text adds "+ your free welcome rod pull" only while `rodPullsBought == 0`. When the last step completes in a session, a "LEARN THE ROPES: DONE!" card opens after `Onboarding.FinaleDelaySeconds` (2.5 s), with the QuestComplete sound and confetti. Its PULL MY ROD! button sends `RodPull(1)` and plays the reveal. While the guide is unfinished, the Shop's free-pull button reads "1 Pull (FREE after Learn the Ropes)" in Disabled and only toasts (display only; the server would still grant the pull). After the guide, an unused pull shows as the NEXT GOAL "Your free welcome rod pull" (action PULL!). |
| Old saves | `QuestService` `seedSaltwaterCount` | On load, `quests.counts.SaltwaterCatch` (if nil) is set to 1 when any Saltwater species is in `profile.discovered`. A returning angler on step 6 completes it at once instead of being sent back to the Abyss. |
| Guide one-tap | `GoalTracker`, `HUDController.RunAction`, `WaypointController` | FirstAbyss action `{ kind = "Travel", target = "Saltwater", label = "GO TO ABYSS", bait = "KrillPaste" }`: equips Krill Paste (if owned and not already equipped; toast "Hooked on Krill Paste."), then travels. New beam target `SaltwaterSpot`. Hint: "Saltwater fish want saltwater bait...". |
| Handbook pages | `UI/GuideModal.luau` | Page 3 (CatchFive) is now "Keep fishing" (first-catch bonus + Fish Index). Page 6 is now "Fish the Abyss" (the bait-per-water lesson, Krill preview). Page 7 is "Grow your pond", which ends on the welcome pull (Rod preview). The reward line lists the welcome pull. `HUDController.HANDBOOK_PAGE_FOR_TAB`: Baits 3 -> 6, Index 7 -> 3, Shop / Rods 6 -> 7. |
| Progressive dock | `Config/Onboarding.DockUnlocks`, `HUDController` | A tile shows when server state makes it useful: Backpack + Baits always; My Pond at 1 catch; Shop from the Sell step (or the guide is done); Index at 3 species; Rods at 2 rods; Tide once 3 Gold slots are bought or at Tide 1. "Already used" always shows a tile: a pond fish, a rod pull, a crate, a claimed milestone, Tide progress, or a tab opened this session from a prompt or NPC. Once shown in a session, a tile never hides. A tile revealed mid-session gets a static Coral "NEW" badge (no pulse), removed when opened, and a toast "New in your dock: FISH INDEX". The tray re-fits to the shown tiles (phones: tiles widen back toward 52 px; desktop: the tray narrows). Hotkeys 1-7 follow the shown tiles. |
| Store and Invite row | `SidebarController` | ROBUX STORE waits for the end of Learn the Ropes (or anything already owned in the store; `Onboarding.StoreButtonAfterGuide`). A new Kelp **INVITE** button sits beside it (96 design px; fills the row alone while the store waits), shown after the first catch (`Onboarding.InviteAfterCatches = 1`). It calls `SocialController.PromptInvite("hud")` (a normal require: after Group A's merge SocialController no longer requires the HUD at load, so there is no cycle). The row uses the column's compact row height (48), so it adds no corner content on phones. |
| Presence gate | `Config/Onboarding.IsPresent` / `WaitForPresence` | `(player :: any).Presence == Enum.PlayerPresence.Connected`. It fails open where the property does not exist (it is not in `globalTypes.d.luau` yet), and the server wait gives up after 180 s. The server's "this pond is yours" toast waits for it (TravelService). HUD toasts raised before it are queued (up to 8) and played in order 0.6 s apart. Deckhand Wren appears once present. The welcome-back card waits for it. The funnel logs a new "Playing" step on it. |
| Welcome-back card | `UI/WelcomeBack.luau`, `TravelService`, `HUDController` | Shown once per session after `Onboarding.WelcomeBack.MinAwaySeconds` (4 h) away, if the player has at least 1 catch. On one screen: time away, the offline Gold, a "Claim day N reward" button if the login ladder is claimable, weather now + the true forecast, the live or next Shoal Run (Group A attributes, guarded), Logbook goals done this week (`snapshot.logbook`, guarded), and one **GO FISH** button (travels to the equipped bait's water). PondService's "Welcome back! ..." toast is dropped while the card is due. Data path, with no Net or Types change: TravelService sets the Player attributes `ReturnAwaySeconds` (on load from `profile.lastSeen`, overwritten by the `OfflineEarnings` event's `awaySeconds`) and `ReturnOfflineGold` (the `OfflineEarnings` event's `gold`). |
| Short goals | `GoalTracker.Goals` | New `Short` horizon, ranked after ready-to-buy goals and before the rest: the free welcome pull; Group C's `Config/Logbook.NextGoal(snapshot)` and `Config/Expeditions.NextStep(snapshot)` (looked up by name, guarded: return nil or `{ title, detail?, progress? }`); "Today's quests (n/3)". The Sidebar handles the new action kinds `Quests` (opens the pop-up) and `Logbook` / `Expedition` (opens `UI/LogbookPage` or `UI/ExpeditionPage` `.Open()` if present, else the pop-up). Display only. |
| One vocabulary | `Config/Glossary.luau` | Rod Shrine (no "gacha"), Shrine Keeper "[Rod Shrine: Rods & Fusion]", Bait Shop (was "Bait Merchant"), Bait Shop Special (was "Merchant Special"), Bait Crate, Fish Appraiser, Robux Store, Tidekeeper's Exchange, Fish Index (was "Angler's Fish Index"), My Pond, Ember Grotto / Volcanic, Travel (TELEPORT -> TRAVEL, destination buttons "Go"), "fish" not "creature" (Backpack footer, pond rows, "+ Place a Fish"). `Glossary.Forbidden = { gacha, creature, teleport }` is checked by `economy.luau` 7b. |

## Guide and funnel id changes

| Kind | Before | After |
| :--- | :--- | :--- |
| `Quests.Guide[6]` | `FirstWish`, "Pull a rod at the Shrine", `RodPull` | `FirstAbyss`, "Catch a fish in the Abyss", `SaltwaterCatch` (same reward) |
| Analytics Onboarding SKU for guide 6 | `Guide_FirstWish` | `Guide_FirstAbyss` (derived from the id) |
| Funnel (`AnalyticsBridgeService.ONBOARDING_STEPS`) | 1 Joined, 2 FirstCast, 3 FirstCatch, 4 FirstPondSlot, 5 FirstPondIncome, 6 FirstSell, 7 FirstRodPull, 8 FirstSlotExpansion | 1 Joined, **2 Playing** (Presence), 3 FirstCast, 4 FirstCatch, 5 FirstPondSlot, 6 FirstPondIncome, 7 FirstSell, **8 FirstAbyssCatch** (`SaltwaterCatch`), 9 FirstSlotExpansion, **10 WelcomePull** (`RodPull`) |

**Dashboards must split the funnel at the release date.** Every step from FirstCast on moved by at least one number. The pre-seed still works: the furthest completed step implies every earlier one, so a returning player whose `counts.RodPull >= 1` is seeded through step 10. Saves are untouched. A player saved on step 6 simply sees FirstAbyss, which is completed at once if they have ever caught a Saltwater species (`seedSaltwaterCount`).

## Config values and why

| Value | Setting | Rationale |
| :--- | :--- | :--- |
| `FirstSale.rewardBait` | 10 Krill Paste | The Abyss step needs saltwater bait before the first cast there, or the cast is refused (UX-10). 10 is less than the 25 in the starter kit. Common bait costs almost nothing in the economy. |
| `DockUnlocks` | see table above | Roblox onboarding guidance: show the fun first, keep early thresholds low. Each tile shows once its first action is possible: Pond after the first fish, Shop as the guide reaches selling, Index when the Discover3 milestone is claimable, Rods when there is a second rod to equip, and Tide once 3 Gold slots are bought (`boughtSlots`, counted from `PondConfig.FreeSlots`, so the planned 4-free / 14-Gold ladder needs no edit here). |
| `StoreButtonAfterGuide` | true | Keeps a paid button out of a new player's first minutes (no fake urgency; the free experience comes first). The store is one tap away after the guide and in the Pond Full window. |
| `InviteAfterCatches` | 1 | Inviting means more once there is something to show. |
| `WelcomeBack.MinAwaySeconds` | 4 h | Plan F2. A same-day return keeps the plain toasts. |
| `WelcomeBack.FirstSessionOff` / `MinCatches` | true / 1 | A first session has nothing to welcome back to. A player who never landed a fish gets the guide instead. |
| `Presence.WaitTimeoutSeconds` | 180 | A pre-roll ad is short. The cap keeps a server thread from waiting forever. |
| `FinaleDelaySeconds` | 2.5 | Lets the "Quest complete" toast and its Gold land before the card. |

## GDD deviation (add to CLAUDE.md)

The plan's literal design was a guide reward `rewardFreeRodPull` granted server-side. Built instead: `rewardWelcomePull` is a flag. The pull is the Shrine's existing first free pull, played as the finale. Reason: `GachaService.GrantFreeRodPull` has no Uncommon floor and does not advance `rodPullsBought`, so granting it would give two free pulls (that one plus the Shrine's welcome pull) and lose the Uncommon guarantee. GachaService was not edited.

## CLAUDE.md rows to change (the owner of CLAUDE.md applies these)

- **Layout / `Config/`**: add `Onboarding (F2: dock unlock rules, Presence helpers, welcome-back tunables)` and `Glossary (the one player-facing vocabulary)`.
- **Layout / `UI/`**: add `WelcomeBack (welcome-back card + Learn the Ropes finale)`.
- **GDD deviations, "Learn the Ropes"**: the 7 ids are now `FirstCatch, FirstPlace, CatchFive, FillPond, FirstSale, FirstAbyss, ExpandPond`. Page 3 is "Keep fishing", page 6 "Fish the Abyss" (bait per water), page 7 ends on the welcome pull. FirstSale pays 10 Krill Paste. Gold is unchanged.
- **GDD deviations, "Guide presence + goals"**: append: "NEXT GOALS has a Short horizon (welcome pull, Logbook, Expedition, today's quests) ahead of the Gold and Index goals (ECO-6). Guide toasts, Wren and goal prompts wait for Player.Presence."
- **GDD deviations, "Gacha / bait prices"**: replace "the guide's 'Pull a rod' step" with "the finale of Learn the Ropes (after 'Unlock a pond slot')".
- **GDD deviations, "HUD quests"**: append: "The dock grows with server state (`Onboarding.DockUnlocks`; static NEW badge, never hides once shown). ROBUX STORE waits for the end of the guide. INVITE sits beside it after the first catch. TELEPORT is now TRAVEL."
- **New GDD deviation row "Welcome back"**: GDD has none. Built: a one-screen card after 4 h away (offline Gold, login claim, weather / forecast, Shoal, Logbook, GO FISH), replacing the offline toast. Reason: the return session is where the ranking measures D1/D7 bounce, so one screen with one button.
- **New GDD deviation row "Welcome pull"**: the deviation above.
- **Contracts table, new row**: `Player attributes ReturnAwaySeconds, ReturnOfflineGold` | set by TravelService on join (time since the previous session's last save; the offline payout banked on this join, from GameEvents `OfflineEarnings`); nil on a first session | TravelService, HUDController (welcome-back card).
- **Contracts table, `GuideModal` / onboarding funnel**: the funnel steps listed above, CustomField01 unchanged.
- **Not built yet**: remove "No HUD Invite button (`SocialController.PromptInvite()` is ready)".

## Group A requests (done in the follow-up commit)

- `AnalyticsBridgeService.sourceFor`: GameEvents `ShoalHaul` -> `TX_GAMEPLAY`, SKU `ShoalHaul`, so haul Gold reaches the Economy dashboard.
- INVITE calls `SocialController.PromptInvite("hud")` directly.

## For the economy agent (new pond ladder, 35M pull, tiered pity)

No F2 code or copy hard-codes a slot count or the pull price: the Tide tile counts bought slots from `PondConfig.FreeSlots`; the Shop button text reads `Rods.GetPullCost`; the welcome pull reads `Rods.IsWelcomePull` / `Rods.WelcomeMinRarity`; GuideModal's handbook text has no price or pity number. The `economy.luau` 7b checks read the same configs. If the welcome pull's rule changes, keep `Rods.IsWelcomePull(0, 1)` true (7b asserts the first single pull is free).

## Follow-ups for files I do not own

- `Config/Travel.luau` Hub description still says "Rod Gacha Shrine, Bait Merchant". Suggest "The market: Rod Shrine, Bait Shop and Fish Appraiser." It is shown in the Travel panel.
- `Config/Quests.luau` Daily titles say "creatures" ("Catch 10 creatures", ...). Suggest "fish". The reward retune agent owns these lines.
- `DevService.SetOffline` only sets `profile.lastOffline`. To QA the card, set `ReturnAwaySeconds` / `ReturnOfflineGold` on the Player from the Server datamodel (see checklist). A `SetAway` dev command would be cleaner (DevService owner).
- Group A: gate the Experience Notification opt-in card and any first-session prompt on `Onboarding.IsPresent(player)` the same way.
- Group C: `Config/Logbook.NextGoal(snapshot)` and `Config/Expeditions.NextStep(snapshot)` should return nil or `{ title: string, detail: string?, progress: number? (0..1) }`. `UI/LogbookPage.Open()` / `UI/ExpeditionPage.Open()` are opened from NEXT GOALS when present.
- `tools/sim/longhorizon.luau` still has no "guided" archetype (audit P1-1). The guide's Gold is unchanged, so pacing is unaffected.

## Playtest checklist (Studio, `rojo serve` on this branch)

1. Server ready, no script errors. **The HUD loads** (see the pre-existing compiler finding above).
2. Fresh profile (in-memory Studio profile): the dock shows only BACKPACK + BAITS. The store row is hidden. Toasts appear once in game. The funnel prints nothing new, but `Playing` is logged (AnalyticsService debug).
3. Catch a fish: the POND tile appears with a "NEW" badge and the toast "New in your dock: MY POND". The INVITE button appears. Opening POND removes the badge. Hotkey 3 opens the third shown tile.
4. Reach the Sell step (`DevCommand` grants + real sell): SHOP appears with NEW. Its free pull reads "FREE after Learn the Ropes" (Disabled) and only toasts.
5. Complete FirstSale: the reward toast lists "10x Krill Paste". The card shows "Catch a fish in the Abyss", GO TO ABYSS. Tap it: "Hooked on Krill Paste.", you arrive at the Abyss, the beam points at the Abyss. Catch a fish: step 7.
6. Unlock slot 4 (`GrantGold`, BuySlot): the "Quest complete" toast includes "+ your free welcome rod pull". After ~2.5 s the "LEARN THE ROPES: DONE!" card opens with confetti. PULL MY ROD! plays the reveal with an Uncommon+ rod. The ROBUX STORE button now shows beside INVITE.
7. Close the finale without pulling: the NEXT GOAL is "Your free welcome rod pull" with PULL!. The Shop button reads "1 Pull (FREE)".
8. Old-save path: give a profile `discovered` with a Saltwater species and `quests.step = 6`. On rejoin, step 6 completes at once.
9. Welcome back: in the Server datamodel, `game.Players.<you>:SetAttribute("ReturnAwaySeconds", 5*3600)` and `SetAttribute("ReturnOfflineGold", 12345)` (on a profile with catches). Within a second the card opens with "You were away 5h", "Your pond earned 12,345 Gold", weather + forecast, the Claim button if the ladder is ready, and GO FISH travels to the bait's water. It opens once per session. A real "Welcome back!" offline toast is dropped while it is due.
10. A returning profile past the guide: every earned tile shows at once, with no NEW badges.
11. Glossary: the Shop shows "Rod Shrine", the Baits tab "Bait Shop" / "Bait Shop Special", the Shrine NPC subtitle "[Rod Shrine: Rods & Fusion]", the travel stack "TRAVEL +", destination buttons "Go".
12. Phones (`rbx-device-simulator-lua`; set the device in Edit mode before play, `StopSimulationAsync()` after): **iPhone SE (568x320)**, **iPhone 7 (667x375)**, a **low-end Android** preset. Check that:
    - the 2-tile tray sits centred and clear of the thumbstick and jump clearances;
    - tiles widen back toward 52 px;
    - the NEW badge sits over the tile art without covering the count chip;
    - the STORE / INVITE row is 48 design px and the column still clears the thumbstick line;
    - the welcome-back and finale cards fit, with 62 px buttons.
13. Presence: on a device with pre-roll ads (or a live server), toasts and Wren appear only after the ad. Untestable in Studio (Presence is Connected at once).
