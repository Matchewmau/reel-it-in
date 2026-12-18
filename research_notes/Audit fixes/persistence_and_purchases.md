# Audit fixes: persistence, purchases, server hygiene

Branch: `worktree-agent-a64c7b9a14af33afe` (one commit, `5d554ac`, on top of main `926a59c`). Not pushed.
Worktree: `D:\CODE\reel-it-in\.claude\worktrees\agent-a64c7b9a14af33afe`.

Source audit: `reports/Reel It In full game audit.md` (P0-1, P0-2, P0-4, P1-4 referral parts, SEC-1..16) and `research_notes/Reel It In full game audit/server_bugs_and_security.md`.

## Verification run (from the worktree)

| Check | Result |
| :-- | :-- |
| `rojo sourcemap default.project.json -o sourcemap.json` | ok |
| `luau-lsp analyze ... --no-strict-dm-types src` (globalTypes from Temp) | 0 diagnostics |
| `selene src` | 0 errors, 0 warnings |
| `stylua` on the 12 changed/new files, then `stylua --check` | clean |
| `lune run tools/sim/economy.luau` | exit 0, "All config checks passed." |
| `lune run tools/test/datasession.luau` (new) | 44 / 44 checks pass |

Not run (out of scope or unaffected): `longhorizon.luau --strict`, the three dryruns. No Studio, no playtest (per brief).

## Findings fixed

### P0-1 save path (SEC-1, SEC-2, SEC-3, SEC-4, SEC-5)

New pure module `src/server/Util/ProfileSessions.luau` (every Roblox dependency injected, so Lune runs it). DataService now delegates load / save / release / abandon to it.

- **Session token in the lock** (SEC-1, SEC-2). `ProfileSessions.luau` `core.Load` (~176) writes `lock = { jobId, time, token = GUID }`. `core.Save` (~245) writes only while the stored `lock.token` equals the session's own token; a nil lock (released) or another session's token cancels the write. Token = `HttpService:GenerateGUID(false)` (DataService Init).
- **Per-UserId registry** (SEC-1, SEC-3). `active[userId]` (live or releasing session) and `work[userId]` (DataStore calls in flight: loads, saves, releases). `core.Load` first waits (poll 0.1 s, at most `USER_WAIT_TIMEOUT` = 30 s) until the UserId is idle on this server, so a same-server rejoin reads the old session's release save. If the wait times out, the load treats the lock as foreign while a session of that UserId is still live here, retries, and kicks rather than load stale data. A lock carrying this server's JobId with no live session here (left by a failed release save) is stale and taken over.
- **Retrying autosave never re-locks** (SEC-2). `session.released` is set when the release begins; `core.Save` re-checks it before every attempt, and the transform's token check covers requests already in flight. `DataService.SaveNow` returns false once the release has begun.
- **BindToClose waits** (SEC-3). `DataService.luau` ~889: spawns a release for every open session, then waits while `core.AnyBusy()` (any active session or call in flight, including releases PlayerRemoving started earlier) or any load is pending, up to `SHUTDOWN_BUDGET` = 27 s, and only then for the released callbacks.
- **Profile saved before the leaderboard flush** (SEC-4). New `DataService.OnProfileReleased(callback)` (~648), spawned after the release save. `LeaderboardService` (~570-581) only syncs memory in its releasing callback and flushes the OrderedDataStores in `OnProfileReleased`. Order in `onPlayerRemoving` (~603): releasing callbacks (sync, may mutate) -> release save -> released callbacks.
- **Reconcile pcall'd** (SEC-5). `DataService.luau` ~562: on error `core.Abandon` clears the lock WITHOUT writing the half-repaired data (its UpdateAsync only drops the lock when the token matches), then kicks.

### P0-2 purchases (SEC-6, SEC-7)

- **Acknowledge only saved ids** (SEC-6). `ProfileSessions` keeps `session.saved = capture(data)` from the exact data each successful save wrote (and from the data read at load). DataService passes `capturePurchases` and exposes `DataService.IsPurchaseSaved(player, id)` (~722). `MonetizationService.processReceipt` (~402): granted in memory but not saved (a retry after a failed save, or a concurrent duplicate mid-save) -> never re-granted; `saveAndConfirm` (~395) saves and acknowledges only if the id is now on disk, else NotProcessedYet. New grant -> record, save, acknowledge only when saved.
- **Analytics on the retry route**. The `RobuxPurchase` / `AdReward` event is stored in `pendingReceiptEvents` at grant time and fired by whichever call acknowledges (`fireReceiptEvent`, ~385): exactly once per grant.
- **Pass re-check** (SEC-7). `onPassPurchaseFinished` (~729) type-checks its arguments, then `confirmPassOwnership` (~687) calls `UserOwnsGamePassAsync` after each delay in `Monetization.PassVerify.RetryDelays` = {0, 1, 3, 6} s; only a confirmed `true` runs `grantPurchasedPass` (entitlement, wear the finish, `RobuxPurchase`, toast). Not confirmed: nothing granted, a warn, and an "info" toast telling the player to rejoin (the join-time check grants it then). One verification per pass per player at a time.

