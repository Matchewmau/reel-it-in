# Retention build Step 0: shared-file stubs

Branch: `worktree-agent-ab3807be8725ac7b0`, fast-forwarded to `feat/audit-fixes-retention` (`71d4e84`) first, then one commit. Not pushed. Plan: `research_notes/Reel It In retention build plan/retention_build_plan.md` section 2 (Step 0, File ownership, F1-F6).

Everything here is neutral: no player-visible change. Every hook returns the value that keeps today's behaviour, and the two Challenge remotes answer "Not available yet."

## Checks run (all clean)

- `rojo sourcemap default.project.json -o sourcemap.json`
- `luau-lsp analyze ... src`: 0 errors, 0 warnings
- `selene src`: 0 errors, 0 warnings
- `stylua` on the 17 changed / new files
- `lune run tools/sim/economy.luau`: "All config checks passed." (includes the new section 7 Step 0 checks)
- `lune run tools/test/datasession.luau`: "All session checks passed."

Not run in Studio. The remotes, hooks and QA commands are UNTESTED in a playtest (checklist at the end).

## APIs added

### Remotes (`src/shared/Net.luau`, `Net.Functions`)

| Remote | Signature | Handler | Step 0 behaviour |
| :--- | :--- | :--- | :--- |
| `SocialAction` | `(kind: string, result: string, context: string?) -> { ok }` | `NotificationService` `handleSocialAction` | Real: rate limit `Social.Actions.RateLimitSeconds` (1 s) -> profile loaded -> `kind` / `result` must be in `Social.Actions.Kinds[kind]` -> `context` nil or `[%w_]*` up to `MaxContextLength` (32). Records into `profile.prompts`, fires GameEvents `SocialAction { kind, result, context }`. `FavoriteAsk` (Yes / NotNow) once per account ("Already answered." after); `FavoriteResult` only while `favoriteResult == "Yes"` ("Nothing to answer." otherwise); `ShareResult "Shared"` bumps `shareCount`. Never rewarded. |
| `ChooseChallengeTide` | `(ruleId: string) -> { ok, challenge }` | `PrestigeService` `handleChooseChallenge` | Rate limit (1 s) -> profile -> `ruleId` is a string -> `{ ok = false, error = "Not available yet." }` |
| `AbandonChallengeTide` | `() -> { ok }` | `PrestigeService` `handleAbandonChallenge` | Rate limit (1 s) -> profile -> `{ ok = false, error = "Not available yet." }` |

`Social.Actions.Kinds` (Config/Social.luau, Group A owns): `InvitePrompt` {Shown, Opened, Unavailable}, `InviteClosed` {Sent, Closed}, `FavoriteAsk` {Yes, NotNow}, `FavoriteResult` {Favorited, NotFavorited, Failed}, `ShareResult` {Shared, Closed, Failed}.

### Types (`src/shared/Types.luau`)

```luau
export type PromptState = { favoriteAskedAt: number, favoriteResult: string, shareCount: number }
export type LogbookState = { season: number, stamps: number, pagesClaimed: number, week: number, weekly: { QuestProgress } }
export type LogbookView = { season: number, seasonEndsAt: number?, week: number, weekEndsAt: number?,
	stamps: number, pagesClaimed: number, weekly: { QuestView } }
export type ExpeditionProgress = { step: number, progress: number }
export type ExpeditionState = { [string]: ExpeditionProgress } -- chainId -> progress
export type SecretPityState = { [Biome]: number }               -- validated casts since the last Secret bite
export type ChallengeState = { ruleId: string, startedAt: number } -- ruleId "" = none
export type ChallengeKind = "Bait" | "Rod" | "Biome"
```

