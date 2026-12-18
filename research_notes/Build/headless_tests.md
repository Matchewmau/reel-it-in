# Headless tests, fixes and the pond trim (2026-12-19)

Branch `worktree-agent-a62c4e730726e50d0`, on top of `feat/audit-fixes-retention` at c786a79. Nothing was run in Studio.

## How to run

From the repository root. Each file runs on its own and exits non-zero on a failure.

```sh
lune run tools/test/migration.luau    # ~60 s; --no-old skips the old-build section
lune run tools/test/receipts.luau     # ~90 s
lune run tools/test/referral.luau     # ~90 s
lune run tools/test/presence.luau     # ~5 s
lune run tools/test/social.luau       # ~40 s
lune run tools/test/gearstyles.luau   # ~15 s
lune run tools/test/datasession.luau  # unchanged, still passes
```

`tools/test/harness.luau` is the shared rig. It loads the REAL `src/` modules under Lune and fakes these Roblox services:
- `Players` (players with attributes, join data, friends, `Kick`).
- `DataStoreService` (`UpdateAsync` with latency each way, `failNext` / `failWhen(key)`).
- `MarketplaceService` (a per-call ownership script: `true` / `false` / `"error"`).
- `PolicyService`, `MessagingService`, `SocialService` (parties), `RunService`, `HttpService`, `Workspace` (server time, attributes).
- `Net` (handlers are invoked directly; client fires are recorded).

Game time runs 50x faster than real time. `h.Stub(path, table)` replaces one module (for example a `GachaService` that only records). The harness can also load another checkout's `src/`: the migration test loads the old build that way.

## Tests and results

| File | What it proves | Result |
| :--- | :--- | :--- |
| `migration.luau` | An old save (8 slots, pity 37, `Discover9` / `CompleteAll12`, a single `mutation`, a pass slot "9", no retention fields) loads through the REAL DataService as follows. Slots become 4 + (old - 3) (3->4 ... 8->9, junk -> 4, 60 -> 14) and `slotLadder` is set. Pity is seeded from the old Epic+ count, clamped to each threshold - 1. Milestone ids are renamed. `mutation` becomes `mutations`. Missing `logbook` / `expeditions` / `prompts` / `secretPity` / `challenge` are added and malformed ones repaired. The pass slot is kept. A second load changes nothing, and a migrated save is never migrated again. An unreadable save kicks the player, leaves the data untouched and releases the lock. Mixed-version rollout: the OLD build (926a59c, extracted with `git archive`) loads a migrated save, then the new build loads it again. | 82 / 82 (one real bug found, fixed below) |
| `receipts.luau` | REAL MonetizationService + DataService + ProfileSessions. One PurchaseId grants once across retries and across 3 concurrent deliveries. When the save fails, the answer is `NotProcessedYet`; it is granted in memory once and `PurchaseGranted` only after a save lands; the analytics event fires once. With failing saves, the release save on leaving carries the grant. When the release save also fails, the redelivery grants once. The buyer not in the server, or still loading: `NotProcessedYet`. Unknown product id and product id 0: `NotProcessedYet` with a warning. The two zeroed random products' live ids (3742762423, 3742762883): never granted while `SellRandomItems` is off, and `PurchaseIntent` refuses both. An ad-only product bought with Robux: granted and flagged. Passes bought in this server: `UserOwnsGamePassAsync` true / error-then-true / false-false-true (cache lag) are granted; never-owned and always-error are refused after all 4 PassVerify tries with a "Rejoin" notice; `purchased = false` or a non-boolean is ignored with no web call; duplicate finish events run one verification; a pass owned before joining is granted silently. | 82 / 82 (one real bug found, fixed below) |
| `referral.luau` | REAL ReferralService + DataService, with a persistent mailbox store and MessagingService. Join data rules: self, string, fraction and negative referrers are ignored, and an account that already has catches is never "referred". The invitee is paid once on the first catch. The inviter is credited only at catch 25 (`ServerGuards.Referral.InviterCreditCatches`), with one mailbox entry and one publish. An offline inviter collects on the next join, and the payout is saved before the entry leaves the mailbox. An online inviter is paid at once. Inviter leaves while the mailbox read is in flight: nothing paid, the entry stays, and it is paid once on the next join. Inviter leaves after the payout but before the claim's save: the release save carries the payout and its `credited` mark, and the rejoin pays nothing and clears the entry. The claim's save fails: the entry stays and is never paid twice. The mailbox write fails: `inviterCredited` stays false, a catch inside the 60 s back-off does not retry, and one after it does. A credit that failed in an earlier session is retried on the next join. Invitee leaves while the credit write is in flight: the duplicate entry from the next session pays nothing. The lifetime cap is honoured. | 54 / 54 |
| `presence.luau` | REAL `Onboarding.IsPresent` / `WaitForPresence` with a fake `Player.Presence` / `Enum.PlayerPresence`. No property or a throwing read: present (fails open). A loading state: not present. Connected: present. `WaitForPresence` returns at once when present, on the next poll after a 15 s "ad", false at the timeout, false right after the player leaves (also with `math.huge`), and false for a player already gone. | 11 / 11 |
| `social.luau` | `Social.CombinedBonusPct` (5% per friend and per party member, cap 30). REAL SocialBonusService: friend counts from `IsFriendsWithAsync`; party counts picked up by the 15 s re-read; a friend in your party counts as both (by design, so 15%); one-sided web errors do not break the other pairs; the cap applies with 6 friends; leavers are recomputed. Ride-along gives x1.15 Luck on top of the social bonus, not on Gold; a refresh extends it and never stacks; expiry clears the attributes. REAL ShoalService haul: friends and same-party players get the bonus bait, strangers with `""` party ids do not, an unreadable `PartyId` still pays the haul, and nil party ids are not "the same party". | 34 / 34 (one real bug found, fixed below) |
| `gearstyles.luau` | Pond trim layout at every tier from 3 to 18 slots, full and Low VFX: unique names; every piece is outside the water's edge and never below the bank; reach at most 36.4 studs (the hole is 38); nothing rises to the walkable lid (0.55 of 0.6); 16 parts full, 8 under Low VFX; the band ring closes with no gap. Every trim style has its own look. `FromAttribute` rejects unknown and wrong-kind ids. REAL LogbookService `EquipStyle`: unowned refused; owned worn and replicated as `PondTrimStyle`; a trim in the bobber slot, an unknown kind, a non-string id or a 65-character id refused; a Challenge trim needs its title; the rate limit applies; `""` takes it off. A save naming a style the player no longer owns, or the wrong kind, is dropped on load. | 37 / 37 |

