# Roblox rebirth / prestige systems and permanent-upgrade shops (research notes, 2026-12-17)

Scope: how successful Roblox experiences design rebirth / prestige and permanent-upgrade shops, plus what Roblox's own docs and the DevForum recommend. For "Reel It In" (6-player fishing / creature-collecting pond tycoon; Tide Reset pays Tide Pearls = floor(sqrt(Gold this run / 1M)) into 4 flat upgrades). These are reference examples to learn from, not designs to copy.

Source quality warning: almost all per-game detail comes from fan guides (Beebom, Pro Game Guides, holdtoreset, Gamertweak, Sportskeeda, rosenberryrooms, bloxodes) and Fandom wikis. Those sites frequently disagree with each other and go stale after updates. The Fandom wiki for Miner's Haven refused automated fetch (HTTP 402) and a Fisch progression guide (VGC) returned 403, so some items below rest on search-result summaries rather than a full page read. Marked "(uncertain)" where that applies.

## 1. What top Roblox simulators and tycoons give on rebirth / prestige (what persists, what unlocks, currencies, separate shop or not)

### Takeaway
Big Roblox games split into three patterns: (a) a small, fixed number of rebirths that act as milestone gates (each one unlocks features, worlds and a flat stat boost) and do not reset collections (Pet Simulator 99); (b) a repeatable rebirth that pays a separate currency spent in a dedicated, capped shop of permanent quality-of-life / capacity upgrades (Grow a Garden's Garden Coin shop, Tap Simulator's Gem upgrades); (c) no reset at all, with long-term progression carried by levels, gear milestones, a per-area bestiary and rare consumable upgrade items (Fisch, Bee Swarm Simulator). None of the documented examples resets the player's collection (pets / fish / bees); they reset the soft currency and area progress.

### Cited Findings

