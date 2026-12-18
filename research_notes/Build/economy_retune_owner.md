# Economy retune for the owner's 2026-12-19 decisions

Branch `worktree-agent-a55e49d6625fa85b1` (merged with `feat/audit-fixes-retention`, integration pass included). Nothing was run in Studio. Everything below is measured in the Lune sims or checked by the static tools; the in-game checklist at the end is **untested**.

## Owner decisions (fixed inputs)

| Decision | Old | New |
| :--- | :--- | :--- |
| Free pond slots | 3 | **4** (`PondConfig.FreeSlots`) |
| Gold pond slots | up to 8 | **up to 14** (`PondConfig.MaxGoldSlots`) |
| Robux pond passes | +2 each, max 12 | +2 each on top, **max 18** (`PondConfig.MaxSlots`) |
| Gold rod pull | flat 125M (25M before the audit) | **flat 35M** every pull; 10-pull 315M (10% off, rule unchanged) |
| Gold pull pity | Epic+ by pull 40 (one counter) | **Epic+ by 50, Legendary+ by 100, Mythic by 200**; three counters, each resets on that tier or better; the highest due guarantee wins |
| Robux Shrine pity | shared 40 | its own Epic+ counter (`pity.robuxRod`) at `Rods.Gacha.PityThreshold` = 50; Robux pulls stay off (`SellRandomItems = false`) |

## Every value changed (old -> new) and why

### Pond slots (`Config/PondConfig.luau`)

| Slot | Old price (3-to-8 ladder) | New price | Guided median, seed 1 (200 runs) |
| :--- | ---: | ---: | ---: |
| 4 | 150k | free | - |
| 5 | 750k | 150k | 2.7 min |
| 6 | 7.92M | 600k | 5.4 min |
| 7 | 87.1M | 4M | 15.2 min |
| 8 | 2.24B | 12M | 26.1 min |
| 9 | - | 38M | 53.3 min |
| 10 | - | 300M | 2.69 h |
| 11 | - | 1.2B | 5.43 h |
| 12 | - | 3.5B | 9.16 h |
| 13 | - | 8.5B | 12.87 h |
| 14 | - | 19B | 17.00 h |