- `Profile` gained (required): `prompts`, `logbook`, `expeditions`, `secretPity`, `challenge`.
- `Snapshot` gained (optional): `prompts: PromptState?`, `logbook: LogbookView?`, `expeditions: ExpeditionState?`, `secretPity: SecretPityState?`.
- `PrestigeView` gained `challenge: ChallengeState?` (the plan's `snapshot.prestige.challenge`).
- `Creatures.RollFactors` (Config/Creatures.luau) gained `secretPityReady: boolean?` (type only; `ComposeRollContext` ignores it until Group C wires it).

### DataService (`src/server/Services/DataService.luau`)

- Defaults: `prompts = { favoriteAskedAt = 0, favoriteResult = "", shareCount = 0 }`, `logbook = { season = 0, stamps = 0, pagesClaimed = 0, week = 0, weekly = {} }`, `expeditions = {}`, `secretPity = {}`, `challenge = { ruleId = "", startedAt = 0 }`.
- `reconcileRetention(target)` (called from `reconcile`, before the version line): field-by-field repair. Counts go through `savedCount` (whole number >= 0, NaN / inf / wrong type -> 0). `favoriteResult` and `ruleId` longer than 32 chars -> "". `logbook.weekly` keeps only entries with a string `id` (goal at least 1). `expeditions` keeps string chain ids with table entries (step at least 1). `secretPity` keeps only `Biomes.FromValue` keys. `challenge.startedAt` is 0 whenever `ruleId == ""`. It runs inside the existing pcall'd reconcile, so a malformed save still abandons and kicks (SEC-5); the ProfileSessions load / save / lock path is untouched.
- Snapshot: `prompts`, `expeditions`, `secretPity` as stored; `logbook` as a state-only `LogbookView` (`weekly = {}`, no `*EndsAt`). LogbookService should overwrite `snapshot.logbook` in its own `RegisterSnapshotExtension` (extensions run after the base snapshot). `challenge` goes out as `snapshot.prestige.challenge` (PrestigeService `buildView`).

### GameEvents (`src/server/Util/GameEvents.luau`)

`NAMES` + header gained: `SaltwaterCatch`, `SocialAction`, `ShoalStart`, `ShoalCatch`, `ShoalHaul`, `WeeklyGoal`, `LogbookPage`, `ExpeditionStep`, `SecretPity`, `ChallengeTideStart`, `ChallengeTideComplete`. The header lists the context each should carry (Gold-paying ones carry `gold`, for AnalyticsBridge). Only `SaltwaterCatch` and `SocialAction` fire today.

Contexts that grew (additive): `Cast { biome, zone?, secretPity }`, `Catch { ..., zone? }`, `ReelResult { ..., biome, zone? }`, `CastBlocked` reason `"ChallengeRule"`. `zone` = the `Workspace.Map.FishingZones` part name (nil with no map). The `ReferralReward` description now says the Inviter is credited at `ServerGuards.Referral.InviterCreditCatches` (25) invitee catches.

### Hooks in FishingService (no group edits this file)

| Hook | Where | Neutral value |
| :--- | :--- | :--- |
| `ShoalService.BiteDelayScale(player: Player, zoneName: string?) -> number` | `handleCast`, right after `biteDelay` is rolled (`* rodStats.hookSpeed`): `biteDelay *= scale`; a result that is not a finite number > 0 is ignored | `1` |
| `ExpeditionService.SecretPityReady(player: Player, biome: Biome) -> boolean` | `FishingService.BuildRollContext` sets `factors.secretPityReady`, so the cast's species roll AND `GetCatchOdds` see it; the cast also reports it as `Cast.secretPity` | `false` |
| `PrestigeService.ChallengeAllows(player: Player, kind: ChallengeKind, id: string) -> (boolean, string?)` | registered in `PrestigeService.Init` via `FishingService.SetChallengeGate` (PrestigeService requires FishingService, so FishingService cannot require it). Checked in `handleCast` after the Tide lock: `"Biome"` (the water), `"Rod"` (the resolved rod), then `"Bait"` (the equipped bait id about to be spent; a bare hook is never checked); and in `handleEquip` for `"Rod"`. A refusal returns `reason = "ChallengeRule"` with the gate's message or `"Your Challenge Tide doesn't allow that."`, fires `CastBlocked { reason = "ChallengeRule" }`, spends nothing; a bait refusal carries `suggestedBait = ""` (the one-tap bare hook) | `true, nil` |
| `GameEvents "SaltwaterCatch" 1 { uid, speciesId, rarity, zone? }` | after `Catch` in `handleReelFinish`, when the cast's water is Saltwater | fires for real |

Rules for the groups:
- `ShoalService` and `ExpeditionService` must never require `FishingService` (FishingService requires them). PrestigeService keeps the gate registration.
- `PrestigeService.ChallengeAllows` is registered by reference at Init; fill its body in place (do not reassign the field after Init).
- Group C wires `factors.secretPityReady` inside `Creatures.ComposeRollContext` / `GetCatchOddsReport` (its owned hook). For the counter: `Cast` (biome, secretPity) fires once per validated cast; `ReelResult` (rarity, outcome, biome) fires exactly once per bite, a Secret bite included, so "reset on any Secret bite, keep it on a lost one" can be built from those.

### New services (registered in `src/server/init.server.luau`, after IndexService, before FishingService)

- `src/server/Services/ShoalService.luau`: `BiteDelayScale(player, zoneName?) -> 1`, `DevStart(zoneName) -> (false, "Shoal Runs are not built yet.")`, empty `Init` / `Start`.
- `src/server/Services/ExpeditionService.luau`: `SecretPityReady(player, biome) -> false`, `DevSetSecretPity(player, biome, casts) -> (ok, message)` (writes `profile.secretPity[biome]`; nothing reads it yet), empty `Init` / `Start`. Requires DataService only.

### PrestigeService

`PrestigeService.ChallengeAllows` (above), the two remote handlers, `buildView` adds `challenge = table.clone(profile.challenge)`, Init registers the gate. Locals `CHALLENGE_RATE_SECONDS = 1`, `CHALLENGE_NOT_READY`.

### QA commands (DevService + Config/Admin + AdminService, additive blocks)

`DevService.runRetention` (called after the existing command chain, before "Unknown command."):

| DevCommand | Args | Chat | Live? | Step 0 behaviour |
| :--- | :--- | :--- | :--- | :--- |
| `StartShoal` | `{ zone: string }` (1-64 chars) | `/admin shoal <zone>` | yes | `ShoalService.DevStart(zone)`; refuses "Shoal Runs are not built yet." |
| `SetSecretPity` | `{ biome, casts }` (biome via `Biomes.FromValue`, casts whole 0..100000) | `/admin secretpity <biome> <casts>` | yes | `ExpeditionService.DevSetSecretPity`: writes the counter |
| `CompleteGuide` | none | `/admin completeguide` | yes | `profile.quests.step = #Quests.Guide + 1`; pays no rewards, fires no `QuestReward`. Features waiting for the guide should read `quests.step > #Quests.Guide` |
| `ResetPrompts` | none | `/admin resetprompts` | yes | `profile.prompts` back to 0 / "" / 0 |
| `SetWeekOffset` | `{ weeks }` (whole, -52..52) | `/admin weekoffset <weeks>` | Studio only | stores a server-wide offset; `DevService.GetWeekOffset() -> number` is what LogbookService should add to its week number (LogbookService may require DevService; DevService must never require LogbookService) |

`Config/Admin.luau`: a block before `return Admin` adds the four live commands to `Admin.LiveCommands` in a loop (the table literal is untouched, for the concurrent admin-tagging branch) plus `MaxZoneNameLength = 64`, `MaxSecretPityCasts = 100000`, `MaxWeekOffset = 52`. `AdminService`: `buildRetention(sub, args)` is the new fall-through of `build` (replaces its final "Unknown admin command" return), `HELP_RETENTION` is sent as a second help line, and a `Biomes` require.

### Other

- `src/client/UI/StorePage.luau`: the Robux shrine row reads `snapshot.pity.robuxRod or 0` (was `pity.rod`, the Gold pulls' counter; audit P0-4 leftover).
- `tools/sim/economy.luau`: section "7. Retention build: Step 0 contracts" (the 11 event names, `Social.Actions` shape), then empty headers 7a (F1, A), 7b (F2, B), 7c (F3, C), 7d (F4, A), 7e (F5, C), 7f (F6, C), each separated by a blank line so each group's insert is its own hunk. They sit after section 8 (prestige), before the final summary.

## CLAUDE.md rows needed (not edited here)

Layout block:
- `src/server/Services/`: add `ShoalService (F4 Shoal Runs; Step 0 stub: BiteDelayScale = 1)`, `ExpeditionService (F5 Expeditions + Secret pity; Step 0 stub: SecretPityReady = false)`.
- DevService line: add `StartShoal`, `SetSecretPity`, `CompleteGuide`, `ResetPrompts`, `SetWeekOffset` to the QA command list (playtest step 4 too).

Contracts table:
- `SocialAction(kind, result, context?) -> { ok }` | kinds / results in `Social.Actions`; 1/s; records `profile.prompts` (favorite asked once per account, result only after Yes, shares counted); fires `SocialAction`; never rewarded | NotificationService, SocialController
- `ChooseChallengeTide(ruleId)`, `AbandonChallengeTide()`; `snapshot.prestige.challenge` | rate-limited, refusals `reason = "ChallengeRule"`; Step 0 answers "Not available yet." | PrestigeService, TidePage
- FishingService retention hooks | `ShoalService.BiteDelayScale(player, zoneName?)` (multiplies the bite delay), `ExpeditionService.SecretPityReady(player, biome)` (-> `RollFactors.secretPityReady`, cast and GetCatchOdds), Challenge gate `PrestigeService.ChallengeAllows(player, "Bait" / "Rod" / "Biome", id) -> (ok, message?)` registered via `FishingService.SetChallengeGate` (cast + rod equip, `reason = "ChallengeRule"`); `SaltwaterCatch` after a Saltwater catch; `Cast` / `Catch` / `ReelResult` carry `zone` (FishingZones part name) | FishingService, ShoalService, ExpeditionService, PrestigeService
- Profile / snapshot retention fields | `prompts`, `logbook` (`LogbookView`, LogbookService overwrites), `expeditions`, `secretPity` on the snapshot; `challenge` as `prestige.challenge`; reconciled field by field in DataService `reconcileRetention` | DataService and the owning services

GDD deviations: none from Step 0 itself (no tunable changed). Placeholder rows belong to each feature when it ships (F1 favorite/share, F2 guide step 6 + welcome pull, F3 Logbook, F4 Shoals, F5 Secret pity, F6 Challenge Tides).

The persistence handoff's CLAUDE.md edits (`research_notes/Audit fixes/persistence_and_purchases.md` items 1-8, e.g. ProfileSessions / ServerGuards in the layout, the referral row) are still pending too.

## Playtest checklist (UNTESTED)

1. Server ready, no errors; `ShoalService` / `ExpeditionService` Init/Start run.
2. Client: `Net.Invoke("SocialAction", "FavoriteAsk", "Yes")` -> ok; again -> "Already answered."; `("FavoriteResult", "Favorited")` -> ok, again -> "Nothing to answer."; `("Bogus", "Yes")`, `("ShareResult", "Nope")`, context `"a b"` or 33 chars -> "Invalid request."; two calls inside 1 s -> "Slow down!". Snapshot `prompts` updates. `DevCommand ResetPrompts` -> back to new.
3. `ChooseChallengeTide("BareHook")` / `AbandonChallengeTide()` -> "Not available yet."; `ChooseChallengeTide(5)` -> "Invalid request.".
4. Cast in the river and the Abyss: bite delays unchanged (2-5 s x hook speed); `Cast` events carry `zone`; a landed Abyss fish fires `SaltwaterCatch` (count it in `profile.quests.counts.SaltwaterCatch` via the snapshot or a server print).
5. `DevCommand SetSecretPity { biome = "Saltwater", casts = 5 }` -> ok, `snapshot.secretPity.Saltwater == 5`; bad biome / -1 / 1.5 refused. `StartShoal { zone = "Abyss" }` -> "Shoal Runs are not built yet.". `CompleteGuide` -> guide card gone. `SetWeekOffset { weeks = 1 }` ok; `/admin weekoffset 1` refused on a live server only.
6. Store page (only visible with `SellRandomItems` on): the Robux shrine pity line uses `robuxRod`.
