# Reel It In: player-facing design, UX and Roblox policy audit (as of 2026-12-18)

Scope: audit only, no files changed. Code read at `main` @ 926a59c. "VERIFIED" = confirmed in code/config or on a fetched primary source this session. "SUSPECTED" = inference or unconfirmed. Code sources are given as repo paths (relative to `D:\CODE\reel-it-in`). Web sources were fetched 2026-12-18 unless noted; most Creator Hub pages carry no revision date (only "(c)2026").

## 1. Feature sprawl and terminology consistency

### Takeaway
The game now has 3 currencies (plus Luck, shards and bait stacks), 3 live random-item systems, 6 places to spend, 2 indexes plus 16 titles, 5 kinds of quest/reward ladders and about 19 panels and modals. All 7 dock tiles, including TIDE RESET (gated ~2.4 h+ away), show from the first second. A new player meets roughly 12-15 named systems in the first 10 minutes. Naming has drifted: the same place is called "Rod Gacha Shrine", "Rod Shrine", "Shrine" and "SHOP"; the Index is "Fish Index", "Angler's Fish Index", "Basin Bestiary" and a "logbook"; fish are also "creatures".

### Cited Findings
**Inventory (VERIFIED from code):**
- **Currencies:** Gold; Tide Pearls (Prestige); Robux. Quasi-currencies: permanent Luck % (Index milestones and Mutation Index), rod shards and stars (fusion), bait stacks (13 baits) — [src/shared/Config/Prestige.luau](src/shared/Config/Prestige.luau), [src/shared/Config/Baits.luau](src/shared/Config/Baits.luau), [src/shared/Config/Rods.luau](src/shared/Config/Rods.luau)
- **Random-item systems:**
  - Rod Shrine Gold pull (flat 25M, free welcome pull, 10-pull, Epic+ pity at 40).
  - Bait Crate (Gold, 500k, 15 per 15-min rotation, Epic+ pity at 20, "Restocks in ..." countdown).
  - Robux "Shrine Blessing" / "Shrine Blessing x10" products (built, `SellRandomItems = false`).
  - Merchant deal: a seeded random pick shown as a fixed deal.
  - Sources: [src/shared/Config/Monetization.luau:73](src/shared/Config/Monetization.luau), [src/client/Controllers/HUDController.luau:1485-1512](src/client/Controllers/HUDController.luau), [src/shared/Config/Baits.luau:303-430](src/shared/Config/Baits.luau)
- **Places to spend:** the Shop tab (Rod Gacha Shrine + Bait Crate + a "Bait Merchant" card that only links to Baits), the Baits tab (counter + "Merchant Special: ... % OFF"), My Pond (slots), Rods (Gold fusion shards), Tide Reset page (4 Pearl upgrades + Tidekeeper's Exchange with 6 items), ROBUX STORE (2 pond passes, 3 finish passes, Angler's Club, rewarded ad) — [HUDController.luau:1071-1130, 1430-1560, 1949-1970](src/client/Controllers/HUDController.luau); [Prestige.luau:112-257](src/shared/Config/Prestige.luau)
- **Collection layers:**
  - Fish Index with 9 milestones (Discover3, Discover6, DiscoverHalf, DiscoverMost, FreshwaterMaster, SaltwaterMaster, CompleteAll, ThermalMaster, SecretKeeper) and first-catch bonuses.
  - Mutation Index (species x mutation grid, Bronze/Silver/Gold).
  - 16 titles.
  - 67 species (3 Secret), 30 per starting water plus 7 Thermal.
  - Sources: [src/shared/Config/IndexRewards.luau:119-262](src/shared/Config/IndexRewards.luau), [src/shared/Config/Titles.luau](src/shared/Config/Titles.luau) (16 `id =` entries), [src/shared/Config/Creatures.luau](src/shared/Config/Creatures.luau) (67 ids; Secret at lines 458, 827, 921)
- **Quest and reward ladders:**
  - 7-step guide.
  - 3 random dailies drawn from 10 (DailyCatch ... DailyMerchant).
  - 7-day login ladder.
  - Index milestones and first-catch bonuses.
  - Referral reward.
  - Sources: [src/shared/Config/Quests.luau:52-205](src/shared/Config/Quests.luau), [src/shared/Config/DailyRewards.luau](src/shared/Config/DailyRewards.luau)
- **Panels and modals:**
  - 9 dock/panel tabs: BACKPACK, RODS, BAITS, MY POND, FISH INDEX, SHOP, TRAVEL, TIDE RESET, ROBUX STORE.
  - Pop-ups and overlays: Quests pop-up, Learn the Ropes guide modal, Settings, Leaderboards, Odds & Pity modal, Pond Full modal, gacha reveal, catch card, spectacle banner, notification opt-in card.
  - Sources: [HUDController.luau:1949-1965](src/client/Controllers/HUDController.luau); [src/client/UI/](src/client/UI) (GuideModal, SettingsModal, OddsModal, PondFullModal, SpectacleBanner, StorePage, TidePage)
- **Always-on HUD at spawn:**
  - Gold card and Gold/s; weather + forecast chip; live-event / "Next update in" chip; Settings button.
  - QUESTS button with badge; trophy (leaderboards); DAILY claim; "?" guide; pinned guide card with action button; ROBUX STORE button; TELEPORT.
  - 7-tile dock; CAST button; bait tile.
  - Sources: [HUDController.luau:2818, 2951, 3080](src/client/Controllers/HUDController.luau); [SidebarController.luau:904, 1012](src/client/Controllers/SidebarController.luau); [LiveEventController.luau:162-182](src/client/Controllers/LiveEventController.luau)
