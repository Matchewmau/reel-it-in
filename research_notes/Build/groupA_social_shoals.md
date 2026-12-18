# Group A handoff: F1 social hooks + F4 Shoal Runs

Branch `worktree-agent-a7f896854d0be00ea`, built on `feat/audit-fixes-retention` at 627bf59 (Step 0 stubs).
Plan: `research_notes/Reel It In retention build plan/retention_build_plan.md`, F1 and F4.

## Verification run (from the worktree)

| Check | Result |
| :--- | :--- |
| `rojo sourcemap` + `luau-lsp analyze ... src` | 0 errors |
| `selene src` | 0 errors, 0 warnings |
| `stylua` | run on every changed file. `stylua --check src tools` still flags 4 files I did not touch (ClientState, ClientSettings, CameraController, GrottoController); they were already flagged |
| `lune run tools/sim/economy.luau` | "All config checks passed" (new 7a: 14 checks, 7d: 22 checks) |
| `lune run tools/test/datasession.luau` | "All session checks passed" |
| `lune run tools/sim/longhorizon.luau --strict` | "All pacing targets met" (Mythic rod median 8.9 h, slot 8 2.1 h). Run as a regression check only: it does not model shoals or F1, and the haul is bounded separately in 7d |

**Not tested:** no Studio playtest (out of scope for this group). Nothing here has run in a live server yet. See the playtest checklist at the end.

## What was built

### F4 Shoal Runs
- `src/shared/Config/Shoals.luau` (new): every tunable, plus `GetZone`, `HaulBaitFor`, `RollGap`, `PickZone`, `GoalFor`, `HaulGold`, `HaulBaitAmount`, `TimeShare`.
- `src/server/Services/ShoalService.luau` (the stub is now filled in):
  - The schedule: the first shoal comes 6-12 min after the server starts, then one every 18-26 min. A 180 s forecast comes first, then a 180 s run in one fishing zone.
  - Only zones that exist on the map and that the highest Tide in the server has unlocked are picked (the Ember Grotto needs Tide 1).
  - `BiteDelayScale(player, zone)` returns 0.6 in the running zone. FishingService already calls it, so bites come 40% sooner. Rarity, species, weight and mutation odds are unchanged.
  - The shared catch goal grows with the number of participants. Filling it pays the haul to everyone who landed 3 or more fish. Anyone who reaches 3 later, while the shoal is still running, is paid then. A late reel gets 8 s of grace.
  - The haul is `LiveConfigService.ScaleGold(max(5000, income x 35 s))`, plus 3 Rare counter bait of the shoal's water, plus 1 more if a friend or party member also landed 3. It fires `GameEvents "ShoalHaul" {gold, baitId, zone}`. `ShoalStart` and `ShoalCatch` fire as well.
  - `DevStart(zone)` starts a shoal now. It accepts an id, an id suffix or a display name, case-insensitive. DevService `StartShoal` calls it.
- `src/client/Controllers/ShoalController.luau` (new):
  - The zone marker: a Foam neon ring on the water, a bubble emitter (30/s x `Lod.ParticleScale`) and 3 blocky gulls.
  - Low VFX keeps only the ring. Reduced Motion stops the ring's pulse and holds the gulls still.
  - There is a Kelp burst on the player when they get a haul.
  - It exposes `ChipInfo()`, `IsInRunningZone(pos)` and `RunningZoneName()`.
- `LiveEventController` carries the shoal in its existing top-centre chip:
  - Priority order: a running shoal, then a live event, then a live boost, then the shoal forecast, then "Next ...".
  - A running shoal makes the chip 40 px tall, with a 4 px Kelp haul bar.
  - The chip shows "SHOAL RUN at the Abyss · 2:10" over "Haul 5/8 · You 2/3 fish".
  - `ChipBottom()` is new. LiveEventController calls `ShoalController.Init/Start`, so `init.client.luau` is untouched.
  - Nothing is in the bottom corners, and the compact layout comes from the chip's existing compact path.
- `CoopService`: header comment only. Shoal anglers count toward a storm summon like any other angler.

### F1 social hooks
- `Config/Social.luau`:
  - New blocks: `Social.Invite`, `Social.Favorite`, `Social.Share`, `Social.FriendRecord`.
  - New functions: `Social.BuildVisitLaunchData(userId)` and `Social.ParseVisitUserId(launchData)`.