The old `PriceScale` / `LateGrowth` / `WallGrowth` formula is gone: `PondConfig.SlotCosts` is an explicit table (the GDD's prices are kept as `PondConfig.GddSlotCosts`). Steps go from ~4x early to ~2.2x late because a full pond's income grows less per slot. The first Gold slot keeps the old first slot's 150k so the guide's "expand your pond" step still lands at minute ~3.

### Pond income (`Config/Rarities.luau` `incomeScale`, used by `Creatures.BaseIncome`)

At 35M a pull, the hard 200 pity puts the Mythic rod at <= 7B Gold of pulls. At the old pay the guided player banked that by ~3.6 h (first trial run, 40 runs). The price is fixed by the owner, so income had to come down, and it is cut where it grows: the fish that fill a pond from hour ~1.

| Tier | incomeScale | 1x-weight pay, old -> new (Gold/s) |
| :--- | ---: | :--- |
| Common, Uncommon | 1 | unchanged |
| Rare | 0.7 | 30-62 -> 21-43 |
| Epic | 0.37 | 120-240 -> 44-89 |
| Legendary | 0.16 | 600-1150 -> 96-184 |
| Mythic | 0.16 | 2600-5200 -> 416-832 |
| Secret | 0.16 | 16k-22k -> 2.6k-3.5k |

`baseGold` and the rarity bands keep their design values; `incomeScale` is the one knob per tier. `economy.luau` now checks that each tier's cheapest fish still out-earns the tier below's best (top Rare 43 < bottom Epic 44, top Epic 89 < bottom Legendary 96) and that no scale rises with rarity. Sell prices are not touched (`PondConfig.SellValue` does not read income).

Trials (40-60 runs, seed 1, 20 h) that led here:

| Trial | Mythic rod median | Slot 14 median | Note |
| :--- | ---: | ---: | :--- |
| Old pay, prices 150k ... 300B | 3.63 h | 19.5 h | Mythic far too fast |
| All tiers x0.35 | 7.00 h | - | |
| C1 / U.8 / R.5 / E.3 / L-S .28 | 8.00 h | 19.8 h | bunched on the hour |
| C1 / U.8 / R.5 / E.25 / L-S .2 | 8.62 h | 16.8 h | |
| C1 / U1 / R.5 / E.25 / L-S .17 | 9.84 h | 16.6 h | Rare pay felt flat |
| **C1 / U1 / R.7 / E.37 / L-S .16 (shipped)** | 10.0 h | 16.7 h | early gaps within 25 min |

### Rod gacha (`Config/Rods.luau`)

| Value | Old | New |
| :--- | :--- | :--- |
| `Gacha.PullCost` | 125M | 35M |
| `Gacha.PityThreshold` (Robux single counter) | 40 | 50 |
| Gold pity | one counter, Epic+ at 40 | `Rods.PityTiers`: mythic 200, legendary 100, epic 50 |
| `OverflowRefund` (maxed-rod duplicate) | 6.25M / 12.5M / 25M / 62.5M / 250M / 1.25B | x0.28 with the pull: 1.75M / 3.5M / 7M / 17.5M / 70M / 350M |
| Odds | Common 44 / Uncommon 30 / Rare 20 / Epic 4.57 / Legendary 1.25 / Mythic 0.18 | unchanged |
| Fusion | BaseCost 100k, x3.5 per rarity, x4 per star | unchanged: all rods to max stars ~86B = 2.6x the whole 14-slot ladder (~32.6B), ~20 h of hour-20 income |

Pity math (`economy.luau`, 600k pulls): pulls to the Mythic rod median 200, p25 126, 64% land on the pity pull; worst case 7B Gold. Disclosed long-run rates (`Rods.ConsolidatedRate`, shown as "at least") are true lower bounds within 25% of the simulated rate for Epic+, Legendary+ and Mythic. Odds sum to 100 with any counter due; a due Mythic outranks a due Epic and resets both.

New API: `Rods.NewPity`, `PityFromSave`, `WritePity`, `DuePity`, `AdvancePity`, `PityDueAt`, `PullsUntilPity(pity, key?)`, `ChanceAtLeast`, `ConsolidatedRate`; `RollPull(rng, pity: RodPity, ...)` and `GetPullOdds(pity: RodPity, ...)` now take the table. A table with only `epic` (Robux) uses `Gacha.PityThreshold`.

### Prestige (`Config/Prestige.luau`)

| Value | Old | New | Why |
| :--- | :--- | :--- | :--- |
| `Requirement.GoldSlots` | all 8 | **10** (6 bought slots) | Slot 14 is a 12-20 h goal; resetting there would hide the Grotto and Pearl shop for days. Slot 10 lands at ~2.6 h guided, where the old requirement sat, and is past the migrated old slot 8 (now 9), so nobody who could reset before can skip the wall now. |
| Requirement text | "Own all {n} Gold pond slots" | "Own {n} pond slots" (also the FishingService / TravelService refusal) | it is not all of them any more |
| Seed Purse | 150k / 750k / 4M | 150k / 600k / 3M | slot 5, slot 6, most of slot 7 |
| Deep Foundations | keeps slots 4 / 5 / 6 | keeps slots 5 / 6 / 7 (same 1 / 2 / 3 levels, same costs) | a run still buys slots 8-10 (12M, 38M, 300M) |
| `Reward.Unit` | 1M | unchanged | run 1 earns ~1.07B by the reset (32 Pearls), up from ~56-61 Pearls in the audit's model: fewer Pearls, but each upgrade still opens within one reset |

`prestige.luau` (40 players x 6 runs, seed 1, from `economy.luau`): run 1 reaches slot 10 at 2.65 h and pays 32 Pearls; run 2 at 0.69 of run 1 (no-Pearl 0.80; band 0.45-0.85 passes); runs 3-6 at 0.53 / 0.46 / 0.41 / 0.40, never under 30 min; Challenge Tides 1.49-1.83x the normal run (band 1.3-3).

### Visual and performance

- `PondConfig.Growth`: footprint 46 -> 70 over slots 4-9 (+4.8 a slot, the old step, so a migrated pond is exactly as wide as before), depth 6.5 -> 13 by slot 9, then +1/3 a slot to 16 at 18. Fits the existing 70 x 16 x 70 `Water` volume: **no map rebuild**; `dryrun.luau` passes and prints "46 x 6.5 at 4 slots, 70 x 14.67 at 14, depth 16 at 18". The server-built visuals are still the base tier, which is the same 46 x 6.5 as before.
- `Performance.Creature.MaxAuraFishPerPond = 12` and `PondVisualController` ranks each pond's fish by Gold/s: only the top 12 draw auras (the old ladder's largest pond, 8 Gold + 4 pass slots), so an 18-fish pond spends no more aura particles than a pond could before. Highlights keep their 18 pool. Fish LOD distances are unchanged. Not profiled on a phone.
- PondTrimStyle (Config/GearStyles) is **not** drawn by PondVisualController: left for the gear-styles owner.

