# Prestige meta-shop design in idle / incremental / tycoon games

Scope: how the shop a prestige currency is spent in is structured (Cookie Clicker, AdVenture Capitalist, Egg, Inc., Realm Grinder, Antimatter Dimensions, Clicker Heroes, Trimps, Idle Slayer, Kittens Game), formulas and reset timing, milestone/keep patterns, and pitfalls. Context: Reel It In's Tide Reset pays Tide Pearls = floor(sqrt(Gold earned this run / 1M)), ~21 Pearls at ~3 h, and today buys only 4 flat stat lines.

Source-quality note: most game-specific numbers come from fan wikis (fandom, wiki.gg) and community guides, not developer documents. Several official-ish pages (Egg Inc Epic Research, AdCap Angel Upgrades on fandom, a Reddit mirror) refused automated fetches (HTTP 402/403), so some numbers below are from search snippets of those pages and are marked as such.

## 1. What well-known games sell in their prestige shop (structure and content)

### Takeaway
Every long-lived example mixes four kinds of purchase: (a) a passive "holding" bonus per unspent unit of currency, (b) permanent multipliers, (c) unlocks of new mechanics / content / QoL / automation, and (d) start-of-run boosts or "keeps". The richest shops (Cookie Clicker ~129 heavenly upgrades, Antimatter Dimensions milestones) lean heavily on unlocks, QoL and automation rather than ever-larger multipliers.

