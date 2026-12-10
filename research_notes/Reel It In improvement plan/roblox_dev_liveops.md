# Roblox development skills, engine features and live-ops tooling for a retention-focused game (state as of Dec 2026)

Scope note: the Roblox Studio MCP read-only tools (`get_best_practices`, `get_roblox_skill`) could not be used. `list_roblox_studios` returned no connected Studio, and `get_best_practices` returned "No Roblox Studio instances are connected". All findings below come from create.roblox.com docs, the Roblox DevForum and the Roblox newsroom, fetched on 2026-12-11. The MCP tool description itself lists the current "best practice" feature set (Audio API, Input Action System, UI Styling, Animation Graphs, Server Authority, Character Controller Library, SLIM, Party API, OrderedDataStore friends/global leaderboards, PolicyService paid random items, TextService filtering, user IDs in data store keys). I treat that list as a pointer only, not as a cited source.

Project context (read-only skim of `D:\CODE\reel-it-in\src\server\Services\AnalyticsBridgeService.luau` and `LiveConfigService.luau`):
- `AnalyticsBridgeService` logs a 6-step onboarding funnel through `LogOnboardingFunnelStepEvent`: FirstCast, FirstCatch, FirstPondSlot, FirstSell, FirstSlotExpansion, FirstRodPull. It logs economy events (sinks, plus `Sell` and `DailyClaim` as sources) and three custom events (MythicCatch, ColossalCatch, NeighborBlessing). Every call is wrapped in `pcall`.
- `LiveConfigService` reads three clamped multipliers (`LuckMultiplier`, `GoldMultiplier`, `MutationMultiplier`) through `ConfigService:GetConfigAsync()`. It refreshes on `snapshot.UpdateAvailable`.

---

## 1. Analytics: AnalyticsService instrumentation and which Creator Dashboard pages to watch

### Takeaway
AnalyticsService has three event families: onboarding and recurring funnels, economy events, and custom events. They only fire from the server in published games, and they feed the Funnel, Economy and Explore pages. The Retention page (D1/D7/D30 plus a cohort table) is the main health view. Roblox's June 2026 discovery change made D1, D2-7 and D8-28 retention the ranking signals, so that instrumentation now matters directly for traffic. Reel It In's bridge is a solid start, but it misses the "join" step 1, passive pond income, quest and offline rewards, and recurring (shop) funnels.

### Cited Findings
**Funnel events**
- Funnels show where users drop off between steps. They appear on the Funnel page of the Analytics dashboard, which holds up to ten funnels as tabs. A user's saved step expires after 180 days without events. — [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)
- There are two APIs:
  - `LogOnboardingFunnelStepEvent(player, stepNumber, stepName)` is for one-time funnels.
  - `LogFunnelStepEvent(player, funnelName, funnelSessionId, stepNumber, stepName)` is for recurring funnels such as a shop.

  — [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)
- A funnel starts when its first step is logged. The docs say: "To start on join, log step 1 in `Players.PlayerAdded`". Only the first instance of a step counts, but repeats still count toward the global rate limit. Logging a later step auto-completes the earlier steps. — [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)
- `funnelSessionId`:
  - For a store funnel, use a GUID from `HttpService:GenerateGUID()`.
  - For item upgrades, use `<playerId>-<itemId>`.
  - Analytics tracks only the 10 most recent unique session IDs per user per funnel.

  — [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)
- Filters apply only to the first funnel step. Funnels are attributed to the cohort of the date the player entered. After changing steps, set the date range to include the update. — [Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events)

