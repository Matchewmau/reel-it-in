# Cosmetic tiering design for paid rod finishes (Reel It In, researched 2026-12-18)

Scope: how paid cosmetic effects (weapon/tool skins, auras, trails) are tiered by price, what each price step adds, which moments effects should fire on, what makes a cosmetic feel worth it, Roblox policy constraints (2025-2026), and pitfalls (clutter, bite readability, motion sickness, letting others turn effects down). Applied to three passes (Tidal Glass 99, Ember Forge 149, Royal Gold 199 Robux) and one subscription finish (Club Aurora), under the game's rule that nothing sold for Robux grants Gold, Luck, odds or stats.

Source dating: Riot "State of Skins and Events" is 2020 (older; still the clearest primary statement of tier philosophy). EarlyGame Valorant tier article is 2022 (older, secondary). Roblox docs and DevForum items are 2025-2026 unless noted.

## 1. How do successful games structure cosmetic tiers, and what does each price step add?

### Takeaway
Across Valorant, League of Legends and (formerly) Fortnite, each price step adds a new *layer of feedback*, not just a better colour: lowest tier = static visual reskin; middle = custom model/VFX; upper = animations + sound + on-action effects; top = transformation, variants, voice/"special" moments. Riot's own lesson is that tier value is judged by changes players actually *notice*, so the money should go into a few highly visible moments rather than many subtle tweaks.

