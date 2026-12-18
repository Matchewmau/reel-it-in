# Group C: long loops (F3 Logbook, F5 Expeditions + Secret Compass, F6 Challenge Tides)

Branch `worktree-agent-a8ca3c409b99a5f2a`. It has `feat/audit-fixes-retention` merged in (Groups A and B and the economy pass). Built 2026-12-19 from `research_notes/Reel It In retention build plan/retention_build_plan.md`.

Every reward is scaled to income (`max(flat, pond income x seconds)`) and none is tied to a slot or pull price, so the coming retune (4 free slots, Gold slots to 14, a 35M pull, pity 50/100/200) can change prices without touching these numbers. Two values do read today's economy and will move with it on their own:
- `Prestige.ChallengeTides.FreshRunGold` reads `PondConfig.SlotCosts[FreeSlots + 1]`.
- The pacing checks read the live configs.

Nothing here was playtested in Studio (the brief ruled it out). The playtest checklist at the end is still to do.

## What was built

### F3 Angler's Logbook (free; no paid track)
- **Files:** `Config/Logbook.luau`, `Services/LogbookService.luau`, `UI/LogbookPage.luau` (`LogbookPage.Open()` / `.Close()`).
- **Calendar:** weeks start on the update beat, Saturday 14:00 UTC (`Seasons.Anchor`). A season is 4 weeks. `DevService.GetWeekOffset()` shifts the server's calendar, and the client view takes the offset back off, so countdowns stay honest.
- **Weekly goals:** 5 a week. They come from a seeded roll, `Random.new(week x 1_000_003 + 7331)`, so every server shows the same board. Each finished goal pays +300 stamps. The pool has 12 goals: weather Rare+, Rare+, mutated, seasonal, with a friend, heavy (3x or more), night, River, Abyss, Perfect, Epic+ and Shoal. Goals only count validated GameEvents (`Catch`, `PerfectCatch`, `ShoalCatch`).
- **Stamps from dailies:** each daily quest (`QuestReward` with kind `Daily`) pays +100 stamps.
- **Track:** 30 pages at 240 stamps each.
  - Every page pays Gold = `ScaleGold(max(5k, income x 30 s))` plus Common, Uncommon or Rare counter bait. The water alternates by page.
  - Pages 10, 20 and 30 add 2 Amethyst Lures each.
  - Pages 8, 16 and 24 give the season's bobber, line and pond trim.
  - Page 30 gives the season title.
  - Pages past 30 are bonus pages that pay 3 Rare bait each.
- **Themes:** 3 themes rotate (Mistwater, Sunwake, Frostcurrent). Each has its own title and 3 pieces, and a theme comes back every 3 seasons.
- **What it never does:** no streaks, nothing is lost when a week is missed, nothing is sold.
- **Snapshot:** `snapshot.logbook` = `LogbookView`, which adds `seasonEndsAt`, `weekEndsAt`, the weekly goals with progress, and the sorted `cosmetics` list.

### F5 Expeditions and the Secret Compass
- **Files:** `Config/Expeditions.luau`, `Services/ExpeditionService.luau`, `UI/ExpeditionPage.luau` (`ExpeditionPage.Open()` / `.Close()`).
- **Chains:** one 5-step chain per water.
  - River (Freshwater) and Abyss (Saltwater): 80 catches; 12 Rare+ in Rain or Storm; 5 fish of 4x weight or more at night; 60 Mutation Index cells of that water; 8 Legendary+.
  - Grotto (Thermal, opens at Tide 1): 30 catches; 6 Rare+ in Rain or Storm; 3 fish of 4x or more; 15 cells; 3 Legendary+.
- **Step rewards:** Gold = `max(flat, income x s)`:

  | Step | 1 | 2 | 3 | 4 | 5 |
  | :--- | :--- | :--- | :--- | :--- | :--- |
  | Income seconds | 20 | 30 | 45 | 90 | 180 |
  | Flat floor | 5k | 10k | 20k | 40k | 80k |

  Steps 1-4 also pay 3, 3, 4 and 5 of the water's Rare counter bait (Glowing Firefly / Squid Ink Capsule / Mineral Geode).
- **Finishing a chain pays:**
  - 1 Phoenix Ember.
  - The chain's title: River Pathfinder, Abyss Expeditioner or Grotto Delver (tier 4).
  - A pond decoration id. The 3D model is not built yet; see the specs below.
  - **The Secret Compass** for that water.