- `NotificationService.routeFromLaunchData`:
  - `rii1:visit:<hostId>` looks up the host in this server. If the host is there, it fires `Social "Route" {destination = "Pond", plot, hostName}` and the client calls the existing `Teleport("Pond", plot)`, so TravelService is not edited.
  - It fires `GameEvents "SocialAction" {kind = "InviteJoin", result = "HostHere" | "HostAway"}` (server only; the remote never accepts this kind).
- `SocialController`:
  - `SocialController.PromptInvite(context: string?)`: Roblox's invite prompt with ExperienceInviteOptions ("Come fish at my pond!" and the visit launchData). It checks `CanSendGameInviteAsync` first and never yields.
  - Context invite cards:
    - Storm: 1 or 2 anglers waiting in a zone, the storm summon ready, and no storm running.
    - Shoal: fishing the running shoal alone for 20 s.
    - Rules: not in the first 5 min of a session, at most one per 20 min, at most 3 a session, gone after 12 s. Roblox's prompt opens only when the player taps Invite. If invites are unavailable, no more cards for the rest of the session.
  - One favorite card per account. It shows after the guide is done and 10 min of play, only while not fishing. Tapping Favorite calls `AvatarEditorService:PromptSetFavorite(game.PlaceId, Asset, true)` and the result is reported.
  - `CanShare(rarity, colossal)`, `CanShareTitle()` and `ShareCapture(context)`: CaptureService screenshot (UI included), then `PromptShareCapture` with the visit launchData. At most 5 shares a session. A capture that fails hides SHARE for the rest of the session.
  - Every card and every Roblox answer is reported in order through the `SocialAction` remote. Reports are spaced by its rate limit.
  - Referral copy:
    - The Welcome banner now says the invitee's gift comes with their first catch, and the inviter's thank-you comes after `inviterCatches` fish.
    - The Inviter banner reads "<NAME> HAS LANDED <inviteeCatches> FISH!".
  - Route handles `"Pond"` with a plot.
  - The status pills now sit under the live-event / shoal chip, which fixes an existing overlap.
  - **SocialController no longer requires HUDController at load** (toasts look it up lazily). HUDController and SidebarController can now `require(SocialController)` without a cycle.
- `ReelController`: a SHARE button in the catch card's left gutter (46 px on phones, 52 on desktop, labelled). It shows only on Mythic, Secret and Colossal catches that were not auto-sold, and hides after a tap.
- `LeaderboardController`: an INVITE button in the scope row while the Friends filter is on. It calls `PromptInvite("friends")`.
- `LeaderboardService`: the FriendRecord trigger.
  - It runs only when `Social.Notifications.SendEnabled`, which is still false.
  - It fires when a player beats their own best by at least 1 kg.
  - It looks up their friends' Heaviest scores and sends `FriendRecord` to up to 3 friends who are not in this server and whose best is at least 1 kg lower.
  - At most one lookup per player per 10 min.

## Config values and why

| Value | Plan | Built | Why |
| :--- | :--- | :--- | :--- |
| `Shoals.GapSeconds` | 18-26 min | 18-26 min | 13.6% of server time (plan target 12-15%). |
| `Shoals.FirstGapSeconds` | none | 6-12 min | A session of 17-35 min should see one shoal; the first still gets its full 180 s forecast. |
| `Shoals.DurationSeconds` / `ForecastSeconds` | 180 / 180 | 180 / 180 | |
| `Shoals.BiteDelayScale` | 0.6 | 0.6 | Upper bound of the uplift for an always-present player is 9.1% (target <= 10%). Scaling only the bite wait gives 0.9%. |
| `Shoals.Goal` | base 12 | **base 8**, +4 per extra angler, max 32 | At the sims' 22 s cycle one angler lands about 8.7 fish in 180 s, so 12 could never be filled alone. The haul would then need company, which reads as pressure to invite (plan section 3). The comment keeps 12 visible. |
| `Shoals.Haul.incomeSeconds` | 45 | **35** | 45 s x 2.73 shoals/h is 3.4% of hourly income, over the plan's 3% bound. 35 s gives 2.65%. The flat floor is 5,000 (13.6k/h at most, under a third of the first Gold slot, 75k). |
| Haul bait | Rare counter bait | Glowing Firefly / Squid Ink Capsule / Mineral Geode, 3 (+1 with a friend or party member) | The water's own Rare counter bait, never chase bait. |
| Zone weights | river / lagoon / falls / abyss | Falls 0.5, River 1, Lagoon 1, Abyss 2, Ember Grotto 0.5 | Equal weights would give Freshwater 2/3 of shoals. This gives 56 / 44 before Tide 1, and the Grotto 10% once it is open. |
| `Social.Invite` | tap-only cards | min session 300 s, cooldown 1,200 s, 3 a session, 12 s on screen | Never inside the first-session bounce window, never more than 3 an hour. |
| `Social.Favorite` | once per account | after the guide + 600 s, 20 s card, `Enabled` kill switch | |
| `Social.Share` | Mythic / Secret / Colossal | `MinRarity` Mythic, `OnSecret`, `OnColossal`, `OnTitleClaim` (`CanShareTitle` is ready, no UI uses it yet), 5 a session | |
| `Social.FriendRecord` | trigger only | 3 friends a catch, beat by at least 1 kg, 600 s cooldown | Bounded OrderedDataStore reads and notification fan-out. |