Other checks:
- `lune run tools/test/datasession.luau`: all passed.
- `lune run tools/sim/economy.luau`: "All config checks passed."
- `rojo sourcemap`, `luau-lsp analyze`, `selene src`: 0 errors, 0 warnings.
- `stylua` on the changed files.
- A Lune compile of every changed file.

## Bugs found and fixed

1. **A mixed-version rollout permanently loses a slot (DataService; P0 for the 14-slot release).**
   - The new build migrates a save with 8 Gold slots to 9 and marks it `slotLadder = 2`.
   - An old server (926a59c, still running during a rollout, or after a rollback) loads that save, clamps `slotsUnlocked` 9 -> 8 and saves. It keeps the unknown `slotLadder` field.
   - Back on the new build, `slotLadder` says "already migrated", so the slot never comes back.
   - `migration.luau` failed on exactly this.
   - Fix: every save also writes `slotsUnlockedV2`, a copy of `slotsUnlocked` that old builds keep untouched. On load, when the ladder is already migrated, `slotsUnlocked` equals the old cap (`PondConfig.LegacyMaxGoldSlots = 8`, added for this), and the mirror is higher, the mirror wins (clamped to `MaxGoldSlots`).
   - Limit: a player who really loses a slot on an old server keeps the mirror's count. That cannot happen today (there is no slot loss outside a Tide Reset, which lowers both). After a Tide Reset on an old build the mirror is stale but still clamped. Remove the mirror a few releases after every server runs the 14-slot build.
2. **A pass whose ownership lookup failed at join was lost for the whole session (MonetizationService).**
   - `loadEntitlements` tried `UserOwnsGamePassAsync` twice. On two web errors the player played the session without the slots they paid for.
   - Fix: a lookup that errors (not one that says "not owned") is retried in the background on the existing `Monetization.PassVerify.RetryDelays` schedule, and the pass is granted silently when it answers true. If it never answers, a warning is logged ("ownership could not be checked this session").
   - Test: `receipts.luau`, last section. Before the fix the same scenario left 0 slots.
