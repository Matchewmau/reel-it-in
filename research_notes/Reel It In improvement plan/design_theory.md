# Design Theory for Core Loops, Progression and Engagement (applied to Reel It In)

Scope note: research was capped at about 18 tool calls. Primary sources were fetched for Pecorella's "Math of Idle Games" (Parts I and III), Daniel Cook's "Loops and Arcs", and Zendle & Cairns (2018). Other items come from search-result summaries of primary sources and are marked as such. Anything I could not verify is listed under Gaps, not stated as fact. Reel It In specifics come from the project's CLAUDE.md "GDD deviations" table (pity Epic+ in 40, 25% offline earnings capped at 2h, slot prices x150, rod pull 25k).

## 1. Nested loop design: how should the catch loop, idle income loop and collection meta-loop interlock?

### Takeaway
Cook's model splits a game into **loops**, which deliver value by being repeated and build mastery, and **arcs**, which deliver a one-time payload and then lose most of their value. Reel It In's catch and idle loops are loops. Quests, the guide chain and first-time Index discoveries are arcs. Arcs should be layered on top of the loops rather than replacing them, and the core loops should stay fun with every arc removed.

### Cited Findings
- A **loop** is a cycle: the player holds a mental model, acts, gets feedback and updates the model. Loops are fractal: they run at many levels and frequencies at once. Cook says loops "tend to deliver value through the act of being exercised." — [Lost Garden, Loops and Arcs (2012)](https://lostgarden.com/2012/04/30/loops-and-arcs/)
- An **arc** is "a broken loop you exit immediately". It delivers a payload such as story or a reveal, and the value of repeat exposure "drops sharply" once that payload is consumed. — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)
- Stringing arcs together extends retention but risks a "content treadmill", where the business fails if content production stops. — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)
- Loops work best with interrelated actions, crisp cause and effect, and functional feedback. Over time they build "wisdom": an overall understanding that lets players take on new situations with confidence. — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)
- Cook's design test: remove the arcs (puzzles, missions, non-functional narrative) and check whether the remaining loops stand on their own. He reports this usually works. Loop-heavy designs suit ongoing-revenue (IAP) models and arc-heavy designs suit retail. — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)
- In idle games, the session-scale loop is "buy generator → production rises → afford next generator". Prestige is the meta-loop: it resets most progress for a persistent multiplier, and "each prestige allows the player to get farther through the cost curve before falling behind." — [Pecorella, Math of Idle Games Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)

### Inferences
- Proposed three-layer structure for Reel It In:
  - **Moment-to-moment** (5–20 s): cast, bite, reel, then the reveal of rarity, weight and mutation.
  - **Session** (5–30 min): spend catch value on slots, bait and rods, which raises pond gold per second and lets the player afford better bait.
  - **Meta** (days to weeks): Index completion, mutation hunting, rod and pull pity, and server flex on Best Catches.
- The interlock rule: **each loop's output must be another loop's input.**
  - Catches feed the pond, and the pond produces gold.
  - Gold buys luck and bait, which feeds the catch loop.
  - Catches fill the Index, which pays permanent Luck back into the catch loop.
- If a loop's output only feeds itself (for example, gold that can only buy more gold), it collapses into a pure number treadmill.
- Daily quests and guide steps are arcs. Using Cook's test, the catch loop should be enjoyable with quests turned off. That argues for investing in reel-minigame variety (section 5) over adding more quest content, which is a treadmill.
- Idle income should support active fishing, not replace it. Egg, Inc. caps offline gains at 2 hours to push progress toward active play (see section 3), and Reel It In already does the same: 25% of pond income, up to 2h.

### Gaps
- I could not fetch Deconstructor of Fun teardowns; the search returned unrelated results. There is no sourced DoF framework here.
- I could not fetch Cook's "skill atoms" post. It is linked from Loops and Arcs but not summarized in it.
- Machinations.io economy-modelling material was not reached.

