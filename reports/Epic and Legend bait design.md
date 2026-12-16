# Retuning Roe and adding two floor baits

**Implement all three baits on one new mechanism: an optional `minRarity` field on `BaitDef` that zeroes every tier below it inside `Creatures.GetRarityWeights`, plus an optional capped `floorTilt` that keeps the equipped rod relevant.** Without the tilt, Epic, Legendary and Mythic share the same luck scaling and the same Rare+ bonus, so rod, weather, Index, social and event luck cancel after renormalising and every rod sees identical odds (Epic floor 71.43 / 24.29 / 4.29, Legendary floor 85 / 15, [R]). With `floorTilt = 0.5` capped at x2, Roe's Mythic share rises from 15.0% on the starter rod to 26.1% on Chronos, and the new Legend bait's from 4.3% to 6.7%. Ship Starlight Roe as a Legendary floor (heavier via `weightPowerMult = 1.5` on top of the existing 1.5x minimum, Void-Touched affinity x2), a new **Phoenix Ember** (Legendary-rarity bait) as an Epic floor, and a new **Amethyst Lure** (Epic-rarity bait) as a Rare/Epic/Legendary/Mythic x6 multiplier bait with no floor. The decisive finding is that supply, not price, controls the economy. The Bait Crate (up to 10 pulls per 0.3 s at 20k Gold) already makes Roe a Gold-for-Mythic faucet. An unlimited 15k counter Epic bait cut slot 8 from 2.3 h to 1.5 h in a bait-aware extension of the long-horizon sim, and one Roe at minute 4 pulls slot 6 from about 19 to about 11 min [R]. So none of the three is sold at the counter or in the crate; they come from a 12-entry Merchant rotation with per-entry stock caps, whose purchase record must first be persisted (today it lives in server memory and resets when a player changes server), plus rebalanced early rewards. Under that supply, three seeds of the 200-run sim keep slot 8 at 2.1-2.2 h and leave the Mythic-rod rate unchanged [R]. Not verified: any Studio playtest, any visual review of the models, `luau-lsp`/`selene` on the new code, and the effect of the specific reward schedule.

**How to read the numbers.** Every figure carries a provenance tag. **[N]** means computed or asserted in the three research notes under `research_notes/Epic and Legend bait design/`. **[R]** means I recomputed or newly computed it against the real repo modules (loaded under Lune in a scratch copy at `C:\Users\Admin\AppData\Local\Temp\claude\s\884814705842\scratchpad\work2`; the repository itself is untouched). **[J]** means a judgment call with no measurement behind it. **[U]** means unverified. Web claims cite their URL; repo claims cite `path:line`.

## A floor must be a field, and luck must be put back by hand

The roll runs `FishingService.handleCast` -> `BuildRollContext` -> `Creatures.ComposeRollContext` -> `GetRarityWeights` -> `RollRarity`, and every disclosed figure (`GetCatchOdds`, `UI/CatchOdds`) is built from the same `GetRarityWeights` through `GetCatchOddsReport` (`src/server/Services/FishingService.luau:290-314`, `src/shared/Config/Creatures.luau:487-556`) [R]. Each tier's weight is `dropWeight x luck^luckScaling x baitMultiplier x (1 + rarePlus for Rare+)`, with drop weights 52 / 28 / 13 / 5 / 1.7 / 0.3 and luck scaling 0 / 0.25 / 0.6 / 1 / 1 / 1. That makes `GetRarityWeights` the single choke point: change it and the roll, the odds sheet and the economy self-test move together.

