# Economy and sims: audit fixes (P1-1 to P1-5, ECO-6)

Branch: `worktree-agent-ac5531851a27a9a3a` (from main 926a59c). Nothing pushed.

## 1. Honest sim (P1-1)

New shared player model: `tools/sim/model.luau`, used by `longhorizon.luau` and `prestige.luau`.
Rolls go through the real configs: `Creatures.ComposeRollContext`, `Mutations.CombineBonus` /
`MergeAffinity` / `MergeUnlocks` (the local `mergeMap` is gone), the rod Colossal bonus, bait weight
and mutation tier perks, pond fishing auras, Cosmic Tide Starfall as a time average.

Archetypes:

| Flag | Player | Judged by --strict |
| :--- | :--- | :--- |
| (default) | **guided**: guide steps in order (welcome pull at step 6, ~2 min), daily quests (real pool and filters, Merchant deal when a daily asks), login ladder, first-catch Gold, Index milestones (Gold, bait, Luck, free pull), offline pay once a day at 1x, Rare counter bait bought when a bundle is <= `--baitseconds` (60) s of income, Bait Crate at real price / stock / pity up to `--crateshare` (0.1) of income | yes |
| `--payer` | guided + both Robux pond passes (+4 slots from minute 0); pass income paid but not earned | report only |
| `--baseline` | the old model, unchanged (pond + sales only, no bait unless the chase flags give it) | report only |

Run: `lune run tools/sim/longhorizon.luau --strict [--seed N]`, `--payer`, `--baseline`;
`lune run tools/sim/prestige.luau --standalone [--payer|--baseline] [--seed N]`. Other flags:
`--nooffline`, `--baitseconds S`, `--crateshare F`, and `--amethyst/--phoenix/--roe N` (extra free
supply per hour; guided adds it on top of the crate).

New output lines: Gold by source / by sink, earned vs not-earned share, crates opened, bait used,
welcome pull and guide-finished times, "one pull" in seconds of income at each checkpoint, and a new
target: the median wait between Gold slots 4-7 stays under 25 min (ECO-6).

**What the honest model found:** at the old prices the guided player earned ~5x the old model:
slot 8 at ~49 min (target >= 2 h), Mythic rod at ~2.7 h (target >= 8 h), ladder finished at ~5 h,
a 25M pull = ~11 s of hour-6 income. Ablation (20 runs): no Rare bait, no crate and no offline
together still put slot 8 at ~1.0 h and the Mythic at ~6 h, so the guide / Index / welcome-pull
faucets alone broke the targets. Offline pay is ~32% of all Gold at one 1-h session a day.

### Adding a Gold or bait source to the guided archetype (for the Long-term loops builder)

The header of `tools/sim/model.luau` has the full recipe. In short, inside `Model.Run`:
- Gold: `addGold(amount, "<source>")` (third argument `false` if the server pays it with
  `countsAsEarned = false`); spending: `spend(amount, "<sink>")`.
- Bait: `addBait(baitId, count)`; `pickBait()` decides use order.
- Play events: `fire(eventName, amount, context)` mirrors GameEvents, so quests using that event
  progress automatically. Per-day work goes in `startDay()`, per-catch in `cast()`, per-second in
  the main loop. Cross-reset state goes in `Carry` (`NewCarry`).
- Gate it on `guided` or a new `Settings` field (default in `DefaultSettings`) so `--baseline` keeps
  the pre-audit numbers. Then re-run `longhorizon.luau --strict` on seeds 1-3 and `economy.luau`.

## 2. Values changed (old -> new)

| File | Value | Old | New | Why |
| :--- | :--- | :--- | :--- | :--- |
| PondConfig | `PriceScale` | 150 | 300 | guided pacing |
| PondConfig | `LateGrowth` | 1.9 | 2.2 | guided pacing |
| PondConfig | `WallGrowth` (new, last Gold slot only) | 1 | 2.8 | slot 8 is the wall; keeps the 6 -> 7 gap short while slot 8 stays >= 2 h |
| PondConfig | slot 4-8 prices | 75k / 375k / 3.42M / 32.5M / 257M | 150k / 750k / 7.92M / 87.1M / 2.24B | result of the three above |
| PondConfig | `Offline.EntitlementWaitSeconds` (new) | - | 15 | fallback if the pass check never answers |
| Rods | `Gacha.PullCost` | 25M | 125M (still flat) | 25M was ~11 s of hour-6 income; 125M ~100-110 s |
| Rods | `Stars.OverflowRefund` | 1.25M / 2.5M / 5M / 12.5M / 50M / 250M | 6.25M / 12.5M / 25M / 62.5M / 250M / 1.25B | stays 5% of the pull for a Common |
| Rods | `Fusion.BaseCost` | 20k | 100k (all rods max ~86B) | ladder finished at ~5 h; now lasts past hour 10 |
| LiveEvents | `MutationEffectiveMax` (new) | 5 (shared cap) | 1.5 | P1-2 |
| LiveEvents | `DefaultSchedule.enabled` | true | false | "next update" countdown only in weeks with an update |
| Prestige | Rising Tide `baseCost` / `costGrowth` | 3 / 1.5 | 4 / 1.15 | L25 total ~150k -> ~850 Pearls (~12 resets) |
| Prestige | Appraiser's Favour `costGrowth` | 1.5 | 1.25 | all levels ~340 -> ~100 Pearls |
| Prestige | Seed Purse values | 20k / 60k / 150k | 150k / 750k / 4M | old values were under half of the new slot 4 |
| Prestige | Deep Foundations costs / values | 30, 90 / keep 1, 2 slots | 8, 20, 45 / keep 1, 2, 3 slots (slot 6) | was a trap: 90 Pearls > a whole reset for 0.45M of slots |
| IndexRewards | Secret Keeper | 300k / 300 s, 5 Phoenix, 5 Amethyst | 2M / 900 s, 10 Phoenix, 10 Amethyst, Free Rod Pull | hardest milestone (~25-28 h) paid less than the capstone (600 s); still no Luck, no Roe |
| economy.luau | `SUPPLY_CEILING` | 20 / 4 / 1 | 18 / 3.25 / 0.8 | re-swept on the guided player (see below) |
| prestige.luau | `Run2RatioMin` / `Max` | 0.35 / 0.85 | 0.45 / 0.85 | see section 5 |