- **Secret Compass:** counts that water's casts. Cast number `Creatures.SecretPity.CastsPerWater` (1000) without a Secret is guaranteed a Secret.
  - Server side: `ExpeditionService.SecretPityReady` feeds `factors.secretPityReady`, and `Creatures.ComposeRollContext` turns that into `minRarity = "Secret"`.
  - Any landed Secret in that water resets the count to 0.
  - The odds sheet shows a Secret pity meter for the water (`CatchOdds`, `OddsModal` PityInfo `reward` / `color`).
  - Before a player has the Compass, the sheet says how to earn it.
- **Snapshot:** `snapshot.expeditions` (`{ [chainId] = { step, progress } }`) and `snapshot.secretPity` (`{ [biome] = casts }`).
- **QA:** `DevCommand SetSecretPity { biome, casts }`. In Studio it also marks the chain finished, with no rewards.

### F6 Challenge Tides (Tide 3+; titles and trims only)
- **Files:** `Prestige.ChallengeTides` (rules, plus the pure `Prestige.ChallengeAllows`); `PrestigeService` (`ChooseChallengeTide`, `AbandonChallengeTide`, settle on reset, the gate); `TidePage.ChallengeRows`.
- **Rules:**
  - **Bare Hook:** no bait. Reward: Bare Hook Legend title + Weathered Hook Trim.
  - **Starter Rod:** Driftwood Rod only; it is equipped when the run starts. Reward: Driftwood Purist + Driftwood Purist Trim.
  - **One Water (River / Abyss / Grotto):** that water only, with only its own Common bait or a bare hook; no chase bait and no Rare bait. Reward: Single-Water Sage + Sage's Stone Trim.