`economy.luau` section 7d (in `social.luau` `RunShoals`) also walks 28 days of the real weather chain against the shoal schedule:
- Storm is 13.0% of server time, shoals 13.6%, both at once 1.77% (13% of shoals see a Storm).
- The Storm share is unchanged by shoals.

## Remotes, events, attributes

- **Workspace (ShoalService):**
  - `ShoalZone`: zone id while running.
  - `ShoalEndsAt`: server time.
  - `ShoalProgress` and `ShoalGoal`.
  - `ShoalNext` and `ShoalNextAt`: the forecast, set at forecast time, true. All are nil when there is nothing to show.
- **Player (ShoalService):** `ShoalCatches` (this shoal), `ShoalHauled` (true once paid; cleared when the shoal ends).
- **GameEvents:** `ShoalStart {zone}`, `ShoalCatch {zone, speciesId}`, `ShoalHaul {gold, baitId, zone}`, `SocialAction {kind, result, context?}` (`InviteJoin` is server only).
- **Social remote (to client):**
  - `"ShoalHaul" {gold, baitId, baitAmount, zone}`.
  - `"Route" {destination = "Pond", plot, hostName}` (new destination).
- **SocialAction remote (client):**
  - Kinds `InvitePrompt` (Shown / Opened / Unavailable), `InviteClosed` (Sent / Closed), `FavoriteAsk` (Yes / NotNow), `FavoriteResult` (Favorited / NotFavorited / Failed), `ShareResult` (Shared / Closed / Failed).
  - `context` uses [%w_] only and is at most 32 characters.
- **Launch data:** `rii1:visit:<userId>` (invites and shared captures).

## Requests to other groups / integrator

1. **Group B (AnalyticsBridgeService):** map `ShoalHaul` in `sourceFor`, for example `TX_GAMEPLAY` with SKU `"ShoalHaul"`. Until then the haul Gold is missing from the Economy dashboard. `ShoalStart` / `ShoalCatch` / `SocialAction` can be custom events.
2. **Group B (HUD INVITE):** call `SocialController.PromptInvite("hud")`. HUD and Sidebar can require it now that it has no static HUD require. It requires `LiveEventController` and `ShoalController` (neither requires the HUD).
3. **Integrator:** optionally move `ShoalController.Init/Start` into `init.client.luau`. `Start` is idempotent, so calling it from both places is harmless.
4. **Integrator, a new field:** none. `Types`, `Net`, `DataService` and `FishingService` were not edited.

## CLAUDE.md rows to add

**Layout:**
- Under Services, add `ShoalService (F4 Shoal Runs: forecast, zone event, shared haul)`.
- Under Config, add `Shoals (Shoal Runs schedule, goal, haul, zone weights)`.
- Under Controllers, add `ShoalController (shoal zone marker + chip info; driven by LiveEventController)`.
- Add `SocialController` exports: `PromptInvite(context?)`, `CanShare`, `ShareCapture`, the context invite cards and the favorite card.

**Contracts table:**

