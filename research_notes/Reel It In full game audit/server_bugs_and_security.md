# Reel It In: server correctness and security audit (main @ 926a59c, 2026-12-18)

Scope: `src/server` (init, 22 services, 2 utils, ~9.8k lines) and the shared modules they call (`Net`, `Types`, `Config/Prestige`, `Config/Rods`, `Config/Monetization`, `Config/Mutations`, `Config/Admin`, `Config/IndexRewards`). Audit only: no file was edited, no Studio session or playtest was used. Every code citation is a path and line on main. "VERIFIED" = the path was traced in code; "SUSPECTED" = depends on engine timing or platform behaviour the code alone cannot prove. Rules audited against: CLAUDE.md "Coding conventions" and "Contracts", the Systems Scripter critical rules (`.agents/game-development/roblox-studio/roblox-systems-scripter.md:28-40`: server is truth, validate every remote).

Severity summary (details under each question):

| # | Sev | Finding | Where | Status |
| :-- | :-- | :-- | :-- | :-- |
| 1 | High | Same-server rejoin loads stale data: a lock held by this server's own JobId is treated as "ours", so a rejoin during the old session's release reads the last autosave, then the old release save unlocks and the new session's autosave overwrites the newer data (rollback) | `DataService.luau:430-432, 446-456, 591-608` | VERIFIED path, timing SUSPECTED |
| 2 | Medium-High | Game-pass grants trust `PromptGamePassPurchaseFinished(wasPurchased)` without re-checking ownership; community reports say exploiters can fire it -> free +2/+4 pond slots, Gold Aura and Robux rod finishes for the session | `MonetizationService.luau:646-667` | SUSPECTED (platform exploit is community-reported) |
| 3 | Medium | BindToClose can return before saves already started by PlayerRemoving finish (the `releasing` guard makes the second call return at once and `pending` drops to 0) | `DataService.luau:591-608, 813-826` | VERIFIED path, shutdown ordering SUSPECTED |
| 4 | Medium | Release save is delayed by yielding releasing callbacks (LeaderboardService does up to 3 OrderedDataStore SetAsync with 2 s + 4 s retries each) before the profile save starts; eats the 30 s shutdown budget | `DataService.luau:597-605`, `LeaderboardService.luau:534-538, 246-259` | VERIFIED |
| 5 | Medium | ProcessReceipt can acknowledge a purchase that was never persisted: a retry (or concurrent duplicate call) finds the in-memory PurchaseId and returns PurchaseGranted although `SaveNow` failed | `MonetizationService.luau:388-392, 428-432` | VERIFIED |
| 6 | Medium | An autosave that is retrying (after a failed attempt) can finish after the release save and re-write the session lock (`release = false`), locking the player out of every other server for up to 15 min (then a kick after ~24 s of load attempts) | `DataService.luau:483-528, 801-811` | VERIFIED |
| 7 | Medium | Admin-granted fish make "earned" Gold: `/admin fish` (live) creates any species at up to 12x weight with any stack of mutations; selling it or its pond income goes through `AddGold` with `countsAsEarned` default true -> Gold Earned board and Tide Pearls, defeating the "admin Gold is not earned" rule | `DevService.luau:100-136`, `Admin.luau` LiveCommands, `PondService.luau:556-560, 881` | VERIFIED |
| 8 | Medium-Low | Referral credits lost: `takePending` deletes the pending entries from the DataStore, then they are dropped if the inviter left meanwhile; the invitee side marks `inviteeRewarded` before `creditInviter`, whose failure is only warned | `ReferralService.luau:145-195, 246-277, 224-227` | VERIFIED |
| 9 | Medium-Low | Offline earnings and the offline "vault" ignore Robux pass slots: PondService's load callback runs before MonetizationService creates entitlements, so pass-slot fish (up to 4 of 12) earn nothing offline for paying players | `PondService.luau:762-786`, `init.server.luau` order, `MonetizationService.luau:639-644` | VERIFIED |
| 10 | Low-Medium | `GetState`, `GetPonds`, `GetBestCatches` and `Teleport` (failure paths) have no RateLimiter; `GetState` rebuilds the full snapshot (index view over 67 species, milestones, titles, quests, store) per call | `DataService.luau:725-731`, `PondService.luau:855-864`, `BestCatchService.luau:67-69`, `TravelService.luau:120-193` | VERIFIED |
| 11 | Low | Bite payload sends `speciesId` even when `known = false`, contradicting the contract that the client never learns an undiscovered species before the catch | `FishingService.luau:677-685` | VERIFIED |
| 12 | Low | Bait spent on a cast is lost (not refunded) when the player leaves while the line is Waiting (premium bait included) | `FishingService.luau:984-987` | VERIFIED |
| 13 | Low | `reconcile()` is not pcall'd: a corrupt save throws after the session lock was taken, leaving the player in game with no profile and no kick, and the lock held for 15 min | `DataService.luau:575` | VERIFIED |
| 14 | Low | Renamed milestone ids (`Discover9` -> `DiscoverHalf`, `CompleteAll12` -> `CompleteAll`) have no migration: old claims stop counting, so a player who claimed `CompleteAll12` loses its permanent Luck until they complete the new 60-species goal | `IndexRewards.luau:146, 204`, `IndexService.luau:49-57` | VERIFIED |
| 15 | Low | Paid random products (`GuaranteedEpicPull`, `LuckyMultiPull`) have real ids while `SellRandomItems = false`; any prompt (exploit client or stale UI) is refused with NotProcessedYet forever | `Monetization.luau:73, 189-215`, `MonetizationService.luau:394-407` | VERIFIED |
| 16 | Low | Unbounded per-userId caches for the server's lifetime: BestCatch `best`, Leaderboard `nameCache` / `localScores` / `lastWritten`, Referral `inviterNames` | see Q7 | VERIFIED |
| 17 | Info | Reel minigame trust: a modified client can report success / Perfect at exactly the minimum time on every bite (auto-catch bots, max Perfect combo). Accepted by design | `FishingService.luau:813-834` | VERIFIED |

