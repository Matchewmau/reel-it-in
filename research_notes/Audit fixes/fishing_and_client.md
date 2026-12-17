# Audit fixes: fishing loop, client, accessibility

Branch: `worktree-agent-a94eeeec8c474e3c3` (code commit `6f05c04` on top of main `926a59c`, then this note). Not pushed.

Scope owned: `src/client/**`, `src/server/Services/FishingService.luau`, `src/server/Services/ShowcaseService.luau` (ShowcaseService needed no change). No `src/shared/Config` file was touched.

Checks run in the worktree (all clean):
- `rojo sourcemap default.project.json -o sourcemap.json`
- `luau-lsp analyze ... src`: 0 errors, 0 warnings
- `selene src`: 0 errors, 0 warnings
- `stylua` on the 14 changed files
- `lune run tools/sim/economy.luau`: "All config checks passed."

Nothing was run in Studio. Every item below is UNTESTED in a playtest until the checklist at the end is done.

## Findings fixed

Audit IDs follow the report (`reports/Reel It In full game audit.md`). The task brief numbered some of them differently (its CLI-3 / CLI-4 / SEC-11 / SEC-12 are the report's CLI-4 / CLI-3 / SEC-12 / server finding 12); the report's IDs are used here. Line numbers are in the branch.

| ID | Where | Change |
| :--- | :--- | :--- |
| P0-3 / CLI-1 (server) | `FishingService.luau:701-723` `handleCancelCast` | A cancel that lands on a `Biting` session no longer fails with "Nothing to cancel.": it ends the bite as a lost fish (`loseFish(..., "TimedOut")`, so the normal refund rule: Common bait back, premium not, no re-roll) and answers `{ ok, baitRefunded, lostBite = true }`. A `Waiting` cancel is unchanged (any bait back). |
| P0-3 / CLI-1 (client) | `ReelController.luau:1105-1155` (`syncLineReset`, `cancelCast`), `:1318-1334` (LineOut), `:1352-1359` (safety net) | `cancelCast` clears `castId` (a late Bite is dropped), blocks new casts while the cancel is in flight (`cancelling`), and sends `ResetLine` when `CancelCast` is refused or rate-limited. A `Cast` refused with `reason = "LineOut"` while the client is Idle sends `ResetLine` and re-casts once (after the Cast rate gap). The "bite never arrived" safety net now calls `ReelController.ResetLine(true, ...)` so the server drops its session too. `ResetLine` is only ever sent while the client is Idle, so it cannot reach the server after a newer Cast. The toast says "The fish got away" when the cancel crossed the bite. |
| SEC-12 (Bite `speciesId` leak; brief's SEC-11) | `FishingService.luau:677-689`; `ReelController.luau:52-60, 869, 897` | Bite sends `speciesId` only when `known` is true. The client type makes it optional and shows "???" whenever it is missing. Rarity, reel, motion and combo are still sent. |
| Server finding 12 (bait lost on leave; brief's SEC-12) | `FishingService.luau:977-981` | `DataService.OnProfileReleasing` (runs before the leave save, and on `BindToClose`) calls `resetLine`: a `Waiting` cast refunds any bait; a `Biting` one is a TimedOut lost fish. |
| CLI-2 (device clock) | `HUDController.luau:522-524, 1090, 1503-1510, 4232-4241` | Bait Crate stock, crate restock and the Merchant countdown use `Workspace:GetServerTimeNow()`. Once the deal looks expired the Merchant is refetched at most every `MERCHANT_REFETCH_GAP` (5 s), so a fast device clock can no longer call `GetMerchantStock` every second. |
| CLI-4 (sell price vs LiveGold; brief's CLI-3) | `ClientState.luau:63-83` (`LiveGold`, `SellPrice`, `ScaleGold`); `ReelController.luau:604`; `HUDController.luau:688-700, 827, 4155` | Catch card "SELL FOR", backpack row prices and the bulk-sell total use the server's formula: `floor(Prestige.SellValue x LiveGold)` per fish, and the bulk total scales the sum once (as `PondService` does). The backpack redraws when `LiveGold` changes. Display only. |
| CLI-3 (phone tray / jump clearance; brief's CLI-4) | `HUDController.luau:224-236, 3690-3725, 3913-3965` | On phones Settings is now the tray's 8th tile (icon only), not a dock right of the tray. Tile width is fitted at runtime: the widest (52) whose 8-tile tray fits between `Kit.Compact.ThumbstickClearance` and `JumpClearance`, minimum 40, re-fitted on viewport / HUD-scale change. 667 pt phone: tiles stay 52 (tray 461 px, inside the 546 px between the clearances). 568 pt phone: tiles 44. Stale "six tiles" and "1..6" comments fixed. Desktop unchanged. |
| CLI-5 | `GachaRevealController.luau:229-327` | `INTENSITY` has a `Secret` entry (longer build-up, Mythic's flash) and every read goes through `intensityFor` (falls back to Common). |
| CLI-6 | `HUDController.luau:1579-1603, 1676, 1706-1708` | Index counters (tray badge, panel header, progress bar) count only `Rarities.CountsForCompletion` species, from `snapshot.discovered`. Secrets are shown apart in the header line ("Secret fish are extra: x/3 found."). The server's `index.totalSpecies` (all 67) is no longer read. |
| CLI-7 | `ReelController.luau:174-178, 1113-1121, 2300, 2330, 2344-2349` | The [E] block tracks the shown prompts as a set; a prompt that is disabled, destroyed or out of Workspace is dropped when read; the set clears on respawn. |
| CLI-8 | `TitleController.luau:34-42, 135-140` | `head()` returns the Head only while character and Head are in Workspace (`Lod.InWorld`); every 0.25 s cull re-adorns when the right Head differs from the current adornee (streamed out / in, late Head, replaced Head). |
| CLI-9 (extra, cheap) | `ClientState.luau:105-121` | `GetPonds` at start is retried up to 4 times, 2 s apart. |
| CLI-10 | `ModelPreview.luau:108-117, 160-163, 175-178` | The shared spin loop disconnects when no preview spins and restarts on the next `SetSpin(true)`. |
| P2-5 / UX-13 (lightning) | `WeatherVisualController.luau:193-201`; `CameraController.luau:166-176`; `GachaRevealController.luau:641-647` | With "Reduce Motion & Flashes" on, Storm lightning skips the `Lighting.Brightness` flash, the screen flash and the shake (bolt and thunder stay). `CameraController.FlashScreen` skips the flash entirely (was capped at 0.14) and the gacha reveal skips its full-screen flash. |
| P2-5 / UX-14 (platform prefs) | `ClientSettings.luau:186-228`; `Kit.luau:49-55`; `HUDController.luau:2387, 2762-2764`; `init.client.luau:106`; `Tokens.luau:77-106` | One source: `ClientSettings.ReducesMotion(settings?)` = the saved toggle OR `GuiService.ReducedMotionEnabled`. Kit, CameraController and HubNpc all read it (CameraController and HubNpc used to read only the saved toggle). A platform change mid-session re-runs the settings listeners. Seeding: a player with no catch yet and the platform preference on gets `reducedMotion = true` saved once (see "Skipped and limits"). `GuiService.PreferredTextSize` (Large / Larger / Largest) adds 1 / 2 / 3 px to Caption and Body, read once at startup. |
| P2-5 / UX-15 (label) | `SettingsModal.luau:4, 444-457` | "Camera Shake & Flash" (inverted: ON = effects on) is now "Reduce Motion & Flashes" (ON = reduced), described "No shake, flashes (lightning too) or pops. On while Roblox Reduced Motion is on". |
| Caption ~10 px on phones | `Tokens.luau:77-106`; `HUDController.luau:224, 3866, 3998`; `SettingsModal.luau:180` | Touch-only screens get Caption 16 (11.5 pt at the 0.72 floor; Apple's smallest text style is 11 pt). Tray badge height, tray tile labels and the Settings description cap follow `TextSize.Caption`. |

## Skipped and limits

- CLI-11 (idle catches landing as Perfect): not in this brief; needs a playtest of catches 2-10 first.
- FinishFx and other non-flash motion (finish auras ignore Reduced Motion, per the design notes): not a full-scene flash; left for a later pass. Rod-finish cast / catch bursts are unchanged.
- A true persisted "first run" seed: `DataService` rejects unknown setting keys (`SaveSettings`) and fills defaults on load, so the client cannot tell "never touched" from "switched off". Seeding is therefore limited to players with 0 catches, once per session. The platform preference still always wins at runtime, so no player with it on sees flashes either way. Proper fix (DataService owner): add a boolean settings key such as `motionSeeded`, and have `ClientSettings.SeedFromPlatform` check it instead of `catches == 0`.
- The server still sends the crate's state without `resetsAt`; the client derives the rotation from server time. GachaService is not in my scope; sending `rotationId` / `resetsAt` for the crate (as the Merchant does) would remove the remaining sub-second boundary drift.
- `IndexService` snapshot still reports `totalSpecies = #Creatures.List` (67). The client no longer reads it; the IndexService owner may change or drop the field.
- PreferredTextSize is read once at startup (layouts measure text when built); a change mid-session applies on rejoin.
- No Config file was changed (the new client tunables live as named constants in HUDController / ReelController / ClientState / Tokens).

## CLAUDE.md text that must change

1. Contracts table, row `ResetLine()`: append after "...(`lineGen` drops late answers)":
   "; the client also sends it when `CancelCast` is refused or rate-limited, when `Cast` answers `LineOut` while it is Idle (then re-casts once), and from the no-bite safety net (bite delay + 8 s). `CancelCast` on a `Biting` session ends it as a lost fish (TimedOut refund rule) and answers `lostBite = true`; leaving the game (`DataService.OnProfileReleasing`) resets the line too, so a Waiting cast's bait comes back"
2. Contracts table, row `Bite payload known; profile seen`: change "`known = false` when the species is not in `profile.discovered`: the reel title reads ..." to "`known = false` when the species is not in `profile.discovered`, and then `speciesId` is left out of the payload: the reel title reads ...".
3. Layout section, the `ClientState.luau` line: after "Read-only mirror of server state; controllers subscribe here" add "; `SellPrice` / `ScaleGold` give display sell prices with the `LiveGold` multiplier (the server's formula)".
4. Coding conventions, Phones first: after "nothing in the bottom-left (thumbstick) or bottom-right (jump) corners," add "(the HUD tray carries Settings as its last tile on phones and narrows its tiles from 52 to 40 px to fit between `Kit.Compact.ThumbstickClearance` and `JumpClearance`),".
5. GDD deviations: add a row
   "| Accessibility | none | One "Reduce Motion & Flashes" setting (`ClientSettings.ReducesMotion`: the saved toggle, or Roblox's Reduced Motion, which always wins) covers shake, pops and every full-screen flash including Storm lightning (bolt and thunder stay); new players with the platform preference on get it saved on; Caption 16 on touch-only screens (11.5 pt at the 0.72 floor) and `GuiService.PreferredTextSize` adds 1-3 px to Caption and Body | Audit P2-5 (UX-13..15): the lightning flash every 8-15 s ignored Reduced Motion, and the 14 px caption floor rendered at ~10 px on phones. Apple's smallest text style is 11 pt. Not run through a flash analyser; not checked on a device. |"
6. "Not built yet": add "A persisted Reduced Motion seed flag (today the platform preference is copied into the save only for players with no catch yet; DataService rejects unknown setting keys)."

## Playtest checklist (integrated playtest after merge)

Setup: rojo connected, `[ReelItIn] Server ready`, no script errors. Exercise remotes from the Client datamodel via `require(ReplicatedStorage.Shared.Net).Invoke`, spacing calls by rate limits (Cast 0.75 s, CancelCast 0.2 s, ResetLine 1 s).

Stuck line (P0-3):
1. `Cast` -> wait for `FishingState == "Biting"` -> `CancelCast` must return `{ ok = true, lostBite = true, baitRefunded = true }` with Earthworm (Common); `FishingState` must be `Idle`, and a `Cast` 1 s later must succeed (not `LineOut`).
2. Same with a premium bait (`/admin bait AmethystLure 5`): `baitRefunded = false`, bait count down by 1.
3. `Cast` -> `CancelCast` while Waiting: `ok`, `baitRefunded = true`, no `lostBite`.
4. Real UI: cast with [E], press [E] again exactly as the bobber dips (repeat a few times). Expected: never "Your line is already in the water"; the "!" goes away; toast "Line reeled in" or "The fish got away".
5. Force a desync: from the Client datamodel `Cast` directly (ReelController stays Idle), then press CAST in the UI: the UI must reset the stray line and cast (one automatic retry), not show the LineOut toast.
6. Spam [E] (cast / cancel / cast) quickly for ~10 s: no stuck line, no console error.

SEC-12 leak: on an undiscovered species bite, log the Bite payload on the client (`Net.Event("Bite").OnClientEvent`): no `speciesId`, `known = false`, reel shows "???"; on a discovered species `speciesId` is present and the name shows.

Bait on leave: cast with a premium bait and leave while Waiting (kick the player from the Server datamodel); no error in the log, and (temporary print or debugger) the bait count is +1 before the release save. With `StudioSavesEnabled` off profiles are in memory, so only the order can be checked in Studio.

Timers (CLI-2): Baits tab Merchant countdown and Shop crate stock / restock read correctly; with the Baits tab open across a 15-min rotation boundary, `GetMerchantStock` is called at most once per 5 s (network log or a temporary print).

Sell price (CLI-4): set `Workspace:SetAttribute("LiveGold", 2)` from the Server datamodel (or a ConfigService event), then: catch card "SELL FOR" doubles; backpack row prices double; bulk-sell total = floor(sum x 2); sell one fish and compare the Gold delta with the shown price.

Phone layout (CLI-3), with `rbx-device-simulator-lua` on iPhone SE 1st gen (568x320), iPhone 7 (667x375) and a low-end Android preset (device set in Edit mode before Play):
- The tray shows 8 tiles (7 tabs + gear); nothing in the bottom-left thumbstick area or under the jump button; tile labels ("INDEX", "BAIT") and count badges ("30/30") readable and not clipped at 44 px tiles on the SE; Settings opens from the gear tile.
- Captions (now 16) do not clip in: the left column (QUESTS row, guide card, ROBUX STORE), teleport list, Backpack rows, Index header, Settings descriptions (two lines), StorePage, TidePage, PondFullModal, OddsModal, catch card.
- Desktop: Settings dock still bottom-right, tray unchanged.

Index (CLI-6): the Index tray badge and header read `x/64` (67 minus 3 Secrets); the header line ends "Secret fish are extra: 0/3 found."; a Secret catch bumps only the Secret count.

Gacha (CLI-5): pull a rod and open crates (Common to Mythic reveals) with no error.

Prompts (CLI-7): at Deckhand Wren, [E] triggers her prompt (no cast); walk away, [E] casts. Destroy a shown prompt from the server while standing at it: [E] must cast afterwards.

Titles (CLI-8): two clients, one wearing a title; the other walks far away (stream out) and back: the tag reappears on the Head.

ModelPreview (CLI-10): open the Backpack (spinning previews), close it; the spin RenderStepped work is gone (MicroProfiler); reopen: previews spin again.

Accessibility (P2-5):
- Settings shows "Reduce Motion & Flashes", OFF by default. `/admin weather Storm 300`: with it OFF, lightning brightens the scene and shakes; turn it ON: bolts and thunder only, no scene flash, no screen flash, no shake. Land an Epic+ fish and do a rod pull: no full-screen flash with it ON.
- Platform Reduced Motion on (device setting, or emulate `GuiService.ReducedMotionEnabled`): the toggle reads ON and stays ON; on a fresh profile (0 catches) the saved `reducedMotion` becomes true (`Net.Invoke("GetState").state.settings`).
- PreferredTextSize: on a device set Roblox Settings > Text size to Largest; HUD captions grow and nothing overlaps badly.
