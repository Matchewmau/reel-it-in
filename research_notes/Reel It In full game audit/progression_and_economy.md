# Progression and economy audit: Reel It In (state of main, 2026-12-18)

Scope: audit only. Nothing in `src/`, `tools/` or `docs/` was changed. Numbers marked VERIFIED were computed from the real configs (sim runs or a scratch Lune script that loads the real `src/shared` modules through `tools/sim/loader.luau`) or read directly from code; SUSPECTED means inferred, not run. Severities: critical / high / medium / low.

Runs used (all seed 1, the repo's own sims unless noted):
- `lune run tools/sim/economy.luau`: all config checks pass (first-hour pacing, prestige sim, social sim included).
- `lune run tools/sim/longhorizon.luau --strict` (200 runs x 10 h, slots-first, no bait): all three targets pass, by thin margins.
- `longhorizon.luau --amethyst 7.8 --phoenix 1.25 --roe 0.31 --amethyststart 3` (the Bait Crate's documented per-hour chase supply): two targets MISS.
- `longhorizon.luau --cheapest` (cheapest item first, which takes the free welcome pull at once): Mythic target MISS (8.0 h); slot 7 stalls at 8.1 h.
- `longhorizon.luau --hours 30 --runs 80`: Bestiary, Secret and ladder-end times.
- Scratch scripts (not in the repo): stacking top-ends, Pearl costs, counter-bait expected value. They load the real config modules.

Persona rules applied: Economy Designer (simulate every archetype including the spender, every value needs a rationale, sinks for every faucet); Game Designer (mark untested numbers `[PLACEHOLDER]`, define "broken" before testing); Roblox Experience Designer (free experience complete, no pay-to-win friction, no fake urgency).

---

## Q1. First session (0-30 min): first catch, first Gold slot, guide completion, guide and daily rewards vs income

### Takeaway
The first 10 minutes are well paced and the 7 guide rewards fit early income. Two problems follow. From about minute 20 to minute 50 there is a dead zone with no slot in reach. And the sims that "verify" first-session pacing leave out the two things that most change it: the free welcome pull at minute ~4 and cheap Rare counter bait.

### Cited Findings
- VERIFIED. Slot timings: slot 4 (75k) at 3.8-4.0 min, slot 5 (375k) at 7.7-8.0 min, slot 6 (3.42M) at 17.1-21.2 min, slot 7 (32.5M) at 47-60 min (`economy.luau` new-player pacing: 3.8 / 8.0 / 20.6 / 59.6 min; `longhorizon --strict`: 4.0 / 7.7 / 17.1 / 47.1 min). Prices: [PondConfig.luau:61-97](src/shared/Config/PondConfig.luau) (GDD x150, x1.9 per slot from slot 6).
- VERIFIED (code). The first catch is quick on the server side. The first bite comes in 2-3 s (`FIRST_CATCH_BITE_MIN/MAX`, [FishingService.luau:66-67](src/server/Services/FishingService.luau)). A Common reel's anti-cheat floor is (1-0.35)/0.30 = 2.2 s ([Rarities.luau:307-309](src/shared/Config/Rarities.luau)). BeginnerAssist adds +50% catch zone on catch 1, tapering to 0 by catch 10 ([Rarities.luau:53-56](src/shared/Config/Rarities.luau)).
- VERIFIED (config). The 7 guide steps pay max(flat, income x s). The flat amounts total 2.5k + 2.5k + 7.5k + 7.5k + 5k + 10k + 15k = 50k, about two thirds of slot 4, and the last step is "buy slot 4" ([Quests.luau Guide](src/shared/Config/Quests.luau)). So the guide ends at about minute 4-5, consistent with slot 4 at ~4 min. Bait rewards: 5 Glowing Firefly (step 3), 5 Squid Ink (step 6), 3 Amethyst Lure (step 7). These are coherent.
- VERIFIED (config). Dailies pay max(4-8k, 45-90 s of income). `DailyMerchant` ("buy the Merchant's special") replaced the 25M rod pull. When the deal is a Common bait the purchase costs 40 Gold, so the quest is a free tick ([Quests.luau DailyMerchant](src/shared/Config/Quests.luau); [Baits.luau:342-352](src/shared/Config/Baits.luau)).
- VERIFIED (sim). **[medium] Dead zone after slot 6.** At the 30-minute checkpoint the cheapest unbought Gold item costs 2,425-2,856 s of income (40-48 min) in every long-horizon variant (`next item` column). Slot 7 (32.5M) is the next step, and the flat 25M rod pull is the only other Gold item. Players do have small buys in between: the Bait Crate (500k, 15 per 15 min) and Rare counter bait (40k per 5). But neither is a pond or rod "step".
- VERIFIED (code + sim). **[high] Sim fidelity: the welcome pull.** In the default slots-first mode (the `--strict` gate), `longhorizon.luau` takes the free welcome pull only after slot 8, at ~2.1-2.5 h ([longhorizon.luau:475-495](tools/sim/longhorizon.luau)). In the game, guide step 6 makes that pull at minute ~4 ([Rods.luau:241-245](src/shared/Config/Rods.luau)). The welcome pull is Uncommon or better: Coral Caster 53.6%, Tidebreaker 35.7%, Gilded Harpoon 8.2%, Abyssal Trident 2.2%, Chronos 0.32% (weights 30 / 20 / 4.57 / 1.25 / 0.18 over 56; [Rods.luau:188-195](src/shared/Config/Rods.luau)). In `--cheapest` mode, which takes it at once, slots 4-6 come at 3.0 / 6.3 / 14.7 min versus 4.0 / 7.7 / 17.1 min slots-first.
- VERIFIED (scratch script on the real configs). **[high] Counter bait is unmodelled and dominant.** Expected base income per catch on the starter rod (Freshwater):
  - no bait / Earthworm: 202 Gold/s
  - Mayfly Nymph (200 Gold a cast): 239 (x1.18)
  - Glowing Firefly (8,000 a cast): 498 (x2.47). Its Uncommon floor removes all Commons, and Epic+ goes from 7.0% to 20.2%.
  - Amethyst Lure: x3.90
  - Phoenix Ember: x12.9

  The same pattern holds on Tidebreaker and Gilded Harpoon (x2.4-2.5 for Firefly). Sell value is 40 s of base income ([PondConfig.luau:263](src/shared/Config/PondConfig.luau)), so a Firefly catch sells for ~11.8k more than a plain catch, which beats its 8k cost even before pond income. Both `economy.luau` (first hour) and `longhorizon.luau` ("no bait", [longhorizon.luau:42](tools/sim/longhorizon.luau)) assume no bait.
- VERIFIED (grep). The Rare bait price comment points to "economy.luau section 6e" ([Baits.luau:181](src/shared/Config/Baits.luau)). No such section exists, and nothing in `economy.luau` rationalises the 40k price.

### Inferences
- The guide and first 10 minutes are coherent. The real pacing risk is that the early game is **faster** than the sims say. From minute ~5, a rational player fishes Rare counter bait every cast, and 46% of players get a Rare-or-better rod from the welcome pull. Slot 6-8 times are probably well under the simulated 17 min / 47 min / 2.1 h. Neither sim models the actual guided path: slots first, welcome pull at minute 4, Rare bait from minute ~5.
- With median daily playtime around 17 min (see Q8), the median player's first session ends between slot 5 and slot 6. Their second session opens in the slot 6 to slot 7 gap.

### Gaps
- Time to first catch from spawn (walk or travel to the river, then cast) is not instrumented by any sim. A playtest stopwatch or funnel data is needed. Not measured here.
- No sim models the "guided" archetype (slots first, early welcome pull, Rare counter bait). Its slot 8 / Mythic times are unknown; I estimated the direction, not the size.

---

## Q2. Mid game (1-8 h): slot ladder, flat 25M pull, fusion, Bait Crate, Merchant, chase-bait supply

### Takeaway
The slot ladder and flat pull do carry the 2-9 h stretch, but only for a player who uses no bait. With the crate's documented chase-bait supply, both headline targets miss (slot 8 1.9 h, Mythic rod 7.5 h). Two weaknesses are structural. The flat pull ticket drops below 60 s of income around hour 6 and becomes a spam loop. The Merchant deal is economically irrelevant after minute ~10.

### Cited Findings
- VERIFIED. `longhorizon --strict` (no bait): slot 8 at 2.1 h (target >= 2 h), Mythic rod 8.9 h (target >= 8 h), Legendary rod 4.4 h, mean 356 pulls a run. The 30 h / 80-run variant gives slot 8 at 2.4 h and Mythic 9.3 h, so the 2.1 h median sits inside sampling noise of the 2 h target.
- VERIFIED. **[high] Targets missed with the Bait Crate's chase supply.** With `--amethyst 7.8 --phoenix 1.25 --roe 0.31` (the per-hour supply the Bait Crate comment documents, [Baits.luau:303-315](src/shared/Config/Baits.luau)) plus the 3 guide Amethyst, slot 8 lands at 1.9 h (MISS) and the Mythic rod at 7.5 h (MISS). CLAUDE.md's "GDD deviations" row says the same scenario gave "slot 8 2.1 h, Mythic 8.5 h". That claim does not reproduce on seed 1.
- VERIFIED. **[medium] Cheapest-first buyers stall.** With `--cheapest`, slot 7 comes at 8.1 h (121/200 runs) because a 25M pull is always cheaper than the 32.5M slot 7. The Mythic rod comes at 8.0 h (MISS). CLAUDE.md acknowledges this ("no target on that model"). The in-game NEXT GOALS recommends the next slot before a pull ([GoalTracker.luau:275-300](src/client/GoalTracker.luau)), which mitigates it. But the Shrine is the guide's step 6 and its pull button is always cheaper than slot 7.
- VERIFIED (arithmetic on sim medians). **[medium] The 25M pull stops being "expensive" around hour 6.** One pull costs 25M / 210k = 119 s of income at hour 4, 25M / 426k = 59 s at hour 6, and 25M / 871k = 29 s at hour 10. With crate bait it is 46 s at hour 6. The "next item >= 60 s of income" target passes only because it was redefined to "expected Gold to the next new rod" (price / chance of an unowned rod). Near the end that is ~13.9B, about 5.9 h of income at hour 6 (the `next item 21061 s` column). By the target's original intent (each decision costs a minute or more of income), the target is effectively missed from hour ~6 ([Rods.luau:232-240](src/shared/Config/Rods.luau)).
- VERIFIED (computed). **[medium] Mid-game Gold sink is a pull-spam loop.** Runs make 321-570 pulls. Mythic rod odds per pull are 0.18%, so the median is 385 pulls, about 8.7B Gold at the 10-pull price. Common, Uncommon and Rare rods reach ★5 after 30 duplicates. Every later duplicate pays `OverflowRefund`, which works out to 3.95M expected per pull, or 15.8% of the pull, once all rods are maxed ([Rods.luau:151-158](src/shared/Config/Rods.luau)). So for hours 4-10 the dominant activity is pressing a 25M button that mostly returns refunds and stars.
- VERIFIED (computed). Fusion totals to ★5 (shard price x shards, [Rods.luau:210-230](src/shared/Config/Rods.luau)): Driftwood 23.4M, Coral 81.9M, Tidebreaker 287M, Gilded 1.0B, Trident 3.51B, Chronos 12.28B; 17.19B in all. Without resets the whole Gold ladder (slots, all rods, all ★5) is finished at a median 14.0 h (30 h sim, 79/80 runs). At 10 h, 28-57 of 200 runs already "had nothing left to buy".
- VERIFIED (computed). Bait Crate: 500k flat, 15 per player per 15-min rotation. Chase bait (Epic+) is 7% per crate before pity and 9.14% consolidated (pity 20), so each chase bait costs ~5.47M Gold ([Baits.luau:316-333](src/shared/Config/Baits.luau)). The non-chase contents are worth about 7.4k at counter prices: 0.42 x 20 Common, 0.30 x 10 Uncommon at 200 each, 0.21 x 4 Rare at 8,000 each. So ~98.5% of the price buys the chase lottery. At full stock, the crate costs 30M/h, which is 57% of income at minute 30 (14.7k/s), 24% at hour 1 and about 1% at hour 6. It is a real sink only in hours 0.5-2. After that, stock rather than price limits it, as designed.
- VERIFIED (computed). **[low] The Merchant deal is irrelevant.** It saves at most 20% on 3 Rare bundles a rotation (3 x 8k = 24k), or 40 Gold total on a Common deal ([Baits.luau:342-352](src/shared/Config/Baits.luau)). After minute ~10 it changes nothing except the `DailyMerchant` quest tick. Caps are saved in `profile.merchant`, so server hops do not reset them.
- VERIFIED. **[high, ties to Q1] Counter Rare bait is the dominant purchase and has no cap.** It sells at 40k per 5 at the counter with no stock limit. From hour ~1 a Rare-bait cast costs 8,000 / 35k ≈ 0.23 s of income, and it lifts expected catch income x2.4-2.5. It turns "bait choice" into "always Rare bait", and it is outside every sim.

### Inferences
- A non-bait-using sim is the only model in which the 2 h and 8 h targets hold. Real players have quests, dailies, Index Gold, offline pay, friends, crate chase bait and cheap Rare bait, none of which the sims include. They will very likely reach slot 8 and the Mythic rod noticeably earlier. The pacing targets the economy was tuned against are probably already missed in live play (SUSPECTED, direction confident, size unknown).
- Hours 4-8 have no affordability dead zone; the reverse is true. The flat pull is cheap and meaningless per click, and fusion/stars are the only structure. That is a "dominating purchase" in the bad sense: one button with no choice.

### Gaps
- No sim combines slots-first, early welcome pull, Rare counter bait, crate supply, quests and offline. Building that archetype is the missing evidence for whether the 2 h / 8 h targets still hold.

---

## Q3. Late game / prestige: Tide Reset timing, Pearl formula, Exchange items, run 3+ speed

### Takeaway
Prestige is not broken in the "trivially fast" direction: runs bottom out at ~45-50 min, and that floor is set by the fixed slot prices. The problem is the opposite. The Pearl economy goes flat after ~10 runs. Two Exchange items (Seed Purse, Deep Foundations) were priced against old Gold prices and are now traps. After Tide 3 every run is the same slot climb with nothing new to unlock.

### Cited Findings
- VERIFIED (`economy.luau` prestige section, 40 players x 5 resets, reset 30 min after slot 8):

  | Run | Slot 8 at | Ratio | No-Pearl ratio | Reset at | Gold earned | Pearls | Rising Tide | Best rod at start |
  | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- | :-- |
  | 1 | 2.17 h | 1.00 | 1.00 | 2.67 h | 474.7M | 21 | 1.00x | Driftwood |
  | 2 | 1.33 h | 0.61 | 0.60 | 1.83 h | 619.5M | 24 | 1.20x | Tidebreaker |
  | 3 | 1.00 h | 0.46 | 0.57 | | | 26 | 1.40x | |
  | 4 | 1.07 h | 0.49 | 0.49 | | | 26 | 1.40x | |
  | 5 | 52.6 min | 0.40 | 0.48 | | | 27 | 1.50x | |
  | 6 | 47.7 min | 0.37 | 0.46 | 1.30 h | 836.2M | 28 | 1.60x | Abyssal Trident |

  Runs 3-4 reset at 1.50 h / 1.57 h for 717.7M / 717.9M, and run 5 at 1.38 h for 788.2M. Run 1 to run 2 ratio is 0.61. CLAUDE.md quotes 0.41-0.48 (different reset policy or seeds), so the documented figure does not match the current sim output.
- VERIFIED (same table). **[medium] Pearls barely matter; kept rods do.** The "no-Pearl ratio" column (the same run without Pearl upgrades) is 0.60 / 0.57 / 0.49 / 0.48 / 0.46 against the real 0.61 / 0.46 / 0.49 / 0.40 / 0.37. Most of the speed-up comes from keeping rods ([PrestigeService.luau:15-21](src/server/Services/PrestigeService.luau)), not from Pearls.
- VERIFIED (computed from [Prestige.luau:63-67, 108-150](src/shared/Config/Prestige.luau)).
  - Pearls = floor(sqrt(run Gold / 1M)): 300M gives 17, 500M 22, 1B 31, 3B 54, 10B 100.
  - Rising Tide level costs 3, 5, 7, 10, 15, 23, 34, 51, 77, 115, 173, 259 (cumulative 340 for +100%, 772 for +120%). Level 25 costs 50,502 Pearls alone, and all 25 levels cost 151,502 (~2.3e16 Gold of run earnings in one run).
- VERIFIED (computed). **[medium] Flat late curve.** At 21-28 Pearls a run, the 281 Pearls of one-off Exchange items (Keepsake 56, Seed Purse 47, Auto-Appraiser 28, Pearlescent 30, Deep Foundations 120) plus Rising Tide levels 1-7 (97) take about 14 runs (~20 h). After that, each run buys at most about one Rising Tide level, and from level 9 on (77+ Pearls) one level takes 3+ runs. `maxLevel = 25` ([Prestige.luau:116](src/shared/Config/Prestige.luau)) is unreachable by orders of magnitude, so it works as decoration rather than a goal.
- VERIFIED (code). Pearls are a root of **per-run** Gold (`lifetimeSinceReset` is zeroed on reset, [PrestigeService.luau:154](src/server/Services/PrestigeService.luau); accrued in [DataService.luau:646-651](src/server/Services/DataService.luau)), and the reset requirement is fixed at all 8 Gold slots. Every run therefore climbs the same 75k to 257M ladder for a near-constant Pearl payout. Pecorella's analysis of root-based prestige warns that systems ignoring earlier runs lead to "ideal strategies that don't involve much progress in the game beyond a certain point" — [Game Developer: The Math of Idle Games, Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii).
- VERIFIED (config + code). **[medium] Deep Foundations is a trap.** It keeps slots 4-5 only ([PrestigeService.luau:25](src/server/Services/PrestigeService.luau); [Prestige.luau:249-253](src/shared/Config/Prestige.luau)). Those slots are worth 75k + 375k = 450k Gold, about 8 minutes of a run, for 30 + 90 = 120 Pearls, the cost of Rising Tide levels 1-6 (+60% income for every run). **[low]** Seed Purse (20k / 60k / 150k for 5 / 12 / 30 Pearls) still says "150k (slot 4 and a pull)" ([Prestige.luau:214](src/shared/Config/Prestige.luau)). That was true when a pull cost ~25k; a pull is now 25M, so the comment and the item's value case are stale.
- VERIFIED (config). **[low]** Geode Satchel says "2 Pearls for 75k Gold worth of counter bait" ([Prestige.luau:260](src/shared/Config/Prestige.luau)). At today's prices 5 Mineral Geode + 10 Vent Shrimp = 40,050 Gold. The Day 7 login chest comments still say "one Merchant bundle (15k Gold)" ([DailyRewards.luau:77-78](src/shared/Config/DailyRewards.luau)); a bundle is 40k.
- VERIFIED (config). **[high, retention] Content cliff after Tide 3.** Exchange shelves open at Tide 1/2/3 and the Ember Grotto at Tide 1 ([Prestige.luau:84-86, Shop](src/shared/Config/Prestige.luau)). From Tide 4 on, a reset unlocks nothing new. Separately, fusion's 17.19B sink is finished at ~14 h of non-resetting play. Kept rods mean a resetting player finishes it within a few runs, after which Gold buys nothing but the run's slots, crates and counter bait.
- VERIFIED (code). Exploit checks: Seed Purse Gold is set directly, not through `AddGold`, so it never counts as earned and Seed Purse plus reset loops pay nothing back ([PrestigeService.luau:138](src/server/Services/PrestigeService.luau)). Keepsakes are trophies with no income ([Prestige.luau:483-500](src/shared/Config/Prestige.luau)). Robux pond-pass slots are separate from `slotsUnlocked`, so they do not satisfy the reset requirement ([PondService.luau:58-65](src/server/Services/PondService.luau)).

### Inferences
- Nothing makes later runs trivially fast: run 6 is ~48 min, and the sim's 30-minute floor holds. But because Pearls scale weakly (sqrt per run, about +1 Pearl per run) and costs scale 1.5x per level, the prestige loop's marginal reward decays quickly. By ~20 h, a Tide Reset gives a +3-5% income bump for a 45-60 min replay of identical content. That is the "players leave at the cap" pattern the earlier research flagged ([RoWatcher, cited in research_notes/Reel It In improvement plan/roblox_hit_games.md](https://rowatcher.com/news/progression-systems-are-not-retention-roblox-devs-confuse-these)).
- Players who delay a reset earn more Pearls per run (sqrt of a bigger number), so the optimal play pattern is long runs. The game offers nothing to spend run Gold on after slot 8 except pulls, so delaying feels like waiting.

### Gaps
- `prestige.luau` uses a fixed "reset 30 min after slot 8" policy. Pearls-per-hour-optimal reset timing was not simulated.
- No sim models more than 6 runs, so the run 10-20 Pearl curve is computed from config, not simulated.

---

## Q4. Multiplier stacking: worst-case Luck, Gold and mutation, against the stated caps

### Takeaway
Luck cannot run away: Mythic tops out near 3% because Epic+ dominates the renormalised table. Index Luck stays under +50%. Two stated caps leak:
- Social Luck exceeds the "below a Rare rod's x1.5" claim once Blessing is counted.
- A live mutation multiplier, capped at an effective 5x, saturates every mutation at the 90% clamp. That makes x20+ stacks routine and permanent, which no sim checks.

### Cited Findings
- VERIFIED (scratch script; context built like `Creatures.ComposeRollContext`, [Creatures.luau:1067-1079](src/shared/Config/Creatures.luau)). Top-end Luck: Chronos ★5 6.6 x (1 + Dragon's Hoard 0.25 + Blessing 0.15 + Index 0.49) x Uncommon bait 1.25 x social 1.495 x live 5 = **116.6**. With Lure Light and Storm Rare+ (+0.47), the odds are Epic 51.0% / Legendary 17.3% / Mythic 3.06% / Secret 0.204% (1 in 489). Without live ops (Luck 23.3): Mythic 2.14%, Secret 1 in 701. `luckScaling` (Common 0, Uncommon 0.25, Rare 0.6, Epic+ 1; [Rarities.luau](src/shared/Config/Rarities.luau)) keeps the table bounded. Floor baits cap the tilt at x2 ([Creatures.luau:51-53](src/shared/Config/Creatures.luau)). Chronos ★5 + Roe in a Storm: Legendary 72.6 / Mythic 25.6 / Secret 1.71% (`economy.luau`).
- VERIFIED. Index Luck: milestones +25% + Mutation Index grid +24% = +49%, under `PermanentLuckCap` 0.5 ([MutationIndex.luau:104-113](src/shared/Config/MutationIndex.luau); `economy.luau` "max Index Luck").
- VERIFIED (computed). **[low-medium] The social Luck cap leaks through Blessing.** `social.luau` checks (1 + 0.30) x (1 + 0.15) = 1.495 < 1.5 (friends/party cap x ride-along; [social.luau:78](tools/sim/social.luau); [SocialBonusService.luau:138-144](src/server/Services/SocialBonusService.luau)). The neighbour Blessing (+15%, [PondConfig.luau:282-287](src/shared/Config/PondConfig.luau)) is also a social mechanic and adds inside the additive bracket ([PondService.luau:214](src/server/Services/PondService.luau)). With an otherwise empty bracket, social-origin Luck is 1.495 x 1.15 = **1.719x**, above the stated "under one rod tier (x1.5)" rule.
- VERIFIED (computed with `Mutations.GetChance`, [Mutations.luau:185-217](src/shared/Config/Mutations.luau); `MaxChance = 0.9`, [Mutations.luau:60](src/shared/Config/Mutations.luau); live `EffectiveMax = 5`, [LiveEvents.luau:78-82](src/shared/Config/LiveEvents.luau)). **[high] A live mutation event saturates stacking.** Chronos + Starlight Roe on a storm night:
  - live 1x: Void 18% / Storm-Charged 36% / Bioluminescent 15% / Golden 18% / Albino 48%. Expected `CombinedMultiplier` per catch is **x7.25**, and 6.6% of catches are x20 or more.
  - live 5x: Void, Storm-Charged, Golden and Albino all 90% and Bioluminescent 75%. Expected multiplier **x39.0**, with **94.4%** of catches x20 or more.
  - live 3x (the most one event can give): Void-Touched alone is 54%.

  Fish keep their stacks forever, so one event permanently inflates income and Mutation Index Gold cells. `economy.luau` tests live Luck at 5x but never live Mutation.
- VERIFIED (computed). **[medium] Golden is routine on Thermal without any event.** Gilded Harpoon + Mineral Geode in a Storm by day gives Golden 59.4% (affinity x3 x2 = x6, x2.5 weather, x1.32 rod and bait bonus) and expected multiplier x4.08. With live 3x, Golden reaches 90%. The Golden row of the Mutation Index becomes trivial for Tide 1+ players.
- VERIFIED (`economy.luau`). Mutation stacking at baseline is modest: starter rod time-weighted x1.289 stacked against x1.252 single (+3.0%). On a clear day, 3+ stacks are 0%; on a storm night, 0.54%.
- VERIFIED (scratch script). Theoretical Gold top end: one Secret (SideEyeScorchsole, baseGold 22,000) at 12x Colossal with all five mutations has 4.23e7 base Gold/s and sells for 1.69e9. A 12-slot pond of them at Rising Tide 10 earns 1.0e9/s. Multiplicative Gold stack on pond income: social 1.3 x live up to 5 x Rising Tide (1 + 0.1L) x Tidal Harmony (1 + 0.08 x unique; 1.64 at 8 slots, 1.96 at 12) x Starfall (about +10% averaged) x Regeneration (+15-30% per adjacent slot). At L = 6 that is about 21.6x over base with a 5x event and about 4.3x without ([PondConfig.luau:381-430](src/shared/Config/PondConfig.luau); [PondService.luau:868-880](src/server/Services/PondService.luau)).
- VERIFIED (`economy.luau` 28-day walk). **[low]** With the example calendar plus summons, Storm is 29.2% of server time. That is above the 28% "routine" line the social sim enforces, which is checked only without the calendar.

### Inferences
- Luck design is robust. Mutation design is robust except under the live multiplier, which is one ConfigService value away from changing the long-term economy. "Caps" should be stated per source family (social incl. Blessing; live mutation incl. the 0.9 clamp), and the sims should test the composition rather than each factor alone.
- Runaway Gold comes from operator events and Rising Tide, not from player combinations. Fixed slot prices mean later runs stay bounded at ~45-50 min.

### Gaps
- Static Surge (Storm-Charged added to a pond fish every 60 s at 5%) is not simulated with stacking; CLAUDE.md also lists it as unsimulated.
- I did not simulate income over time under a 5x mutation weekend. The x39 is a per-catch expectation, not a pond outcome.

---

## Q5. Secret tier and the 67-species roster: Bestiary time, Secret plus the x3 undiscovered weighting, first-catch bonuses vs the capstone

### Takeaway
The numbers are internally consistent: first-catch totals sit under the capstone, Secrets are excluded from completion, and the x3 weighting works. But the Bestiary takes 12 h and Secret Keeper a median 28 h. At typical daily playtime those are 3-6 week and 2-3 month chases, with the Secret depending on luck alone.

### Cited Findings
- VERIFIED (`longhorizon --hours 30 --runs 80`).
  - All 58 counted species: 12.4 h median (80/80). Within 10 h, only 36/200 runs (no bait) or 84/200 runs (crate chase bait).
  - First Secret: 12.8 h (75/80).
  - Both Secrets (Secret Keeper): 28.1 h median, and only 42/80 runs within 30 h.
  - CLAUDE.md quotes a 13.1 h Bestiary, which is consistent.
- VERIFIED (`economy.luau`). Secret base rate is 0.02% (1 in 5,000 casts). Phoenix Ember gives 0.285% on the starter rod (1 in 351); Starlight Roe 0.99% (1 in 101) on the starter rod and 1.71% (1 in 58) on Chronos in a Storm. `dropWeight = 0.02` is explicitly `[PLACEHOLDER, not sourced]` ([Rarities.luau:217-224](src/shared/Config/Rarities.luau)).
- VERIFIED (code). The x3 `UndiscoveredWeight` applies within a tier ([Creatures.luau:67-69, 1111-1117](src/shared/Config/Creatures.luau)). Each water has exactly one Secret species (scratch count: Freshwater/Saltwater/Thermal Secret = 1 each), so the weighting does nothing for Secrets. Secret discovery is pure tier luck.
- VERIFIED (`economy.luau`). First-catch bonuses over the starting waters total under the capstone's 600 s of income (CLAUDE.md: 540 s for 60 species); `economy.luau` asserts "first-catch bonuses over the starting waters < the capstone's income time". Secrets count toward no roster goal ("Secrets are out of every roster goal").
- VERIFIED (config). Secret Keeper pays 300 s of income, 5 Phoenix, 5 Amethyst and a tier-6 title, with no Luck ([IndexRewards.luau SecretKeeper](src/shared/Config/IndexRewards.luau)). That is modest for a ~28 h median chase. It sits below the Bestiary capstone, which takes 12 h.
- VERIFIED (code). **[low]** The `Bite` payload sends `speciesId` even when `known = false` ([FishingService.luau:677-686](src/server/Services/FishingService.luau)). A modified client can read an undiscovered species' id before the catch. CLAUDE.md says "the client never learns an undiscovered species' name before the catch". This matters for the mystery feature, not the economy.

### Inferences
- With median daily playtime of ~17 min and P75 of ~35 min (Q8), the Bestiary (12.4 h) is about 21-44 days and Secret Keeper (28 h) about 48-99 days. This is consistent with a long-tail collection goal. Secret Keeper's reward is smaller than the Bestiary's while taking about twice as long; that is a possible reward/effort inversion (SUSPECTED judgement).
- Secrets have no bad-luck protection. A player at p90 luck could fish for several times the median without one. Genre Secrets are usually rare too, so this is a design choice, but nothing records it as one.

### Gaps
- No sim covers chase-bait use aimed at Secrets (Roe-only). Roe supply is about 0.31/h from the crate, 1 a week from the login ladder, at most 8 from the Index and 20 from referrals.

---

## Q6. Exploits and bad feature interactions

### Takeaway
The core anti-cheat rules hold: rolls happen at cast time, the lost-fish refund is limited to Common bait, and admin and Seed Purse Gold do not count as earned. The exploitable seams are all timing or archetype seams:
- offline pay scaled by whatever live event is running when the player returns
- referral alts
- Robux pond passes that accelerate every run and are never simulated
- the welcome-pull and Rare-bait gaps in the sims

### Cited Findings
- VERIFIED (code). Rarity, species, weight and mutations are all rolled at cast time ([FishingService.luau:576-597](src/server/Services/FishingService.luau)). Nothing leaks during `Waiting`, so a Waiting cancel refunding any bait is safe. After the bite, only Common bait is refunded (`LOST_FISH_REFUND_MAX_BAIT = "Common"`, [Rarities.luau:58-68, 297-300](src/shared/Config/Rarities.luau)).
- VERIFIED (code). **[medium] Offline pay is scaled by the live Gold multiplier at claim time.** The payout is `ScaleGold(income x min(away, cap) x rate)` when the player returns ([PondService.luau:745-749](src/server/Services/PondService.luau)). A player who was away before an event, then joins during a 3-5x Gold event, has the whole absence (up to 4.5 h at 50% with Still Waters) multiplied. The rewarded ad then pays that amount again ([Monetization.luau:216-228, 319-324](src/shared/Config/Monetization.luau)). Maxed Still Waters plus the ad equals 100% of pond income for 4.5 h away. That contradicts "idling never beats playing" for the passive part, and the `economy.luau` check ("maxed offline pay stays at most half") ignores the ad.
- VERIFIED (code). **[low]** Sells and auto-sells are also `ScaleGold`'d at sale time ([PondService.luau:303, 334, 556, 643](src/server/Services/PondService.luau)). Hoarding up to 30 fish for a Gold event is possible. Index milestone Gold is max(flat, income x seconds) at claim time and is not live-scaled, so claiming at peak income (late in a run, high Rising Tide) is optimal. These are timing optimisations, not breaks.
- VERIFIED (code). **[medium] Referral alt-farming.** An invitee qualifies if their profile in this game has no catches ([ReferralService.luau:284-287](src/server/Services/ReferralService.luau)), so any fresh alt qualifies. The inviter gets max(25k, 600 s of income) + 1 Starlight Roe per invitee, capped at 20 lifetime ([Social.luau Referral](src/shared/Config/Social.luau)). Twenty alts give 20 Roe (more than every Index Roe combined, which is at most 8) and 20 x 10 min of income (~5B Gold at hour-6 income). The cap bounds it; no account-age gate exists (SUSPECTED that Roblox's own referral anti-abuse catches part of it).
- VERIFIED (code + grep). **[medium-high] Robux pond passes are unsimulated and act every run.** Pond Expansion I (fallback 99 Robux) and Master Aquarium each add +2 slots that work from minute 0 and "stay through a Tide Reset" ([Monetization.luau:101-114](src/shared/Config/Monetization.luau); [PondService.luau:58-65](src/server/Services/PondService.luau)). Their product ids are now non-zero (2118163425, 2118247434). A payer starts every run with 5-7 slots instead of 3, and in a 12-slot pond Tidal Harmony reaches up to x1.96. No sim models a payer (grep of `tools/sim` finds no pass or Robux modelling). This breaks the Economy Designer rule to "model player archetypes (casual, core, no-spend grinder, spender)".
- VERIFIED (code). Merchant caps and crate stock are saved in the profile (`profile.crate.rotationId/opened`, [DataService.luau:259-266](src/server/Services/DataService.luau); [GachaService.luau:351-378](src/server/Services/GachaService.luau)), so server hops do not refill them. Crate pity is per profile.
- VERIFIED (code). Admin Gold is not earned (`countsAsEarned`, [DataService.luau:640-651](src/server/Services/DataService.luau)). The welcome pull happens once (`rodPullsBought == 0`, [Rods.luau:261-263](src/shared/Config/Rods.luau)).
- SUSPECTED (config reasoning). **[low-medium] Auto-lock plus chase bait.** Epic+ catches auto-lock ([Rarities.luau:287-295](src/shared/Config/Rarities.luau)), and Phoenix Ember is 100% Epic+. A run of chase-bait casts fills the 30-slot backpack with locked fish, then casts are refused. Keepsake trophies also sit in the backpack permanently. This is friction rather than an exploit.

### Inferences
- The two archetypes most likely to blow through the pacing targets are the "guided + Rare bait" player and the payer, and neither is simulated. Both make content arrive sooner, which matters more than any single exploit.

### Gaps
- Whether Roblox's referral system rejects new or alt accounts could not be checked from the code.
- I did not test the interaction of auto-lock and a full backpack in play.

---

## Q7. Values still "placeholders" or without a current rationale

### Takeaway
Only 6 values carry an explicit `[PLACEHOLDER]` tag, while CLAUDE.md and comments call many more "placeholders" or "need live data". Several rationales are now stale because the prices they were sized against changed on 2026-12-18.

### Cited Findings
- VERIFIED (grep `PLACEHOLDER`). Explicitly tagged:
  - Secret `dropWeight` 0.02 ([Rarities.luau:223](src/shared/Config/Rarities.luau))
  - the three Secret `baseGold` values, 16,000 / 18,000 / 22,000 ([Creatures.luau:461, 830, 926](src/shared/Config/Creatures.luau))
  - all Mutation Index values ([MutationIndex.luau:22](src/shared/Config/MutationIndex.luau))
  - Perfect and combo reel bonuses ([ReelMastery.luau:9-10](src/shared/Config/ReelMastery.luau))
- VERIFIED (CLAUDE.md "GDD deviations"). Described as placeholders or as needing live data, but **not** tagged in code:
  - Tidekeeper's Exchange prices ("Prices are placeholders", Prestige row)
  - the 36 new species' gold values ("placeholders near each tier's old average", roster row)
  - rod pull price and odds ("prices and odds need live data", gacha row)
  - reel-mastery values ("No sourced retention data, so values are placeholders")
  - title claim step ("design choice, no sourced retention data")
  - pond swim numbers ([PondConfig.luau:148, 191](src/shared/Config/PondConfig.luau))
  - the Merchant tier weights ("Research suggestion 60/30/10", [Baits.luau:345-347](src/shared/Config/Baits.luau))
  - Bait Crate price and stock (stock is "the throttle", with no retention basis)
- VERIFIED (stale or missing rationale):
  - Rare bait 40k cites a non-existent "economy.luau section 6e" ([Baits.luau:181](src/shared/Config/Baits.luau))
  - Seed Purse "150k (slot 4 and a pull)" ([Prestige.luau:214](src/shared/Config/Prestige.luau))
  - Geode Satchel "75k Gold worth" ([Prestige.luau:260](src/shared/Config/Prestige.luau))
  - DailyRewards Day 7 "one Merchant bundle (15k Gold)" ([DailyRewards.luau:77-78](src/shared/Config/DailyRewards.luau))
  - Deep Foundations 30/90 Pearls, sized for the old ladder
  - Rising Tide `maxLevel = 25`, unreachable
  - Rod `OverflowRefund` (1.25M-250M) is "scaled with the flat pull" but has no sim target ([Rods.luau:148-158](src/shared/Config/Rods.luau))
  - Offline 25% / 2 h and the rewarded-ad doubling have no combined rationale
  - Live `EffectiveMax = 5` is justified only for Luck ("5x Luck is the sim's upper test point", [LiveEvents.luau:79-82](src/shared/Config/LiveEvents.luau)) but also applies to Gold and Mutation
  - Social Blessing +15% / 300 s / 600 s comes from the GDD with no sim of uptime
- VERIFIED (`economy.luau`). Values that do carry sim rationale: slot prices, pull odds and price (against the no-bait model), crate chase supply ceilings, weather shares, daily-ladder share (10.3% of session pond income, target 5-12%), social cap, Index Luck cap, Mutation Index Luck.

### Inferences
- The Game Designer rule ("mark them `[PLACEHOLDER]` until playtested") is applied inconsistently. A reader of `Prestige.luau` or `Rods.luau` cannot tell that those prices are unvalidated.

### Gaps
- None beyond the absence of live data, which is the root issue for every value above.

---

## Q8. Genre benchmarks: are the pacing targets sensible?

### Takeaway
The internal targets (slot 8 at 2 h or more, Mythic rod at 8 h or more, first reset around 2.5-3 h) translate to roughly one, three and one week of median daily play. That is plausible for a Roblox tycoon and matches the platform's 28-day ranking window. But they only hold in the sims' no-bait model, and the post-Tide-3 content cliff and the 14 h Gold-ladder end land inside the Day 8-28 window that Roblox now ranks on.

### Cited Findings
- Since 15 June 2026, Roblox's recommendation ranks on per-user averages over Day 1, Day 2-7 and Day 8-28. Playtime counts up to 60 min per user per day; play days and co-play days have no cap — [DevForum: RFY algorithm improvements (15 Jun 2026)](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575) (as summarised in `research_notes/Reel It In improvement plan/roblox_platform_retention.md`).
- Daily playtime per user on Roblox in 2025: P50 16.77 min, P75 34.6 min, P90 64.91 min. Platform median session length is 6.62 min, P90 26.38 min — [GameAnalytics 2025 Roblox Report](https://www.gameanalytics.com/reports/2025-roblox-report) (figures taken from the earlier research note in this repo, not re-fetched).
- Games with 19-24 min sessions: median D1 11.5% and P90 D7 5.15%; 13-18 min sessions: median D1 10.2% — [GameAnalytics 2025 Roblox Report](https://www.gameanalytics.com/cn/reports/2025-roblox-report) (via the same note).
- "The unlocks are the loop, and players leave at the cap"; design the post-unlock state first — [RoWatcher: Progression is not retention](https://rowatcher.com/news/progression-systems-are-not-retention-roblox-devs-confuse-these) (via `roblox_hit_games.md`).
- Root-based prestige formulas:
  - Realm Grinder: square root of the run's currency. AdVenture Capitalist: square root of lifetime earnings. Cookie Clicker: cube root. Egg, Inc.: about a 1/7 power.
  - Doubling prestige currency takes about 4x the earnings under a square root and 8x under a cube root.
  - Roots "rein growth back into a more manageable number."

  Source: [Game Developer: The Math of Idle Games, Part III (Pecorella)](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii).
- I found no reliable public figure for "time to first rebirth" in Roblox simulators. A DevForum search gave only general guidance: rebirth is common, and each replay should vary — [DevForum: How to make your game have Replayability](https://devforum.roblox.com/t/how-to-make-your-game-have-replayability/1082534).

### Inferences
Converting sim medians at 17 min/day (P50) and 35 min/day (P75):

| Milestone | Sim median | Days at P50 | Days at P75 |
| :-- | :-- | :-- | :-- |
| Slot 8 | 2.1 h | ~7.4 | ~3.6 |
| First Tide Reset | 2.67 h | ~9.4 | ~4.6 |
| Mythic rod | 8.9 h | ~31 | ~15 |
| Bestiary | 12.4 h | ~44 | ~21 |
| Gold ladder end (no reset) | 14 h | ~49 | ~24 |
| Secret Keeper | 28 h | ~99 | ~48 |

- For the median player, the Day 8-28 window spans slot 8, the first resets and the rod gacha. It is well covered **if** the no-bait pacing held. Under the real (faster) pacing, more of that window falls into repeated identical Tide runs.
- Reel It In's Pearl formula is a square root of **per-run** Gold, closest to Realm Grinder's pattern. That pattern gives near-constant Pearls for resets at the same point. With a fixed slot-8 reset gate, that produces the flat late curve in Q3.

### Gaps
- No genre-specific (fishing or collection tycoon) D1/D7/D30 or rebirth-cadence data from a reliable source; the earlier research notes reached the same conclusion.
- Benchmarks are platform-wide 2025 averages. Without live analytics, the real game's daily playtime is unknown.

---

### Findings index (severity, location, status)

| # | Severity | Finding | Where | Status |
| :-- | :-- | :-- | :-- | :-- |
| 1 | high | Live mutation multiplier (up to 5x effective) saturates every mutation at 0.9; expected stack x39 per catch, 94% of catches x20+ (Chronos + Roe, storm night). Permanent. Not tested by any sim | LiveEvents.luau:78-82, Mutations.luau:60, 215-217 | VERIFIED |
| 2 | high | Rare counter bait (40k per 5, no cap) lifts catch EV x2.4-2.5 and pays for itself on sell value; every sim assumes no bait | Baits.luau:172-224; longhorizon.luau:42 | VERIFIED (EV); SUSPECTED (pacing size) |
| 3 | high | Crate chase-bait supply makes both pacing targets miss (slot 8 1.9 h, Mythic 7.5 h, seed 1); CLAUDE.md's 2.1 h / 8.5 h does not reproduce | Baits.luau:303-333; longhorizon run | VERIFIED |
| 4 | high | `--strict` slots-first sim takes the free welcome pull at ~2.1 h; in game it comes at minute ~4 (46% get Rare+) | longhorizon.luau:475-495; Rods.luau:241-245 | VERIFIED |
| 5 | high | Content cliff: no new unlock after Tide 3; Gold ladder (17.2B fusion) done ~14 h; afterwards Gold buys only slots | Prestige.luau Shop; Rods.luau:210-214 | VERIFIED |
| 6 | medium-high | Robux pond passes (+2/+2 slots from minute 0, every run) unsimulated; no spender archetype | Monetization.luau:101-114; PondService.luau:58-65 | VERIFIED (absence); SUSPECTED (impact) |
| 7 | medium | Pearl curve flattens: ~21-28 Pearls a run against 1.5x cost growth; Rising Tide L25 unreachable (151k Pearls) | Prestige.luau:63-67, 108-150 | VERIFIED |
| 8 | medium | Deep Foundations (120 Pearls for 450k Gold of slots) is a trap next to Rising Tide | Prestige.luau:249-253 | VERIFIED |
| 9 | medium | Flat 25M pull is <= 59 s of income from hour ~6 (29 s at 10 h); the 60 s target passes only through its redefinition; pull-spam loop | Rods.luau:232-240 | VERIFIED |
| 10 | medium | Offline pay `ScaleGold`'d at claim time (live event on return) plus the ad doubling: up to 100% of pond income for 4.5 h away | PondService.luau:745-749; Monetization.luau:319-324 | VERIFIED |
| 11 | medium | Referral: any fresh alt qualifies; 20 x (1 Roe + 10 min of income) per inviter | ReferralService.luau:284-287; Social.luau Referral | VERIFIED (code); SUSPECTED (abuse rate) |
| 12 | medium | Dead zone from slot 6 (~17-21 min) to slot 7 (~47-60 min): next item 40-48 min of income at the 30-min mark | PondConfig.luau:61-97 | VERIFIED |
| 13 | medium | Golden reaches 59% on Thermal (Gilded + Geode, Storm) with no event; the Golden Index row becomes trivial | Baits.luau:197-209; Rods.luau:105 | VERIFIED |
| 14 | medium | `--cheapest` buyers stall at slot 7 for ~8 h (25M pull < 32.5M slot) | Rods.luau:239; PondConfig slot 7 | VERIFIED |
| 15 | low-medium | Social Luck incl. Blessing = 1.72x, over the "under x1.5" rule | PondConfig.luau:282-287; social.luau:78 | VERIFIED |
| 16 | low-medium | Auto-lock plus Phoenix (100% Epic+) fills the backpack with locked fish, refusing casts | Rarities.luau:287-295 | SUSPECTED |
| 17 | low | Merchant deal saves at most 24k a rotation; irrelevant after minute ~10 | Baits.luau:342-352 | VERIFIED |
| 18 | low | Stale rationales: Rare bait "section 6e", Seed Purse "a pull", Geode Satchel "75k", Day 7 "15k" | Baits.luau:181; Prestige.luau:214, 260; DailyRewards.luau:77-78 | VERIFIED |
| 19 | low | Placeholder tagging inconsistent (6 tags against many documented placeholders) | Configs | VERIFIED |
| 20 | low | Storm 29.2% of server time with the example calendar plus summons (over the 28% line) | economy.luau weather walk | VERIFIED |
| 21 | low | `Bite` sends `speciesId` for undiscovered species (mystery leak to modified clients) | FishingService.luau:677-686 | VERIFIED |
| 22 | low | Secret Keeper (~28 h median) pays less than the 12 h Bestiary capstone; no bad-luck protection for Secrets | IndexRewards.luau SecretKeeper | VERIFIED (times); judgement |
| 23 | info | Prestige run-2 ratio 0.61 in the current sim against CLAUDE.md's 0.41-0.48; speed-up comes from kept rods, not Pearls | economy.luau prestige table | VERIFIED |
