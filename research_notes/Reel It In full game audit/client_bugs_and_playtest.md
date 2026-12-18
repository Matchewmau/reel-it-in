# Reel It In: client code and UI correctness audit (state: main @ 926a59c, 2026-12-18)

Scope: `src/client/**` and the shared modules it uses, plus one Studio playtest. Audit only: no file under `src/` or `tools/` was edited, nothing was created or edited in Studio, the place was not saved, nothing was committed.

Method and evidence base:
- Static reading of `src/client` (ReelController, FishingVisualController, HoldVisualController, CastPoseController, TitleController, ClientState, HUDController, Kit, ModelPreview, CatchOdds, GachaRevealController and others), with server handlers read where the client contract depends on them (`src/server/Services/FishingService.luau`, `GachaService.luau`, `PondService.luau`).
- `selene src/client src/shared`: 0 errors, 0 warnings, 0 parse errors. `luau-lsp analyze` was NOT run (the `globalTypes.d.luau` definition file is not vendored).
- Playtest: Studio "Reel it in (placeId 82051242749395)" was open in Edit mode. `rojo serve` was running and connected (rojo.exe listening on 127.0.0.1:34872 with established connections), and the Studio copies of ReelController / HUDController / FishingService / Net had the same line counts as disk (2285/4209/991/178 vs 2284/4208/990/177 by `wc -l`, which does not count the final line), so the playtest ran the on-disk code. `Workspace.StudioSavesEnabled` was unset (in-memory profiles). One playtest was started, exercised from the Client datamodel and with simulated keyboard input, then stopped.
- Sources marked "local file" are paths in `D:\CODE\reel-it-in`. "VERIFIED" = seen in the playtest or fully traced through the code on both sides; "SUSPECTED" = reasoned from code, not reproduced.

## 1. ClientState / StateSync / PondSync and new data (mutations list, keepsake, seen, Secret tier, titles, prestige)

### Takeaway
No crash-class problems found. The client reads the newer data with guards (stacked mutations go through `Mutations.ListOf` / `FromAttribute`, Secret is handled in the colour, rim, pip and odds code, titles are validated). The one real mismatch is that the client works out sell prices and crate/Merchant timers itself and leaves out two server inputs: the live Gold multiplier and server time (see section 6).