- **Choosing a rule:**
  - Allowed only when all of these hold: Tide 3 or higher, no rule already armed, the rule's water is open, and the line is in.
  - On a fresh run (no Gold slot bought and less than the first Gold slot's price earned since the reset) the rule starts at once. Otherwise it starts at the next Tide Reset.
  - Finishing the run, which means taking the next Tide Reset, grants the title and fires `ChallengeTideComplete`.
- **Abandoning:** allowed at any time. It costs nothing and pays nothing.
- **Gates:** `FishingService` refuses casts and rod equips that break the rule, with `reason = "ChallengeRule"`. The bait gate only runs for an equipped, compatible bait, so a bare hook is never refused.

### Titles
Titles has 9 new entries, with the new source kinds `Logbook`, `Expedition` and `Challenge`. These titles are granted by their services, not claimed. `Titles.IsGranted` and the def's `requirement` text drive the Fish Index's LOCKED state. `IndexService.GrantTitle(player, id)` is the one grant path. The Secret Keeper reward from the economy agent is unchanged.

## Remotes, events and snapshot fields
- `ChooseChallengeTide(ruleId: string)` -> `{ ok, challenge, started }`. Refusals return `{ ok = false, error }`.
- `AbandonChallengeTide()` -> `{ ok, challenge }`.
- Both are rate-limited and validate type and length. They refuse an unknown rule, a level under 3, a locked water, a rule that is already armed, and a player who is mid-line.
- **GameEvents fired:**
  - `WeeklyGoal {goalId, stamps}`
  - `LogbookPage {season, page, gold, baitId, cosmeticId, titleId}`
  - `ExpeditionStep {chainId, step, gold}`
  - `SecretPity {biome}` (a guaranteed cast happened)
  - `ChallengeTideStart {ruleId}`
  - `ChallengeTideComplete {ruleId, level}`
- **Snapshot fields:** `logbook`, `expeditions`, `secretPity`, and `prestige.challenge` (`{ ruleId, startedAt }`; `startedAt = 0` means armed for the next run).

## Integration points for Group B and the integrator
1. **NEXT GOALS:** `GoalTracker` already calls `Config/Logbook.NextGoal(snapshot)` and `Config/Expeditions.NextStep(snapshot)`. Both return `{ title, detail, progress (0..1), ... }` or nil, which matches `groupB_first_session.md`.
2. **Quests pop-up rows (SidebarController, Group B):** add two rows under Daily Quests:
   - "ANGLER'S LOGBOOK": detail from `Logbook.NextGoal(snapshot).detail`; tap calls `require(UI.LogbookPage).Open()`.
   - "EXPEDITIONS": detail from `Expeditions.NextStep(snapshot).detail`; tap calls `require(UI.ExpeditionPage).Open()`.

   Both pages build their own ScreenGui on first open (DisplayOrder 30) and re-render from `ClientState`.
3. **AnalyticsBridgeService (Group B file, not edited here):** add `sourceFor` entries so this Gold reaches the Economy dashboard:
   - `LogbookPage` -> `TX_GAMEPLAY, "LogbookPage"`
   - `ExpeditionStep` -> `TX_GAMEPLAY, "Expedition_" .. chainId`

   `WeeklyGoal`, `SecretPity`, `ChallengeTideStart` and `ChallengeTideComplete` can be custom events.
4. **Not built (renderers):**
   - Logbook cosmetics: bobber colour (FishingVisualController), line colour, pond trim (PondVisualController).
   - Challenge trims.
   - Expedition pond decorations.

   Ownership is saved (`logbook.cosmetics`, finished chains, the earned titles), so a renderer can be added later without a migration.
5. **Not built (equip):** there is no equip UI for Logbook pieces. Ownership is shown on the Logbook page.

## Values, reasons and sim evidence
All sims ran on the merged branch (Groups A and B plus the economy pass).

| Value | Plan | Built | Reason / evidence |
| :--- | :--- | :--- | :--- |
| Stamps per page | 250 | 240 | 30 pages = 7,200 stamps = 12 active days (3 dailies + 1 weekly = 600 a day), so 3 days a week over 4 weeks. `economy.luau` 7c checks 2-3 active days a week. |
| Logbook page Gold | 45 s of income | 30 s (5k floor) | At 45 s plus the expedition plan values, slot 8 fell to 2.06 h (seed 3). A season's pages = 900 s of income = 2.1% of 28 x 25-min sessions (cap 5%); with the ladder and dailies, 10.6% of 28 x 1-h sessions (cap 15%). |
| Weekly goal sizes | not given | about 3x the first draft (10 weather Rare+, 40 Rare+, 50 night, 80 per water, 25 Perfect, 5 Epic+, ...) | At the first sizes the 7 h/week sim player finished 99%. Now about 94% with the Shoal goal off, and 76% (1862/2465, seed 3) with it on: the sim has no shoals or friends, so it never finishes those two goals. The sim player plays every day; at 3 days a week about 40% is the target. |
| Expedition step seconds | 60 / 90 / 120 / 180 / 300 | 20 / 30 / 45 / 90 / 180 | The plan's values thinned slot 8 to 2.06 h. With these, Expedition Gold is 0.7% of all Gold. |
| Expedition goals | not given | see above | The first draft (25 / 3 / 1 / 6 / 2) finished in 51-57 min. Now River 4.5 h and Abyss 4.1-4.2 h (`longhorizon`, 200 runs). |
| Compass N | 2000 | 1000 casts per water | About 82 casts an hour per water when play is split over two waters, so 1000 is about 12.2 h after the chain. 30 h x 60 runs: Secret Keeper p50 14.8 h / p90 17.3 h (seed 1) and 15.2 / 17.2 h (seed 2), with all 60 runs done. Without the Compass: p50 14.1 h, p75 26.3 h, p90 not reached by 30 h (50 of 60 runs). The Compass cuts the tail and leaves the median alone. |
| One Water rule | one water | one water, its own Common bait or a bare hook | Measured against a normal Tide-3 run (`prestige.luau`, 40 players). One water alone: 1.02-1.13x. With its own bait: 1.00-1.56x. With its own Common bait: 1.52-2.00x. The band is 1.3-3x. |
| Challenge band | 1.3-3x | 1.3-3x, checked | Seeds 1-3 (one row per seed): Bare Hook 1.71-1.81x, Starter Rod 1.56-1.85x, River 1.52-1.87x, Abyss 1.61-2.00x. |

Gates, all passing after the merge:
- `longhorizon --strict`, 200 runs:

  | Seed | Slot 8 | Mythic rod | Longest gap (slots 4-7) |
  | :--- | :--- | :--- | :--- |
  | 1 | 2.11 h | 8.38 h | 21.5 min |
  | 2 | 2.18 h | 9.02 h | 21.3 min |
  | 3 | 2.26 h | 8.32 h | 20.8 min |

  These three runs had the Shoal goal off. Gold by source: pond 57%, offline 31%, Logbook 1.0%, Expedition 0.7%. Logbook: about 26.5 pages a 10-h run.

  The Shoal weekly goal was then turned on, because F4 shipped (`Logbook.Enabled.Shoals = true`). Seed 3 rerun: slot 8 2.12 h, Mythic 9.05 h, 23.7 pages a run, strict passes.
- `economy.luau`: all config checks pass, including the new 7c / 7e / 7f and the prestige challenge trial.
- `prestige.luau --standalone`: seeds 1-3 all pass.

## economy.luau checks added
- **7c Logbook:**
  - The anchor is Saturday 14:00 UTC; the week and season maths is right.
  - The track takes 2-3 active days a week.
  - The weekly roll is deterministic, picks 5 distinct goals, leaves gated goals out (520 weeks tested), and every goal listens to a GameEvents name.
  - Pages pay only Gold, Common-Rare bait, chase pages, cosmetics and a title (no Luck, odds or Robux).
  - Themes and titles match one to one.
  - Gold share caps: 5% alone, 15% combined.
  - Crate + Logbook Amethyst stays at 18 an hour or less.
- **7e Expeditions:**
  - One chain per water, each with its own title.
  - Steps pay only Gold and counter bait.
  - The Grotto opens at the Thermal unlock Tide.
  - Lifetime Phoenix Embers from chains is 3 or fewer.
  - N lands 6-18 h after the chain.
  - Every water has a Secret.
  - A ready Compass makes the roll 100% Secret; otherwise the odds are untouched.
  - The PityStatus rules hold: cast N is the guaranteed one, it needs that water's Compass, and bad saves read as 0.
- **7f Challenge Tides:**
  - Unlocks only after every water is open.
  - The run-length band is checked.
  - Each rule pays its title and trim only.
  - The `ChallengeAllows` truth table is checked.
  - Starter Rod = `Rods.Starter`.
  - `IsFreshRun` and the armed/active states are checked.
- **5d1:** the title-count check now counts claimable titles only.

## CLAUDE.md rows to add

### Layout
- **Config:** add `Logbook (F3 weekly goals + 30-page season track)` and `Expeditions (F5 chains per water + Secret Compass helpers)`.
- **Services:** add `LogbookService (Angler's Logbook: stamps, pages, weekly goals)`.
- **ExpeditionService:** describe it as "Expeditions + Secret Compass".
- **PrestigeService:** add "Challenge Tides".
- **UI:** add `LogbookPage`, `ExpeditionPage` (pages opened from NEXT GOALS / the Quests pop-up).
- **TidePage:** mention the Challenge Tides rows.

### Contracts
| Instance | Requirement | Used by |
| :--- | :--- | :--- |
| `ChooseChallengeTide(ruleId)` -> `{ ok, challenge, started }`, `AbandonChallengeTide()` -> `{ ok, challenge }`; snapshot `prestige.challenge` | Tide 3+, one rule at a time, line in; starts now on a fresh run (no Gold slot bought, under the first Gold slot's price earned) else at the next reset; casts and rod equips the rule refuses answer `reason = "ChallengeRule"` (bait gate only for an equipped compatible bait); the next Tide Reset grants the rule's title | PrestigeService, FishingService, TidePage |
| Snapshot `expeditions`, `secretPity`; `Creatures.SecretPity` | a finished chain owns that water's Compass; cast N (1000) in that water without a Secret rolls `minRarity = "Secret"` through `factors.secretPityReady`; a landed Secret resets; the odds sheet shows the meter | ExpeditionService, FishingService, CatchOdds |
| Snapshot `logbook` (LogbookView) | weeks on the Saturday 14:00 UTC beat, offset by `DevService.GetWeekOffset()` server-side only; stamps from Daily quests (+100) and weekly goals (+300) | LogbookService, LogbookPage, WelcomeBack, GoalTracker |
| `ReplicatedStorage.Assets.PondDecor.<ReedLantern\|AbyssAnchor\|EmberBrazier>` (Model, not built yet) | `PrimaryPart` = `RootPart`, fits 6 x 8 x 6 studs, sits on the pond bank | (future PondVisualController) |

### GDD deviations
| Area | GDD | Implemented | Reason |
| :--- | :--- | :--- | :--- |
| Angler's Logbook | none | free weekly track; 240 stamps/page (plan 250), page Gold 30 s (plan 45) | 12 active days a season; plan values cut slot 8 to 2.06 h |
| Expeditions + Secret Compass | none | 5-step chain per water, steps 20-180 s of income (plan 60-300), Compass N = 1000 (plan 2000) | Secret Keeper p90 17 h vs > 30 h without |
| Challenge Tides | none | Bare Hook / Starter Rod / One Water (own Common bait) from Tide 3, title + trim only | One Water alone measured 1.02-1.13x a normal run, under the 1.3-3x band |

### Not built yet
- Renderers for the Logbook bobber, line and trim.
- Renderers for Challenge trims and Expedition decorations.
- An equip UI for Logbook pieces.
- The Quests pop-up rows.
- The AnalyticsBridge SKUs.

## Pond decoration model specs (for `BuildGear` or a new builder; not created)
All three follow the same rules:
- Anchored, no collision, `CanQuery = false`.
- SmoothPlastic + Neon, 20-40 parts.
- At most one PointLight (Range 10, Brightness 1.2), with `NightLight = true` so AmbientController can drive it.
- Placed on the pond's south bank, 2 studs back from the water.
- Each has an optional `AmbientBob` / `AmbientSway` attribute.

The models:
- **ReedLantern (River):**
  - A 6-stud bamboo-green pole (3 stacked 0.6 cylinders) with a curved hook at the top.
  - A paper lantern hanging from the hook: a 1.6 cube, warm cream (245, 230, 190), with a Neon core (255, 200, 120).
  - 3 reed clusters at the base.
  - `AmbientSway` 4.
- **AbyssAnchor (Abyss):**
  - A half-buried ship's anchor, 5 studs tall, iron (70, 80, 90), with a ring and a chain of 5 links trailing to the water.
  - Barnacle voxels.
  - One Neon aquamarine kelp-light (30, 236, 190) wrapped around the shank.
  - No motion.
- **EmberBrazier (Grotto):**
  - A basalt bowl, 3 wide, on three legs, dark (40, 36, 40).
  - Neon ember voxels (255, 140, 40) inside.
  - A 6 particles/s ember emitter (lifetime 1.2 s), which stays under the 25/s budget.
  - `AmbientBob` 0.2 on the embers group.

## Playtest checklist (not done)
1. **Server start:** `[ReelItIn] Server ready` with no errors. `snapshot.logbook`, `expeditions`, `secretPity` and `prestige.challenge` are present.
2. **Logbook:**
   - Complete a daily: +100 stamps and a toast.
   - Satisfy a weekly goal through real catches: +300 stamps.
   - The page fills, then pays Gold and bait.
   - `DevCommand SetWeekOffset {weeks = 1}` rerolls the weekly goals.
   - `{weeks = 4}` starts a new season (stamps reset, cosmetics kept).
   - Countdowns in the page subtitle are correct.
3. **Expeditions:**
   - `ExpeditionPage.Open()` shows 3 cards; the Grotto shows as locked below Tide 1.
   - Real catches advance step 1.
   - `SetSecretPity {biome = "Freshwater", casts = 999}`, then cast: the bite is a Secret, the `SecretPity` event fires, and the counter resets.
   - The odds sheet shows the Compass meter.
   - Bad input (unknown biome, negative casts) is refused.
4. **Challenge Tides:**
   - `SetTide 3`, then `ChooseChallengeTide("BareHook")`: started on a fresh run.
   - Casting with bait equipped is refused with `ChallengeRule`; a bare hook casts.
   - `AbandonChallengeTide()` succeeds.
   - Bad input is refused: a number, an unknown id, a 40-character string, a second choose while armed, a choose mid-line, a choose at Tide 2.
   - Rate limit holds.
   - Starter Rod: other rod equips are refused.
   - One Water River: Abyss casts and Glowing Firefly / Amethyst bait are refused; Earthworm works.
   - A Tide Reset with an active rule grants the title (Fish Index Titles shows it owned) and toasts.
5. **Phones:** check both pages on the iPhone 7 preset. They are scroll lists inside `Modal`.
