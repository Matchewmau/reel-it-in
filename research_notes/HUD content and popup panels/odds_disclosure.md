# Odds disclosure for random pulls and catch rarities (Roblox policy + practice)

Researched 2026-12-12. Policy pages fetched live on that date.

## (a) What Roblox requires for odds on random items, and may odds live only behind an "Odds" button pop-up?

### Takeaway
Yes, a pop-up is explicitly allowed. Roblox's current "Paid random items policy guidelines" (Creator Hub, metadata last updated 2026-12-11) let the full itemized odds list sit in "a clickable pop-up" if the button that opens it is "visible and accessible prior to purchase" and carries a descriptive word such as "Info" or "Details". An "(i)" icon on its own is not enough. Odds must be numerical percentages of every final outcome that sum to 100% (rounding is allowed with a disclaimer), and they must reflect the user's real, luck- and pity-adjusted odds. The rule covers Robux and in-game currency that can be bought with Robux. The page does not say whether currency that can only be earned is covered.

### Cited Findings
- **Page date and source.** The Creator Hub page "Paid random items policy guidelines" carries metadata "Last updated: 2026-12-11T01:48:27Z". An earlier search snippet reported 2026-08-19, so the page is revised often. — [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- **Scope.** "Due to regulations in various countries, certain requirements may apply to random items purchased directly or indirectly with Robux." This includes "other in-game currency purchasable with Robux". The page's examples are "Paying Robux to spin a prize wheel" and "Paying Robux to buy gems or spin tickets that are spent at a prize wheel." — [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Covered item types.**
  - Capsule items: prize wheels, egg hatching, loot chests.
  - Enhancement items.
  - Combination items.
  - Probability modifier items: luck boosts, **pity systems**, rate-up scrolls.

  Source: [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- **Core requirement.** Creators "must indicate all possible outcomes and the actual numerical odds of what they may receive." — [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Format.**
  - "Odds must be displayed as a probability percentage."
  - "The probability percentages of all final outcomes must sum to exactly 100%."
  - Rounding is allowed with a disclaimer such as "Probabilities are rounded; total of displayed individual probabilities may not equal 100%."
  - When several items share the same odds, the list may open with "Odds for each item listed below: X%".

  Source: [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Timing for indirect purchases.** Odds must be disclosed "before they spend the in-game currency on the random outcome". This covers keys, re-roll tokens and spin tickets bought with Robux. — [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Odds modifiers (luck, pity).**
  - Items that improve odds must explain their numerical impact "before purchase".
  - The enhanced odds "must also be dynamically updated when these items are active to show the user's true odds".
  - Where an outcome can be obtained only once, "the odds for the remaining obtainable outcomes must be updated" for that user.

  Source: [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Pop-up placement (the key point for this question).**
  - When there are too many outcomes to show in the 3D view, the itemized list may appear in "a clickable pop-up".
  - The trigger must be an "Info" or "Details" button "visible and accessible prior to purchase".
  - The page says: "Using a standalone symbol like the (i) icon without a descriptive word is **not** sufficient."
  - One example image is captioned "Example of odds by rarity tier with clickable 'Details' button".

  Sources: [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md); [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Free rewards are exempt.** When a reward comes from an action that "does not involve the payment of Robux or other in-game currency", "you aren't required to disclose the odds". The page's example is a chest opened with a key found during gameplay. — [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- **Earned-only currency is not addressed.**
  - The scope sentence covers currency "purchasable with Robux".
  - The exemption sentence names actions that don't involve Robux "or other in-game currency".
  - The page never says which applies to currency that cannot be bought with Robux.

  Source: [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- **Older companion page.** "Randomized virtual items policy" (create.roblox.com) states the same requirements: "must indicate all possible outcomes…", percentages summing to 100%, and "This includes random items purchased with paid in-game currency." It carries no effective date. — [Creator Hub, randomized-virtual-items-policy](https://create.roblox.com/docs/production/monetization/randomized-virtual-items-policy)
- **Origin of the rule.** The original DevForum announcement ("Guidelines around users paying for random virtual items", 2019 thread id 307189) required odds to be disclosed before the user pays. I saw this only in a search summary; the thread itself was not fetched. — [DevForum 307189](https://devforum.roblox.com/t/guidelines-around-users-paying-for-random-virtual-items/307189)
- **PolicyService.**
  - `PolicyService:GetPolicyInfoForPlayerAsync()` returns `ArePaidRandomItemsRestricted`. When it is true, "the user cannot interact with paid random item generators" bought with Robux or with currency bought with Robux.
  - For those users the creator must do one of the following: offer a free earnable path, use a disclosed fixed order, sell the outcome directly at an expected-value price, remove or hide the item, block the purchase with an error, or move the user out of the area.
  - `IsPaidItemTradingAllowed` controls trading of paid random outcomes.

  Source: [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **UK under 18 (DevForum staff announcement, posted 2024-07-16, effective 2024-08-13).**
  - `ArePaidRandomItemsRestricted` returns true for UK users under 18, judged by the account birthday rather than an ID check.
  - Experiences that declare paid random items but don't use the API "automatically become unavailable to UK users under the age of 18".
  - Per the FAQ, "Blocking the ability to purchase is sufficient to comply".

  Source: [DevForum: Update on Paid Random Items Restriction for UK Users Under 18](https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183)
- **No official country list.** I found no official Roblox list of countries where the flag is true. Community posts name the Netherlands and Belgium as places where paid loot boxes count as gambling; this is not Roblox documentation. — [DevForum: Allow game for uk and netherlands](https://devforum.roblox.com/t/allow-game-for-uk-and-netherlands/3144914); [DevForum: Restricted paid random items](https://devforum.roblox.com/t/restricted-paid-random-items/2199080)
- **Epic's list, for comparison only.** Epic's Fortnite help page says paid random items are unavailable at any age in Australia, Belgium, Brazil, Qatar, Singapore and the Netherlands, and to under-18s in the UK. This is Epic's own policy, not Roblox's. — [Epic Games help](https://www.epicgames.com/help/en-US/fortnite-battle-royale-c-202300000001636/account-c-202300000001724/why-aren-t-paid-random-items-available-to-me-a202300000080299)
- **Community reading of the restriction (not staff).** A 2026-08-13 DevForum thread says any Robux route counts ("robux > coins > tickets > crates"). It also reports that Roblox suggests restricted users see the UI hidden "as if it never existed". — [DevForum: Handling Paid Random Items for users with policy restrictions](https://devforum.roblox.com/t/handling-paid-random-items-for-users-with-policy-restrictions/4807642)
- **Apple (December 2017, from news coverage).** Guideline 3.1.1 requires apps offering loot boxes "or other mechanisms that provide randomized virtual items for purchase" to "disclose the odds of receiving each type of item to customers prior to purchase." — [PC Gamer](https://www.pcgamer.com/apple-now-requires-app-store-games-to-disclose-loot-box-odds/); [Fenwick](https://www.fenwick.com/insights/publications/apple-now-requires-disclosure-of-loot-box-odds)
- **Google Play (May 2019).** Loot-box mechanisms "must clearly disclose the odds of receiving those items in advance of purchase." — [Fenwick](https://fenwick.com/insights/publications/google-play-now-requires-disclosure-of-loot-box-odds); [Google Play payments policy](https://play.google.com/about/monetization-ads/payments)

### Inferences
- **An Odds-button-only layout is compliant on Roblox if:**
  1. The button sits on the purchase card itself, or right next to the buy button, so it is "visible and accessible prior to purchase".
  2. The button uses a word. "Odds", "Odds & Pity" or "Details" all work; a bare "i" or "?" icon does not.
  3. The pop-up lists every final outcome as a percentage summing to 100%, with the rounding disclaimer if needed.

  Nothing in the policy requires the numbers to be printed on the card itself. Removing the printed text is therefore fine, provided the labelled button stays on every random-item card: the rod pull, the 10-pull, the Bait Crate and any Robux pull.
- **Pity and luck must appear in that pop-up.** Pity systems and luck boosts are named "probability modifier items". If Reel It In's pity ("Epic+ guaranteed in 40") or any Luck affects a pull, the pop-up should explain the rule numerically and, ideally, show the player's live pity counter. This is required wherever the pull is in scope, and is good practice elsewhere.
- **Gold pulls are probably outside the strict text, but treat them as in scope.** Reel It In's CLAUDE.md says nothing sold for Robux grants Gold, so Gold-priced pulls likely fall outside "currency purchasable with Robux". However:
  - The exemption sentence names "in-game currency" generically, which leaves the case ambiguous.
  - Robux pond passes add slots, which raise Gold income. This is an indirect Robux-to-Gold link that a strict reviewer could cite.
  - The Robux shrine pulls (built but switched off) are fully in scope once enabled.

  So the safe course is to keep the Gold pulls compliant too: labelled Odds button, percentages summing to 100%, pity explained.
- **Restricted players.** If the Robux pulls are ever enabled, `ArePaidRandomItemsRestricted` players must have the Robux route hidden or blocked. The Gold route can stay, since it is a free earnable path.
- **Catch odds.** Fishing is not a purchase, so the policy does not require catch-rarity disclosure. The exception is a Robux-bought luck modifier for catches. The Angler's Club daily bait is Common bait; if Club bait ever carries Luck, it becomes a "probability modifier". In that case, disclosing per-bait rarity odds in bait info or the Index is the low-risk choice.

### Gaps
- I did not fetch the current live texts of Apple's App Store Review Guidelines 3.1.1 or Google Play's policy. The wording above comes from 2017-2019 coverage and Google's policy landing page.
- National loot-box laws were not researched within the call budget:
  - China's probability-publication rules.
  - South Korea's Game Industry Promotion Act amendment on probability disclosure (reported in force 2024).
  - Rulings in Belgium and the Netherlands.

  Nothing in these notes is sourced for them. They matter to Roblox creators only through `ArePaidRandomItemsRestricted` and Roblox's own policy, since Roblox handles regional compliance through that flag.
- Roblox staff have not clarified whether random items bought with currency that can only be earned (never bought with Robux) need disclosure.
- The 2019 DevForum announcement thread was not fetched in full.

## (b) How popular Roblox games present odds in practice

### Takeaway
Third-party sources confirm that games publish per-outcome odds: egg tables in Pet Simulator 99 and Grow a Garden, "1 in N" aura chances in Sol's RNG, and rarity tiers plus bait Luck stats in Fisch. I could not verify from reliable sources exactly where each game puts its odds button or what its in-game pop-up contains. The sources found are guide sites, not screenshots or official documentation.

### Cited Findings
- **Pet Simulator 99.** Guides list per-pet egg odds as percentages, for example Fruit Egg: Blueberry Cow 50%, Orange Axolotl 35%, Dragonfruit Dragon 13%, Huge Strawberry Corgi 1.25%, Huge Hippomelon 0.7%, Titanic Banana Cat 0.05%. — [PropelRC egg list](https://www.propelrc.com/all-eggs-in-pet-simulator-99/)
- **Pet Simulator 99 "hidden odds".** One wiki lists "hidden odds" for chase pets, which suggests some odds are not shown openly in-game. This is unverified. — [Bloxodes PS99 eggs](https://bloxodes.com/wiki/pet-simulator-99/eggs)
- **Grow a Garden.** Guides publish per-egg hatch tables, for example Common Egg as three pets at 33.33% each. The figures disagree across guides, and Grow a Garden 2 has its own 13 egg types. — [rblxguide hatch rates](https://rblxguide.com/games/grow-a-garden/updates/grow-a-garden-pet-egg-hatch-rates); [rblxguide GaG2 egg odds](https://rblxguide.com/games/grow-a-garden-2/updates/egg-odds-and-obtainable-eggs)
- **Sol's RNG.**
  - Every aura shows its base chance as a "1 in X" figure, above the aura's name (e.g. Common "1 in 2", Rare "1 in 16").
  - Luck scales the effective odds.
  - Biome auras show a separate in-biome chance.

  Sources: [gamewith.net](https://gamewith.net/roblox/57441); [rblxguide Sol's RNG auras](https://rblxguide.com/games/sols-rng/auras)
- **Fisch, rarity display.** "Every fish has an associated 'rarity,' indicated by its color and subtitle in the Bestiary," and "Rarity can determine how a fish's catch rates are affected by Luck." This is from a mirror of the Fisch wiki rarity page, found via search. — [destructoid all fish](https://www.destructoid.com/all-fish-locations-in-fisch-roblox-rarity-conditions-baits/); [Fischipedia Rarity](https://fischipedia.org/wiki/Rarity)
- **Fisch, bite signal.** Hooked fish show a rarity-coloured "!" and a sound for higher rarities: Legendary yellow, Mythical pink, lower rarities a red "!" with no sound. — [Fischipedia Rarity](https://fischipedia.org/wiki/Rarity)
- **Fisch, bait stats.** Bait shows stat lines rather than odds: Preferred Luck (for specific fish), Universal Luck (same as rod Luck), Resilience and Lure Speed. Guides disagree on values across updates. — [Pocket Tactics Fisch bait](https://www.pockettactics.com/fisch-bait); [Destructoid best baits](https://www.destructoid.com/best-baits-in-fisch-all-baits-list-roblox/)
- **Fisch, exact catch odds.** Exact per-fish odds appear mainly in guides, not clearly in-game: Secret fish "around a 0.5% chance", Divine Secret fish "1 in 250,000". — [Dot Esports secret fish](https://dotesports.com/roblox/news/all-secret-fish-in-fisch); [DroidGamers](https://www.droidgamers.com/guides/fisch-divine-secret-fish/)

### Inferences
- The genre's catch convention, judging from Fisch, shows rarity as a coloured tier plus a written subtitle in the bestiary, and shows rod and bait Luck as stats rather than per-fish percentages. That works because a catch is not a paid random item.
- Gacha-style games (Pet Simulator 99, Grow a Garden) publish a per-outcome percentage table for eggs. Sol's RNG uses "1 in N" for very rare outcomes, which reads better than tiny percentages such as 0.0000263%.
- For Reel It In, a suitable pattern is:
  - **Paid or random-shop items** (rod pull, 10-pull, Bait Crate): percentages summing to 100%, matching Roblox's format rule, behind a labelled "Odds" button.
  - **Fish Index or bait info**: rarity tier by name, colour and pip count, optionally with effective chance per tier for the equipped bait and rod. Show it as a percentage with "1 in N" for anything under about 1% (both computed by the server). Label it "with your Luck", with base odds alongside, since Roblox's dynamic-odds rule asks for the user's true odds whenever a modifier is active.

### Gaps
- No reliable source was found describing the in-game odds UI (button position, pop-up contents, pity counter) for these games: Pet Simulator 99/X (odds above the egg in the world vs. a pop-up), Adopt Me, Anime Defenders, Anime Vanguards, Blox Fruits, Bee Swarm Simulator and King Legacy. Answering this needs screenshots or video, which was not possible within the call budget. Do not cite specific layouts for these games without checking them.
- Whether Pet Simulator 99 shows odds floating above eggs in the world, often reported anecdotally, is unverified here.
- The wording of Fisch's in-game bestiary (whether it shows any chance numbers) was not confirmed. The Fischipedia rarity page is 430k characters and only the first 100k were read.

## (c) Pity disclosure, Luck-adjusted odds, and accessibility of odds pop-ups

### Takeaway
Roblox names pity systems and luck boosts as "probability modifier items". Where the pull is paid, their numerical effect must be explained before purchase and the shown odds must update live while a modifier is active. No official Roblox accessibility guidance specific to odds pop-ups was found.

### Cited Findings
- Probability modifier items include "luck boosts, pity systems, and rate-up scrolls". — [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- Items that improve odds must explain their numerical impact before purchase and show updated odds while active. — [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)
- "The new odds of the enhanced random items must also be dynamically updated when these items are active to show the user's true odds." — [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- "Odds must be displayed as a probability percentage", which means a percentage is required even if "1 in N" is also shown. — [Creator Hub](https://create.roblox.com/docs/production/monetization/paid-random-items)
- The trigger needs "a descriptive word". An icon alone fails. — [Creator Hub, paid-random-items.md](https://create.roblox.com/docs/production/monetization/paid-random-items.md)

### Inferences
- **Pity disclosure for Reel It In.** State the rule numerically in the Odds pop-up ("Epic or better guaranteed within 40 pulls"), show the player's current counter ("12 / 40"), and state the per-pull odds. If pity changes the odds of the final pull, the shown odds should reflect that.
- **Accessibility.** These are design inferences, not from a sourced guideline:
  - Name each rarity in text next to its colour. This is already the project's rule per its Rarity colours deviation.
  - Use a two-column table: outcome or tier, then percentage.
  - Provide a large labelled Close button.
  - Make the pop-up scroll on phones rather than shrink the text.
  - Keep the Odds button tall enough for touch (the project's `Kit.Compact.ButtonHeight`).
- **Percentage plus "1 in N".** Showing a "1 in N" figure next to the required percentage helps players read very small chances. The percentage stays because Roblox requires it.

### Gaps
- I found no official Roblox accessibility guidance specific to odds pop-ups, and no sourced industry norm for how pity counters must be worded. Pity disclosure practice in other games (e.g. Genshin-style "guaranteed within N" wording) was not researched within the budget.