### Cited Findings
- `ClientState` keeps the newest snapshot and runs every listener with `task.spawn`. It polls `GetState` once a second until a snapshot arrives, and calls `GetPonds` once at start with no retry (it only does nothing if a PondSync already arrived). If that one `GetPonds` call fails ("Connection problem"), ponds owned by players who joined earlier stay undrawn until their owner's next PondSync. LOW, SUSPECTED (the server handler only fails on an invoke error) — [ClientState.luau:61-89](src/client/ClientState.luau); [PondService.luau:855-864](src/server/Services/PondService.luau)
- PondSync on leave: PondService sends an empty pond snapshot to all clients (`FireAllClients(empty)`), so a pond left by a player is cleared on clients. VERIFIED by trace — [PondService.luau:818](src/server/Services/PondService.luau)
- Stacked mutations: every client place that values or draws a creature passes the full list. `ModelPreview` specs carry `mutations = Mutations.ListOf(creature)` (HUD backpack rows, pond rows, catch card), PondVisualController builds with `options.mutations = fish.mutations` and keys rebuilds on `Mutations.ListOf(fish)`, and HoldVisualController reads `Mutations.FromAttribute(HeldMutations)`. The bare `.mutation` reads still in the code are only the "primary" field passed next to the list, or sort and diff keys that also include the list. No controller reads `mutation` alone. VERIFIED by trace — [HUDController.luau:731-732, 1333-1334](src/client/Controllers/HUDController.luau); [PondVisualController.luau:285-288, 395-413](src/client/Controllers/PondVisualController.luau); [HoldVisualController.luau:496-511](src/client/Controllers/HoldVisualController.luau); [ReelController.luau:596-601](src/client/Controllers/ReelController.luau); [ManagementPanel.luau:464](src/client/UI/ManagementPanel.luau)
- Secret tier: `Kit.RarityTier` finds the tier in `Rarities.Order`, so pips go up to 7. Rims treat Mythic and Secret as the two animated kinds (`Kit.SecretRim` scanline). The bite "!" glow handles Secret. OddsModal leaves room for seven pips. CatchOdds loops over `Rarities.Order` and hides uncaught species (including Secrets) as "???" whenever the server leaves out `id`. The Mythics board counts Mythic + Secret. VERIFIED by trace — [Kit.luau:893, 949-1055](src/client/UI/Kit.luau); [FishingVisualController.luau:692-705](src/client/Controllers/FishingVisualController.luau); [OddsModal.luau:197](src/client/UI/OddsModal.luau); [CatchOdds.luau:101-145](src/client/UI/CatchOdds.luau); [LeaderboardController.luau:89-93](src/client/Controllers/LeaderboardController.luau)
- GachaRevealController's per-rarity `INTENSITY` table has only Common..Mythic, and the code indexes it without a fallback (`INTENSITY[rarity].pulseTitle`, `INTENSITY[bestRarity].flash`). Today this is safe because no rod or bait is Secret ("no rod or bait is Secret", CLAUDE.md). It will error the moment a Secret rod, bait or crate entry is added. LOW (latent), VERIFIED by trace — [GachaRevealController.luau:232-305, 1104, 1448, 1514, 1962](src/client/Controllers/GachaRevealController.luau)
- Index counter: the tab badge and the Index header use `#Creatures.List` (67), which includes the 3 Secrets and the rotating seasonal species. The header text says "Discover all 67 species to claim Gold milestones…", but Secrets count toward no roster goal (`Rarities.CountsForCompletion`). The playtest HUD showed "0/67" and then "1/67" on the INDEX tile. LOW (wording, not logic), VERIFIED in playtest (screenshots Audit_HUD_1 / Audit_Reel_3) — [HUDController.luau:1560-1588, 1675-1686, 2764-2765](src/client/Controllers/HUDController.luau)
- Titles: TitleController only shows ids that pass `Titles.Get(raw)`. The chat prefix uses fixed developer strings and does not yield. Server answers to bad input were correct in the playtest (see section 7). VERIFIED — [TitleController.luau:43-67, 141-155](src/client/Controllers/TitleController.luau)

### Inferences
- The snapshot is built by the server (DataService migrates old saves), so nil-field risk on the client is low. The code that does read optional data (`snapshot.index`, `(snapshot :: any).index`, `crateState`) already guards it.

### Gaps
- Not checked line by line: every ManagementPanel row builder for keepsake / prestige nil paths (the file is 3,445 lines). Only the HUD backpack keepsake branch was read.

## 2. ReelController: lineGen, 12 s watchdog, death/respawn reset, Settle; can the reel get stuck?

### Takeaway
The hard-reset paths (death, respawn, 12 s watchdog, lineGen dropping late answers) work; death during a reel was verified in the playtest. There is one real stuck-line bug: if the player cancels right as the fish bites, the client goes Idle while the server stays in `Biting` for up to 75 s, and every new cast is refused with "Your line is already in the water." The client never sends `ResetLine` for this.