## 1. Does every RemoteFunction in Net.luau have a handler that rate-limits, checks the profile, type-checks every argument and checks ownership/affordability before mutating?

### Takeaway
All 49 RemoteFunctions (plus Studio-only `DevCommand`) have exactly one handler, every handler is wrapped in `pcall` by `Net.Handle`, and every mutating handler type-checks its arguments and checks ownership / affordability before it mutates. The gaps are rate limits on four read-mostly handlers and a few minor validation inconsistencies; no handler lets a client mint Gold, creatures or bait.

### Cited Findings
- `Net.Handle` wraps each handler in `pcall` and returns `{ ok = false }` on error, so a bad argument can never hang `InvokeServer` — `src/shared/Net.luau:145-155`. Side effect: an error midway through a handler keeps any mutation made before it (no rollback). No handler was found that can error on client input.
- No `InvokeClient` anywhere on the server; all server->client traffic is `FireClient`/`FireAllClients` (grep of `src/server`).
- Handler table (R = RateLimiter, P = profile loaded check, T = argument type checks, O = ownership/affordability):

| Remote | File:line | R | P | T | O / notes |
| :-- | :-- | :-- | :-- | :-- | :-- |
| GetState | DataService.luau:725 | **no** | yes | n/a | read-only, but builds the full snapshot |
| SaveSettings | DataService.luau:733 | 0.2 s | yes | table, <=16 string keys, numbers 0..1 (NaN rejected), booleans | ok |
| GetPonds | PondService.luau:855 | **no** | **no** | n/a | read-only, builds every pond's snapshot |
| Cast | FishingService.luau:462 | 0.75 s | yes | no args | line-out, backpack, alive character, zone, Tide gate, bait/biome; bait spent only after every check |
| CancelCast | FishingService.luau:698 | 0.2 s | no (refund re-checks profile) | none | only `Waiting` sessions |
| ReelFinish | FishingService.luau:776 | 0.25 s | yes | castId number == session id, perfect boolean/nil, success `== true` | single use (`sessions[player] = nil` before any outcome), Biting only, MinReelTime x 0.85 floor, Perfect window |
| ResetLine | FishingService.luau:734 | 1 s | no (refund re-checks) | none | Biting -> TimedOut (premium bait not refunded) |
| Equip | FishingService.luau:919 | 0.15 s | yes | two strings | rod must be owned; bait id must exist (ownership checked at cast) |
| GetCatchOdds | FishingService.luau:402 | 1 s | yes | biome string, bait string/nil | biome known + Tide-open, bait owned and compatible |
| PondPlace | PondService.luau:397 | 0.15 s (shared "PondEdit") | yes | uid string, slot integer (NaN/inf rejected) | owns creature, not keepsake, slot <= max |
| PondRemove | PondService.luau:440 | shared | yes | slot integer | slot occupied, backpack cap; **no 1..max range check** (harmless: key lookup) |
| EquipBestPond | PondService.luau:464 | 0.5 s | yes | none | skips keepsakes |
| BuySlot | PondService.luau:511 | 0.5 s | yes | none | `TrySpendGold`, cap MaxGoldSlots |
| SellCreature | PondService.luau:534 | 0.1 s | yes | uid string | owned, not locked (keepsakes are locked), not slotted |
| SellBulk | PondService.luau:589 | 0.35 s | yes | table, at most 30 entries, de-duplicated, strings only | same rules per uid |
| ToggleLock | PondService.luau:564 | 0.15 s | yes | uid string | owned, keepsake refused |
| Bless | PondService.luau:651 | 1 s | yes | number | target online + loaded, not self, cooldown, distance (when map exists; client-controlled position) |
| RodPull | GachaService.luau:102 | 0.4 s | yes | number; `Rods.GetPullBatchCost` accepts only 1 or 10 (`Rods.luau:280-287`) | `TrySpendGold`; pulls counted before granting (welcome pull single-use) |
| FuseRod | GachaService.luau:145 | 0.25 s | yes | rodId string | owned, not maxed, `TrySpendGold` |
| BuyBait | GachaService.luau:220 | 0.15 s | yes | string, integer 1..100 | price exists (chase baits have none); **no Tide gate on Thermal baits** (player can buy unusable bait; self-harm only) |
| GetMerchantStock | GachaService.luau:272 | 0.25 s | yes | none | read-only |
| BuyMerchantBait | GachaService.luau:300 | 0.25 s | yes | integer 1..maxBundles | per-rotation cap stored in profile, `TrySpendGold` |
| BaitCrate | GachaService.luau:359 | 0.3 s | yes | integer 1..MultiCount | stock per rotation in profile, `TrySpendGold`, pity |
| Teleport | TravelService.luau:120 | **no RateLimiter** (3 s cooldown only after success) | yes | kind string, plot integer 1..6 | Tide gate, alive, not fishing; re-checked after the streaming yield |
| GetBestCatches | BestCatchService.luau:67 | **no** | **no** | n/a | read-only |
| Hold | ShowcaseService.luau:109 | 0.3 s | yes | non-string = put away | owned, unslotted, not fishing |
| ClaimDailyReward | DailyRewardService.luau:74 | 1 s | yes | none | state committed before granting |
| GetLeaderboards | LeaderboardService.luau:333 | 2 s | yes | none | read-only |
| GetFriendsLeaderboard | LeaderboardService.luau:432 | 2 s + 30 s cache | yes | string/nil | read-only |
| ClaimIndexReward | IndexService.luau:207 | 0.5 s | yes | string | completed, unclaimed; claim committed before grant |
| ClaimTitle / EquipTitle | IndexService.luau:293, 319 | 0.5 s | yes | string | earned / owned |
| NotifyOptIn | NotificationService.luau:80 | 0.2 s | yes | whitelisted string | stage machine Offered -> Shown -> Done |
| TideReset | PrestigeService.luau:99 | 5 s | yes | confirm `== true`, expectedLevel number == current | all 8 slots, Pearls >= 1, not fishing, nothing held; no yields in the reset |
| BuyTideUpgrade / BuyTideShopItem / SetTideToggle | PrestigeService.luau:191, 225, 270 | 0.25 s | yes | strings / boolean | Pearl cost, shelf level, owned for toggles |
| GetStore / PurchaseIntent / EquipRodSkin / WatchOfflineAd | MonetizationService.luau:511, 542, 581, 606 | config rates | yes | key/skin strings length-capped (40 / 32) | entitlement checks; ad in-flight guard; reward only from the receipt |
| DevCommand (Studio only) | DevService.luau:238-244, Net.luau:115-121 | **no** | yes | per command | Studio-only, see Q6 |