The notes disagree on how to express a floor. One path sets `rarityMultipliers = { Common = 0, Uncommon = 0, Rare = 0 }` and needs no engine change; the other adds a `minRarity` field threaded through `RollFactors` -> `ComposeRollContext` -> `RarityRollContext` -> `GetRarityWeights` [N]. Both give identical odds (the notes' scratch Amethyst/Phoenix candidates with zero multipliers passed `dryrun_gear`, `economy.luau` and `longhorizon --strict` [N]). I recommend the field, for four reasons. The odds sheet and the describe-modifiers line would otherwise print "Common x0, Uncommon x0, Rare x0" (the loop at `FishingService.luau:~345` prints every multiplier that is not 1). A zero is indistinguishable from a typo, so the self-test cannot assert it. The Index "Best:" line, the bait suggester and the odds sheet need to know a floor exists. And a multiplier cannot carry the tilt. The zero-multiplier form stays a valid zero-code fallback if the owner wants the Legend bait before the engine change lands.

The reason a plain floor is not enough is a cancellation I verified by running the real modules [R]. Epic, Legendary and Mythic all have `luckScaling = 1` and all receive the Rare+ bonus, so after zeroing the lower tiers every remaining weight carries the same `luck x (1 + rarePlus)` factor and it divides out. A Legendary floor then yields exactly 85.00 / 15.00 (Legendary / Mythic) and an Epic floor exactly 71.43 / 24.29 / 4.29 on every rod, in every weather, with any Index, friend, party or live-event luck, up to the extreme stack of luck 86.3. The user asked for Roe to account for the equipped rod, so luck has to be reintroduced deliberately.

The fix I recommend multiplies every tier strictly above the floor tier by `tilt = clamp(luck ^ floorTilt, 1, Creatures.Floor.TiltCap)`, with `floorTilt = 0.5` and `TiltCap = 2` [R, design J]. The cap is reached at luck 4, so the Trident and Chronos rods behave identically and no event stack can push a floor bait past a x2 shift between adjacent tiers. The notes' precedents note instead proposed pinned per-bait tables (Legend bait 85 / 13.5 / 1.5, Mythic bait 94 / 6) [N]. I reject those: they ignore the rod, they need a new data structure, and they were derived from an illustrative baseline (4.8 / 1.0 / 0.2) that the notes themselves flag as a placeholder rather than the real 5 / 1.7 / 0.3 config. If the owner wants Roe's Mythic share nearer 6% without new code, add `rarityMultipliers = { Mythic = 0.4 }`: that gives 6.6% on the starter rod by arithmetic (0.12 / 1.82) and 12.4% at the tilt cap [R, analytic].

## The three odds tables, and the weight and Void perks

Odds below are percent per rarity for the six rods at star 1, Clear weather, no pond, Index, social or event modifiers, computed from the real modules [R]. Earthworm and Glowing Firefly are controls.

| Rod (luck) | Bait | Common | Uncommon | Rare | Epic | Legendary | Mythic |
| :-- | :-- | --: | --: | --: | --: | --: | --: |
| Driftwood (1.0) | Earthworm | 52.00 | 28.00 | 13.00 | 5.00 | 1.70 | 0.30 |
| Driftwood (1.0) | Glowing Firefly | 48.73 | 26.24 | 12.18 | 9.37 | 3.19 | 0.28 |
| Chronos (5.0) | Earthworm | 31.90 | 25.68 | 20.95 | 15.34 | 5.21 | 0.92 |
| Driftwood (1.0) | current Roe (Mythic x4) | | | | | | 1.19 |
| Chronos (5.0) | current Roe (Mythic x4) | | | | | | 3.58 |

| Rod (luck) | Amethyst Lure (x6 on Rare+) Common / Unc / Rare / Epic / Leg / Myth | Phoenix Ember (floor Epic, tilt 0.5) Epic / Leg / Myth | Starlight Roe (floor Legendary, tilt 0.5) Leg / Myth |
| :-- | :-- | :-- | :-- |
| Driftwood (1.0) | 26.00 / 14.00 / 39.00 / 15.00 / 5.10 / 0.90 | 71.43 / 24.29 / 4.29 | 85.00 / 15.00 |
| Coral Caster (1.2) | 23.77 / 13.40 / 39.78 / 16.46 / 5.60 / 0.99 | 69.53 / 25.90 / 4.57 | 83.80 / 16.20 |
| Tidebreaker (1.5) | 21.18 / 12.62 / 40.53 / 18.33 / 6.23 / 1.10 | 67.12 / 27.95 / 4.93 | 82.23 / 17.77 |
| Gilded Harpoon (2.0) | 18.09 / 11.58 / 41.12 / 20.87 / 7.10 / 1.25 | 63.87 / 30.71 / 5.42 | 80.03 / 19.97 |
| Abyssal Trident (3.0) | 14.22 / 10.08 / 41.24 / 24.61 / 8.37 / 1.48 | 59.07 / 34.79 / 6.14 | 76.59 / 23.41 |
| Chronos (5.0) | 10.22 / 8.23 / 40.27 / 29.48 / 10.02 / 1.77 | 55.56 / 37.78 / 6.67 | 73.91 / 26.09 |

The Amethyst Lure is the one bait that reads as "high chance of Rare, Epic and Legendary-and-higher": Rare+ is 60.0% on the starter rod and 81.5% on Chronos, Epic+ 21.0% to 41.3%, Legendary+ 6.0% to 11.8%, against Firefly's 12.8% Epic+ at the starter rod. I chose x6 over the notes' candidate of Rare 3 / Epic 5 / Legendary 5 / Mythic 3 [N], whose Rare+ spans only 47.8% to 74.5% [R], because the user asked for a high chance and x6 keeps Rare near 40% on every rod. Because it has no floor, it scales with luck on its own, and in the extreme stack (Chronos star 5, Index +50%, friends x1.495, a x5 live event, Storm) Rare+ reaches 98.1%, Epic+ 74.7%, Legendary+ 21.4% and Mythic 3.2% [R]. That is acceptable only because supply is capped (next section). The Phoenix Ember and Roe tables, by contrast, are pinned by the tilt cap at 55.56 / 37.78 / 6.67 and 73.91 / 26.09 in that same stack [R].

**Weight.** The existing mechanism is the exponent in `RollWeightRatio` (`0.75 + 5.25 x u^(1.9 / weightPower)`, with a 1.5% Colossal jump to 7-12x that ignores the exponent) and Roe's `minWeightRatio = 1.5` clamp (`Creatures.luau:616-628`, `FishingService.luau:555-562`) [R]. The notes offered two ways to raise it: multiply the weight power (Option P) or remap the lower bound (Option R) [N]. I recommend a new `weightPowerMult = 1.5` that multiplies the rod's weight power at the call site, and **keeping** `minWeightRatio = 1.5` unchanged. P composes with the rod's Weight stat (a heavier-rod player still gains), whereas a remap would flatten it. Dropping the clamp is not acceptable because GDD section 5 promises a guaranteed 1.5x and the live Roe already ships it. A replication of the formula (400,000 rolls per row, matching the Lune Monte Carlo's 3.156 to within 0.003) gives, on the starter rod [R]:

| Setting | Mean ratio | Median | Share exactly at 1.5 (clamp clump) |
| :-- | --: | --: | --: |
| No bait | 2.664 | 2.192 | 0 |
| Current Roe (clamp only) | 2.837 | 2.196 | 35.4% |
| Power x1.25 + clamp | 3.062 | 2.630 | 27.4% |
| **Power x1.5 + clamp (recommended)** | **3.255** | **2.976** | **21.1%** |

So the recommended Roe is about 15% heavier on average than today's and 22% heavier than a bare roll, and it shrinks the visible pile-up of identical 1.5x catches from 35% to 21%. On Chronos the Lune Monte Carlo gave a no-clamp mean ratio of 4.164 against 3.657 [R]. The notes suggested only +5-10% for a Mythic bait [N]; x1.25 lands at +10% and is the conservative alternative if the owner finds +22% too generous [J].

**Void-Touched.** The current Roe only unlocks Void-Touched (base 0.5%); on Chronos, which already unlocks it, that unlock is inert. The recommendation keeps `unlocksMutations = { VoidTouched = true }` and adds `mutationAffinity = { VoidTouched = 2 }`, the same x2 step Squid Ink Capsule (Bioluminescent) and Mineral Geode (Golden) already use (`Baits.luau:73,102`) [R]. In the Monte Carlo (60,000 catches per cell) that moves Void-Touched from 0.50% to 1.01% on the starter rod, and on Chronos to 1.21% against 0.66% with a non-Roe bait [R]. That is +0.5 percentage points, modest in absolute terms and at most a handful of Void catches per thousand Roe uses. The notes suggested x1.25-1.5 [N]; x1.5 (0.75%) is a one-number change if "modest" should read tighter [J].

## Supply, not price, is the throttle

