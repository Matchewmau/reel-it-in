# Reel It In: current-state audit (loop, progression, retention, monetization, live-ops)

Scope: read-only audit of the local working tree at `D:\CODE\reel-it-in` (branch `main`, with many uncommitted changes, 2026-12-11). "Sources" are repo files with line numbers. Two simulations were run: the project's own `lune run tools/sim/economy.luau` (unmodified), and a scratch long-horizon sim (`C:\Users\Admin\AppData\Local\Temp\claude\s\761479234171\scratchpad\longsim.luau`) that loads the same real config modules with the same shim as `economy.luau`. Its assumptions: 22 s per catch, 100% reel success, clear day, 50/50 biome, starter rod, greedy slot buys and then greedy 25k rod pulls with the best-luck rod equipped, and no quests, dailies, index rewards, blessings or bait. It ran 60 times over a 10 h horizon.

## 1. Moment-to-moment, session, and long-term loops (and where each stalls)

### Takeaway
The cast, bite, reel, catch loop is built and fair, but short and flat. A fail loses the bait and the fish, there is no skill reward beyond landing it, and a full backpack stops casting. The session loop (daily claim, offline payout, 3 dailies, fish, place or sell, buy) is in place. The long-term loop stops after about 1 to 2.5 h of play. Gold slots finish at about 60 to 72 min, every rod and ★5 can be bought within minutes after that, and the Fish Index completes at about 2 to 2.6 h. Nothing comes after that: no prestige, no new biome, and nowhere meaningful to spend Gold.

### Cited Findings
**Moment-to-moment (fishing)**
- Cast is rate-limited to 0.75 s. Casting is refused when the backpack holds 30 creatures ("Backpack full! Sell a fish or place one in your pond."). — [src/server/Services/FishingService.luau:145,160-162](src/server/Services/FishingService.luau); cap in [src/shared/Config/PondConfig.luau:51](src/shared/Config/PondConfig.luau)
- Everything (rarity, species, weight, mutation) is rolled server-side **at cast time**. Bait is consumed at cast (`profile.baits[equippedId] -= 1`). — [FishingService.luau:200-254](src/server/Services/FishingService.luau)
- An incompatible bait blocks the cast with an error and does not fall back ("Earthworm only works in Freshwater! ..."). — [FishingService.luau:204-208](src/server/Services/FishingService.luau)
- Bite delay is 2.0 to 5.0 s × rod `hookSpeed`, and 2.0 to 3.0 s on a player's very first catch. A bite stays valid for 75 s. — [FishingService.luau:50-54, 263-265](src/server/Services/FishingService.luau)
- The species and rarity are sent to the client on the Bite event, so the player knows what is on the line before reeling. This is a tension hook. — [FishingService.luau:293-298](src/server/Services/FishingService.luau)
- Reel difficulty per rarity: zone 0.38 down to 0.20, fish speed 0.35 up to 1.4, dash 0 to 50%, thrash 0 to 0.035, gain 0.30 down to 0.13. Rod `barSizeBonus` widens the zone, capped at 0.72. — [src/shared/Config/Rarities.luau:36, 41-175](src/shared/Config/Rarities.luau); applied at [FishingService.luau:257-259](src/server/Services/FishingService.luau)
- Minimum (perfect) reel time = (1 − startProgress)/gainRate. That works out to Common (1−0.35)/0.30 ≈ 2.2 s and Mythic (1−0.4)/0.13 ≈ 4.6 s. The server rejects any win faster than 85% of this. — [Rarities.luau:189-191](src/shared/Config/Rarities.luau); [FishingService.luau:55, 345-349](src/server/Services/FishingService.luau)
- A fail returns `caught = false`. The client shows "The line snapped!" or "It got away..." and grants nothing. The bait was already spent. — [FishingService.luau:341-343](src/server/Services/FishingService.luau); [src/client/Controllers/ReelController.luau:427](src/client/Controllers/ReelController.luau)
- A cast can be cancelled only while Waiting (the bait is still lost). — [FishingService.luau:310-321](src/server/Services/FishingService.luau)
- A catch pays no Gold. It adds the creature, marks discovery, updates stats (`catches`, `heaviestKg`, `mythicsCaught`) and fires `Catch`. Legendary/Mythic catches and any Colossal are announced server-wide. — [FishingService.luau:355-384](src/server/Services/FishingService.luau); `announce` flags in [Rarities.luau:139,161](src/shared/Config/Rarities.luau)
- A fresh catch leaps into the player's hands and auto-stows after 2.2 s. "Show Off" carries any unslotted creature, visible to everyone. — [src/server/Services/ShowcaseService.luau:1-29](src/server/Services/ShowcaseService.luau)
- No perfect-catch, combo, streak or mastery/XP system exists. A grep for `perfect|combo|streak|rebirth|prestige|xp|level` in `src` finds only the daily-login streak. — (grep over `src/**/*.luau`)

**Session loop**
- On join: offline earnings (below), daily-login button (pulses when claimable), 3 dailies, and the guide step in the sidebar. — [src/client/Controllers/HUDController.luau:1689-1710, 1785](src/client/Controllers/HUDController.luau); [src/client/Controllers/SidebarController.luau:367-368](src/client/Controllers/SidebarController.luau)
- Creatures are either slotted (passive income), sold for 40 s of their un-aura'd income, locked, or carried. `EquipBestPond` auto-slots. — [PondConfig.luau:106, 200-202](src/shared/Config/PondConfig.luau); handlers at [src/server/Services/PondService.luau:715-722](src/server/Services/PondService.luau)
- Pond income ticks every second × friend bonus × live Gold multiplier. — [PondService.luau:735-751](src/server/Services/PondService.luau)