## Save migration (DataService)

- `profile.slotLadder` (new, `PondConfig.SlotLadderVersion = 2`). A save without it was written on the 3-to-8 ladder: `slotsUnlocked = PondConfig.MigrateLegacySlots(old)` = `4 + (old - 3)`, capped at 14 (3 -> 4, 4 -> 5, 8 -> 9). Nobody loses a slot or the Gold paid for one; everyone gets the new free 4th. Bad values fall back to 4. Runs before the template fill, so it cannot be skipped.
- Gold balances are **not** rescaled. A player holding Gold from the old economy keeps it; at the new prices that buys more slots or pulls than before. This is a one-time bonus for existing players, accepted rather than taking Gold away.
- Pity: old saves have only `pity.rod` (Epic+ since the last Epic+). `rodLegendary` and `rodMythic` are seeded with that same count, which is a lower bound on their real value (pulls since the last Legendary+ / Mythic are at least that), so the migration never credits pity the player did not earn. Every Gold counter is clamped to [0, threshold - 1]. `pity.robuxRod` stays separate.
- Deployment caveat: an **old** server build that loads a migrated save would clamp `slotsUnlocked` 9 -> 8 while `slotLadder = 2` stays set, and the new build would then not migrate it again (the player loses one slot). Shut down old servers when this ships (no mixed-version window).
- `Types.Profile` gained `slotLadder: number?` and `pity.rodLegendary` / `pity.rodMythic`; `Snapshot.pity` gained `rodLegendary?` / `rodMythic?`. **Types.luau was edited** (not in my owned list; additive only). The `RodPull` response gained `pityLegendary` / `pityMythic`.

## Targets (`tools/sim/longhorizon.luau` TARGETS), old -> new

| Target | Old | New | Why |
| :--- | :--- | :--- | :--- |
| Mythic rod median | >= 8 h | >= 8 h (unchanged), now with the 200 pity | the pity makes it a function of income, not luck |
| Slot 8 | >= 2 h | **removed** | described the old 8-slot wall |
| Last Gold slot (14) | - | median 12-20 h (upper bound judged on runs >= 20 h) | the owner's "last Gold slot at >= 10-20 h guided" |
| Early slot gaps | slots 5-7 under 25 min | consecutive slots up to 9 under 25 min | slot 9 is the migrated old slot 8 |
| Late slot gaps | - | slots 10-14: each median gap under 5 h | a one-hour-a-day player sees a new slot at least every five days |
| Next item >= 60 s of income before hour 6 | unchanged | unchanged | |
| Secret Keeper p90 < 20 h | unchanged | unchanged | |
| Default `--hours` | 10 | 20 | so the last-slot window can be judged |

Buying policy (`tools/sim/model.luau`): once the next Gold slot costs more than 30 min of income (`--splitminutes`) and rods are missing, half of every Gold income (`--pullshare 0.5`) is banked for pulls; slots cannot spend the bank. Without this a "slots first" player never pulls before slot 14 and the Mythic target would measure a strategy nobody plays.

## Results

`lune run tools/sim/longhorizon.luau --strict --seed N` (200 runs, 20 h, guided). All targets pass on seeds 1-3.