Stale comments fixed: Baits "economy.luau section 6e", DailyRewards Day 7 "15k Gold" bundle (40k),
Geode Satchel "75k Gold" (~40k), Seed Purse "slot 4 and a pull", the "Merchant supply" label in
economy.luau 5d1 (now Bait Crate), the Quests DailyMerchant note, LiveConfigService.ScaleGold.

## 3. Sim evidence (200 runs, guided, `--strict`)

| Seed | Slot 6 | Slot 7 | Slot 8 | Longest gap 4-7 | Legendary rod | Mythic rod | Pulls/run | Hour-6 income | 1 pull @6 h |
| :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
| 1 | 12.9 min | 34.1 min | 2.20 h | 19.7 min | 4.13 h | 8.60 h | 302 | 1.13M/s | 110 s |
| 2 | 11.7 min | 34.6 min | 2.33 h | 21.6 min | 4.57 h | 8.68 h | 325 | 1.22M/s | 103 s |
| 3 | 12.7 min | 35.9 min | 2.30 h | 21.6 min | 4.08 h | 9.01 h | 322 | 1.13M/s | 110 s |

All four targets pass on seeds 1-3. Payer (seed 1): slot 8 2.00 h, Mythic 7.28 h (misses 8 h: four
pass slots buy ~40% more income), 13.3% of its Gold is not earned. Baseline (old model): slot 8
6.2 h, Mythic past 10 h (it no longer describes real play).

Supply sweep (guided, 80 runs, extra free chase bait on top of the crate): +10 / +20 Amethyst,
+2 / +4 Phoenix, +0.5 / +1 Roe an hour each alone all kept slot 8 >= 2 h (2.00-2.20 h) and the
Mythic >= 8 h (8.2-9.4 h). Ceiling = crate full stock (7.8 / 1.25 / 0.31) + half the tested extra.

`economy.luau`: all checks pass, including the new live-mutation checks and prestige.

## 4. Live mutation cap (P1-2)

`LiveEvents.Effective` clamps mutation to `[EffectiveMin, MutationEffectiveMax = 1.5]`; Luck and Gold
keep 5. The HUD reads the effective value, so it shows the capped number. economy.luau measures
60k rolls each: strongest cast (Chronos max stars + Starlight Roe, Storm night) x7.25 at 1x, x11.6 at
1.5x (x39 at the old 5x), 3+ stacks 11% -> 31%; plain cast x1.088 -> x1.131, 3+ stacks 0%. Checks:
average lift <= x1.75, 3+ stacks < 40% (strongest) and < 1% (plain).

## 5. Earned Gold (P1-3, P1-4) and offline pay

- `PondService`: `state.earnedIncome` = the `profile.slotsUnlocked` best-earning slots holding caught
  fish. Passive income, offline pay and every sale (single, bulk, auto-sell, Auto-Appraiser) are split
  with `DataService.AddGold(..., countsAsEarned)`: pass-slot income and Gold from granted fish are paid
  but stay off the Gold Earned board and out of Tide Pearls.
- Offline pay is captured at load, paid when `MonetizationService.OnEntitlementsChanged` fires (so
  pass slots count), with a 15 s fallback; paid at 1x live Gold (no `ScaleGold`).
- `DevService.GrantCreature` (and `/admin fish`) sets `granted = true` (new optional field on
  `Types.CreatureInstance`), in Studio and live.

**Hooks for other agents (I did not edit their files):**
- `OfflineEarnings` GameEvent now carries `earnedGold` next to `gold`. MonetizationService's rewarded
  ad repays `lastOffline.gold` with `AddGold(..., true)`; it should pay `earnedGold` as earned and the
  rest with `countsAsEarned = false` (store `earnedGold` in `profile.lastOffline`).