- `DataService.AddGold` guards only `amount <= 0`, which lets NaN and +inf through — `src/server/Services/DataService.luau:641-646`. No current caller can pass NaN (`LiveConfigService.ScaleGold` rejects NaN, `LiveConfigService.luau:190-195`; admin amounts are parsed by `tonumber`, which does not produce NaN), so this is a latent guard gap, not an exploit. (`TrySpendGold` does reject NaN, `DataService.luau:656-660`.)
- The Exchange's repeatable Geode Satchel adds bait without the 9999 stack cap every other grant uses — `PrestigeService.luau:255-259` vs `GachaService.luau:216-218`. Cosmetic inconsistency.

### Inferences
- Rate-limit omissions (finding 10) are the only deviations from "every handler rate-limits". `GetState` is the expensive one: an exploit client looping `InvokeServer("GetState")` forces repeated full snapshot builds (index view iterates every species, milestone and title, `IndexService.luau:110-205`). Roblox's own per-client remote throughput cap bounds it, so this is a CPU nuisance rather than a takedown.

### Gaps
- Did not measure the cost of one `buildSnapshot`; the CPU impact of finding 10 is inferred, not profiled.

## 2. Can Gold, creatures or bait be duplicated or lost (races across yields, double claims, reel timing, refunds, auto-sell, Tide Reset, keepsakes)?

### Takeaway
The gameplay handlers themselves are race-free: none yields between its check and its mutation, every claim commits its "claimed" flag before granting, and the Tide Reset is one synchronous block. The real loss/rollback risks sit in persistence (Q4: same-server rejoin, retry relock, BindToClose), in the referral mailbox, and in the reel minigame's inherent client trust.