### P0-4 code part (SEC-15 + shared pity)

- `pity.robuxRod`: new counter for Robux shrine pulls (`GachaService.luau` ~57-66, chosen by `paidWithRobux`). Gold pulls and free pulls keep `pity.rod`, so existing saves keep their Gold pity value; `robuxRod` starts at 0 (reconcile fills and sanitizes, `DataService.luau` ~320-332). `Types.Profile.pity` gained `robuxRod: number`; the Snapshot type `robuxRod: number?`.
- `GuaranteedEpicPull` and `LuckyMultiPull` ids are 0 in `Config/Monetization.luau` (~187, ~206); comments keep the real ids (3742762423, 3742762883) for the owner to restore. With id 0, `PurchaseIntent` refuses them and `GetProduct` never matches. Nothing created, priced or enabled.

### P1-4 referral parts (server notes finding 8)

- **Atomic mailbox**. `claimPending` (`ReferralService.luau` ~224): read (`readPending`, ~159, an UpdateAsync that cancels its write) -> pay each entry (`payInviter` pays nothing for an already-`credited` or capped entry) -> `DataService.SaveNow` -> `removePending` (~188) removes exactly the handled keys. Nothing is removed if the inviter left or the save failed; an entry re-read after a crash pays nothing because `credited` is on disk.
- **Inviter credit flag**. New `ReferralState.inviterCredited` (Types, defaultProfile; reconcile gives old saves `inviterCredited = inviteeRewarded`, so no surprise credits). `tryCreditInviter` (~339) sets it only after `creditInviter` (~255, now returns boolean) wrote the mailbox (or found the entry there, or the mailbox full = capped). A failure backs off `ServerGuards.Referral.CreditRetrySeconds` (60 s) and retries on a later catch or the next join. `inviteeRewarded` now means only the invitee's own reward.
- **Alt-farming gate**. The inviter credit waits until the invitee has `ServerGuards.Referral.InviterCreditCatches` = 25 catches. Chosen over `Player.AccountAge` because referred friends are often brand-new Roblox accounts, the very players referrals are for; 25 catches is ~8-12 min inside a normal first session, while an alt farmer must play 25 reels per alt instead of 1. Reasoning is in `src/shared/Config/ServerGuards.luau`. The invitee's own reward still pays on the first catch. Payloads gained `inviterCatches` (Welcome) and `inviteeCatches` (Inviter) for client copy.

### Hygiene

- Rate limits (SEC-11): `GetState` 0.5 s (`DataService.luau` ~796; ClientState polls at 1 s), `GetBestCatches` 0.5 s (`BestCatchService.luau` ~88), `Teleport` 0.25 s on every request (`TravelService.luau` ~125). Values in the new `src/shared/Config/ServerGuards.luau`. `GetPonds` left to its owner.
- Cache pruning (SEC-16): BestCatch drops a leaver's entry unless still in the top 5 (`prune`, ~47; keeps the "server record" meaning, the table holds at most 5 leavers + online players). Leaderboard `forgetUser` (~153) runs after the final flush: `lastWritten`, `localScores` (DataStore mode only; in Studio they are the board), the leaver's name unless on a cached board, name cache cleared past 500. Referral name cache: leaver dropped, cleared past 200.
- Milestone migration (SEC-14): `RENAMED_MILESTONES` (`DataService.luau` ~74, applied ~240): a claim of `Discover9` / `CompleteAll12` becomes a claim of `DiscoverHalf` / `CompleteAll` (Luck keeps counting, cannot be claimed again), the old key is dropped, and the new milestone's title (`Titles.ForMilestone`) is marked owned (not auto-worn). Owner call: those players do not get the larger new CompleteAll payout.
- `AddGold` refuses NaN, +inf and non-positive amounts (~670).

## Not fixed (and why)

- **SEC-15 at the platform**: an exploit client can still prompt the live product ids directly. Only the owner can deactivate the two products in Creator Hub (the config comment says so).
- **Receipt analytics across servers**: if a grant's save lands only in the release save, the next server acknowledges from saved state but fires no analytics event (the remembered event lives in the granting server). Rare; firing it there could double count.
- **Pass cache lag**: a genuine buyer whose ownership is not visible within ~10 s gets the pass on rejoin. Lengthen `PassVerify.RetryDelays` if playtests show it.
- **Rejoin wait timeout**: if the old session's release takes over 30 s, the new join is kicked (safe, never stale). Not expected (worst case ~10 s now that the leaderboard flush is after the save).
- Outside my files: SEC-8 admin fish earned Gold (DevService/PondService), SEC-10 offline pay vs pass slots, SEC-12/13 FishingService, `GetPonds` rate limit, SEC-18 PlayerCharacterDestroyBehavior.

## Changes needed in files I do not own