| Instance | Requirement | Used by |
| :--- | :--- | :--- |
| Workspace attributes `ShoalZone`, `ShoalEndsAt`, `ShoalProgress`, `ShoalGoal`, `ShoalNext`, `ShoalNextAt`; Player `ShoalCatches`, `ShoalHauled` | set by ShoalService; `ShoalZone` is a `FishingZones` part name (renaming a zone drops it from the shoal pick); nil = none; server time | ShoalController, LiveEventController, SocialController |
| Launch data `rii1:visit:<userId>` | invites (`SocialController.PromptInvite`) and shared captures; NotificationService routes the joiner to the host's pond if the host is in that server (`Teleport("Pond", plot)`) | NotificationService, SocialController |
| `SocialAction(kind, result, context?)` | analytics-only reports of cards shown and Roblox's answers (`Social.Actions.Kinds`); 1/s; nothing rewarded; `InviteJoin` is server-only | NotificationService, SocialController |
| `ShoalService.BiteDelayScale(player, zone)` | 0.6 in the running shoal zone, else 1; odds untouched | FishingService |

**GDD deviations:**

| Area | GDD | Implemented | Reason |
| :--- | :--- | :--- | :--- |
| Shoal Runs | none | every 18-26 min (first 6-12 min) a 180 s forecast then a 180 s shoal in one zone; bites 40% sooner there; a shared catch goal (8 + 4 per extra angler, max 32) pays everyone who landed 3 fish max(5k, 35 s of income) + 3 Rare counter bait (+1 with a friend or party member) (plan: goal base 12, 45 s) | Retention plan F4: a reason to move and gather on a schedule. `economy.luau` 7d: 13.6% of server time, catch uplift <= 9.1%, haul 2.65% of income per hour, Storm overlap 1.8% of server time. |
| Social hooks | none | invite to my pond (visit launchData), tap-only context invite cards (storm / shoal; 5 min in, 20 min apart, 3 a session), one favorite ask per account, SHARE on Mythic / Secret / Colossal catch cards, FriendRecord trigger (sending off), Friends-board INVITE | Retention plan F1. Nothing rewards inviting, favoriting or sharing; referral rewards stay on the invitee's catches. |

**Not built yet:**
- No title-claim SHARE button (`CanShareTitle` is ready).
- FriendRecord sending is still behind `SendEnabled` (Creator Hub string needed).
- `Social.Invite.InviteMessageId` is empty (an optional Creator Hub invite string).
- The shoal marker has not been profiled on a phone.

## Playtest checklist

**Studio, one account:**
1. `[ReelItIn] Server ready`, no errors.
2. `/admin` or `DevCommand StartShoal "abyss"`. Check:
   - The chip reads SHOAL RUN with the bar.
   - The ring, bubbles and gulls are at the Abyss.
   - Attributes are set.
   - Bad zone text returns the zone list.
3. Fish the Abyss. Check:
   - Bite waits are shorter (compare `Bite` timing).
   - `ShoalCatches` counts.
   - After 8 fish the goal fills and the haul pays: toast, burst, +3 Squid Ink Capsule, Gold.
4. After 180 s the attributes clear and the marker goes. Then the next forecast appears 180 s before the next start.
5. Low VFX shows only the ring. Reduced Motion shows a still ring and still gulls.
6. iPhone 7 preset: the chip, pills and toasts don't overlap. The SHARE button fits the catch card gutter.
7. `GrantCreature` a Mythic or Colossal by a real catch (Starlight Roe): SHARE shows. In Studio the capture may fail; SHARE should hide and report `ShareResult Failed`.
8. `ResetPrompts`, then `CompleteGuide`, then wait 10 min: the favorite card shows once. Not now: never again (rejoin to confirm through `profile.prompts`).
9. Context card: after 5 min, with 1 angler and the summon ready, while waiting for a bite, the storm invite card shows. It does not show again within 20 min.

**Published place, two accounts (A and B, friends):**
1. A taps INVITE (Friends board, and the HUD once Group B adds it). Check:
   - The prompt reads "Come fish at my pond!".
   - B accepts and lands at A's pond with the toast.
   - `SocialAction InviteJoin HostHere` appears in the analytics log.
2. B joins a different server than A (A full or A gone): B stays at their own pond (`HostAway`).
3. A and B in one Party, or friends, both land 3 shoal fish: both get the +1 friend bait.
4. A shares a Mythic capture on a phone: the share sheet opens, and a joiner via the share routes to A's pond.
5. Favorite on a real account: `FavoriteResult Favorited`.
6. With `SendEnabled` on: B beats A's Heaviest by 1 kg or more while A is offline, and A gets the FriendRecord notification. This also needs the Creator Hub string and the OpenCloud package.