### Cited Findings
**Cookie Clicker (heavenly chips -> heavenly upgrades tree)**
- Prestige levels and heavenly chips are earned 1:1 on ascension; heavenly upgrades persist through all later ascensions. — [Cookie Clicker Wiki (wiki.gg), Prestige](https://cookieclicker.wiki.gg/wiki/Prestige) (via search snippet)
- The tree has ~129 upgrades; the wiki's guide shows 9 of 129 bought at the first ascension. — [Cookie Clicker Wiki, Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- First-ascension package (cumulative 365 chips): Legacy (1), Heavenly Cookies (3), How to Bake Your Dragon (9), Brand Biscuits, British Tea Biscuits, Macarons, Heavenly Luck (77), Permanent Upgrade Slot I (100), Heralds (100). — [Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- Legacy (1 chip) unlocks heavenly chips and makes the prestige-level bonus permanent; Heavenly Cookies (3 chips) = permanent +10% production; Tin of British Tea Biscuits (25 chips) = +12% production. — [Appuals Ascension guide](https://appuals.com/cookie-clicker-ascension-guide)
- Categories in the tree (from names/labels): unlocks/gates (Season Switcher 1,111; Golden Switch 999; Permanent Upgrade Slots I-V at 100 / 20,000 / 3,000,000 / 400,000,000 / 50,000,000,000), start-of-run boosts (Tin of Butter Cookies 25, Starter Kit 50, Starter Kitchen 5,000), QoL explicitly labelled (Label Printer 5M, Genius Accounting 2M, Inspired Checklist 900k, Golden Cookie Alert Sound 999,999), cosmetics (dairy selections 9 / 1M, wallpaper 99 / 10M, Sound Test ~100B). — [Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- Cost pattern: repdigits (1,111; 111,111; 222,222; 777 / 7,777 / 77,777; 99,999; 1,111,111,111) and an "angel line" priced in powers of 7 (Angels 7, Archangels 49, Virtues 343, Dominions 2,401, ... Chimera 7^9 = 40,353,607). Cumulative chips per recommended ascension climb ~5x per step (365 -> 2,185 -> 12,301 -> 62,217 -> 127,776 -> 825,019 -> 2.57M -> 32.9M -> 210M -> 1.6B). — [Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- "Permanent upgrade slots" are a keep mechanic: a chosen normal upgrade stays owned across ascensions (slots I-V cost 100 to 50B chips). — [Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide); [GamePretty Ascension and Permaslots guide](https://gamepretty.com/cookie-clicker-ascension-and-permaslots-guide/)
- A Heavenly cookie stand-type upgrade "unlocks 25% of the potential of your prestige levels" at 1,111 chips, i.e. upgrades that raise how much the held prestige level is worth. — [PocketGamer heavenly chips guide](https://www.pocketgamer.com/cookie-clicker/heavenly-chips-guide)

**AdVenture Capitalist (angel investors)**
- Each angel adds +2% to all profits before upgrades. — [gameplay.tips basic guide](https://gameplay.tips/guides/adventure-capitalist-basic-guide-angels-events-suits-badges.html); [Steam discussion](https://steamcommunity.com/app/346900/discussions/0/530646080843836486)
- Angel Upgrades are bought by sacrificing angels (spent angels are gone and lose their +2%), and angel upgrades are lost on reset and must be re-bought. — [AdVenture Capitalist Wiki, Angel Upgrades](https://adventure-capitalist.fandom.com/wiki/Angel_Upgrades) (search snippet; page refused fetch)
- Wiki guidance: profit angel upgrades are worth buying when they cost over ~1% of current angels; the game shows a confirmation prompt for purchases costing 1-15% of angels and a stronger warning above 15%. — [AdCap Wiki, Angel Upgrades](https://adventure-capitalist.fandom.com/wiki/Angel_Upgrades) (search snippet)
- "Angel effectiveness" upgrades raise the per-angel bonus (players report 2% -> 20% or 30%); e.g. "Angelic Rebellion" listed at 100 million angels. — [AdCap Wiki](https://adventure-capitalist.fandom.com/wiki/Angel_Upgrades); [Steam discussions](https://steamcommunity.com/app/346900/discussions/0/364039531219683031) (search snippets)

**Egg, Inc. (soul eggs, prophecy eggs, epic research)**
- Prestige pays Soul Eggs based on the run's earnings; each Prophecy Egg multiplies the Soul Egg bonus by 5% (compounding). Multiplier = ((105 + Prophecy Bonus)/100)^(number of Prophecy Eggs). — [Egg Inc Wiki, Egg of Prophecy](https://egg-inc.fandom.com/wiki/Egg_of_Prophecy?oldid=7373)
- Prophecy Eggs come from Contracts, Trophies and the Daily Gift Calendar (i.e. a second, non-reset currency earned from goals, not from resetting). — [Egg Inc Wiki, Egg of Prophecy](https://egg-inc.fandom.com/wiki/Egg_of_Prophecy?oldid=7373)
- Epic Research is bought with golden eggs (a separate currency, also sold for real money) and never resets on prestige; Soul Food raises the per-Soul-Egg bonus by +1% per level; Internal Hatchery Calm raises offline hatching; Hold to Hatch is manual-play QoL. — [TouchTapPlay best upgrades](https://www.touchtapplay.com/egg-inc-best-upgrades/); [LevelWinner guide](https://www.levelwinner.com/egg-inc-ultimate-guide-tips-tricks-running-egg-empire/)
- Prophecy Bonus epic research cost is given as 50,000 golden eggs on one wiki revision and 100,000 on a newer one (conflict). — [Egg Inc Wiki revisions](https://egg-inc.fandom.com/wiki/Egg_of_Prophecy?oldid=5264)

**Clicker Heroes (hero souls -> ancients; transcendence -> ancient souls -> outsiders)**
- Two layers: Hero Souls buy Ancients (niche bonuses); Transcendence resets Ancients, Gilds and Hero Souls for Ancient Souls, spent on Outsiders with broad effects. — [GameSkinny transcendence guide](https://www.gameskinny.com/tips/clicker-heroes-transcendence-guide/); [Clicker Heroes blog](https://blog.clickerheroes.com/clicker-heroes-hero-souls-complete-guide-to-power-up/)
- Ancient Souls = floor(5 x log10(total Hero Souls sacrificed)); unspent Ancient Souls give no passive bonus (unlike Hero Souls), so players spend them at once. — [Clicker Heroes blog, Ancient souls per transcension](https://blog.clickerheroes.com/ancient-souls-per-transcension-how-to-maximize-your-gain/)
- Outsider count conflicts between official blog posts (5 vs 9; wiki lists 9). — [Clicker Heroes blog](https://blog.clickerheroes.com/?p=2585)

**Antimatter Dimensions (milestones that grant keeps and automation)**
- Eternity Milestones unlock by number of Eternities and "either make you start with something or keep something upon Eternity, unlock an Autobuyer or provide an offline bonus". Examples: milestone 1 = IP-multiplier autobuyer; 4 = start each Eternity with all Infinity Upgrades; 5 = more Big Crunch autobuyer options; 8 = start with all Break Infinity upgrades; 9 = autobuy max Antimatter Galaxies. — [Antimatter Dimensions Wiki, Eternity Milestones](https://antimatter-dimensions.fandom.com/wiki/Eternity_Milestones)
- Infinity Upgrades are bought in a fixed order (top to bottom) and the rightmost row does not work inside challenges. — [AD Wiki Guide](https://antimatter-dimensions.fandom.com/wiki/Guide)

**Trimps (helium perks)**
- Perks have exponential costs with caps, e.g. Coordinated base 150k helium, x1.3 per level, cap 15; Anticipation base 1,000, x1.3, cap 10, unlocked by completing the Trapper challenge; Power II base 20,000, +500 per level (additive), uncapped, unlocked by beating Spire cell 30. — [Trimps Wiki, Coordinated](https://trimps.fandom.com/wiki/Coordinated?oldid=6591); [Anticipation](https://trimps.fandom.com/wiki/Anticipation?oldid=6805); [Power II](https://trimps.fandom.com/wiki/Power_II)
- Players compare perks by "(% increase) x (value) / (helium cost)" and community calculators (Perky) allocate helium. — [r/Trimps perk calculator thread (mirror)](https://reddit.birdcat.cafe/r/Trimps/comments/4t47bs/javascript_based_perk_calculator)

**Realm Grinder (factions, research gated by reincarnation count)**
- Research unlocks at Reincarnation 16; facilities tied to factions; research points capped at 5,000 per facility (v3.0). — [PC Gamer guide](https://www.pcgamer.com/realm-grinder-guide/2); [Realm Grinder Wiki, Research](https://realm-grinder.fandom.com/wiki/Research)
- Prestige count gates whole new systems (factions, research, later ascension layers). — [Realm Grinder Wiki, Research](https://realm-grinder.fandom.com/wiki/Research)

**Idle Slayer / Kittens Game**
- Idle Slayer: the Ascension Tree resets on Ascension, but unlocked Divinities persist (disabled until re-enabled for 50 SP); "Astral Slayer" (500M Slayer Points) makes ASTRAL-tagged upgrades survive the higher reset. — [Steam discussion quoting the dev Discord, 2021](https://steamcommunity.com/app/1353300/discussions/0/3110266679773743940/)
- Kittens Game: Paragon is earned per kitten at reset; the Metaphysics tree is bought in ordered tiers and several nodes modify challenge runs ("The Adjustment Bureau"). — [r/kittensgame (mirror)](https://reddit.birdcat.cafe/r/kittensgame/comments/1429j1h/what_should_i_focus_on_next_in_my_game); [Metafilter thread](https://metafilter.com/188176/yet-another-incremental-game)

### Inferences
- Reel It In's 4 flat lines match only the "permanent multiplier" bucket. The reference games get depth from the other buckets: unlocks (new water, new systems), QoL/automation, start-of-run boosts and keeps (permanent upgrade slots, "start with"), and cosmetics/titles.
- A good fishing-tycoon mapping: "start with N Gold / first slot pre-bought" (Starter Kit), "keep one creature / one pond slot" (permanent upgrade slot), auto-sell filters or auto-place (AD autobuyers), bait or rod-shard income (Egg Inc Epic Research), cosmetic pond themes (CC wallpapers).
- AdCap's "spend the currency and lose its passive bonus" tension is a recognised design (confirmation prompts at 1% / 15%), but it adds anxiety; Clicker Heroes' Ancient Souls show the cleaner alternative: no holding bonus, so spending is never a loss.

### Gaps
- Full Egg, Inc. Epic Research table (costs, max levels) not retrieved (wiki refused fetch).
- AdCap per-upgrade angel cost table not retrieved.
- NGU Idle, Melvor Idle, Idle Miner Tycoon prestige shops: no reliable sources found in this pass.

## 2. Tree vs flat list vs tiered shop; cost curves, caps, keeping each reset meaningful

### Takeaway
Big games use tiered/ordered structures where prestige count or total currency gates new nodes, exponential per-level costs (x1.3 typical in Trimps) with hard caps on strong perks, and uncapped but slow additive/linear lines as currency sinks. Variety (new categories unlocking each reset) is what keeps later resets meaningful, not ever-bigger numbers.

### Cited Findings
- Cookie Clicker is a tree with prerequisites (Starter Kit needs Tin of Butter Cookies; Golden Switch needs Heavenly Luck; Kitten Angels needs Dominions) and costs that rise ~5x per recommended ascension, so each ascension opens a new "shelf". — [Cookie Clicker Wiki, Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- Trimps uses x1.3 multiplicative costs with caps (10-15 levels) for strong perks, and an additive +500 cost, uncapped line (Power II) as a sink. — [Trimps Wiki, Coordinated](https://trimps.fandom.com/wiki/Coordinated?oldid=6591); [Power II](https://trimps.fandom.com/wiki/Power_II)
- Antimatter Dimensions and Realm Grinder gate by prestige count (Eternities, Reincarnation 16) rather than by currency alone. — [AD Wiki](https://antimatter-dimensions.fandom.com/wiki/Eternity_Milestones); [PC Gamer](https://www.pcgamer.com/realm-grinder-guide/2)
- Pecorella (GDC Europe 2016) notes "a trend of changing game rules when prestiging", which keeps the game "fresher, more engaging" rather than "the same thing just faster". — [Quest for Progress slides](https://www.slideshare.net/slideshow/quest-for-progress-gdc-europe-2016/65405507)
- A developer discussion warns reset layers tend to replace "fun and unique gameplay with more generic 'buy upgrade, wait til you can afford the next' gameplay". — [PlinkIdle game design discussion (itch.io)](https://black-heart-games-studio.itch.io/plinkidle/devlog/949621/plinkidle-game-design-discussion)

### Inferences
- For ~21 Pearls at reset 1 (and sqrt scaling thereafter), a small tiered shop works best: a "Tier 1" shelf open at Tide 1, a second shelf at Tide 3, a third at Tide 5, each adding a new category (keeps, automation, content). That mirrors CC's per-ascension shelves at our much smaller currency scale.
- Use capped x1.3-x1.6 exponential lines for strong effects and one uncapped low-value line (income) as a sink so Pearls never become worthless.

### Gaps
- No source quantified player preference for tree vs list.

## 3. Prestige-currency formulas and "when should I reset"

### Takeaway
Real games use sqrt (AdCap), cube root (Cookie Clicker), triangular-number inverse ~sqrt (Realm Grinder), x^0.14 (Egg, Inc.) or log (Clicker Heroes transcendence). Pecorella's rule of thumb: players reset at +50% to +200% of their current prestige currency; doubling currency needs ~4x earnings under sqrt.

### Cited Findings
- Formulas (Pecorella, Math of Idle Games Part III): Realm Grinder p = (sqrt(1 + 8 c_M/10^12) - 1)/2 (max earnings); AdVenture Capitalist p = 150 sqrt(c_L/10^15) (lifetime); Cookie Clicker p = cbrt(c_L/10^12) (lifetime); Egg, Inc. delta p = (c_R/10^6)^0.14 (current run); Clicker Heroes based on upgrades purchased since last reset. — [Game Developer, The Math of Idle Games Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- Earnings to double prestige currency: Realm Grinder ~4x previous run; AdCap ~3-4x; Cookie Clicker ~8x; Egg, Inc. 128x (2^7). With lifetime/max formulas, resetting at the same point pays nothing more (Realm Grinder) or diminishing amounts (AdCap); since-reset formulas (Egg Inc, Clicker Heroes) keep paying for equivalent runs, which "reduce[s] time-based progression". — [Math of Idle Games Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- Clicker Heroes Ancient Souls = floor(5 x log10(Hero Souls sacrificed)). — [Clicker Heroes blog](https://blog.clickerheroes.com/ancient-souls-per-transcension-how-to-maximize-your-gain/)
- Rule of thumb: reset when you would gain "+50% to +200% prestige currency"; "Ensure that players reach a valuable prestige point regularly"; slower cycles "could get tiresome, must have a meta prestige too"; Nonstop Knight uses a speed-up to skip trivial early content after prestige. — [Pecorella, Quest for Progress, GDC Europe 2016](https://www.slideshare.net/slideshow/quest-for-progress-gdc-europe-2016/65405507)
- Prestige currency "typically grows at a slower order of magnitude than Primary Currency"; use "a log or a fractional exponent (like square root)". — [Quest for Progress slides](https://www.slideshare.net/slideshow/quest-for-progress-gdc-europe-2016/65405507)
- Prestige serves to give a "ladder climbing" feeling and to rein growth back into manageable numbers; vary reset lengths ("bumpy resets"). — [Math of Idle Games Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- Community view: there should be a "sweet spot" where prestiging is most efficient, with too-early and too-late both inefficient. — [r/incremental_games, Key considerations (Jul 2024, mirror)](https://redlib.hbubli.cc/r/incremental_games/comments/1e8gl1c/key_considerations_for_creating_an_incremental)
- Cookie Clicker community advice: ascend at 100-200 prestige levels early on. — [PocketGamer](https://www.pocketgamer.com/cookie-clicker/heavenly-chips-guide)

### Inferences
- Tide Pearls = floor(sqrt(run Gold / 1M)) is a since-reset sqrt (Egg-Inc-style basis, AdCap-style exponent): 4x the Gold doubles Pearls, and an equivalent run pays the same again, so repeated resets never feel worthless. Since Pearls are not held as a passive bonus but spent, the "+50-200% currency" rule should be read as "each reset should buy at least one meaningful shop item": at ~21 Pearls per run, item prices should land around 5-25 Pearls early.
- Show a live "Pearls if you reset now" and the next shop item it would afford, so the sweet spot is visible (CC and AdCap both display pending currency).

### Gaps
- No published optimal-reset analysis in Pecorella's Part III (author says it is hard to predict).

## 4. Milestones by prestige count, keeps, challenge runs

### Takeaway
Antimatter Dimensions' milestones are the canonical model: the Nth reset grants "start with X", "keep X", an autobuyer, or offline bonuses. Keep slots (Cookie Clicker permaslots) and challenge-gated perks (Trimps Anticipation from the Trapper challenge; Kittens Game challenge-linked Metaphysics) are common.

### Cited Findings
- AD Eternity milestones: start-with, keep, autobuyer and offline-bonus rewards at 1, 4, 5, 8, 9 ... Eternities. — [AD Wiki, Eternity Milestones](https://antimatter-dimensions.fandom.com/wiki/Eternity_Milestones)
- Cookie Clicker Permanent Upgrade Slots I-V (100 to 50B chips) keep a chosen upgrade through resets. — [Ascension guide](https://cookieclicker.wiki.gg/wiki/Ascension_guide)
- Trimps Anticipation perk is unlocked by completing the Trapper challenge. — [Trimps Wiki, Anticipation](https://trimps.fandom.com/wiki/Anticipation?oldid=6805)
- Realm Grinder unlocks Research at Reincarnation 16. — [PC Gamer](https://www.pcgamer.com/realm-grinder-guide/2)
- Idle Slayer: Divinities persist; Astral Slayer makes tagged upgrades survive the next reset tier. — [Steam discussion](https://steamcommunity.com/app/1353300/discussions/0/3110266679773743940/)
- Clicker Heroes community: three to four strong ascensions between transcensions is the "sweet spot". — [Clicker Heroes blog](https://blog.clickerheroes.com/?p=2304) (search snippet)

### Inferences
- Tide milestones for Reel It In: Tide 1 = volcanic vent water (already); Tide 2 = keep 1 creature ("Keepsake tank"); Tide 3 = start with slot 2 pre-bought or auto-sell filters; Tide 5 = a challenge "tide" (e.g. no-bait run, or starter-rod-only) that pays a unique cosmetic/title. Pearl-priced keeps (permaslot style) and count-based milestones can coexist.

### Gaps
- No data on which milestone spacing retains best.

## 5. Common mistakes and player complaints

### Takeaway
Complaints cluster on: tiny prestige bonuses that do not visibly change the next run, spending that destroys a passive bonus, resets that replace unique play with generic waiting, and opaque timing. No sourced data on paywall complaints specific to prestige shops was found.

### Cited Findings
- "adding only 0.05 to the production bonus makes very little difference, especially when the amount of money needed for your next prestige doesn't reset". — [itch.io comment](https://itch.io/post/16261154)
- Prestige "boost value shouldn't reset when you spend money. It has still been earned". — [itch.io comment](https://itch.io/post/16260934)
- Resets "ought to give a prestige currency that can be spent on prestige upgrades, instead of being a one reset per upgrade thing". — [itch.io comment](https://itch.io/post/4809204)
- Reset layers can replace "really fun and unique gameplay" with generic waiting. — [PlinkIdle devlog](https://black-heart-games-studio.itch.io/plinkidle/devlog/949621/plinkidle-game-design-discussion)
- A harsher view calls prestige "a crutch for developers that can't design a proper game". — [Subpixel, 10 rules (Patreon)](https://www.patreon.com/Subpixel/posts/10-rules-for-160530914)
- AdCap needs confirmation prompts because players buy angel upgrades too early and lose the angels' bonus. — [TouchTapPlay angel guide](https://www.touchtapplay.com/adventure-capitalist-guide-to-angel-investors/) (search snippet)
- Players single out weak QoL buys (Egg Inc Hold to Hatch called "one of the worst uses of golden eggs"). — [TouchTapPlay](https://www.touchtapplay.com/egg-inc-best-upgrades/) (anecdote)

### Inferences (pay-to-win sensitivity)
- Egg, Inc. sells its Epic Research currency (golden eggs) for money; that is the pattern to avoid. Keep Pearls unpurchasable, and keep Luck / rarity odds / gacha odds out of every Pearl node (current rule). Safe Pearl categories: income, sell price, offline, reel zone (skill aid, not odds), start-with Gold, keeps, automation/QoL, cosmetics, titles, content unlocks.
- Weight (size) or mutation-chance nodes would be odds-adjacent; treat them as Luck-equivalent and exclude them, or route them through a sim check.

### Gaps
- No Roblox-specific prestige-shop sources; no Reddit thread fetched directly (mirror 403).

## 6. Retention / engagement data and post-mortems

### Takeaway
No published retention numbers tied to prestige layers were found. Pecorella's GDC material gives design heuristics only.

### Cited Findings
- The GDC Europe 2016 deck has no prestige-specific retention data; its only player data is a Quantic Foundry motivation survey (top motivators Completion and Power). — [Quest for Progress slides](https://www.slideshare.net/slideshow/quest-for-progress-gdc-europe-2016/65405507)
- Part I and II of the series cover growth/cost balancing and alternate growth. — [Math of Idle Games Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i); [Part II](https://www.gamedeveloper.com/game-platforms/the-math-of-idle-games-part-ii)

### Inferences
- Measure it ourselves: AnalyticsService funnel on Tide 1 -> Tide 2 -> Tide 3, and time between resets, against an A/B of the shop.

### Gaps
- No post-mortem with reset-rate or D7/D30 data before/after adding a prestige shop.