**Pet Simulator 99 (BIG Games) - milestone rebirths, no separate shop**
- A rebirth is done at a Golden Cat Rebirth Shrine located in a specific area; pressing "Rebirth!" resets coins and area progress, while pets and unlocks are kept — [holdtoreset, published 2024-04-22, updated 2026-10-21](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Rebirths 1-8 each grant +75% pet strength (Rebirth 9's list does not include it) — [holdtoreset](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Each rebirth also hands out a bundle of consumables (keys, diamonds, gift bags, mini chests, spin tickets) that grows with rebirth number, e.g. 10,000 diamonds at Rebirth 1, 100,000 at Rebirth 4, a 500k Bag of Diamonds at 7-9 — [holdtoreset](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Rebirths are capped (9 listed); one wiki-style page calls Rebirth 9 the current cap and describes modern rebirths as milestones that keep progress — [bloxodes](https://bloxodes.com/wiki/pet-simulator-99/rebirths). Conflict: holdtoreset's intro says 7 rebirths "as of Update 9" while listing 9 (the page is internally inconsistent) — [holdtoreset](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Rebirth 1 is in Area 25 — [Roblox Den](https://robloxden.com/game-codes/pet-simulator-99/guides/pet-simulator-99-how-to-rebirth)

**Grow a Garden - "Garden Ascension" with a separate Garden Coin shop**
- Ascension is done at an Ascension NPC in the lobby; the first requires 1 trillion Sheckles plus a fruit with a specific mutation (example: Elder Strawberry with Wet Aurora), and later ascensions can require up to three Prismatic fruits — [Beebom, updated 2025-08-30](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide)
- Each ascension pays 10 Garden Coins and costs all your Sheckles — [Beebom](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide). Conflict: one source says 5 coins per ascension (search summary of [Sportskeeda](https://widgets.sportskeeda.com/roblox-news/how-get-garden-coins-grow-garden), uncertain)
- Kept: pets, cosmetics, seeds and gear, with a 24-hour cooldown between ascensions (uncertain; from guide summaries) — [Pro Game Guides](https://progameguides.com/roblox/how-to-rebirth-in-grow-a-garden-garden-ascension-guide/), [Beebom ascend guide](https://beebom.com/grow-a-garden-ascend-guide-how-to-rebirth)
- Conflict: a GameBoost guide says that after a September 9, 2025 update ascension only spends the 1T required and keeps the rest of your Sheckles; other guides still say all Sheckles are lost — [GameBoost](https://gameboost.com/blog/what-is-garden-ascension-in-grow-a-garden) vs [Beebom](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide)
- The Garden Coin shop sells only capacity upgrades, each with a purchase cap: Save Slot Upgrade 50 coins (+1 plot slot, max 1); Egg Capacity 20 (+1 egg slot, max 5); Pet Inventory 20 (+10 slots, max 5); Cosmetic Inventory 10 (+10, max 5); Plant Inventory 20 (+10, max 5) — [Beebom](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide)

**Tap Simulator: Reborn - rebirth pays a second currency used for permanent upgrades**
- Coins buy eggs, area unlocks and rebirths; each rebirth pays Gems and raises the tap multiplier; Gems fund upgrades (tap boosts, auto-tapping, double jump) that stay after a rebirth; Tokens are a separate paid currency — [bloxodes](https://bloxodes.com/wiki/tap-simulator-reborn/currencies)
- Guides describe a "Rebirth Shrine" upgrade path alongside Auto Clicker and Luck, with a recommended order that shifts from Auto Clicker / Luck early to Rebirth Shrine later — [rosenberryrooms, Dec 2026](https://www.rosenberryrooms.com/tap-simulator-reborn-guide-tips-tricks-progress-faster/) (fan guide; uncertain)

**Miner's Haven (tycoon) - many "lives" with life-gated "Reborn" items (data mainly from community-mod patch notes, 2020-2021)**
- In the "Miner's Haven Reincarnation" mod, a daily restocked market sells Reborn items for shards, with the stock depending on your current life; unwanted Reborn items can be salvaged for shards — [DevForum, April 2020](https://devforum.roblox.com/t/miners-haven-reincarnation-4-5-2020/511714)
- On rebirth, players get a chance at a rare ("decimal rarity") Reborn item: 0.5% guaranteed, scaling as sqrt(lives skipped / 5) up to 2% — [DevForum](https://devforum.roblox.com/t/miners-haven-reincarnation-4-5-2020/511714)
- Rebirth price grows with life count (the cap was raised so the max price is reached at life 80,000 instead of ~47,000); a late crafting type ("Superstitious" items) needs the 2nd sacrifice and life 1k+ — [DevForum](https://devforum.roblox.com/t/miners-haven-reincarnation-4-5-2020/511714)
- A later mod (Miners Haven Reconstructed) renamed Reborn items "Prestigious" items, "essentially the same thing, except color and name change" — [DevForum MHR Launch Update](https://devforum.roblox.com/t/mhr-launch-update-v1/843993)
- Note: these are community-mod notes, not the original game; the official Miner's Haven Fandom page could not be fetched (HTTP 402).

**Fisch (fishing, the closest genre peer) - no rebirth found; progression = levels + rods + bestiary + relics**
- I found no source describing a prestige / rebirth system in Fisch; instead the level cap has been raised repeatedly (1,000 -> 1,500 in v1.53, Oct 11 2025, with milestone rewards; later guides say 2,000) — [ofzenandcomputing](https://www.ofzenandcomputing.com/fisch-max-level-1500-rewards/), [rblxguide](https://rblxguide.com/games/fisch/updates/level-rewards-guide). One guide says players at 1,000 did not get XP rolled over when the cap rose — [rosenberryrooms](https://www.rosenberryrooms.com/all-fisch-level-rewards-up-to-1500-guide/) (uncertain; sources conflict on the cap)
- Level milestones grant gear and titles, e.g. level 1,000 = Seraphic Rod (also listed with the Airboat and "Titan of the Waters" title) — [rblxguide](https://rblxguide.com/games/fisch/updates/level-rewards-guide)
- Each location has its own Bestiary recording rarity, preferred bait, weather, season and time of day — [Beebom Fisch wiki](https://beebom.com/fisch-wiki/)
- Enchanting unlocks at level 30; Enchant Relics are bought from Merlin (11,000 C$ each) and offered at the Keepers Altar at night; rarer relic types exist (Exalted ~1/2000 drop) — [Destructoid enchant guide](https://destructoid.com/fisch-roblox-enchant-guide), [PCGamesN](https://www.pcgamesn.com/fisch/enchant)
- Guides advise saving relics for one long-term rod because they are scarce; "every time you get a new rod, it will feel like a major milestone" — [Beebom best enchants](https://beebom.com/fisch-best-enchantments/amp/), [Destructoid beginners guide](https://www.destructoid.com/fisch-roblox-beginners-guide/)
- Volcano content is gear-gated, not prestige-gated: Roslit Volcano (cave in Roslit Bay) can only be fished with the Magma Rod (Orc NPC quest) or Reinforced Rod; it has 8 fish and completing its bestiary grants the Lava Bobber — [Gamezebo](https://www.gamezebo.com/walkthroughs/fisch-roslit-volcano/), [Fisch Fandom: Roslit Bay](https://fisch.fandom.com/wiki/Roslit_Bay)
- Volcanic Vents is a separate area below Mariana's Veil, with 10 fish (100% bestiary target), a Volcanic Rod sold there for 300,000 C$ and a Glimmerfin Suit — [Pro Game Guides](https://progameguides.com/roblox/all-10-fishes-in-volcanic-vents-100-bestiary-fisch/), [DroidGamers](https://www.droidgamers.com/guides/fisch-volcanic-vents/) (fan guides; uncertain)

**Bee Swarm Simulator - no rebirth; permanent progress via hive slots and badges**
- A hive starts with 25 slots; 25 more can be bought (max 50), with exponentially rising prices — [Bee Swarm Wiki: Hive Slot](https://bee-swarm-simulator.fandom.com/wiki/Hive_Slot)
- Non-event badges give Tickets and a permanent boost; the top quest badge (Grandmaster, 5,000 quests) gives x2.25 Capacity and 40 Tickets — [Bee Swarm Wiki: Badges](https://bee-swarm-simulator.fandom.com/wiki/Badges), [techwiser](https://techwiser.com/bee-swarm-simulator-badges-list/)
- Quests are described as "not necessary for progression, but are highly recommended" — [Bee Swarm Wiki](https://bee-swarm-simulator.fandom.com/wiki/Bee_Swarm_Simulator) (search-summary quote)

**Mining Simulator 2** — only low-quality pages found: rebirth resets coins (and possibly depth) and pays tokens spent in a "rebirth shop" — [Pro Game Guides](https://progameguides.com/roblox/how-to-rebirth-fast-in-roblox-mining-simulator-2/) (snippet only; contents of the shop not confirmed)

### Inferences
- The two strongest patterns for a collection game are: keep the collection, reset the money; and pay the prestige currency into capped, capacity / QoL / convenience upgrades rather than open-ended multipliers. Grow a Garden's shop is notable in that it contains only capacity upgrades, each with a small max count, so the shop can be "completed".
- PS99 shows a second model worth considering alongside a shop: each prestige tier is a named milestone that unlocks a feature (auto-hatch, teams, mastery, new world), so rebirths double as the content-gating spine.
- Fisch, the closest genre comparison, gets long-term depth without a reset: levels with milestone gear, a per-area bestiary, gear-gated volcanic areas and a scarce consumable (relics) that upgrades one item. A fishing game's second shop could borrow the "scarce upgrade token for a chosen rod" idea instead of more flat stats.

### Gaps
- Retail Tycoon 2, Restaurant Tycoon 2 and Lumber Tycoon 2 were not researched in depth (no reliable source found within the budget); I could not confirm whether they have rebirth at all.
- "Anime-style rebirth tokens shops" were not covered with a specific sourced example.
- Original Miner's Haven rebirth details (life-gated Reborn items, skips) only came through mod patch notes; the official wiki page was unreachable.
- Mining Simulator 2's rebirth shop contents and prices are unconfirmed.
- Whether Grow a Garden ascension resets all Sheckles or only the 1T requirement is contested between sources.

## 2. Rebirth milestone unlocks, rebirth-gated zones, and ties to new areas

### Takeaway
PS99 is the clearest public example: each rebirth number unlocks named systems and, at R4 and R8, a whole new world; the rebirth shrine itself is placed at a fixed area number, so rebirths and map progress are the same ladder. Fisch gates its volcanic areas by gear and quests rather than by prestige.

### Cited Findings
- PS99 unlocks by rebirth: R1 (Area 25) teleport + Castle Key (Spinny Wheel, Trading Plaza, Huge-A-Tron); R2 (Area 50) Clans, Auto Hatch, huge pets from the top egg; R3 (Area 75) Pet Teams, Enchant Loadout, Index Rewards; R4 (Area 99) Ultimates, Mastery, access to World 2 (Tech World); R5 (Area 125) Secret Pet hatching, Area Quests, Shiny Chance Boost; R6 Charged and Golden Eggs; R7 Ultimate recharge +30%, Ultimate XP +25%; R8 (Area 199) Black Hole access to the Void World — [holdtoreset](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Tech World requires Rebirth 4 — [DotEsports](https://dotesports.com/?p=1152229); Elemental World requires Rebirth 9 — [Ginx](https://www.ginx.tv/en/pet-sim-99-elemental-world); Secret pets need Rebirth 5 — [Gamertweak](https://gamertweak.com/unlock-get-secret-pets-in-pet-simulator-99)
- Miner's Haven (mod notes): the Reborn-item stock depends on your current life; late crafting needs life 1k+ and the 2nd sacrifice — [DevForum](https://devforum.roblox.com/t/miners-haven-reincarnation-4-5-2020/511714)
- Fisch: Roslit Volcano needs the Magma or Reinforced Rod; full bestiary there awards the Lava Bobber — [Gamezebo](https://www.gamezebo.com/walkthroughs/fisch-roslit-volcano/); enchanting is gated at level 30 — [Destructoid](https://destructoid.com/fisch-roblox-enchant-guide)
- Fisch's first live event erupted the Roslit Volcano; fishing the lava still needs a specific enchant (Invincible Exalted) or the Magma Rod (uncertain, search summary) — [findingdulcinea](https://findingdulcinea.com/roblox-fisch-ashclaw-update-boss-details)

### Inferences
- Reel It In already gates the Hot Springs at Tide 1 (a PS99-style milestone). Extending that into a ladder (Tide N unlocks a named feature or area, shown in the Tide page before the reset) follows the most-documented pattern.
- The rewards PS99 attaches to rebirths are mostly convenience and system unlocks (auto-hatch, teams, loadouts, teleport), which fit Reel It In's rule that Robux never buys Luck/odds; prestige can own those convenience features instead.
- Fisch's "complete this area's bestiary -> get an item" pattern ties a new area to collection, which matches the existing Fish Index.

### Gaps
- No source found on how PS99 sized the gap between rebirths or on player time per rebirth.
- No data found on how rebirth-gated zones affect retention compared with level- or gear-gated zones.

## 3. Roblox Creator Docs / DevForum guidance on retention, core loop, progression and prestige pacing; monetization fairness

### Takeaway
Roblox's official docs never mention rebirth or prestige directly. They frame retention as D1 = core loop + onboarding, D7 = progression system (short- and long-term goals, balanced pace), D30 = "ending system" (what players do after main objectives) plus regular content and social systems. A prestige loop belongs in the D7/D30 layers. For money, the binding rule is the paid-random-items policy (odds shown, updated live when boosts apply; PolicyService restrictions extend to items bought with paid currency).

### Cited Findings
- The core loop is "the actions users repeat... to make progress in a single session"; improve it by making steps clear and fun, balancing challenge, and rewarding completion with feedback, currency, items and achievements — [Roblox Creator Docs: Retention](https://create.roblox.com/docs/production/analytics/retention)
- First-time experience: brief tutorial or tooltips, a "joyful moment" after the first loop, preview progress available from repeating the loop, and reach the fun "ideally in 5 minutes or less" — [Retention](https://create.roblox.com/docs/production/analytics/retention)
- D7 retention is tied to the progression system: short-term goals for "instant gratification and feedback" and long-term goals that give direction "over an extended period of time"; fast progression can exhaust content while slow progression frustrates; measure level distribution and time-to-next-level — [Retention](https://create.roblox.com/docs/production/analytics/retention)
- D30 retention is tied to the "ending system" (what's available after main objectives / higher levels): ship smaller updates every 2-4 weeks and larger features every 2-3 months, and add social mechanics such as trading, parties, guilds, tournaments and leaderboards — [Retention](https://create.roblox.com/docs/production/analytics/retention)
- The core loop page defines a progression engine as part of the core loop; without it "a game becomes repetitive, boring, and shallow" — [Roblox Creator Docs: Core loops](https://create.roblox.com/docs/production/game-design/core-loops)
- A 2026 Roblox newsroom post on discovery says games that build long-term player value through retention, co-play and spend get more opportunity — [Roblox Newsroom, June 2026](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox) (from search summary)
- Paid random items: show possible outcomes with numerical odds; the policy covers items bought with Robux directly or with paid in-game currency, and includes probability modifiers (luck boosts, pity); boosted odds must update dynamically to show true odds; `ArePaidRandomItemsRestricted` from `PolicyService:GetPolicyInfoForPlayerAsync()` blocks such users from paid random generators, including via Robux-bought currency, and Roblox suggests direct-purchase shops as the alternative — [Roblox Creator Docs: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- DevForum opinion (Oct 2021, no data): pros of rebirth = gives players a goal, may increase playtime, helps younger players; cons = cliche, pointless for skilled players, exploitable; one developer said building rebirth is worth it but giving up lots of progress for a small reward is a poor trade; another said rebirth fits simulators more than obbies — [DevForum: Rebirthing in obbies](https://devforum.roblox.com/t/rebirthing-in-obbies-is-it-worth-it/1523934)
- A third-party glossary recommends deciding carefully what resets, making early rebirths strong and later ones smaller, and warns that resetting too much feels punishing — [creation.dev glossary](https://www.creation.dev/glossary/rebirth) (secondary, non-official)
- DevForum replayability advice: a repeated action stays engaging if its outcomes vary — [DevForum: How to make your game have Replayability](https://devforum.roblox.com/t/how-to-make-your-game-have-replayability/1082534)

### Inferences
- Map the prestige to the docs' layers: the Tide Reset is a long-term goal (D7) and a D30 "ending system"; a second shop is most useful if it gives players after Tide 1 a clear next long-term goal and new content, not only bigger numbers.
- Any future paid pity or luck item, even one sold for a currency bought with Robux, falls under the disclosure policy. A prestige currency earned only by play stays outside it, which is a reason to keep Pearls non-purchasable.

### Gaps
- I found no public statistic (Roblox, RoMonitor, Bloxbiz or other) measuring the effect of rebirth / prestige systems on D1/D7/D30 or session length. This is a key gap; any numeric claim on that point would be unsourced.
- No RDC talk specifically on rebirth / prestige was found in the search budget.
- No Roblox doc gives target session lengths; the retention page covers time-to-fun (5 minutes), not session length.

## 4. How Roblox games present the rebirth (confirmation UI, keep/lose preview, celebration, rebirth leaderboards, titles/badges)

### Takeaway
Only thin sourcing exists. PS99 uses a world shrine that opens a reward menu listing what the next rebirth unlocks, with a single "Rebirth!" button; Tap Simulator shows the coin cost and the new multiplier on its rebirth panel. Titles and badges as permanent prestige markers are common (Fisch level titles, Bee Swarm badges with permanent boosts).

### Cited Findings
- PS99: interacting with the Rebirth Shrine opens a reward menu; the green "Rebirth!" button resets and grants rewards; the article describes no further confirmation step — [holdtoreset](https://holdtoreset.com/pet-simulator-99-rebirth-system-explained/)
- Tap Simulator: the rebirth panel shows the required Coins and the increase to the tap multiplier — [bloxodes](https://bloxodes.com/wiki/tap-simulator-reborn/currencies)
- Grow a Garden: the Ascension NPC is visited in the lobby and the requirement (Sheckles + specific mutated fruit) is shown before ascending — [Beebom](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide)
- Fisch level milestones grant titles (e.g. "Titan of the Waters" at 1,000) — [rblxguide](https://rblxguide.com/games/fisch/updates/level-rewards-guide)
- Bee Swarm badges give permanent boosts plus Tickets — [Bee Swarm Wiki: Badges](https://bee-swarm-simulator.fandom.com/wiki/Badges)
- Roblox recommends leaderboards among D30 social mechanics — [Retention](https://create.roblox.com/docs/production/analytics/retention)

### Inferences
- The common presentation is "show the reward first, then a single action": a shrine / NPC in the world that opens a menu listing what the next prestige unlocks. A keep/lose list was not documented in any source I found, so a clear keep/lose preview would be an improvement over the documented examples, not a copy.
- A visible prestige count (title, leaderboard column) fits Roblox's D30 social advice; no source measured its effect.

### Gaps
- No source documents a two-step confirmation, a keep/lose preview screen, or a celebration sequence in a specific Roblox game.
- No sourced example of a "rebirth count" global leaderboard in a top game was found in this budget (common anecdotally, but unverified here).

## 5. Player complaints and pitfalls (grind walls, reset regret, pay-to-skip)

### Takeaway
Documented complaints cluster around three failure modes: the reward feels too small for the progress lost (reset regret), later prestige tiers stall into a grind with weak buffs (diminishing returns without a new scaling step), and cycles get longer instead of shorter. Roblox-specific complaint sourcing is thin; most quotes come from non-Roblox incremental games.

### Cited Findings
- Roblox DevForum: one developer said giving up lots of progress for a small reward is a poor trade, and skilled players find rebirth pointless — [DevForum, 2021](https://devforum.roblox.com/t/rebirthing-in-obbies-is-it-worth-it/1523934)
- Incremental-game players: "I got to 250 rebirth points and it just wasn't worth it"; the grind to the next scaling tier "just feels awful"; "With no way to speed up rebirths, each play-through gets longer and longer" — [itch.io comments](https://itch.io/post/12724517), [itch.io](https://itch.io/post/13911957) (non-Roblox; exact attribution per post from search summary, uncertain)
- Counterpoint from a Roblox guide: because permanent bonuses stack, "each cycle should be shorter than the one before it" — [allthings.how, Grow a Chicken Fighter](https://allthings.how/grow-a-chicken-fighter-how-to-rebirth-fast-in-roblox/)
- Fisch players hoard Enchant Relics because they are scarce, and guides say some enchants (Insight) fall off once levels stop mattering — [Beebom](https://beebom.com/fisch-best-enchantments/amp/), [Ginx tier list, 2025](https://www.ginx.tv/en/fisch-tier-list-enchants)
- Grow a Garden's community guides disagree on whether excess Sheckles are kept, which suggests players were unsure what a reset would take — [GameBoost](https://gameboost.com/blog/what-is-garden-ascension-in-grow-a-garden) vs [Beebom](https://beebom.com/grow-a-garden-garden-ascension-coin-shop-guide)
- Fisch's cap raise reportedly did not roll over XP for players already at 1,000 (uncertain) — [rosenberryrooms](https://www.rosenberryrooms.com/all-fisch-level-rewards-up-to-1500-guide/)

### Inferences
- A sqrt-of-earnings payout (as in Reel It In) naturally produces diminishing returns per reset; the documented complaint is when there is no visible next step, so a shop with fresh, distinct items at higher Tides (rather than only levels of the same 4 stats) addresses the "seemingly useless buff" complaint.
- Ambiguity about what a reset takes is itself a pitfall (Grow a Garden guides disagree); an explicit keep/lose list counters it.
- Pay-to-skip: I found no sourced Roblox complaint thread specifically about buying rebirths with Robux in this budget; Reel It In's rule (no Robux for Gold/Luck/odds, Pearls not sold) already sits on the conservative side.

### Gaps
- No r/roblox or game-specific DevForum complaint thread about a top game's rebirth (PS99, Grow a Garden) was retrieved; complaint evidence is mostly from non-Roblox incremental games.
- No sourced data on how many players abandon a game at or after their first rebirth.