**Long-term loop (the official sim, `tools/sim/economy.luau`, run today)**
- Minutes to afford each Gold slot (starter rod, 22 s/catch, keep the best and sell the rest): slot 4 (75,000) 3.9 min; slot 5 (375,000) 8.6; slot 6 (1,800,000) 17.4; slot 7 (9,000,000) 36.4; slot 8 (37,500,000) 72.5 min. Mean income factor from weight rolls is 5.05× base gold. — sim output; model at [tools/sim/economy.luau:412-461](tools/sim/economy.luau)
- Rarity rates at luck 1x are Common 52.09 / Uncommon 28.09 / Rare 12.90 / Epic 4.94 / Legendary 1.68 / Mythic 0.29%. At 5x luck, Mythic is 0.91% and Legendary 5.25%. — sim output
- Mutations: on a clear day, Albino 7.77% and Golden 2.99%. On a storm night, Storm-Charged 14.97%, Bioluminescent 4.22%, Albino 12.13% and Golden 4.89%, so 36% of catches are mutated. — sim output
- Rod gacha observed (pity included): Epic 6.26%, Legendary 1.76%, Mythic 0.31%. Going from ★1 to ★5 takes 30 duplicates. — sim output

**Long-term loop (scratch long-horizon sim, 60 runs, same configs)**
- First Epic: median 6.2 min. First Legendary: median 16.1 min. First Mythic: median 71.9 min. Slot 8 bought: median 61.6 min. — scratch sim
- Once slot 8 is bought, the greedy puller gets the Abyssal Trident at a median 61.8 min and the **Chronos Sovereign (Mythic) rod at a median 63.5 min**, i.e. within about 2 to 4 min of starting to pull. — scratch sim
- Income (median): 2,385 g/s at 10 min; 12,698 g/s at 30 min; 28,210 g/s at 60 min; 134,034 g/s at 2 h; 267,918 g/s at 4 h; 406,634 g/s at 10 h. Over the 10 h horizon the greedy player makes a mean of **391,438 rod pulls**. — scratch sim
- All 12 species discovered: median 125 min, mean 159 min. — scratch sim

### Inferences
- The gacha collapses as a progression gate at about the 1 h mark. At ~28k g/s a 25,000 pull costs under 1 s of income, so every rod and every star is effectively free from then on. On top of that, gold-only fusion gives a deterministic ★5 (section 2).
- With no prestige, rebirth or later biome, the "end game" after about 2 to 2.5 h is chasing rarer combinations (Colossal, Void-Touched Mythics) for a pond number that no longer buys anything.
- The fishing action has no skill expression beyond success or fail. The sim's 22 s cycle includes only about 2 to 5 s of actual reeling.
- The hard backpack cap (30) plus "cast refused" adds management interrupts. EquipBest and SellBulk soften it.

### Gaps
- Real reel success rates, travel time and actual cast cycle are unmeasured. Both sims assume 100% success and 22 s/catch. Analytics does not log reel fails (section 7).
- Neither sim includes guide, daily, index or quest rewards, blessings, weather or night mutations, or friend bonuses. All of these would speed progression up further.

## 2. Progression ladder and pacing

### Takeaway
The ladder is: 3 free slots, then 5 Gold slots (×150 GDD prices), then 2+2 Robux slots. Alongside it run 6 rods (one per rarity) with ★1 to ★5 via duplicates **or** pure Gold fusion, 5 baits with a 15-min featured deal and a crate, a 7-step guide, 3 dailies per day, a 7-day login ladder, 6 Fish Index milestones (up to +20% permanent luck), and 25% offline earnings for up to 2 h. Rewards and costs are fixed numbers, while income grows by orders of magnitude (weight^1.5 × rarity bands spanning 2 to 6,000 g/s × mutations up to 10x). The result is that every Gold-priced item stops mattering by about hour 1 to 2. The CLAUDE.md pacing numbers are stale.

### Cited Findings
**Pond slots**
- 3 free slots; Gold slots 4 to 8 at GDD 500 / 2,500 / 12,000 / 60,000 / 250,000 × `PriceScale` 150 (= 75k / 375k / 1.8M / 9M / 37.5M). Robux passes add +2 (199 R$) and +2 plus a Gold Aura (499 R$), for a maximum of 12 slots. — [PondConfig.luau:55-101](src/shared/Config/PondConfig.luau)
- The comment says the 150x pacing is "slot 4 ~6 min, 5 ~12, 6 ~24, 7 ~50, 8 ~1h45m", and CLAUDE.md's deviation table says "slot 4 ~5 min, 5 ~12, 6 ~24, 7 ~52, 8 ~108 min". Today's sim gives 3.9 / 8.6 / 17.4 / 36.4 / 72.5 min. — [PondConfig.luau:66-73](src/shared/Config/PondConfig.luau); [CLAUDE.md "GDD deviations" Slot prices row](CLAUDE.md); sim output