| Measure | Seed 1 | Seed 2 | Seed 3 | Target |
| :--- | ---: | ---: | ---: | :--- |
| Slot 5 / 6 / 7 | 2.7 / 5.4 / 15.2 min | 2.6 / 5.1 / 14.3 min | 2.6 / 5.3 / 14.1 min | |
| Slot 8 / 9 | 26.1 / 53.3 min | 26.7 / 53.2 min | 25.2 / 49.1 min | |
| Longest early gap (5-9) | 22.4 min (8 -> 9) | 23.9 min | 21.2 min | < 25 min |
| Slot 10 (Tide Reset requirement) | 2.69 h | 2.73 h | 2.61 h | |
| Slot 11 / 12 / 13 | 5.43 / 9.16 / 12.87 h | 5.25 / 9.00 / 12.00 h | 5.15 / 9.00 / 12.32 h | |
| Slot 14 (runs reaching it in 20 h) | 17.00 h (173/200) | 16.07 h (181/200) | 16.97 h (175/200) | 12-20 h |
| Longest late gap (10-14) | 4.33 h (13 -> 14) | 4.20 h | 4.20 h | < 5 h |
| Tidebreaker (Rare) / Harpoon (Epic) / Trident (Legendary) | 1.12 / 3.00 / 5.85 h | 1.19 / 3.00 / 5.64 h | 1.00 / 3.40 / 5.35 h | |
| Mythic rod median (p25 / p75 / p90) | 10.09 h (7.93 / 11.86 / 13.84) | 9.63 h (7.23 / 11.28 / 13.00) | 9.00 h (6.75 / 11.00 / 13.12) | >= 8 h |
| Mythic rod owned by 8 h | 55/200 | 63/200 | 77/200 | |
| Income at 1 h / 6 h / 10 h / 20 h (Gold/s) | 36.0k / 236k / 417k / 1.04M | 34.7k / 234k / 478k / 1.12M | 39.9k / 249k / 432k / 1.11M | |
| One pull at 6 h, in seconds of income | 148 s | 149 s | 141 s | |
| Rod pulls per run | 174 | 168 | 163 | |
| Gold by sink: slots / fusion / pulls / crates | 50.6 / 38.3 / 10.1 / 1.0% | 48.2 / 41.9 / 9.0 / 0.9% | 48.3 / 41.9 / 8.9 / 0.9% | |
| Secret Keeper p90 | 17.38 h | 17.34 h | 17.46 h | < 20 h |
| Next item >= 60 s of income before hour 6 | ok | ok | ok | |

For comparison, the pre-change model (old config, seed 1, 40 runs, 10 h): slot 8 of 8 at 2.15 h, Mythic rod 8.09 h, ~336 pulls a run, hour-6 income 1.29M Gold/s. Income now is about a fifth of that at hour 6, which is what makes a 35M pull worth ~2.5 min of play there instead of ~27 s.

The Mythic rod sits near 9-10 h rather than just over 8 h on purpose: at one session a day the medians bunch at whole hours (the daily offline pay and login reward land at day boundaries), so a median "8.0 h" was really 7-8 h for many runs. About a third of players still own it by 8 h (p25 6.75-7.93 h).

Other archetypes (100 runs, seed 1, report only):

| Archetype | Slot 9 / 10 / 12 / 14 | Mythic rod median | Note |
| :--- | :--- | ---: | :--- |
| `--payer` (both pond passes from minute 0) | 44 min / 2.07 h / 7.34 h / 13.96 h | 8.00 h (p25 6.64) | passes every guided target; payers are ~20% faster, the passes add no Gold directly |
| `--pullshare 0` (slots only, never pulls) | 50 min / 1.88 h / 7.56 h / never (40/100 by 20 h) | never | without better rods income stalls: rods are part of the ladder, as intended |
| `--cheapest` (cheaper of next slot / next pull first) | 7.98 h / 8.00 h / 10.0 h / 16.0 h | 7.63 h | a 35M pull is cheaper than the 38M slot 9, so this model pulls for hours before slot 9. No target on this model (as before), but it is the one place the Mythic rod lands under 8 h. If live data shows players do this, raise slot 9 under 35M (or slot 8 over it) so the choice is clear. |

Prestige (`lune run tools/sim/prestige.luau --standalone --seed N`, 40 players x 6 runs; seed 1 is the economy.luau run):

| Seed | Run 1 reaches slot 10 | Pearls a reset | Run 2 ratio (no-Pearl) | Runs 3-6 ratio | Challenge Tide ratios |
| :--- | ---: | ---: | :--- | :--- | :--- |
| 1 | 2.65 h | 32-34 | 0.69 (0.80) | 0.53 / 0.46 / 0.41 / 0.40 | 1.49-1.83 |
| 2 | 2.70 h | 33-36 | 0.61 (0.85) | 0.51 / 0.45 / 0.39 / 0.38 | 1.94-2.07 |
| 3 | 2.86 h | 33-36 | 0.57 (0.75) | 0.42 / 0.50 / 0.37 / 0.37 | 1.64-2.84 |

All in band (run 2 0.45-0.85, every run >= 30 min, challenge 1.3-3x). Runs 5-6 at ~1.0 h are still a session.