Flat Gold prices decay against income, a standard inflation result ([Machinations](https://machinations.io/articles/what-is-game-economy-inflation-how-to-foresee-it-and-how-to-overcome-it-in-your-game-design)). The sim shows how fast here: pond income is 4.0k Gold/s at 10 min, 13.0k at 30 min, 28.8k at 1 h, 60.8k at 2 h, 226k at 4 h and 550k at 10 h, with about 163 casts per hour [R]. A 15k bait is 17% of one cast cycle's income at minute 10 and 2% at hour 1. Three consequences follow, and each overturned an assumption in the notes.

**The crate is an unlimited faucet.** `handleBaitCrate` accepts up to 10 pulls per request at a 0.3 s rate limit and costs 20k per pull (`GachaService.luau:355-381`), and the crate currently holds Roe at 2% weight [R]. At the hour-1 income of 28.8k Gold/s a player can afford roughly 1.4 pulls per second, about 100 Roe per hour. That was already true when Roe meant a x4 Mythic weight (a 1.2% Mythic chance per use); once Roe forces a 15-26% Mythic it breaks pacing outright. Roe must leave the crate (replace its 2% with 35 / 35 / 15 / 15 across the other four entries), and no new bait may enter it.

**An unlimited counter price breaks pacing; a capped Merchant does not.** In a bait-aware extension of `longhorizon.luau` (patches are in the scratch copy only; 200 runs per cell, seeds 1-3 unless noted, the 15k-counter run being seed 1 only), buying the Epic bait at the notes' price ratio of 15k per unit on every cast moved slot 6 from 17.8 to 12.8 min, slot 7 from 51.5 to 32.4 min, slot 8 from 2.3 h to 1.5 h and the Mythic rod median to 7.4 h, missing two of the three pacing targets [R]. The floor baits behave the same way, so the counter and crate are closed to all three.

| Free supply from t = 0 | Slot 8 median, seeds 1 / 2 / 3 | Targets |
| :-- | :-- | :-- |
| Baseline (no bait) | 2.3 / 2.3 / 2.4 h | met |
| Amethyst 10 / h | 2.1 / 2.3 / 2.3 h | met |
| Amethyst 20 / h | 2.1 / 2.1 / 2.1 h | met |
| Amethyst 30 / h | 2.0 / 2.0 / 1.9 h | missed on 2 of 3 seeds |
| Phoenix 4 / h | 2.1 / 2.2 / 2.1 h | met |
| Phoenix 8 / h | 1.8 / 1.8 / 1.9 h | missed |
| Roe 1 / h | 2.2 / 2.2 / 2.1 h | met |
| Roe 2 / h | 1.9 / 1.9 / 2.0 h | missed on 2 of 3 seeds |
| Amethyst 10 + Phoenix 2 + Roe 0.5 per hour | 2.2 / 2.1 / 2.2 h | all met on all seeds |
| Amethyst 10 + Phoenix 2 + Roe 1 | 2.0 / 2.0 / 2.0 h | borderline, 2 of 3 seeds just under 2 h |
| Amethyst 20 + Phoenix 3 + Roe 1 | 1.8 / 1.9 / 1.9 h | missed |

The number of runs (of 200) that own the Mythic rod by 8 h stays between 74 and 107 in every cell against 88-91 for the baseline, with no trend in supply; binomial noise alone is about +/-7 (one standard deviation), so no cell shows a consistent change [R]. The safe ceilings from this table are therefore about Amethyst 20, Phoenix 4 and Roe 1 per hour alone and the "Amethyst 10 + Phoenix 2 + Roe 0.5" mix in combination [R]. The notes' supply targets (Epic 10-20 per hour, Legend 2-5, Mythic 0.5-1 [N]) sit inside the same envelope, so the two analyses agree.

**Early rewards are the sharp edge.** Because the sim stocks arrive gradually, it understates a lump sum. I injected a one-off stock at a fixed time (`--roestart/--lbstart/--ebstart --rewardat`) [R]. One Roe at minute 4 moves slot 6 from 17.8 / 19.7 / 20.2 min to 11.3 / 10.9 / 10.8 min and slot 8 to 2.0 h on all three seeds; three Phoenix Embers at minute 4 do nearly the same (slot 6 about 11 min, slot 8 2.1 h); three Amethyst Lures at minute 4 change nothing measurable (slot 6 17.0-17.8 min, slot 8 2.2-2.4 h). Three Roe at 1 h give slot 8 of 2.0 / 2.0 / 1.9 h, at 2 h 2.3 / 2.2 / 2.2 h, and five at 4 h 2.5 / 2.2 / 2.3 h. The reason is that an average Roe catch placed in the pond adds 8.2k Gold/s on the starter rod, against a whole-player income of 4.0k Gold/s at 10 min [R]. Today's guide quest `ExpandPond` (`Quests.luau:110`) grants Roe at about minute 4, and the daily `DailyEarn` (`Quests.luau:196`) can grant it in the first session, so both must change; the Index milestones (`IndexRewards.luau:124,137,179`) pay Roe 3 / 3 / 5 at unknown times that the sim does not print. The reward changes in the spec are judgment [J] backed by these injection runs [R], and the schedule as a whole is untested [U].

**The Merchant cap does not hold across servers today.** `merchantPurchases` is a per-Player table in memory (`GachaService.luau:55`), `getMerchantBought` reads it, and nothing writes the count to the profile [R]. A player who hops servers resets the "3 bundles per rotation" cap, so a 640k Roe or 100k Phoenix Ember limited to one or two per rotation could be bought again on every hop. For 15k Firefly, which is also counter-sold, this never mattered; for the new baits it is the whole throttle. The record must move into the profile (`rodPullsBought` at `Types.luau:247` and `DataService.luau:113,142-150` is the precedent for a persisted counter with a sanitising migration). The rotation itself keys on `os.time()`, so all servers already agree on which deal is live.

**Pool design.** `getCurrentMerchantDeal` picks `pool[(os.time() // 900) % #pool + 1]` (`GachaService.luau:262-267`), and a longer pool lengthens each bait's gap, so rarity is expressed by frequency. A 12-entry pool (a 3-hour cycle) gives Amethyst 3 appearances of up to 10 units (30 per cycle, 10 per hour), Phoenix 2 appearances of up to 2 (1.33 per hour) and Roe 1 appearance of 1 (0.33 per hour), all below the "mix" row above even before rewards [R, arithmetic]. It needs one new optional field, `maxBundles`, on pool entries (default stays `Merchant.MaxBundles = 3`); the HUD already reads `response.maxBundles` (`HUDController.luau:469,969`), so the stock label follows with no client change [R].

**Prices.** The notes recommend a price-to-expected-value ratio of 0.8-1.2 for the Epic bait, 1.0-1.5 for the Legend bait and 1.5-3 for the Mythic bait [N]. Using my Monte Carlo of Appraiser sell value per catch against Earthworm on the starter rod (Earthworm 8.9k; Amethyst 22.8k; Phoenix 95.0k; new Roe 326.5k) [R], the extra value per use is 13.9k, 86.1k and 317.6k. At the Merchant's 20% discount, base prices of 75,000 per bundle of 5, 125,000 and 800,000 sell at 60,000 (12,000 each), 100,000 and 640,000, giving ratios of 0.86, 1.16 and 2.0 [R, J]. On Chronos the extra values are 32.1k, 168.4k and 578.4k, so the ratios fall to 0.4, 0.6 and 1.1 [R]; after hour 1 these prices are seconds of income, so they are a sink only for the first hour and an ordering signal after that [J]. Income-scaled dynamic prices are not recommended: emptying the pond to the flat floor, buying, then re-slotting is a cheap exploit [J]. A per-player rolling counter cap is the next option if testers find the Merchant too scarce for the Amethyst Lure; it would reuse the same persisted record [J].

## Three baits, none strictly dominated, and the side effects to guard

"Epic bait", "Legend bait" and "Mythic bait" must not collapse into one best bait. By expected value they cannot be equal: per catch on the starter rod Amethyst earns 569 Gold/s of pond income against Earthworm's 223, Phoenix 2,376 and the new Roe 8,163 (Chronos: 1,768 / 5,180 / 15,422 against 966) [R]. The ladder is carried by supply (Roe 0.33 per hour, Phoenix 1.33, Amethyst 10), not by odds. In odds each bait is the unique maximiser of at least one tier, which is the useful sense of "not strictly dominated":

| Target | Best bait (starter rod / Chronos) | Others |
| :-- | :-- | :-- |
| Rare | Amethyst 39.0% / 40.3% | Phoenix and Roe 0% (earthworm 13.0% / 20.9%) |
| Epic | Phoenix 71.4% / 55.6% | Amethyst 15.0% / 29.5%, Roe 0% |
| Legendary | Roe 85.0% / 73.9% | Phoenix 24.3% / 37.8%, Amethyst 5.1% / 10.0% |
| Mythic | Roe 15.0% / 26.1% | Phoenix 4.3% / 6.7%, Amethyst 0.9% / 1.8% |

That matters for real goals. The Fish Index needs Rare, Epic and Legendary species, and the seasonal Bramble Sturgeon (Rare) and Aurora Jelly (Epic, 35.7% of Saltwater Phoenix casts while in season) rotate in for one week in two (`Config/Seasons`): Amethyst is the only one of the three that can pull the sturgeon, and Phoenix is the strongest tool for the jelly, while Roe cannot reach either [R]. Roe's current x4 Mythic multiplier must be removed: stacked on a Legendary floor it would give Mythic about 41% (`0.3 x 4 : 1.7`), more than the notes' own Mythic-bait target [R, arithmetic].

Existing precedent supports re-weighting rather than guarantees. Fisch's Preferred Luck example turns a 1% Nessie into 3% ([rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide)), Stardew's Curiosity Lure moves a legendary fish from 18% to 25% or 10% to 20% ([Stardew Valley Wiki](https://stardewvalleywiki.com/Curiosity_Lure)), and Minecraft's Luck of the Sea shifts category weights with no guarantee ([Minecraft Wiki](https://minecraft.wiki/w/Fishing)); the only guaranteed-rarity precedent the notes found is gacha hard pity with a published threshold ([Plarium](https://plarium.com/en/glossary/pity-system/)) [N]. A bait that forces a tier is therefore a design choice beyond precedent, and the supply caps above are what make it safe.

Seven consumers need attention, each verified in code unless marked:

1. **Refunds.** `refundBait` refunds after a lost fish only for baits at or under Common (`Rarities.luau:63,225`) and refunds any bait when a cast is cancelled before the bite (`FishingService.luau:211-232,664-677`). Bite delay (2-5 s x hook speed) is independent of rarity, so a pre-bite cancel leaks nothing [R]. All three new or retuned baits are Epic, Legendary or Mythic, so a failed reel burns the bait. This is required: otherwise a player could cast, fail every non-Mythic bite and reuse one Roe. The cost is that a failed Legendary-or-better reel loses a 640k bait; reel success on those tiers is untested (the sim uses 85% for all) [U].
2. **One-tap suggestions.** `suggestBait` and `isBetterSuggestion` (`FishingService.luau:178-209`) rank any-water baits by rarity, so after a bait mismatch the suggestion would be Roe. It must skip baits with `minRarity` or rarity of Epic and above.
3. **Index "Best:" line** (`MutationIndex.luau:444-455`) lists baits with a multiplier above 1 for the species' rarity, so Roe disappears and floor baits are never shown, and every bait is listed as "works" for a Common species it can never produce. Floor baits need to be filtered by species rarity.
4. **Odds sheet.** `UI/CatchOdds.luau` renders all six rows including 0%; it should hide zero rows.
5. **Announcements, co-op spectacle, quests.** Every Legendary or Mythic catch is announced and Mythic or Colossal catches trigger the ride-along Luck, so a Roe use always does; at under one use per hour this is negligible [R]. `DailyRare` (2 Rare-or-better catches) becomes trivial for any Amethyst owner [J].
6. **Thermal.** All three baits are any-water. The biome-lock check precedes bait spend, so a pre-Tide-1 Thermal cast is refused before a bait is consumed (the `GetCatchOdds` contract returns `BiomeLocked`), and Thermal has one resident species per tier, so floors need no special handling [R].
7. **Disclosure policy.** The odds and weights are published through the existing sheet. The paid-random-items policy covers items bought with Robux or currency also purchasable with Robux ([Roblox docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items); [DevForum answer](https://devforum.roblox.com/t/question-about-the-paid-random-items-policy/3495508)); nothing in `Config/Monetization` sells Gold, so Gold-bought baits fall outside it, but the sheet already satisfies its numeric-boost disclosure either way [N]. Do not add any Robux sale of these baits and keep the Angler's Club daily bait Common [J].

## What the evidence covers

The notes' roll-pipeline facts, per-rod baseline odds and the Amethyst/Phoenix candidate configs reproduced exactly when I reran the real modules; the changes I made differ from the notes in the choice of the tilt, the x6 Amethyst, the weight mechanism, the supply route and the Merchant persistence finding. Verified [R]: odds tables, Monte Carlo value ladders, the weight replication, the extended long-horizon sweeps (seeds 1-3 for most cells; the 15k-counter and the multi-bait seed-1 runs are single-seed), and `economy.luau` on the final `Baits.luau` plus the patched `Creatures.luau` in the scratch copy ("All config checks passed", zero failures). The earlier candidate models also passed `dryrun_gear.luau` and `stylua --check` in a scratch copy [N]. The sim extension models one rod path, greedy bait use, 85% reel success at every rarity, free supply from t = 0 (a worst case for early pacing) and no player choice of which cast uses which bait. **Unverified [U]:** no Studio playtest, no `GachaService`/`DataService` change (the per-entry `maxBundles` and persisted record are untested), no `luau-lsp analyze` or `selene` run on the new code, no visual review or MCP build of the models, reel success on forced Legendary-or-better bites, the actual time of the Index milestones that pay bait, and the interaction of the full reward schedule with pacing. The shipped `longhorizon.luau` models no bait, so `--strict` passing says nothing about this change until the sim is extended.

## Conclusion

The floor itself is cheap and the interesting result is what it cancels: with Epic, Legendary and Mythic all scaling by luck at exponent 1, a naive floor deletes the rod from the roll, and a sub-linear capped tilt restores a 1.5-1.7x spread in Mythic share between the worst and best rod while keeping the odds table bounded under any stack of events. The reverse holds for the design of the three baits: all three are strongest when they are scarce, because the crate, a flat counter price and early quest rewards each let Gold or the first ten minutes buy a Legendary, and a flat price never keeps up with an income that grows about 55-fold between minute 10 and hour 4 (4.0k to 226k Gold/s).

Two existing mechanisms turned out to carry more weight than they appear to. The Merchant's per-rotation cap is the only real throttle on a premium bait, yet it is stored in server memory and resets when a player switches server; fixing that is a prerequisite for shipping, not a polish item. And the guide's `ExpandPond` reward, a harmless Roe today, becomes the most powerful single item in the first ten minutes and should be swapped for an Amethyst Lure.

## Recommended design (implementation spec)

Everything below is the single recommended design. Edit scripts only as `.luau` files under `src/` and run the CLAUDE.md commands before calling it done.

### 1. Bait definitions (`src/shared/Config/Baits.luau`)

Add three optional fields to `BaitDef` (after `minWeightRatio`, line 21), each with a comment giving the reason:

```lua
	weightPowerMult: number?, -- multiplies the rod's weight power for this cast (Roe 1.5)
	minRarity: Rarity?, -- floor: tiers below it cannot bite (zeroed in Creatures.GetRarityWeights)
	floorTilt: number?, -- luck exponent applied to tiers above the floor tier (0 / nil = none)
```

Insert `AmethystLure` and `PhoenixEmber` before `StarlightRoe`, and rewrite `StarlightRoe` (keep `id`, `name`, `rarity` on consecutive lines because `dryrun_gear.luau`'s `parseDefs` depends on that order):

| Field | AmethystLure | PhoenixEmber | StarlightRoe (retuned) |
| :-- | :-- | :-- | :-- |
| `name` | "Amethyst Lure" | "Phoenix Ember" | "Starlight Roe" |
| `rarity` (also the refund rule) | `"Epic"` | `"Legendary"` | `"Mythic"` |
| `biome` | nil (all waters) | nil | nil |
| `luck` | 1 | 1 | 1 |
| `rarityMultipliers` | `{ Rare = 6, Epic = 6, Legendary = 6, Mythic = 6 }` | none | none (Mythic x4 removed) |
| `minRarity` / `floorTilt` | none | `"Epic"` / 0.5 | `"Legendary"` / 0.5 |
| `weightPowerMult` / `minWeightRatio` | none / none | none / none | 1.5 / 1.5 (unchanged) |
| `mutationAffinity` | none | none | `{ VoidTouched = 2 }` |
| `unlocksMutations` | none | none | `{ VoidTouched = true }` (unchanged) |
| `price` | nil (no counter sale) | nil | nil |
| `bundle` | 5 | 1 | 1 |
| `description` (must not contain the word "odds"; `economy.luau` bans it) | "Any water. Rare, Epic, Legendary and Mythic ×6." | "Any water. Only Epic or better can bite. Better rods lift Legendary and Mythic." | "Any water. Only Legendary or Mythic can bite, heavier catches, Void-Touched ×2." |

Other edits in the same file:

- `DisplayOrder`: `..., "MineralGeode", "AmethystLure", "PhoenixEmber", "StarlightRoe"`.
- `Crate.Entries`: remove the Roe entry and set the weights to 35 / 35 / 15 / 15 (Earthworm 12, Krill 12, Firefly 4, Squid Ink 4 unchanged).
- Update the `price` comment from "nil = crate only" to "nil = no counter sale (Merchant deals and rewards only)".
- Add `Baits.IsChaseBait(def) = def.minRarity ~= nil or Rarities.IsAtLeast(def.rarity, "Epic")` (import `Rarities`; if that creates a require cycle, compare against `Rarities.Get(def.rarity).order` inline in the callers).
- Replace `Merchant.Pool` with the 12 entries below and widen its type to `{ { baitId: string, basePrice: number, maxBundles: number? } }`. `Merchant.MaxBundles = 3` stays the default.

| Slot (15 min each) | Entry | basePrice | maxBundles |
| --: | :-- | --: | --: |
| 1 | GlowingFirefly | 15,000 | default (3) |
| 2 | SquidInkCapsule | 15,000 | default |
| 3 | AmethystLure | 75,000 | 2 |
| 4 | GlowingFirefly | 15,000 | default |
| 5 | PhoenixEmber | 125,000 | 2 |
| 6 | SquidInkCapsule | 15,000 | default |
| 7 | AmethystLure | 75,000 | 2 |
| 8 | GlowingFirefly | 15,000 | default |
| 9 | StarlightRoe | 800,000 | 1 |
| 10 | SquidInkCapsule | 15,000 | default |
| 11 | AmethystLure | 75,000 | 2 |
| 12 | PhoenixEmber | 125,000 | 2 |

Resulting sale prices (base x 0.8): Amethyst 60,000 per bundle of 5, Phoenix 100,000, Roe 640,000. Per-player supply ceiling over the 3-hour cycle: Amethyst 30 units (10 per hour), Phoenix 4 (1.33 per hour), Roe 1 (0.33 per hour) [R, arithmetic]. `economy.luau` currently requires a Merchant `basePrice` to equal the counter price where one exists; the new baits have none.

### 2. Roll engine (`src/shared/Config/Creatures.luau`)

Add `minRarity: Rarity?` and `floorTilt: number?` to `RarityRollContext` (lines 34-38) and to `RollFactors` (532-542); pass both through in `ComposeRollContext` (546-556); add `Creatures.Floor = { TiltCap = 2 }` beside the other tunables with the reason comment; and rewrite the loop in `GetRarityWeights` (487-502). This is the exact patched logic I ran (I would use `Rarities.Get(ctx.minRarity).order` in place of the `Rarities.Info[...]` index to follow the analyzer notes in CLAUDE.md):

```lua
local luck = math.max(ctx.luck, 0.1)
local floorOrder = if ctx.minRarity then Rarities.Get(ctx.minRarity).order else 0
local tilt = 1
if ctx.floorTilt and ctx.floorTilt > 0 then
	tilt = math.clamp(math.pow(luck, ctx.floorTilt), 1, Creatures.Floor.TiltCap)
end
local weights: { [Rarity]: number } = {}
for _, rarity: Rarity in Rarities.Order do
	local info = Rarities.Info[rarity]
	local weight = 0
	if info.order >= floorOrder then
		weight = info.dropWeight * math.pow(luck, info.luckScaling)
		if ctx.rarityMultipliers and ctx.rarityMultipliers[rarity] then
			weight *= ctx.rarityMultipliers[rarity]
		end
		if ctx.rarePlusBonus and Rarities.IsAtLeast(rarity, "Rare") then
			weight *= 1 + ctx.rarePlusBonus
		end
		if info.order > floorOrder then
			weight *= tilt
		end
	end
	weights[rarity] = weight
end
```

Contexts without a floor are unchanged (the `economy.luau` odds-disclosure cases passed on this patch in the scratch copy) [R].

### 3. Server (`src/server/Services/FishingService.luau`, `GachaService.luau`, `DataService.luau`, `Types.luau`)

| File and place | Change |
| :-- | :-- |
| `FishingService.luau:290-314` `BuildRollContext` | add `minRarity = if baitDef then baitDef.minRarity else nil` and `floorTilt = if baitDef then baitDef.floorTilt else nil` to the factors table |
| `FishingService.luau:555-562` `handleCast` | pass `weightPower * (if baitDef and baitDef.weightPowerMult then baitDef.weightPowerMult else 1)` to `RollWeightRatio`; leave the `minWeightRatio` argument |
| `FishingService.luau:332-383` `describeModifiers` | in the bait line append "Only {minRarity} or better" when `factors.minRarity` is set, "Rod luck lifts higher tiers (max x2)" when `factors.floorTilt` is set, and "Weight roll x{weightPowerMult}" when the bait has it (these fields are read from `baitDef`) |
| `FishingService.luau:178-209` `suggestBait` | skip baits for which `Baits.IsChaseBait(def)` is true; with only chase baits owned the suggestion becomes the bare-hook fix (`""`); update the comment that mentions Roe |
| `GachaService.luau:55` and `getMerchantBought` | replace the in-memory `merchantPurchases` with `profile.merchantRotation` and `profile.merchantBought` (read: equal rotation id -> count, else 0; write on purchase) |
| `GachaService.luau:35,262-353` Merchant handlers | give `MerchantOffer` a `maxBundles` (`entry.maxBundles or Baits.Merchant.MaxBundles`); fetch the live offer before validating quantity; replace the three uses of `MERCHANT_MAX_BUNDLES` (stock response, quantity check, sold-out check, remaining) with `offer.maxBundles` |
| `Types.luau:242-247` and `DataService.luau:113,142-150` | add `merchantRotation: number` and `merchantBought: number` to the persisted profile with defaults 0 and a sanitiser (finite, non-negative integers) beside `rodPullsBought` |
| `DevService.luau` / `AdminService.luau` / `Config/Admin.luau:36-45` | add a `GrantBait` command (`/admin bait <id> <n>`) mirroring `GrantCreature`: no `GrantBait` exists today and QA cannot test the new baits without it; add to `LiveCommands` only if the owner wants it live |

### 4. Client text and UI

| File | Change |
| :-- | :-- |
| `src/client/UI/CatchOdds.luau` | skip a tier row whose odds are 0 (floor baits show 2-3 rows) |
| `src/shared/Config/MutationIndex.luau:444-455` | in the "works/Best" builder skip floor baits for species below `minRarity`; for the rest print `{name} ({minRarity}+ only)` |
| `src/client/Controllers/HUDController.luau:1072` | footer: "Amethyst Lure, Phoenix Ember and Starlight Roe work in any water." |
| `src/client/UI/GuideModal.luau:58` | replace the Roe line with: "• Chase baits work in ANY water: Amethyst Lure (Rare and better ×6), Phoenix Ember (Epic or better only), Starlight Roe (Legendary or Mythic only)." |
| `src/client/Controllers/HubNpcController.luau:157` (subtitle near 147-151) | "Phoenix Ember and Starlight Roe work in any water: only top tiers bite!" |
| `src/shared/Config/Rarities.luau:57` | update the comment that cites "Starlight Roe (4x Mythic)" |
| `src/client/Controllers/FishingVisualController.luau:~107` | add `BAIT_FALLBACK_COLORS` entries `AmethystLure = Color3.fromRGB(178, 92, 255)` and `PhoenixEmber = Color3.fromRGB(255, 150, 36)` |

### 5. Reward rebalance (judgment [J], backed by the injection runs [R])

| Reward site | Today | Recommended |
| :-- | :-- | :-- |
| `Quests.luau:110` guide step `ExpandPond` | Roe x1 | AmethystLure x3 |
| `Quests.luau:196` daily `DailyEarn` | Roe x1 | AmethystLure x3 |
| `IndexRewards.luau:124` DiscoverHalf | Roe x3 | PhoenixEmber x3 |
| `IndexRewards.luau:137` DiscoverMost | Roe x3 | Roe x2 |
| `IndexRewards.luau:179` CompleteAll | Roe x5 | Roe x3 |
| `DailyRewards.luau:70` day 6 | Roe x1 | unchanged |
| `Social.luau:97` referral inviter (cap 20) | Roe x1 | unchanged; revisit the cap of 20 after the first live data |

### 6. Models (`tools/studio/BuildGear.luau`, `tools/studio/dryrun_gear.luau`)

Insert `"AmethystLure", "PhoenixEmber"` before `"StarlightRoe"` in `BAIT_ORDER` (the same order as `DisplayOrder`). Each design is 14 voxels plus `RootPart` = 15 parts, inside the 5-16 budget, SmoothPlastic/Neon only, no lights; both ran through `dryrun_gear` headlessly in the scratch copy [N]. I raised the sparkle size to 0.08 to match the existing Roe (the notes' 0.07 shrinks to about 0.03 studs at `BAIT_SCALE = 0.42`) [J].

```lua
-- A faceted amethyst gem (squared facets twisted 45 degrees, glowing from inside), raw shards at
-- its foot and a gold cap with an eyelet on top (Epic bait, any water).
function BAIT_DESIGNS.AmethystLure()
	local amethyst, facet, deep = rgb(178, 92, 255), rgb(214, 160, 255), rgb(112, 52, 180)
	local glowCore, spark = rgb(238, 196, 255), rgb(255, 255, 255)
	local gold, goldDark = rgb(236, 182, 72), rgb(176, 124, 40)
	local list = {
		{ "GemTip", 0.16, 0.16, 0.16, at(0, 0.08, 0, 0, 45, 0), deep },
		{ "GemLow", 0.34, 0.2, 0.34, at(0, 0.26, 0, 0, 45, 0), amethyst },
		{ "GemMid", 0.52, 0.3, 0.52, at(0, 0.51, 0), amethyst, { alpha = 0.3, shine = 0.25 } },
		{ "GemMidTwist", 0.52, 0.3, 0.52, at(0, 0.51, 0, 0, 45, 0), facet, { alpha = 0.3, shine = 0.25 } },
		{ "GlowCore", 0.24, 0.34, 0.24, at(0, 0.51, 0), glowCore, NEON },
		{ "GemUp", 0.36, 0.2, 0.36, at(0, 0.76, 0, 0, 45, 0), amethyst },
		{ "GemTop", 0.2, 0.14, 0.2, at(0, 0.93, 0), facet },
		{ "Cap", 0.3, 0.1, 0.3, at(0, 1.05, 0), gold },
		{ "Eyelet", 0.22, 0.2, 0.06, at(0, 1.2, 0), goldDark },
		{ "Shard", 0.12, 0.38, 0.12, at(0.3, 0.2, 0, 0, 0, -22), deep },
		{ "Shard", 0.12, 0.34, 0.12, at(-0.3, 0.18, 0, 0, 0, 24), deep },
		{ "Shard", 0.12, 0.3, 0.12, at(0, 0.17, -0.3, -22, 0, 0), amethyst },
		{ "Sparkle", 0.08, 0.08, 0.08, at(0.38, 0.85, 0.1), spark, NEON },
		{ "Sparkle", 0.08, 0.08, 0.08, at(-0.36, 0.7, -0.2), spark, NEON },
	}
	return list
end

-- A white-hot ember flame cupped by four gold talons, with two plumes (Legendary bait, any water).
function BAIT_DESIGNS.PhoenixEmber()
	local gold, goldDark = rgb(240, 184, 64), rgb(176, 120, 36)
	local ember, flame, hot, white = rgb(255, 150, 36), rgb(255, 112, 28), rgb(255, 206, 80), rgb(255, 244, 200)
	local plume, plumeTip = rgb(222, 70, 40), rgb(255, 190, 60)
	local list = {
		{ "Base", 0.7, 0.1, 0.7, at(0, 0.05, 0, 0, 45, 0), goldDark },
		{ "EmberCore", 0.44, 0.44, 0.44, at(0, 0.44, 0), ember, NEON },
		{ "FlameLow", 0.32, 0.26, 0.32, at(0, 0.76, 0, 0, 20, 0), flame, NEON },
		{ "FlameMid", 0.2, 0.26, 0.2, at(0, 0.98, 0, 0, 40, 0), hot, NEON },
		{ "FlameTip", 0.1, 0.22, 0.1, at(0, 1.18, 0), white, NEON },
		{ "Spark", 0.08, 0.08, 0.08, at(0.18, 1.1, 0.12), white, NEON },
	}
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local from, to = V(sx * 0.3, 0.08, sz * 0.3), V(sx * 0.2, 0.78, sz * 0.2)
			table.insert(list, { "Talon", 0.1, 0.1, (to - from).Magnitude, CFrame.lookAt((from + to) / 2, to), gold })
		end
	end
	for _, side in { -1, 1 } do
		table.insert(list, { "Plume", 0.06, 0.5, 0.2, at(side * 0.34, 0.95, 0, 0, 0, -side * 18), plume })
		table.insert(list, { "PlumeTip", 0.06, 0.16, 0.2, at(side * 0.42, 1.2, 0, 0, 0, -side * 18), plumeTip })
	end
	return list
end
```

Rarity colour logic (grey / green / blue / purple / orange / rose-magenta per the UI redesign deviation row) is the reason for the palettes: Amethyst reads Epic purple, Phoenix reads Legendary orange. The live Roe model uses blue-violet roe cubes (150,112,255), (112,140,255), (196,150,255), which sit next to Epic purple; recolouring them to rose-magenta, for example (255,110,190), (255,150,215), (214,120,255), with the gold star core unchanged, would separate the top tier visually (optional polish [J]). Bounds: Amethyst 0.85 x 1.30 x 0.78, Phoenix 0.99 x 1.29 x 0.99 studs (within 0.8-1.6) [N].

`tools/studio/dryrun_gear.luau`: change the hard-coded counts from 7 to 9 baits (the assert near lines 321-322, the label near 339; the later `#baitDefs` comparisons are dynamic). Run `BuildGear.luau` in Studio Edit mode through MCP `execute_luau` (or `python tools/studio/mcp_call.py execute_luau ...`); it replaces only models carrying `GeneratedBy = "BuildGear"`, then save the place so the MCP-built models persist.

### 7. Self-test additions (`tools/sim/economy.luau`)

Add cases to the existing "Catch odds disclosure" block (it hand-builds contexts and compares `GetCatchOddsReport` with `GetRarityOdds`): Phoenix Ember and Roe on Driftwood and on Chronos star 5, one of them in a Storm with `index = 0.5`, `social = 1.495`, `live = 5`, plus the Amethyst Lure. New assertions: odds sum to 100; every tier below `minRarity` is exactly 0; each floor bait's top-tier share is non-decreasing from Driftwood to Chronos and equal across rods once `luck >= 4`; the tilt cap holds (the ratio of adjacent upper tiers never exceeds `Creatures.Floor.TiltCap` times its no-tilt value); `floorTilt` requires `minRarity`; at every rod Roe's Mythic share exceeds Phoenix's, which exceeds Amethyst's; each bait is the maximiser of at least one tier; no description contains "odds"; Merchant `basePrice` equals the counter price where one exists; no crate entry has `minRarity` or rarity of Epic and above; every `DisplayOrder` id exists in `Defs` and vice versa; the per-hour Merchant supply computed from `Pool` (appearances x `bundle` x `maxBundles` x 4 / `#Pool`) stays at or under Amethyst 20, Phoenix 4 and Roe 1 per hour, which encodes the sim's safe zone.

### 8. Pacing sim extension (`tools/sim/longhorizon.luau`)

The shipped sim models no bait. The scratch version added options `eb`, `ebrate`, `ebprice`, `lb`, `roe`, `ebfrom`, `roestart`, `lbstart`, `ebstart`, `rewardat` (letters only: the argument parser accepts `%a+` names), per-second stock accrual, a bait-selection block after `result.casts += 1` (Roe, then Phoenix, then Amethyst, each when stock is at least 1), bait-aware `RollRarity` (`rarityMultipliers`, `minRarity`, `floorTilt`), `weightPower x weightPowerMult` and `minWeightRatio` in `RollWeightRatio`, bait-merged mutation affinity and unlock maps, per-run counters, a "Baits used per run" line and a "Mythic rod reached by 8 h / 10 h" line. Re-create it in the repo, keep the default (no bait) behaviour byte-identical so `--strict` is unchanged, and add the chosen supply to the strict targets as a scenario. The scratch copy is at `C:\Users\Admin\AppData\Local\Temp\claude\s\884814705842\scratchpad\work2\tools\sim\longhorizon.luau`; it may be cleared on reboot [U].

### 9. Verification plan

1. `rojo sourcemap default.project.json -o sourcemap.json`, then `luau-lsp analyze --sourcemap sourcemap.json --definitions <globalTypes.d.luau> --base-luaurc .luaurc --no-strict-dm-types src`, `selene src`, `stylua src tools`. None of these has been run on the new code [U].
2. `lune run tools/sim/economy.luau` (passed on the final config in scratch [R]), `lune run tools/sim/longhorizon.luau --strict`, then the extended scenarios of section 8: expect slot 8 at 2.1-2.2 h with Amethyst 10 + Phoenix 1.33 + Roe 0.33 per hour, and rerun with the reward changes of section 5 scripted in (`--rewardat`).
3. `lune run tools/studio/dryrun_gear.luau` (expect 9 baits), `dryrun.luau` and `dryrun_environment.luau`.
4. Studio Edit mode: run `BuildGear.luau`, screenshot each new bait through `ModelPreview` in the Baits tab, and save the place.
5. Playtest with `rojo serve` connected: require `[ReelItIn] Server ready` and no script errors. From the Client datamodel use `Net.Invoke` with real remotes, including bad input: `GetCatchOdds(biome, baitId)` for all nine baits in Freshwater, Saltwater and Thermal (locked before Tide 1 -> `BiomeLocked`; wrong-water bait -> `BaitMismatch`; unknown id and non-string arguments refused; one call per second); `BuyBait("PhoenixEmber", 1)` and `BuyBait("StarlightRoe", 1)` must return "The merchant doesn't sell that."; `BaitCrate(10)` repeatedly must never return a floor bait or Amethyst; `GetMerchantStock` shows `maxBundles` 2 / 2 / 1 on the matching rotations (use `SetClock` or wait), `BuyMerchantBait` above the cap is refused, and a rotation purchase is still capped after rejoining (set `Workspace.StudioSavesEnabled = true` for that run only with a throwaway account, then turn it off). With `GrantBait` and `Equip("Bait", id)`, cast ten times per floor bait and confirm the rarity in each Bite payload is at or above the floor, a failed reel does not refund the bait while a pre-bite cancel does, and `suggestedBait` never names a chase bait after a `BaitMismatch`.
6. Screenshots: the Baits tab, the Roe and Phoenix odds sheets (2-3 rows, no 0% rows), the Merchant card with the new `Stock n/2`, and each new bait dangling from the rod tip.
7. Smallest phone preset via the `rbx-device-simulator-lua` skill for the Baits tab and the odds sheet (nine baits now).

### 10. Documentation (`CLAUDE.md`, `docs/GDD.md`)

Add a "Chase baits" row to the GDD deviations table: GDD section 5 Roe (Mythic x4, minimum 1.5x weight) -> Roe is a Legendary floor with a capped luck tilt, weight power x1.5 on top of the 1.5x minimum, Void-Touched x2; new Amethyst Lure and Phoenix Ember; Merchant-only supply; reason and evidence from this report (cancellation finding; counter-price and crate sweeps; early-injection runs). Update the "Bait biome" row (Roe is no longer the only any-water bait) and the "Gacha / bait prices" row (the crate no longer holds Roe; Merchant pool of 12; per-entry caps; persisted purchase record). Add `minRarity`, `floorTilt` and `weightPowerMult` to the Config description, and a one-line `GrantBait` mention to the QA commands list.