**Rods**
- There are 6 rods, exactly one per rarity. Driftwood is 1.0 luck, 1.0 weight, 0 mutation, 0 bar. At the top, Chronos is 5.0 luck, 2.2 weight, +30% mutation, +55% bar, hookSpeed 0.4, and unlocks Void-Touched. — [src/shared/Config/Rods.luau:43-114](src/shared/Config/Rods.luau)
- Stars: shards to next star are {2, 4, 8, 16}, +8% luck and +4% weight per star. Duplicates past ★5 refund 2.5k (Common) up to 500k (Mythic). — [Rods.luau:118-133](src/shared/Config/Rods.luau)
- Gacha: 25,000 per pull, 225,000 for 10, weights 45/30/17/6/1.7/0.3, pity Epic+ at 40. — [Rods.luau:145-170](src/shared/Config/Rods.luau)
- Because the Common tier contains only the starter Driftwood Rod, about 45% of pulls are duplicates of a rod the player already has. — [Rods.luau:44-54, 145-152](src/shared/Config/Rods.luau)
- **Fusion buys shards with Gold alone**: cost per shard = 10,000 × current stars × rarity order. — [src/server/Services/GachaService.luau:37, 130-205](src/server/Services/GachaService.luau)
  - Computed from that formula and ShardsToNext {2,4,8,16}, a full ★1 to ★5 costs 10k × order × 98 = 0.98M (Common) up to 5.88M (Mythic). All six rods to ★5 is about 20.6M.
  - This undercuts the 30-duplicate gacha path. It is not recorded in CLAUDE.md's deviation table.

**Baits**
- Earthworm and Krill cost 50 per 10. Firefly (2x Epic/Legendary, Freshwater) and Squid Ink (2x Bioluminescent and unlocks it, Saltwater) cost 15,000 per 5. Starlight Roe (4x Mythic, min 1.5x weight, unlocks Void) is crate-only in config. — [src/shared/Config/Baits.luau:35-90](src/shared/Config/Baits.luau)
- Crate is 20,000 with odds 34/34/15/15/2. New players get 25 of each starter bait. No bait means 0.75x luck. — [Baits.luau:94-112](src/shared/Config/Baits.luau)
- Featured merchant deal: rotates every 15 min through Firefly 12k, Squid 12k and Starlight Roe 40k (base 50k hard-coded in the service, not in config), 20% off, max 3 bundles. — [GachaService.luau:34-50, 241-330](src/server/Services/GachaService.luau)

**Guide chain (7 steps, one-time)**
- Steps: FirstCatch 2.5k → FirstPlace 2.5k → CatchFive 7.5k + 5 Firefly → FillPond (3) 7.5k → FirstSale 5k → FirstWish (rod pull) 10k + 5 Squid → ExpandPond 15k + 1 Starlight Roe. That totals 50,000 Gold. — [src/shared/Config/Quests.luau:48-101](src/shared/Config/Quests.luau)
- Steps count lifetime totals and complete in a chain. — [src/server/Services/QuestService.luau:113-143](src/server/Services/QuestService.luau)

**Dailies**
- 3 per UTC day from a pool of 10 (catch 10; 6 Freshwater; 6 Saltwater; 5 Uncommon+; 2 Rare+; 1 mutated; 2 at ≥2x weight; sell 5; earn max(20k, 300 s of income); 1 rod pull). — [Quests.luau:44, 104-195](src/shared/Config/Quests.luau)
- Rewards are max(flat 4k to 8k, 45 to 90 s of income), plus bait on 3 of them. The config comment says every daily must be completable alone in one session. — [Quests.luau:13-15, 103](src/shared/Config/Quests.luau); payout at [QuestService.luau:37-40](src/server/Services/QuestService.luau)

**Daily login**
- 7 days: Day 1 = max(2.5k, 45 s of income) up to Day 7 = max(20k, 240 s) + Free Rod Pull, with bait on days 2, 4 and 6. — [src/shared/Config/DailyRewards.luau:32-72](src/shared/Config/DailyRewards.luau)
- Resets at the UTC day, with a 48 h grace before the streak resets. The streak wraps (`effectiveStreak % 7 + 1`), so there is no escalation past Day 7. — [DailyRewards.luau:26-27, 95-112](src/shared/Config/DailyRewards.luau); [src/server/Services/DailyRewardService.luau:76](src/server/Services/DailyRewardService.luau)

**Fish Index**
- 6 milestones: 3 species → 10k + 5 Firefly; 6 → 35k + 5 Squid; all 6 Freshwater → 75k + 10 Firefly + 5% luck; all 6 Saltwater → 120k + 10 Squid + 5% luck; 9 → 150k + 3 Roe; all 12 → 500k + 5 Roe + 10% luck + Free Rod Pull. Total permanent luck is +20%. — [src/shared/Config/IndexRewards.luau:34-110](src/shared/Config/IndexRewards.luau)
- Gold is flat and does not scale with income. — same file

**Offline earnings**
- 25% of pond income for up to 2 h away (minimum 120 s), so at most the equivalent of 30 min of online income. — [PondConfig.luau:110-115](src/shared/Config/PondConfig.luau); [PondService.luau:616-635](src/server/Services/PondService.luau)

**Income formula and range**
- GoldPerSec = baseGold × ratio^1.5 × mutation × auras. — [src/shared/Config/Creatures.luau:517-526](src/shared/Config/Creatures.luau)
- Weight ratio is 0.75 to 6.0x, skewed (u^1.9 / rod weight), with a 1.5% Colossal at 7 to 12x. — [Creatures.luau:235-247, 487-499](src/shared/Config/Creatures.luau)
- Mutation multipliers run up to 10x (Void-Touched). — [src/shared/Config/Mutations.luau:48-130](src/shared/Config/Mutations.luau)