- **[HIGH, VERIFIED] No progressive disclosure on the dock.** `TAB_ORDER = { "Backpack", "Rods", "Baits", "Pond", "Index", "Shop", "Tide" }` is built unconditionally in a loop with no unlock gate. A brand-new player sees TIDE RESET even though it needs all 8 Gold slots (~2.3 h on the sim) — [HUDController.luau:1970, 3778-3800](src/client/Controllers/HUDController.luau)
- Roblox's FTUE guidance asks for short-, mid- and long-term goals on screen and gradual onboarding (as summarized in the project's own plan) — [Creator Hub: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding) (cited in [reports/Reel It In improvement plan.md:40](reports/Reel%20It%20In%20improvement%20plan.md); not re-fetched this session)
- **[MEDIUM, VERIFIED] Same vendor, four names.**
  - "Rod Gacha Shrine" (Shop card title, Travel description) — [HUDController.luau:1443](src/client/Controllers/HUDController.luau); [src/shared/Config/Travel.luau:30](src/shared/Config/Travel.luau)
  - "Shrine Keeper" (NPC) — [HubNpcController.luau:136](src/client/Controllers/HubNpcController.luau)
  - "Rod Shrine" (store copy) and "Shrine" (Shop footer, "Visit Shrine")
  - The dock tile that opens it says "SHOP".
  - Robux pulls are "Shrine Blessings".
- **[MEDIUM, VERIFIED] Shop vs Merchant vs Store.**
  - "SHOP" (Gold gacha hub), "Bait Merchant" (a Shop card that only jumps to the Baits tab), "Merchant Special" (inside Baits), "ROBUX STORE".
  - The Tide page's Pearl shop is "Tidekeeper's Exchange".
  - Sources: [HUDController.luau:1079, 1542-1556, 1956, 1964](src/client/Controllers/HUDController.luau)
- **[MEDIUM, VERIFIED] Index naming.**
  - "FISH INDEX" (tab), "Angler's Fish Index" (card title), "Complete Basin Bestiary" (milestone), "Bestiary Master" (title), "Fish Index: a logbook" (guide copy).
  - Sources: [HUDController.luau:1674, 1955](src/client/Controllers/HUDController.luau); [IndexRewards.luau:205](src/shared/Config/IndexRewards.luau); [Titles.luau:190-196](src/shared/Config/Titles.luau)
- **[LOW, VERIFIED] Fish vs creature.**
  - Guide steps say "fish" ("Catch your first fish", "Catch 5 fish").
  - Every daily says "creatures" ("Catch 10 creatures", "Sell 5 creatures").
  - The empty pond slot says "place a creature".
  - Sources: [Quests.luau:55-205](src/shared/Config/Quests.luau)
- **[LOW, VERIFIED] Travel vs Teleport.** The panel title is "TRAVEL", the HUD button is "TELEPORT" and row buttons say "Teleport" — [HUDController.luau:1212, 1236, 1957, 3080](src/client/Controllers/HUDController.luau)
- **[LOW, VERIFIED] Thermal water has three names.** Code biome "Thermal", display biome "Volcanic", area "Ember Grotto"; milestone "ThermalMaster" gives the title "Grotto Keeper" — CLAUDE.md "Thermal water" row; [Titles.luau:151-155](src/shared/Config/Titles.luau)
- **[LOW, VERIFIED] "Appraiser" variants.** "Fish Appraiser" (NPC), "Appraiser" (guide copy), "Auto-Appraiser" (Pearl item), "Appraiser's Favour" (Pearl upgrade) — [HubNpcController.luau:161](src/client/Controllers/HubNpcController.luau); [Prestige.luau:121-223](src/shared/Config/Prestige.luau)
- **[LOW, VERIFIED] "Gacha" is player-facing.** The industry word "Gacha" appears in player-facing titles ("Rod Gacha Shrine"). Every other player-facing string avoids it. — [HUDController.luau:1443](src/client/Controllers/HUDController.luau)
- Roblox's monetization guidance asks that products be presented "transparently, honestly, and in a user-friendly way" and that users not be "misled, confused" — [Creator Hub: Monetization guidelines](https://create.roblox.com/docs/production/monetization)

### Inferences
- **First 10 minutes (SUSPECTED, from guide order and rewards, not a playtest).** In order, a new player meets:
  1. Own pond and the Wren NPC.
  2. Guide card, travel/teleport, and the cast + bait tile (and the biome-bait refusal if they go to the Abyss).
  3. Reel minigame and catch card ("???" reveal).
  4. Backpack, then Place into My Pond.
  5. The first-catch Index bonus, and Discover3, which grants a title, so the title system appears early.
  6. Selling at the Appraiser.
  7. Shop/Shrine with the welcome pull and the gacha reveal.
  8. Slot purchase.
  9. Daily claim, the Quests pop-up with dailies, the weather forecast, the live-event chip and the ROBUX STORE button.

  That is about 12-15 systems. Roblox's guidance and the persona rule "Never add complexity that doesn't add meaningful choice" point to gating the Rods, Index, Tide and Store tiles until they first matter.
- One vocabulary rule (for example "Shrine" for rods, "Bait Shop" for counter + crate + deal, "Robux Store" only for Robux, "Fish" everywhere, "Fish Index" everywhere) would remove about 10 synonyms.

