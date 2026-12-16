# Bait integration and 3D models: what must change to add an "Epic" bait and a "Legend" bait

Scope: research only (read-only on the repo). Every claim is cited as `path:line` (paths relative to `D:\CODE\reel-it-in`). Items marked **(inferred)** are my reasoning, not something I read. Items marked **(measured, scratch copy)** come from runs I made on a throwaway copy of `src/` and `tools/` in the session scratchpad (`C:\Users\Admin\AppData\Local\Temp\claude\s\884814705842\scratchpad\work`); the real repo was not touched.

Ask recap: two new baits next to the existing seven. "Epic" bait: high chance of Rare / Epic / Legendary-or-better. "Legend" bait: forces Epic-or-better. Both must work in ALL waters (Freshwater, Saltwater/The Abyss, Thermal). Both need 3D models built "with assets" (the project's Studio build scripts). Starlight Roe is being retuned by the owner separately.

Headline results (details below):
1. Adding a bait is almost entirely **data**: one `Defs` entry plus `DisplayOrder` in `src/shared/Config/Baits.luau`, one design function plus `BAIT_ORDER` entry in `tools/studio/BuildGear.luau`, and one hard-coded count in `tools/studio/dryrun_gear.luau`. No remote, type, save-schema or service change is required.
2. "Works in all waters" is `biome` **omitted** (nil). Starlight Roe is the existing precedent. No Thermal special handling is needed.
3. "Forces Epic or better" needs **no engine change**: `rarityMultipliers = { Common = 0, Uncommon = 0, Rare = 0 }` works today. A cleaner optional `minRarity` field is described.
4. I built both baits in a scratch copy. `dryrun_gear.luau` passes (with its count updated 7 to 9), `economy.luau` passes ("All config checks passed", 281 ok lines, 0 FAIL), `stylua --check` passes. Longhorizon candidate run: see Key Question 3.
5. Text that hard-codes the bait list (HUD Baits footer, Guide chapter, Hub NPC tips) will go stale and must be edited by hand; no test catches it.

---

# Bait integration and models

## Key question 1: Everything that references bait ids or the bait list

### Takeaway
Baits are identified by plain strings, stored in a dynamic `{ [string]: number }` map, and iterated through `Baits.DisplayOrder` / `Baits.Defs`. There is no `BaitId` union type, no per-bait remote, and no save migration. The only places that must change for a new bait to exist and be usable are `Baits.luau`, `BuildGear.luau` and `dryrun_gear.luau`. Everything else is either generic (picks the new bait up automatically) or optional reward/copy wiring.

### Cited Findings

**Source of truth: `src/shared/Config/Baits.luau` (199 lines, read in full)**
- `BaitDef` type, lines 12-25: `id, name, rarity, biome: Biome? (nil = works in any water, line 16), luck, rarityMultipliers?, mutationAffinity?, unlocksMutations?, minWeightRatio?, price? (nil = crate only), bundle, description`.
- `Defs`, lines ~35-119: Earthworm (Common, Freshwater, price 50, bundle 10), KrillPaste (Common, Saltwater, 50/10), GlowingFirefly (Rare, Freshwater, luck 1, `rarityMultipliers = { Epic = 2, Legendary = 2 }`, price 15_000, bundle 5), SquidInkCapsule (Rare, Saltwater, mutationAffinity Bioluminescent 2, unlocks Bioluminescent, 15_000 / 5), VentShrimp (Common, Thermal, 50 / 10, counter-only), MineralGeode (Rare, Thermal, mutationAffinity Golden 2, `minWeightRatio` 1.25, 15_000 / 5, counter-only), StarlightRoe at line 108 (Mythic, biome nil, luck 1, `rarityMultipliers = { Mythic = 4 }`, unlocks VoidTouched, `minWeightRatio` 1.5, bundle 1, no `price`; description "Any water. Mythic ×4, weight at least ×1.5, and a whisper of the Void.").
- `DisplayOrder`, line 121: Earthworm, KrillPaste, VentShrimp, GlowingFirefly, SquidInkCapsule, MineralGeode, StarlightRoe. The Baits tab, `MutationIndex.sourcesFor` and the crate/merchant UIs all iterate this.
- `Starter` (`{ Earthworm = 25, KrillPaste = 25 }`), `DefaultEquipped = "Earthworm"`, `NoBaitLuck = 0.75`.
- `Crate`, line 139: `Cost = 20_000`; entries Earthworm x12 w34, KrillPaste x12 w34, GlowingFirefly x4 w15, SquidInkCapsule x4 w15, StarlightRoe x1 w2 (weights sum 100).
- `Merchant`, line 153: `RotationSeconds = 900`, `Discount = 0.20`, `MaxBundles = 3`; `Pool` (line 160) = Firefly 15_000, SquidInk 15_000, Roe 50_000. A pool price must equal the counter price when a counter price exists (enforced by economy.luau, see Q3).
- Functions: `Baits.MerchantSalePrice` (167), `Baits.Get` (171), `Baits.IsCompatible` (175), `Baits.GetCrateOdds` (181), `Baits.RollCrate` (193).

**Shared types and remotes (nothing to change)**
- `src/shared/Types.luau` lines 65-66, 73, 126-127, 210, 242-243, 279-280: baits are `{ [string]: number }` and `equippedBait: string`; there is no bait id union.
- `src/shared/Net.luau` lines 31, 43-47, 57-58, 66: remotes are a flat name list (`Equip`, `GetCatchOdds`, `BuyBait`, `BaitCrate`, `BuyMerchantBait`, `GetMerchantStock`). No per-bait entries.

**Server**
- `src/server/Services/DataService.luau`: 110-111 (starter baits and default equipped), 138-139 (comment: reconcile deliberately does not re-add baits, so a new bait id never needs a migration), 330-331 (an unknown equipped bait is reset to default), 453 (snapshot baits), 492 (`BaitId` Player attribute).
- `src/server/Services/FishingService.luau`: 57 (Session.baitId), 85-88 (`syncBaitAttribute`), 178-209 (`isBetterSuggestion` / `suggestBait`), 211-232 (`refundBait`), 253-257 (`baitMismatchMessage`), 290-314 (`BuildRollContext`; passes `rarityMultipliers = baitDef.rarityMultipliers` and bait luck), 332-353 (`describeModifiers`; prints `{rarity} ×{mult}` whenever mult ~= 1), 390-446 (`handleGetCatchOdds`), 497-512 (NoZone / no-map fallbacks use `equipped.biome`), 514-523 (biome lock check before any bait is spent), 528-551 (bait consumption plus the `IsCompatible` gate that returns `BaitMismatch` with `suggestedBait`), 562 (`RollWeightRatio(..., baitDef.minWeightRatio)`), 567-568 (mutation affinity / unlock merge), 837-844 (`handleEquip`: "Unknown bait." unless `""`).
- `src/server/Services/GachaService.luau`: 32-50 (merchant pool setup), 228-260 (`addBait` / `handleBuyBait`; requires `def.price`, quantity 1..100, fires `BuyBait` with `{ baitId, cost }`), 262-267 (`MERCHANT_POOL[(rotationId % #MERCHANT_POOL) + 1]`, so pool size changes the rotation cycle), 277-353 (merchant stock and `MerchantBuy`), 355-381 (`handleBaitCrate`, quantity 1-10, cost = Crate.Cost x qty).
- Reward grants that read bait ids from config: `IndexService.luau` 131, 182-190, 210, 220; `DailyRewardService.luau` 35-62, 103-107; `QuestService.luau` 47-50, 61-63; `ReferralService.luau` 85-89, 126-139, 257-272; `MonetizationService.luau` 258-261 (Club daily bait, Common starter baits only). The MAX stack is 9999 in each grant path.
- `AnalyticsBridgeService.luau` 225-231: SKUs are built generically as `Bait_<id>` / `Merchant_<id>`; no change needed.
- QA tooling: `DevService.luau` / `AdminService.luau` have **no bait-grant command** (`DevService.Run` commands are GrantCreature, GrantGold, SetSlots, ClearPond, SetWeather, SetClock, SetTide, SetOffline, ...; admin help at `AdminService.luau` 34-36, `build()` 113-194; live-allowed list `Admin.LiveCommands` at `src/shared/Config/Admin.luau` 36-45).

**Shared config that names baits**
- `src/shared/Config/DailyRewards.luau` 64-81 (week table: day 2 Firefly x3, day 4 SquidInk x3, day 6 Roe x1, day 7 "Captain's Chest" Firefly x5 + SquidInk x5), asserts bait ids exist (line 95).
- `src/shared/Config/IndexRewards.luau` 89-201 (milestone baits: Discover3 Firefly x5, Discover6 SquidInk x5, DiscoverHalf Roe x3, DiscoverMost Roe x3, FreshwaterMaster Firefly x10, SaltwaterMaster SquidInk x10, CompleteAll Roe x5 plus a Free Rod Pull, ThermalMaster MineralGeode x10), asserts bait exists (232-236).
- `src/shared/Config/Quests.luau` 52-206 (Guide: CatchFive Firefly x5, FirstWish SquidInk x5, ExpandPond Roe x1; Daily: DailyRare Firefly x3, DailyMutation SquidInk x3, DailyEarn Roe x1).
- `src/shared/Config/Social.luau` 86-97 (InviteeBait Firefly x5, InviterBait Roe x1).
- `src/shared/Config/Monetization.luau` 295-301 (Club DailyBait: Earthworm 10 + KrillPaste 10; economy.luau requires Common starter baits only). Policy header: nothing sold for Robux grants Gold, Luck, odds, travel or space, so the new baits must never be a Robux product.
- `src/shared/Config/LiveEvents.luau` 39, 115, 245, 275 (`featuredBait` must exist in `Baits`).
- `src/shared/Config/Travel.luau` 35 (River description mentions Earthworms and Fireflies; optional copy).
- `src/shared/Config/MutationIndex.luau` 339-373 (`sourcesFor` iterates `DisplayOrder`, filters by `IsCompatible`, lists baits with mutation affinity / unlock) and 444-460 (the per-species "Bait" line lists ALL compatible baits and "Best:" lists multipliers greater than 1). **Consequence:** two new nil-biome baits will appear in every species' Index line automatically.
- `src/shared/Config/Biomes.luau`: Biome = Freshwater / Saltwater / Thermal; no change.
- `src/shared/Config/Audio.luau`: no bait references (grep).

**Client**
- `src/client/Controllers/HUDController.luau`: 841-847 `biomePillFor` (nil biome renders an "All Waters" Brass pill; works as is), 862-890 `catchOddsBiome`, 945-1073 `baitRows` (iterates `Baits.DisplayOrder`; shows `Buy x{bundle} ({price})` only if `def.price`), **1072 footer string** (hard-codes "Freshwater baits only work in Freshwater, Saltwater baits only in The Abyss and Thermal baits only in the Hot Springs. Starlight Roe works in any water."), 958 Merchant Special banner, 976 deal preview, 1065 row preview `{ kind = "Bait", id = baitId }`, 1351-1387 Bait Crate row (generic from `Baits.Crate.Cost`), 1389-1402 Bait Merchant row, 1756-1762 handbook "Baits tab still new" (owns any non-Starter bait), 2377-2391 cast sub-label (uses `IsCompatible`).
- `src/client/UI/ModelPreview.luau` 61-94 (see Q4).
- `src/client/Controllers/FishingVisualController.luau` 94-108 (`BAIT_FALLBACK_COLORS`: Earthworm, KrillPaste, GlowingFirefly, SquidInkCapsule, StarlightRoe only; line 107 is Roe), 244-394 (dangling bait; see Q4).
- `src/client/Controllers/GachaRevealController.luau` 1902-1920 `baitTally`, 1969 (`kind = "Bait"` preview), `revealBaits` (best rarity colour drives effects; generic by `def.rarity`), 2281-2301 `sanitizeBaits` (requires `Baits.Get`).
- `src/client/UI/OddsModal.luau` 135-156 (`CrateSheet`, generic from `Baits.Crate`, rarity colours); `src/client/UI/CatchOdds.luau` (generic via `Baits.Get(baitId).name`; 0% tiers render, `Format.Odds` returns "0%" for pct <= 0 at `src/shared/Util/Format.luau:70-72`).
- `src/client/Controllers/ReelController.luau` 1101-1110 (BaitMismatch one-tap fix uses `Baits.Get`).
- `src/client/GoalTracker.luau` 217-228 `FishingBiome` (a nil-biome bait maps to "Freshwater").
- **Copy that hard-codes the bait list (will go stale):** `src/client/UI/GuideModal.luau:58` (Chapter II "Bait Biome Rules": lists every bait and "Starlight Roe works in ANY water: Mythic ×4!"; preview at line 61 uses GlowingFirefly), `src/client/Controllers/HubNpcController.luau:157` (Bait Merchant tip "Starlight Roe works in any water: Mythic ×4!", and the subtitle "[Fresh & Deep Baits]" at 147-151), `src/client/Controllers/HUDController.luau:1072`.
- Other generic readers (no change): `SocialController.luau` 227-230, `LiveEventController.luau` 100-103, `DockArt.luau:173` (`drawBaits`, generic icon art), `ManagementPanel.luau` (rows carry a `preview` spec; thumbnails via `ModelPreview.Create`, `SetSpin` at 1637 and 2152).

**Tools**
- `tools/studio/BuildGear.luau` (895 lines): see Q4. `BAIT_ORDER` at 569-577, `BAIT_DESIGNS` from 578.
- `tools/studio/dryrun_gear.luau` (835 lines): **line 321-322 hard-codes `#rodDefs == 6 and #baitDefs == 7`** and the message "6 rod ids in Rods.luau and 7 bait ids in Baits.luau"; line 339 hard-codes "(6 rods, 7 baits, 1 Bobber)". `parseDefs` lines 84-95 uses the regex `'%f[%a]id = "(%w+)",%s*name = "[^"]*",%s*rarity = "(%w+)"'`, so every new `BaitDef` must keep `id = "X", name = "...", rarity = "..."` in exactly that field order with an alphanumeric id. Bait checks at 606-697.
- `tools/sim/economy.luau` and `tools/sim/social.luau` (19, 227-228 referral baits exist): see Q3.
- `tools/studio/BuildEnvironment.luau:972-988` builds the Bait Merchant NPC (`BaitMerchantNpc`); it does not list baits. `README.md:14, 34` mention baits generically; no change.

### Inferences
- **(inferred)** Because `profile.baits` is a dynamic map and `DataService.reconcile` does not re-add baits, existing saves need nothing; a player simply has 0 of the new ids until granted.
- **(inferred)** ids become permanent save keys the moment a player owns one; pick final ids before any live grant. Letters and digits only (dryrun regex).
- **(inferred)** `suggestBait` / `isBetterSuggestion` (FishingService 178-209): a biome-specific bait beats an any-water bait; among any-water baits a higher rarity order wins. So a player with only the Legend bait left, or only Roe today, is offered a one-tap "Equip <bait>" fix by the client after a BaitMismatch. A player could therefore burn their rarest bait by accident. Same exposure Roe has today; worth a deliberate decision (see Q2 inferences).
- **(inferred)** Adding two Merchant pool entries changes the rotation cycle (`rotationId % #MERCHANT_POOL`), so the featured deal sequence changes from 3 entries to 5. Harmless but visible.

### Gaps
- I did not read `AdminService` / `DevService` beyond the command list; whether adding a `GrantBait` command touches rate limits or analytics was not traced.
- `UI/DockArt.luau:173` icon art was not read in detail; it is generic per tab, not per bait.
- Whether any Studio-authored UI shows bait names is not checkable (UI is code-built per CLAUDE.md).

---

## Key question 2: How biome restriction is represented and what makes a bait work in all waters

### Takeaway
Restriction is a single optional field: `BaitDef.biome: Biome?`. **Omit it (nil) and the bait works in Freshwater, Saltwater and Thermal.** `Baits.IsCompatible` is the only gate. Starlight Roe already does this. Thermal needs no extra handling because the Thermal unlock is checked on the biome before any bait is consumed.

### Cited Findings
- `src/shared/Config/Baits.luau:16`: `biome: Biome?, -- nil = works in any water`.
- `src/shared/Config/Baits.luau:175-179`: `Baits.IsCompatible(baitId, biome)` returns `def ~= nil and (def.biome == nil or def.biome == biome)` (summary of the function; I read it in full earlier).
- Precedent: `StarlightRoe` has no `biome` key (`Baits.luau:108-118`).
- Server gate: `FishingService.luau:528-551` calls `IsCompatible` before consuming bait and returns `BaitMismatch` plus `suggestedBait` on failure.
- Thermal: `FishingService.luau:514-523` checks the biome lock (`isBiomeOpen` / `BiomeLocked`) before any bait is spent; `handleGetCatchOdds` does the same at about 405-407. Thermal opens at Tide 1 (`Prestige.BiomeUnlocks`, CLAUDE.md contracts table). A nil-biome bait therefore cannot unlock or bypass Thermal.
- Fallback paths (no zone / no map) use `equipped.biome` (`FishingService.luau:497-512`); with a nil biome those paths must handle nil. Roe already exercises this, so the code copes.
- Client: `HUDController.luau:841-847` renders a nil biome as the "All Waters" pill; `GoalTracker.luau:217-228` maps a nil-biome bait to Freshwater for the "go fish" goal.
- Design deviation row already documents the policy ("Bait biome": strict restriction; Starlight Roe works anywhere) in `CLAUDE.md` (GDD deviations table) and `docs/GDD.md` section 5 (bait list, lines ~94-111).
- "Forces Epic or better" implementation options, from the roll code:
  - `Creatures.GetRarityWeights(ctx)` (`src/shared/Config/Creatures.luau` ~483-525) computes `weight = dropWeight * luck^luckScaling * ctx.rarityMultipliers[rarity] (if present) * (1 + rarePlusBonus for Rare+)`. A multiplier of `0` is truthy in Luau, so it zeroes the tier. `Weighted.PickIndex` ignores non-positive weights and asserts the total is > 0, so as long as Epic / Legendary / Mythic keep weight the roll is valid.
  - Every biome has a resident species at every rarity (economy.luau checks this), so `RollSpecies` (`Creatures.luau:601-611`) never has to step down a tier. Species per tier (measured, scratch copy): Freshwater 2 each tier, Saltwater 2 each except Epic = 1, Thermal 1 each tier.
  - Option A (config only): `rarityMultipliers = { Common = 0, Uncommon = 0, Rare = 0 }`. Side effect: `describeModifiers` (`FishingService.luau:332-353`) prints "Common ×0, Uncommon ×0, Rare ×0" in the Catch Odds sheet. `MutationIndex.GetConditions` "Best:" lists only multipliers > 1, so it ignores the zeros.
  - Option B (cleaner): add `minRarity: Rarity?` to `BaitDef` and thread it through `Creatures.RarityRollContext` (`Creatures.luau:34-38`), `RollFactors` / `ComposeRollContext` (532-556), `GetRarityWeights`, `FishingService.BuildRollContext` (290-314) and `describeModifiers`; also the hand-built contexts in `tools/sim/economy.luau` (about 1693-1717 and 1756-1766) and the `MutationIndex` "Best:" line. More files, nicer display ("Epic or better only").
- Key measured property (scratch copy, Monte Carlo and `Creatures.GetRarityOdds`): Epic, Legendary and Mythic all share `luckScaling = 1` and the Rare+ bonus, so with the Legend-bait floor the Epic+ split is fixed at **71.43 / 24.29 / 4.29 %** regardless of luck or weather unless Legendary / Mythic multipliers are added.

### Inferences
- **(inferred)** Recommended minimal path: Option A with a one-line display tweak in `describeModifiers` so a 0 multiplier reads "No Common, Uncommon or Rare" instead of "×0". Option B is better only if the owner wants the "forced" semantics visible in code and Index text.
- **(inferred)** Because the fixed split makes Legend bait independent of Luck, optionally add `Legendary = 1.5, Mythic = 1.5` to differentiate it from raw luck stacking (62.5 / 31.87 / 5.62 %, measured). Not required.
- **(inferred)** To stop the one-tap fix from auto-suggesting the Legend bait (and Roe), `isBetterSuggestion` could prefer cheaper any-water baits. Optional; see Q1.

### Gaps
- I did not verify in-engine that `describeModifiers` output with zeros looks acceptable in the Catch Odds pop-up (only read the code).
- Whether the owner wants "forced" to be literally 100% Epic+ (this plan) or a very high chance is a design decision not stated.

---

## Key question 3: Pricing, stacks, crate, Merchant, rewards, and what the sims assert

### Takeaway
Bait prices are flat Gold numbers, not tied to income, so they decay against pond income (income grows about 5x per slot). Epic bait can have a counter price; Legend bait should be scarce (no counter price, crate plus Merchant plus milestone rewards), because it is roughly a 10x power spike per use. I built exactly this in a scratch copy: **`economy.luau` passes and the longhorizon sim is unaffected** (it models no baits).

### Cited Findings

**Existing price and source patterns**
- Counter: Common 50 Gold per 10 (`Baits.luau` Earthworm / KrillPaste / VentShrimp); Rare 15,000 per 5 (Firefly, SquidInk, MineralGeode). Roe has no counter price.
- Crate: 20,000 Gold per pull, 1-10 pulls per request (`GachaService.luau:355-381`); entries and weights as listed in Q1; weights sum to 100, asserted at `tools/sim/economy.luau:1576`.
- Merchant: 15-minute rotation, 20% off, up to 3 bundles per player per rotation, Gold only; Pool = Firefly 15,000, SquidInk 15,000, Roe 50,000 (Roe base price = 50,000 per 1, 40,000 after discount).
- Rewards: Index milestones, Daily week, Quests and Referral grant bait (file:line in Q1). Day 7 chest must grant at least 5 premium (non-Common) bait units (economy.luau 735-758).
- Slot costs 4-8: 75,000 / 375,000 / 3,420,000 / 32,500,000 / 257,000,000 (`PondConfig.PriceScale` and `LateGrowth`, CLAUDE.md deviations table).
- MAX bait stack 9999 everywhere.

**What the sims assert about baits (`tools/sim/economy.luau`, line numbers from the read)**
- 19: requires `Baits`.
- 665-682: Merchant: pool bait exists, positive price, `basePrice` equals the counter `price` when the def has one, `0 < discount < 1`.
- 693-701: quest reward baits exist.
- 735-758: Daily ladder: bait ids exist, amount >= 1, Day 7 grants >= 5 premium bait units.
- 871: Index milestone baits exist with `baitCount >= 1`.
- 1545-1556: Club bait must be Common, in `Baits.Starter`, amount <= 20.
- 1576: crate odds sum to 100.
- 1631-1692: catch-odds cases (Earthworm, Firefly, Roe, MineralGeode, bare hook) build contexts by hand including `rarityMultipliers`; none enumerates every bait.
- 1795-1807: **bait and rod descriptions must never contain the word "odds"** (case-insensitive; rule D2: prose states multipliers, percentages live only in the pop-up).
- 1433: first-hour pacing model charges only 5 Gold per cast for "basic bait".
- `tools/sim/longhorizon.luau`: header (lines 33-37) says it fishes "with the luckiest owned rod, no bait"; its cheapest-item check covers slots, pulls and fusion only (about 141, 393, 540-564, 612). So new baits do not change its output.
- `tools/sim/social.luau` 227-228: referral baits exist.

**Baseline results (real repo, unmodified, read-only runs)**
- `lune run tools/studio/dryrun_gear.luau`: PASSED. Part counts incl. root: Earthworm 11, KrillPaste 15, VentShrimp 12, GlowingFirefly 13, SquidInkCapsule 14, MineralGeode 13, StarlightRoe 15; Bobber 8.
- `lune run tools/sim/economy.luau`: "All config checks passed", 281 ok lines, 0 FAIL (about 38 s).
- `lune run tools/sim/longhorizon.luau --strict`: all pacing targets met. Median slot 4 3.7 min, slot 5 7.2 min, slot 6 17.8 min, slot 7 51.5 min, slot 8 2.3 h; Mythic rod median "never" (100/200 got there); all 24 species at 7.6 h; before hour 6 the next Gold item costs at least 60 s of income. Saved at `...\scratchpad\longhorizon_baseline.txt`.

**Candidate data I tried in the scratch copy (measured, scratch copy)** `src/shared/Config/Baits.luau`:
```lua
AmethystLure = {
	id = "AmethystLure",
	name = "Amethyst Lure",
	rarity = "Epic",
	-- biome omitted: works in every water, Thermal included
	luck = 1,
	rarityMultipliers = { Rare = 3, Epic = 5, Legendary = 5, Mythic = 3 },
	price = 75_000,
	bundle = 5,
	description = "Any water. Rare ×3, Epic & Legendary ×5, Mythic ×3.",
},
PhoenixEmber = {
	id = "PhoenixEmber",
	name = "Phoenix Ember",
	rarity = "Legendary",
	luck = 1,
	-- Forces Epic or better: Common / Uncommon / Rare cannot bite.
	rarityMultipliers = { Common = 0, Uncommon = 0, Rare = 0 },
	bundle = 1,
	description = "Any water. Only Epic or better will bite.",
},
```
plus `DisplayOrder` = Earthworm, KrillPaste, VentShrimp, GlowingFirefly, SquidInkCapsule, MineralGeode, **AmethystLure, PhoenixEmber**, StarlightRoe; crate rebalanced to Earthworm 12 w31, KrillPaste 12 w31, Firefly 4 w14, SquidInk 4 w14, **AmethystLure 3 w6, PhoenixEmber 1 w2**, Roe 1 w2 (sum 100); Merchant pool + `AmethystLure 75_000`, `PhoenixEmber 250_000`.
- Result: `dryrun_gear.luau` (with the two counts updated 7 to 9) passed, `economy.luau` printed "All config checks passed" with 281 ok lines and 0 FAIL, `stylua --check` clean on the three changed files. Saved at `...\scratchpad\economy_candidate.txt`. (The diff against baseline shows only small Monte Carlo noise in sampled lines, not a config change.)
- Candidate `lune run tools/sim/longhorizon.luau --strict` on the scratch copy (both baits, crate rebalanced, Merchant pool extended): exit 0, "All pacing targets met", and every printed median and checkpoint line is identical to the unmodified baseline (slot 8 2.3 h, Mythic rod never / 100 of 200, 24 species 7.6 h). Saved at `...\scratchpad\longhorizon_candidate.txt`. This is expected because that sim models no baits (header lines 33-37).

**Catch-odds measurements, luck 1, no rod / weather, Normal mutation, 120k catches over all three biomes (scratch Monte Carlo)**
Columns: Common | Uncommon | Rare | Epic | Legendary | Mythic (%), then expected pond gold per second per catch, then expected Appraiser sell value per catch.
| Bait | Odds | pond Gold/s | sell value |
| --- | --- | --- | --- |
| bare hook (luck 0.75) | 55.17 / 27.65 / 11.61 / 3.98 / 1.35 / 0.24 | 181.5 | 7,261 |
| Earthworm | 52.00 / 28.00 / 13.00 / 5.00 / 1.70 / 0.30 | 224.5 | 8,979 |
| Glowing Firefly | 48.73 / 26.24 / 12.18 / 9.37 / 3.19 / 0.28 | 301.2 | 12,049 |
| Starlight Roe (Mythic x4 today) | 51.54 / 27.75 / 12.88 / 4.96 / 1.68 / 1.19 | 383.9 | 15,357 |
| Epic candidate A {Rare 3, Epic 5, Leg 5, Myth 3} | 33.90 / 18.25 / 25.42 / 16.30 / 5.54 / 0.59 | 548.5 | 21,941 |
| Epic B {Rare 2.5, Epic 4, Leg 4, Myth 2} | 37.17 / 20.01 / 23.23 / 14.30 / 4.86 / 0.43 | 454.1 | 18,162 |
| Epic C {Unc .5, Rare 3, Epic 6, Leg 6, Myth 3} | 35.59 / 9.58 / 26.69 / 20.53 / 6.98 / 0.62 | 653.6 | 26,142 |
| Epic D {Com .6, Unc .8, Rare 3, Epic 6, Leg 6, Myth 3} | 23.34 / 16.75 / 29.17 / 22.44 / 7.63 / 0.67 | 709.3 | 28,370 |
| Legend: floor Epic+ (Common / Uncommon / Rare = 0) | 0 / 0 / 0 / 71.43 / 24.29 / 4.29 | 2,362.6 | 94,503 |
| Legend + Legendary x2, Mythic x2 | 0 / 0 / 0 / 55.56 / 37.78 / 6.67 | 3,211 | 128,448 |
| Legend + Legendary x1.5, Mythic x1.5 | 0 / 0 / 0 / 62.50 / 31.87 / 5.62 | 2,798 | 111,906 |

Aggregates (scratch calc, luck 1): Firefly Rare+ 25.0% / Epic+ 12.8% / Legendary+ 3.47%; Amethyst A Rare+ 47.8% / Epic+ 22.4% / Legendary+ 6.13%; Legend floor Rare+ 100% / Epic+ 100% / Legendary+ 28.57%. P(at least one Epic+ in 5 casts): Earthworm 30.4%, Firefly 49.7%, Amethyst 71.9%, Legend 100%.

Per-tier sell value of one fresh catch (Appraiser, median over three waters, scratch calc): Common 374, Uncommon 1,565, Rare 5,769, Epic 21,660, Legendary 101,294, Mythic 470,343 (pond gold/s median about 9 / 39 / 144 / 542 / 2,532 / 11,759).

Other Roe-retune reference points (scratch calc): Roe Mythic x16 gives Mythic 4.59% (same as the Legend floor's 4.29%); Mythic x20 gives 5.68%. This matters if the owner retunes Roe: a Legend bait that is 100% Epic+ with 4.29% Mythic makes a Mythic x4 Roe (1.19% Mythic) strictly worse at hitting Mythic, so Roe's role must change (for example a strong Mythic multiplier or a Legendary+ floor: floor Legendary+ gives 85 / 15).

### Inferences
- **(inferred)** Epic bait positioning: between Firefly (Epic+ 12.8%) and Legend bait (Epic+ 100%). Candidate A (Rare ×3, Epic ×5, Legendary ×5, Mythic ×3) doubles the Rare+ share and is worth about +9k sell value per cast over Firefly, so a counter price of 15,000 per unit (75,000 per 5) is above its incremental value and keeps it from being the default. Candidate B is the gentler option. Pricing is a design decision for the owner; I only checked it passes the assertions.
- **(inferred)** Legend bait is about 10x an Earthworm cast in expected sell value (94.5k vs 9.0k) and about 4x a Roe cast. It should be scarce: no counter price (`price = nil`, like Roe), crate at about 2% weight, high Merchant base price (250,000 per 1 used in the scratch test; the owner may want much higher), and 1-3 units as milestone rewards. Because bait prices are flat, a fixed price decays against income (income about 550k Gold/s at hour 10 in the baseline), so a Legend bait that costs 250k Gold stops being scarce quickly; consider tying the Merchant price to a multiple of income or limiting by stack/per-rotation caps (`Merchant.MaxBundles = 3` already limits to 3 bundles of one unit per rotation per player).
- **(inferred)** Day 7 "Captain's Chest" already satisfies the "at least 5 premium units" check, so no Daily edit is needed unless the owner wants the new baits there.
- **(inferred)** Not sold for Robux and not Club daily bait (Monetization policy; economy.luau 1545-1556 requires Common starter baits only for Club).
- **(inferred)** economy.luau only asserts structural properties for baits, so it will not detect a power spike. A new sim of bait supply vs income (crate pull rate at 20k per pull vs 163 casts/hour) would be needed to bound how often Legend bait is active; neither sim models it. At the current crate weights (2%) and the 20k cost, a player pulling 100 crates would expect about 2 Legend units: roughly 2 guaranteed Epic+ casts per 2M Gold. At hour-1 income (28.8k Gold/s) that is about 70 s of income, so the crate chance alone makes Legend bait cheap in practice; lower weight or a stack cap may be warranted.

### Gaps
- No live telemetry or retention data; every price, weight and multiplier here is a placeholder to be tuned.
- Retuned Starlight Roe values were not available when I measured; Roe numbers above are the current Mythic x4.
- Neither sim models bait use, so there is no evidence either way on pacing impact of the Legend bait at scale.

---

## Key question 4: Model pipeline, icons, in-hand attachment, visual language, and proposed part lists

### Takeaway
Bait models are data: a function in `BAIT_DESIGNS` returns a list of voxels, `BuildGear.luau` recentres them, adds an invisible anchored `RootPart`, welds everything and parents the model under `ReplicatedStorage.Assets.Baits.<BaitId>` when run through Studio MCP `execute_luau` in Edit mode. Icons (`ModelPreview`) and the rod-tip dangling bait both clone that same model by id, so no client code is needed for the new models. I built and dry-ran both designs in the scratch copy; they pass every bait contract check.

### Cited Findings

**Spec and build (`tools/studio/BuildGear.luau`, 895 lines)**
- Header 1-45: contracts (PrimaryPart `RootPart`, attributes `BaitId`, `RigVersion = 1`, `GeneratedBy = "BuildGear"`, budgets). Helpers 60-145.
- `BAIT_ORDER` at 569-577 (list of ids to build; **append the new ids**); `BAIT_DESIGNS` from 578 (one `function BAIT_DESIGNS.<Id>()` returning `{ name, sx, sy, sz, cframe, color, opts }` rows; opts: `NEON` = `{ neon = true }`, `{ alpha = n }`, `{ shine = n }`). Examples: GlowingFirefly 13 parts (Neon abdomen (196,255,72) / (150,235,40), translucent wings alpha 0.5, amber eyes); SquidInkCapsule 14 (corked glass vial alpha 0.6, black-violet ink (20,12,38), sheen (88,48,150), tentacle (120,70,170)); StarlightRoe 15 (Neon star core (255,236,160), 3 Neon star rays (255,246,204), three Neon gold sparkles (255,214,90) 0.08 studs, 7 translucent roe cubes alpha 0.2 shine 0.25 in purples (150,112,255)/(112,140,255)/(196,150,255)).
- `boundsOf` 777-795, `buildRooted` 798-817 (recentres on bounds; `RootPart` size = bounds; every voxel gets a `WeldConstraint` to it), `buildBait` 819-825, `place` / `buildAll` 847-876 (replaces models with `GeneratedBy == "BuildGear"`; **skips** hand-authored models lacking it), ChangeHistory recording 878-885, summary print 890-894.
- `makePart`: SmoothPlastic or Neon, Massless, `CanCollide / CanQuery / CanTouch` false, `CastShadow` false, unanchored.

**How it is run:** through Studio MCP `execute_luau` in Edit mode, then save the place, because MCP-built instances exist only in the open session until saved (CLAUDE.md "Rebuilding the place from scratch" and "Studio MCP workflow"). With the MCP tools loaded: `execute_luau { studio_id, datamodel_type = "Edit" }` with the script as `code`. Fallback client: `python tools/studio/mcp_call.py execute_luau --args '{"studio_id":"<id>","datamodel_type":"Edit"}' --code-file tools/studio/BuildGear.luau`. Per CLAUDE.md allowed MCP uses are exactly: build 3D models/rigs/maps, start playtests, read the console and take screenshots; never script-editing tools.

**Contract (CLAUDE.md contracts table):** `ReplicatedStorage.Assets.Baits.<BaitId>` (Model), `PrimaryPart = RootPart`, fits a 1.6-stud cube; used by `ModelPreview` and `FishingVisualController`.

**Dry-run budgets (`tools/studio/dryrun_gear.luau` 606-697, `checkRooted`):** parts including RootPart 5..16 (so 4 to 15 visible voxels is the real range as reported; scratch run shows 15 passing); largest dimension between 0.8 and 1.6 studs; RootPart at the bounds centre and matching bounds size within 0.05; only SmoothPlastic or Neon; **no `Light` instances on baits at all** (PointLights are only for Epic+ rods); no meshes, textures or particles; translucent parts kept to a handful.

**Icon rendering (`src/client/UI/ModelPreview.luau` 61-94, `buildModel`):** for `kind = "Bait"` it clones `ReplicatedStorage.Assets.Baits.<id>`; if absent, falls back to a 1-stud block tinted with `Rarities.Info[def.rarity].color`; anchors all parts; ViewportFrame camera at `Vector3.new(-0.8, 0.6, -1)`, FOV 30, padding 1.15; optional spin 50 degrees/s via `SetSpin`. Call sites: `HUDController.luau` 976 and 1065, `GachaRevealController.luau` 1969, `GuideModal.luau` 61 (`{ kind = "Bait", id = ... }`), and `ManagementPanel` rows.

**In-hand / rod tip (`src/client/Controllers/FishingVisualController.luau` 244-394, `buildDanglingBait`):** clones the authored model (needs PrimaryPart), destroys WeldConstraints, anchors every part, `model:ScaleTo(BAIT_SCALE = 0.42)`, adds an Attachment `HookTop` at the root top, a Beam line from the rod `Tip` (`BAIT_LINE_LENGTH` 1.25), sway physics and spin `BAIT_SPIN_SPEED = 1.15` rad/s. Driven by the Player attribute `BaitId`. Fallback when no model: a Neon capsule coloured from `BAIT_FALLBACK_COLORS` (lines 102-108: Earthworm, KrillPaste, GlowingFirefly, SquidInkCapsule, StarlightRoe only; others use the rarity colour, Neon if rarity >= Rare). Baits do not use the `AmbientBob / Sway / Orbit` attributes (those apply only to `Workspace.Map.Decor`).

**Rarity colours (`src/shared/Config/Rarities.luau`, via `Kit.RarityColor`):** Common (205,208,214), Uncommon (88,212,96) green, Rare (56,150,255) blue, Epic (178,92,255) purple, Legendary (255,150,36) orange, Mythic (255,70,170) rose-magenta with an animated prismatic rim (`Kit.Prismatic`, `src/client/UI/Kit.luau` ~853-876). `Tokens.luau` holds no rarity colours.

**Visual language of the existing top baits:** tier is signalled by Neon accents and glow-coloured cores (Firefly: yellow-green Neon abdomen; Roe: Neon star plus gold sparkles plus pearlescent translucent roe), translucent glass/gel parts with `shine`, a small dark or neutral anchor part, 11-15 parts, silhouettes that read at icon size.

**What I built and dry-ran in the scratch copy (full text in `...\scratchpad\work\tools\studio\BuildGear.luau`):** `BAIT_ORDER` gains `"AmethystLure", "PhoenixEmber"` before `"StarlightRoe"` (matching `DisplayOrder`).
- **AmethystLure (Epic, purple), 15 parts incl. RootPart (14 voxels):**
  - gem: GemTip 0.16 cube deep violet (112,52,180); GemLow 0.34x0.2x0.34 twisted 45 deg, amethyst (178,92,255); GemMid 0.52x0.3x0.52 amethyst alpha 0.3 shine 0.25; GemMidTwist same size twisted 45 deg, facet (214,160,255) alpha 0.3 shine 0.25; GlowCore 0.24x0.34x0.24 Neon (238,196,255) inside the mid section; GemUp 0.36x0.2x0.36 twisted amethyst; GemTop 0.2x0.14x0.2 facet colour.
  - mount: Cap 0.3x0.1x0.3 gold (236,182,72); Eyelet 0.22x0.2x0.06 dark gold (176,124,40) for the line.
  - three raw Shards leaning from the foot: 0.12x0.38x0.12, 0.12x0.34x0.12 (deep), 0.12x0.3x0.12 (amethyst).
  - two Neon white Sparkles 0.07.
  - Bounds 0.85 x 1.30 x 0.78 (fits the 1.6-cube; largest dimension at least 0.8). Translucent parts: 2.
- **PhoenixEmber (Legendary, orange), 15 parts incl. RootPart (14 voxels):**
  - Base 0.7x0.1x0.7 twisted 45 deg dark gold (176,120,36).
  - EmberCore 0.44 cube Neon (255,150,36); FlameLow 0.32x0.26x0.32 Neon (255,112,28); FlameMid 0.2x0.26x0.2 Neon (255,206,80); FlameTip 0.1x0.22x0.1 Neon (255,244,200); one Neon Spark 0.07.
  - four gold Talons (240,184,64) 0.1 thick curling from base corners up and in over the ember (built from `CFrame.lookAt` between two points).
  - two Plumes 0.06x0.5x0.2 deep red-orange (222,70,40) and two PlumeTips 0.06x0.16x0.2 (255,190,60), swept out and up at 18 degrees.
  - Bounds 0.99 x 1.29 x 0.99. No translucent parts; four Neon accents plus core.
- `lune run tools/studio/dryrun_gear.luau` in the scratch copy printed ok for every bait check on both new ids: single Model with GeneratedBy / BaitId / RigVersion attributes, 15 parts incl. RootPart (limit 5..16), PrimaryPart RootPart invisible and sole anchored part, every other part welded to RootPart, nothing collides and only SmoothPlastic / Neon with no lights, size fits a 1.6-stud cube, root centred and sized to bounds; final line "BuildGear passed the dry run." (the "6 rods, 9 baits, 1 Bobber" assertions pass after changing the hard-coded 7 to 9).

### Inferences
- **(inferred)** The two designs are code-complete designs that pass the headless checks, not visually reviewed: a headless Lune dry run cannot show how Neon and the translucent amethyst facets look in a ViewportFrame or against water at 0.42 scale. A Studio screenshot of the Baits tab and a playtest cast (CLAUDE.md "How to verify a change in a playtest") is still required.
- **(inferred)** Tier hierarchy reads at a glance: Epic is purple with one Neon core and two sparkles; Legendary is orange with five Neon parts plus plumes; Roe stays rose-magenta / pearlescent with a gold star, so the three top tiers are distinct hues and increasing Neon density.
- **(inferred)** At `BAIT_SCALE = 0.42` the sparkles (0.07 studs) become about 0.03 studs, below visibility; the gem and flame bodies carry the silhouette. Increasing sparkle size to 0.1 would be safe within the 1.6-cube budget.
- **(inferred)** `BAIT_FALLBACK_COLORS` only matters if the model asset is missing; add `AmethystLure = (190, 120, 255)` and `PhoenixEmber = (255, 160, 50)` for parity (note Vent Shrimp and Mineral Geode already lack entries, so it is not strictly required). Rarity colour already provides a sensible fallback.
- **(inferred)** Roe's pearl/purple palette is close to the Amethyst Lure's purple. If the owner wants stronger separation, shift the Amethyst Lure toward a more magenta-violet and give Roe a different identity during its retune.

### Gaps
- Not verified in-engine: ViewportFrame look of Neon / translucent parts, spin, and the rod-tip rendering at 0.42 scale.
- No bait art exists in `assets/publish/README.md` or elsewhere that needs updating (grep), so there are no uploaded textures or icons to produce.
- I did not run `luau-lsp analyze` or `selene` on the scratch copy.
- The models only exist in Studio after BuildGear runs and the place is saved; I could not verify the Studio instance state (see Q5).

---

## Key question 5: Is Studio MCP available, and how is it addressed?

### Takeaway
The tooling is installed and documented. I did not call any MCP tool (instructed not to), so I cannot say whether a Studio instance is currently open. The person who builds the models should first call `list_roblox_studios`.

### Cited Findings
- `tools/studio/mcp_call.py` exists: a stdio client that launches `cmd.exe /c %LOCALAPPDATA%\Roblox\mcp.bat`, performs the handshake, and for `execute_luau` etc. calls the named tool; it can poll `list_roblox_studios` until the output contains `"id"`. Usage (CLAUDE.md "Studio MCP workflow"): `python tools/studio/mcp_call.py list_roblox_studios`; `execute_luau --args '{"studio_id":"<id>","datamodel_type":"Edit"}' --code-file tools/studio/BuildGear.luau`; `start_stop_play`, `get_console_output`, `screen_capture` likewise.
- `C:\Users\Admin\AppData\Local\Roblox\mcp.bat` exists and points at `...\Versions\version-9861e0afdbf343b9\StudioMCP.exe`, which exists (about 10 MB).
- `list_roblox_studios` takes no arguments and returns each instance's `id` (`studio_id`), `name`, `mode` and `state`. The id changes whenever Studio restarts or the place is re-saved (CLAUDE.md). Every other tool call needs that `studio_id`. The `mcp__roblox-studio__*` tool schemas are present in this session's tool list.
- Studio is the only way to materialise the models. Order for "rebuild from scratch" is `BuildGreybox`, `BuildEnvironment`, `BuildCreatures`, `BuildAbyssalAngler`, `BuildGear`, `ApplyStreaming` (CLAUDE.md); for new baits only `BuildGear` needs to run, because `place()` replaces only models it generated and skips hand-authored ones (BuildGear `place`, 847-876), so re-running it in an existing place is safe. Then save the place.
- Rojo must be connected for the Luau config edits to reach Studio before a playtest (CLAUDE.md verification steps); script edits are on disk only (the non-negotiable rule).

### Inferences
- **(inferred)** Required order for the owner's implementation: edit `Baits.luau` etc. on disk; `rojo serve`; `list_roblox_studios`; run `BuildGear.luau` via `execute_luau` in Edit mode; save the place; start a playtest; `DevCommand GrantGold`, buy / crate the baits, `Equip`, `GetCatchOdds`, `Cast`; screenshot the Baits tab (CLAUDE.md step 3-5). There is no DevCommand to grant a specific bait today; adding `GrantBait` would make the test faster (Q1).

### Gaps
- Not verified: whether Studio is open or the MCP server responds right now (by design).

---

# Implementation checklist (file by file)

**Required for the two baits to exist and pass the headless checks**
1. `src/shared/Config/Baits.luau`: add `AmethystLure` and `PhoenixEmber` to `Defs` (keep `id`, `name`, `rarity` first and in that order; omit `biome`; description must not contain the word "odds"); add both ids to `DisplayOrder` (line 121); decide crate entries (weights must still sum to 100, economy.luau:1576); decide Merchant pool entries (basePrice must equal `price` where one exists).
2. `tools/studio/BuildGear.luau`: add `BAIT_DESIGNS.AmethystLure` / `BAIT_DESIGNS.PhoenixEmber` and append the ids to `BAIT_ORDER` (569-577); update the header comment if it lists the baits.
3. `tools/studio/dryrun_gear.luau`: lines 321-322 (`#baitDefs == 7` and the message text) and 339 ("7 baits"), change to the new total (9 if both are added).
4. Run `tools/studio/BuildGear.luau` through Studio MCP in Edit mode and save the place (models do not exist until then; until then both baits show the rarity-coloured block fallback in `ModelPreview` and the capsule fallback at the rod tip).

**Required to avoid stale player-facing text**
5. `src/client/Controllers/HUDController.luau:1072` (footer); `src/client/UI/GuideModal.luau:58` (Chapter II body; "Roe works in ANY water" becomes a list of the three any-water baits); `src/client/Controllers/HubNpcController.luau:157` (tip) and optionally the subtitle at 147-151.

**Optional or design-dependent**
6. Reward wiring (only if used as rewards): `IndexRewards.luau`, `DailyRewards.luau`, `Quests.luau`, `Social.luau`; each has a bait-exists assertion.
7. `FishingService.luau` `describeModifiers` (332-353) display tweak for zero multipliers, and `suggestBait` policy so the Legend bait is not offered as the auto-fix.
8. `FishingVisualController.luau` `BAIT_FALLBACK_COLORS` (102-108).
9. QA: `GrantBait` in `DevService.Run`, `/admin bait <id> <amount>` in `AdminService.luau` and `Admin.LiveCommands` (`src/shared/Config/Admin.luau` 36-45).
10. Optional Option B (`minRarity`): `Baits.luau` `BaitDef`, `Creatures.luau` (`RarityRollContext` 34-38, `RollFactors` / `ComposeRollContext` 532-556, `GetRarityWeights`), `FishingService.BuildRollContext` 290-314 and `describeModifiers`, the hand-built contexts in `economy.luau` (about 1693-1717 and 1756-1766), and `MutationIndex.luau` 444-460.
11. Docs: `CLAUDE.md` GDD-deviations rows "Bait biome", "Gacha / bait prices" (state that three baits now work in any water, give the sim evidence) and the Layout/Config notes; `docs/GDD.md` section 5 (bait list, about lines 94-111). `tools/sim/economy.luau`: optionally add catch-odds cases for the new baits next to the existing ones (1631-1692); no required edit.

**Verification (CLAUDE.md commands)**: `rojo sourcemap default.project.json -o sourcemap.json`; `luau-lsp analyze --sourcemap sourcemap.json --definitions <globalTypes.d.luau> --base-luaurc .luaurc --no-strict-dm-types src`; `selene src`; `stylua src tools`; `lune run tools/sim/economy.luau`; `lune run tools/sim/longhorizon.luau --strict`; `lune run tools/studio/dryrun.luau`; `lune run tools/studio/dryrun_gear.luau`; `lune run tools/studio/dryrun_environment.luau`. Then the Studio playtest: confirm `[ReelItIn] Server ready`; from the Client datamodel call `Net.Invoke` for `BuyBait` / `BaitCrate` / `BuyMerchantBait`, `Equip`, `GetCatchOdds` (all three biomes, including bad input), `Cast`; screenshot the Baits tab and a cast with each bait.