**Economy events**
- `LogEconomyEvent(player, flowType, currencyName, amount, endingBalance, transactionType, itemSKU?)`. The amount is always positive. The transaction type is passed as `Enum.AnalyticsEconomyTransactionType.X.Name`, and custom transaction type names are allowed. — [Economy events](https://create.roblox.com/docs/production/analytics/economy-events)
- Transaction types:
  - `IAP` (source)
  - `TimedReward` (source; daily bonus)
  - `Onboarding` (source; starter resources)
  - `Shop` (source or sink)
  - `Gameplay` (source or sink)
  - `ContextualPurchase` (sink)

  — [Economy events](https://create.roblox.com/docs/production/analytics/economy-events)
- Limits: up to 5 currencies and up to 3 custom fields for dashboard filtering. — [Economy events](https://create.roblox.com/docs/production/analytics/economy-events)
- Economy dashboard charts:
  - Total sources and sinks by category. Net should be near zero; a growing net means you should add sinks.
  - Average wallet balance (all users, payers, non-payers).
  - Top sources and sinks.
  - All sources and sinks.

  — [Economy events](https://create.roblox.com/docs/production/analytics/economy-events)

**Custom events**
- `LogCustomEvent(player, name, value?)`. Without a value, the event acts as a counter. The limit is 100 custom events per game, and event names have a "much tighter" cardinality limit than custom fields. The docs advise one event plus a custom field over many event names, for example one `PlantSeed` event with a plant-type field. — [Custom events](https://create.roblox.com/docs/production/analytics/custom-events)
- Events appear on the Explore page. They are aggregated daily, so charts take up to 24 hours. Batch values to stay under rate limits, for example one event with value 10 rather than ten events. No numeric rate limit is published on that page. — [Custom events](https://create.roblox.com/docs/production/analytics/custom-events)

**Retention dashboard**
- The D1, D7 and D30 charts show the share of each new-user cohort that returns. The new-user cohort table covers 10 daily and 10 weekly cohorts, with 7D playtime/user, 7D payer conversion, 7D revenue/user and 30D revenue/user. — [Retention](https://create.roblox.com/docs/production/analytics/retention)
- Roblox's recommended actions:
  - D1: simplify onboarding so players reach the fun in about 5 minutes, and watch crashes and performance after each update.
  - D7: give clear short- and long-term goals.
  - D30: ship smaller updates every 2-4 weeks and larger features every 2-3 months, and add social mechanics such as trading, guilds and leaderboards.

  — [Retention](https://create.roblox.com/docs/production/analytics/retention)

**Discovery signals (why retention instrumentation matters)**
- June 15, 2026: Recommended For You moved "from its previous 7-day view to a 28-day view that directly measures long-term retention". Retention is measured over "day 1, day 2–7, and day 8–28". The old qualified play-through rate was split into separate play-through, session-quality and spend signals. Creators can see the signals and their relative importance in Creator Analytics. Roblox reported 132M DAU (Q1 2026). — [Roblox newsroom, Jun 2026](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)
- Play-through rate is the most important signal, and first-play bounce rate counts against you. Other signals:
  - play days per user
  - playtime per user
  - intentional co-play days
  - qualified play sessions
  - spend days
  - Robux spent per user

  All are per-user averages. Users acquired through ads are excluded from RFY signals. The FAQ says to fix retention before monetization. — [Discovery docs](https://create.roblox.com/docs/production/promotion/discovery); [Discovery FAQ](https://create.roblox.com/docs/discovery-faq) (summarized through search results)

### Inferences
- **Add a "Joined" step 1.** Reel It In's step 1 is FirstCast, so players who join and leave before casting are invisible. That is exactly the "first play bounce" that discovery penalizes. Log step 1 = `Joined` in `PlayerAdded` and shift the others to 2..7. Consider extra early steps: "OpenedTravel", "ReachedFishingZone", "FirstReelSuccess", "FirstPondIncomeTick". The current funnel starts mid-loop.
- **Close the economy-logging gaps.** The economy dashboard's "net near zero" view will be misleading because the biggest gold source (passive pond income, `GoldPerSec`) is not logged. Quest rewards, offline earnings, Index milestone gold and DailyRewards are also missing or mis-typed:
  - `DailyClaim` is logged as `Gameplay` but should be `TimedReward`.
  - Offline earnings should be `TimedReward` or a custom "Offline" type.
  - Starter gold should be `Onboarding`.

  Pond income ticks every second, so aggregate it, for example log accumulated income once per minute per player, to respect rate limits.
- **Add a recurring shop funnel.** Use `LogFunnelStepEvent`, for example "RodGacha": OpenShop → ViewOdds → Pull → Reveal, with a GUID per shop visit. Add a "PondUpgrade" funnel the same way.
- **Restructure custom events.** Replace single-purpose names with one `Catch` event plus custom fields (rarity, biome, rod tier). This keeps under the 100-event and name-cardinality limits and still allows breakdowns.

### Gaps
- No numeric AnalyticsService rate limit per server or minute was found. The custom-events page mentions rate limits without figures.
- The exact `LogCustomEvent` custom-fields argument shape (`Enum.AnalyticsCustomFieldKeys.CustomField01..03` dictionary) was not confirmed on the fetched pages. The docs point to a separate "Custom fields" page I did not fetch.
- The Engagement dashboard (session length, DAU/MAU stickiness) and the new "signals and relative importance" Creator Analytics view were not fetched in detail. No numeric signal weights were published in the newsroom post.
- No official retention benchmarks (e.g. "good D1 = X%") were found in Roblox docs.

---

## 2. Live-ops and experimentation: ConfigService, Experiments, changing values without restart, scheduled and global events

### Takeaway
Experience Configs (`ConfigService`) are Roblox's first-party feature-flag and remote-tuning system, and they are now the basis of built-in A/B testing ("Experiments"). Values reach live servers in about 15-60 seconds without a restart. Per-player targeting and experiments need `GetConfigForPlayerAsync`, which Reel It In does not use yet. Cross-server live events still rely on MemoryStoreService and MessagingService.

### Cited Findings
**ConfigService and Experience Configs**
- ConfigService is server-only. Its API:
  - `ConfigService:GetConfigAsync()` returns a global `ConfigSnapshot`.
  - `ConfigService:GetConfigForPlayerAsync(player)` applies targeting and experiments.
  - `ConfigSnapshot:GetValue(key)` returns the value, or nil if the key does not exist.
  - `ConfigSnapshot:Refresh()`
  - `ConfigSnapshot.UpdateAvailable`
  - `ConfigSnapshot:GetValueChangedSignal(key)`
  - `ConfigService:SetTestingValue()` and `ConfigService:ClearTestingValue()`

  — [Configs](https://create.roblox.com/docs/production/configs)
- Publishing: "Publish now" reaches players in about 15 s to 1 min; "Publish over 15 min" is a gradual rollout. Snapshots do not auto-update; you must call `Refresh()` or respond to `UpdateAvailable`. This is intentional, to avoid mid-session changes. — [Configs](https://create.roblox.com/docs/production/configs)
- Types and limits:
  - Types: string, number, boolean and JSON object.
  - Up to 1,000 active configs.
  - Strings and JSON up to 100,000 characters.
  - Up to 100 conditions per game and 20 per key.

  — [Configs](https://create.roblox.com/docs/production/configs)
- Conditional targeting attributes:
  - country
  - language
  - new vs returning
  - traffic source
  - time since first play
  - payer and activity status
  - engagement
  - platform spender status

  Rules are evaluated top to bottom, and the first match wins. — [Configs](https://create.roblox.com/docs/production/configs)
- Tooling:
  - The Studio configs widget opens from File > Open Configs.
  - "Publish As" copies configs to another experience, which lets you sync staging to live.
  - The History page shows diffs and supports restore.
  - If the connection is lost, `GetConfigAsync()` returns the last snapshot. Wrap calls in `pcall` with fallbacks.

  — [Configs](https://create.roblox.com/docs/production/configs)

**Experiments (built-in A/B testing)**
- There are two types: in-game (config values; one control plus up to two variants) and matchmaking (one at a time). Metric sets are Default, Rewarded Video Earnings, or Custom (up to 3 metrics built from custom, economy or funnel events). Experiments run 14-60 days. — [Experiments](https://create.roblox.com/docs/production/experiments)
- Enrollment happens on the first `GetValue()` call from a `GetConfigForPlayerAsync` snapshot, and assignment is sticky. Calling `GetValue()` too early enrolls players who never reach the feature. For experiments starting after Nov 17, 2026, targeting only gates entry. — [Experiments](https://create.roblox.com/docs/production/experiments)
- Metrics reported: D1 and D7 retention, playtime, session time, ARPU, ARPPU and payer conversion. — [Experiments](https://create.roblox.com/docs/production/experiments)
- Sample size and limits:
  - "Games with fewer than 1,000 daily active users might struggle to get useful data from experiments."
  - Check the minimum detectable effect (MDE) before launch; an MDE above 100% makes significance unlikely.
  - Only one active experiment per config key.
  - Keys are locked while the experiment runs.

  — [Experiments](https://create.roblox.com/docs/production/experiments)
- Early harm detection:
  - Metrics update every 5 min for the first 24 h.
  - Thresholds: Playtime -10%, ARPU -20%, payer conversion -20%.
  - Alerts go by email, the Creator Hub tray and an optional webhook.
  - Sample-ratio mismatch is also checked.

  — [Experiments](https://create.roblox.com/docs/production/experiments)
- DevForum launch thread: "[Live now] Use configs and experiments to grow your game faster". — [DevForum](https://devforum.roblox.com/t/live-now-use-configs-and-experiments-to-grow-your-game-faster/4051385) (title only; body not fetched)

**Cross-server live events**
- MemoryStoreService is in-memory, shared across all servers, and ephemeral. It offers three structures:
  - sorted map (global leaderboards, auctions)
  - queue (matchmaking)
  - hash map (shared inventories, caches)

  — [Memory stores](https://create.roblox.com/docs/cloud-services/memory-stores)
- Limits:
  - Memory quota: 64 KB + 1.2 KB × users.
  - Requests: 1000 + 120 × concurrent users per minute.
  - Items: 32 KB max value, 1M items or 100 MB per map or queue, max expiry 45 days (3,888,000 s).
  - An Observability dashboard shows usage and throttling.

  — [Memory stores](https://create.roblox.com/docs/cloud-services/memory-stores)
- `game.ServerRegion` (new, Nov 2026) returns the data-center IATA code on the server. — [Weekly Recap Nov 16-20, 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)

### Inferences
- **What `LiveConfigService` gets right:** it matches the documented pattern (pcall, fallback defaults, `UpdateAvailable` → `Refresh`).
- **To run experiments it needs:**
  - A per-player snapshot (`GetConfigForPlayerAsync`), fetched at `PlayerAdded`.
  - `GetValue` called only at the moment of exposure, for example when the player first opens the gacha shop. Otherwise enrollment dilutes the effect.
  - Per-key change signals (`GetValueChangedSignal`) instead of re-reading every key.
- **High-value config candidates for Reel It In:**
  - `PondConfig.PriceScale` (currently 150)
  - gacha prices and pity
  - offline-earnings % and cap
  - quest reward seconds-of-income
  - weather durations
  - a JSON "event calendar", e.g. `{"start":..., "end":..., "luck":2}`, so weekend events can be scheduled without publishing

  Keep the clamps, and keep GDD defaults in code as fallbacks.
- **Small-game caveat:** at low DAU (<1,000) built-in experiments will be underpowered. Early on, use configs mainly for remote tuning and timed events, and rely on `tools/sim` plus cohort comparisons before and after updates.
- **Scheduled events:** for "global" events such as a server-wide Mythic-catch announcement or a community goal, a MemoryStore sorted map or hash map counter, plus MessagingService broadcast, is the standard pattern. Config JSON with UTC start/end handles scheduled events without any cross-server messaging.

### Gaps
- MessagingService limits and payload size were not fetched; I found no 2025-2026 changes.
- The Open Cloud API for configs and experiments, and the Aug 24, 2026 targeting date, appear only on an unverified third-party blog ([gamertagmythras](https://gamertagmythras.com/blog/roblox/roblox-experiments-ab-testing-guide)), not confirmed by Roblox.
- No first-party "scheduled events / countdown" API was found. Roblox "Experience Events" (the events listed on the game page) were not researched in this pass.

---

## 3. Social and return features

### Takeaway
The strongest first-party return lever is Experience Notifications: opt-in, 13+ only, one per user per day per experience, personalized templates and join launch data. The Party API (`Player.PartyId`) lets parties stay together and earn shared bonuses. Friend invites and friends leaderboards remain the main social acquisition tools.

### Cited Findings
- **Experience Notifications, sending:** send from the server with the Open Cloud UserNotification package, `createUserNotification(userId, userNotification)`. Message strings are created in the Creator Dashboard and referenced by asset ID. Only the `"MOMENT"` type is supported. — [Experience notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Opt-in prompt:** call `ExperienceNotificationService:CanPromptOptInAsync()` in a pcall, then `PromptOptIn()`. The text is not customizable. The prompt is not shown to users under 13, to users already opted in, or to users who saw it in the past 30 days. — [Experience notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Limits:**
  - "One notification per day from a given experience" per user, plus an aggregate throttle.
  - Reach is engagement-driven.
  - Eligibility needs 100+ visits.
  - Strings are at most 99 characters, with parameters such as `{numQuests}` and `{userId-friend}`.
  - `joinExperience.launchData` is at most 200 bytes and is read with `Player:GetJoinData()`.

  — [Experience notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Analytics and rules:**
  - Analytics shows opted-in users, impressions, clicks, CTR, turn-offs and dismisses (minimum 100 impressions).
  - Best practice is personalized, actionable messages.
  - No false time pressure.
  - "Do not gate gameplay" behind opting in.

  — [Experience notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Party API:**
  - `Player.PartyId` is a read-only string, empty if the player is not in a party.
  - `SocialService:GetPlayersByPartyId` filters players in the server.
  - `SocialService:GetPartyAsync` returns cross-server party state.
  - Party was announced Dec 2024, with developer APIs in early 2025.
  - A DevForum report says PartyId is empty on the client, so read it on the server.

  — [Party API DevForum](https://devforum.roblox.com/t/party-is-here-unlock-a-new-level-of-engagement/3282068); [SocialService](https://create.roblox.com/docs/en-us/reference/engine/classes/SocialService); [Roblox newsroom Dec 2024](https://corp.roblox.com/newsroom/2024/12/join-the-party-on-roblox) (via search summary)
- A Studio "Party Simulator" beta exists for playtesting party logic. — [DevForum](https://devforum.roblox.com/t/beta-studio-party-simulator-play-test-your-party-based-logic/4037049) (title only)
- "Intentional co-play days" is a discovery signal, so playing with friends feeds ranking directly. — [Discovery docs](https://create.roblox.com/docs/production/promotion/discovery) (via search summary)
- **Roblox Moments (RDC 2025, beta):** users capture, edit and share clips, and viewers can tap "join". APIs and source code for the Moments experience were promised so creators can build their own capture flows. — [RDC 2025 newsroom](https://about.roblox.com/newsroom/2025/09/roblox-rdc-2025) (via search summary). Avatar Moments (shoppable looks) were rolling out in Nov 2026. — [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)

### Inferences
- **Notifications that fit Reel It In's loop:**
  - "Your pond earned {gold} while you were away" (offline earnings cap reached).
  - "A Storm is rolling in: Storm-Charged mutations are 2x".
  - "{userId-friend} caught a Mythic at your pond".
  - Daily quest refresh.

  Use `launchData` to route the player to their pond or to the Abyss on join. Prompt for opt-in after a positive moment (first Rare+ catch or first offline payout), never during onboarding.
- **Party features:** a party luck bonus or a shared "party pond tour" via `GetPlayersByPartyId`. Travel already supports neighbours' ponds. Keep party members on the same server, and grant a small co-op bonus, which also fits the co-play discovery signal.
- **Moments:** the catch celebration and "Show Off" flex are natural clip moments. Watch for the Moments capture APIs.

### Gaps
- `SocialService:PromptGameInvite` / invite-data best practices and limits were not fetched this pass.
- OrderedDataStore friends/global leaderboard guidance (the MCP best-practices list names it) was not fetched.
- I found no source on Roblox Connect or voice relevance for 2026. Voice and the Audio API voice routing are noted under section 5.

---

## 4. Monetization APIs

### Takeaway
2025-2026 additions are rewarded video ads (AdService), local-currency subscriptions, Managed Pricing / Price Optimization (which needs dynamic price fetches) and pass free trials (Dec 2026). Paid random items (Reel It In's rod gacha) need odds disclosure and a `PolicyService` gate.

### Cited Findings
**Rewarded video ads**
- `AdService:ShowRewardedVideoAdAsync(player, reward, placementId?)`, with `AdService:GetAdAvailabilityNowAsync()` to check availability first. Rewards are created with `AdService:CreateAdRewardFromDevProductId(id)`. — [AdService](https://create.roblox.com/docs/en-us/reference/engine/classes/AdService); [Rewarded video ads](https://create.roblox.com/docs/production/promotion/rewarded-video-ads) (via search summary)
- Eligibility: a 13+, ID-verified creator, and a public game with at least 2,000 unique visitors per month. Only users aged 13+ see the ads. Access was expanded to more creators in Aug 2025. Ads are up to 30 seconds, full-screen and opt-in. — [Rewarded video ads docs](https://create.roblox.com/docs/production/promotion/rewarded-video-ads); [DevForum Aug 2025](https://devforum.roblox.com/t/more-creators-can-now-use-rewarded-video-ads/3838678); [Roblox newsroom Apr 2025](https://corp.roblox.com/newsroom/2025/04/roblox-scales-video-ads-partners-with-google)
- Experiments can use a "Rewarded Video Earnings" metric set (opt-in rate, impressions/user, ad earnings/user). — [Experiments](https://create.roblox.com/docs/production/experiments)
- MediaPost reports a planned Studio plug-in with drag-and-drop rewarded-video templates "expected Q4 2026"; the article is undated in the results. — [MediaPost](https://www.mediapost.com/publications/article/417959/)

**Subscriptions**
- Pricing: Robux price ≥49, or local-currency tiers of $2.99, $4.99, $7.99, $9.99 and $14.99.
- Revenue share: local currency pays 70% in month 1 and 100% from month 2; Robux-priced pays 70% every month.
- Subscriptions are single-tier, with up to 50 per game.

— [Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)
- API:
  - `MarketplaceService:GetUserSubscriptionStatusAsync` (server)
  - `MarketplaceService:PromptSubscriptionPurchase`
  - `Players.UserSubscriptionStatusChanged`

  Check status at `PlayerAdded`. Give identical benefits on every platform. — [Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)

**Price Optimization (Managed Pricing)**
- Splits users across price points. Requires about 60,000 transactions in 30 days. A test takes about 3 weeks and re-runs at least every 90 days. Covers dev products and passes, not subscriptions. — [Price optimization](https://create.roblox.com/docs/production/monetization/price-optimization)
- Hard-coded prices cannot be optimized. Fetch them through `MarketplaceService:GetProductInfo()` (`Enum.InfoType.Product` / `GamePasses`) and `PriceInRobux`. A Dynamic Price Check tool verifies this. — [Price optimization](https://create.roblox.com/docs/production/monetization/price-optimization)

**Pass free trials**
- Launched Dec 2, 2026: one session of benefits, and `GetPassOwnershipAsync` distinguishes ownership from a trial. — [Weekly Recap Nov 16-20, 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)

**Paid random items**
- The policy covers items bought directly or indirectly with Robux, including currency bought with Robux, and probability modifiers such as luck boosts and pity. — [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- Odds rules:
  - All outcomes must be shown with numeric odds totalling 100% before purchase.
  - A clickable Info/Details popup is OK; a bare (i) icon is not.
  - Odds must update for once-only outcomes.
  - Free rewards earned without Robux or currency need no disclosure.

  — [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- `PolicyService:GetPolicyInfoForPlayerAsync()` returns `ArePaidRandomItemsRestricted`. If it is true, offer a free earnable path, a fixed disclosed order, expected-value direct sale, or hide the item. `IsPaidItemTradingAllowed` gates trading. — [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)

**DevEx and earnings context**
- The RDC 2025 DevEx rate rose from $0.0035 to $0.0038 per Robux (about 8.5%). — [RDC 2025 newsroom](https://about.roblox.com/newsroom/2025/09/roblox-rdc-2025) (via search summary)

### Inferences
- **Gacha is gold-only for now, so no PolicyService gate is needed yet.** The rod gacha costs gold only (25k / 225k, pity 40). If a Robux gold pack or Robux luck boost ships, gold becomes "currency bought with Robux". The gacha then falls under the policy, and a `PolicyService` gate and per-outcome odds (already published) become mandatory.
- **Rewarded ads that fit:** "watch to double offline earnings", "watch for a 10-min luck boost", "watch for a free bait crate". They need 2k monthly unique visitors first. Measure them with the Rewarded Video Earnings experiment metric set.
- **Prices must be fetched, not hard-coded.** Robux product IDs are still `0` placeholders. When they are added, fetch prices with `GetProductInfo` (never hard-coded in UI) so Price Optimization works later.
- **Subscription fit:** a monthly "Angler's Club" with daily premium bait plus a cosmetic would suit an idle/tycoon loop. Robux-priced is 70%; local currency gives 100% after month 1.

### Gaps
- No official source on "commerce products" (real-world merch via Roblox Commerce APIs) for 2026 was fetched.
- No 2025-2026 change log for dev product or gamepass APIs was found, beyond the free trials item.
- Rewarded-ad eCPM and earnings figures were not found.

---

## 5. Game-feel tooling: what matters for a fishing game and mobile UX

### Takeaway
These systems are now fully released:
- UI Styling (Jan 2026)
- Character Controller Library (spring 2026)
- Server Authority (Jul 2026)
- Animation Graphs, including State Machine and Luau Expression nodes (Nov 2026)
- Input Action System

The new Audio API is still documented as the object-based system (AudioPlayer, AudioEmitter, AudioListener, Wire). I found no confirmed full-release or `Sound`-deprecation post. UI Particles (`ParticleEmitter2D`) are in Studio beta and are a direct fit for HUD juice.

### Cited Findings
- **UI Styling:**
  - Fully released Jan 20, 2026: Styling APIs plus a no-code Style Editor.
  - [DevForum full release](https://devforum.roblox.com/t/full-release-ui-styling-is-officially-released/4275082) (via search summary)
- **Animation Graphs:**
  - Full release for all games, replicating in both Server Authority and non-Server Authority modes.
  - Nov 2026 added fully released State Machine and Luau Expression nodes.
  - [DevForum full release](https://devforum.roblox.com/t/full-release-animation-graphs-create-complex-character-motion-visually/4739840); [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)
  - Adaptive Animation is also fully released.
- **Server Authority:**
  - Full release for all games on July 9, 2026.
  - Opt-in through Workspace properties.
  - [DevForum full release](https://devforum.roblox.com/t/full-release-ship-fair-and-competitive-games-with-server-authority/4727993) (via search summary)
- **Character Controller Library:**
  - Fully released (April 2026 recap). It began as the AvatarAbilities beta.
  - Abilities are Luau tables with Blocks and Suspends fields.
  - Defaults: running, jumping, climbing, swimming.
  - Custom abilities are not yet supported, though built-ins are customizable.
  - Existing games opt in through Avatar Settings > Movement.
  - Roblox "strongly recommends" it for new projects, with no plan to deprecate the old APIs.
  - [DevForum full release](https://devforum.roblox.com/t/full-release-the-future-of-character-movement-character-controller-library/4565267); [Docs](https://create.roblox.com/docs/characters/character-controller-library)
- **Input Action System:**
  - Fully released, along with "newly converted player scripts" and an Input Action Manager editor.
  - Model: `InputContext` (enable, disable and prioritize groups), `InputAction` and `InputBinding`.
  - An `InputActionLabel` (no-code hotkey hints) was in Studio beta.
  - [DevForum full release](https://devforum.roblox.com/t/full-release-input-action-system-ias-newly-converted-player-scripts/4678416?page=4); [Input Action Manager](https://devforum.roblox.com/t/full-release-input-action-manager/4965021/1); [Docs](https://create.roblox.com/docs/en-us/input/input-action-system); [InputActionLabel beta](https://devforum.roblox.com/t/studio-beta-no-code-hotkey-hints-with-inputactionlabel/4779420)
- **Audio API:**
  - `AudioPlayer` → `Wire` → `AudioEmitter` (virtual speaker) and `AudioListener` (virtual microphone).
  - 15 wireable instance types.
  - Staff said one AudioPlayer + Emitter + Listener costs about the same as one `Sound`.
  - Beta launched Feb 2024.
  - [Audio objects docs](https://create.roblox.com/docs/audio/objects); [DevForum beta](https://devforum.roblox.com/t/new-audio-api-beta-elevate-sound-and-voice-in-your-experiences/2848873)
- **UI Particles:**
  - `ParticleEmitter2D` is in Studio beta (Nov 2026).
  - [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)
- **Legacy Chat deprecation:**
  - Player-to-player filtering must go through `TextChannels`, and non-chat player text is limited to 1 submission per 60 s.
  - Enforcement was cited as Dec 3; a commenter questioned that date.
  - [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)

### Inferences (fishing-game priorities)
1. **Animation Graphs: highest value for the "not built yet" cast and reel body animation.**
   - A state machine of Idle → Cast → Waiting → Bite → Reel → Catch, driven by the replicated `FishingState` attribute through `AnimationTrack:SetParameter`, gives every player's avatar a consistent pose.
   - CLAUDE.md already notes that avatars may use `AnimationConstraint` joints.
2. **Audio API: matches the `playSound` hook and the planned AudioController.**
   - Per-pond `AudioEmitter`s (water and creature ambience) with distance attenuation.
   - A bus or fader per category (SFX, music, ambience) mapped to `PlayerSettings` volume sliders.
   - Weather-driven filters such as an underwater low-pass in the Abyss.
   - Prefer it over legacy `Sound`.
3. **UI Styling: replaces per-GuiObject theming in `UI/Kit`.**
   - StyleSheets with tokens, plus state rules for hover and press.
   - The HUD is built in code, and StyleSheet instances can also be created in code.
   - Would make compact/phone variants a style-query switch.
4. **Input Action System: puts Cast, Reel, Cancel and ShowOff in an `InputContext`.**
   - Swap contexts: a Fishing context during the reel minigame disables jump and sprint.
   - Gives consistent touch, gamepad and keyboard bindings, and on-screen hints through `InputActionLabel` once it is released.
5. **UI Particles (`ParticleEmitter2D`): HUD juice.**
   - Gold bursts, gacha reveals, rarity sparkles. Today these probably need manual ImageLabel tweening.
6. **Server Authority and Character Controller Library: low priority.**
   - The game is non-competitive, and its server-authoritative design is already done at the remote/RNG level.
   - The Character Controller Library only matters if movement abilities are added (swimming in the Abyss, boat travel).

### Gaps
- No confirmed full-release date for the Audio API, and no confirmed `Sound` deprecation.
- SLIM (distant model LOD) status and docs were not fetched. It is mentioned only in passing in the perf guide (below).
- UI Styling API details (StyleRule, StyleQuery, tokens) were not fetched beyond the release announcement.

---

## 6. Performance and quality on mobile

### Takeaway
Roblox's official perf guide comes down to six practices:
- Keep per-frame Luau light.
- Cut draw calls and transparency overdraw.
- Keep textures at 512² or smaller.
- Watch LuaHeap and InstanceCount for leaks.
- Tween and do VFX on the client.
- Enable instance streaming.

The Studio Performance Simulator and Device Simulator let you test phone-class settings.

### Cited Findings
- **Per-frame work:** limit work in PreRender, PreSimulation, PostSimulation and Heartbeat. Split large tasks with `task.wait()`, use Parallel Luau for non-DataModel work, and consider native codegen on the server. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Rendering:** draw calls are the main render cost, and identical mesh plus material instances batch together. Check with Render Stats (Shift+F2). Reduce shadow casters (shadows are off below quality level 4) and avoid layered transparency. Use `RenderFidelity` Automatic or Performance, and SLIM with streaming. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Memory:** a 1024² texture uses 4x the memory of a 512². Keep textures ≤512², and <256² for minor images. Watch LuaHeap (growing means a leak), InstanceCount and PlaceScriptMemory. Disconnect connections when players leave. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Network:** don't replicate every frame, send only deltas, and don't tween on the server (it replicates every frame). Keep visual-only effects on the client. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Streaming:** instance streaming is "the most effective way" to cut load time and memory, and is on by default for new places. Keep ReplicatedStorage and ReplicatedFirst lean, and preload only essentials. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **MicroProfiler:** scopes include Heartbeat, physicsStepped, worldStep, ProcessPackets and RenderView. Tag your own code with `debug.profilebegin` and `debug.profileend`. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Physics:** anchor non-simulated parts, and use Box or hull collision fidelity where unnoticed. — [Improve performance](https://create.roblox.com/docs/performance-optimization/improve)
- **Performance Simulator:** updated in Nov 2026 with separate graphics levels for editing and playtesting. WebGPU now renders Web Play. — [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)
- **Performance and retention:** Roblox lists "monitor performance and crashes after each update" as a D1 retention action. — [Retention](https://create.roblox.com/docs/production/analytics/retention)

### Inferences
- **Streaming is off.** Reel It In runs with `Workspace.StreamingEnabled = false` because pond visuals hold plot-part references. That conflicts with Roblox's top memory recommendation for phones. Consider making pond visuals streaming-aware (`WaitForChild` / `StreamingMode = Atomic` / persistent models for pond roots) so streaming can be turned on. The map is about 480 studs, so the gain may be modest. Measure LuaHeap and memory on a low-end phone preset first.
- **Creature models:**
  - Blocky creatures run 8-64 parts each across up to 6 ponds of swimming fish, all animated through `Motor6D.Transform` in PreSimulation.
  - That is the obvious MicroProfiler hotspot. Tag it with `debug.profilebegin("PondSwim")` and budget it.
  - Distance LOD: stop animating fins for far ponds.
  - Use SLIM for creature models.
- **Client-side effects:** weather VFX (rain streaks, lightning) and the waterfall should stay client-side, with a quality toggle in `PlayerSettings`.

### Gaps
- No official ms frame budget or mobile memory ceiling was found in the fetched guide.
- The SceneAnalysisService / Performance dashboard docs (Creator Hub "Performance" page: crash rate, memory, FPS by device) were not fetched.

---

## 7. Skills roadmap and growth tooling for a solo or small team

### Takeaway
The platform now rewards 28-day retention and per-user engagement, and excludes ad-acquired users from ranking. So the highest-leverage skills are, in order:
1. Retention analytics and funnel literacy.
2. Config-driven live-ops and update cadence.
3. Economy simulation.
4. Mobile-first UI/UX and game-feel (animation, audio, VFX).
5. Acquisition: thumbnail personalization, Ads Manager, social video.

### Cited Findings
- **Update cadence:** Roblox recommends smaller updates every 2-4 weeks and major features every 2-3 months for D30. — [Retention](https://create.roblox.com/docs/production/analytics/retention)
- **Thumbnail personalization:**
  - Upload multiple homepage thumbnails, and Roblox runs a multi-armed bandit that shifts impressions hourly toward the highest qualified-play-through thumbnail. Roblox reported an average +8.5% qPTR, with some games up to +50%.
  - There is an experimental Thumbnail Personalization Open Cloud API.
  - No icon testing was found.
  - One DevForum report describes the bandit picking the worst thumbnail.
  - [GamesBeat](https://gamesbeat.com/roblox-will-let-game-devs-personalize-thumbnails-to-attract-more-players/); [DevForum live](https://devforum.roblox.com/t/live-now-personalize-your-thumbnails-to-attract-more-users/3257233); [Open Cloud ref](https://create.roblox.com/docs/cloud/reference/features/thumbnail-personalization); [Bug thread](https://devforum.roblox.com/t/thumbnail-personalization-consistently-picking-worst-performing-qptr-thumbnail-is-this-a-bug/3272087)
- **Ads Manager:**
  - Roblox reports cost-per-play down 71% and an average CPP under $0.01 for "Maximize Plays" campaigns. These are company-reported averages.
  - Auto-bidding is available.
  - "Highly engaged player" audiences cost more per play.
  - The Sponsored Experience format is expanding into search.
  - An RDC 2026 Ads Manager recap covers earnings, ROAS reporting and incrementality.
  - [Ads Manager updates](https://devforum.roblox.com/t/ads-manager-updates-acquire-new-users-continuous-campaigns-and-more/3862159); [Ads Manager docs](https://create.roblox.com/docs/production/promotion/ads-manager); [Ads Manager RDC recap](https://devforum.roblox.com/t/ads-manager-rdc-recap-earnings-roas-reporting-incrementality/4909790)
- **Ads and ranking:** ad-acquired users are excluded from Recommended For You ranking signals, so ads buy players but not algorithmic boost. — [Discovery docs](https://create.roblox.com/docs/production/promotion/discovery) (via search summary)
- **Publishing threshold:** the Highly Engaged Player threshold for the "simpler publish path" dropped from 250 to 100 (Nov 2026). — [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199)
- **Studio MCP:** the Studio MCP server gained `screen_capture`, `save_place` and `submit_feedback` for agent playtesting. Assistant MCP integration was announced at RDC 2025. — [Weekly Recap Nov 2026](https://devforum.roblox.com/t/weekly-recap-november-16%E2%80%9320-2026/4998199); [RDC 2025 newsroom](https://about.roblox.com/newsroom/2025/09/roblox-rdc-2025)
- **RDC 2025 headlines:**
  - Matches the facts cited above: the DevEx increase, Server Authority and custom matchmaking for all creators, the Moments beta, the discovery rework with shared metrics, and AI 4D generation.
  - The event ran Sept 5-6, 2025.
  - [RDC 2025 newsroom](https://about.roblox.com/newsroom/2025/09/roblox-rdc-2025); [Business Wire](https://www.businesswire.com/news/home/20250905587466/en)

### Inferences: recommended skills roadmap (ordered)
1. **Analytics literacy (weeks 1-2).**
   - Fix the funnel (Joined step 1) and economy coverage, and add a recurring shop funnel.
   - Learn to read the Retention cohort table and the new discovery-signals view.
   - Habit: compare cohorts before and after every update.
2. **Live-ops with configs (weeks 2-4).**
   - Per-player snapshots, a JSON event calendar, timed weekend events (double luck, storm weekends) and kill switches for new features.
   - Experiments become worthwhile once DAU is above about 1,000.
3. **Economy simulation and data-driven tuning (ongoing).**
   - Already strong via `tools/sim/economy.luau`.
   - Next: calibrate the sim against real economy-dashboard sources and sinks and wallet-balance data, then tune through configs instead of publishes.
4. **Mobile UI/UX (ongoing).**
   - UI Styling tokens and compact layouts.
   - Input Action System contexts.
   - Device Simulator and Performance Simulator passes on every screen.
5. **Game feel: animation, audio, VFX.**
   - Animation Graphs for the cast and reel body animation.
   - Audio API mixing and sound design: catch stings scaled by rarity, reel tension loops.
   - UI Particles for reward moments.
   - Feel matters most in the first 5 minutes (the D1 guidance).
6. **Social and return loops.**
   - Experience Notifications strategy.
   - Party bonuses.
   - Friends leaderboard for heaviest catch.
   - Clip-friendly flex moments (Moments).
7. **Acquisition and community.**
   - Multiple homepage thumbnails with personalization.
   - Small Ads Manager tests (CPP under $0.01 is an average claim; measure your own).
   - Short-form vertical video of Mythic and Colossal catches for TikTok, Shorts and Reels.
   - A Discord with update logs aligned to the 2-4 week cadence.
8. **Monetization (after retention is healthy, per the Discovery FAQ).**
   - Rewarded ads once at 2k+ monthly visitors.
   - A subscription.
   - Pass free trials.
   - Dynamic price fetches ready for Price Optimization at about 60k transactions/month.

### Gaps
- I found no primary Roblox source on Discord or TikTok marketing best practice for 2026. That part of the roadmap is reasoned inference.
- No published ROAS or incrementality numbers. The RDC 2026 Ads recap was found by title only, not fetched.
- RDC 2026 keynote announcements were not found or fetched in this pass. The RDC 2025 coverage above may be superseded by 2026 announcements.