`economy.luau` (all config checks pass, including the Logbook, Expedition and Shoal shares, the login ladder at 5-12% of session income, the social cap and the pity / migration checks added here). Its starter-rod, no-gacha pacing table: slot 5 at 5.8 min, 6 at 12.7, 7 at 35.4, 8 at 72 min, 9 at 2.4 h, 10 at 7.0 h; at the +30% social cap slot 10 still takes 5.9 h (>= 2 h).

## CLAUDE.md rows to rewrite (I did not edit CLAUDE.md)

- **Commands**: `longhorizon.luau --strict` now runs 20 h (several minutes per seed at 200 runs; run the three seeds in parallel).
- **Contracts, `...Pond<n>.WaterBody`**: "built at the 3-slot tier" -> "built at the base tier (`PondConfig.GrowthTier(FreeSlots)`, 4 free slots; same 46 x 6.5 size as before)"; growth reaches the full 70-stud footprint at 9 total slots, depth 13 there and 16 at 18.
- **Contracts, new row**: Profile `slotLadder` (ladder version; DataService migrates saves without it with `PondConfig.MigrateLegacySlots`) and `pity.rod` / `rodLegendary` / `rodMythic` (three Gold counters, `Rods.PityTiers`), `pity.robuxRod` separate.
- **GDD deviations, Slot prices**: replace with: 4 free slots (GDD 3), Gold slots 5-14 (GDD 4-8) from the explicit `PondConfig.SlotCosts` table 150k / 600k / 4M / 12M / 38M / 300M / 1.2B / 3.5B / 8.5B / 19B (GDD 500 / 2.5k / 12k / 60k / 250k for slots 4-8), passes to 18; the seed table above.
- **GDD deviations, Gacha / bait prices**: pull 35M flat (owner 2026-12-19; was 125M after the audit, 25M before); 10-pull 315M; Gold pity Epic+ 50 / Legendary+ 100 / Mythic 200 (three counters); Robux pity own counter at 50; overflow refunds 1.75M-350M; the Mythic-rod numbers from the results.
- **GDD deviations, new row "Tier income scale"**: `Rarities.incomeScale` C/U 1, Rare 0.7, Epic 0.37, Legendary/Mythic/Secret 0.16, with the reason (35M pull + 200 pity fix the Mythic bill at <= 7B).
- **GDD deviations, Rod fusion**: unchanged formula; all rods ~86B = 2.6x the 14-slot ladder.
- **GDD deviations, Prestige**: "needs all 8 Gold slots" -> "needs 10 slots (Prestige.Requirement)"; Seed Purse 150k / 600k / 3M; Deep Foundations keeps slots 5-7; the prestige numbers above.
- **GDD deviations, Pond size, growth and swimming**: tier from 4 slots; full footprint at 9; depth 16 at 18; aura cap 12 per pond.
- **GDD deviations, Mobile performance**: add `MaxAuraFishPerPond` 12.

## Playtest checklist (untested)

1. Rod Shrine "Odds & Pity": three meters (Epic+ x/50, Legendary+ x/100, Mythic x/200), a note per tier, "at least" long-run rates, and a "Pity pull (guaranteed ...)" table for each tier not already due. After a pull the meters move; after an Epic only the Epic meter resets.
2. `DevCommand` a profile to 49 Epic / 99 Legendary / 199 Mythic pulls without a hit (or pull 200 times with `GrantGold`) and confirm the guaranteed tier lands, highest first.
3. Shrine Blessing sheet (StorePage): one meter at /50 and the "separate counter" note.
4. Buy slots to 14 (`SetSlots 13`, then buy): the 15th purchase is refused; the HUD reads 14/14.
5. `SetEntitlement` both pond passes at 14 slots: pond holds 18; `PondFullModal` shows no further Gold slot.
6. Old save: write a profile with `slotsUnlocked = 8`, no `slotLadder`, `pity = { rod = 30, bait = 0, robuxRod = 0 }` (Studio saves on a test key) and load it: 9 slots, pity 30 / 30 / 30.
7. Pond visuals at 4, 8, 14 and 18 slots: the pond grows to the full width at 9 and only deepens after; no fish clips the floor; with 18 fish only 12 show auras (the best earners).
8. Tide page: requirement "Own 10 pond slots" with x/10; reset at 10 slots works, Deep Foundations level 3 keeps 7 slots.