3. **A Shoal Haul was lost when `PartyId` could not be read (ShoalService).**
   - `isFriendOrParty` read `player.PartyId` directly inside the haul's spawned thread, after the haul was marked paid. A read error killed the thread: no Gold, no bait, and the player could not claim again.
   - A nil `PartyId` on both players also counted as "the same party".
   - Fix: read it under pcall, as SocialBonusService already does (`partyIdOf`, `""` outside a party).
   - `ShoalService.luau` was not in my file list; the fix is 10 lines, the parallel UI agent does not touch it, and `social.luau` covers it.

No other bug was found in the receipt, referral or presence paths. Notes that are not code bugs:
- A receipt for an unknown product id, or for one of the zeroed products, answers `NotProcessedYet`, so Roblox retries it and eventually refunds it. That is correct for a product this build does not sell, but it leaves the products buyable from outside the game. **Owner:** in Creator Hub, set the two old random products (3742762423, 3742762883) to off-sale, or "Not for sale", while `SellRandomItems` is off.
- The purchase history keeps the last 100 PurchaseIds (`MAX_PURCHASE_HISTORY`). Roblox stops retrying long before 100 newer purchases, so it is safe.
- The referral mailbox can hold an entry for an inviter who is already credited; the next claim clears it and pays nothing (tested).

## Pond trim (built)

**Code:**
- `PondVisualController` (render) and `Config/GearStyles` (`Trim` tunables, `TrimLook`, the pure `TrimLayout`).
- Every client draws each pond owner's worn trim from that owner's `PondTrimStyle` Player attribute (set by LogbookService `EquipStyle`).

**Look:** a coping round the water on the bank top.
- **Band:** 4 parts, 1.4 studs wide and 0.3 high, in the style's main colour and its material:
  - Mist: Slate.
  - Sun: WoodPlanks.
  - Frost: Ice.
  - Bare Hook: CorrodedMetal.
  - Driftwood: Wood.
  - One Water: Cobblestone.
- **Inlay:** a thin stripe down the band in the accent colour; Neon only for Frost, a glint and not a light.
- **Corner caps:** 4 raised caps.
- **Studs:** 1 accent stud per side.
- 16 parts per pond (96 in a full server). Low VFX keeps the band and the caps (8 parts).
- No lights, particles, collision, queries, touch or shadows.

**Behaviour:**
- The trim sits on the shown tier and tweens with the pond growth (it snaps under Reduced Motion).
- It is rebuilt when Low VFX changes.
- It is removed when the owner takes it off, leaves the server or the pond changes hands.
- It is hidden while the pond's `Water` part is out of the world (`Lod.InWorld` on the ancestry change).
- Without the v6 basin parts (an old map) no trim is drawn.

**What a Studio playtest must check:**
1. In Studio `DevCommand` cannot grant a Logbook cosmetic, so wear one through the profile:
   - Give the player `logbook.cosmetics.SunTrim = true`, for example by finishing Logbook page 24 with `SetWeekOffset`, or with a temporary `profile.logbook.cosmetics` edit through a test save.
   - Then call `Net.Invoke("EquipStyle", "PondTrim", "SunTrim")` from the Client datamodel.
2. Look at the trim from the pond and from the hub at 3, 9 and 14 slots (`SetSlots`). Check:
   - It sits on the bank top at the water's edge.
   - Nothing pokes through the lid's ground level.
   - No z-fighting with the banks.
   - It grows with the 1.2 s tween.
   - It reads as stone or wood, not as a second Gold Aura.
3. Wear Frost and check that the Neon inlay is subtle at night.
4. With a second player (two-client test), check that each client draws the other's trim, and that it disappears when that player leaves.
5. Turn on Low VFX: the inlay and studs go away.
6. Run Shift+F2 on the iPhone 7 preset with 6 trimmed ponds (16 parts each, all anchored and static).

## Expedition pond decorations (spec only; Studio builder task)

