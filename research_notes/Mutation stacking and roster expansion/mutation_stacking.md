# Mutation stacking in Roblox collection / tycoon games

Researched 2026-12-18. Fandom wikis (growagarden.fandom.com) returned HTTP 402 and some guide sites refused automated fetches (sportskeeda 405, droidgamers 403), so most findings come from secondary guide sites (All Things How, Pocket Tactics, Beebom, rblxguide) plus Fischipedia. No first-party developer patch notes were found for any stacking formula: **every formula below is community-derived unless marked otherwise.**

Context for the project (from `src/shared/Config/Mutations.luau`, read only to frame the inferences): Albino 1.5x, Golden 2.5x, Bioluminescent 4.0x, StormCharged 6.0x, VoidTouched 10.0x, one per fish today, plus a separate Colossal weight class.

## Which games stack multiple mutations on one item, how many, and what is exclusive?

### Takeaway
Grow a Garden (original) is the only major Roblox title found that genuinely stacks many mutations on one item (dozens, no hard count cap, with exclusive variant tier and "combo" mutations that consume their ingredients). The other big titles (Fisch, Fish It, Steal a Brainrot, Pet Simulator 99, Grow a Garden 2) all use **one main mutation slot plus a separate stackable layer** (attributes / traits / Shiny).

### Cited Findings
**Grow a Garden (original, 2025)**
- A crop can carry more than one mutation and each adds to its value; the article gives a maximum of x201,050 from a wiki combination of **60 mutations** (subject to change with updates) — [Pocket Tactics, updated 2025-12-04](https://www.pockettactics.com/grow-a-garden-mutations)
- No general maximum number of mutations — [All Things How, updated 2025-09-29](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/); contradicted by a guide snippet claiming "maximum stackable Mutations is 10" with a max of 19,250x (could not fetch to verify; likely an outdated early-2025 figure) — [Sportskeeda](https://www.sportskeeda.com/roblox-news/how-many-mutations-can-fruit-grow-garden) (as summarized in search results)
- **Variant tier is exclusive**: only one of Silver, Gold or Rainbow can apply, so Gold and Rainbow never coexist — [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/); "Some mutations cannot coexist, such as gold and rainbow" — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)
- **Combo mutations consume their ingredients**: Frozen = Wet/Drenched + Chilled (removes both); Stormcharged = Static + Shocked + Tempestuous (removes all three); Paradisal = Verdant + Sundried; Cosmic = Celestial + Aurora; Abyssal = Voidtouched + Eclipsed; Clay replaces Sandy and Wet, Clay + partner -> Ceramic — [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/)
- More replacement / incompatibility rules: Drenched replaces Wet; Cooked removes Burnt; Ceramic cannot combine with Burnt; Sun-scorched cannot be reapplied after Clay/Fried/Cooked/Burnt; Old Amber cannot coexist with Amber or Ancient Amber — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)
- Combo multipliers (examples): Cosmic x240, Abyssal x240, Astral (Cosmic + Galactic) x365, Frozen x10, Ceramic x32, Tempestuous x12, Spaghetti (Meatball + Sauce + Pasta) x15 — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)
- Sample single multipliers: Wet x2, Gold x20, Rainbow x50, Friendbound x70, Voidtouched x135, Dawnbound x150, Shocked x100 — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations); Shocked 100x from a lightning strike in Thunderstorm — Sportskeeda via search summary (unverified fetch)
- The **Butterfly pet** turns a crop with 5+ mutations into Rainbow and **removes all other mutations** — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations); [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/)

