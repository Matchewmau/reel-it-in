# Catch-roll pipeline, bait definitions and current-odds baseline (Reel It In)

Scope: read-only study of `D:\CODE\reel-it-in` (src/, tools/sim/, docs/GDD.md, CLAUDE.md) to support retuning Starlight Roe ("Mythic bait") and adding an Epic bait and a Legend bait that work in all waters. No repo file was edited; no Studio MCP tool was used. All run output below comes from Lune scripts in the scratchpad (`C:\Users\Admin\AppData\Local\Temp\claude\s\884814705842\scratchpad\`: `odds_table.luau`, `verify_mc.luau`, `expected_value.luau`, `void_affinity.luau`, plus a copy of `tools/sim/loader.luau`), run with cwd = repo root so the loader reads the REAL `src/shared` modules.

Labels used throughout: **[read]** = taken from source text, with file:line. **[computed]** = produced by running the real modules under Lune (or an analytic formula checked against a 1,000,000-sample Monte Carlo of the real functions). **[hypothetical]** = a design I transformed by hand on top of real numbers; no such code exists today. Baseline sanity: `lune run tools/sim/economy.luau` passed on the untouched repo (281 ok checks, 0 FAIL, ~35 s; `git status` still clean afterwards).

---

## Q1. Full catch roll, step by step, with file:line

### Takeaway
One server function does the whole roll, in this order: cast validation -> bait spent -> `BuildRollContext` (luck/bait/weather composed into one number plus per-tier multipliers) -> rarity -> species (uniform among in-season species of that biome+tier) -> weight ratio (Colossal check first, else a skewed roll that the rod's Weight stat flattens; the bait can only clamp it from below) -> mutation (sequential rarest-first checks) -> reel difficulty from the species' tier. Every disclosure (GetCatchOdds, odds sheet) flows through the same `Creatures.GetRarityWeights`, which is the single choke point for rarity.

### Cited Findings
**Cast preconditions (bait is spent only after all of these pass)** [read] [FishingService.luau:450-551](D:/CODE/reel-it-in/src/server/Services/FishingService.luau):
1. L451 rate limit 0.75 s -> L454 profile loaded -> L459-468 an existing line or a stale Biting session -> L473-480 backpack full only blocks if every fish is locked -> L482-488 character alive.
2. L491-512 biome = the `FishingZones` part the player stands in (+6 stud pad, `getBiomeAt` L120-143); no zone but zones exist -> `NoZone` refusal (L495-504); no map at all -> the equipped bait's biome, else Freshwater (L505-512).
3. L516-523 **`isBiomeOpen` (Thermal needs Tide 1) is checked BEFORE any bait is touched**, so a locked-water cast never consumes bait.
4. L526-551 loadout: equipped bait must be owned (`profile.baits[id] > 0`); if `not Baits.IsCompatible(id, biome)` -> `BaitMismatch` refusal with `suggestBait` (L196-209) as the one-tap fix; else 1 unit is deducted (L546-549). Bare hook (luck 0.75) only when the equipped bait count is 0.

**Roll context** [read]
- [FishingService.luau:290-314](D:/CODE/reel-it-in/src/server/Services/FishingService.luau) `BuildRollContext(player, profile, _biome, baitDef)` (the `biome` argument is unused: "no modifier depends on the water today", L288). It gathers `RollFactors` (rodLuck, pondLuckBonus, indexLuckBonus, baitLuck, rarityMultipliers = the bait's own table by reference, socialLuck, liveLuck, pondRarePlusBonus, weatherRarePlusBonus) and calls `Creatures.ComposeRollContext`. Used by Cast (L554) and GetCatchOdds (L434), so the disclosure and the roll share one path.
- [Creatures.luau:546-556](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau) `ComposeRollContext`: `luck = rodLuck * (1 + pondLuckBonus + indexLuckBonus) * baitLuck * socialLuck * liveLuck`; `rarityMultipliers` passed through; `rarePlusBonus = pondRarePlusBonus + weatherRarePlusBonus`. Type `RarityRollContext` L34-38; `RollFactors` L532-542; `BaseRollContext = { luck = 1 }` L559.
- [FishingService.luau:555-556](D:/CODE/reel-it-in/src/server/Services/FishingService.luau): `weightPower = rodStats.weight * (1 + bonuses.weightBonus)`; `mutationBonus = (1 + rodStats.mutationBonus) * LiveConfigService.GetMutationMultiplier() - 1`.

**Rarity** [read]
- [Creatures.luau:487-502](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau) `GetRarityWeights`: `luck = max(ctx.luck, 0.1)`; per tier `w = dropWeight * luck^luckScaling` (L492) `* rarityMultipliers[tier]` if present (L493-495) `* (1 + rarePlusBonus)` for Rare+ (L496-498). `GetRarityOdds` (L505-516) divides by the total (so odds always sum to 1). `RollRarity` (L518-525) = `Weighted.PickIndex` over `Rarities.Order` weights, then `Rarities.Order[index]` (keeps the union type; [Weighted.luau:10-25](D:/CODE/reel-it-in/src/shared/Util/Weighted.luau)).
- Tier constants [Rarities.luau:68-202](D:/CODE/reel-it-in/src/shared/Config/Rarities.luau): dropWeight / luckScaling = Common 52 / 0, Uncommon 28 / 0.25, Rare 13 / 0.6, Epic 5 / 1, Legendary 1.7 / 1, Mythic 0.3 / 1 (sum 100). Rare+ = Rare, Epic, Legendary, Mythic. Gold bands 2-5 / 8-18 / 30-65 / 120-250 / 500-1200 / 2500-6000.

**Species** [read] [Creatures.luau:601-611](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau) `RollSpecies(rng, biome, rarity, now)`: uniform pick among `GetAvailablePool(biome, rarity, now)` (L471-479: species of that biome+tier for which `Seasons.IsInSeason(id, now)`); only if that pool is empty does it step down a tier (never happens: every biome has a resident species at every tier, asserted L449-459 and in economy.luau L1780-1793). FishingService passes `os.time()` (L561).
- Seasons [read] [Seasons.luau:47-64](D:/CODE/reel-it-in/src/shared/Config/Seasons.luau): only two rotating species, both 1 week in / 1 week out, offset one week apart, anchored 2026-01-03 14:00 UTC: **BrambleSturgeon (Freshwater Rare)** and **AuroraJelly (Saltwater Epic)**. Each shares its pool with a permanent species, so in season the tier splits 50/50, out of season 100% resident.
- Live-event `featuredSpecies` / `featuredBait` are display-only; nothing in the roll reads them ([LiveEvents.luau:39-40, 270-277](D:/CODE/reel-it-in/src/shared/Config/LiveEvents.luau); CLAUDE.md "Not built yet").
- Pools [computed, `Creatures.GetPool`]: Freshwater, Saltwater and Thermal each have the tiers Common..Mythic; Freshwater and Saltwater have 2 species per tier, Thermal exactly 1 per tier.

**Weight** [read] [Creatures.luau:42-55, 616-628](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau):
- `RollWeightRatio(rng, weightPower, minRatio)`: first `rng:NextNumber() < 0.015` (ColossalChance) -> returns `uniform(7.0, 12.0), true` **immediately, ignoring weightPower and minRatio**. Otherwise `exponent = 1.9 / max(weightPower, 0.25)`, `ratio = 0.75 + (6.0 - 0.75) * u^exponent`, then `ratio = max(ratio, minRatio)` if the bait gives one. So the rod's Weight stat only flattens the exponent (shifts the curve up, never beyond 6.0); the bait's `minWeightRatio` is a **hard clamp** (a point mass at the floor).
- Creature weight = `species.baseWeight * ratio` ([FishingService.luau:576](D:/CODE/reel-it-in/src/server/Services/FishingService.luau)). ModelScale = `ratio^0.65` (L639); income = `baseGold * ratio^1.5 * mutation multiplier` (L646-655); Appraiser price = `floor(income * 40)` ([PondConfig.luau:106,206-208](D:/CODE/reel-it-in/src/shared/Config/PondConfig.luau)).
- Perfect-reel bonus, applied later at `ReelFinish` ([FishingService.luau:740-758](D:/CODE/reel-it-in/src/server/Services/FishingService.luau), [ReelMastery.luau:28-43, 98-116](D:/CODE/reel-it-in/src/shared/Config/ReelMastery.luau)): +3% weight, +1% per combo step up to 4 steps (max +7%), halved with reel assist; `ApplyPerfectRatio` caps a non-Colossal at `max(ratio, 6.0)` and a Colossal at 12.0. A heavier base therefore has less Perfect headroom near 6.0.

**Mutation** [read]
- [FishingService.luau:563-569](D:/CODE/reel-it-in/src/server/Services/FishingService.luau): `Mutations.Roll(rng, { mutationBonus, isNight = WeatherService.IsNight(), weather, affinity = mergeAffinity(rod, bait), unlocked = mergeUnlocks(rod, bait) })`. `mergeAffinity` multiplies rod x bait per mutation id (L148-161); `mergeUnlocks` ORs them (L163-176).
- [Mutations.luau:179-215](D:/CODE/reel-it-in/src/shared/Config/Mutations.luau): `GetChance` = `baseChance * weatherMult * affinity * (1 + mutationBonus)`, clamped to 0.9 (`MaxChance`), where `weatherMult = Weather.Get(weather).mutationMultiplier` (Clear 1.0, Rain 1.5, Storm 2.5) for every condition except "Weather". Conditions: Always (Albino 8%, Golden 3%), Night (Bioluminescent 2.5% at night, or when unlocked), Weather (Storm-Charged: Rain 6%, Storm 15%, Clear 0; not scaled by weatherMult), Unlock (**Void-Touched 0.5%, 0 unless a rod or bait unlocks it**). `Roll` walks `RollOrder` = VoidTouched, StormCharged, Bioluminescent, Golden, Albino, taking the first success (so Void is checked first and never masked). Multipliers: Albino 1.5, Golden 2.5, Bioluminescent 4, Storm-Charged 6, Void 10.
- Night = clock >= 18.5 or < 5.5 of a 720 s day ([Weather.luau:45-48](D:/CODE/reel-it-in/src/shared/Config/Weather.luau)): 45.8% of time.

**Reel difficulty and reveal** [read] [FishingService.luau:582-601, 643-651](D:/CODE/reel-it-in/src/server/Services/FishingService.luau): the reel is built from the **species'** rarity (`Rarities.Info[species.rarity].reel`), and the `Bite` payload tells the client the species and rarity. Minimum reel time = `(1 - startProgress) / gainRate` [computed by hand from Rarities L68-202]: Common 2.17 s, Uncommon 2.50, Rare 2.95, Epic 3.42, Legendary 4.06, Mythic 4.62 (+0.5 s settle).

**After the catch** [read] [FishingService.luau:765-804](D:/CODE/reel-it-in/src/server/Services/FishingService.luau): `profile.stats.mythicsCaught` bumps on a Mythic species; `AutoSellOverflow`; `GameEvents.Fire("Catch", {rarity, biome, mutation, ratio, weight, colossal ...})`; **every Legendary or Mythic catch (and every Colossal) fires a server-wide `Announce`** (`Rarities.Info[...].announce`).

### Inferences
- Because rarity and species are rolled independently and species is uniform within a tier, any rarity change (floor, multiplier) needs no species-level change; the only seasonal effect is the in-tier split.
- Void-Touched is a pure gate (unlock) times a tiny base chance; nothing but `unlocksMutations` can ever turn it on, and `affinity` only helps if it is already unlocked.

### Gaps
- Roblox's real `Random` was not exercised (Lune shim uses `math.random`); distributions are the same by construction.
- `mergeAffinity` / `mergeUnlocks` are file-local in FishingService; my scripts replicate them (identical logic, L148-176).

---

## Q2. What `Baits.luau` defines, the full table, Starlight Roe, and "any water"

### Takeaway
A bait is a `BaitDef` of 11 fields; only luck, rarityMultipliers, mutationAffinity, unlocksMutations, minWeightRatio and biome change the roll. "Works in any water" is encoded by **omitting `biome`** (nil); the same encoding serves all three waters for new baits. There is no rarity-floor field today. Starlight Roe is a modest chase bait: x4 on Mythic only (0.30% -> ~1.19% on a starter rod), a hard weight clamp at 1.5 and the Void unlock.

### Cited Findings
**Field reference** [read] [Baits.luau:12-25](D:/CODE/reel-it-in/src/shared/Config/Baits.luau) (type) and consumers:

| Field | Meaning / units | Consumed by |
|---|---|---|
| `id` | key into `Baits.Defs`; also the key in `profile.baits`, `Assets.Baits.<id>`, quest/daily/index/referral rewards. Never rename (saved stacks reference it). | everywhere |
| `name`, `description` | display text. economy.luau L1795-1807 fails the build if any bait/rod description contains the substring "odds" (decision D2: prose uses multipliers, percentages live in the pop-up). | UI |
| `rarity` | the bait's own tier: row colour (`Rarities.Get(def.rarity).color`), `Rarities.RefundsLostFishBait` (refund only if bait rarity <= Common; [Rarities.luau:63,225-227](D:/CODE/reel-it-in/src/shared/Config/Rarities.luau)), `suggestBait` ordering ([FishingService.luau:181-193](D:/CODE/reel-it-in/src/server/Services/FishingService.luau)), crate reveal, ModelPreview fallback tint | |
| `biome: Biome?` | nil = any water. `Baits.IsCompatible(id, biome)` = `def.biome == nil or def.biome == biome` ([Baits.luau:175-178](D:/CODE/reel-it-in/src/shared/Config/Baits.luau)). Cast refuses a mismatch (FishingService L533-543). | FishingService, HUD pill ("All Waters" when nil, [HUDController.luau:841-847](D:/CODE/reel-it-in/src/client/Controllers/HUDController.luau)), `catchOddsBiome` (L862-890), `GoalTracker.FishingBiome` (nil -> "Freshwater"), `MutationIndex.sourcesFor` |
| `luck` | multiplier folded into `ctx.luck` (L548-552); bare hook uses `Baits.NoBaitLuck = 0.75` | ComposeRollContext |
| `rarityMultipliers` | per-tier multiplier on the tier weight, after luck scaling, before the Rare+ bonus ([Creatures.luau:493-495](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau)) | GetRarityWeights, `describeModifiers` (prints "Epic x2" etc.), `MutationIndex.GetConditions` "Best:" line (L446-460) |
| `mutationAffinity` | per-mutation chance multiplier, multiplied with the rod's | Mutations.GetChance via mergeAffinity |
| `unlocksMutations` | ORed with the rod's; makes Unlock/Night mutations possible | mergeUnlocks; `MutationIndex.GetCellHint` (L376-411) lists the names |
| `minWeightRatio` | hard clamp `max(ratio, m)` on a non-Colossal weight roll | `RollWeightRatio` via FishingService L562 |
| `price` | Gold per bundle at the counter; nil = not sold at the counter (`handleBuyBait` "The merchant doesn't sell that.", [GachaService.luau:247-250](D:/CODE/reel-it-in/src/server/Services/GachaService.luau)) | GachaService, HUD buy button |
| `bundle` | units added per counter purchase / merchant bundle | GachaService |

Other tables in the file [read]: `Baits.DisplayOrder` (L121-129: **required for a bait to appear in the HUD Baits tab, in `suggestBait`, and in the MutationIndex hint text, all of which iterate it**), `Baits.Starter = { Earthworm = 25, KrillPaste = 25 }`, `DefaultEquipped = "Earthworm"`, `NoBaitLuck = 0.75`, `Baits.Crate` (cost 20,000; entries are `{baitId, amount, weight}` with weight as percent), `Baits.Merchant` (15-minute rotation, 20% off, max 3 bundles per player per rotation, `Pool` of `{baitId, basePrice}`; the rotation is `pool[(os.time() // 900) % #pool + 1]` in [GachaService.luau:262-267](D:/CODE/reel-it-in/src/server/Services/GachaService.luau), so **adding a pool entry re-maps every rotation slot**). economy.luau L665-682 asserts every pool bait exists and that its base price equals the counter price where one exists.

**Full current bait table** [read] [Baits.luau:35-119](D:/CODE/reel-it-in/src/shared/Config/Baits.luau):

| id | rarity | biome | luck | rarityMultipliers | mutationAffinity | unlocksMutations | minWeightRatio | price / bundle |
|---|---|---|---|---|---|---|---|---|
| Earthworm | Common | Freshwater | 1 | none | none | none | none | 50 / 10 |
| KrillPaste | Common | Saltwater | 1 | none | none | none | none | 50 / 10 |
| VentShrimp | Common | Thermal | 1 | none | none | none | none | 50 / 10 |
| GlowingFirefly | Rare | Freshwater | 1 | Epic 2, Legendary 2 | none | none | none | 15,000 / 5 |
| SquidInkCapsule | Rare | Saltwater | 1 | none | Bioluminescent 2 | Bioluminescent | none | 15,000 / 5 |
| MineralGeode | Rare | Thermal | 1 | none | Golden 2 | none | **1.25** | 15,000 / 5 |
| **StarlightRoe** | **Mythic** | **nil (any water)** | **1** | **Mythic 4** | none | **VoidTouched** | **1.5** | **nil (no counter price)** / 1 |

Starlight Roe, how it is obtained [read]: Bait Crate 2% weight for x1 (crate 20,000 Gold -> expected 1,000,000 Gold per Roe via crate); Merchant featured deal (base 50,000, sale 40,000, 1 per bundle; one rotation in three; max 3 per player per 15 min) [Baits.luau:153-165]; Fish Index milestones DiscoverHalf x3, DiscoverMost x3, CompleteAll x5 [IndexRewards.luau:124,137,179]; Daily ladder day 6 x1 per week [DailyRewards.luau:70]; guide quest ExpandPond x1 [Quests.luau:110]; daily quest DailyEarn x1 [Quests.luau:196]; Friend Referral inviter x1 per referral, lifetime cap 20 [Social.luau:97-98]. Text that names it: HUDController L1072, HubNpcController L157, GuideModal L58 and L88, FishingVisualController fallback colour L107, LiveEvents example calendar L115, Rarities.luau comment L57, GDD L111, CLAUDE.md deviation rows (bait biome, Bioluminescent/Void unlocks, lost fish, co-play).

GDD wording for the bait [read] [GDD.md:105-111](D:/CODE/reel-it-in/docs/GDD.md): "Starlight Roe (Mythic): 4x Mythic creature odds + guaranteed minimum 1.5x Weight roll." (Void unlock is a CLAUDE.md deviation: "Starlight Roe and Chronos unlock Void-Touched".)

**Encoding the new baits' water** [read/inference]: for "works in Freshwater, Saltwater and Thermal" simply omit `biome` (exactly how Roe works); `IsCompatible` returns true for every `Biome` including Thermal, and `FishingService` has no per-bait biome list anywhere. If a future restriction is needed (e.g. two of three waters) it would need a new field; today the type is a single `Biome?`.

### Inferences
- Bait data is read by name in ~15 places; a new bait is a data row plus the consumer checklist in Q5 (DisplayOrder, bait model, text, tests).
- `isBetterSuggestion` ranks a biome-specific bait over any-water, then **higher bait rarity first**: with only any-water baits owned, the one-tap "Equip X and cast" fix would pick the most valuable one (Legend/Mythic baits) rather than the cheapest. See Q6.

### Gaps
- Types for Merchant/crate entries accept any string baitId (no compile-time link to `Defs`), so a typo is only caught by economy.luau checks.

---

## Q3. How rod stats and luck sources enter the roll, and the caps

### Takeaway
Total luck is a **product** of independent sources (no overall cap). The only hard ceilings are on individual sources: live-event Luck (0.25-5x effective), Index Luck (+50% additive), friends+party (+30%). Luck bends tiers via `luck^luckScaling` (0 Common, 0.25 Uncommon, 0.6 Rare, 1 for Epic, Legendary and Mythic). Rod Weight only flattens the weight exponent; rod Mutation % is a relative boost to every mutation chance; rod affinity/unlock add per-mutation effects.

### Cited Findings
**Rod stats** [read] [Rods.luau:43-114, 118-123, 262-272](D:/CODE/reel-it-in/src/shared/Config/Rods.luau):

| rod | luck | weight | mutation | bar | hookSpeed | affinity / unlock |
|---|---|---|---|---|---|---|
| DriftwoodRod (Common, starter) | 1.0 | 1.0 | 0 | 0 | 1 | none |
| CoralCaster | 1.2 | 1.1 | 0.02 | 0.10 | 1 | none |
| TidebreakerRod | 1.5 | 1.25 | 0.05 | 0.22 | 1 | none |
| GildedHarpoon | 2.0 | 1.4 | 0.10 | 0.30 | 1 | Golden x2 |
| AbyssalTrident | 3.0 | 1.75 | 0.18 | 0.42 | 0.85 | Bioluminescent x2, unlocks Bioluminescent |
| ChronosSovereignRod (Mythic) | 5.0 | 2.2 | 0.30 | 0.55 | 0.4 | unlocks **VoidTouched** |

Stars: `luck = def.luck * (1 + 0.08 * (stars - 1))`, `weight = def.weight * (1 + 0.04 * (stars - 1))` (max 5 stars: x1.32 / x1.16); mutationBonus, barSizeBonus, hookSpeed do not change with stars.

**Luck formula** [read]:

```
rodLuck   = def.luck * (1 + 0.08*(stars-1))                         Rods.GetStats
ctx.luck  = rodLuck * (1 + pondLuckBonus + indexLuckBonus)
                    * baitLuck * socialLuck * liveLuck              Creatures.ComposeRollContext L548-552
w[tier]   = dropWeight * max(ctx.luck,0.1)^luckScaling
                       * baitRarityMult[tier]                       (L493-495)
                       * (1 + rarePlusBonus)  for tier >= Rare      (L496-498)
odds      = w / sum(w)
```

| Source | Value / range | Where |
|---|---|---|
| pondLuckBonus (additive) | Dragon's Hoard slotted +0.25 (also +0.10 weightBonus); Blessing +0.15 for 300 s | [PondConfig.luau:125-130, 163-169, 276-287](D:/CODE/reel-it-in/src/shared/Config/PondConfig.luau), [PondService.luau:205-216](D:/CODE/reel-it-in/src/server/Services/PondService.luau) |
| indexLuckBonus (additive) | milestones max +0.25 plus Mutation-Index grid max +0.24, `clamp(.., 0, 0.5)` (`PermanentLuckCap`) | [IndexService.luau:56-62](D:/CODE/reel-it-in/src/server/Services/IndexService.luau), [MutationIndex.luau:99-108, 290-292](D:/CODE/reel-it-in/src/shared/Config/MutationIndex.luau) |
| baitLuck | bait.luck (all current baits 1) or 0.75 bare hook | FishingService L306 |
| socialLuck | `(1 + min(30, 5*friends + 5*partyMembers)/100) * (1.15 while ride-along (60 s))` -> max 1.495 | [SocialBonusService.luau:138-144](D:/CODE/reel-it-in/src/server/Services/SocialBonusService.luau), [Social.luau:27-55](D:/CODE/reel-it-in/src/shared/Config/Social.luau) |
| liveLuck | `clamp(configBase(0.25-10) * eventMult(1-3), 0.25, 5)` | [LiveEvents.luau:73-82, 479-485](D:/CODE/reel-it-in/src/shared/Config/LiveEvents.luau), [LiveConfigService.luau:169](D:/CODE/reel-it-in/src/server/Services/LiveConfigService.luau) |
| rarePlusBonus (additive, Rare+ tiers only) | pond Lure Light +0.12; weather Rain +0.12, Storm +0.35 | [Weather.luau:77-168](D:/CODE/reel-it-in/src/shared/Config/Weather.luau) |
| Tide/prestige | **no Luck upgrade** (income, sell, offline, reel zone only) | [Prestige.luau:98](D:/CODE/reel-it-in/src/shared/Config/Prestige.luau) |

The "5x effective cap" is `LiveEvents.EffectiveMax = 5` and applies **only to the live-config multiplier**; the composed `ctx.luck` has no cap. The "5x luck" in CLAUDE.md's Luck deviation row is the sim's test point (Mythic ~0.94%, Legendary ~5.2% at luck 5, from economy.luau section 1, [computed] in the baseline run).

Weight: `weightPower = rodStats.weight * (1 + pond weightBonus)` (L555); only Dragon's Hoard adds a pond weight bonus (+0.10). Mutation: `mutationBonus = (1 + rod.mutationBonus) * liveMutation - 1` (live clamp 0.25-5).

[computed] Stress case, Chronos ★5 (luck 6.6) + full Index +0.5 + Dragon's Hoard +0.25 + social 1.495 + live x5 + Storm + Lure Light: `ctx.luck = 86.3`; rarity odds with Earthworm-like bait: Common 3.99 / Unc 6.55 / Rare 21.28 / Epic 48.70 / Legendary 16.56 / Mythic 2.92 (%); with Roe (Mythic x4): Mythic 10.75%, Epic 44.77%, Legendary 15.22%. So luck stacking mostly drains Common-Rare into Epic; it never produces a Mythic-dominant table because Epic+ tiers share luckScaling 1.

### Inferences
- **Key structural fact for any rarity floor at Epic or above**: Epic, Legendary and Mythic all have luckScaling = 1 and the Rare+ bonus applies to all three equally. If tiers below a floor are zeroed and the rest renormalised, `luck^1`, `(1 + rarePlus)` and every other luck source **cancel exactly** in the split among the surviving tiers. [computed] Epic floor: Epic 71.43 / Legendary 24.29 / Mythic 4.29 for the starter rod AND for Chronos (identical to 4 d.p.), also identical in Clear and Storm. Legendary floor: 85.00 / 15.00 for every rod. Only bait `rarityMultipliers` survive.
- Therefore "accounts for the equipped rod" cannot come from rarity under a plain renormalised floor; it must come from weight, mutation, or a deliberate tilt (Q5).

### Gaps
- Fractional rod star state in the profile is `rodState.stars` only; I did not trace how stars/shards are granted (irrelevant to the roll).

---

## Q4. COMPUTED baseline of current odds, mutations and weights (6 rods x bare hook / Starlight Roe / best non-Mythic bait)

### Takeaway
Current Roe is weak: on a starter rod it takes Mythic from 0.30% (Earthworm-like) to 1.19% and Epic+ from 7.00% to only 7.83%; Glowing Firefly beats Roe at Epic+ and Legendary+ at every rod. Roe's Void unlock is worth 0.50% Void chance on a starter rod and **nothing** on a Chronos (which already unlocks Void; 0.65% either way). Roe's 1.5x weight clamp lifts the mean ratio by +6.5% on a starter rod but +1.0% on a Chronos.

### Cited Findings
**Method [computed]**: contexts built with the real `Creatures.ComposeRollContext` and `Rods.GetStats`; rarity odds from the real `Creatures.GetRarityOdds`; mutation outcomes exactly from the real `Mutations.GetChance` plus the sequential-roll product; weight statistics analytic and cross-checked by 1,000,000 draws of the real `RollWeightRatio`, `Mutations.Roll` and `RollRarity` (agreement within MC noise; e.g. starter no-floor mean 2.664 analytic vs 2.663 MC, median 2.198 vs 2.197, clump at 1.5 35.4% vs 35.3%). Conditions: star 1, Clear weather, daytime, no pond aura, no Index, no friends, no live event, species split ignored.

"Best current non-Mythic bait" depends on water: for rarity it is **Glowing Firefly (Freshwater only)**; Saltwater and Thermal have **no non-Mythic bait that changes rarity** (Squid Ink = Bioluminescent x2; Mineral Geode = Golden x2 and weight clamp 1.25; the Commons are plain luck 1). I include Earthworm-like (luck 1, no multipliers) as a control: it is the true "no bait effect" row, since bare hook is x0.75 luck.

**A. Rarity odds, % (Clear)**

| Rod | Bait | Common | Unc | Rare | Epic | Legend | Mythic | Epic+ | Leg+ |
|---|---|---|---|---|---|---|---|---|---|
| Driftwood | bare hook (luck 0.75) | 55.17 | 27.65 | 11.61 | 3.98 | 1.35 | 0.239 | 5.57 | 1.59 |
| Driftwood | Earthworm (control) | 52.00 | 28.00 | 13.00 | 5.00 | 1.70 | 0.300 | 7.00 | 2.00 |
| Driftwood | Glowing Firefly | 48.73 | 26.24 | 12.18 | 9.37 | 3.19 | 0.281 | 12.84 | 3.47 |
| Driftwood | **Starlight Roe** | 51.54 | 27.75 | 12.88 | 4.96 | 1.68 | 1.189 | 7.83 | 2.87 |
| CoralCaster | bare | 53.18 | 27.89 | 12.48 | 4.60 | 1.56 | 0.276 | 6.44 | 1.84 |
| CoralCaster | Earthworm | 49.90 | 28.12 | 13.92 | 5.76 | 1.96 | 0.345 | 8.06 | 2.30 |
| CoralCaster | Firefly | 46.33 | 26.11 | 12.92 | 10.69 | 3.63 | 0.321 | 14.65 | 3.96 |
| CoralCaster | **Roe** | 49.39 | 27.83 | 13.77 | 5.70 | 1.94 | 1.368 | 9.00 | 3.31 |
| Tidebreaker | bare | 50.65 | 28.09 | 13.59 | 5.48 | 1.86 | 0.329 | 7.67 | 2.19 |
| Tidebreaker | Earthworm | 47.24 | 28.15 | 15.06 | 6.81 | 2.32 | 0.409 | 9.54 | 2.73 |
| Tidebreaker | Firefly | 43.29 | 25.80 | 13.80 | 12.49 | 4.25 | 0.375 | 17.11 | 4.62 |
| Tidebreaker | **Roe** | 46.67 | 27.81 | 14.88 | 6.73 | 2.29 | 1.616 | 10.64 | 3.90 |
| GildedHarpoon | bare | 47.24 | 28.15 | 15.06 | 6.81 | 2.32 | 0.409 | 9.54 | 2.73 |
| GildedHarpoon | Earthworm | 43.70 | 27.98 | 16.56 | 8.40 | 2.86 | 0.504 | 11.76 | 3.36 |
| GildedHarpoon | Firefly | 39.27 | 25.15 | 14.88 | 15.11 | 5.14 | 0.453 | 20.69 | 5.59 |
| GildedHarpoon | **Roe** | 43.05 | 27.56 | 16.31 | 8.28 | 2.81 | 1.987 | 13.08 | 4.80 |
| AbyssalTrident | bare | 42.21 | 27.84 | 17.17 | 9.13 | 3.10 | 0.548 | 12.79 | 3.65 |
| AbyssalTrident | Earthworm | 38.52 | 27.30 | 18.62 | 11.11 | 3.78 | 0.667 | 15.56 | 4.45 |
| AbyssalTrident | Firefly | 33.53 | 23.76 | 16.21 | 19.34 | 6.58 | 0.580 | 26.50 | 7.16 |
| AbyssalTrident | **Roe** | 37.77 | 26.76 | 18.25 | 10.89 | 3.70 | 2.615 | 17.21 | 6.32 |
| ChronosSovereign | bare | 35.63 | 26.70 | 19.69 | 12.85 | 4.37 | 0.771 | 17.99 | 5.14 |
| ChronosSovereign | Earthworm | 31.90 | 25.68 | 20.95 | 15.34 | 5.21 | 0.920 | 21.47 | 6.13 |
| ChronosSovereign | Firefly | 26.46 | 21.31 | 17.38 | 25.44 | 8.65 | 0.763 | 34.86 | 9.41 |
| ChronosSovereign | **Roe** | 31.04 | 24.99 | 20.38 | 14.92 | 5.07 | 3.582 | 23.58 | 8.66 |

Other cuts [computed]: ★5 rods (Chronos ★5, luck 6.6): Roe Mythic 4.183%, Epic+ 27.54%; Firefly Epic+ 39.72%. Storm weather (+35% Rare+): starter + Roe Mythic 1.497%; Chronos + Roe Mythic 4.191%, Epic+ 29.4%. (Full ★5 and Storm rows are in `odds_out.txt`.)

**B. Mutation outcome probabilities, % (star 1, Clear, day)** (exact; Void/Storm/Bio rows are 0 where unavailable)

| Rod | Bait | Void | Storm-Ch | Biolum | Golden | Albino | Normal |
|---|---|---|---|---|---|---|---|
| Driftwood | bare / Earthworm / Firefly | 0 | 0 | 0 | 3.000 | 7.760 | 89.240 |
| Driftwood | **Roe** | **0.500** | 0 | 0 | 2.985 | 7.721 | 88.794 |
| CoralCaster | bare / Roe | 0 / **0.510** | 0 | 0 | 3.060 / 3.044 | 7.910 / 7.870 | 89.030 / 88.576 |
| Tidebreaker | bare / Roe | 0 / **0.525** | 0 | 0 | 3.150 / 3.133 | 8.135 / 8.093 | 88.715 / 88.249 |
| GildedHarpoon | bare / Roe | 0 / **0.550** | 0 | 0 | 6.600 / 6.564 | 8.219 / 8.174 | 85.181 / 84.712 |
| AbyssalTrident | bare / Roe | 0 / **0.590** | 0 | 5.900 / 5.865 | 3.331 / 3.311 | 8.569 / 8.518 | 82.200 / 81.715 |
| ChronosSovereign | bare, Earthworm, Firefly **and Roe (identical)** | **0.650** | 0 | 0 | 3.875 | 9.929 | 85.546 |

Void-Touched raw chance = `0.005 * weatherMult * affinity * (1 + mutationBonus)`: starter Roe 0.50%; Trident 0.59%; Chronos 0.65% with or without Roe (Chronos already unlocks it; Roe contributes nothing for Chronos owners). Storm multiplies it x2.5, Rain x1.5 (Storm + night, starter + Roe: Void 1.250%, Storm-Charged 14.812%, Biolum 5.246%, Golden 5.902%, Albino 14.558%, Normal 58.232%; Chronos Storm + night: Void 1.625%, Storm-Ch 19.183%, Biolum 6.434%, Golden 7.094%, Albino 17.073%, Normal 48.591%). Void with a hypothetical Void **affinity** k on the bait [computed, `void_affinity.luau`], Clear / Rain / Storm:

| Rod | k=1 | k=2 | k=3 | k=5 |
|---|---|---|---|---|
| Driftwood | 0.50 / 0.75 / 1.25 | 1.00 / 1.50 / 2.50 | 1.50 / 2.25 / 3.75 | 2.50 / 3.75 / 6.25 |
| Chronos | 0.65 / 0.975 / 1.625 | 1.30 / 1.95 / 3.25 | 1.95 / 2.925 / 4.875 | 3.25 / 4.875 / 8.125 |

Other premium baits [computed]: Squid Ink on a starter rod: Bioluminescent 5.000% day or night; Mineral Geode: Golden 6.000% (x2).

**C. Weight multiplier (rolled weight / species base weight), star 1** [computed, analytic and MC-verified]; Colossal 1.5% at mean 9.5 is included; "clump" = share of catches sitting exactly on the bait's floor.

| Rod | weightPower | exponent | no bait: mean / median / E[r^1.5] | Roe floor 1.5: mean / median / clump / E[r^1.5] | Geode floor 1.25: mean / clump |
|---|---|---|---|---|---|
| Driftwood | 1.0 | 1.900 | 2.664 / 2.198 / 5.036 | 2.838 / 2.198 / 35.4% / 5.321 | 2.758 / 28.6% |
| CoralCaster | 1.1 | 1.727 | 2.777 / 2.378 / 5.307 | 2.929 / 2.378 / 31.9% / 5.556 | 2.857 / 25.2% |
| Tidebreaker | 1.25 | 1.520 | 2.933 / 2.623 / 5.685 | 3.057 / 2.623 / 27.4% / 5.889 | 2.997 / 21.0% |
| GildedHarpoon | 1.4 | 1.357 | 3.075 / 2.842 / 6.034 | 3.177 / 2.842 / 23.5% / 6.202 | 3.125 / 17.4% |
| AbyssalTrident | 1.75 | 1.086 | 3.361 / 3.265 / 6.752 | 3.425 / 3.265 / 16.4% / 6.859 | 3.390 / 11.3% |
| ChronosSovereign | 2.2 | 0.864 | 3.656 / 3.673 / 7.517 | 3.692 / 3.673 / 10.3% / 7.578 | 3.671 / 6.5% |

The Roe clamp never moves the median (median is above 1.5 for every rod); it lifts the mean by +0.17 on a starter rod and +0.04 on a Chronos. E[r^1.5] is the income factor (income scales with ratio^1.5).

**C2. Ways to raise the "base weight" and what each does** [computed]:

| Rod | base mean/med | Hard clamp m=1.5 (today): mean/med/clump | Remap lower bound to 1.5 (`ratio = m + (6-m)*u^e`): mean/med | Hard m=2.0 | Remap 2.0 | weightPower x1.5: mean/med | x2.0 |
|---|---|---|---|---|---|---|---|
| Driftwood | 2.664 / 2.198 | 2.838 / 2.198 / 35.4% | 3.148 / 2.741 | 3.043 / 2.198 / 46.3% | 3.471 / 3.103 | 3.163 / 2.974 | 3.533 / 3.507 |
| Tidebreaker | 2.933 / 2.623 | 3.057 / 2.623 / 27.4% | 3.379 / 3.106 | 3.222 / 2.623 / 38.3% | 3.676 / 3.427 | 3.450 / 3.391 | 3.819 / 3.886 |
| Chronos | 3.656 / 3.673 | 3.692 / 3.673 / 10.3% | 3.998 / 4.006 | 3.764 / 3.673 / 18.7% | 4.227 / 4.227 | 4.163 / 4.303 | 4.493 / 4.667 |

(E[r^1.5] for the same cells: Driftwood remap 1.5 = 6.069, power x1.5 = 6.252; Chronos remap 1.5 = 8.376, power x1.5 = 8.892. See `odds_out.txt`.)

**D. [hypothetical] floor designs on top of the real tier weights**

| Floor | mode | bait multipliers | Epic | Legendary | Mythic (any rod) |
|---|---|---|---|---|---|
| Epic+ | renormalise | none | 71.43 | 24.29 | 4.29 |
| Epic+ | renormalise | Roe's Mythic x4 kept | 63.29 | 21.52 | 15.19 |
| Epic+ | promote (clamp up) | none, starter / Chronos | 98.00 / 93.87 | 1.70 / 5.21 | 0.30 / 0.92 |
| Legendary+ | renormalise | none | 0 | 85.00 | 15.00 |
| Legendary+ | renormalise | Roe's Mythic x4 kept | 0 | 58.62 | **41.38** |
| Legendary+ | promote | none, starter / Chronos | 0 | 99.70 / 99.08 | 0.30 / 0.92 |
| Legendary+ | promote | Roe's Mythic x4, starter / Chronos | 0 | 98.81 / 96.42 | 1.19 / 3.58 |

("Promote" = roll normally, then any tier below the floor becomes the floor tier; the upper tiers keep their luck-scaled weights, so rod luck still moves the Mythic share. Renormalise gives the rod no say, as shown.) If the Mythic share inside a Legendary floor is to depend on the rod, a tilt such as `Mythic share = 0.3*L^t / (1.7 + 0.3*L^t)` (L = total luck, t = extra exponent on tiers above the floor) gives, by hand: t=0.5: L=1 15.0%, L=1.5 17.8%, L=3 23.4%, L=5 28.3%, L=6.6 31.2%; t=0.25: L=5 20.9%, L=6.6 22.1% [hand-computed, not run].

**E. Soft Epic-bait candidates (x k on Rare, Epic, Legendary and Mythic together)** [computed], Clear: k=2 starter: Rare 21.67 / Epic 8.33 / Legendary 2.83 / Mythic 0.50, Chronos Epic 21.54 / Legendary 7.32 / Mythic 1.29; k=3 starter Epic 10.71 / Legendary 3.64, Chronos Epic 24.89 / Legendary 8.46; k=4 starter Rare 32.50 / Epic 12.50 / Legendary 4.25 / Mythic 0.75, Chronos Epic 26.99 / Legendary 9.18 / Mythic 1.62; k=6 starter Rare 39.00 / Epic 15.00 / Legendary 5.10, Chronos Epic 29.48 / Legendary 10.02. Multipliers are multiplicative with luck, so rods help a soft bait automatically.

**F. Economic scale of a catch (the economy risk of any floor)** [computed, `expected_value.luau`]: `E[Appraiser sell value per catch] = 40 * E[baseGold by tier, uniform over a biome's species] * E[ratio^1.5] * E[mutation multiplier]` (Freshwater, Clear/day, star 1; Tide and aura bonuses ignored; slot costs 75k / 375k / 3.42M / 32.5M / 257M for slots 4-8):

| Design | Starter rod: E[Gold/s per catch] / E[sell] | Chronos: E[Gold/s per catch] / E[sell] |
|---|---|---|
| Earthworm-like (no effect) | 200 / 8.0k | 838 / 33.5k |
| current Roe (Mythic x4, clamp 1.5) | 368 / 14.7k | 1,487 / 59.5k |
| soft x3 on Rare+ [hyp.] | 392 / 15.7k | 1,324 / 52.9k |
| Epic floor, renormalise, no mult [hyp.] | 2,156 / 86k | 3,463 / 139k |
| Legendary floor, renormalise, no mult [hyp.] | 5,772 / 231k | 9,271 / 371k |
| Legendary floor + Mythic x4 kept [hyp.] | 9,083 / 363k | 14,013 / 561k |

(Saltwater is ~1.2x, Thermal ~1.4x of these; Legendary floor + remap 1.5 weight on a starter rod: 10,945 Gold/s, 438k sell in Freshwater.) For context the Merchant sells Roe at 40,000 Gold: a current Roe catch is worth less than its price at the Appraiser, a Legendary-floor catch would be worth 6-9x the price.

### Inferences
- Roe today is a Mythic lottery ticket with a small side effect; it does not make Epic/Legendary more likely and it is **dominated by Glowing Firefly for everything below Mythic**. Any retune that forces Legendary+ moves Epic+ from ~8% to 100%.
- Roe's "Void whisper" and "weight clamp" are near-inert for the top rods (Chronos), the players most likely to hold many Roe. If the retune should matter for them, it needs a Void **affinity** and a weight mechanism that scales (power multiplier or remapped lower bound), not a clamp.
- A rarity floor is an economy change of one to two orders of magnitude per cast (tier F). The prices and supply of Roe (crate ~1M Gold per Roe expected, Merchant 40k, ~11 from the Index, plus quest/daily/referral grants) were set for a 4x-Mythic bait.

### Gaps
- `longhorizon.luau`, `prestige.luau` and `social.luau` roll with **no bait** (header of longhorizon L33-37), so pacing targets (slot 8 median >= 2 h, Mythic rod >= 8 h) say nothing about bait strength; a floor bait needs its own sim before shipping.
- Tier F averages species uniformly per tier and ignores seasons, Perfect bonus, reel failures, auras, Tide upgrades and live Gold multipliers; it is for order of magnitude only.
- Not run in a live Studio playtest (forbidden); numbers come from the offline modules.

---

## Q5. Where a rarity floor and a base-weight boost belong; consumers that must stay consistent

### Takeaway
**Floor:** add an optional `minRarity: Rarity?` to `BaitDef`, carry it through `RollFactors` -> `ComposeRollContext` -> `RarityRollContext`, and apply it inside `Creatures.GetRarityWeights` by setting the weight of every tier below the floor to 0 (zero-and-renormalise). That one function feeds `RollRarity`, `GetRarityOdds`, `GetCatchOddsReport`, GetCatchOdds and the sheet, so roll and disclosure cannot drift and odds still sum to 100. Decide consciously about rod-relevance (luck cancels) and economy (tier F) before choosing renormalise vs promote. **Weight:** keep `minWeightRatio` as the guarantee, but give the retuned bait either `weightPowerMult` (multiplied into `weightPower` at FishingService L555) or a remapped lower bound inside `RollWeightRatio`; both avoid the 35% clump.

### Cited Findings
**Recommended floor implementation (zero-and-renormalise at the weights)** [recommendation, checked against code]:
- Why this place: `GetRarityWeights` (Creatures.luau L487-502) is the only producer of tier weights; `GetRarityOdds` (L505-516), `RollRarity` (L518-525) and `GetCatchOddsReport` (L581-595) all call it. economy.luau L1719-1749 asserts `report.odds == GetRarityOdds * 100` with `==` and that odds and base odds sum to 100; both stay true because normalisation happens after the floor. `baseOdds` uses `BaseRollContext` (no floor) and stays the honest "Base" column.
- Threading: `BaitDef.minRarity` -> `RollFactors.minRarity` (type L532-542) -> `ComposeRollContext` return (L546-556) -> `RarityRollContext.minRarity` (L34-38) -> `GetRarityWeights`. `BuildRollContext` (FishingService L302-312) adds `minRarity = if baitDef then baitDef.minRarity else nil`.
- Keep the bait's `rarityMultipliers` table passed **by reference**: economy.luau L1716-1717 checks `ctx.rarityMultipliers == bait.rarityMultipliers` by identity.
- Inside the function guard `total > 0` (a floor above every positive weight would make `Weighted.PickIndex` assert, L15).
- Compared alternatives [computed, table D]: **renormalise** = exact guarantee, trivial disclosure, but (a) rod/bait/social/live luck and weather cancel for floors at Epic or above (all luckScaling 1), and (b) the Mythic share jumps to 4.3% (Epic floor) or 15% (Legendary floor), 41% if Roe's x4 is kept. **Promote** = also an exact guarantee, keeps rod luck relevant to the Mythic share (0.30% -> 0.92% starter -> Chronos), and keeps the economy 2-3x lower, but the floor tier takes ~98-99% of casts and disclosure needs a second step. A **tilt** (extra luck exponent for tiers above the floor) restores rod-sensitivity inside a renormalised floor. Per-cast **re-roll N times** is rejected: it is not exact, and the disclosed odds would need a closed form.
- Recommendation: renormalise at the weights for the Legend (Epic+) and Mythic (Legendary+) baits, because it is the only option that keeps disclosure exact with a one-function change; do **not** leave Roe's Mythic x4 on a Legendary floor (41% Mythic); choose Mythic share explicitly (multiplier on Mythic less than 1.0 is allowed if wanted); and add a tilt only if the owner wants the rod to change the Legendary/Mythic split. Rod relevance otherwise lives in weight, mutation (Void), bar size and hook speed.

**Recommended base-weight boost** [recommendation]:
- Today: `minWeightRatio` = hard clamp at FishingService L562 -> `RollWeightRatio(..., minRatio)` L616-628 (35.4% of Roe catches land on exactly 1.5x on a starter rod; 10.3% on a Chronos; the median never moves).
- Option P (best "accounts for the equipped rod"): new optional field `weightPowerMult`, applied at FishingService L555: `weightPower = rodStats.weight * (1 + bonuses.weightBonus) * (baitDef and baitDef.weightPowerMult or 1)`. No change to `RollWeightRatio`; no clump; cannot exceed 6.0; composes with the rod stat like Dragon's Hoard does. x1.5 on a starter rod gives mean 3.163 / median 2.974 (vs 2.664 / 2.198), on Chronos 4.163 / 4.303 (vs 3.656 / 3.673).
- Option R: change `RollWeightRatio` so `minRatio` raises the lower bound (`ratio = m + (6 - m)*u^e`) instead of clamping: remap 1.5 gives starter 3.148 / 2.741, Chronos 3.998 / 4.006. Changing the existing semantics also re-tunes Mineral Geode (1.25), so add a separate field if Geode must stay as is.
- Colossal ignores both (returned before the clamp), and Perfect (+3-7%) caps at 6.0 for non-Colossal.

**Consumers that must stay consistent** [read unless stated]:
1. Rarity roll and disclosure: Creatures.luau L487-525, L581-595; FishingService `BuildRollContext` L290-314, `handleGetCatchOdds` L390-446 (bait must be owned and compatible; refuses locked Thermal first, L405-407), `describeModifiers` L332-383 (prints bait luck and `rarityMultipliers` only: add a "{tier} or better guaranteed" line for floors).
2. Client sheet [CatchOdds.luau:98-169](D:/CODE/reel-it-in/src/client/UI/CatchOdds.luau): tier rows, species split (`odds[tier] / count`), Base rows. A floored tier shows "0%" rows (`Format.Odds(0)` = "0%"); decide whether to hide them. The `species` array still lists every tier's species (independent of ctx).
3. Sims: economy.luau section 6b (L1623-1808): add floor cases to the `cases` list; keep `identical` check (L1709-1717); D2 "odds" word ban for descriptions (L1795-1807); crate odds sum (L1576); Merchant pool checks (L665-682); catch-odds Monte Carlo (L1753-1778).
4. Pity: **catches and the Bait Crate have no pity**; the only pity is the Rod Shrine (Epic+ in 40 pulls; `Rods.Gacha`). Nothing to update unless new baits join the crate (then the CLAUDE.md rule "disclose odds ... and give it a pity system" applies; `OddsModal.CrateSheet` reads `Baits.GetCrateOdds()` which normalises the weights).
5. Lost-fish / cancel refunds: refund keyed on the **bait's own rarity** (`Rarities.RefundsLostFishBait`, Common only; FishingService L214-251); cancel-before-bite refunds any bait (L664-677). New Epic/Legendary/Mythic-tier baits are therefore never refunded after a bite, consistent with the documented anti-exploit rationale (the Bite reveals the species rarity).
6. Fish Index and Mutation Index: gated by the `Catch` event ([IndexService.luau:225-262](D:/CODE/reel-it-in/src/server/Services/IndexService.luau)); floor baits cannot produce Common-Rare species, so completion still needs normal casts (no lock-out). `MutationIndex.GetCellHint` (L376-411) builds Void/Bio/Golden hint text from `unlocksMutations` / `mutationAffinity` of every bait in `DisplayOrder` compatible with the species' biome (an any-water bait appears for all biomes); `GetConditions` (L444-460) shows "Best: <bait> (Nx <rarity> odds)" from `rarityMultipliers` only (a floor will not appear unless taught `minRarity`).
7. Quests: `Quests.Matches` (Quests.luau L226-252) filters on biome, `minRarity`, `mutated`, `minRatio` (DailyHeavy = ratio >= 2). Floor baits make DailyRare / DailyUncommon trivial; a heavier base raises DailyHeavy odds (starter P(ratio >= 2) is ~54% already, computed by hand).
8. Leaderboards / stats: `profile.stats.mythicsCaught` (FishingService L770) feeds the Mythics board; `heaviestKg` feeds Heaviest and `leaderstats`; BestCatchService (server board). A Legendary floor changes Mythics counts by 15-41% of casts.
9. Announcements and co-op: **every Legendary or Mythic catch triggers a server-wide `Announce`** (FishingService L795-804) and every Mythic or Colossal triggers spectacle plus ride-along Luck (CoopService L172-232); a Legendary floor makes these fire on nearly every cast. Consider throttling, or exempting floor-bait catches.
10. Reel difficulty: reel is built from the species' tier (L583); a Legendary floor means every reel is Legendary/Mythic difficulty (zone 0.22/0.20, fish speed 1.2/1.4, drain 0.24/0.26) and min reel 4.1-4.6 s; a failed reel loses a non-refundable premium bait.
11. Bait presentation: `Baits.DisplayOrder` (HUD list L1023, `suggestBait`, MutationIndex), HUDController note L1072, HubNpcController tips L157, GuideModal L58/L88, FishingVisualController `BAIT_FALLBACK_COLORS` L103-108 (Vent Shrimp and Mineral Geode are already absent, so missing entries are tolerated), `ModelPreview` falls back to a tinted box (L90-95) when `Assets.Baits.<id>` is missing.
12. Studio-side bait models (not editable by code): `tools/studio/BuildGear.luau` `BAIT_ORDER` L569-577 and `BAIT_DESIGNS`; `tools/studio/dryrun_gear.luau` hard-codes **7 bait ids** (L321-323) and checks one model per id with 5-16 parts fitting a 1.6-stud cube (L652-680): adding two baits means updating that count and the designs, and it parses `Baits.luau` textually (`parseDefs`, L289), so keep the existing one-field-per-line `{ id = ..., rarity = ... }` formatting.
13. Data: `profile.baits` is a string-keyed map and is not purged for unknown ids ([DataService.luau:138, 318-332](D:/CODE/reel-it-in/src/server/Services/DataService.luau)); adding ids is safe, renaming or removing StarlightRoe orphans stacks and breaks IndexRewards, Quests, DailyRewards and Social.Referral references (all assert `Baits.Get(id) ~= nil`).

### Inferences
- Because bait data lives in one config row and consumers read it generically, the code change is small; the real work is the economy (supply, price, reel difficulty, announcements).
- If Roe itself becomes a Legendary floor, every reward source listed in Q2 (Index 11, quests 2, daily, referral up to 20, crate, Merchant 40k) becomes a source of Legendary-floor casts; either keep the retuned Roe's value near today's (i.e. floor + a lower Mythic multiplier + the caveats above) and remove the Merchant/crate paths, or rebalance the supply.

### Gaps
- I did not trace `ShowcaseService`, `NotificationService` or the full `LeaderboardService`; the grep shows they subscribe to `Catch` only.
- No sim exists for bait-driven pacing; recommend extending `longhorizon.luau` with a bait supply model before choosing floors.

---

## Q6. Pitfalls: strict mode, seasons, Thermal lock, and other traps

### Takeaway
No blocker found. Real traps are: union typing in the floor code, seasonal 50/50 splits inside a floored tier, the Thermal lock being safe only because of check ordering, the one-tap fix preferring the most valuable any-water bait, and the economy/announcement fan-out.

### Cited Findings
- **Luau strict-mode quirks** (CLAUDE.md): annotate loop variables `for _, rarity: Rarity in Rarities.Order do`; annotate locals receiving a union (`local rarity: Rarity = ...`); use `Rarities.Get("Epic")` not `Rarities.Info.Epic`; do not use `Weighted.Pick` for Rarity (it widens) — keep `Weighted.PickIndex` + `Rarities.Order[index]` as in [Creatures.luau:518-525](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau); for a constant tier use a typed local like `local FLOOR: Rarity = "Epic"` (pattern at [Rarities.luau:63](D:/CODE/reel-it-in/src/shared/Config/Rarities.luau)). The `Baits.Defs` table is cast `:: { [string]: BaitDef }` (L119), so literal values for a new `minRarity` field type-check there. Compare tiers via `Rarities.IsAtLeast(rarity, floor)` ([Rarities.luau:210-212](D:/CODE/reel-it-in/src/shared/Config/Rarities.luau)) rather than string compare.
- **Seasonal species vs a floor** [read/computed]: seasonal species sit in the Freshwater Rare pool (BrambleSturgeon) and Saltwater Epic pool (AuroraJelly), each paired with one resident ([Creatures.luau:449-459](D:/CODE/reel-it-in/src/shared/Config/Creatures.luau), pools in Q1). A floor at Epic or above never empties a pool (every biome has a resident at every tier), and `RollSpecies` never steps down. Effects: under an Epic floor in Saltwater, the Aurora Jelly share is 35.7% of casts in its week and 0% out of season (the Abyssal Angler takes the rest), a visible weekly swing in what the Epic bait delivers; the sheet labels it "(seasonal)" ([CatchOdds.luau:84-91](D:/CODE/reel-it-in/src/client/UI/CatchOdds.luau)). A floor above Rare never selects Bramble Sturgeon at all. No config change needed, but disclose it.
- **Thermal** [read]: Thermal is locked before Tide 1 by `Prestige.IsBiomeUnlocked` (FishingService L262-264). The cast checks it at L516-523, **before** the bait is deducted (L546), so an any-water bait is never consumed on a locked-water cast; GetCatchOdds also refuses locked Thermal before looking at the bait (L405-407). Thermal pools have exactly one species per tier, so a Legendary floor there is 85% Cinder Sturgeon / 15% Sunforge Coelacanth with no variety. Tide Reset keeps baits (Prestige keeps rods, baits, Indexes), so floor-bait stock persists across resets.
- **One-tap fix risk**: `isBetterSuggestion` (FishingService L181-193) prefers a biome-specific bait over an any-water one, then higher rarity. A player who owns only any-water baits and trips `BaitMismatch` would be offered the most valuable one (Mythic > Legendary > Epic). Reverse the tie-break for any-water baits (suggest the cheapest) if floor baits are added.
- **Reel/bait coupling**: floors raise average reel difficulty (Q5 item 10); lost-fish refunds stay Common-only unless `LOST_FISH_REFUND_MAX_BAIT` is raised, which the documented rationale warns against.
- **Disclosure compliance**: policy requires odds on every randomized purchase; the catch-odds sheet is that surface for bait effects. The "odds" substring ban applies to bait/rod description strings (economy.luau L1795-1807). Keep Mythic share percentages in the sheet, not in prose.
- **Live-event interplay**: `liveLuck` x5 and Storm do nothing to the split inside a renormalised floor (they cancel) but still raise mutation chances (Storm x2.5 on non-weather mutations, live mutation x1-3).
- **Float equality**: economy.luau L1726 compares `report.odds[r] == truth[r] * 100` exactly; compute floored odds in only one place (GetRarityWeights) so both sides produce bit-identical values.

### Inferences
- The cleanest safe path: floor in `GetRarityWeights`; keep disclosures untouched except one modifier line and zero-row handling; handle economy with supply/price changes plus a bait-aware sim; fix `isBetterSuggestion` and announcement fan-out.

### Gaps
- Not verified in a live playtest. `DevService` / `/admin` commands for granting new baits were not inspected (DevCommand `GrantCreature` etc. exist; bait grant not checked).
- I did not read `UI/GuideModal` bodies beyond the lines that name Roe or Void (L58, L88).