### Inferences
- The upper bound per fish, computed: Celestial Leviathan at 3,600 × 12^1.5 (≈41.6) × 10 is about 1.5M g/s for a single Colossal Void-Touched fish. Income has 5 to 6 orders of magnitude of headroom, while costs top out at 37.5M (slot 8). Flat prices cannot keep up.
- Gold-reward rewards that scale with income (quests, login) stay relevant. Flat ones stop mattering: Index Gold, and the Free Rod Pull, which is under 1 s of income after hour 1. The Free Rod Pull on Day 7 and at Index 12 therefore feels worthless to an established player.
- The real "walls" are RNG, not Gold: the first Mythic (median ~72 min at starter luck), the 2nd biome's Mythic for Index completion (median 125 min for all 12), and Void-Touched (needs Chronos or Roe). After the Chronos rod, which is effectively bought at about hour 1, these walls shrink further.
- There is no mid-to-late sink: no rebirth, no pond decoration, no upgrades beyond slots, and Robux slots 9 to 12 are the only remaining "expansion".

### Gaps
- The scratch sim ignores reel failure. Higher-rarity zones are smaller and fish faster, so real time to a first Mythic catch is longer than the time to roll one.
- How fast a real player re-equips the best rod and pulls is unknown, so the 63-min Chronos is an upper-bound-speed figure for a greedy optimizer.

## 3. Content variety and collection depth

### Takeaway
The content is thin. There are 12 species (6 per biome, exactly 1 per rarity per biome), 6 mutations (5 plus Normal), 2 biomes, 3 weather states plus day/night, 6 rods, 5 baits, 6 auras and 6 index milestones. A dedicated player discovers every species in about 2 to 2.6 h and owns every rod in about 1 h. Collection depth beyond species (species × mutation × Colossal) is tracked but not rewarded.