**Grow a Garden 2 (sequel, 2026)**
- Uses a tighter model: one variant (Gold or Rainbow) as the multiplier, plus weather mutations added inside parentheses; "the original lets many mutations stack and multiply more freely" — [All Things How, updated 2026-06-20](https://allthings.how/stacking-mutations-in-grow-a-garden-2-how-the-multiplier-math-works/). Sources disagree on whether GAG2 even allows more than one mutation per fruit (search-result summary of [All Things How GAG2 mutations](https://allthings.how/grow-a-garden-2-mutations/)); the article's own worked example does not match its formula.

**Fisch**
- "A fish can have only one mutation at a time." **Attributes** (Shiny, Sparkling, Alpha, Glitched, Possessed, size tags) are separate and stack with the mutation and each other; example name: "Glitched Shiny Sparkling Big Silver Isonade" — [Fischipedia, Mutations](https://fischipedia.org/wiki/Mutations)
- Attribute values: Shiny and Sparkling 1.85x at 1% base chance; Alpha 2.5x at 0.1%; Glitched 0x; Possessed 0.666x. Size attributes (Tiny/Small/Big/Giant) do not change sell value — [Fischipedia](https://fischipedia.org/wiki/Mutations)

**Fish It**
- One main mutation per fish (Galaxy, Midnight, Stone ... cannot combine); Shiny and Big are attributes that can appear alongside; Shiny 2.5x at 4% base chance — [bo3.gg](https://bo3.gg/games/articles/fish-it-mutations); [Bloxodes](https://bloxodes.com/wiki/fish-it/mutations)

**Steal a Brainrot**
- One mutation slot per brainrot; any number of traits; a same-name trait does not stack (two OG traits still +0.5) — [rblxguide, 2026-04-26, updated 2026-05-21](https://rblxguide.com/games/steal-a-brainrot/updates/steal-a-brainrot-trait-stacking-math-2026)
- Mutations come from the conveyor (Gold, Diamond, Rainbow, Lava) or events (Galaxy, Yin and Yang); traits mostly from admin events, rituals, and weather (Rain, Snow, Starfall) — [Beebom, 2025-11-04](https://beebom.com/steal-a-brainrot-mutations-and-traits-list)

**Pet Simulator 99**
- Variants Golden -> Rainbow are a crafted ladder (10 Golden -> 1 Rainbow, so 100 copies per Rainbow); Rainbow ~20% stronger than Golden and ~50% stronger than normal — [Twinfinite](https://twinfinite.net/guides/rainbow-pets-pet-simulator-99/) (fetched via search summary only)
- Huge power at level 99 relative to best stat pet: Huge 200%, Golden Huge 230%, Rainbow Huge 290%, Shiny Huge 300% — [Discord community topic page](https://discord.com/topics/953136710001233961) (community, unverified). A May 2026 update mentions a "Rainbow Shiny Gargantuan" league, implying Shiny stacks orthogonally on top of the Golden/Rainbow tier — [BIG Games update 77](https://biggames.io/post/pet-simulator-99-update-77) (search summary only)

### Inferences
- The dominant Roblox pattern is **two axes**: one exclusive "tier" slot (variant / main mutation) plus an orthogonal stackable layer (attributes, traits, Shiny). Grow a Garden 1 is the outlier that goes fully open, and its own sequel pulled back toward the two-axis model.
- Grow a Garden keeps unlimited stacking legible through three tools: an exclusive variant group, combo mutations that **merge and delete** ingredients (so the list shrinks while value rises), and pairwise incompatibilities. Reel It In's Golden/Albino could form an exclusive "colour variant" group, with weather-like effects (StormCharged, Bioluminescent, VoidTouched) as the stackable layer.

### Gaps
- No primary (developer) source for any Grow a Garden cap or formula; the Fandom wiki was not reachable (HTTP 402).
- Not researched for lack of budget: Bee Swarm Simulator, Sol's RNG, Anime Defenders traits. From general knowledge (unverified): Sol's RNG auras and Anime Defenders/Vanguards traits are one-per-item with rerolls, not stacks.
- Pet Simulator 99 Shiny/Rainbow stacking rules are only weakly sourced.

## How do they combine value: multiplicative, additive, or best-only?

### Takeaway
The games that stack use an **additive bracket** (each mutation contributes its multiplier minus 1), with at most one **multiplicative** "variant" term outside the bracket. Pure multiplication of every mutation is used by no game found; Fisch uses "highest priority wins" for the main slot.

### Cited Findings
- Grow a Garden: Crop Value = Base Value x (Weight / Base Weight)^2; Mutation Multiplier = Variant x (1 + ΣMutations - Number of Mutations); Total = Crop Value x Mutation Multiplier. Equivalent to Variant x (1 + Σ(m_i - 1)). Worked: Gold + Chilled 2x + Windstruck 2x + Choc 2x = 20 x (1 + 6 - 3) = 80x; Gold + Frozen = 20 x 10 = 200x — [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/)
- Another guide's example in the same form: Shocked + Frozen = 1 + 99 + 9 = 109x; Golden + Shocked = 20 x 100 = 2,000x — search-result summary of [Grow a Garden calculator/guide sites](https://www.gamezebo.com/walkthroughs/grow-a-garden-calculator/) (exact page not confirmed)
- Grow a Garden 2: Final value = Base x Variant Multiplier x (1 + Additive Mutations) — [All Things How, 2026-06-20](https://allthings.how/stacking-mutations-in-grow-a-garden-2-how-the-multiplier-math-works/)
- Steal a Brainrot: TotalIncome = BaseIncome x (1 + Mutation + Trait1 + ... + TraitN + RebirthBonus + FriendBoost), each mutation contributing (multiplier - 1), e.g. Cyber 11x -> +10; traits roughly +0.1 to +1.0 each; friend boost +0.05 each capped +0.5; rebirth up to +1.0 — [rblxguide](https://rblxguide.com/games/steal-a-brainrot/updates/steal-a-brainrot-trait-stacking-math-2026). Beebom gives the same additive shape: (mutation + trait multipliers) x base, e.g. Lava 6x + Bombardiro 4x = 10x — [Beebom](https://beebom.com/steal-a-brainrot-mutations-and-traits-list). Older guides used a multiplicative form (100 x 1.25 x 2.5 = 312.5), which rblxguide calls a mistake — [rblxguide](https://rblxguide.com/games/steal-a-brainrot/updates/steal-a-brainrot-trait-stacking-math-2026)
- Fisch: when several mutations are eligible, higher multiplier wins, overridden by a per-mutation **Priority** stat (-1 to 5); if total chance exceeds 100%, lowest-priority mutations are cut until the sum is 100% (e.g. 3 x 45% = 135%: the lowest drops to 10%). Fischipedia gives **no** explicit formula for how attributes combine with the mutation multiplier — [Fischipedia](https://fischipedia.org/wiki/Mutations)
- General design math: additive bonuses in one pool have shrinking relative gains (three +100% mods give +100%, +50%, +33%) — [Warframe modding guide](https://cw-warframe-guides.github.io/guides/mod-adv/); Diablo 4 is additive within "buckets" and multiplicative between buckets — [Blizzard forums](https://us.forums.blizzard.com/en/d4/t/this-is-why-your-damage-sucks%E2%80%94a-psa-on-damage-modifiers/58203); a player argues multiplicative buckets "make damage numbers go exponential" (anecdotal) — same thread

### Inferences
- With Reel It In's current values, **all five mutations multiplied** = 1.5 x 2.5 x 4 x 6 x 10 = **900x**; the **additive bracket** 1 + (0.5 + 1.5 + 3 + 5 + 9) = **20x**; Golden as an outside variant term times the rest additive = 2.5 x (1 + 0.5 + 3 + 5 + 9) = **46.25x**. The additive bracket keeps a full stack only 2x above VoidTouched alone (10x), which bounds the economy; pure multiplication would make one stacked fish worth 90 VoidTouched fish.
- A "bucket" model fits the project: one multiplicative variant bucket (Golden or Albino, exclusive), one additive bucket for every other mutation, and Colossal as its own multiplicative bucket (it already behaves that way via weight).

### Gaps
- No developer-confirmed formula for any title. Several guide pages are internally inconsistent (rblxguide's summary says traits "multiply"; All Things How's GAG2 example contradicts its formula).

## How is a second / third mutation rolled?

### Takeaway
Games that stack apply extra mutations **over time from the environment** (weather ticks, pets, sprinklers, sprays) rather than rolling several at the moment of creation. One-slot games roll once at creation, with attributes rolled independently.

### Cited Findings
- Grow a Garden: weather (Rain, Frost, Night, Storms), sprinklers, pets (Kitsune, Raiju, Griffin), sprays and fertilizers, and admin weather apply environmental mutations **while the crop grows**; aging converts Amber -> Old Amber (~24 h) -> Ancient Amber (~48 h more) — [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/)
- Grow a Garden chances where stated: Gold 1% and Rainbow 0.1% chance to grow instead of a normal variant (rolled at growth); Moonlit up to six plants every two minutes at night; Weeping Branch applies Wilted once every six minutes; Friendbound odds rise with friendship pots — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)
- Grow a Garden 2: Gold from the Midas event, Rainbow from a small random chance during growth, Frozen from Snowfall, Electric from lightning; seed events can yield already-mutated fruit — [All Things How, 2026](https://allthings.how/stacking-mutations-in-grow-a-garden-2-how-the-multiplier-math-works/)
- Steal a Brainrot: traits arrive via events, rituals and natural weather (Rain, Snow, Starfall), not the conveyor roll — [Beebom](https://beebom.com/steal-a-brainrot-mutations-and-traits-list)
- Fisch: one mutation roll per catch with the overflow/priority rule; attributes rolled separately (Shiny/Sparkling 1% base); Appraisal can later grant a mutation — [Fischipedia](https://fischipedia.org/wiki/Mutations)
- Fish It: mutation-chance gear (enchants, bobbers, totems, potions) and Shiny-only gear affect separate rolls — [Bloxodes](https://bloxodes.com/wiki/fish-it/mutations)

### Inferences
- A fish is caught in one moment, so the Grow a Garden "weather over time" route maps best onto **fish living in the pond**: weather ticks could add a mutation to pond fish (Storm -> StormCharged, night -> Bioluminescent), which also gives the pond a reason to be watched. At catch time, independent per-mutation rolls with the existing chances keep multi-mutation catches naturally rare (product of small probabilities).

### Gaps
- No documented per-tick probabilities for Grow a Garden weather mutations; no source documents a "decaying chance per extra mutation" scheme in any Roblox game.

## How are many mutations displayed (UI and 3D model)?

### Takeaway
Each mutation gets its own distinct visual (tint, glow, particles, ice shell), layered on the model; text lists the tags as name prefixes (Fisch) or a hover/inventory tooltip (Grow a Garden); traits get an emoji above the head (Steal a Brainrot). No source documents a colour-blending rule.

### Cited Findings
- Grow a Garden visuals: Gold golden and shiny; Rainbow continuously changing colours with particles; Wet dripping particles; Moonlit purple glow; Frozen encased in ice. Mutations are read by hovering the crop or viewing it in the inventory — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations)
- Subzero gives a light-blue colour with snowflake effects; Touchdown orange and brown — search-result summary of [Sportskeeda](https://www.sportskeeda.com/roblox-news/all-mutations-grow-garden) (unverified fetch)
- Fisch name format concatenates attributes and mutation as prefixes: "Glitched Shiny Sparkling Big Silver Isonade"; each mutation has its own image; pattern mutations (Mosaic) derive their pattern from the fish's weight — [Fischipedia](https://fischipedia.org/wiki/Mutations)
- Steal a Brainrot: mutations recolour the whole model (Gold fully golden, Diamond fully blue); traits change the aura and show a unique emoji above the head — [Beebom](https://beebom.com/steal-a-brainrot-mutations-and-traits-list). Individual trait contributions are not shown in-game; players use community calculators — [rblxguide](https://rblxguide.com/games/steal-a-brainrot/updates/steal-a-brainrot-trait-stacking-math-2026)

### Inferences
- A workable split for many mutations: one **body tint** from the exclusive variant (Golden or Albino), and additive mutations as **non-colour layers** (particles, neon fin colour, glow, aura). Text: a short prefix for 1-2 tags, then a compact badge row with "+N" overflow. Showing the per-mutation value breakdown would fix the confusion Steal a Brainrot players report.

### Gaps
- Exact Grow a Garden tooltip / inventory name format was not confirmed by any fetched source.
- No source on performance budgets for many layered effects on one model.

## Economy problems with uncapped stacking, and mitigations

### Takeaway
Little direct evidence of documented stacking crises was found. The observable signals are design moves rather than post-mortems: Grow a Garden caps growth with exclusive groups and ingredient-consuming combos, and its sequel switched to a tighter variant x additive model. The additive bracket itself is the main mitigation in use.

### Cited Findings
- Grow a Garden's best stack reaches x201,050 (60 mutations) — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations); the sequel uses a tighter model than the original's freer stacking — [All Things How](https://allthings.how/stacking-mutations-in-grow-a-garden-2-how-the-multiplier-math-works/)
- Grow a Garden caps sources rather than the stack: Moonlit has a server cap per interval (six plants every two minutes); Butterfly resets a 5+ stack to a single Rainbow — [Pocket Tactics](https://www.pockettactics.com/grow-a-garden-mutations); [All Things How](https://allthings.how/grow-a-garden-mutations-all-types-how-to-get-them-stacking/)
- Fisch caps total mutation chance at 100% and drops the lowest-priority ones — [Fischipedia](https://fischipedia.org/wiki/Mutations)
- Steal a Brainrot: same-name traits do not stack; friend boost capped at +0.5; misreading the stacking math leads players to overpay in trades — [rblxguide](https://rblxguide.com/games/steal-a-brainrot/updates/steal-a-brainrot-trait-stacking-math-2026)
- Grow a Garden trading markets re-priced sharply after pet nerfs (Seal and Koi), with in-game average prices lagging asks; this is about pets, not mutations — [GGWTB](https://ggwtb.com/blog/grow-a-garden-pets-value-trading-guides-after-beanstalk-update) (search summary only)
- Additive pools give diminishing relative returns (+100%, +50%, +33%) — [Warframe guide](https://cw-warframe-guides.github.io/guides/mod-adv/); diminishing-returns curves push players to spread investment — [TV Tropes](https://TVTropes.org/pmwiki/pmwiki.php/Main/DiminishingReturnsForBalance)

### Inferences
- For Reel It In (no trading), the risk is **pond income and sell value runaway**, not trade exploits. Mitigations that map directly: (1) an additive bracket for stacked mutations; (2) one exclusive variant group (Golden / Albino); (3) only one multiplicative Colossal term; (4) optional soft cap on the bracket (e.g. diminishing weight per extra mutation) checked in `tools/sim/economy.luau` and `longhorizon.luau`; (5) since luck already scales rare tiers, make sure stacked-mutation chance is not also multiplied by rod mutation % in a way that makes 3+ stacks common.
- Mutation Index rewards (per cell) should count each mutation present, not combinations, or the grid grows combinatorially.

### Gaps
- No developer post-mortem or DevForum thread found documenting inflation caused by uncapped mutation stacking; no first-party patch notes for a Grow a Garden stacking nerf (searched, none surfaced).