- LeaderboardService / QuestService read `stats.goldEarned`, so they now exclude pass and granted
  income automatically. QuestService's EarnGold daily therefore counts only earned Gold.
- Quest / Index / ladder rewards paid in "seconds of income" still use the total income (pass slots
  included). If that should change, `PondService` would need a `GetEarnedIncome` getter.

## 6. Tide Reset (P1-5)

Guided, 40 players x 5 resets, seeds 1-3 (+ economy.luau's own run): run 1 slot 8 2.0-2.5 h, ~56-61
Pearls; run 2 ratio 0.55-0.84 (no-Pearl 0.80-1.03); runs 3-6 53-80 min; every check passes.
Decision: run 2 at 0.45-0.85 of run 1. The "under 0.5" in CLAUDE.md was the old model's measurement.
With one 1-h session a day the slot-8 purchase often lands on the next day's offline pay and login
reward, so run times bunch at whole play hours and the ratio moves in steps; the guide, first-catch
and Index Gold are run-1-only, so kept rods barely speed run 2 and Pearls carry it.

## 7. CLAUDE.md rows to rewrite (GDD deviations)

- **Slot prices**: "GDD x `PriceScale` (300), from slot 6 also x `LateGrowth` (2.2) per slot, and the
  last Gold slot x `WallGrowth` (2.8): 150k / 750k / 7.92M / 87.1M / 2.24B (first pass 150x; Phase 1.4
  150x and 1.9: 75k / 375k / 3.42M / 32.5M / 257M)". Reason: the 2026-12-18 audit's guided sim player
  (guide, welcome pull at minute 2, Rare bait, crates, quests, ladder, Index, offline) earned ~5x the
  old model; `longhorizon.luau --strict` seeds 1-3: slot 6 12-13 min, 7 34-36 min, 8 2.20-2.33 h,
  longest gap 20-22 min.
- **Gacha / bait prices**: pull 25M -> **125M flat**, 10-pull 1.125B, refunds 6.25M-1.25B; Mythic rod
  8.6-9.0 h, Legendary 4.1-4.6 h, ~300-325 pulls a run, one pull ~105-110 s of hour-6 income.
- **Rod fusion**: BaseCost 100k (20k), all six rods to max ~86B.
- **Live ops**: mutation multiplier capped at 1.5x effective (Luck / Gold 5x); `UpdateSchedule` off by
  default (turn it on in Configs for weeks that ship an update).
- **Offline earnings**: 25% for 2 h, paid at 1x live Gold, after the pass check; pass-slot share not
  earned. Also remove "offline" from the live Gold row's list of scaled sources.
- **Prestige**: Pearls ~56-61 on the first reset (was ~21); run 2 at 0.55-0.84 of run 1 (target
  0.45-0.85); Rising Tide 4 x 1.15^level, Appraiser's Favour 3 x 1.25^level; Seed Purse 150k / 750k /
  4M; Deep Foundations 8 / 20 / 45 Pearls keeps slots 4 / 5 / 6.
- **Index rewards**: Secret Keeper 2M / 900 s, 10 Phoenix, 10 Amethyst, Free Rod Pull.
- **Chase baits**: supply ceilings 18 / 3.25 / 0.8 per hour (guided sweep).
- **Commands** section: `longhorizon.luau --strict` judges the guided player; mention `--payer` /
  `--baseline` and `tools/sim/model.luau` in the Layout block.
- Contracts: `CreatureInstance.granted` (admin / QA fish, not earned); `OfflineEarnings` event has
  `earnedGold`.

## 8. Owner decisions needed

1. **Pull price 125M** (was 25M). It is still flat, as asked; the alternative that keeps 25M is
   cutting every fish's income ~5x (Rarities gold bands), which changes every number players see.
2. **Robux pond passes speed the rod ladder** (payer Mythic 7.3 h vs 8.6-9.0 h free). P1-3 keeps that
   Gold off the board and out of Pearls, but the passes still buy Gold. Policy call.
3. Rare counter bait (40k per 5) is ~2.5x catch value for a trivial price after minute ~5, so every
   guided player fishes with it nonstop. It is priced into the targets now; a stronger bait sink
   (income-scaled price) would need a service change.
4. Run-2 target band 0.45-0.85 (section 6).
5. Not done: Mythic pity (needs GachaService), Blessing in the social Luck cap (ECO-11), social /
   live events / Thermal / Angler's Club in the model, the rewarded-ad split (MonetizationService).

## 9. Checks run

`rojo sourcemap`, `luau-lsp analyze` (0 errors), `selene src` (0), `stylua` on changed files,
`lune run tools/sim/economy.luau` (all pass, incl. social + prestige), `longhorizon.luau --strict`
seeds 1-3 (all pass), `prestige.luau --standalone` seeds 1-3 (pass), the three `tools/studio/dryrun*`
(pass). Not tested in Studio: the PondService split, the deferred offline pay and the granted tag
(no playtest run).