### Cited Findings
- **MEDIUM, VERIFIED (server side reproduced in the playtest, client side traced): cancelling at the bite leaves the line stuck for up to 75 s.**
  - `cancelCast()` sets `state = "Idle"`, unlocks movement and only then calls `CancelCast`. It ignores a failed answer (it only shows the "Line reeled in." toast) — [ReelController.luau:1090-1105](src/client/Controllers/ReelController.luau)
  - The server refuses a cancel once the session is `Biting` ("Nothing to cancel."), and keeps the session until `expiresAt = biteDelay + MAX_REEL_TIME (75 s)` — [FishingService.luau:68, 637-683, 698-711](src/server/Services/FishingService.luau)
  - The `Bite` event that arrives after the local cancel is dropped because `state ~= "Waiting"`. The next `Cast` returns `reason = "LineOut"`, which `showCastBlocked` turns into a plain toast with no fix button. Nothing calls `ResetLine` — [ReelController.luau:1169-1196, 2247-2255](src/client/Controllers/ReelController.luau); [FishingService.luau:472-475](src/server/Services/FishingService.luau)
  - Playtest reproduction (Client datamodel, real remotes): `Cast` → ok (castId 2, biteDelay 2.50) → waited for `FishingState == "Biting"` → `CancelCast` = `{"ok":false,"error":"Nothing to cancel."}` → `Cast` 1.6 s later = `{"ok":false,"error":"Your line is already in the water.","reason":"LineOut"}`, and `FishingState` was still `Biting`. `ResetLine` then cleared it (`cleared:true`).
  - Failure scenario: the bobber dips and the player taps [E] / CANCEL at that moment (the bite and the tap cross on the network). The player sees "Line reeled in.", then the bobber keeps showing the "!" (FishingState is still Biting), CAST says the line is already out for up to 75 s, and a non-Common bait is lost (`loseFish(..."TimedOut")` refunds only Common bait).
  - The same client-Idle / server-session split happens when (a) `CancelCast` is rate-limited ("Slow down!", 0.2 s limit): the client is already Idle and the server stays Waiting, then Biting; and (b) the "bite never arrived" safety net goes Idle after `biteDelay + 8` s without asking the server — [ReelController.luau:1284-1292](src/client/Controllers/ReelController.luau); [FishingService.luau:699-701](src/server/Services/FishingService.luau). (b) needs a lost RemoteEvent, so it is unlikely.