## 2. Reward psychology: variable ratio, anticipation, rarity reveals, juice, SDT, and long-term play versus burnout

### Takeaway
The best evidence on sustained, healthy play comes from Self-Determination Theory (SDT): games "pull" players by satisfying autonomy, competence and relatedness. When those needs go unmet, players show **obsessive** passion: more play, more tension after play, and less enjoyment. When they are met, players show **harmonious** passion. Juice multiplies the felt reward of each action at no economic cost. Variable reward should sit on **free** actions (casting) rather than paid ones (section 7).

### Cited Findings
- Ryan, Rigby & Przybylski (2006, *Motivation and Emotion*, 4 studies): the psychological "pull" of games comes largely from their capacity to engender autonomy, competence and relatedness, and "not all video games are created equal" at satisfying these needs. The work produced the PENS (Player Experience of Need Satisfaction) measure. — [Springer DOI 10.1007/s11031-006-9051-8](https://www.doi.org/10.1007/S11031-006-9051-8); [CSDT PENS page](https://selfdeterminationtheory.org/player-experience-of-needs-satisfaction-pens/) (search summary)
- Przybylski, Weinstein, Ryan & Rigby (2009), "Having to versus Wanting to Play":
  - Low need satisfaction was associated with obsessive passion, more play, greater tension after play, and low enjoyment.
  - High need satisfaction was associated with harmonious passion, enjoyment, and energy after play.
  - High amounts of play related negatively to well-being **only** to the extent that players reported obsessive passion.
  - Source: [Essex repository](https://repository.essex.ac.uk/1605/) (abstract via search summary)
- Formosa & Obst (2022): need satisfaction from games predicted both kinds of passion, but obsessive passion was specifically predicted by low need satisfaction. — [QUT eprints](https://eprints.qut.edu.au/228092/1/Formosa_et_al_2022_Accepted.pdf) (search summary)
- Juice and game feel: Vlambeer's "Art of Screenshake" (Jan Willem Nijman, INDIGO 2013) takes a dull shooter and applies about 30 small tweaks. Recreations list among them: animation and sound, lower time-to-kill, muzzle flash, impact effects, enemy knockback, permanence (debris and smoke), camera lerp, screenshake, hit pause, weapon recoil, and a meaningful game-over screen. The exact list differs between sources. — [Game Developer](https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games); [DK Liao recreation](https://dkliao.itch.io/the-art-of-screenshake-recreation/devlog/451576/quick-breakdown-of-all-the-effects)
- Concrete Nuclear Throne numbers from a Nijman interview, reported second-hand: bullets travel 16 px/frame with a 0–4° spread; the camera is kicked back 6 px against the aim direction; screenshake +4, decaying quickly. — [infovore summary](https://infovore.org/?p=5275) (search summary)
- Goal-gradient effect (Kivetz, Urminsky & Zheng 2006, *J. Marketing Research*):
  - People accelerate effort as a reward gets closer.
  - A 12-stamp card with 2 free stamps was completed faster than a 10-stamp card. Both needed 10 purchases.
  - A stronger acceleration tendency predicted greater retention and faster re-engagement.
  - Sources: [Columbia PDF](https://business.columbia.edu/sites/default/files-efs/pubfiles/1200/goalgradient.pdf); [Columbia summary](https://business.columbia.edu/insights/chazen-global-insights/goal-gradient-hypothesis-resurrected-purchase-acceleration)
  - The "10 vs 15 days" median appears in only one secondary source; it is unverified.

### Inferences
- Map SDT onto Reel It In:
  - **Competence**: the reel skill check, perfect-catch feedback, and visibly better rods.
  - **Autonomy**: choice of biome, bait and which fish to slot, sell or show off. Strict bait-biome rules help only if the choice is informed.
  - **Relatedness**: Show Off, visiting ponds, blessing, and Best Catches.
- The 2009 result suggests a design KPI that goes beyond session length: **post-session feeling**. Long sessions are fine. Sessions driven by "having to" (streak loss, timers) predict tension and lower well-being.
- Rarity reveals should spend their juice in proportion to rarity, so a Mythic feels categorically different. That means escalating hit-pause, camera punch, colour flash, sound, and a server-wide callout. Keep Commons quick (under 1 s) so the repeated loop is not slowed; reveal time is a cost paid on every cast.
- Anticipation is a free reward. The bite "!" and the wait-to-bite window are where anticipation lives. Short, variable waits with readable tells, such as bobber nibbles before the real bite, add anticipation at no economic cost.
- Goal gradient: show Index progress as "X / Y, 2 left in Freshwater". Seed starting progress the honest way, by counting the first guaranteed catch. The same principle explains why pity counters should be **visible** (section 4).

### Gaps
- I did not find primary research quantifying the near-miss effect in games, as opposed to slot machines. Near-miss is therefore not included as a sourced technique. It is also ethically risky when applied to paid rolls.
- I did not fetch the Hooked model (Eyal), Schell's *Art of Game Design*, or Swink's *Game Feel* summaries. No sourced claims from them here.
- I did not find PENS effect sizes or subscale numbers in the material reached.

## 3. Progression and economy math for idle and incremental systems

### Takeaway
The canonical idle formula is cost = base × r^owned, with production growing roughly linearly in owned and multipliers on top. Costs eventually outrun income and create a wall. Multipliers and milestones temporarily pull income back ahead. Prestige converts the wall into a reset with a sublinear (root) reward on lifetime earnings, so each run reaches further.

### Cited Findings
- Core formulas:
  - Next cost: `cost_next = base × r^owned`
  - Production: `production = base_prod × owned × multipliers`
  - Bulk buy of n units with k owned: `b × r^k × (r^n − 1)/(r − 1)`
  - Maximum affordable: `floor(log_r(c(r−1)/(b·r^k) + 1))`
  - Source: [Pecorella Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)
- Example values (AdVenture Capitalist Lemonade Stand): r = 1.07, base production 1.67/s, base cost about 4. Owning 25 and 50 stands each gives ×2. — [Pecorella Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)
- Exponential costs eventually overtake polynomial production. The early game has surplus income; later, waits become "too long". This wall is intended, to prompt prestige. — [Pecorella Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)
- Without varied multipliers, "the newest generator is nearly always dominant". Varying per-generator multipliers shifts which generator matters and creates real decisions. — [Pecorella Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)
- Prestige formulas (p = prestige currency):

  | Game | Formula | Earnings needed to double p |
  | :--- | :--- | :--- |
  | Realm Grinder | p = (√(1 + 8·c_max/10¹²) − 1)/2 | 4× |
  | AdVenture Capitalist | p = 150·√(c_lifetime/10¹⁵) | about 3–4× |
  | Cookie Clicker | p = ∛(c_lifetime/10¹²) | about 8× |
  | Egg, Inc. | Δp = (c_run/10⁶)^0.14 | 128× |

  Source: [Pecorella Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- Egg, Inc. caps offline gains at 2 hours to push progress toward active play. Clicker Heroes has no cap, so players can farm resets at the same point. — [Pecorella Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- Run lengths should vary, like the progression itself: vary multipliers, upgrade timing and reset targets. Milestone multipliers (at 300, 400 and 500 owned in the example sheet, with 16× at 500) cause "bursts" of purchases. — [Pecorella Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)

### Inferences
- The slot-price ladder (500 / 2.5k / 12k / 60k / 250k, all ×150 in Reel It In) is a discrete exponential with r ≈ 4.2–5 per slot. Income grows by catching heavier and rarer fish rather than by buying generators. The project's sim targets of slot 4 at about 5 min, slot 8 at about 108 min are the Pecorella "wall" by another name.
- Pecorella's "milestone burst" maps to Reel It In as **per-species milestone multipliers**. For example, owning N of a species, or completing a biome, multiplies that species' pond income. This creates purchase-and-catch bursts and stops "newest/rarest fish dominates" from being the only decision.
- **Prestige candidate.** No rebirth system exists today. If one is added, use a root on lifetime gold, as Cookie Clicker and AdVenture Capitalist do, so doubling the prestige reward needs about 4–8× more earnings. Keep Index, Mutations and cosmetics permanent through the reset, and reset only gold, slots and pond. This preserves collection pride, which matters for a collecting game more than a pure idler.
- Sinks: bait is consumable and gacha pulls are a sink, but late-game gold may need more sinks, such as pond cosmetics, fusion fees or rod upgrades. Each sink should feed status or collection, not just delete gold. Verify with `tools/sim/economy.luau` per project rules.
- The 2h offline cap matches Egg, Inc.'s; that is supporting precedent for the existing design choice.

### Gaps
- Pecorella Part II (generator variation) and his GDC talk were not fetched.
- There is no sourced numeric guidance on "ideal wait time per wall" for a session-based Roblox game. This has to come from the project sim and live telemetry.
- Machinations inflation-control material was not reached.

## 4. Collection meta design: bestiaries, rarity tiers, pity, variants, duplicates

### Takeaway
Industry practice is low base rates plus a soft pity ramp plus a hard pity guarantee, with the **consolidated** (effective) rate published alongside the base rate. Genshin's 5★ characters: 0.6% base, 1.6% consolidated, soft pity from about pull 74, hard pity at 90. Roblox **requires** numeric odds disclosure for any paid random item, including those bought with currency that was bought with Robux, and requires PolicyService gating.

### Cited Findings
- Genshin Impact 5★ character banner:
  - 0.6% base rate; 1.6% consolidated rate including pity, which works out to one per 62.5 pulls on average.
  - Hard pity at 90.
  - Soft pity starts at about pull 74–75. This comes from community data; the curve is not officially published.
  - Weapon banner: soft pity about 63, guarantee at about 77–80.
  - Sources: [Genshin Wiki](https://genshin-impact.fandom.com/wiki/Wish); [KQM library](https://library.keqingmains.com/general-mechanics/gacha); [HoYoLAB analysis](https://www.hoyolab.com/article/497840) (search summary)
- Roblox Paid Random Items policy:
  - Creators must show actual numerical odds before purchase. This applies to Robux and to in-experience currency bought with Robux, including indirect currencies such as keys or tickets.
  - Displayed odds must be updated if they change during an event.
  - Resulting items may not be traded or sold for Robux or anything of value.
  - Creators must use PolicyService (`ArePaidRandomItemsRestricted`) so ineligible users cannot access paid random generators.
  - Sources: [Roblox Creator Docs: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items); [Randomized virtual items policy](https://create.roblox.com/docs/production/monetization/randomized-virtual-items-policy)
- Goal gradient: effort accelerates near completion, and illusory progress speeds completion (Kivetz et al. 2006; section 2). This applies directly to completion sets. — [Columbia](https://business.columbia.edu/sites/default/files-efs/pubfiles/1200/goalgradient.pdf)

### Inferences
- **Publish the consolidated rate.** Reel It In's "pity Epic+ in 40" should be shown as both the base rate and the effective rate including pity, plus a visible counter ("Epic+ guaranteed in 12 pulls").
- **Policy point to check:** the rod gacha is priced in earned gold today, so the paid-random-items rule applies only if gold or pulls can ever be bought with Robux. Once any Robux product touches gold or pulls, odds display and PolicyService gating become mandatory. Wire `ArePaidRandomItemsRestricted` in from the start. (Policy text is cited above; its application to this game is my inference.)
- **Duplicates must always be worth something.** Every duplicate should feed one of:
  - Sell value, which already exists.
  - Fusion or upgrade (rod fusion is "not built yet").
  - Index tiers, e.g. bronze/silver/gold per species for catching 1/10/50, or catching every mutation.
  - Heavier-record tracking: a duplicate can still beat your personal best weight.
- The weight roll (0.75–6.0× skewed, 1.5% Colossal) already makes duplicates potentially valuable. Surface "New personal best!" on duplicates.
- **Variant layer:** species × mutation × weight class turns 12 species into a long-tail collection. A "Mutation Index" (species × mutation grid) is a cheap content multiplier without new rigs. Weather-gated mutations already create natural chase windows without fake urgency.
- **Seasonal and limited items:** limited-time collectibles create FOMO (see section 7). The safer pattern is rotating availability that **returns** on a published schedule, so nothing is lost forever, especially for a child audience.

### Gaps
- I did not find sourced data on the optimal number of rarity tiers, or on Index-completion retention lift, for Roblox games specifically.
- There is no academic source on pity systems' effect on spending or harm; the descriptions above are industry facts, not evidence about effects.

## 5. Mastery in the reel minigame: keeping a skill check interesting over hundreds of repetitions

### Takeaway
The best-documented reference, Stardew Valley, uses a momentum-based catch zone. Zone size scales with skill level, per-species fish behaviour sets difficulty, and a "Perfect" catch (never leaving the zone) gives a tangible quality bonus. Its designer says it "starts out too hard" and should have had "a better curve". That is a direct lesson for onboarding.

### Cited Findings
- Stardew mechanic:
  - The player keeps the fish inside a movable green zone until a progress bar fills; leaving the zone drains the bar.
  - The zone has momentum, so it is easy to overshoot.
  - The bar is 96 px at Fishing level 0, +8 px per level.
  - The Training Rod sets the effective level to 5 for bar size.
  - Source: [Stardew Valley Wiki, Fishing](https://stardewvalleywiki.com/Fishing) (search summary)
- A "Perfect!" catch (the fish never leaves the zone) raises the fish's quality by one tier if it is silver or gold. — [Stardew Valley Wiki](https://stardewvalleywiki.com/Fishing) (search summary)
- Eric Barone: "I think it starts out too hard… there should have been a better curve." The minigame was inspired by Donkey Kong Country: Tropical Freeze. — [PC Gamer](https://www.pcgamer.com/games/life-sim/a-lot-of-people-hate-it-but-i-think-its-fun-eric-barone-backs-stardew-valleys-fishing-minigame-but-does-admit-that-it-starts-too-hard)
- Commentary: in calm, cozy games the fishing minigame provides the tension and challenge. — [GamesRadar](https://www.gamesradar.com/why-i-love-fishing-mini-games) (search summary)
- Loops sustain value when cause and effect are crisp and the player's mental model keeps updating (Cook). — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)

### Inferences
- **Difficulty curve:** Reel It In's bar progression (base zone +0.04 per tier, `barSizeBonus` 0% → +55%) mirrors Stardew's +8 px per level. Barone's regret suggests the starter rod's first ~10 catches should be very forgiving, like a training rod.
- **Variety over hundreds of repetitions.** Give each species a readable "personality": dart, drift, sinusoid, or sudden dive, with rarer fish having more complex patterns. This keeps the player's mental model updating (Cook's loop condition) and makes rarity felt in the hands, not only in the reveal.
- **Perfect-catch bonus:** a small but meaningful reward, such as a weight bump, a mutation-chance bump, or an Index "Perfect" stamp, as Stardew does with quality. Consecutive perfects can build a combo that boosts the next cast's luck slightly, with a cap. This gives skilled players progression while idle players still progress.
- **Skill must never gate the collection.** Failing should lose the fish, not the bait, or should allow a "fallback" catch at reduced value. This keeps competence frustration from turning into obsessive "having to" play (section 2).
- Accessibility: provide an assist option (larger zone, slower fish). It fits the existing persisted `PlayerSettings`.

### Gaps
- I did not find sourced data on how many repetitions until a skill minigame bores players, or on the retention effect of perfect or combo systems.
- No analyses of Roblox fishing games (e.g. Fisch) were reached.

## 6. Goal structures: quests, achievements, passes, collection logs, short/medium/long goal stacking

### Takeaway
The goal-gradient research supports showing **progress toward near-complete goals** and seeding legitimate early progress. Cook's arcs framing says quests and passes are consumable arcs that should point players back into the loops rather than replace them.

### Cited Findings
- Effort accelerates as a reward approaches. Illusory head-start progress speeds completion, and acceleration predicts retention and re-engagement. — [Kivetz et al. 2006, Columbia](https://business.columbia.edu/sites/default/files-efs/pubfiles/1200/goalgradient.pdf); [Columbia summary](https://business.columbia.edu/insights/chazen-global-insights/goal-gradient-hypothesis-resurrected-purchase-acceleration)
- Arcs strung together extend retention but create a content treadmill. — [Lost Garden](https://lostgarden.com/2012/04/30/loops-and-arcs/)

### Inferences
- Goal stacking for the HUD: always show one goal at each horizon.
  - **Short** (under 5 min): the next guide step or daily quest.
  - **Medium** (one session): the next slot or rod, with gold-to-go and an ETA at current gold per second.
  - **Long** (multi-day): the nearest Index milestone or mutation set ("2 species left for +5% Luck").
- The existing SidebarController (Active Quests) could rank by "closest to completion" to exploit goal gradient honestly.
- Daily quests should be **completable in one normal session, and skippable without penalty**. Avoid streaks that punish absence (section 7). Daily rewards are fine as "welcome back" gifts that do not reset to zero on a missed day.
- A season or battle pass is an arc treadmill that needs a content cadence. Only build one if a live-ops team can feed it. If built, make the free track complete and meaningful, and never sell time-limited exclusivity to children.

### Gaps
- The "always have 3 goals visible" heuristic is widely repeated in industry but I found no primary source or data for it. Treat it as practitioner opinion.
- I did not reach sourced data on battle-pass retention or achievement-system effects.

## 7. Ethics: dark patterns, children, and loot box harm

### Takeaway
Correlational evidence consistently links loot box spending to problem gambling at about r = 0.26–0.27. The link is about 5× stronger than for other microtransactions. Regulators have already penalised manipulative purchase flows aimed at children: Epic paid $245M in refunds plus a $275M COPPA penalty. For a Roblox game with a young audience, the line is:
- Disclose odds.
- Gate paid randomness.
- Keep randomness on free actions.
- No fake urgency, no punishing streaks, no friction-free accidental purchases.

### Cited Findings
- Zendle & Cairns (2018, *PLOS ONE*):
  - Sample: n = 7,422 adult gamers recruited from Reddit; 78% had bought loot boxes.
  - Loot box spending rose at each step of problem-gambling severity (PGSI): Kruskal-Wallis χ²(3) = 284.3, p < .001, η² = 0.054, a small-to-medium effect.
  - Other microtransactions: η² = 0.004. The authors say the effect is more than 5× smaller, so the link is specific to loot boxes.
  - The design is correlational, so causality is unknown.
  - The authors recommend parental advisories, age restriction, and regulating loot boxes as gambling.
  - Source: [PLOS ONE](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0206767)
- Garea et al. (2021) meta-analysis:
  - Loot box spending vs problem gambling: r = 0.26 (r = 0.37 trim-and-fill), from 15 studies.
  - Loot box spending vs excessive gaming: r = 0.25, from 7 studies.
  - The authors call it small but replicable and potentially clinically relevant.
  - Source: [International Gambling Studies 21(3), via RePEc](https://ideas.repec.org/a/taf/intgms/v21y2021i3p460-479.html) (search summary)
- Spicer et al. (2021) systematic review and meta-synthesis: mean r = 0.27 between loot boxes and problem gambling, across 12 of 13 publications. — [BCU open access](https://www.open-access.bcu.ac.uk/14466/1/Spicer_Loot_Boxes_Problem_Gambling_2021.pdf) (search summary)
- FTC vs Epic Games:
  - **$245M** consumer refunds over billing practices; Epic locked the accounts of customers who disputed unauthorised charges.
  - The complaint alleged children could rack up charges without parental involvement.
  - A separate **$275M** COPPA penalty.
  - The order was finalised in March 2023; more than $72M in refunds was sent in December 2024.
  - Sources: [FTC refund release](https://ftc.gov/news-events/news/press-releases/2024/12/ftc-sends-refund-payments-consumers-impacted-epic-games-unlawful-billing-practices?os=w); [PBS NewsHour](https://www.pbs.org/newshour/nation/fortnite-maker-epic-games-to-settle-ftc-case-pay-520-million-in-penalties-and-refunds)
- Zagal, Björk & Lewis, "Dark Patterns in the Design of Games" (FDG 2013): defines dark game design patterns as elements whose purpose can be seen as questionable or unethical because the creator's interests diverge from the player's. — [Chalmers record](https://research.chalmers.se/en/publication/177148)
- Counterpoint: Deterding, Stenros & Montola, "Against 'Dark Game Design Patterns'" (DiGRA 2020), argue that labelling individual features as inherently unethical is conceptually flawed, and that context and intent matter. — [White Rose eprints](https://eprints.whiterose.ac.uk/156460/1/DiGRA_2020_paper_189.pdf)
- Roblox requires numeric odds disclosure and PolicyService gating for paid random items, including indirect currencies, and forbids trading their results for value. — [Roblox Creator Docs](https://create.roblox.com/docs/production/monetization/paid-random-items)
- SDT evidence: play driven by unmet needs ("having to") predicts tension and lower enjoyment. Heavy play harms well-being only alongside obsessive passion. — [Przybylski et al. 2009, Essex](https://repository.essex.ac.uk/1605/) (abstract via search summary)

### Inferences
Proposed practical ethics checklist for Reel It In, consistent with the project's own Economy and Experience Designer rules:
- **Randomness on free actions is fine** (casting a line). **Randomness bought with Robux, directly or through currency, triggers loot-box concerns.** Prefer selling deterministic items (a specific bait pack, cosmetics, slot expansions) over Robux-bought pulls.
- If paid pulls exist:
  - Show odds and the consolidated rate.
  - Show a visible pity counter.
  - Gate with PolicyService.
  - Avoid near-miss reveal animations that imply "almost got it".
  - Avoid multi-pull discounts that push spending toward larger bundles. The current 10-pull at 225k gold is earned gold, so it is lower risk.
- **No fake urgency.**
  - Weather events are real, server-wide and recurring, which is fine.
  - Do not add countdown-timer shop offers or "last chance" limited fish that never return.
- **No punishing streaks.** Daily rewards should not reset to day 1 on a missed day; this avoids the "having to play" dynamic that the 2009 SDT study links to tension.
- **Purchase friction for children.** Use clear confirm dialogs and clear labelling of paid versus earned items; the Experience Designer rule already says so. The Epic case shows regulators treat accidental or child purchases as unlawful billing.
- **The free experience must be complete.** All species, the Index and mutations should be obtainable without paying.
- The Deterding et al. critique suggests judging features in context (audience, monetization, reversibility) rather than by checklist alone. Apply stricter standards here because the audience skews young.

### Gaps
- The full Zagal et al. pattern list could not be extracted: the PDF was unreadable and the deceptive.design page had only the abstract. Commonly cited names include grinding, playing by appointment, pay to skip, pre-delivered content, monetized rivalries, social pyramid schemes and impersonation. These are from my memory, **not verified** in this session.
- No longitudinal or causal loot-box studies were reached. All cited evidence is correlational.
- Evidence on loot box harm in **children** specifically (as opposed to adults or adolescents) was not reached; the Zendle & Cairns sample was 18+. Children's-code or regulatory guidance (UK ICO Age Appropriate Design Code, Belgium and Netherlands loot box rulings) was not fetched.
- No research specific to the Hooked model (Eyal) was reached.