### Cited Findings
- Fishing: `Cast` and `ReelFinish` never yield; the session is cleared before any outcome is computed, so a second `ReelFinish` for the same cast gets "No fish on the line" — `FishingService.luau:788-794`.
- Reel timing: plain success needs `elapsed >= MinReelTime x 0.85` (server clock from `biteAt`) — `FishingService.luau:813-819`; Perfect needs `MinReelTime + Settle <= elapsed <= MinReelTime + Settle + 2 s` — `FishingService.luau:769-772`, `ReelMastery.PerfectWindow`. A modified client that waits exactly that long and sends `success = true, perfect = true` lands every bite with a maximal Perfect combo (+7% weight cap). Accepted by design (CLAUDE.md "The reeling minigame runs on the client; the server validates the result"); there is no server-side bot/AFK heuristic (finding 17).
- Bait refunds: before the bite any bait is refunded (`CancelCast`, `ResetLine`, death, respawn) — `FishingService.luau:698-711, 718-732`; after the bite only Common bait is refunded on a lost fish (`Rarities.RefundsLostFishBait`, ceiling "Common", `Rarities.luau:68, 298-300`). `refundBait` clears `session.baitId` so a unit is refunded at most once — `FishingService.luau:191-209`. Nothing in the `Cast` response or before the `Bite` event reveals the rolled fish, so cancelling cannot be used to re-roll.
- Bait lost on disconnect: `PlayerRemoving` deletes the session without calling `resetLine`, so a Waiting cast's bait (including Starlight Roe) is not refunded — `FishingService.luau:984-987` (finding 12).
- Undiscovered species leak: the Bite payload always includes `speciesId`, even with `known = false` — `FishingService.luau:677-685`; the CLAUDE.md contract says the client never learns the name before the catch (finding 11).
- Double-claims: Index milestones commit `claimedIndexRewards[id] = true` before paying — `IndexService.luau:223-233`; daily ladder commits `streak` / `lastClaimAt` first — `DailyRewardService.luau:84-96`; guide steps advance `quests.step` before `grant` (which re-enters via the `QuestReward` event) — `QuestService.luau:120-135`; dailies set `entry.done` before `grant` — `QuestService.luau:155-159`; titles check `owned` — `IndexService.luau:308-314`. No yields in any of them. VERIFIED no double-claim.
- Index first-catch bonus pays when `indexStats[species].count` was 0 — `IndexService.luau:412-423`. Admin/Dev `GrantCreature` marks the species discovered but never fires `Catch`, so a later real catch of that species still pays the "new species" bonus — `DevService.luau:124` (minor; Studio/admin only).
- Auto-sell: `AutoSellOverflow` skips slotted, `locked` (keepsakes are always locked, `PrestigeService.luau:146-150`) and the `HeldUid` fish, and runs after Epic+/Colossal auto-lock — `PondService.luau:263-313`, `FishingService.luau:854-872`. `AutoAppraise` skips new species, mutated, Colossal and locked fish — `PondService.luau:320-339`. VERIFIED: neither can sell a held, locked, slotted or keepsake fish.
- Keepsakes: refused by `PondPlace` (`PondService.luau:411-413`), `ToggleLock` (`:580-582`), single and bulk sell via the lock (`:549-551, 624-627`), `EquipBestPond` (`:476-480`); `Hold` allowed (`ShowcaseService.luau:69-95`). Matches the contract.
- Tide Reset: refuses while `IsFishing` or `FishingState ~= "Idle"` or a fish is held — `PrestigeService.luau:124-129`; the wipe, keepsake pick, Pearl payout and level bump happen with no yield in between — `PrestigeService.luau:131-155`; save is pushed with `task.spawn(DataService.SaveNow)` — `:173`. Rate limit 5 s plus `expectedLevel` makes a repeated request fail — `:100-115`. VERIFIED no double reset, no reset with a line out.
- Seed Purse Gold is set directly (not earned) and is logged as its own analytics source — `PrestigeService.luau:138-140`, `AnalyticsBridgeService.luau:279-289`.
- Referral mailbox: `takePending` removes the inviter's pending entries in an `UpdateAsync` (returns `{}`), then `claimPending` pays only if the profile is still loaded and the player is still in game; otherwise the taken entries are discarded — `ReferralService.luau:145-195` (finding 8). On the invitee side `inviteeRewarded = true` is set before `creditInviter`, and a failed credit (after 3 tries) is only warned — `ReferralService.luau:246-277, 224-227`.
- Referral abuse: rewards gate on a brand-new profile (`catches == 0`) and cap the inviter at `MaxInviterRewards` lifetime payouts — `ReferralService.luau:112-123, 279-290`. A farmer with alt accounts can still collect up to the cap (CLAUDE.md lists 20 payouts, each with 1 Starlight Roe).
- Merchant and crate caps are stored in the profile, so server hopping cannot reset them — `GachaService.luau:263-270, 351-357`.

### Inferences
- The highest-value "dupe-shaped" risk is not a dupe but a rollback (Q4 finding 1): a rejoin to the same server can roll a profile back by up to one autosave interval (90 s) plus whatever happened during the release, including a referral payout that was already removed from its mailbox.
- Finding 12 matters mostly for players with flaky connections using chase bait; a disconnect while Waiting costs one bait unit.

### Gaps
- Whether Roblox's per-key DataStore request queue guarantees in-order completion for two `UpdateAsync` calls issued by one server is not documented on the limits page fetched ([Data stores limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits)); ordering assumptions in Q4 are therefore marked SUSPECTED.

## 3. Is ProcessReceipt idempotent, safe without a loaded profile, safe with product id 0 placeholders, and does the PolicyService gate fail closed?

### Takeaway
Mostly yes: one `ProcessReceipt`, PurchaseId recorded with the grant, `SaveNow` before `PurchaseGranted`, `NotProcessedYet` when the profile is not loaded, id 0 never matches a product, and random items are refused until PolicyService answers. Two weaknesses: an in-memory PurchaseId can acknowledge a grant that never saved, and game-pass grants trust the client-observable purchase-finished event.