- 12 s watchdog: `tryCast` and `finishReel` each start a `task.delay(12)` tied to `lineGen` and call `ResetLine(true, …)` if the request has not come back. A late answer under an older `lineGen` is dropped (the Cast path also sends `ResetLine` so the server forgets the cast). `ResetLine` bumps `lineGen`, sets `castId = 0`, disconnects the RenderStepped reel loop, unbinds the CAS sink, hides the reel frame, clears selling/placing, dismisses the card and restores movement. VERIFIED by trace — [ReelController.luau:784-834, 1199-1262](src/client/Controllers/ReelController.luau)
- Death/respawn: `Humanoid.Died` (current character only) and every `CharacterAdded` call `ResetLine(false)`. Playtest: during a live reel (`ReelMeter.Visible = true`, WalkSpeed 0), setting Health to 0 gave `ReelMeter.Visible = false` and `FishingState = Idle` within 1 s; after respawn WalkSpeed was 16 and FOV about 70. VERIFIED in playtest — [ReelController.luau:2214-2236](src/client/Controllers/ReelController.luau)
- Settle: the reel opens with the zone and fish pinned for `ReelMastery.Settle.Seconds`, with no input and no gain or drain, and the reel proper starts at `startedAt`. VERIFIED by trace — [ReelController.luau:932-975](src/client/Controllers/ReelController.luau)
- [E] casting is blocked while any ProximityPrompt is shown (`promptsShown` goes up on `PromptShown` and down on `PromptHidden`, never resets). In the playtest the first [E] press near Deckhand Wren triggered her prompt (a teleport to the falls) instead of a cast, as designed. If a prompt is destroyed or streamed out while shown and `PromptHidden` does not fire, `promptsShown` would stay above 0 and [E] would never cast again (the on-screen CAST button still works). LOW, SUSPECTED (not reproduced; whether `PromptHidden` fires on destroy was not confirmed) — [ReelController.luau:2272-2277](src/client/Controllers/ReelController.luau)
- Observation (design, not a client bug): the player's first catch was landed with **no input at all**. Simulated [E] only cast, nothing was held, and the result was "★ PERFECT, +3% weight", with the first-catch quest and the 500 discovery bonus paid. That fits `Rarities.BeginnerAssist` (+50% zone on catch 1) combined with the zone drifting to the wall when released. Whether no-input catches still happen after the assist tapers (catch 10) was not tested. VERIFIED in playtest (screenshot Audit_Reel_3)
- `ContextActionService:BindActionAtPriority` is used to swallow Space/E while reeling. Roblox best-practices guidance says CAS "is being sunset" in favour of the Input Action System. LOW (future deprecation) — [ReelController.luau:861-876](src/client/Controllers/ReelController.luau); [Input Action System docs](https://create.roblox.com/docs/input/input-action-system.md)

### Inferences
- Fix shape for the owner (not done here): when `CancelCast` fails, or `Cast` returns `LineOut`, send `ResetLine` (or go back to "Waiting" and let the bite through). The server's ResetLine already counts a Biting session as `TimedOut`, so this cannot be used to re-roll a bite.

### Gaps
- The cancel race was not reproduced through the real UI with simulated key timing. The client half is traced, the server half reproduced.

## 3. Leaks and per-frame loops

### Takeaway
Per-player visuals are cleaned up on `PlayerRemoving` (FishingVisual, HoldVisual, CastPose, TitleController) and creature previews unhook on `Destroying`. No real leaks found. Two small always-on costs remain: a few loops that keep running when idle.

### Cited Findings
- FishingVisualController destroys a player's visual and recent-cast record on `PlayerRemoving`, and rebuilds whenever `RodId` or `RodSkin` changes, which also tears down that finish's FinishFx rod and aura. VERIFIED by trace — [FishingVisualController.luau:945-971, 470-471](src/client/Controllers/FishingVisualController.luau)
- HoldVisualController: `PlayerRemoving → destroy`, and the model is destroyed whenever the `Held*` attributes clear or `HeldSeq` changes. CastPoseController: `PlayerRemoving → stop + forget`. TitleController: `untrack` disconnects its three connections and destroys the BillboardGui. VERIFIED by trace — [HoldVisualController.luau:484-519](src/client/Controllers/HoldVisualController.luau); [CastPoseController.luau:494-500](src/client/Controllers/CastPoseController.luau); [TitleController.luau:105-116, 164-168](src/client/Controllers/TitleController.luau)
- ModelPreview: each preview removes itself from `spinners` / `known` on `Destroying`. The shared RenderStepped spin connection is never disconnected once created, so after the first spinning preview it runs an empty loop every frame for the rest of the session. Kit's prismatic-rim Heartbeat does disconnect when no rims are left. LOW (tiny per-frame cost), VERIFIED by trace — [ModelPreview.luau:108-118, 146-150](src/client/UI/ModelPreview.luau); [Kit.luau:944-977](src/client/UI/Kit.luau)
- A preview removed by un-parenting rather than `Destroy()` would stay in `known` forever. Every caller seen destroys (`cardPreview:ClearAllChildren()`). LOW, SUSPECTED only if a future caller re-parents — [ReelController.luau:330, 593](src/client/Controllers/ReelController.luau)
- PreSimulation/PreRender loops (FishingVisual, HoldVisual, CastPose, PondVisual, Waterfall, Ambient, HubNpc, Waypoint, Weather) are permanent connections that check distance and LOD inside. FishingVisual builds and keeps a rod model for every player with a `RodId` (far players get `hideAll`), and HoldVisual builds the carried creature for every carrying player whatever the distance. Not leaks, but costs that grow with player count. LOW — [FishingVisualController.luau:951-969, 741-746](src/client/Controllers/FishingVisualController.luau); [HoldVisualController.luau:488-519](src/client/Controllers/HoldVisualController.luau)
- Playtest snapshot after a catch, a death and a respawn: PlayerGui held about 3,072 instances with 1 ViewportFrame (panels are built on demand), `Workspace.FishingVisuals` had 1 child (65 descendants), and the TitleTag gui was empty (no title worn). No duplicates after the respawn. VERIFIED in playtest

### Inferences
- The FishingVisual/HoldVisual loops call `Players:GetPlayers()` and read several attributes per player every frame. With 6 players this is small.

### Gaps
- Opening the Fish Index (67 silhouette ViewportFrames, each a full 20-58-part creature model) was not profiled. Memory growth from opening and closing it repeatedly was not measured.

## 4. Streaming safety and AnimationConstraint vs Motor6D

### Takeaway
Most world access goes through `Lod.CharacterRoot` / `Lod.InWorld`, and both pose controllers accept AnimationConstraint joints. TitleController is the exception: it adorns the Head directly and only refreshes when the adornee's own parent becomes nil.

### Cited Findings
- FishingVisual and HoldVisual skip players whose root is streamed out (`Lod.CharacterRoot`). CastPoseController skips throttled Animators (`Animator.EvaluationThrottled`), as Roblox guidance recommends for layered `Transform` writes. VERIFIED by trace — [FishingVisualController.luau:736-747](src/client/Controllers/FishingVisualController.luau); [HoldVisualController.luau:409-420](src/client/Controllers/HoldVisualController.luau); [CastPoseController.luau:408-418](src/client/Controllers/CastPoseController.luau); [AnimationConstraint docs](https://create.roblox.com/docs/reference/engine/classes/AnimationConstraint.md)
- Joint types: CastPose accepts `AnimationConstraint` or `Motor6D`, and HoldVisual's `setJointTransform` does the same. Neither writes C0/C1. Roblox guidance: from 2027-02-18 all R15 avatars use AnimationConstraint joints, and writing C0/C1 errors. VERIFIED by trace — [CastPoseController.luau:203-204](src/client/Controllers/CastPoseController.luau); [HoldVisualController.luau:83-87](src/client/Controllers/HoldVisualController.luau)
- HoldVisual overwrites the arm joints' `Transform` absolutely every frame while a fish is carried, without checking `EvaluationThrottled`. Because the write is absolute it does not compound. CastPose stands down while `HeldSpecies` is set. VERIFIED by trace — [HoldVisualController.luau:371-407](src/client/Controllers/HoldVisualController.luau); [CastPoseController.luau:393](src/client/Controllers/CastPoseController.luau)
- TitleController: `head(player)` uses `player.Character:FindFirstChild("Head")` with no `Lod.InWorld` check. `cull()` refreshes only when `adornee.Parent == nil`, and the Head's parent is the character model, which stays set when the whole model streams out. A refresh is skipped altogether when the adornee is nil, for example when `WaitForChild("Head", 10)` timed out on a slow join. Failure scenario: a remote player whose Head was missing at `CharacterAdded` time, or whose character is re-created by streaming, keeps no tag or a stale adornee until their title or `HeldUid` changes or they respawn. LOW, SUSPECTED (how Roblox handles streamed-out remote characters was not confirmed) — [TitleController.luau:33-41, 63-66, 95-100, 120-137](src/client/Controllers/TitleController.luau)
- Unattributed load warning, seen 5 times right after join: `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. The id is not in `src/`, and a Client-datamodel scan of Texture/Image/SoundId/MeshId/AnimationId properties found no instance holding it. It is probably the tester's avatar or a Studio plugin, not game code. VERIFIED in playtest (source unknown)

### Gaps
- Not checked: whether streaming-out of Atomic vendor/NPC models ever leaves a shown ProximityPrompt counted (see section 2).

## 5. Phones-first layout (compact rules)

### Takeaway
On desktop the HUD keeps both bottom corners for CAST and Settings, as designed. On phones the compact layout moves CAST up-right and puts the Settings tile beside the tray. By computation, with 7 tray tabs (the code comment still says six) the Settings tile reaches into the 190-px jump-button clearance on a 667-pt-wide phone and overlaps where the real jump button sits on a 568-pt-wide phone. Not checked in the Device Simulator in this session.

### Cited Findings
- Compact rules: `Kit.Compact` = MinScale 0.72, ThumbstickClearance 190, JumpClearance 190, ButtonHeight 46, TouchFloor 62; `Kit.HudRow.CompactHeight` 48. AutoScale uses `min(Y/820, X/1180)` clamped to the floor. — [Kit.luau:490-524, 543-567](src/client/UI/Kit.luau)
- Compact CAST and its bait tile anchor bottom-right at `-JumpClearance` (above the jump button). Desktop CAST sits bottom-left at (20, -50). — [HUDController.luau:3441-3452, 3541-3551](src/client/Controllers/HUDController.luau)
- Compact Settings dock: `AnchorPoint (0,1)`, `Position (0.5, menuWidth/2 + 8, 1, -12)`, size `(52+16) x 68`. Tray: `TRAY_TILE_COMPACT = 52` ("fixed: six tiles must fit between the thumbstick and jump"), but `TAB_ORDER` now has 7 tabs (Backpack, Rods, Baits, Pond, Index, Shop, Tide), so `menuWidth = 7·52 + 6·5 + 16 = 410`. LOW–MEDIUM, SUSPECTED (computed, not simulated) — [HUDController.luau:224, 1970, 3672-3683, 3873-3882](src/client/Controllers/HUDController.luau)
  - 667x375 pt phone (iPhone 7/8/SE2 class): scale 0.72, design canvas about 926 px wide. The Settings tile spans x 676-744, which reaches into the jump clearance (x > 736) by about 8 px. That stays clear of the real jump button by my estimate (below).
  - 568x320 pt phone (iPhone SE 1st gen class): canvas about 789x444. The tray spans 190-600 (touching the thumbstick clearance) and the Settings tile x 608-676, y 364-432. If the default touch jump button on small screens is 70 pt at (screen − 95, screen − 90) pt, about x 657-754, y 319-417 in design px, the Settings tile overlaps it. The jump-button geometry is from my memory of the default PlayerModule, not from a cited source.
- Desktop playtest screenshot (1526x721 viewport, not compact): CAST bottom-left, the 7-tile tray centred, Settings bottom-right, the QUESTS/CLAIM/guide card/ROBUX STORE left column, the TELEPORT list right, and nothing overlapping except the NPC speech BillboardGui ("Tap GO FISH…"), which touches the left edge of the GOLD panel (a 3D billboard, so it moves with the camera). VERIFIED in playtest (Audit_HUD_1)
- Newer screens (PondFullModal, StorePage, TidePage) build their buttons through `Kit.RoleButton(..., role, buttonHeight)` or ManagementPanel rows, which apply the compact minimum height. Not checked on a phone preset in this session. SUSPECTED OK — [PondFullModal.luau:93-105](src/client/UI/PondFullModal.luau); [Kit.luau:695-720](src/client/UI/Kit.luau)

### Inferences
- The memory notes say the owner checked the HUD on the iPhone 7 and Galaxy A06 presets on 2026-12-18. The 568-pt case may simply not be among the presets used.

### Gaps
- The `rbx-device-simulator-lua` run was not done (it needs the device set in Edit mode before play, and this audit was limited to one playtest). The compact layout scope is UNTESTED in this session.

## 6. Client prediction / trusting its own values

### Takeaway
The client sends intents only and draws Gold and inventory from StateSync. It does compute three displayed values itself, and two of them drift from the server: sell prices leave out the live Gold multiplier, and the Bait Crate / Merchant timers use the device clock instead of server time.

### Cited Findings
- **Sell prices ignore the live Gold event.** The catch card ("SELL FOR …g"), the backpack rows and the bulk sell use `Prestige.SellValue(prestige, creature)`. The server pays `LiveConfigService.ScaleGold(Prestige.SellValue(...))`, where `ScaleGold = floor(amount × effective.gold)`. During a LiveGold event the UI shows less than the player is paid. The `LiveGold` attribute is only read by LiveEventController. The backpack "Sell" sort uses `PondConfig.SellValue` with no Prestige multiplier, which keeps the order the same, so it is harmless. LOW, VERIFIED by trace — [ReelController.luau:591](src/client/Controllers/ReelController.luau); [HUDController.luau:587, 675](src/client/Controllers/HUDController.luau); [PondService.luau:303, 334, 556, 643](src/server/Services/PondService.luau); [LiveConfigService.luau:185-190](src/server/Services/LiveConfigService.luau)
- **Crate stock and Merchant timers use the device clock (`os.time()`), while the server uses its own `os.time()`.**
  - Bait Crate "left" count: the client works out `rotationId = os.time() // RotationSeconds` and compares it with `snapshot.crate.rotationId`. On a phone whose clock is off by more than the rotation remainder, it shows full stock (15) when the server thinks the stock is used up, or the reverse, and the restock countdown is wrong. — [HUDController.luau:1484-1492](src/client/Controllers/HUDController.luau)
  - Merchant: the countdown is `resetsAt − os.time()`. The 1 Hz loop refetches when `os.time() >= merchantStock.resetsAt`. If the device clock runs ahead of the server, this is always true while the Baits tab is open, so `GetMerchantStock` is called about once a second for as long as the tab is open (bounded by the server's rate limit). If it runs behind, the old deal stays on screen after the server rotated. — [HUDController.luau:1076, 4153-4163](src/client/Controllers/HUDController.luau); server clock: [GachaService.luau:250-253](src/server/Services/GachaService.luau)
  - Severity MEDIUM–LOW, VERIFIED by trace (not reproduced: Studio client and server share a clock). Phones with a wrong clock are the failure case. Other countdowns already use `Workspace:GetServerTimeNow()` (weather, live events, social, seasonal) — [HUDController.luau:1881, 2232, 2250](src/client/Controllers/HUDController.luau); [LiveEventController.luau:147](src/client/Controllers/LiveEventController.luau)
- Inventory and Gold: no client-side changes to Gold or inventory were found. Purchases redraw from the next StateSync (TidePage states this in its header). ReelController keeps PLACE NOW / POND FULL in step with `ClientState.OnState`. VERIFIED by trace — [TidePage.luau:6](src/client/UI/TidePage.luau); [ReelController.luau:2210-2216](src/client/Controllers/ReelController.luau)

### Inferences
- Fixing the timers would mean using `Workspace:GetServerTimeNow()` for `rotationId` and `restockIn`, and having the server send `rotationId` / `resetsAt` for the crate as it already does for the Merchant.

### Gaps
- Not measured: how often real players' device clocks are skewed. No source was looked up.

## 7. Playtest results (Studio available; one playtest)

### Takeaway
The server started cleanly ("[ReelItIn] Server ready") with no script errors or warnings from game code over the whole session. Every bad-input remote call was refused with a clear error. The cancel-at-bite stuck line (section 2) was reproduced through the remotes. Death during a reel resets correctly.

### Cited Findings (all VERIFIED in playtest, Studio "Reel it in", placeId 82051242749395, rojo connected)
- Console: `[DataService] Studio session - using in-memory profiles`, `[ReelItIn] Server ready`, `[Admin] … is an admin on this server`. ConfigService "Config value not found" notices for HudQuestsMode, LuckMultiplier, GoldMultiplier, MutationMultiplier, EventCalendar, UpdateSchedule (expected: no Configs are published). AnalyticsService funnel, custom and economy events fired. 5x `rbxassetid://203785492 … Asset type does not match` (not from `src/`, see section 4). **No script errors, no stack traces.**
- Remote calls from the Client datamodel via `require(ReplicatedStorage.Shared.Net).Invoke`, spaced 1.1 s apart:
  - `Cast({1,2}, "x")` → `{"ok":true,"castId":1,"biome":"Freshwater","baitId":"Earthworm","biteDelay":2.66}`. Extra arguments are ignored, so this is valid. The player was standing inside `FreshwaterRiver` (checked from the Server datamodel: root (85.2, 3.1, -71.0), zone (60, 8, -36), size 60x24x150, inside the +6 margin).
  - `ReelFinish(999999, true, true)` → `{"ok":false,"error":"No fish on the line."}`
  - `ReelFinish("abc", "yes")` → `{"ok":false,"error":"No fish on the line."}`
  - `ClaimTitle("NotATitle")` → `{"ok":false,"error":"Unknown title."}`; `ClaimTitle()` → `{"ok":false,"error":"Invalid request."}`
  - `EquipTitle("BestiaryMaster")` (not owned) → `{"ok":false,"error":"Claim this title in the Fish Index first."}`
  - `GetCatchOdds("Thermal")` at Tide 0 → `{"ok":false,"reason":"BiomeLocked","error":"This water opens at Tide level 1. Own all 8 pond slots, then do a Tide Reset."}`; `GetCatchOdds(42)` → `{"ok":false,"error":"Invalid request."}`
  - `CancelCast()` with nothing out → `{"ok":false,"error":"Nothing to cancel."}`; `ResetLine()` with the Biting session from the first Cast → `{"ok":true,"cleared":true,"baitRefunded":true}` (Earthworm is Common, so it is refunded on a TimedOut)
  - Cancel race: `Cast` → wait for `Biting` → `CancelCast` = "Nothing to cancel." → `Cast` = `LineOut`, FishingState still `Biting` (section 2).
- Real input flow (simulated [E] key): the first [E] next to Deckhand Wren triggered her prompt and moved the player to the falls (-17, 3, -185) instead of casting. The second [E] cast. The reel UI showed `REELING: ??? | COMMON | DARTER • 56% | ★ PERFECT | HOLD to pull right • RELEASE to drift left…` with WalkSpeed 0. The undiscovered species correctly showed "???". The catch landed with no hold input as a PERFECT (+3% weight). Toasts: "New species logged! +500 Gold discovery bonus" and "Quest complete: Catch your first fish, Reward: 2,500 Gold". Gold 3,000, guide moved to step 2/7 "PLACE IT", Backpack 1/30, Index 1/67, the QUESTS button showed a "1" badge. The catch card had auto-dismissed (`beat.hold`) before the state was read.
- Death mid-reel: ReelMeter hidden and FishingState Idle within 1 s; after respawn WalkSpeed 16 and FOV back to default (section 2).
- Screenshots: `Audit_HUD_1` (spawn HUD at the pond), `Audit_Reel_2` (after the Wren prompt teleport), `Audit_Reel_3` (after the first catch, with the PERFECT stamp and toasts). Saved by the tool under `C:\Users\Admin\.claude\projects\D--CODE-reel-it-in\6e85129e-57a5-44f0-9a49-aca26545f65b\tool-results\` (mcp-roblox-studio-blob-1797546734997-g3lskn.jpg, -1797546752950-qooy3g.jpg, -1797546771255-q9yqwh.jpg).
- The playtest was stopped ("Game Stopped"). The place was not saved and nothing in Edit mode was changed. The only Edit-mode call was a read-only query (script line counts, `StudioSavesEnabled`, `GreyboxVersion = 6`, `StreamingEnabled = true`).

### Inferences
- The server-side validation that the client relies on behaves as the contracts table describes, for every bad input tried.

### Gaps (untested scope)
- Phone presets / compact layout (Device Simulator), panels (Backpack, Index silhouettes, Titles section, Bait Crate, Tide/Exchange page, PondFullModal, OddsModal with the Secret tier), the catch card buttons (Sell / Place / Keep), multi-player visuals (FinishFx on remote players, TitleTag on others, streaming in and out), and AlwaysOnTop BillboardGuis (which `screen_capture` does not draw) were NOT exercised in this playtest.
- `luau-lsp analyze` was not run (missing definitions file).