`Config/Expeditions` gives each chain a `decorId`: `ReedLantern` (River), `AbyssAnchor` (Abyss), `EmberBrazier` (Grotto). Model specs (sizes, colours, at most one light, `NightLight`, `AmbientSway` / `AmbientBob`) are in `groupC_long_loops.md`. Additions from this pass:

- **Placement correction:**
  - The groupC spec says "on the south bank, 2 studs back from the water". At the top tiers the bank lip is only 3 studs wide (water 70, hole 76), and the trim now uses the first 1.4 studs, so a 6 x 8 x 6 model does not fit there.
  - Put the decorations on the ground (y = 0) just outside the stone rim, on the side away from the hub (the hub-facing side has the gate, the feed node and the spawn).
  - Anchor = `Water.Position - toHub * 46 + side * k * 10`, for `k` = -1, 0, 1 by chain order (River, Abyss, Grotto). `toHub` is the unit XZ vector from the pond to the hub, and `side` is `toHub` turned 90 degrees.
  - Face each model toward the water.
- **Replication:**
  - ExpeditionService sets a Player attribute `PondDecor` to the finished chains' decor ids, joined with "," (`""` = none), on load and when a chain finishes. Each client draws them for the pond owner, like the trim.
  - Not built: the decor has no equip toggle, so all earned decor shows.
- **Builder:** a `BuildPondDecor.luau` under `tools/studio/` (or a section in `BuildGear`). It writes `ReplicatedStorage.Assets.PondDecor.<decorId>` with `PrimaryPart = RootPart` (invisible, anchored, at the base centre). Everything is anchored, `CanCollide` / `CanQuery` / `CanTouch` false, at most 40 parts and one PointLight.
- **dryrun check:**
  - Each decor id in `Config/Expeditions` has a model.
  - It fits 6 x 8 x 6.
  - It has at most one light.
  - The EmberBrazier emitter rate is at most 6/s.
- **Renderer:** a `PondVisualController` follow-up. Clone into `PondVisuals`, apply the same Low VFX rule (drop the emitter and light), and clean up when the owner leaves.

## Needs the published place with two accounts (owner steps)

These cannot be faked headlessly: real Roblox web services, real pre-roll ads, real join data.

1. **Game pass purchase (real money path).**
   - On account A, join the live game and buy Pond Expansion I from the Robux Store.
   - The pond grows by 2 slots within about 10 s, and the server log has no "could not confirm" line.
   - Rejoin: the slots are still there.
   - Optional: buy it on a phone and check the same.
2. **Developer product receipt.**
   - When `AdOfflineDouble` (or any product) has an id, buy it once on account A and check the grant.
   - Then check the Creator Hub Sales tab shows exactly one sale.
   - In the server log, `[Monetization]` must show no repeated grant.
3. **Referral, two accounts.**
   - Account A (inviter) opens the in-game invite (`SocialController.PromptInvite`; there is no HUD button yet, so use the Roblox share link with referral) and sends it to account B, a brand-new account.
   - B joins through the link: the Welcome banner names A.
   - B lands 1 fish: 15k Gold + 5 Glowing Firefly.
   - B lands 25 fish while A is online in another server: A gets the inviter reward within a minute (MessagingService) or on A's next join.
   - A rejoins: no second payout.
   - Repeat with A offline the whole time: paid on A's next join.
4. **Pre-roll ads and Presence.**
   - On a phone in a country where Roblox shows pre-roll video ads (the place must have ads enabled and qualify), join as a new account.
   - Check that the welcome toast, the guide hint and the "Welcome! This pond is yours" line appear only after the ad.
   - In the Creator Hub Analytics funnel, the "Playing" step must lag "Joined" by about the ad length.
   - If no ad plays, everything appears at once (fails open).
5. **Friends and party bonus.**
   - Accounts A and B (friends) join the same server: both HUDs show +5%.
   - Form a Roblox Party and join together: +10% (friend + party).
   - Leave: the other's bonus drops within a few seconds.
6. **Pond trim and Shoal Haul, two clients.**
   - B looks at A's pond while A changes trims (Fish Index Gear Style rows): B sees each change, and the trim vanishes when A leaves.
   - Run a Shoal with A and B, friends, in the same zone (`/admin shoal River`): both get the +1 friend bait in the haul toast.