- `src/client/UI/StorePage.luau:501` passes `snapshot.pity.rod` to the Robux shrine row; it should pass `snapshot.pity.robuxRod or 0` (only visible if `SellRandomItems` is ever on). HUDController's `pity.rod` uses (Gold shrine) stay as they are.
- `src/client/Controllers/SocialController.luau` ~246-260: the Welcome banner says "Land your first catch and you both get a reward!" and the inviter banner "{NAME} LANDED THEIR FIRST CATCH!". Both are now untrue for the inviter part. Suggested: Welcome body "Land your first catch for your reward. {name}'s comes at {data.inviterCatches} catches."; inviter title "{NAME} IS HOOKED!", body "They landed {data.inviteeCatches} catches: +{gold} Gold...".
- `src/server/Util/GameEvents.luau` header: `ReferralReward` says "payout on the invitee's first catch"; the Inviter role now pays at 25 invitee catches.
- `tools/sim/social.luau` section 5 could assert `ServerGuards.Referral.InviterCreditCatches >= 1`.

## CLAUDE.md lines that must change (exact text)

1. Layout, `src/server` Util line. Replace
   `  Util/                RateLimiter, GameEvents (server-side gameplay event bus, incl. AutoSell)`
   with
   `  Util/                RateLimiter, GameEvents (server-side gameplay event bus, incl. AutoSell),`
   `                       ProfileSessions (DataService's session lock + per-UserId in-flight registry; pure, tested by tools/test/datasession.luau)`
2. Layout, Config list: after `Titles (the 16 wearable titles: ...)` add
   `                       ServerGuards (rate limits for GetState / GetBestCatches / Teleport, referral anti-farming gate),`
3. Layout, `tools/`: add
   `  test/datasession.luau Lune test of Util/ProfileSessions against a fake DataStore (lock token, rejoin, retry, shutdown, abandon)`
4. Commands block: add `lune run tools/test/datasession.luau     # session lock / save path self-test`
5. Coding conventions, persistence bullet. Replace
   ``- Persistence is session-locked (`UpdateAsync`), retried, autosaved, saved on leave and `BindToClose`. A failed load kicks the player rather than saving defaults over real data.``
   with
   ``- Persistence is session-locked (`UpdateAsync`, a per-session token in the lock), retried, autosaved, saved on leave and `BindToClose`. A save writes only while the lock is its own session's, a rejoin to the same server waits for the previous session's release, and BindToClose waits for every save in flight. A failed load, or a save that fails to reconcile, kicks the player rather than saving defaults (or a half-repaired copy) over real data. Work that may yield on leave goes in `DataService.OnProfileReleased` (after the save), not `OnProfileReleasing`.``
6. Coding conventions, add after it:
   ``- Robux receipts are acknowledged only once their PurchaseId is in data a save wrote (`DataService.IsPurchaseSaved`). Game passes bought in a server are granted only after `UserOwnsGamePassAsync` confirms them (`Monetization.PassVerify`).``
7. GDD deviations, Monetization row: replace `every id is 0 until created in Creator Hub` with `the two pond passes and three finish passes have live ids; the two Robux shrine pulls exist in Creator Hub but are zeroed in source while SellRandomItems is false (real ids in comments); the Club and the ad reward are not created`. (The broader "products are live" correction is the owner's P0-4 decision.)
8. GDD deviations, Co-play and referral row: replace `Friend Referral pays both players on the invitee's first catch (invitee 15k + 5 Glowing Firefly, inviter max(25k, 10 min income) + 1 Starlight Roe, 20 per inviter)` with ``Friend Referral pays the invitee on their first catch (15k + 5 Glowing Firefly) and the inviter once the invitee has 25 catches (max(25k, 10 min income) + 1 Starlight Roe, 20 per inviter; `ServerGuards.Referral`, anti alt-farming)``.
9. Gacha / bait prices (or Monetization) row: add ``Robux shrine pulls keep their own pity counter (`pity.robuxRod`), separate from the Gold pull pity.``

## Needs a Studio playtest to confirm

1. `[ReelItIn] Server ready` with no errors; GetState / Teleport / GetBestCatches answer normally ("Slow down!" only when spammed faster than the limits).
2. With `StudioSavesEnabled = true` on a test place: join, autosave, leave; the stored envelope's `lock.token` is set while playing and nil after leaving. Quick rejoin to the same server loads the latest data, not the last autosave.
3. Receipts: `DevCommand Receipt` for `AdOfflineDouble` (stand-in id) returns PurchaseGranted once and fires one `AdReward`; a repeat with the same PurchaseId returns PurchaseGranted with no re-grant and no second event. The failed-save path is covered only by the Lune test.
4. Pass re-check: a Studio test purchase (or a faked `PromptGamePassPurchaseFinished`) grants only when `UserOwnsGamePassAsync` is true. Studio test purchases may not report ownership; then expect the "couldn't confirm" toast.
5. Referral with `StudioReferredBy`: invitee reward on the first catch; inviter credit only at 25 catches; an online inviter is paid once and the memory mailbox empties.
6. An old save with `claimedIndexRewards.CompleteAll12 = true` shows CompleteAll claimed, keeps +10% Luck, owns the Bestiary Master title.
7. Shutdown with players in the server: no "did not complete" save warnings in the console.