### Cited Findings
- Species: Freshwater River Minnow / Spotted Koi / Alligator Gar / Crystal Axolotl (Epic, Regeneration) / Thunderhead Catfish (Legendary, Static Surge) / Jade River Dragon (Mythic, Dragon's Hoard). Saltwater Clownfish / Pufferfish / Goblin Shark / Abyssal Angler (Epic, Lure Light) / Phantom Manta Ray (Legendary, Tidal Harmony) / Celestial Leviathan (Mythic, Cosmic Tide). — [Creatures.luau:253-395](src/shared/Config/Creatures.luau)
- Species are pooled per biome+rarity and picked uniformly. Each pool has exactly 1 species, so a rarity roll fully determines the species. — [Creatures.luau:400-415, 473-482](src/shared/Config/Creatures.luau)
- Mutations are Normal, Albino 1.5x (8%), Golden 2.5x (3%), Bioluminescent 4x (2.5%, night or unlock), Storm-Charged 6x (Rain 6%, Storm 15%; GDD/initial 0.5%/2%), and Void-Touched 10x (0.5%, Chronos or Roe only). The chance is capped at 90%. — [Mutations.luau:46-130](src/shared/Config/Mutations.luau)
- Weather: Clear (weight 48, 150 to 240 s), Rain (32, 240 to 420 s, +12% Rare+, 1.5x mutations), Storm (20, 240 to 360 s, +25% Rare+, 2x mutations). The same weather never repeats. — [src/shared/Config/Weather.luau:76-166](src/shared/Config/Weather.luau); [src/server/Services/WeatherService.luau:51-70](src/server/Services/WeatherService.luau)
- Day/night: one in-game day lasts 720 s; night runs from 18.5 to 5.5. — [Weather.luau:44-47](src/shared/Config/Weather.luau)
- The Fish Index tracks per-species catch count, personal best weight and discovered mutations, but milestones only count unique species. — [src/server/Services/IndexService.luau:1-6](src/server/Services/IndexService.luau); [IndexRewards.luau:146-155](src/shared/Config/IndexRewards.luau)
- Auras: Regeneration +15% to adjacent slots; Static Surge every 60 s a 5% chance to make a fish Storm-Charged; Dragon's Hoard +25% luck and +10% weight; Lure Light +12% Rare+; Tidal Harmony +8% per unique species; Cosmic Tide 2x income for 30 s every 300 s. — [PondConfig.luau:143-184](src/shared/Config/PondConfig.luau)

### Inferences
- **Weather is the norm, not an event.** From the weights and durations above (no-repeat Markov chain; computed, not measured), Rain and Storm take up about 71% of server time: about 29% Clear, 43% Rain, 28% Storm. Storm-Charged 6x at 15% therefore becomes routine, which flattens the "chase the storm" moment.
- The species × mutation space is 12 × 6 = 72 (×2 with Colossal), but no collection goal, reward or index page completion is attached to mutation variants. The longest-lasting goal type already present in the data is unused.
- One species per tier per biome means that after about 2 h there is no "new" creature to discover. Content additions (more species per tier, more biomes) would multiply discovery time almost linearly.
- 6 rods with 1 per tier means the rod "collection" is done in a single short session once income passes about 25k g/s.

### Gaps
- Visual variety per mutation (arc beams, coin particles) was not verified in play. Only config visual fields were read ([Mutations.luau:13-20](src/shared/Config/Mutations.luau)).

## 4. Onboarding (first 60 s / 5 min / 30 min)

### Takeaway
There is a structured early funnel: spawn at your own pond, a guide-step tracker with a waypoint beam for steps 1 to 3, a fast first bite, starter bait for both biomes, and a handbook. The guide chain ends after 7 steps (about the 5 to 10 min mark) and nothing replaces it. The handbook is not auto-shown. Biome/bait mismatch and the backpack cap are early friction points.

### Cited Findings
- Players spawn at their own pond, and fast travel (My Pond, Hub, River, Abyss, neighbours) has a 3 s cooldown. — [CLAUDE.md "Spawn + travel" deviation](CLAUDE.md); [src/shared/Config/Travel.luau:16](src/shared/Config/Travel.luau); [src/server/Services/TravelService.luau:112](src/server/Services/TravelService.luau)
- Guide step 1 text: "Catch your first creature (Travel > Freshwater River)". — [Quests.luau:50-55](src/shared/Config/Quests.luau)
- An animated guide beam shows for guide steps 1 to 3 only (`MAX_GUIDE_STEP = 3`), and a home-pond beacon appears when the player is more than 55 studs away. — [src/client/Controllers/WaypointController.luau:1-10](src/client/Controllers/WaypointController.luau)
- Starter loadout: 25 Earthworm (Freshwater) and 25 Krill (Saltwater), with Earthworm equipped. — [Baits.luau:94-96](src/shared/Config/Baits.luau)
- The first-ever bite comes in 2 to 3 s. — [FishingService.luau:52-53, 263-264](src/server/Services/FishingService.luau)
- A client-only guide NPC, "Captain Reed", stands at the **Hub** spawn pad, and vendor NPCs have speech bubbles. — [src/client/Controllers/HubNpcController.luau:1-12](src/client/Controllers/HubNpcController.luau)
- The 6-page "Angler's Handbook" covers Casting & Biomes, Bait Biome Rules, Reeling, Pond & Auras, Weather & Mutations, and Rods/Fusion/Index. — [src/client/UI/GuideModal.luau:1-4, 43-93](src/client/UI/GuideModal.luau)
  - The HUD creates it ([HUDController.luau:2831](src/client/Controllers/HUDController.luau)) and opens it only via `HUDController.OpenGuide` ([HUDController.luau:1496-1502](src/client/Controllers/HUDController.luau)). No first-join auto-open was found.
- The early guide rewards total 25k after steps 1 to 5 (exactly 1 rod pull), so step 6 (rod pull) is affordable straight from the guide. — [Quests.luau:48-101](src/shared/Config/Quests.luau); [Rods.luau:163](src/shared/Config/Rods.luau)
- 30-minute state (sims): about slot 6 to 7, income about 12.7k to 20.8k g/s, first Legendary median about 16 min. — official sim; scratch sim

### Inferences
- **First 60 s:** spawn at pond → read the sidebar step → travel to the river → cast → bite in 2 to 3 s → reel about 2 s. The first catch should land within about 30 to 60 s if the player finds Travel. Captain Reed is at the Hub, but players spawn at their pond, so he may not be seen early.
- **5 min:** guide steps 1 to 5 plus the first rod pull. ExpandPond (75k) lands at about 4 min (sim), so the whole guide can be done in about 5 to 8 min.
- **After the guide:** the sidebar shows only the 3 dailies. There is no "next goal" (next slot, next rod, the index target) as a guided objective. The longest stretch of play (minute 10 to 60) has no authored direction.
- Friction:
  - Earthworm is equipped by default, so the first Abyss cast is blocked with an error.
  - The backpack cap blocks casting at 30.
  - The beam stops after step 3.

### Gaps
- No device-simulator or playtest evidence was gathered (read-only audit). How long a real "first catch" takes, and whether the Travel button is discoverable, are untested.

## 5. Retention hooks: present vs. absent

### Takeaway
Present: 7-day login streak, 3 dailies, offline earnings, Fish Index milestones, weather/day-night, Starfall and Static Surge aura timers, neighbour blessing, friend-in-server bonus, catch announcements, server best catches, Show Off, and a 15-min rotating bait deal. Absent: visible persistent leaderboards (the server board exists but no UI calls it), timed or limited events, seasons, weekly goals, trading, gifting, co-op, invites/referrals, badges, notifications, and any long-term goal after about 2 h.

### Cited Findings
- **Login streak:** 7 days, 48 h grace, wraps after Day 7, Day 7 Free Rod Pull. — [DailyRewards.luau:26-72, 95-112](src/shared/Config/DailyRewards.luau)
- **Dailies:** 3 per UTC day, re-rolled at midnight UTC, reset timer shown in the sidebar. — [QuestService.luau:63-101](src/server/Services/QuestService.luau); [SidebarController.luau:367-368](src/client/Controllers/SidebarController.luau)
- **Offline earnings:** 25%, maximum 2 h. — [PondConfig.luau:110-115](src/shared/Config/PondConfig.luau)
- **Blessing:** feed a neighbour's pond once per 10 min (must be within 70 studs of their water) for +15% luck for 5 min for both players. — [PondConfig.luau:119-124](src/shared/Config/PondConfig.luau); [PondService.luau:506-563](src/server/Services/PondService.luau)
- **Friend bonus:** +5% luck **and** pond Gold per friend in the server, capped at +25%. — [src/server/Services/SocialBonusService.luau:10-11, 67-73](src/server/Services/SocialBonusService.luau); applied at [FishingService.luau:224](src/server/Services/FishingService.luau), [PondService.luau:746](src/server/Services/PondService.luau)
- **Server Best Catches:** in-memory top 5 by weight, cleared when the server ends. — [src/server/Services/BestCatchService.luau:16-62](src/server/Services/BestCatchService.luau); UI panel at [SidebarController.luau:442](src/client/Controllers/SidebarController.luau)
- **Persistent leaderboards** (heaviest kg, lifetime Gold, Mythics caught) live in OrderedDataStores with a `GetLeaderboards` remote. — [src/server/Services/LeaderboardService.luau:1-11, 39-49, 271-301, 336](src/server/Services/LeaderboardService.luau)
  - **No client code calls `GetLeaderboards`, and there is no `leaderstats`.** A grep of `src/client` for `GetLeaderboards|richest|mythics|leaderstats` returns nothing, so the boards are invisible.
- **Announcements:** Legendary/Mythic/Colossal catches and Legendary+ rod pulls are announced server-wide. — [FishingService.luau:375-384](src/server/Services/FishingService.luau); [GachaService.luau:90-93](src/server/Services/GachaService.luau)
- **Absent:** a grep of `src` for `trade|trading|invite|SocialService|PromptGameInvite|BadgeService|season|battle pass|limited|rebirth|prestige` returns no matches. Poaching and Pond Lock are config only, with `Enabled = false`. — [PondConfig.luau:126-137](src/shared/Config/PondConfig.luau)
- The weather timer is shown in the HUD (`WeatherEndsAt`), but there is no forecast or announced upcoming event. — [HUDController.luau:1580, 2895](src/client/Controllers/HUDController.luau)

### Inferences
- The D1 hooks (login, dailies, offline) exist. D7 and D30 hooks do not. The login ladder only loops, dailies scale weakly, and nothing is limited-time or seasonal to come back for.
- The social layer is mostly passive (bonuses for proximity). No mechanic needs or rewards cooperation or exchange, and there is no friend-invite loop for growth.
- Shipping a UI for the existing persistent leaderboards is the cheapest high-value fix. The data and server already exist.

### Gaps
- Whether the HUD shows the 25% offline payout beyond the toast, and whether a weekly or longer cadence was planned, was not documented anywhere found.

## 6. Monetization

### Takeaway
Monetization is not live. The 2 gamepasses (199/499 R$, +2 slots each) and 2 developer products (guaranteed-Epic pull, 10x lucky multi-pull) all have `id = 0`. Only the gamepasses have a UI (which toasts "isn't on sale yet"). The dev products have receipt handling but no purchase button. Because Gold inflates past every Gold-priced item within about 1 h, Robux→Gold-value products have little lasting value. Pond slots 9 to 12 are the only durable paid power.

### Cited Findings
- Gamepasses: PondExpansionI 199 R$ +2 slots; MasterAquarium 499 R$ +2 slots + `goldAura`. Both have `id = 0`. — [PondConfig.luau:81-99](src/shared/Config/PondConfig.luau)
- Ownership is checked with `UserOwnsGamePassAsync` and also granted on `PromptGamePassPurchaseFinished`. — [PondService.luau:566-596, 757-771](src/server/Services/PondService.luau)
- The HUD lists the passes. With `id == 0` it toasts "This expansion isn't on sale yet."; otherwise it calls `PromptGamePassPurchase`. — [HUDController.luau:1045-1066](src/client/Controllers/HUDController.luau)
- Dev products: `GuaranteedEpicPull` (1 pull) and `LuckyMultiPull` (10 pulls, first guaranteed Epic+). Both have `id = 0`. — [Rods.luau:154-157](src/shared/Config/Rods.luau)
- `ProcessReceipt` records the purchase id, grants, `SaveNow`, and only then returns Granted. — [GachaService.luau:364-402, 414](src/server/Services/GachaService.luau)
- There is **no `PromptProductPurchase` anywhere in `src/client`**. — grep
- The `goldAura` flag appears only in HUD subtitle text. No client renderer reads it. — grep `goldAura|GoldAura` in `src/client` matches only `HUDController.luau`
- Odds are published in the shop UI and pity is 40 pulls, consistent with the CLAUDE.md rule. — [Rods.luau:144-167](src/shared/Config/Rods.luau)

### Inferences
- Missing standard Roblox-fishing/tycoon products include:
  - luck or gold multiplier passes
  - server-wide luck boosts (which also have social value)
  - auto-reel / auto-fish or extra-bait passes
  - backpack expansion
  - a VIP or starter pack
  - cosmetic rod skins and pond decor
  - premium bait bundles
- Paid rod pulls stop making sense once Gold pulls cost under 1 s of income, at about hour 1 (scratch sim). They only carry value in the first hour.
- The Master Aquarium's advertised Gold Aura VFX is not rendered, so the 499 R$ pass would currently under-deliver on its description.

### Gaps
- No pricing research, conversion targets or Robux price rationale exists in the repo beyond GDD numbers.

## 7. Live-ops and analytics readiness

### Takeaway
LiveConfigService reads only 3 global multipliers (Luck, Gold, Mutation; clamped 0.25 to 10x) from ConfigService, with live refresh. That is enough for "2x weekend" boosts and nothing else: no event content, schedules, rotations or experiments. AnalyticsBridgeService logs a 6-step onboarding funnel, Gold sinks, and 3 custom events. It misses the dominant Gold sources and the core-loop health metrics, and its funnel order differs from the guide order.

### Cited Findings
- **LiveConfig:** keys `LuckMultiplier`, `GoldMultiplier`, `MutationMultiplier`, clamped [0.25, 10], defaulting to 1.0. It refreshes on `UpdateAvailable`. — [src/server/Services/LiveConfigService.luau:7-8, 16-30, 46-75](src/server/Services/LiveConfigService.luau)
- **Where those multipliers apply:**
  - Luck applies to casts ([FishingService.luau:225](src/server/Services/FishingService.luau)).
  - Mutation applies to the mutation bonus ([FishingService.luau:227](src/server/Services/FishingService.luau)).
  - Gold applies **only to the pond income tick** ([PondService.luau:746-748](src/server/Services/PondService.luau)), not to sells, quests or daily rewards.
- No replicated attribute exposes the live multipliers to clients, and LiveConfigService sets none. — [LiveConfigService.luau](src/server/Services/LiveConfigService.luau)
- **Analytics funnel:** 1 FirstCast, 2 FirstCatch, 3 FirstPondSlot, 4 FirstSell, 5 FirstSlotExpansion (BuySlot), 6 FirstRodPull. — [src/server/Services/AnalyticsBridgeService.luau:30-37](src/server/Services/AnalyticsBridgeService.luau)
  - The guide order puts the rod pull (step 6) **before** ExpandPond (step 7), and it has no "Cast" step. — [Quests.luau:85-100](src/shared/Config/Quests.luau)
- **Economy events:** sinks are logged for BuySlot, RodPull, BuyBait, BaitCrate, MerchantBuy and RodFuse. Sources are logged only for Sell and DailyClaim. — [AnalyticsBridgeService.luau:39-46, 133-149](src/server/Services/AnalyticsBridgeService.luau)
  - The pond income tick, quest rewards, index rewards, offline earnings and gacha overflow refunds are **not** logged as sources. Those grants go through `DataService.AddGold` without a GameEvent: [PondService.luau:749](src/server/Services/PondService.luau), [QuestService.luau:55](src/server/Services/QuestService.luau), [PondService.luau:625-626](src/server/Services/PondService.luau), [GachaService.luau:82-84](src/server/Services/GachaService.luau).
- **Custom events:** MythicCatch, ColossalCatch, NeighborBlessing. — [AnalyticsBridgeService.luau:151-162](src/server/Services/AnalyticsBridgeService.luau)
- **Not logged:** reel fail/escape, cast-to-catch success rate, session length, bait-biome mismatch errors, backpack-full blocks, quest completions, index claims (`IndexClaim` fires but has no analytics hook), Robux purchases. — [AnalyticsBridgeService.luau:120-163](src/server/Services/AnalyticsBridgeService.luau); [src/server/Util/GameEvents.luau:9-45](src/server/Util/GameEvents.luau)

### Inferences
- With the main source (pond income) unlogged, the economy dashboard will show sinks far larger than sources and be misleading.
- With no reel-outcome logging, the difficulty of the core skill moment can't be tuned from live data.
- LiveConfig cannot run a weekend event with content (a special weather, a limited species, a featured bait). It can only scale three numbers.

### Gaps
- Whether ConfigService keys are actually defined in Creator Hub cannot be determined from the repo.

## 8. GDD intent vs implementation; "Not built yet" and deviations

### Takeaway
The GDD core is implemented: slots, rarity rates, the weight/income formula, 6 mutations, 12 species with all 6 auras, 6 rods with stars and gacha, 5 baits, and blessing. Several CLAUDE.md "Not built yet" items now exist in the working tree but are still listed as missing. Still unbuilt from the GDD: poaching and pond locks, the Appraiser's "appraise" action, live Robux products, the Gold Aura VFX, and keyframed creature animations. Two notable deviations are not recorded in CLAUDE.md's deviation table: gold-only rod fusion, and the stale pacing numbers.

### Cited Findings
- **GDD core loop:** "Cast Rod + Bait → Skill Reeling Minigame → Catch Creature ... → Place in Personal Pond ... → Roll Rod & Bait Gachas → Expand Pond & Flex/Interact". — [docs/GDD.md:7](docs/GDD.md). All stages exist in services (sections 1 and 2).
- **"Not built yet" (CLAUDE.md:207-209)** lists Pufferfish inflate, rotating merchant stock, rod fusion UI and audio. All four now exist:
  - Pufferfish inflate spring: [PondVisualController.luau:51-52, 316-317, 621-624](src/client/Controllers/PondVisualController.luau)
  - 15-min merchant rotation: [GachaService.luau:34-50, 241-330](src/server/Services/GachaService.luau)
  - FuseRod handler plus HUD button: [GachaService.luau:136-205](src/server/Services/GachaService.luau); [HUDController.luau:670](src/client/Controllers/HUDController.luau)
  - AudioController plus 26 sound definitions: [src/shared/Config/Audio.luau:75-261](src/shared/Config/Audio.luau); [src/client/Controllers/AudioController.luau:1-4](src/client/Controllers/AudioController.luau)
  - These files are uncommitted per git status.
- **Still missing per the GDD:**
  - Poaching, Poacher's Net / Master Net, Pond Locks / Electric Fences ([GDD.md:41](docs/GDD.md); disabled at [PondConfig.luau:130-137](src/shared/Config/PondConfig.luau)).
  - The "Appraise massive/mutated catches" action ([GDD.md:20](docs/GDD.md)). Only an NPC title "[Appraise & Sell]" exists ([HubNpcController.luau:121-123](src/client/Controllers/HubNpcController.luau)).
  - Robux guaranteed-Epic / 10x pulls in UI ([GDD.md:97](docs/GDD.md); section 6).
  - The Master Aquarium Gold Aura VFX ([GDD.md:36](docs/GDD.md); section 6).
  - Keyframed `AnimationTrack` support ([GDD.md:120](docs/GDD.md)). No `LoadAnimation`/`AnimationTrack` appears in `src/client`.
- **GDD rod "+15% reeling bar" (Tidebreaker only)** became progressive across all rods (+10% up to +55%). — [Rods.luau:62-109](src/shared/Config/Rods.luau); recorded in CLAUDE.md deviations
- **Weight roll, Storm-Charged chances and weather durations** were raised versus the GDD/initial values; the old values are kept in comments. — [Creatures.luau:235-244](src/shared/Config/Creatures.luau); [Mutations.luau:105](src/shared/Config/Mutations.luau); [Weather.luau:80-142](src/shared/Config/Weather.luau)
- **Unrecorded or stale deviations:**
  - Gold-only rod fusion ([GachaService.luau:130-205](src/server/Services/GachaService.luau)) is not in the CLAUDE.md deviations table.
  - The slot-pacing numbers in CLAUDE.md and in [PondConfig.luau:71-72](src/shared/Config/PondConfig.luau) are stale versus today's sim (section 2).
  - The Starlight Roe merchant price (50k base / 40k sale) is hard-coded in the service rather than in `Baits.luau` ([GachaService.luau:46-50](src/server/Services/GachaService.luau)), contrary to the "no magic numbers" convention in CLAUDE.md.
- **Recorded deviations** (CLAUDE.md table): the Basin map replacing the hub island + ocean pier, the Travel menu, Show Off, quests, Server Best Catches, offline earnings, strict bait biome, the Fish Index, luck scaling and slot ×150. — [CLAUDE.md "GDD deviations"](CLAUDE.md)

### Inferences
- The GDD is a vertical-slice document (12 species, 1 rod per tier) with no long-term meta. Most retention scaffolding (dailies, login, index, leaderboards, analytics) was added beyond it. What is still missing is a post-2-hour layer: rebirth/prestige, new biomes, events, trading.

### Gaps
- The README and docs/HOW_IT_WAS_MADE.md were not checked line by line for other claims.

## 9. Game-feel (juice) state

### Takeaway
The juice layer is substantial for a prototype:
- camera shake, FOV punches and flashes
- floating +Gold text
- a spectacle banner for rare catches
- a 2,251-line gacha reveal
- spatial audio with 26 SFX and ambience loops
- weather VFX with lightning, and a waterfall VFX
- a catch leap / Show Off

The gaps:
- no music
- no character cast/reel body animation
- creatures are first-pass blocky models with no per-species idle animation
- a failed reel gets only a toast
- the catch moment has no gameplay reward layer (perfect/streak)

### Cited Findings
- Camera: trauma-based shake, FOV, flashes, reduced-motion support. — [src/client/Controllers/CameraController.luau:1-3](src/client/Controllers/CameraController.luau)
- Floating world text for +Gold, aura procs and blessings, pooled and distance-culled. — [src/client/Visual/FloatingText.luau:1-10](src/client/Visual/FloatingText.luau)
- Spectacle banner for rare catches and milestones, queue max 4. — [src/client/UI/SpectacleBanner.luau:1-4](src/client/UI/SpectacleBanner.luau)
- Audio:
  - Sounds: CastWhoosh, BobberPlop, splashes, BiteAlert, ReelLoop, Catch tiers, CoinGain, UI, Blessing, QuestComplete, Thunder, gacha stages, and 4 ambience loops. — [Audio.luau:75-261](src/shared/Config/Audio.luau)
  - A `Music` bus is defined, but there are no music tracks. — [Audio.luau:6, 33](src/shared/Config/Audio.luau)
  - It uses `Sound`/`SoundGroup` (the "SoundGroups" header) rather than Roblox's newer Audio API. — [Audio.luau:1-4](src/shared/Config/Audio.luau)
- Settings: volume sliders and toggles for shake/flash, floating gold, waypoint beam, rare banners and low VFX. — [src/client/UI/SettingsModal.luau:1-4](src/client/UI/SettingsModal.luau)
- Not built: the character cast/reel animation ("the rod is posed, the body is not"), and per-species idle animations. Models are a first pass of 8 to 64 parts. — [CLAUDE.md:207-209](CLAUDE.md)
- Failed reel feedback is only a "bad" toast. — [ReelController.luau:427](src/client/Controllers/ReelController.luau)

### Inferences
- The biggest juice gap at the core moment is the body animation on cast and reel, plus fail feedback. The "first Mythic" and gacha moments are already well served.
- Music (calm, and a storm/night variant) is a cheap atmosphere win, given the bus already exists.

### Gaps
- None of the VFX or audio was observed in a playtest (read-only, no Studio MCP). The quality and loudness of the library sound ids are unverified.