### Gaps
- No first-session playtest timing or telemetry (AnalyticsBridge funnel data) was available, so the "12-15 systems in 10 minutes" figure is an inference from the guide order and reward triggers.

## 2. Onboarding: guide coverage and spawn-to-first-catch

### Takeaway
The 7-step guide (catch, place, catch 5, fill 3 slots, sell, pull a rod, unlock a slot) still teaches the core loop. It does not cover the systems added since: the biome-bound bait rule, the Bait Crate, the Merchant deal, the Fish Index and titles, and the Tide. Its rod-pull step teaches a system that then costs 25M Gold, hours away. The under-60 s first-catch target is plausible by design but has never been measured.

### Cited Findings
- **[VERIFIED] Guide chain:** FirstCatch, FirstPlace, CatchFive, FillPond (3 slots), FirstSale, FirstWish ("Pull a rod at the Shrine"), ExpandPond — [Quests.luau:52-112](src/shared/Config/Quests.luau)
- **[MEDIUM, VERIFIED] The rod-pull step is a dead end.** FirstWish is a free welcome pull (Uncommon or better). Every later Gold pull is a flat 25M with a 10-pull at 225M, while the guide's next step is a 75k slot. The guide teaches a gacha the player cannot use again for hours.
  - Sources: [Rods.luau:243-262](src/shared/Config/Rods.luau); CLAUDE.md "Gacha / bait prices" row
  - The project already turned the daily "pull a rod" into "buy the Merchant special" because "a 25M pull is out of reach for days" — [Quests.luau:200-205](src/shared/Config/Quests.luau)
- **[MEDIUM, VERIFIED] Bait/biome restriction is taught only by failure.** Equipped Freshwater bait refuses a cast in the Abyss. The client then offers a one-tap fix (CLAUDE.md "Bait biome" row). No guide step covers bait choice, although the earlier plan flagged a failed first Abyss cast as an early bounce leak — [reports/Reel It In improvement plan.md:33](reports/Reel%20It%20In%20improvement%20plan.md)
- **[LOW, VERIFIED] After the guide:**
  - Bait Crate and Merchant: only through the DailyMerchant daily and the Shop.
  - Fish Index: first-catch toasts and "CATCH NEW SPECIES FOR LUCK".
  - Titles: Discover3 grants one.
  - Tide: a dock tile from minute 0.
  - Sources: [Quests.luau:204](src/shared/Config/Quests.luau); [HUDController.luau:1678](src/client/Controllers/HUDController.luau); [Titles.luau:67-71](src/shared/Config/Titles.luau)
- **Spawn-to-first-catch (VERIFIED design, UNMEASURED timing).** Supporting design:
  - Players spawn at their own pond, with Deckhand Wren there — [HubNpcController.luau:9, 101](src/client/Controllers/HubNpcController.luau)
  - Each guide step has a one-tap action and a waypoint.
  - The first catches get a +50% catch zone (`Rarities.BeginnerAssist`).
  - Common reels are short (MinReelTime for Common is far below the 5.0 s Secret floor) — [Rarities.luau:241](src/shared/Config/Rarities.luau)
- Roblox ranks first-play bounce under 60 s and 61-180 s as "most important" negative signals, alongside play-through rate and play days per user — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- The project's own funnel previously started at FirstCast, so pre-cast bounces were invisible. The plan said to log step 1 in `PlayerAdded` — [improvement plan:44](reports/Reel%20It%20In%20improvement%20plan.md), citing [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events) (not re-fetched). Whether this was fixed was not re-checked in this audit.

### Inferences
- Swap the guide's step 6 for something usable at that point in the session. Candidates: "Open a Bait Crate" (500k, also not early) or "Equip a bait for the water you're in". Or keep the welcome pull but drop the 25M price out of the guide's framing.
- One "pick the right bait" beat before the first Abyss trip would turn a refusal into a lesson.
- A post-guide "chapter 2" pointer at the Fish Index (titles + Luck) fits Roblox's short/mid/long goal advice better than a dock tile.

### Gaps
- No playtest timing of spawn → first catch, and no live funnel data. The <60 s target is untested.
- Whether a funnel step 1 at `PlayerAdded` now exists was not verified.

## 3. Monetization and Roblox policy compliance

### Takeaway
The core rules are met:
- Nothing Robux-bought grants Gold, Luck or odds.
- Paid random items ship off, behind a fail-closed `PolicyService` gate.
- The Gold gachas disclose odds and pity behind a worded "Odds & Pity" button.
- Ads pay a deterministic reward.

The real risks:
1. Robux pond slots: +4 on an 8-slot Gold ladder (12 max), kept through Tide Resets. This is the strongest pay-for-power in the game, and it touches the Gold Earned leaderboard and Pearl payouts.
2. A shared pity counter, so that turning on Robux pulls would pull the whole Gold gacha under the paid-random-items rules.
3. The default-on "Next update in" countdown, which Roblox says must be accurate.
4. No subscription eligibility check before `PromptSubscriptionPurchase`.
5. 2026 publishing and evaluation requirements, needed for under-16 reach.
6. Every Creator Hub id except the ad is now set, contrary to the docs.

