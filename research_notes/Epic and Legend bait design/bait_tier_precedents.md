# Rarity-boosting and "forcing" bait: precedents, economy effects, Roblox policy, and numeric guidance (researched 2026-12-12)

Method note: about 30 searches and fetches. Several wiki hosts (Fisch Fandom, Stardew Valley Wiki, Bulbapedia, PokemonGOHub, the ICO site) refused automated fetches (HTTP 402/403). Where a figure below comes only from a search-result summary of such a page, it is marked "(search summary)". Treat those as lower confidence. Anything labelled "Inference", "judgment" or "illustrative" is my reasoning, not a sourced fact.

---

## Q1. How do well-known fishing and collecting games handle rarity-boosting bait, lures and incense?

### Takeaway
No game I could verify has a bait that hard-forces a rarity tier. Shipped precedents re-weight odds by small to moderate factors (about x1.25 to x3), or guarantee that something shows up rather than what rarity it is. The strongest precedents for a guaranteed rarity are gacha pity counters and Pokemon GO's time-limited, rare-only Daily Adventure Incense. The owner's Legend and Mythic baits are therefore stronger than any bait precedent I found, which means supply and price have to do the work that small multipliers do elsewhere.

### Cited Findings

**Roblox: Fisch (verified exists; fan guides, not official docs)**
- Fisch baits carry two luck stats. Universal Luck applies to every fish you can lure. Preferred Luck applies only to fish that list that bait as preferred. Example given: a Truffle Worm's 300% Preferred Luck raises a Nessie's 1% base chance to 3% (so "300%" behaves as roughly a x3 multiplier on that fish's weight). — [rblxguide Fisch baits guide, published 2026-12-04](https://rblxguide.com/games/fisch/updates/baits-guide)
- Top Universal Luck baits are Beached Pearl and Golden Coin at 300%. Beached Pearl also has 95% Lure Speed and 30% Resilience. Beach Ball trades luck away for speed (150% Lure Speed, only 5% Universal Luck). Singularity is 150% Resilience with -20% Lure Speed. The same page lists Preferred Luck values from 25 up to 1,000 (Golden Coin) and 50,000 (Tryhard Worm, a limited bait with no fish listed as preferring it). — [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide)
- Some baits have negative luck as a trade-off: Garbage has -250 Universal Luck, and Glass Beetle has 125 Preferred Luck but -80 Universal Luck. Bait also has a Resilience stat (reel difficulty) and Lure Speed (bite delay), so luck is bundled with other trade-offs. — [Pocket Tactics Fisch bait list, updated 2025-12-18](https://www.pockettactics.com/fisch-bait)
- Fisch uses bait per catch, not per cast: "Equipping bait will use it as you catch a fish." With the Resourceful rod or the Scrapper enchantment there is only a 60% chance the bait is used up. — [Pocket Tactics](https://www.pockettactics.com/fisch-bait)
- Supply: Bait Crates cost 120 C$ each and hold up to five baits. They are also fished up as drops (Common, Quality and Carbon Crates), and a quest NPC gives 20 Bait Crates. Geodes come from shops or a traveling merchant. Limited baits come from events, and some from merch or quests. — [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide); [Pocket Tactics](https://www.pockettactics.com/fisch-bait)
- Values conflict between fan sources. Gobstopper is 500% Universal Luck on one page's database but 150% in its wiki table (rblxguide notes this itself). Pocket Tactics lists 500. Do not treat any single Fisch number as authoritative. — [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide); [Pocket Tactics](https://www.pockettactics.com/fisch-bait)
- Guides advise that bait is not worth buying on a basic rod early on, and treat a high-Preferred, zero-Universal bait as a "targeting tool" and a Universal-luck bait as a general upgrade. This is guide-writer opinion, not player-survey data. — [search summary of Fisch guides, e.g. Destructoid, Gamezebo](https://www.destructoid.com/best-baits-in-fisch-all-baits-list-roblox/)

**Roblox: Fish It (fan guides; figures conflict)**
- Top baits are listed as Dark Matter (630,000 coins, about 160% Luck, 5% shiny chance), Corrupt (1,150,000 coins, about 200% Luck, 10% Mutation, 10% shiny) and Aether (3,700,000 coins, 240-260% Luck, 15-20% Mutation; sources disagree). Step pattern: luck rises about 20-30% per tier while price rises about x1.8 then x3.2. — [search summary of Fish It guides, e.g. Gamezebo, ProGameGuides](https://www.gamezebo.com/walkthroughs/fish-it-bobbers/)
- Whether Fish It baits are consumed is unresolved. Gamezebo and TechWiser describe them as passive, permanent buffs while equipped, but one table labels luck "per cast". — [search summary](https://www.gamezebo.com/walkthroughs/fish-it-bobbers/); [TechWiser](https://techwiser.com/fish-it-bobbers-how-get/)

**Stardew Valley (all via wiki search summaries; wiki pages blocked fetch)**
- Targeted Bait multiplies the targeted fish's Locational Chance and Spawn Rate by 1.66. The fish must still be catchable in the current location, weather and season. — [Stardew Valley Wiki: Targeted Bait](https://stardewvalleywiki.com/Targeted_Bait)
- Deluxe Bait cuts bite delay by 67% and widens the fishing bar. It costs 100g each at the Fish Shop after Fishing level 4. Wild Bait cuts bite delay 62.5% and gives a chance at multiple fish. Magnet raises treasure chance. Most baits need an upgraded rod. — [Stardew Valley Wiki: Bait](https://stardewvalleywiki.com/bait)
- The Curiosity Lure is the closest thing to a rarity boost: Crimsonfish 18% to 25%, Legend 10% to 20%, Mutant Carp 10% to 20%, Angler 20% to 25%. It does not help Glacierfish. So even the strongest legendary-fish boost is about x1.25 to x2, applied to a fixed per-cast conditional chance. — [Stardew Valley Wiki: Curiosity Lure](https://stardewvalleywiki.com/Curiosity_Lure); [Legend page](https://stardewvalleywiki.com/Legend)
- Speed (Deluxe/Wild) and rarity (Curiosity/Targeted) are separate items in Stardew, not bundled into one consumable. — same pages

**Minecraft (a clean re-weighting precedent)**
- Luck of the Sea shifts category weights without guaranteeing anything. Treasure goes 5% (no enchant) to 7.07%, 9.18%, 11.34% at levels I-III. Junk falls 10% to 8.08%, 6.12%, 4.12%. Fish changes only slightly. The wiki states Lure "no longer affects the chances of catching things, only the delay" (since 1.9). So speed and rarity are separate enchantments. — [Minecraft Wiki: Fishing](https://minecraft.wiki/w/Fishing)

**Animal Crossing: New Horizons (2020-era guides; the game has had no mechanic change I know of, but treat as dated)**
- Scattered fish bait gives a guaranteed fish spawn (add more if the shadow is the wrong size), and bait-spawned silhouettes are real fish, not Bunny Day eggs. — [ProGameGuides](https://progameguides.com/?p=39850); [Twinfinite](https://twinfinite.net/?p=559457)
- Game8 says bait does not raise the odds of rare fish but helps where fish seldom show. iMore says bait works only four times in the same spot before you must move. One clam crafts one bait. — [Game8](https://game8.co/games/Animal-Crossing-New-Horizons/archives/284505); [iMore](https://www.imore.com/animal-crossing-new-horizons-fishing-guide); [Nintendo Life](https://Nintendolife.com/guides/animal-crossing-new-horizons-fish-complete-fish-list-fishing-tips-times-locations-and-prices)
- Pattern: a guaranteed presence (a fish appears), not a guaranteed rarity; supply is cheap and crafted; per-spot use limit.

**DREDGE (2023 community datamine; numbers may have changed)**
- Bait scatters a fishing spot with locally occurring species, and a datamine-based guide found no sign that bait raises aberrant (rare variant) chance. Aberrant odds come from spot type (glowing spots), time of day, catch history (about +0.5% per non-aberrant catch, per one summary), and equipment (a DLC item gives +5%). One guide gives a 35% maximum aberrant spawn chance. Sources conflict on details. — [search summary: Steamah datamine guide](https://steamah.com/dredge-aberrant-chance-other-stats-list/); [GamePressure](https://www.gamepressure.com/dredge-pc/how-to-fish-for-aberrations/zd10ae6)
- Pattern: rarity odds are governed by location and equipment with a hard cap, not by a consumable.

**Fishing Clash (mobile)**
- A specific fish lure raises the chance of catching that fish by a percentage listed on the lure (percentages not given on the page). Lures come from packs or the shop, and "every 24 hours, you'll have a chance to purchase up to 3 randomly picked lures." Baits (not lures) are needed for unique variants. The page does not say whether lures are consumed. — [Fishing Clash FAQ: Lures](https://tensquaregames.helpshift.com/hc/en/3-fishing-clash/faq/40-lures)

**Pokemon GO (lower confidence; mixed-date search summaries; wiki pages blocked)**
- Lure Modules sit on a PokeStop and draw Pokemon for everyone nearby, standard duration 30 minutes. Incense is personal (sources disagree on 30 vs 60 minutes). The Daily Adventure Incense lasts 15 minutes and attracts only rare Pokemon. One cited article is from 2016, so possibly outdated. — [search summary incl. PokemonGOHub](https://pokemongohub.net/post/wiki/special-items-lucky-egg-star-piece-lure-module-incense/); [Bulbapedia Lure Module](https://bulbapedia.bulbagarden.net/wiki/Lure_Module_(GO))
- Pattern: the one clear "forced rarity" consumable found is time-boxed (15 min), daily, and rare-only, so supply is capped by the clock.

**Gacha pity (guaranteed-rarity precedent)**
- Hard pity is a hard cap on bad luck (a guarantee after n pulls). Soft pity raises the top-tier rate after a run of failures. Community estimates put Genshin soft pity around pull 74-75, but exact curves are not official. — [Plarium glossary: Pity System](https://plarium.com/en/glossary/pity-system/); [GuruGamer](https://gurugamer.com/pc-console/gacha-pity-systems-explained-the-real-odds-behind-90-pulls-27402)
- Pity counters reward concentrated spending, and knowing a guarantee is coming makes each pull feel less risky; one source frames pity as partly a retention tool. — [GuruGamer](https://gurugamer.com/pc-console/gacha-pity-systems-explained-the-real-odds-behind-90-pulls-27402); [DotGG](https://dotgg.gg/how-gacha-pity-systems-actually-work-soft-pity-hard-pity-and-the-50-50/)

### Inferences
- Precedent consistently separates (a) bite speed, (b) rarity/odds, and (c) targeting, and does not bundle them into one item (Minecraft Lure vs Luck of the Sea; Stardew Deluxe vs Curiosity vs Targeted). The owner's baits bundle floor + weight + mutation. That is fine, but the bundle should be priced and disclosed as the sum of its parts.
- The largest precedented non-forcing boosts are about x3 on a weight (Fisch's 300%) and about +25% per top-tier step (Fish It luck 160/200/240+). A floor that turns a 0.2% tier into 3-17% is a one to two order-of-magnitude step beyond that. This is why such baits need scarcity.
- Fisch's stat inflation (Preferred Luck from 25 to 50,000) shows the failure mode of open-ended luck numbers. A floor expressed as a tier plus a disclosed table has a natural ceiling and avoids this.
- Fisch consumes bait per catch; this game consumes per cast. That works for a floor bait only if there is no refund on a failed reel (see Q2).

### Gaps
- Cat Goes Fishing: I found no source describing its bait or lure mechanics (the search returned only an unrelated SteamDB patch note). Not covered.
- "Fishing Simulator" (Roblox) was not researched separately. Only Fisch and Fish It were examined.
- No verified player-reception data (Reddit, Steam reviews, DevForum) on bait trivialising or inflating. The one reception-type source is guide-writer opinion. No Fisch or Fish It forum complaints were retrievable.
- Fish It bait consumption is unresolved; Fisch/Fish It numbers conflict between sources and versions.
- Stardew and Pokemon GO details come from search summaries because the wikis blocked fetches. Stardew's legendary fish behaviour with bait (does bait affect them at all) was thin. A GameSkinny guide says Wild Bait made little difference, which I treat as anecdotal.

---

## Q2. When a consumable forces a minimum rarity, what are the documented effects on pacing, inflation and retention, and what are the standard mitigations?

### Takeaway
I found no source that directly measures a minimum-rarity-forcing consumable's effect on collection pacing or sell-value inflation. The usable evidence is general economy theory (sinks must scale with sources, high-end items work as long-term sinks) plus pity-system analyses (guarantees reduce frustration and are a retention tool, and reward concentrated spending). Mitigations below are therefore mostly design inference built on that theory.

### Cited Findings
- Inflation arises when faucets outpace sinks. Mitigation techniques listed: incremental mechanics where taps and sinks scale together (example: costs 100 coal then 500 gold for 1/2/3 per minute), content rotation to spread spending, "super high-end items" as long-term sinks, and small taxes. It warns that if gold can be bought with real money, high-end sinks carry a pay-to-win perception. Published 2021-06-29, updated 2025-02-20. — [Machinations: game economy inflation](https://machinations.io/articles/what-is-game-economy-inflation-how-to-foresee-it-and-how-to-overcome-it-in-your-game-design)
- Players find better farming as a game ages, which raises effective income over time, so flat prices decay. — [Machinations](https://machinations.io/articles/what-is-game-economy-inflation-how-to-foresee-it-and-how-to-overcome-it-in-your-game-design)
- Effective sinks are needed to keep a game balanced and in-game purchases compelling over time; the talk uses a spreadsheet-based approach to simulating sink impact (GDC 2014, Vili Lehdonvirta; older than 2023, but theory rather than platform policy). — [GDC Vault: Economic Balancing and Improved Monetization Through Clever Sink Design](https://gdcvault.com/play/1020524/Economic-Balancing-and-Improved-Monetization)
- Machinations' F2P economy article frames design as setting earn rates against spend reasons with taps and sinks, adding sinks to offset new resource generation. — [Machinations: game economy design in F2P](https://machinations.io/articles/game-economy-design-free-to-play-games)
- Aggregator summaries recommend elastic sinks that scale with activity over flat costs, and warn that limited-time events injecting currency without sinks cause inflation that outlasts the event (lower-quality sources). — [Pulsegeek: inflation causes and fixes](https://pulsegeek.com/articles/inflation-in-video-game-economies-causes-and-fixes/)
- Pity guarantees make progress predictable; a guaranteed outcome lowers perceived risk per purchase and can be a retention tool; the same source says pity counters reward focused spending and punish dabbling. — [GuruGamer](https://gurugamer.com/pc-console/gacha-pity-systems-explained-the-real-odds-behind-90-pulls-27402)
- Supply caps already exist in precedent: Fishing Clash limits lure purchases to up to 3 random lures per 24 hours; Pokemon GO's rare-only incense is 15 minutes and daily; Animal Crossing bait works about four times per spot (all cited in Q1).
- Stat trade-offs prevent a strictly dominant bait: Fisch baits pair luck with negative luck, lower lure speed or lower resilience. — [Pocket Tactics](https://www.pockettactics.com/fisch-bait)

### Inferences
Mechanisms I expect (not documented for forcing baits specifically):
- **Pacing:** a floor compresses collection time for the forced tiers by roughly 1 / (baseline probability of the tier) per bait. Index and Mythic-species milestones arrive earlier, and lower-tier species discovery slows because forced casts skip them. A floor therefore pulls the player away from Common/Uncommon species they still need. Mitigation: floors apply to tier only, species within the tier stay an equal split among in-season species of the biome you are fishing, and lower-tier completion is never gated.
- **Inflation:** if bait price is below the incremental expected sell value it creates, the bait is a Gold faucet (positive feedback: spend bait, earn more than spent). If price is above that increment, it is a sink. Late-game income grows quickly, so a flat Gold price decays into a faucet unless it is tied to an income-scaled figure (Machinations' "taps and sinks scale together").
- **Devaluation of lower tiers:** if forcing baits are easy, Common/Uncommon become pure filler and sell values below the floor stop mattering. Mitigations: cap supply, use baits only per cast (no refund), keep lower tiers needed for something (Index, fusion, feeding) and let rod luck still affect odds above the floor.
- **Retention:** guaranteed-floor items turn variance into planning ("save 5 baits for the storm") and reduce dud-cast frustration. This is retention-positive if supply is paced and visible, and negative if players burn out of baits and face the unforced baseline again (a cliff). A free, always-available, low-cost Epic bait softens that cliff.
- **Exploit to avoid:** because the bite reveals the rarity, any bait refund on a failed reel lets a player deliberately lose Legendary bites to recycle a Mythic bait until a Mythic appears. Forcing baits should be consumed at cast (or bite) with no refund on deliberate or accidental failure. Fisch can afford per-catch consumption only because its baits do not force and reveal a tier.
- **Standard mitigations list (judgment synthesis):** cost scaling with tier (superlinear); per-cast consumption; stock caps or rotating availability (Fishing Clash's 3 per 24 h; the game's own Merchant rotation); floors that fix the tier, not the species; weight and mutation boosts kept small and separate; hard caps on combined multipliers (a DREDGE-style ceiling); sub-linear interaction with rod luck (Q4).

### Gaps
- No sourced evidence about forcing consumables' effect on sell-value inflation, collection pacing or retention. No GDC or Game Developer talk found that directly addresses it.
- Pecorella (the "costs must outgrow income" source named in the project docs): I could not find the talk or article under that name. Not cited.
- Lost Garden "Value chains" (Daniel Cook) exists as a post on faucet-and-drain economy design, but I only saw search snippets and a secondhand paraphrase and could not open it. Not relied on.
- The "pity reduces expected pulls by up to 62.5%" figure came from a student paper (not peer reviewed) and I did not verify it. Not used.

---

## Q3. Roblox platform constraints, odds disclosure, and ICO / dark-pattern points

### Takeaway
Roblox's paid-random-items policy is triggered by Robux, or by in-game currency that can itself be bought with Robux; items bought only with earned in-game currency are not explicitly covered. In this design (baits earned or bought with Gold, no Robux, no Gold sold) the policy is not clearly triggered, but best practice and future-proofing both say to disclose numeric odds anyway, and to keep every Robux path clear of Luck or odds items. The ICO Children's Code nudge standard, as far as I could verify, targets nudges toward giving up data or weakening privacy, so it does not by itself govern "false urgency"; honest framing there is a sound-practice point rather than a verified ICO requirement.

### Cited Findings
- Definition: paid random items are random outcomes bought directly or indirectly with Robux, including items bought with paid in-game currency (e.g., prize wheels, gem purchases used at a wheel, spin tickets). Covered item types include capsules, enhancements and "probability modifiers such as luck boosts, pity systems, and rate-up scrolls". — [Roblox Creator Docs: Paid random items](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items) (page shows no date, only a 2026 copyright notice; fetched 2026-12-12)
- Items earned with in-game currency are not explicitly covered; randomized rewards earned through unpaid actions do not require odds disclosure. — [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)
- A DevForum answer (2025-02-22, to a question from 2025-02-21) says the policy does apply when crates are bought with in-game Coins that are earnable but also purchasable with Robux, citing the content-maturity docs ("Paid random items are virtual items players can purchase with Robux or other currency"). The respondent's role is not stated on the page. — [DevForum: Question about the Paid Random Items policy](https://devforum.roblox.com/t/question-about-the-paid-random-items-policy/3495508)
- Disclosure rules: show every possible outcome and its actual numerical odds before purchase, as percentages summing to exactly 100% (long decimals may be rounded with a disclaimer). A clickable pop-up with a descriptive "Info" or "Details" label is acceptable when there are too many outcomes; a standalone (i) icon is not enough. A shared header ("Odds for each item listed below: X%") is acceptable for equal odds. If an outcome can be won only once, odds for remaining outcomes must be updated. Indirect purchases (keys, re-roll tokens, spin tickets) require disclosure before the in-game currency is spent. — [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)
- Boosting items (e.g., lucky potions, enhanced fishing rods) must have their effects explained numerically before purchase, and the odds must update dynamically while the boost is active to reflect the user's true odds. — [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)
- PolicyService: call `PolicyService:GetPolicyInfoForPlayerAsync()`; if `ArePaidRandomItemsRestricted` is true the user cannot interact with paid random item generators. Required alternatives for restricted users: an unpaid way to earn the item, outcomes in a disclosed fixed order, sell specific outcomes directly at a price based on expected value, remove or hide the item, block the purchase with an error, or move the user out of the area. `IsPaidItemTradingAllowed` governs trading of outcomes. — [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)
- The DevForum answer above says such experiences must be declared in the Maturity and Compliance Questionnaire; the policy page itself contains no questionnaire requirement. — [DevForum thread](https://devforum.roblox.com/t/question-about-the-paid-random-items-policy/3495508); [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)
- ICO Children's Code, standard 13 (nudge techniques): defines nudges as design features that "lead or encourage users to follow the designer's preferred paths". The guidance says not to use nudges to push children to hand over unnecessary personal data or turn off privacy protections, gives framed-language and "much less cumbersome option" examples, and recommends pro-wellbeing nudges such as prompts to take breaks. It does not, in the material I could retrieve, name streaks, reward loops or time-limited offers. (Source page refused fetch; content from search summary.) — [ICO: 13 nudge techniques](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/13-nudge-techniques/)

### Inferences
- Because Gold is earned and never sold, Gold-priced baits fall outside the policy's explicit scope. The trigger points to watch: (a) any Robux-to-Gold path or Robux-funded bait, crate or key; (b) the Angler's Club subscription and rewarded ad, which should not grant forcing baits (a daily Common bait is clearly fine); (c) the Robux shrine pulls (if ever enabled) if they can drop forcing baits. Any of these flips the baits into "probability modifiers" under the policy page, so full numeric odds disclosure and a PolicyService gate would then apply.
- Disclose anyway. A forcing bait is a probability modifier, so a plain table is the honest UX and is low cost. Recommended wording: "Forces Epic or better. Odds with this bait: Epic 85%, Legendary 13.5%, Mythic 1.5%" with a "Details" button (not just an (i) icon) opening the full table including species split, shown for the player's current water, rod luck and weather. Show the percentages summing to 100% and state rounding. Show "without bait" next to "with bait" so the boost is legible.
- "Dynamic odds": the sheet should recompute from the live roll context (rod luck, weather, event luck, social luck), not show a static brochure number. The existing catch-odds query already does this for the equipped bait.
- No false urgency: any timer shown should be the true rotation or true expiry; do not add "only N left!" on a bait that restocks; do not auto-prompt purchase when a bait runs out mid-streak.
- Keep paid and earned clearly separate in the store UI, per the project's own policy.

### Gaps
- ICO Standard 5 (detrimental use of data) and the ICO's dedicated guidance on reward loops and streaks: not retrieved. The ICO page returned 403 and the search summary may be incomplete.
- Consumer-protection or FTC dark-pattern sources on false urgency or countdowns: not searched.
- The 2019 DevForum "Guidelines around users paying for random virtual items" thread (older than 2023, possibly outdated) appeared in search; I did not rely on it and the current docs page supersedes it.
- Whether Roblox treats Gold that is bought indirectly (for instance via a Robux-priced item that includes bait) differently is not spelled out beyond the quoted rules. Confirm against the live Creator Hub questionnaire.
- Regional rules (China pity disclosure, Korea 2024) came from an unverified glossary claim and are not reported as fact.

---

## Q4. Numeric guidance that generalises

### Takeaway
Everything in this section is judgment built on the precedents above, with illustrative arithmetic. The robust points: (1) price a forcing bait at or above the extra sell value it creates, tying price to income, so it stays a sink; (2) supply the top baits at roughly one per hour of play and the next tier down at several per hour, so the total uplift to the top tier stays near +50-100%; (3) step the tiers geometrically at about x3 to x4 in extra value; (4) make rod luck act on tiers above the floor sub-linearly, because proportional renormalisation otherwise erases it; (5) keep weight and mutation nudges small and separate.

### Cited Findings
- Precedent step sizes for rarity boosts are small: Minecraft treasure x1.41 / x1.84 / x2.27 across Luck of the Sea I-III; Stardew Curiosity Lure x1.4-x2 on a conditional chance and Targeted Bait x1.66; Fisch 300% Preferred Luck is about x3; Fish It luck steps about +20-30% per top tier. — [Minecraft Wiki](https://minecraft.wiki/w/Fishing); [Stardew Valley Wiki: Curiosity Lure](https://stardewvalleywiki.com/Curiosity_Lure); [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide); [Gamezebo Fish It](https://www.gamezebo.com/walkthroughs/fish-it-bobbers/)
- Precedent price steps: Fish It top baits cost about x1.8 then x3.2 per tier for a +20-30% luck step (conflicting sources). Stardew's Deluxe Bait is a flat 100g. — [Gamezebo Fish It](https://www.gamezebo.com/walkthroughs/fish-it-bobbers/); [Stardew Valley Wiki: Bait](https://stardewvalleywiki.com/bait)
- Bundle and stock precedent: Fisch crates hold up to five baits; a lure shop restocks up to 3 random lures per 24 hours in Fishing Clash. — [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide); [Fishing Clash FAQ](https://tensquaregames.helpshift.com/hc/en/3-fishing-clash/faq/40-lures)
- Mutation precedent: Fish It's top baits carry their own mutation-chance stat (about 10% Corrupt, 15-20% Aether, sources conflict). Fisch has a Glowworm bait that applies a Glowy mutation. In Fisch the mutation is a separate bait stat from luck. — [Gamezebo Fish It](https://www.gamezebo.com/walkthroughs/fish-it-bobbers/); [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide)
- Sinks must scale with sources, and very expensive items act as long-term sinks (Machinations, cited in Q2). — [Machinations](https://machinations.io/articles/what-is-game-economy-inflation-how-to-foresee-it-and-how-to-overcome-it-in-your-game-design)

### Inferences
All numbers below are judgment or arithmetic on the illustrative baseline given in Q5. Replace with the real config before use.

**Price vs value of the forced fish.** Let dEV = (expected sell value per cast with the bait) minus (expected sell value per cast bare hook).
- If price < dEV the bait is profitable on sell value alone and is a Gold faucet, so players will always run it. If price > dEV it is a sink and is used for collection, mutation and Index value.
- Recommended starting ratios (price / dEV, judgment): Epic bait about 0.8-1.2; Legend bait about 1.0-1.5; Mythic bait about 1.5-3. Reason: kept creatures also earn pond income and Index credit, so sell value understates their worth; top-tier baits should sit clearly on the sink side. Tune with the long-horizon sim (the project requires its pacing targets to hold).
- Tie price to a share of income, not a flat number, so it does not decay (elastic sink): price = max(flat floor, N seconds of income at the player's current pond rate), with N rising steeply by tier. The number to simulate is "minutes of income per Mythic expected". Superlinear price steps of about x3 to x4 per bait tier match the extra value steps below and Fish It's price pattern (x1.8, x3.2).

**Bundle and crate sizes (judgment).** Epic bait in bundles of 5 (one short fishing burst, matching Fisch's five-bait crates). Legend bait in bundles of 2-3. Mythic bait sold singly or 1 per crate/reward, so each use is an event. Crates should drop at most 1 forcing bait of the top two tiers.

**Supply (judgment; assumes about 100 casts per hour of play, which is my assumption from a roughly 30-40 s cast-wait-reel loop).**

| Bait | Share of casts it can cover | Baits per hour (at 100 casts/h) | Main sources |
|---|---|---|---|
| Epic bait (re-weight) | 10-20% | 10-20 | Gold shop always available at a priced cost; crates; daily quests |
| Legend bait (floor Epic) | 2-5% | 2-5 | Gold shop at high income-scaled price (stock-capped per day); crates; weekly/milestone rewards |
| Mythic bait (floor Legendary) | 0.5-1% | 0.5-1 | Mostly rewards and rare crate drops; a small stock-capped shop slot at a very high price |

Check with the illustrative table in Q5: supplying 12 Epic + 4 Legend + 1 Mythic bait per hour raises Mythic output from 0.20 to about 0.35 per hour (about +73%). A target band of +50-100% on the top tier keeps the baits special without making the rod gacha and natural luck irrelevant (judgment).

**Tier step sizes.** Aim for a geometric ladder of about x3 to x4 per tier in extra expected value, and about x3 to x4 per tier in Mythic odds. In the recommended set (Q5): Mythic share 0.5% then 1.5% then 6%; dEV 20 then 74 then 268 (sell-value units). Each step's top-tier odds are about x3-x4 the last. Precedented single-item steps are far smaller (x1.25-x3), so the ladder only works because supply and price shrink as tiers go up.

**Rod luck above the floor.** If the game's luck exponent is equal for all tiers that survive the floor (for example Epic, Legendary and Mythic all use luck^1), then proportional renormalisation cancels rod luck entirely above the floor: every surviving weight is multiplied by the same factor and the shares do not change. Worked example (baseline 4.8 / 1.0 / 0.2 for E/L/M, Legend bait floor Epic): luck 1 gives E 80.0 / L 16.7 / M 3.3, and luck 5 gives weights 24 / 5 / 1, which is the same 80.0 / 16.7 / 3.3. So rod luck must be given a role above the floor on purpose. Recommended (judgment): apply luck only to tiers strictly above the floor tier, with a sub-linear exponent of about 0.5 (so luck 5 acts as about x2.2). Pinned table for a Legend bait (E 85 / L 13.5 / M 1.5):
- luck 1.0: E 85.0 / L 13.5 / M 1.5
- luck 2.25 (x1.5 tilt): E 79.1 / L 18.8 / M 2.1
- luck 5.0 (x2.24 tilt): E 71.7 / L 25.5 / M 2.8
With a full exponent of 1 at luck 5, the same table gives E 53.1 / L 42.2 / M 4.7, which shifts Legendary odds by x3 and is probably too strong stacked on a floor bait. Also cap the combined bait-and-rod Mythic share at about 1.5-2x the bait's listed value. This keeps rod and rod-gacha progression meaningful without letting bait times rod times weather times event luck compound unboundedly.

**Mutation (Void-Touched) and weight.** Treat these as separate, modest, multiplicative nudges, not floors:
- Void-Touched: a relative multiplier of about x1.25-x1.5 on the base chance for the Mythic bait only (hard cap about x2 combined with rod, weather and event). Reason: a floor already raises Mythic by x30 or more, and a mutation multiplies value on top; compounding both would make the joint (Mythic and Void-Touched) outcome rise by about x37-x45 versus baseline (x30 floor effect times x1.25-x1.5; illustrative arithmetic). The project's existing rule that rod mutation is a relative boost already fits.
- Weight: about +5-10% on the mean of the weight roll (or on its floor) for the Mythic bait only. Against a dEV uplift of about x29 from the floor, a +10% weight nudge is felt but cannot dominate.
- Disclose both in the same sheet: "Floor: Legendary or better. Void-Touched chance x1.5. Weight +8%."

### Gaps
- No source gives price-to-value ratios for forcing baits, bait supply per hour of play, or bundle-size norms. All ratios, supply rates and caps above are my judgment and should be validated against the long-horizon sim and playtests.
- The cast-rate assumption (100 casts per hour) and the sell-value ladder (1 / 3 / 10 / 40 / 200 / 1500 by tier) are placeholders. The real sell table and pond-income value of kept creatures are needed for the price ratios.
- I found no sourced mutation-chance step sizes beyond Fish It's conflicting 10-20% stat figures.

---

## Q5. Alternative semantics for the three baits, with example odds for a luck-1.0 rod

### Takeaway
Recommend a family with one consistent design language: the Epic bait is a non-forcing re-weight (tier multipliers, no guarantee); the Legend and Mythic baits are true floors, expressed as a designer-set odds table (a pinned tier ladder) rather than proportional renormalisation. Pinning decouples forced-tier odds from the baseline, so adding species or changing baseline odds later does not silently change what the bait is worth, and the disclosed table is exactly what ships. Rod luck then tilts the above-floor tiers sub-linearly (Q4).

### Cited Findings
- Re-weighting without guarantees is the dominant precedent (Minecraft Luck of the Sea, Fisch, Fish It, Stardew Curiosity Lure). — [Minecraft Wiki](https://minecraft.wiki/w/Fishing); [rblxguide](https://rblxguide.com/games/fisch/updates/baits-guide); [Stardew Valley Wiki: Curiosity Lure](https://stardewvalleywiki.com/Curiosity_Lure)
- Guaranteed rarity precedent is hard pity, with a published threshold, and the time-boxed rare-only Daily Adventure Incense. — [Plarium glossary](https://plarium.com/en/glossary/pity-system/); [PokemonGOHub](https://pokemongohub.net/post/wiki/special-items-lucky-egg-star-piece-lure-module-incense/)
- Roblox requires the disclosed table to be the real odds, summing to 100%, updated for active boosts. — [Roblox Creator Docs](https://create.roblox.com/docs/en-us/production/monetization/paid-random-items)

### Inferences
**Illustrative baseline (my assumption, bare hook, luck 1.0; replace with the real config):** Common 55.0 / Uncommon 27.0 / Rare 12.0 / Epic 4.8 / Legendary 1.0 / Mythic 0.2. Illustrative relative sell values for the EV column only: 1 / 3 / 10 / 40 / 200 / 1500. Baseline EV per cast = 9.48. P(Epic or better) = 6.0%; P(Legendary or better) = 1.2%. All rows are percent and sum to 100 (rounded).

**Epic bait: "high chance of Rare, Epic and Legendary-or-better"**

| Semantics | Common | Uncommon | Rare | Epic | Legendary | Mythic | P(Rare+) | EV/cast |
|---|---|---|---|---|---|---|---|---|
| E-A: tier multipliers, no floor (Common x0.2, Uncommon x0.4, Rare x3, Epic x4, Legendary x3, Mythic x2), renormalised | 13.7 | 13.4 | 44.8 | 23.9 | 3.7 | 0.5 | 72.9 | 29.5 |
| E-B: soft floor, 85% of casts forced to Rare or better (proportionally), 15% normal | 8.3 | 4.1 | 58.5 | 23.4 | 4.9 | 1.0 | 87.7 | 39.7 |
| E-C: designer-set table | 8.0 | 16.0 | 47.0 | 24.0 | 4.5 | 0.5 | 76.0 | 31.4 |

- E-A composes with the existing luck pipeline (rod, weather, event) and needs no new state. E-B reads as "almost always Rare+" but is harder to explain and still leaks. E-C is easiest to disclose and tune but must be recomputed by hand when the baseline changes.
- Recommended: **E-A**, publishing the resulting table. Reason: it keeps the Epic bait a plain "better odds" item with no guarantee, which is the cleanest contrast with the two floors, and it cannot create a pity-like cliff. Top-tier tilt is deliberately mild (Legendary x3, Mythic x2) so Epic bait does not compete with Legend bait.

**Legend bait: "forces Epic or better"**

| Semantics | Epic | Legendary | Mythic | Mythic vs baseline | EV/cast |
|---|---|---|---|---|---|
| L-A: pure floor, proportional (drop tiers below Epic, renormalise baseline weights) | 80.0 | 16.7 | 3.3 | x17 | 115.3 |
| L-B: floor + x1.5 tilt on Legendary and Mythic, renormalised | 72.7 | 22.7 | 4.5 | x23 | 142.7 |
| L-C: floor with a pinned (designer-set) ladder | 85.0 | 13.5 | 1.5 | x7.5 | 83.5 |

- L-A is simplest but ties Mythic odds to the baseline ratio of Legendary to Mythic, so a baseline retune silently changes bait value. L-B generous. L-C is the controllable one.
- Recommended: **L-C**. A Legend bait that makes 1 in about 67 baits a Mythic keeps Mythic bait special above it, and the mostly-Epic result fits the name. A floor on the tier, not on the species: species is still picked from the in-season species of that tier in the water the player is fishing.

**Mythic bait: "forces Legendary or better" (plus a base-weight nudge and a Void-Touched nudge)**

| Semantics | Common | Uncommon | Rare | Epic | Legendary | Mythic | P(Legendary+) | EV/cast |
|---|---|---|---|---|---|---|---|---|
| M-A: pure floor, proportional | 0 | 0 | 0 | 0 | 83.3 | 16.7 | 100 | 416.7 |
| M-B: floor with pinned Mythic share | 0 | 0 | 0 | 0 | 94.0 | 6.0 | 100 | 278.0 |
| M-C: multiplier only (Legendary x20, Mythic x15), no floor (contrast: "luck bait" semantics) | 45.2 | 22.2 | 9.9 | 3.9 | 16.4 | 2.5 | 18.9 | 73.4 |

- M-C shows why a multiplier cannot honour "forces": even at x20 on Legendary, 81% of casts are below Legendary, so the item's name would be false. A promised floor needs a floor.
- M-A makes a Mythic 1 in 6 casts (x83 baseline), which is far too generous with any supply above a few per hour. M-B turns the same floor into a 1-in-17 Mythic bait.
- Recommended: **M-B** with Mythic share around 5-8% (judgment), plus the small Void-Touched (x1.25-x1.5) and weight (+5-10%) nudges from Q4.

**Resulting ladder (recommended: E-A, L-C, M-B):**

| Bait | P(Epic+) | P(Legendary+) | Mythic share | Mythic vs baseline | dEV (sell units) | dEV step |
|---|---|---|---|---|---|---|
| none | 6.0% | 1.2% | 0.2% | x1 | 0 | n/a |
| Epic bait (E-A) | 28.1% | 4.2% | 0.5% | x2.5 | 20.0 | n/a |
| Legend bait (L-C) | 100% | 15.0% | 1.5% | x7.5 | 74.0 | x3.7 |
| Mythic bait (M-B) | 100% | 100% | 6.0% | x30 | 268.5 | x3.6 |

Each tier adds about x3 to x4 in Mythic odds and in extra expected value, which matches the "one tier up costs about x3-x4 more" price rule in Q4. In this ladder the Legend bait's Legendary share (13.5%) plus Mythic share (1.5%) means a Legend bait beats an Epic bait on every tier at or above Epic, and the Mythic bait beats the Legend bait on Legendary and Mythic, so no bait is strictly dominated in price-adjusted terms.

**Floor mechanics to specify (judgment):** floors act on tier selection only; species within the tier stay an equal split among in-season species; one bait consumed per cast and no refund on a failed reel; luck above the floor applies sub-linearly (Q4); the sheet shows the live, luck-adjusted table before use and the table must sum to 100%.

**Two alternatives not tabulated:** (1) a bait-local pity (for example Mythic share starts at 4% and rises 1 point per consecutive Mythic-bait cast to a 12% cap). By my arithmetic that averages a Mythic about every 11 casts, a mean rate of about 9%, so it is more generous than its starting value suggests. (2) A per-hour or daily use cap (a precedent is Fishing Clash's 3 lures per day) rather than relying on price alone.

### Gaps
- The baseline odds and sell values are assumptions. Real tables should be substituted, and a Monte Carlo of the combined supply (baits, rod gacha, natural luck) is required, but I did not run one.
- No source supports a specific "right" Mythic share for a forcing bait; 5-8% is judgment, chosen to give about +70% Mythic output at the supply levels in Q4.
- I did not verify how the game's actual luck pipeline composes (exponents per tier); the cancellation point in Q4 is conditional on equal exponents above the floor.