### Cited Findings
- Valorant's official price ladder is Select 875 VP, Deluxe 1275 VP, Premium 1775 VP, Ultra "Varies", Exclusive "Varies" per weapon skin; Riot's support page lists prices only, not features. — [Riot Support: Price Tiers for Skins in VALORANT](https://support.riotgames.com/en-us/valorant/store/price-tiers-for-skins-in-valorant)
- Secondary description of the Valorant ladder (2022, older): Select = "simple reskins", no animations or sound; Deluxe = better visuals, sometimes a simple animated-texture effect, usually no sound; Premium = good animations and sound effects; Exclusive = best animations including pull-out (equip) animations, "basically different weapons than the originals"; Ultra = top-tier animations and special voice effects. The article itself is inconsistent about Exclusive vs Ultra. — [EarlyGame: All Valorant Skin Tiers Explained (Jul 2022)](https://earlygame.com/valorant/skin-tiers-explained)
- Another secondary source says Premium melee skins add custom animations, VFX, SFX and colour variants; Deluxe melee have improved models but no major VFX; there is little difference between Exclusive and Ultra in animation/sound/kill effects, the main difference being variant upgrades; Ultra melee are "highly interactive or transformative models". — [Beebom (via search summary)](https://beebom.com/valorant-skins-bundles-tiers-prices/amp)
- Riot (League of Legends): after players said tweaks to walk and idle animations on Legendary skins weren't noticeable, Riot shifted Legendary animation budget to changes "mains will see" (e.g. a weapon-to-mount transformation) rather than adjusting every animation. — [Riot: State of Skins and Events (Sep 2020)](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)
- Riot: Ultimate (top) skins should make players feel the team had "done something truly special", via new tech or a deep unique fantasy; tier is chosen by how far the idea can go, planned animations and VFX, creative hooks and dev time. — [Riot: State of Skins and Events (2020)](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)
- Riot: sales alone hid dissatisfaction (a skin sold well to mains but surveys showed they wanted a different theme); Riot now pairs purchase rate with sentiment surveys. — [Riot: State of Skins and Events (2020)](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)
- Riot "Skins 101" (Feb 2025) confirms tiers (Epic, Legendary, Ultimate, plus Mythic/Transcendent/Exalted outside the RP store) exist with "each tier reflecting different features", but does not itemise features. — [Riot: Skins 101 (Feb 2025)](https://leagueoflegends.com/en-us/news/dev/skins-101)
- Community wiki (secondary): League Ultimate skins include new model, texture, splash, animations, VFX, sounds, sometimes voice processing. — [League of Legends Wiki: Champion skin](https://wiki.leagueoflegends.com/en-us/Ultimate_skin)
- Fortnite used Uncommon/Rare/Epic/Legendary colour tiers that tracked price (e.g. 800 / 1,200 / ... / 2,000 V-Bucks) until Epic removed the visible rarity system in v29.20, saying the Shop had to support many item types across games; some players read the removal as a way to price more freely. — [PC Gamer](https://www.pcgamer.com/games/battle-royale/epic-removes-the-item-rarity-system-from-fortnite-but-some-fans-aint-happy-and-think-its-trying-to-gouge-players); [TechRadar](https://techradar.com/gaming/consoles-pc/fortnite-has-removed-item-rarities-and-some-players-arent-happy)
- Roblox fishing genre (Fisch): rod skins are pure reskins tied to specific rods that "change nothing about luck, lure, or resilience", obtained from crates, codes, events, limited Robux offers, and mastery quests (a golden skin as a mastery grand reward). Separately a 99-Robux Emote Pack pass exists. — [Sportskeeda: All rod skins in Fisch](https://sportskeeda.com/roblox-news/all-rod-skins-unlock-fisch); [Pocket Tactics: Fisch emotes and skins](https://www.pockettactics.com/fisch-emotes-skins)

### Inferences
- A defensible ladder for the three passes, mirroring the industry layering (not any specific item):
  - **99 (Tidal Glass) = "new object"**: its own rod silhouette and materials (sea-glass blank, glass float), light idle shimmer, a reskinned bobber, one modest signature moment (a catch splash in its palette). Equivalent to the "custom model, little VFX" step.
  - **149 (Ember Forge) = "+ motion and sound"**: everything above at higher fidelity plus a cast trail along the line, a distinct cast/catch sound layer, a bite-time glow pulse on the rod (not on the bobber), and a short catch burst. Equivalent to the Premium step (animation + SFX).
  - **199 (Royal Gold) = "+ player and transformation"**: rod plus a player-side effect (subtle aura or footstep trail while holding), a one-shot "transformation" moment on Rare+ catches (rod flourish, crown/coin burst), and optionally a variant choice (2-3 colourways the owner can switch). Equivalent to the Exclusive/Ultra step (transform + variants + player presence).
  - **Club Aurora (subscription)**: a distinct look with an *evolving* or monthly-rotating element (e.g. a colour or pattern that changes each month while subscribed) so the subscription delivers a "content cadence" rather than a one-off; it should sit beside, not above, Royal Gold in spectacle, so passes are not devalued.
- Riot's "noticeability" lesson argues for concentrating each tier's budget in 2-3 high-visibility moments (cast, catch, show-off) rather than continuous subtle effects.
- Because tier colour labels in Fortnite became a pricing-trust issue, the store should describe what each finish *does* (shape, trail, sound, aura) rather than leaning on rarity names; this also avoids collision with the game's creature rarity colours.

### Gaps
- No primary Riot/Epic document itemising Valorant tier features was found; feature lists come from secondary 2022-era guides and conflict on Exclusive vs Ultra.
- Sea of Thieves (Emporium) and Genshin tiering were not covered by any source retrieved; no claims made about them.
- No source found describing Roblox simulator/tycoon *paid* aura/trail tier ladders specifically (Fisch skins are crate/event-based, not tiered passes).

## 2. Which moments in a fishing loop should a cosmetic effect fire on?

### Takeaway
No fishing-specific research was found. By analogy with weapon skins (equip/"pull-out" animation, kill/finisher effects) and Riot's noticeability lesson, value concentrates in short, player-triggered, socially visible moments: equip/hold (show-off), cast, and catch. Continuous effects during waiting and anything near the bobber/bite indicator during the bite are the risk zones.

### Cited Findings
- Top Valorant tiers are distinguished by equip ("pull-out") animations and kill/finisher effects, i.e. effects attached to discrete actions rather than constant ambient effects. — [EarlyGame (2022)](https://earlygame.com/valorant/skin-tiers-explained); [Beebom](https://beebom.com/valorant-skins-bundles-tiers-prices/amp)
- Riot found subtle always-on changes (walk/idle tweaks) were not noticed, and moved budget to big visible moments. — [Riot: State of Skins and Events (2020)](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)
- Players across MMOs and ARPGs report other players' constant effects as making games "unplayable" and ask for toggles; complaints focus on clutter that hides mechanics and on strobing. — [Dexerto: Diablo 4 other-player effects](https://dexerto.com/diablo/other-player-effects-make-diablo-4-unplayable-according-to-fans-2860313); [Icy Veins: Diablo 4 effect toggles](https://www.icy-veins.com/d4/news/diablo-4-effect-toggles-players-renew-calls-for-this-feature/)
- Guild Wars 2's "Hide Ally Visual Effects" reduces clutter and strobing but can hide important mechanics, showing the tension between cosmetic spectacle and gameplay information. — [Snow Crows: suggested settings](https://snowcrows.com/guides/new-player-guides/instanced-content-suggested-settings)

### Inferences
- Recommended moment map (by perceived value vs annoyance):
  - **Idle hold / show-off (high value, keep subtle)**: the silhouette itself does the work; a low-rate ambient shimmer only. This is when other players inspect you.
  - **Cast (high value)**: a 0.3-0.8 s trail along the line arc and a signature cast sound; player-triggered, short, visible to nearby players.
  - **Waiting (low value, annoying if busy)**: at most a gentle rod-tip glow; never effects on or around the bobber or water ripples that mimic a bite.
  - **Bite (do not decorate)**: the bobber dip and the "!" indicator must stay the only bite signal; a finish may only pulse the rod handle, never add splashes, flashes or sounds that resemble the bite cue.
  - **Reel (low to medium)**: line-colour tint and reel-spin sparks are acceptable if they do not overlap the reel bar UI; nothing full-screen.
  - **Catch (highest value)**: the payoff moment; a 1-2 s burst scaled by catch rarity (bigger on Rare+, biggest on Mythic/Colossal) reads as the finish "celebrating" the player's skill without implying it caused the rarity.
  - **Player aura (top tier only)**: faint, low-emission, local to the character; fade it out while the player is reeling so it never sits over the bite.
- Scaling the catch burst by catch rarity ties the cosmetic to earned achievements, which strengthens flex without implying power.

### Gaps
- No study or postmortem on cosmetic effect timing in fishing games was found; the moment map is inferred from weapon-skin patterns and clutter complaints.

## 3. What drives cosmetic purchase satisfaction and social flex; do recolour-only skins underperform?

### Takeaway
Research consistently lists self-presentation, social belonging and status signalling among motives for non-functional purchases, with visibility to other players central. Recolour-only items draw strong public backlash when priced like new items, but no hard sales data showing recolours underperform was found.

### Cited Findings
- Marder et al. ("The Avatar's New Clothes", 2019) interviewed 32 players to identify motivations for buying non-functional items in free-to-play games. — [CBS Research: The Avatar's New Clothes](https://research.cbs.dk/en/publications/the-avatars-new-clothes-understanding-why-players-purchase-nonfun/)
- A 2025 Journal of Consumer Behaviour study (20 French players, per search summary) lists personal/achievement goals, social and belonging needs, prestige seeking/status signalling and novelty as motives for cosmetic microtransactions. — [search summary; source list in ixbt / CBS results](https://research.cbs.dk/en/publications/the-avatars-new-clothes-understanding-why-players-purchase-nonfun/) (full text not verified)
- A 2026 report on an esports-spending study says Gen Z buyers are less guided by others' opinions and buy skins they personally like, while millennials are more driven by social approval and trends. — [iXBT Games (May 2026)](https://ixbt.games/en/news/2026/05/12/pochemu-geimery-pokupaiut-skiny-v-igrakh-otvet-uchionykh-i-sravnenie-motivatsii-raznykh-pokolenii.html) (secondary news report; underlying paper not verified)
- Overwatch 2 players called the store promotion of recoloured skins "misleading" and "scummy", objected to recolours inflating bundle prices, and to old skins resold at a new ~$20 value. — [Dexerto](https://dexerto.com/overwatch/overwatch-2-store-slammed-for-scummy-promotion-of-recolored-skins-2844909); [Sportskeeda](https://www.sportskeeda.com/esports/overwatch-2-monetization-woes-continue-ana-widow-recolored-skins-sold-outrageous-prices); [Dexerto: recolours while losing players](https://dexerto.com/overwatch/overwatch-2-community-shocked-as-devs-release-recolored-skins-while-losing-players-to-marvel-rivals-3026480)
- Apex Legends coverage: recolours sold at "unfair prices", including a recolour priced like a top-tier item, called "a new low". — [Game Rant](https://gamerant.com/apex-legends-recolored-skins-overused-less-good/)
- Riot measured success of skins for a champion by purchase rate among mains (e.g. nearly 30% of one champion's mains bought one skin) plus sentiment, and found theme fit mattered. — [Riot: State of Skins and Events (2020)](https://www.leagueoflegends.com/en-us/news/dev/state-of-skins-and-events/)

### Inferences
- The owner's instinct (each finish its own shape) is supported: a distinct silhouette is visible at distance and in other players' views, where a tint is not; recolours priced as premium items are the single most cited cosmetic-value complaint.
- Generational split suggests the young Roblox audience buys for personal taste as much as for flex, so each finish needs a strong theme identity (water / fire / royalty / aurora), not just "more particles".
- Flex depends on others seeing it: effects should be rendered by every client from the existing `RodSkin` attribute (already the project's pattern), and the show-off moment (Hold) should display the finish clearly.

### Gaps
- No quantitative data (sales or satisfaction) comparing recolour-only vs new-model skins was found; evidence is community backlash reporting.
- Marder et al. full findings not retrieved.

## 4. Roblox policy constraints (paid vs earned, no pay-to-win, age-appropriate, 2025-2026 changes)

### Takeaway
Roblox's docs do not ban pay-to-win outright but require honest presentation, no fake scarcity/urgency, PolicyService checks for subscriptions and paid random items, and subscriptions that deliver distinct, unrevoked benefits. 2025-2026 changes that matter here: regional pricing on passes (on by default via Managed Pricing, so never hard-code "99 Robux" in UI), and Roblox Plus replacing Premium (April 2026).

### Cited Findings
- Passes are one-time Robux purchases unlocking privileges (an avatar item, area access, a permanent power-up); the monetization page sets no pay-to-win rule. Discounts must be genuine; do not claim false scarcity or use inaccurate/auto-restarting countdowns; for minors replace "LAST CHANCE, ACT NOW" style language (e.g. with "See Price"). — [Roblox Creator Hub: Monetization](https://create.roblox.com/docs/production/monetization.md)
- `PolicyService` must be used to check eligibility for subscriptions, commerce products, paid random items, paid item trading and immersive ads. — [Roblox Creator Hub: Monetization](https://create.roblox.com/docs/production/monetization.md)
- Subscription rules: same benefits wherever purchased; subscriptions must represent distinct sets of benefits; once live, "honor the benefits described and do not revoke benefits behind the scenes"; requiring extra tasks (e.g. social posts) to access paid benefits is prohibited; misleading offerings are taken down. — [Roblox Creator Hub: Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions) (via search summary)
- Subscription design guidance: make value obvious (exclusivity, unique benefits), deliver on a regular "content cadence", prefer intentionally designed items over random ones, tie content to events and progression. — [Roblox Creator Hub: Subscription design](https://create.roblox.com/docs/production/game-design/subscription-design)
- Regional Pricing for Passes launched April 2025 (opt-in then); Roblox claims +22.4% paying users in Brazil, +44.8% Philippines, +13.8% Mexico (Roblox's own figures). Current docs say regional pricing is enabled by default for passes through Managed Pricing; hard-coded prices in UI show the wrong price, and Roblox provides a Dynamic Price Check tool. — [DevForum: Introducing Regional Pricing for Passes (Apr 2025)](https://devforum.roblox.com/t/introducing-regional-pricing-for-passes/3621382); [Roblox: Regional pricing docs](https://create.roblox.com/docs/production/monetization/regional-pricing); [Roblox newsroom (Apr 2025)](https://corp.roblox.com/newsroom/2025/04/roblox-launches-regional-pricing-for-in-experience-items)
- Managed pricing (regional pricing + price optimization in one opt-in system) is now documented. — [Roblox Creator Hub: Monetization](https://create.roblox.com/docs/production/monetization.md)
- Roblox Plus launched 30 April 2026 at $4.99/month (Premium no longer sold from that date, Premium benefits changed 30 May 2026); creators are paid when Plus subscribers spend 60+ cumulative minutes in 30 days in a game's paid private servers (up to 100 Robux per subscriber). — [Roblox newsroom: Introducing Roblox Plus (Apr 2026)](https://about.roblox.com/newsroom/2026/04/introducing-roblox-plus-subscription); [DevForum: Introducing Roblox Plus](https://devforum.roblox.com/t/introducing-roblox-plus/4567894/1); [PC Gamer](https://www.pcgamer.com/software/platforms/roblox-unveils-new-roblox-plus-monthly-subscription-that-pays-creators-who-get-players-to-sign-up-for-the-new-roblox-plus-monthly-subscription)
- Earlier subscription payout context (2024, older): creators earn 100% of Robux from subscription renewals after the first month. — [DevForum: Increased Payouts for Subscriptions](https://devforum.roblox.com/t/increased-payouts-for-subscriptions-within-experiences/2963619)

### Inferences
- The finishes as pure cosmetics (no stats) comfortably meet Roblox's rules; the stricter project rule (no Gold/Luck/odds) goes beyond them. Effects must not *look* like power: avoid catch bursts that suggest the rod caused a rarer fish (e.g. don't show luck-style sparkles before the roll), and label every paid finish "Cosmetic only" in the store.
- Club Aurora must keep its finish for the whole paid term and must behave identically on every platform; if it has a monthly-changing element, the advertised cadence must actually ship.
- Store UI must read prices from `MarketplaceService` product info, not literals, because passes are regionally priced by default.
- Clearly distinguishing paid from earned (the project's Experience Designer rule): give paid finishes a consistent store badge, and keep earned prestige finishes (e.g. the Pearlescent Tide finish) visually in a different family so neither devalues the other.

### Gaps
- No 2025-2026 Roblox rule specifically about pay-to-win, cosmetic auras, or VFX intensity for minors was found.
- Subscription rule text came via search summary of the Subscriptions page; not fetched verbatim this session.
- Did not verify Roblox Community Standards text on flashing content.

## 5. Pitfalls: clutter, obscuring the bobber/bite, motion sickness, and letting others turn effects down

### Takeaway
The established accessibility pattern is local, per-viewer control: a toggle or intensity slider for *other players'* effects (Warframe, GW2, Marvel Rivals), plus options to disable flashing, shake and moving effects (Xbox XAG 117). Hiding others' paid effects creates tension with their purchase value, so the default should keep others' effects at a moderate level with the dramatic parts (catch burst, aura) reduced rather than removed.

### Cited Findings
- Xbox Accessibility Guideline 117: provide a mechanism to entirely disable, pause or hide moving, blinking or flashing content; avoid or allow disabling camera shake, bobbing and motion blur; avoid repetitive side-to-side or up-and-down movement except core gameplay; good examples use 0-100% intensity sliders for screen shake and full-screen effects. Cites Game Accessibility Guidelines items "turn off/hide all non-interactive elements" and "hide background movement". — [Microsoft Learn: XAG 117 (archived, updated Dec 2026)](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117)
- Warframe has "Reduce Teammate Visual Effects" (players say it covers abilities but not weapons); Guild Wars 2 has "Hide Ally Visual Effects"; Marvel Rivals added a Team-Up VFX toggle that only affects the local display. — [Warframe forums](https://forums.warframe.com/topic/1407122-request-for-accessibility-but-mostly-my-own-eyes-option-to-reduce-teammate-visual-fx-from-weapons); [Snow Crows GW2 settings](https://snowcrows.com/guides/new-player-guides/instanced-content-suggested-settings); [Marvel Rivals VFX toggle guide](https://topuplist.com/blogs/detail/marvel-rivals-team-up-vfx-toggle-settings-guide)
- Diablo 4 players request a toggle to fully hide other players' effects, and prefer an opacity/intensity slider over a hard on/off; ESO players single out strobing/flashing as the part they need hidden. — [Icy Veins](https://www.icy-veins.com/d4/news/diablo-4-effect-toggles-players-renew-calls-for-this-feature/); [ESO forums](https://forums.elderscrollsonline.com/en/discussion/685801)
- Blizzard: disabling screen effects and visual speed effects may help motion sickness. — [Blizzard Support](https://support.blizzard.com/en/article/000362342)
- Guild Wars 2 players debated how a "hide player visual effects" option affects the value of gem-store (paid) cosmetics (thread title; page returned 403, contents not verified). — [GW2 forums thread](https://en-forum.guildwars2.com/topic/131286-how-will-hide-player-visual-effects-impact-gem-store-items/page/3)
- Some players push back that hiding every cosmetic reduces immersion. — [search summary of GW2/ESO threads](https://en-forum.guildwars2.com/topic/131584-new-effects-setting-needs-more-options)

### Inferences
- Concrete rules for the rod finishes:
  - Never place particles, light or sound on or within a short radius of the bobber during Waiting/Biting; never use the bite colour or a "!"-like shape in any finish.
  - No flashing above a low frequency, no full-screen tints, no camera shake from any cosmetic; catch bursts should expand outward and fade, not strobe.
  - One aura only (199 tier and Club), low emission, fading while reeling, hidden in first person/close camera.
  - Per-viewer setting "Other players' rod effects: Full / Reduced / Off" (Reduced keeps silhouette + trails, drops auras and catch bursts); own effects always shown to the owner unless they choose otherwise. The silhouette (model) stays visible at every setting, which is why distinct shapes protect purchase value even when VFX are reduced.
  - Tie into the existing low-end profile / Low VFX (`Visual/Lod`, `Config/Performance`): on phones and at distance, drop to silhouette + one emitter, cap total emitter rate across all 6 players.
- Because "Reduced" still shows the distinct model, the silhouette-first design (Q3) and the clutter controls (Q5) reinforce each other.

### Gaps
- No published data on how effect-hiding settings affect cosmetic sales.
- No Roblox-specific photosensitivity threshold was found in this session (WCAG's three-flashes-per-second rule is commonly used but was not sourced here).