### Cited Findings
**Policy rules (fetched):**
- **Paid random items.** "certain requirements may apply to random items purchased directly or indirectly with Robux", including items bought with paid in-game currency. Any requirements:
  - Odds as probability percentages totalling 100%, shown before purchase.
  - A standalone "(i)" icon "without a descriptive word is not sufficient".
  - Pity: "disclose the number of purchases required to trigger the change".
  - When `ArePaidRandomItemsRestricted` is true the user "cannot interact with paid random item generators".
  - Randomized rewards earned without Robux or paid-currency payment need no odds disclosure.
  - Source: [Creator Hub: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Countdowns and sales.** "Don't use a countdown timer that isn't accurate or automatically restarts for the same item." A permanent "sale", or a discount offered only briefly to rush buyers, is not a real discount. With minors, avoid urgent language like "GET IT NOW" / "LAST CHANCE". PolicyService must gate restricted products — [Creator Hub: Monetization (Presenting products)](https://create.roblox.com/docs/production/monetization)
- **Subscriptions:**
  - Robux price at least 49; regional pricing is always on.
  - "honor the benefits described and do not revoke benefits behind the scenes".
  - "Requiring a user to perform additional tasks" to access paid benefits is prohibited (battle passes exempt).
  - Source: [Creator Hub: Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)
- **Rewarded video ads:**
  - Rewards "cannot be randomized items".
  - Must "clearly disclose" the ad and the reward.
  - Only users 13+ see the ads.
  - Creator eligibility: 13+, ID-verified, 2k monthly unique visitors (expanded February 2026).
  - Sources: [Creator Hub: Rewarded video ads](https://create.roblox.com/docs/production/promotion/rewarded-video-ads) (via search snippet; direct fetch of the `/monetization/` path 404'd); [DevForum: Rewarded Video available to all ads-eligible creators](https://devforum.roblox.com/t/rewarded-video-ads-are-now-available-to-all-ads-eligible-creators/4063278)
- **Experience Notifications:**
  - 13+ and opt-in only; one per user per day per experience.
  - The prompt is not shown if seen in the past 30 days.
  - No "dark patterns", "false time pressure, bait-and-switch".
  - Games "should not require users to turn on notifications in order to participate or advance".
  - The experience needs 100+ visits; launchData is capped at 200 bytes.
  - Source: [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Referral (Friend Invite).** Rewards for inviter and invitee are allowed ("badge or in-experience currency", "welcome reward"). The docs recommend cooldowns and anti-double-reward tracking. No numeric limits were found — [Creator Hub: Friend Invite Reward System](https://create.roblox.com/docs/production/promotion/referral-system) (search snippet)
- **[HIGH, VERIFIED] 2026 publishing gate** (DevForum, posted 2026-04-13, effective 2026-05-19):
  - All-ages publishing needs ID verification, 2FA, Roblox Plus/Premium or a refundable 1,000 R$ per-game fee, and an evaluation trial with 16+ age-checked users.
  - "Games not yet through evaluation are generally unavailable to under-16 users."
  - Maturity labels move to IARC (ESRB/PEGI).
  - Source: [DevForum: New Publishing Requirements & Evaluation Process](https://devforum.roblox.com/t/new-publishing-requirements-evaluation-process-for-games/4573166)
  - This conflicts with the improvement plan's earlier summary (subscription or fee, plus 100 plays from engaged age-checked users) — [improvement plan:86-90](reports/Reel%20It%20In%20improvement%20plan.md). The April-May 2026 post is newer.
- **Chat age checks.** Age-checking to chat is live globally (February 2026). Users under 9 have in-experience chat default off unless a parent consents — [DevForum: Age Check Requirement to Chat Now Live Globally](https://devforum.roblox.com/t/age-check-requirement-to-chat-now-live-globally/4226101); [Roblox newsroom 2026-02](https://about.roblox.com/newsroom/2026/02/moving-beyond-self-reported-age)

**Game findings:**
- **[HIGH, VERIFIED structure / SUSPECTED impact] Robux pond slots are the strongest paid power.**
  - Facts: Pond Expansion I (99 R$) and Master Aquarium (199 R$) give +2 permanent slots each. They "stay through a Tide Reset". `MaxSlots = MaxGoldSlots (8) + 4`.
  - Impact: a payer runs up to 12 income fish against a free player's 8 (up to +50% pond income at cap). In each new Tide run they start with 3 free + 4 paid slots.
  - Pond income feeds the Gold Earned leaderboard and Tide Pearls (floor(sqrt(Gold earned / 1M)) — CLAUDE.md "Prestige" row).
  - Gold also buys the rod and crate gachas, so Robux indirectly speeds random pulls. This is probably outside the "paid currency" definition, since no Gold is sold, but it is the indirect path the policy page warns about (SUSPECTED, unconfirmed).
  - Sources: [Monetization.luau:101-128](src/shared/Config/Monetization.luau); [src/shared/Config/PondConfig.luau:58-101](src/shared/Config/PondConfig.luau)
- **[HIGH if Robux pulls go live, VERIFIED] Shared pity counter.** UI copy: "Pity is shared by Gold pulls and Shrine Blessings, and resets on any Epic+." The Robux products already have real Creator Hub ids (3742762423, 3742762883). If `SellRandomItems` is ever turned on, Robux purchases change the odds of Gold pulls, so the Gold shrine becomes a paid random item for everyone, with live-odds and PolicyService obligations. Restricted players would then get Gold-pull odds affected by a mechanic they cannot use.
  - Sources: [Monetization.luau:190-214](src/shared/Config/Monetization.luau); string in [src/client](src/client) ("Pity is shared by Gold pulls and Shrine Blessings")
- **[MEDIUM, SUSPECTED] Club bait may be a paid odds modifier.** The Angler's Club grants 10 Earthworm + 10 Krill Paste daily. Config calls this "convenience, never power". But the bare hook fishes at 0.75x luck while Earthworm is luck 1 (CLAUDE.md "Bait biome" row), so for a 0-bait player the subscription raises catch odds.
  - Paid-random-items covers "probability modifiers" and "Paid items that augment the odds of other random outcomes". Whether ordinary fishing with a catch roll counts as a random item generator under the policy is unconfirmed.
  - Sources: [Monetization.luau:305-317](src/shared/Config/Monetization.luau); [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **[MEDIUM, VERIFIED] "Next update in" countdown is on by default.** `UpdateSchedule.enabled = true` by default. The chip shows "Next update in ...", and the config comment says to set it false "in weeks with no update". A solo-dev game that misses a Saturday shows a countdown to an update that never arrives, which is exactly what Roblox's "countdown timer that isn't accurate" rule addresses — [src/shared/Config/LiveEvents.luau:15, 95](src/shared/Config/LiveEvents.luau); [LiveEventController.luau:182](src/client/Controllers/LiveEventController.luau); [Monetization guidelines](https://create.roblox.com/docs/production/monetization)
- **[LOW-MEDIUM, VERIFIED] Gold-only pressure patterns.** Neither is a Robux offer and both timers are real (15-min rotation), so they are compliant. But the persona rule "Never implement artificial scarcity with countdown timers" and the May 2026 University of Sydney finding (countdowns and limited offers in 14 of 15 Roblox games, cited in [improvement plan:74](reports/Reel%20It%20In%20improvement%20plan.md)) argue for softer framing.
  - Merchant: "Was X → Now Y · Resets in mm:ss" with a "★ N% OFF DEAL" ribbon — [HUDController.luau:1079-1100](src/client/Controllers/HUDController.luau)
  - Bait Crate (a gacha): "Stock n/15" with a Coral pill at 0 and "Restocks in mm:ss" — [HUDController.luau:1495-1512](src/client/Controllers/HUDController.luau)
- **[MEDIUM, SUSPECTED] No subscription eligibility check.** The client calls `MarketplaceService:PromptSubscriptionPurchase` and the server reads only `ArePaidRandomItemsRestricted`. A repo grep found no `IsEligibleToPurchaseSubscription` / `IsEligibleToPurchaseCommerceProduct` / `AreAdsAllowed` check. The monetization page says PolicyService checks eligibility for "subscriptions, commerce, paid random items" and must be used for restricted products. The engine reference page only showed `ArePaidRandomItemsRestricted` and `IsEligibleToPurchaseCommerceProduct` in samples, so the exact subscription key is unconfirmed — [StorePage.luau:244](src/client/UI/StorePage.luau); [MonetizationService.luau:93](src/server/Services/MonetizationService.luau); [Monetization guidelines](https://create.roblox.com/docs/production/monetization); [PolicyService reference](https://create.roblox.com/docs/reference/engine/classes/PolicyService)
- **[OK, VERIFIED] Odds disclosure.**
  - The Shrine and Crate use a worded "Odds & Pity" button and show the pity threshold ("Epic+ bait guaranteed within 20 crates").
  - Paid random items default off and fail closed while PolicyService is unknown.
  - The Gold gachas are earned-currency random items, so disclosure is voluntary but done.
  - Sources: [HUDController.luau:1446-1460, 1509](src/client/Controllers/HUDController.luau); [Monetization.luau:70-81](src/shared/Config/Monetization.luau); [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **[OK, VERIFIED] Rewarded ad.**
  - Fixed Gold (the last offline payout again), never random.
  - Copy discloses the ad and the reward: "Watch a short video ad ... +N Gold. Free; skip it any time."
  - Availability uses `AdService:GetAdAvailabilityNowAsync`; the reward comes via `CreateAdRewardFromDevProductId`.
  - Gap: the ad product id is still 0, so the feature cannot run live.
  - Sources: [StorePage.luau:151, 440-454](src/client/UI/StorePage.luau); [MonetizationService.luau:625-626](src/server/Services/MonetizationService.luau); [Monetization.luau:216-230](src/shared/Config/Monetization.luau)
- **[OK, VERIFIED] Notifications and referral.** The opt-in card is gated by `CanPromptOptInAsync`, and sending is off (`SendEnabled = false`). The referral pays both sides once, capped at 20 per inviter — [SocialController.luau:285-378](src/client/Controllers/SocialController.luau); [src/shared/Config/Social.luau:106-122](src/shared/Config/Social.luau)
- **[OK, VERIFIED] Prices are valid.** Passes 99/149/199 R$; Club 120 R$/month (at least the 49 R$ subscription floor) — [Monetization.luau:109-180](src/shared/Config/Monetization.luau); [Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)

### Inferences
- **Pond passes:** the least risky fix is to keep them cosmetic or capacity-only and keep paid slots out of leaderboard and Pearl math. Two options:
  - Exclude Robux-slot income from the Gold Earned board and the Pearl formula.
  - Turn them into "display" slots like Keepsakes.
- **Pity:** if Robux pulls are ever enabled, split the pity counters (Gold pity vs Blessing pity) so the Gold shrine stays out of scope.
- **"Next update" chip:** make it opt-in per week (default `enabled = false`) instead of opt-out.

### Gaps
- Could not confirm the exact PolicyService key list (`IsEligibleToPurchaseSubscription`) from a primary page.
- Could not find a current Creator Hub statement on whether Robux-bought income multipliers count as "indirect" funding of earned-currency gachas.
- The rewarded-ads doc page under `/production/monetization/` returned 404; ad rules come from the `/promotion/` page snippet and DevForum.
- Could not confirm whether the 2026 IARC questionnaire asks about paid random items.
- No source found for current under-13 purchase-specific rules beyond PolicyService.

## 4. IP and naming risk

### Takeaway
"Aura Farmer" now collides directly with an existing Fish It item: a Mythic "Aura Farmer" boat, based on the viral Indonesian "Aura Farmer" kid, a real minor. That is the one real naming risk. The other unsearched names (Pumpkinseed, Lungfish, Sculpin, Sawshark, Oarfish, Isopod) are generic real-animal common names. "Scorchsole" and "Juggling Snapper" returned no Roblox hits.

### Cited Findings
- **[MEDIUM, VERIFIED] "Aura Farmer" in Fish It.** Fish It has an "Aura Farmer" Mythic boat, unlocked through an "Indonesian Aura Kid" NPC quest and based on the viral Indonesian "Aura Farmer" kid — [Pro Game Guides: Aura Farmer boat in Fish It](https://progameguides.com/roblox/how-to-get-the-aura-farmer-boat-in-fish-it/); [inkl](https://www.inkl.com/news/how-to-get-the-aura-farmer-boat-in-fish-it)
- **[VERIFIED] Reel It In's version:** a Freshwater Secret fish named Aura Farmer ("aura farming" nod) — CLAUDE.md "Secret tier" row; [Creatures.luau](src/shared/Config/Creatures.luau) (Secret at lines 458, 827, 921)
- **[LOW, VERIFIED-absent] No hits.** A web search for "Scorchsole" / "Juggling Snapper" + Roblox found nothing relevant — search 2026-12-18 (no relevant URL to cite)
- **Discovery deprioritization.** Roblox reduces exposure for "near-duplicate titles or visuals of existing games". This applies to game-level metadata (title, thumbnail), not species names — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)

### Inferences
- "Aura Farmer" in a direct genre competitor makes the Secret read as derivative rather than original. It also ties a children's game to a meme about a real child.
- A rename (for example "Aura Drifter" or "Rowing Aurafin") removes both issues at the cost of one id/display rename. Keep the id or migrate saves.
- Generic fish common names are not protectable marks for fictional species; risk is negligible (SUSPECTED, not legal advice).

### Gaps
- No exact-match searches were run for Pumpkinseed, Lungfish, Sculpin, Sawshark, Oarfish or Isopod in Fisch or Fish It, because the search budget ran out. Because they are real species, overlap with other fishing games is likely and harmless, but it is unconfirmed.
- No trademark database search was done.

## 5. Accessibility

### Takeaway
Rarity is never signalled by colour alone (name + pips/letters), and there are Reduced Motion and Low VFX settings. Gaps:
- Storm lightning fires a full-scene brightness flash every 8-15 s that neither setting turns off.
- The game ignores Roblox's own platform accessibility preferences.
- The 14-px caption floor renders at about 10 px on phones.
- The Reduced Motion setting is labelled "Camera Shake & Flash", which hides its wider effect.

### Cited Findings
- **[MEDIUM, VERIFIED] Storm lightning is not under user control.** `triggerLightningFlash()` sets `Lighting.Brightness = 4.6` and fades it over 0.28 s, every 8-15 s during Storm. It checks only `currentWeather == "Storm"`, not `reducedMotion` or `lowVfx`.
  - Storm covers about 12% of server time, up to about 25.8% with co-op summons (CLAUDE.md "Weather" and "Co-play" rows).
  - Sources: [WeatherVisualController.luau:185-216](src/client/Controllers/WeatherVisualController.luau); [src/shared/Config/Weather.luau:62-71](src/shared/Config/Weather.luau)
- WCAG 2.3.1 passes content with "no more than three general flashes ... within any one-second period". One flash per 8-15 s passes on frequency, but it is a full-scene luminance change the player cannot turn off — [W3C: Understanding SC 2.3.1](https://www.w3.org/WAI/WCAG21/Understanding/three-flashes-or-below-threshold.html)
- **[MEDIUM, VERIFIED] Platform preferences ignored.** A repo grep finds no `GuiService.ReducedMotionEnabled` / `PreferredTransparency` / `PreferredTextSize`. The game's own `reducedMotion` setting starts independent of the player's Roblox-wide Reduced Motion preference — grep of [src/client](src/client) (no matches); [src/client/ClientSettings.luau](src/client/ClientSettings.luau)
- **[LOW, VERIFIED] Settings labelling.** The toggle that drives `reducedMotion` (used across 17 client files, including TitleTag, GachaReveal and Reel) is labelled "Camera Shake & Flash — Screen punch and rarity catch flashes". There is no colour-vision, text-size or subtitle option. Settings hold only volumes, reducedMotion, floatingGold, waypointBeam, rareBanners and lowVfx — [SettingsModal.luau:440-500](src/client/UI/SettingsModal.luau); [src/shared/Types.luau:180-191](src/shared/Types.luau)
- **[LOW, VERIFIED] Caption floor.** `Tokens.Text.Caption = 14`; a code comment states it renders at "~10 px" at the 0.72 compact scale — [src/client/UI/Tokens.luau:77-87](src/client/UI/Tokens.luau)
- **[LOW, VERIFIED] Finish effects.** Finish loops are capped at 1 Hz or slower and particles per player are capped (economy.luau checks). The finishes have not been run through a flash analyser, and other players' auras turn off only under Low VFX (CLAUDE.md "Rod finishes" row). FinishFx reads `Lod.LowVfx()` but not `reducedMotion` — [src/client/Visual/FinishFx.luau:100, 353, 417](src/client/Visual/FinishFx.luau)
- **[OK, VERIFIED] Rarity cues.** Rarity shows its name and pips; the Mythic red-to-magenta change keeps Coral as the single alert colour (CLAUDE.md "Rarity colours" row). Index "???" text means the uncaught state never relies on darkness alone (CLAUDE.md "Index mystery" row).

### Inferences
- Route the lightning flash, catch screen-punches and finish auras through one "Flashing and motion" setting. Seed it from `GuiService.ReducedMotionEnabled` on first join.
- Rename the toggle to "Reduce motion and flashes".

### Gaps
- No device test of legibility at 10 px. No flash-analyser (for example PEAT) run on captured Storm footage.
- No Roblox-specific photosensitivity policy was found or fetched.

## 6. Retention hooks vs Roblox ranking research

### Takeaway
Roblox ranks on:
- Play-through rate, first-play bounce (<60 s, 61-180 s) and play days per user across Day 1 / 2-7 / 8-28 ("most important").
- Playtime per user, capped at 60 min per day ("important").
- Co-play days, qualified sessions, spend days and Robux per user (listed without a tier).

The game has many built return hooks, but the ones that target co-play and return days are half-wired:
- No HUD Invite button: `PromptInvite()` exists and is never called.
- No favorite prompt.
- Notification sending is off.
- No `FriendRecord` trigger.
- No referral banner.
- The leaderboard store is not registered.

### Cited Findings
- **Roblox signals.** "Most important": play-through rate, first-play bounce (<60 s and 61-180 s), play days per user over Day 1 / 2-7 / 8-28. "Important": playtime per user, capped at 60 min per game per day. Also listed: intentional co-play days, qualified play sessions, spend days, Robux per user. "A custom thumbnail is required" for homepage recommendations; titles leading with monetary rewards are deprioritized — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- The RFY rebuild of 15 June 2026 moved retention to 28-day windows — [DevForum: RFY algorithm improvements](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575) (as cited in [improvement plan:25](reports/Reel%20It%20In%20improvement%20plan.md); not re-fetched)
- **[HIGH, VERIFIED] Invite button is dead code.** `SocialController.PromptInvite()` wraps `SocialService:PromptGameInvite`, but no caller exists in `src`. Co-play days are a ranking signal — grep of [src](src); [SocialController.luau:438-445](src/client/Controllers/SocialController.luau)
- **[MEDIUM, VERIFIED] No favorite prompt.** There is no `AvatarEditorService:PromptSetFavorite` anywhere. The persona rule says to put favorite prompts "at natural positive moments (level up, first win, item unlock)" — grep of [src](src); [.agents/game-development/roblox-studio/roblox-experience-designer.md](.agents/game-development/roblox-studio/roblox-experience-designer.md)
- **[MEDIUM, VERIFIED] Notifications built but off.** Sending is off (`SendEnabled = false`), and the `FriendRecord` category is defined in config with no trigger. Notifications are opt-in, 13+ and one per day, and Roblox says delivery reach scales with engagement — [Social.luau:106-146](src/shared/Config/Social.luau); [Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **[MEDIUM, VERIFIED] Creator Hub tasks still listed as unfinished:** register `TotalGold_v1` as the active leaderboard, the Referral Rewards banner, the notification string and asset id, the Open Cloud package — CLAUDE.md "Not built yet"
- **Built hooks (VERIFIED in config):**
  - Pausing 7-day login ladder; 3 dailies.
  - Offline earnings (25%, 2 h).
  - Weather forecast; ConfigService live events; weekly update slot.
  - Seasonal species (7 of 14 days).
  - Fish Index and Mutation Index; titles; leaderboards with a Friends filter.
  - Friend/party bonus; ride-along Luck; storm summon; referral.
  - Tide Reset.
  - Sources: [DailyRewards.luau](src/shared/Config/DailyRewards.luau), [LiveEvents.luau](src/shared/Config/LiveEvents.luau), [Seasons.luau:50-59](src/shared/Config/Seasons.luau), [Social.luau](src/shared/Config/Social.luau)
- Benchmarks used by the project: GameAnalytics 1M+ MAU games, 19-24 min session cohort, median D1/D7/D30 11.46/1.61/0.46%; platform median session 6.6 min — [GameAnalytics 2025 Roblox Report](https://www.gameanalytics.com/reports/2025-roblox-report) (as cited in [improvement plan:29](reports/Reel%20It%20In%20improvement%20plan.md); not re-fetched)

### Inferences
- **Highest value per hour of work:**
  1. Wire `PromptInvite` to a HUD button and to the spectacle / storm-summon moments, for co-play days.
  2. Add a favorite prompt after the first Rare+ catch or the guide completion, for return.
  3. Finish the notification setup (vault-full, FriendRecord), for Day 2-28 play days.
  4. The Creator Hub leaderboard registration.
- The persona also lists custom thumbnails and title as discovery work; not audited here.
- Chat age checks mean many players cannot chat. Social hooks that work without chat (invite prompts, ride-along, pond visits) matter more than chat-based ones such as the title chat prefix (SUSPECTED) — [DevForum: Age check to chat live globally](https://devforum.roblox.com/t/age-check-requirement-to-chat-now-live-globally/4226101)

### Gaps
- No live retention, funnel or co-play data were available, so it is not possible to rank the hooks by measured effect.
- The current thumbnail and title were not audited.

## 7. Documentation drift (CLAUDE.md vs code)

### Takeaway
CLAUDE.md is mostly accurate on the latest systems (67 species / 66 specs, 16 titles, 22 services). Older GDD-deviation rows and the monetization status are stale. The biggest drift: CLAUDE.md says every Robux id is 0 and "nothing was created" in Creator Hub, but the passes, the subscription and both Shrine products have real ids.

### Cited Findings
- **[HIGH, VERIFIED] Robux ids are configured, not 0.**
  - CLAUDE.md "Monetization" row: "every id is 0 until created in Creator Hub". "Not built yet": "(the owner's call; nothing was created): the two pond passes, the three rod-finish passes, the Angler's Club subscription and the rewarded-ad product".
  - Code: PondExpansionI 2118163425, MasterAquarium 2118247434, SkinTidalGlass 2116435439, SkinEmberForge 2117941487, SkinRoyalGold 2117521370, AnglersClub "EXP-2057832500794884605", GuaranteedEpicPull 3742762423, LuckyMultiPull 3742762883. Only AdOfflineDouble is 0.
  - The ids arrived in commit 64bac80 (PR #5). The user's memory note "product ids stay 0 until the user decides" is also stale.
  - Source: [Monetization.luau:101-230](src/shared/Config/Monetization.luau)
- **[MEDIUM, VERIFIED] "Fish Index & settings" row is stale.** It says "6 completion milestones ... up to +20% permanent Luck ... 60 s for 3 species up to 600 s for all 12". Code has 9 milestones, "CompleteAll" over the full non-Secret roster, and ThermalMaster/SecretKeeper — [IndexRewards.luau:119-262](src/shared/Config/IndexRewards.luau)
- **[MEDIUM, VERIFIED] "Mutation Index" row is stale.** It says "12 species x 6 mutation cells ... +0.5/+0.5/+1% per species (+24% grid)". The Phase 3 row and config use a fixed 0.24 budget split by tier share. The config header comment itself still says "24 x 6 = 144 cells" — [src/shared/Config/MutationIndex.luau:4-10](src/shared/Config/MutationIndex.luau)
- **[LOW, VERIFIED] Roster rows overlap.**
  - "Roster and seasons" says "30: 12 per starting water ... plus 6 Thermal".
  - "Index milestones (Phase 3)" says "CompleteAll = all 24".
  - Both are superseded by "Roster expansion": 30 per starting water, 7 Thermal, 67 total (verified 67 ids in [Creatures.luau](src/shared/Config/Creatures.luau)).
- **[LOW, VERIFIED] "Index rewards and capstone" row** lists first-catch seconds "5 / 8 / 12 / 20 / 30 / 45 s". Code uses 2/3/5/8/12/... (the "Secret tier" row is correct) — [IndexRewards.luau:337-341](src/shared/Config/IndexRewards.luau)
- **[LOW, VERIFIED] Lock icon exists.** "Not built yet" says the Travel menu shows the Ember Grotto "(no lock icon yet)". Code shows `🔒` and "Locked" plus "Opens at Tide N" — [HUDController.luau:229, 1221-1236](src/client/Controllers/HUDController.luau)
- **[LOW, VERIFIED] Layout section omits files:**
  - Config: `IndexRewards.luau`.
  - Controllers: `CameraController`, `HubNpcController`, `WaterfallVisualController`, `WaypointController`, `WeatherVisualController` (the last two appear only in the contracts table).
  - UI: `DockArt`, `Modal`, `PlacePreview`, `SettingsModal`, `SpectacleBanner`.
  - Visual: `FloatingText`, `HighlightPool`. Client root: `ClientSettings.luau`.
  - Sources: directory listing of [src/](src)
- **[VERIFIED OK] Counts that match:**
  - Species 67 with 66 BuildCreatures `fish{` specs (Angler hand-built) — [tools/studio/BuildCreatures.luau](tools/studio/BuildCreatures.luau)
  - Titles 16 (CLAUDE.md says 16; the user memory "Fish Index + titles" says 15, which is stale)
  - All 22 server services are listed.
- **[LOW, VERIFIED] Improvement-plan figures now differ from code** (the plan is historical, but readers may treat it as current):
  - The plan said Master Aquarium is 499 R$ with an unrendered Gold Aura. It is now 199 R$, and PondVisualController renders the aura.
  - The plan said the login ladder resets after 48 h; it now pauses.
  - Sources: [improvement plan:95-97](reports/Reel%20It%20In%20improvement%20plan.md); [Monetization.luau:118-127, 290-303](src/shared/Config/Monetization.luau)

### Inferences
- The GDD-deviation table appends new rows instead of editing old ones, so three generations of roster and Index numbers coexist. A pass that edits the old rows in place, keeping the original value in a comment as the CLAUDE.md autonomy rule asks, would remove most of the drift.

### Gaps
- `docs/GDD.md` was skimmed by heading only (124 lines), so GDD-vs-CLAUDE.md drift was not audited line by line.
- The reports other than the improvement plan were not re-read in full.