### Cited Findings
- Single callback set in `Start` — `MonetizationService.luau:784`; Roblox: the callback "can only be done once by one script on the server" ([Developer products](https://create.roblox.com/docs/production/monetization/developer-products)).
- No player / no profile -> `NotProcessedYet` — `MonetizationService.luau:382-386`; the Roblox sample does the same and says the receipt is retried when the user joins again ([Developer products](https://create.roblox.com/docs/production/monetization/developer-products)).
- Id 0 guard: `GetProduct(0)` and `GetPass(0)` return nil — `Monetization.luau:348-370`. Source state differs from CLAUDE.md ("every id is 0"): `PondExpansionI`, `MasterAquarium`, the finish passes and both random pulls now have real ids; only `AdOfflineDouble` (`id = 0`) and the Club (`id = 0`, `subscriptionId = "EXP-2057832500794884605"`) differ — `Monetization.luau:98-222`.
- Policy fails closed: state starts `{ known = false, restricted = true }`; random receipts return `NotProcessedYet` until known, and are refused when restricted or when `SellRandomItems = false` — `MonetizationService.luau:640, 394-407`, `Monetization.luau:73`. Because the two random products have live ids (finding 15), a prompt raised by an exploit client or stale UI leaves a receipt that is never acknowledged.
- Idempotency: `HasPurchase` -> `PurchaseGranted` — `MonetizationService.luau:388-392`; grant -> `RecordPurchase` -> `SaveNow`; on save failure `NotProcessedYet` — `:417-432`. The comment says the retry "finds the id ... and is acknowledged without a re-grant". Failure scenario (finding 5): `SaveNow` fails -> `NotProcessedYet`; Roblox retries while the player is still in this server; `HasPurchase` is true (memory only) -> `PurchaseGranted`; if the release save then also fails or the server crashes, the profile reverts to the last good save without the grant, and the receipt is closed. The same happens without any retry if Roblox calls the callback twice concurrently: the second call runs during the first call's `SaveNow` yield. Roblox's own sample records grants through a DataStore `UpdateAsync` keyed on PurchaseId and returns `PurchaseGranted` only from that recorded state ([MarketplaceService](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService)). Analytics side effect: the acknowledged-on-retry path skips the `RobuxPurchase` / `AdReward` event, so that Gold (offline double) is missing from the Economy dashboard.
- `PurchaseId` history is capped at 100 entries — `DataService.luau:53, 672-685`. Only matters if Roblox re-delivered a receipt older than the 100 most recent, which happens only for unacknowledged receipts.
- Game passes: ownership is `UserOwnsGamePassAsync` at load (2 tries, no later retry on failure) — `MonetizationService.luau:163-175, 325-347` — plus `PromptGamePassPurchaseFinished`, whose `wasPurchased = true` is trusted without a re-check ("Trust the purchase event") — `:646-667`. A DevForum report (April 2024) says exploiters can spoof `PromptGamePassPurchaseFinished` via `SignalPromptGamePassPurchaseFinished` and recommends re-checking ownership instead of rewarding ([DevForum thread](https://devforum.roblox.com/t/promptproductpurchasefinished-vulnerability-fix-free-gamepasses-dev-products/2943231)); the official MarketplaceService page has no such warning ([MarketplaceService](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService)), and a reply in the thread notes `UserOwnsGamePassAsync` can lag a fresh purchase because of caching (same DevForum thread). Impact if real: +2/+4 pond slots and the Gold Aura (income) and finish rods for that session; nothing persists (entitlements are session memory, `MonetizationService.luau:69, 641`).
- Robux never becomes Gold: Robux pulls refund 0 for maxed duplicates and fire no `RodPull` — `GachaService.luau:71-72, 414-435`.
- `DevReceipt` temporarily rewrites the shared config table (`item.id = -1`) across the `SaveNow` yield inside `processReceipt` — `MonetizationService.luau:706-726`. Studio-only (DevCommand), but a real receipt for that product arriving during the yield would not be found.
- Ad reward: `WatchOfflineAd` grants nothing itself; the reward comes from the receipt — `:606-635`. `AdOfflineDouble` has id 0, so the ad offer is currently never shown (`offlineOffer` returns 0 for unconfigured items, `:460-471`).

### Inferences
- Finding 5 needs two DataStore failures in one session, so it is rare, but it violates the "saved before PurchaseGranted" convention the header claims.
- If the spoof in finding 2 still works on the current engine, the fix pattern from the DevForum thread applies (re-check ownership); the code comment explicitly chose not to.

### Gaps
- No official Roblox statement confirms or denies that `PromptGamePassPurchaseFinished` is still spoofable in 2026; marked SUSPECTED.
- Whether Roblox refunds Robux for a developer-product receipt that is never acknowledged (finding 15) was not found in the fetched docs.

## 4. Is persistence correct (session locking, retries, BindToClose, failed-load kick, migrations, size, OrderedDataStore budget)?

### Takeaway
The design is right (UpdateAsync session lock, pcall + retries, failed load kicks on live servers, autosave, release on leave, BindToClose), but three lock edge cases can roll back or lock out a profile, and BindToClose does not wait for saves PlayerRemoving already started. Size and request budgets are comfortably within limits.

### Cited Findings
- Session lock: `lockIsForeign` returns false for a lock whose `jobId == game.JobId` — `DataService.luau:430-432`. Rejoin to the same server (finding 1): old Player's `onPlayerRemoving` first runs the releasing callbacks (LeaderboardService yields on SetAsync) and only then `saveProfile(release = true)` — `DataService.luau:591-608`. If the new Player object's `loadProfile` UpdateAsync runs first, it accepts the "own" lock and loads the last autosave — `:446-456`; the old release then writes newer data and clears the lock; the new session's next autosave (90 s) overwrites it with the stale copy and re-locks. Result: rollback to the previous autosave. `sessions` / `loading` are keyed by Player object, so nothing detects the same UserId — `:58-60, 553-557`. Roblox's "Reconnect" flow can land a player back in the same server, which is the realistic trigger (SUSPECTED timing).
- Retry relock (finding 6): `saveProfile` checks `sessions[player]` only at entry and then retries up to 3 times with 2 s / 4 s waits, writing `lock = { jobId, time }` when `release = false` — `:483-528`. An autosave spawned at `:806-808` whose first attempt failed can complete after the release save has cleared the lock, re-taking it with the current time; other servers then see a foreign lock for `LOCK_TIMEOUT` = 15 min (`:48`), and their `loadProfile` gives up after 4 attempts with 6 s waits and kicks (`:442-481, 570-573`). The same applies to `SaveNow` from a receipt or Tide Reset if it is still retrying when the player leaves.
- BindToClose (finding 3): it calls `onPlayerRemoving` per session and waits for `pending` to reach 0 (25 s max) — `:813-826`; but if PlayerRemoving already started that player's release, the `releasing[player]` guard makes the BindToClose call return immediately (`:593-595`), `pending` drops to 0 and BindToClose returns while the first save is still in flight (VERIFIED path; whether the engine fires PlayerRemoving before BindToClose callbacks run at shutdown is SUSPECTED).
- Release latency (finding 4): releasing callbacks run synchronously before the profile save; LeaderboardService's callback calls `flushPlayerToDataStore`, up to 3 OrderedDataStore `SetAsync` calls, each retried 3 times with 2 s and 4 s waits (worst case ~18 s per player) — `LeaderboardService.luau:534-538, 238-260, 102-115`. Under DataStore trouble at shutdown, this consumes most of the 25 s window before `saveProfile` starts.
- Failed load: kick on live servers, never defaults over real data — `DataService.luau:570-573, 476-480`. In Studio without `StudioSavesEnabled`, in-memory profiles — `:707-713`.
- `reconcile` is called unprotected — `:575`; a malformed field (e.g. a non-number `creature.weight` compared at `:374`) throws after the lock was taken: no session, no kick, lock held 15 min (finding 13). Loaded callbacks are individually pcall'd (`:580-587`).
- Migrations VERIFIED present: `mutation` -> `mutations` list merged and normalized, unknown ids dropped, `mutation` kept as primary — `:332-352`; prestige seeded from lifetime Gold — `:164-168`, `Prestige.luau:301-354`; ladder version, referral/notify/merchant/crate/monetization tables repaired field by field — `:157-293`; Reel Assist setting dropped — `:313`; Index stats seeded from discovered and owned creatures, Colossal marks seeded — `:315-405`; pond entries pointing at missing creatures removed — `:419-423`. Species id renames: none needed (GeyserEel / OpalPupfish kept their ids, per CLAUDE.md); unknown species ids are tolerated (`Creatures.BaseIncome` returns 0, `Creatures.luau:1233-1237`). Missing: milestone id migration (finding 14).
- `slotsUnlocked` is clamped to `[FreeSlots, MaxGoldSlots]` (`:418`); Robux pass slots are separate (`PondService.luau:58-65`), so the clamp cannot remove them. When a pass lookup fails for a session, fish saved in slots 9-12 are filtered out (`resolvePond`, `PondService.luau:68-78`): no income, not shown, not counted in the backpack until a later session sees the pass again.
- Size: profile holds at most ~30 backpack + 12 pond creatures (+ up to 3 keepsakes), 67 `indexStats` entries, 100 purchase ids, small fixed tables; well under the 4,194,304-character per-key limit ([Data stores limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits)). Pond keys are strings (`tostring(slot)`), so no mixed array/dictionary serialization problems.
- Budgets: standard writes are 60 + 40 x players per minute ([Data stores limits](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits)); this server does one `UpdateAsync` per player per 90 s plus one per purchase / Tide Reset. Ordered writes are 30 + 5 x players per minute and `GetSortedAsync` 5 + 2 x players (same source); LeaderboardService writes at most 3 keys per dirty player per 90 s and reads 3 sorted pages per 90 s (`LeaderboardService.luau:51-53, 296-319`): 6 players -> ~12 writes/min vs 60 budget, 2 lists/min vs 17. No `GetRequestBudgetForRequestType` checks anywhere (not needed at these rates).

### Inferences
- Findings 1, 3, 4 and 6 share one cause: the session lock is keyed by server, not by session, and the release path has no "save in flight" bookkeeping. A per-UserId in-flight-save registry (wait for it before loading or before BindToClose returns) and a session token in the lock would close all four.

### Gaps
- Real-world frequency of same-server rejoins and of mid-retry leaves cannot be measured from code.

## 5. Does every Gold grant/spend fire a GameEvents event that carries its gold/cost, and is admin Gold kept out of "earned"?

### Takeaway
Yes for every call site: each `AddGold` / `TrySpendGold` is followed by an event with `gold` or `cost`, and AnalyticsBridge maps each to a source or sink (including Tide Reset wipes and the Seed Purse). Admin `GrantGold` is correctly not earned, but admin-created fish leak "earned" Gold through sales and pond income.

### Cited Findings
- Spends (all through `TrySpendGold`): BuySlot `cost` (`PondService.luau:524-530`), RodPull (`GachaService.luau:119-127`), FuseRod (`:181-196`), BuyBait (`:240-246`), MerchantBuy (`:327-339`), BaitCrate (`:387-400`); all in `SINK_EVENTS` — `AnalyticsBridgeService.luau:74-81`. The only direct Gold write is the Tide Reset (`PrestigeService.luau:140`), logged as a sink plus the SeedPurse source (`AnalyticsBridgeService.luau:279-289`).
- Grants: Sell / SellBulk `gold` (`PondService.luau:556-560, 643-647`), AutoSell / Auto-Appraiser (`:303-306, 334-337`), PondIncome batched (`:789-796, 881-882`), OfflineEarnings (`:749-752`), QuestReward (`QuestService.luau:58-60`), DailyClaim (`DailyRewardService.luau:98-121`), IndexClaim (`IndexService.luau:236-276`), IndexDiscovery (`:413-420`), RodRefund (`GachaService.luau:74-76`), ReferralReward both roles (`ReferralService.luau:124-133, 255-264`), AdReward / RobuxPurchase for the offline double (`MonetizationService.luau:357-366, 434-445`), AdminGrant (`DevService.luau:156-164`). Each is mapped in `sourceFor` — `AnalyticsBridgeService.luau:184-226`. One gap: the offline double acknowledged on a receipt retry (Q3) fires no event.
- Admin Gold: live `GrantGold` calls `AddGold(player, amount, not live)`, so it skips `stats.goldEarned` and `prestige.lifetimeSinceReset` — `DevService.luau:149-165`, `DataService.luau:641-654`. But `GrantCreature` is also in `Admin.LiveCommands` (`src/shared/Config/Admin.luau`), creates any species at up to `ColossalMaxRatio` with any mutation stack, and nothing marks the fish as admin-made — `DevService.luau:100-136`. Selling it (`PondService.luau:556-558`) or its pond income (`:881`) calls `AddGold` with the default `countsAsEarned = true`, so it raises the Gold Earned board (`LeaderboardService.luau:151-157`) and the next Tide Reset's Pearls (finding 7).

### Inferences
- Admins are trusted, so this is an integrity issue for the all-time Gold board and Pearl economy (and analytics shows it as ordinary CreatureSale / PondIncome), not an exploit by players.

### Gaps
- None.

## 6. Can a non-admin reach DevCommand or admin commands in a live server, is the Studio gate correct, and can `@name` targeting be abused?

### Takeaway
No path found for a non-admin. `DevCommand` is created and handled only when the server's `RunService:IsStudio()` is true; `/admin` is authorized on the server from the TextSource's UserId; live commands are whitelisted.

### Cited Findings
- `DevCommand` remote is created only if `RunService:IsStudio()` on the server — `src/shared/Net.luau:115-121`; its handler is registered under the same check — `DevService.luau:238-244`. A client cannot change the server's `IsStudio()` result.
- Admin check runs on the server per player: `Admin.StudioEveryone` only in Studio, explicit `Admin.UserIds`, the user-owner, or group rank >= 255 via `GroupService:GetRolesInGroupAsync` (pcall'd, false on failure) — `AdminService.luau:294-319`, `Admin.luau`. `GetRolesInGroupAsync(userId, groupId)` is the current API returning `IsMember` and `Roles` with `Rank` ([search summary citing Creator Hub GroupService](https://create.roblox.com/docs/reference/engine/classes/GroupService)).
- Commands from non-admins are sunk and only logged, at most once per cooldown — `AdminService.luau:225-236`. Live runs are limited to `Admin.LiveCommands` (no Receipt / SetPolicy / SetEntitlement) — `DevService.luau:95-97`.
- `@name` targeting is admin-only and matches by exact name or unique prefix of username/display name — `AdminService.luau:97-115, 259-267`. A prefix match can pick an unintended player if an admin types a short prefix (operator error, not abuse); the target gets a toast and the action is logged — `:276-289`.
- Live admin powers worth knowing: `SetTide` can set any level 0-1000 and grant up to 1e6 Pearls; `SetSlots`, `ClearPond`, `SetOffline` act on any target in the server — `DevService.luau:166-232`.

### Inferences
- The only admin-related defect is finding 7 (earned Gold through admin fish).

### Gaps
- `TextChatCommand.Triggered` server-side semantics were not re-verified against docs; the owner reports the command works live (CLAUDE.md).

## 7. Are there server-side memory leaks (per-player tables, connections, unbounded caches)?

### Takeaway
Per-Player tables are cleaned on PlayerRemoving in every service checked. The leftovers are per-UserId caches that grow with every unique player for the server's lifetime (small) and per-Player connections that are only freed if the engine destroys Player/Character instances.

### Cited Findings
- Cleaned on leave: RateLimiter (`RateLimiter.luau:27-29`), Fishing sessions/combos (`FishingService.luau:984-987`), Pond states/plots (`PondService.luau:798-820`), Monetization policies/entitlements/ads (`MonetizationService.luau:792-796`), Prestige `lastPending` (`PrestigeService.luau:329-331`), Showcase `sequence` (`ShowcaseService.luau:146-148`), Travel (`TravelService.luau:226-229`), SocialBonus maps (`SocialBonusService.luau:190-196`), Leaderboard friend caches (`LeaderboardService.luau:543-547`), Admin (`AdminService.luau:354-357`), Analytics `loggedSteps` (`AnalyticsBridgeService.luau:408-410`), LiveConfig `hudModes` (`LiveConfigService.luau:280-284`), Referral claim flags (`ReferralService.luau:347-350`), Notification maps (`NotificationService.luau:353-360`).
- Never pruned (keyed by UserId, server lifetime): BestCatch `best` (comment: "Entries stay after a player leaves") — `BestCatchService.luau:21-22`; Leaderboard `nameCache`, `localScores`, `lastWritten` — `LeaderboardService.luau:81-94`; Referral `inviterNames` — `ReferralService.luau:51`. Each entry is tiny; growth is bounded by unique visitors per server (finding 16).
- Per-Player / per-Character connections: `player.CharacterAdded` in FishingService (`:755-763`) and TravelService (`:214-222`), `Humanoid.Died` (`FishingService.luau:747-751`), `PartyId` changed signal (`SocialBonusService.luau:171-180`). None are disconnected explicitly. Roblox's opt-in `Workspace.PlayerCharacterDestroyBehavior` makes the engine destroy Player and Character instances on leave/respawn; without it, lingering references such as undisconnected connections can keep those instances alive, and the announcement says the default behaves like Disabled ([DevForum announcement](https://devforum.roblox.com/t/new-player-and-character-destroy-behavior/2711317/1)). The property is listed on Workspace as not scriptable ([Workspace](https://create.roblox.com/docs/reference/engine/classes/Workspace)), so it is a Studio place setting, not source-controlled.
- Delayed closures (`task.delay` bite timeout, ride-along expiry, showcase auto-stow) check `sessions[player] == session` / tokens before acting and capture only small tables — `FishingService.luau:651-686`, `SocialBonusService.luau:151-166`, `ShowcaseService.luau:82-93`.

### Inferences
- If the place leaves `PlayerCharacterDestroyBehavior` at Default, each departed player's Player object (and each old character) may be retained by these connections for the server's lifetime (SUSPECTED; depends on a Studio setting not visible in source).

### Gaps
- The place's `PlayerCharacterDestroyBehavior` value is not in source control and was not inspected (no Studio access by instruction).

## 8. Does the server use deprecated or outdated Roblox APIs?

### Takeaway
None found. The server uses current APIs throughout.

### Cited Findings
- Grep of `src/server` found no legacy `wait`/`spawn`/`delay` globals, no `:connect`, no `SetNetworkOwner`, no `TeleportPartyAsync`, no `Sound` instances, no `GetRankInGroup`/`IsInGroup`, no `GetFriendsAsync`, no `InvokeClient` (command output in this audit).
- Current APIs in use: Party API via `Player.PartyId` + `SocialService:GetPlayersByPartyId` (`SocialBonusService.luau:46-72`), `GroupService:GetRolesInGroupAsync` (`AdminService.luau:307-309`), `ConfigService` (`LiveConfigService.luau:219-238, 297-340`), `AnalyticsService` funnel/economy/custom events (`AnalyticsBridgeService.luau:113-176`), `AdService:ShowRewardedVideoAdAsync` (`MonetizationService.luau:624-627`), `OrderedDataStore:BatchGetAsync` + `GetFriendsWhoPlayedAsync` (`LeaderboardService.luau:374-413`), `RequestStreamAroundAsync` (`TravelService.luau:84-94`), `TextChatCommand` (`AdminService.luau:340-348`).
- Older pattern still present: the friend bonus calls `IsFriendsWithAsync` for every pair on each join/leave (O(n^2) web calls, n <= 6) — `SocialBonusService.luau:100-112`. Not deprecated; acceptable at 6 players.

### Inferences
- The Studio-only `AudioController` (Audio API) is client code and out of scope.

### Gaps
- None.

## 9. Do the Studio-built instance contracts the server relies on have fallbacks if missing?

### Takeaway
Yes. Every server lookup of `Workspace.Map` content is nil-safe and degrades as CLAUDE.md describes.

### Cited Findings
- Casting with no `Map.FishingZones`: the equipped bait's biome picks the pool (Tide gate still applies) — `FishingService.luau:121-144, 517-524`. With zones present but the player outside them: `NoZone` refusal with a travel hint — `:507-516`.
- Ponds without models: `getPlotModel` nil -> no owner attributes, Bless skips the distance check, PondSync still works — `PondService.luau:156-160, 679-690, 728-734`.
- Travel with no markers: "That destination isn't available yet."; SendHome falls back to the Hub marker, then gives up — `TravelService.luau:38-70, 110-118, 172-174`.
- Storm summons with no zones: empty zone list, nothing builds — `CoopService.luau:52-64`.
- Zone volumes trust the character's position, which the client simulates (network ownership); a teleporting exploit can cast from any open water or bless from any distance, but cannot open the Tide-gated Thermal water (`FishingService.luau:528-535`).

### Inferences
- No server crash path was found from a missing or renamed map instance.

### Gaps
- `Workspace.Map` content itself (attributes, sizes) is checked by `tools/studio/dryrun*.luau`, which was not run in this audit.
