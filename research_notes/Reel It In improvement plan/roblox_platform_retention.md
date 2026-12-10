# Roblox platform: how retention and engagement are rewarded, and proven retention / onboarding / monetization practice (as of Dec 2026)

Research date: 2026-12-11. Everything below is sourced; items flagged "(older)" predate 2026 and may be stale.

## 1. How does Roblox's discovery / Home "Recommended For You" (RFY) ranking work, and which metrics drive it?

### Takeaway
Since 15 June 2026, RFY ranks on per-user averages over a 28-day window (Day 1, Day 2-7, Day 8-28), measured only on users who organically joined from RFY. The top-band signals are play-through rate, first-play bounce rate (<60s and 61-180s), play days per user, and playtime per user (capped at 60 min/user/game/day). The second band is intentional co-play days, qualified play sessions, spend days and Robux spent per user. The old "qualified play-through rate" (qPTR) was removed. Retention across 28 days is now the main lever, ahead of click-bait thumbnails or raw session length.

### Cited Findings
- **Change date and what changed.** On 15 June 2026 Roblox removed qualified play-through rate (QPTR) and added two signals: play-through rate (PTR) and first play bounce rate. The existing signals were extended from 7 days to 28 days, measured in three windows (Day 1, Day 2-7, Day 8-28). Those signals are playtime, play days, qualified play sessions, intentional co-play days, spend days and Robux spent. — [DevForum: RFY Algorithm Improvements That Better Value Long-Term Retention (15 Jun 2026)](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575)
- **Why Roblox changed it.** Roblox says it had overvalued short-term engagement, which let games with exciting thumbnails displace games with long-term value. The new system aims to surface games players enjoy long term rather than games that "win a quick click". Returning over time, bringing friends and spending are named as the strongest evidence of a meaningful experience. In testing, the new algorithm was "significantly better" at surfacing games that retain players and raised platform DAU and engagement (no figures given). — [Roblox Newsroom: Optimizing Discovery (Jun 2026)](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)
- **Two stages.** RFY is a two-stage system. Retrieval picks games each user may like, using engagement, retention and monetization signals. Ranking then orders those games for each user. Traffic from sponsored ads, curation, search, charts, friends and teleports can speed up a game's consideration for RFY, but these are not ranking inputs. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Official signal table** — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)

  | Band | Signal | Definition |
  | :--- | :--- | :--- |
  | Most important | Play-through rate | Share of users who play after seeing the game in RFY |
  | Most important | First-play bounce rate (negative) | Users who leave after a short session; segments "< 60 seconds" and "61-180 seconds" |
  | Most important | Play days per user | Unique days played; Day 1, Day 2-7, Day 8-28 |
  | Most important | Playtime per user | Average time; "maximum of 60 minutes per user, per game, per day" |
  | Important | Intentional co-play days per user | Unique days users return to play with friends (joins, invites, private servers) |
  | Important | Qualified play sessions per user | Meaningful sessions from Home, filtering out accidental clicks and quick bounces |
  | Important | Spend days per user | Unique days users spend Robux in the game |
  | Important | Robux spent per user | Average Robux spent per user |

- **Per-user averages, not totals.** Signals are "calculated as averages per user, not total values". Only users who "organically joined from the Recommended for You sort on Home" count. Engagement, monetization and retention from users first acquired through ads, curation, friends, search or social media are excluded from ranking. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery); [Discovery FAQ](https://create.roblox.com/docs/discovery-faq)
- **Retention before monetization.** If retention is low, Roblox says to fix core gameplay first. Once retention is strong, improving monetization can increase Home impressions. — [Discovery FAQ](https://create.roblox.com/docs/discovery-faq)
- **Thumbnails.** A custom thumbnail is required to receive Home recommendation impressions, and it must accurately reflect the game. Thumbnail personalization will be tested against PTR. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery); [DevForum 15 Jun 2026](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575)
- **Thumbnail lift (older, pre-June 2026 metric).** Thumbnail personalization raised average qPTR by +8.5%. This figure is reported second-hand, and qPTR no longer exists. — [dubit.io summary](https://dubit.io/library/what-makes-a-new-roblox-game-take-off)
- **Other factors in distribution:** your own updates, Roblox algorithm changes, seasonality of Home traffic (weekly peak on Saturday; summer, back-to-school and holiday patterns), and competitors improving. Strong engagement from one cohort leads RFY to test the game on more similar cohorts. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Benchmarks are comparison only.** Benchmark games and benchmark sets do not affect the recommendation algorithm. — [Discovery FAQ](https://create.roblox.com/docs/discovery-faq); [DevForum 15 Jun 2026](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575)
- **Where to monitor:** Creator Analytics > Acquisition > Home Recommendations tab shows each signal for your game. — [Discovery FAQ](https://create.roblox.com/docs/discovery-faq)
- **Other surfaces.** Search uses semantic search for supported languages. Discover has Top and Trending sorts, with no ranking details published. The game details page highlights Events, groups, passes and subscriptions. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Platform scale.** Q3 2026 DAU was 138M, up 12% QoQ and down 9% YoY. MediaPost reports the YoY drop as 15%, so sources conflict. Hours were about 34B (-15% YoY). Bookings were $1.697B (-12% YoY) and revenue $1.572B (+16%). Monthly unique payers fell 16% to 30M, while bookings per payer rose 5%. — [gaming.net](https://gaming.net/roblox-q3-revenue-rises-16-as-bookings-fall-12-to-1-7-billion); [GamesBeat](https://gamesbeat.com/roblox-grows-revenues-in-q3-by-16-but-stock-falls-in-after-hours-trading/); [MediaPost](https://www.mediapost.com/publications/article/419134/q3-roblox-boosts-revenue-bets-on-ai-game-creatio.html). Q1 2026 DAU was 132M. — [Roblox Newsroom](https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox)

### Inferences
- Because playtime is capped at 60 min/user/day, longer sessions past an hour do nothing for ranking. Return days (D2-7, D8-28) and co-play days have no cap, so a daily reason to come back is worth more than a longer session. For an idle-heavy tycoon, offline earnings plus a short daily loop fits this better than encouraging AFK marathons.
- First-play bounce under 60s and 61-180s is a top-band negative signal. The first 3 minutes must reach the first catch and visible progress, with no loading friction, empty waits or long dialogue.
- Intentional co-play days rewards friends joining via invites, follows or private servers. A 6-player social pond game should give real value to playing with friends and inviting them, such as shared bonuses and visiting ponds.
- Spend days per user counts separately from Robux per user. Many small, frequent, fair purchases (cheap dev products, a starter pack) may help more than rare large ones; this is inferred, not stated by Roblox.
- Paid ads and social traffic do not raise ranking signals directly, but they do feed retrieval and cohort testing. Use them to seed cohorts once the D1 and D2-7 funnel is healthy.

### Gaps
- Numeric weights for each signal: the DevForum post shows them only in a chart image that could not be read as text.
- Cold-start handling for new games under the 28-day window: forum commenters asked, and Roblox did not answer.
- Third-party guides mention 2026 "RDC" changes, and some claim return rate is the "dominant" signal. Neither is in official text.
- Search and Discover ranking inputs are not published.

## 2. Benchmark retention, session length and payer conversion: top vs average Roblox experiences

### Takeaway
On Roblox, "good" retention is far below mobile norms. In GameAnalytics' 2025 data (games with 1M+ MAU), median D1 is about 4-11% depending on session length, and the top 5% reach about 13-25% D1, 2.6-7.9% D7 and 0.9-1.9% D30. Median session length platform-wide is about 6.6 min, with the top 10% at 26+ min. Games averaging 19+ minute sessions have the best retention and ARPPU. Roblox's own dashboard benchmarks D1/D7/D30, session time, payer conversion, ARPPU and ARPDAU against "similar experiences", but publishes no public table.

### Cited Findings
Source for all GameAnalytics figures: [GameAnalytics 2025 Roblox Report (updated 24 Aug 2026)](https://www.gameanalytics.com/reports/2025-roblox-report). The data covers January 2023 to July 2025, from "thousands" of Roblox titles with 1M+ MAU, about 47% of Roblox engagement. Game-level benchmarks use 2025 data, grouped by average session length.

- **Platform-wide average session length (min), 2025:** P25 2.36 · P50 6.62 · P75 14.53 · P90 26.38 · P95 37.10.
- **Daily playtime per user (min), 2025:** P50 16.77 · P75 34.6 · P90 64.91 · P95 93.84.
- **Sessions per day, 2025:** P50 2.02 · P75 3.5 · P90 6 · P95 8.
- **ARPPU per day (US$), 2025:** P50 0.72 · P75 3.00 · P90 9.91 · P95 20.65.
- **Retention by session-length cohort (D1 / D7 / D30 %):**

  | Avg session | P50 | P75 | P90 | P95 |
  | :--- | :--- | :--- | :--- | :--- |
  | 0-3 min | 4.31 / 0.41 / 0.13 | 7.44 / 1.02 / 0.31 | 9.25 / 1.78 / 0.62 | 10.72 / 2.12 / 0.74 |
  | 7-12 min | 7.91 / 0.90 / 0.24 | 9.82 / 1.46 / 0.45 | 11.55 / 2.04 / 0.75 | 13.37 / 2.58 / 0.90 |
  | 13-18 min | 10.24 / 1.20 / 0.34 | 12.16 / 1.80 / 0.56 | 14.96 / 2.70 / 1.02 | 15.91 / 3.07 / 1.25 |
  | 19-24 min | 11.46 / 1.61 / 0.46 | 13.55 / 2.79 / 0.80 | 18.20 / 5.15 / 1.44 | 23.60 / 7.88 / 1.94 |
  | 25+ min | 10.76 / 1.82 / 0.50 | 12.32 / 2.91 / 1.20 | 18.86 / 5.86 / 1.45 | 24.79 / 6.44 / 1.92 |

- **Report framing.** Games under about 6 min have D1 below 10%. Games at 19+ min are "hits", with double-digit D1, about 2 sessions/day at the median, and spiking ARPPU. In the 19-24 min cohort, P95 ARPPU is $27.17/day. — [GameAnalytics 2025 Roblox Report](https://www.gameanalytics.com/reports/2025-roblox-report)
- **Roblox's own dashboard.** It benchmarks D1, D7 and D30 retention, average session time, payer conversion rate, ARPPU and ARPDAU against "similar experiences". Scorecards need 100+ DAU and update daily. — [Creator Hub: Analytics](https://create.roblox.com/docs/production/analytics); [DevForum: similar-experience benchmarks (2023, older)](https://devforum.roblox.com/t/analytics-similar-experience-benchmarks-broader-access/2210285)
- **Example band (older, 2023).** The similar-experience view shows the 50th-90th percentile range, for example "D1 retention 12.4% - 24.1%". This D1 band is higher than GameAnalytics' medians because the definitions and peer sets differ. — [DevForum 2023](https://devforum.roblox.com/t/analytics-similar-experience-benchmarks-broader-access/2210285)
- **Benchmarks API.** It compares against the same genre, similar players, or the top experiences. Some metrics, including PayingUsers, DailyRevenue, DAU and MAU, are available only against top experiences. You can select your benchmark set and view retention by acquisition source (2025). — [Creator Hub: Benchmarks API](https://create.roblox.com/docs/cloud/guides/analytics/benchmarks); [DevForum: retention by acquisition source](https://devforum.roblox.com/t/analytics-view-retention-by-acquisition-source-and-select-your-benchmark-set/4010157)
- **Platform-level paying users.** About 30M average monthly unique payers in Q3 2026 against 138M DAU. — [gaming.net](https://gaming.net/roblox-q3-revenue-rises-16-as-bookings-fall-12-to-1-7-billion)

### Inferences
- **Realistic targets for Reel It In.** A tycoon with idle income should aim for the 13-24 min session cohort. "Good" is roughly D1 ≥ 12%, D7 ≥ 2.5-3% and D30 ≥ 0.8-1% (top quartile to top 10%). "Great" (P95) is about D1 20%+, D7 5-8% and D30 about 2%.
- **Why these look low.** GameAnalytics retention counts all new users, including bounce traffic, so it reads much lower than Roblox's own D1 band. Compare like with like by using the Creator Hub benchmark scorecard for the authoritative peer comparison.
- **Session length.** Average sessions of about 15-25 min are a hit marker, and anything over 60 min/day gives no extra ranking benefit (see Q1).

### Gaps
- No public, current (2026) Roblox benchmark table with percentile values for payer conversion rate or ARPDAU. They are only visible in a logged-in creator's dashboard.
- No genre-specific benchmarks (tycoon, fishing, collection) found from a reliable source.
- GameAnalytics data ends July 2025 and so predates the June 2026 algorithm change.

## 3. FTUE best practice: time-to-first-fun, first-session funnel, tutorial design

### Takeaway
Roblox's official FTUE guidance covers the first few minutes: teach controls, the core loop, and what to do and why. Keep early XP thresholds low so players level up fast, give enough starter currency or items, show short-, mid- and long-term goals, end onboarding on a designed "moment of joy", and A/B test steps with Experiments and Configs. The 2026 algorithm turns this into hard numbers: bounces under 60s and 61-180s are a top-band negative ranking signal, so the first payoff must land inside the first minute and the core loop must be proven by 3 minutes.

### Cited Findings
- **Roblox's FTUE guidance:**
  - FTUE is "the first few minutes of gameplay", and Day 1 retention is measured by how many players get through each FTUE step, so limit drop-off between steps.
  - Use Experiments to A/B test tutorial steps; Roblox's example is a shorter dialogue versus a guided arrow.
  - Teach navigation and interaction controls, and what to do and why, based on the core loop.
  - Keep XP thresholds low for early levels and tune them live with Configs.
  - Give enough free starter items or currency, and A/B test the amounts.
  - Show short-, mid- and long-term goals (quests, collections, season passes) in the world or UI.
  - If the game is social, test matchmaking during the FTUE.
  - End onboarding with a deliberately designed reward or celebration.

  — [Creator Hub: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- **Onboarding techniques.** Use contextual tutorials, visual elements such as arrows and highlights, and timed hints. Configs can change onboarding timing values globally in real time without restarting servers. — [Creator Hub: Onboarding techniques](https://create.roblox.com/docs/production/game-design/onboarding-techniques)
- **Ranking penalty for early exits.** First-play bounce rate is measured as "< 60 seconds" and "61-180 seconds" and is a "most important" signal. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Roblox's 2023 FTUE explainer series (older).** — [DevForum: Learn More About FTUE & Onboarding (Dec 2023)](https://devforum.roblox.com/t/learn-more-about-first-time-user-experience-onboarding/2621940)

### Inferences
- **Time-to-first-fun target for Reel It In:**
  - The first cast should be possible within about 10-20 s of spawn, with the rod already equipped and a guaranteed quick first bite.
  - The first catch and celebration should come inside 60 s.
  - The first creature placed in the pond, with visible gold/sec, should happen within about 3 min.

  This directly targets the two bounce windows.
- **Instrumentation.** Log every guide step as an AnalyticsService onboarding/funnel event and run Experiments on the length of tutorial text. The project already has `AnalyticsBridgeService` and `LiveConfigService` (ConfigService), which map onto Roblox's recommended Experiments and Configs workflow.

### Gaps
- Roblox publishes no official "seconds to first reward" target. The <60 s and 61-180 s numbers are bounce-signal windows, not explicit FTUE targets.
- The AnalyticsService funnel API page was not fetched in this pass; check `LogOnboardingFunnelStepEvent` / `LogFunnelStepEvent` on the Creator Hub.
- No primary-source, quantified FTUE A/B results on Roblox were found.

## 4. Return hooks: daily rewards, notifications, invites and referrals, party, events, offline progress

### Takeaway
Roblox now explicitly rewards return days (D2-7, D8-28) and intentional co-play days, so return hooks map directly onto ranking.

The main official tools:

- **Experience Notifications:** 13+ only, opt-in, at most 1 per user per experience per day, and must be personalized and actionable, with no false urgency.
- **Friend Referral / Friend Invite Reward System:** `ReferredByPlayerId` in join data, rewards for both inviter and invitee.
- **Experience Events:** users can opt in to be notified.
- **Join launch data:** routes a returning player to the right place.

### Cited Findings
- **Notification eligibility and limits:**
  - Recipients must be opted-in users age 13+. Opted-in users under 13 get only experience updates, not personalized notifications.
  - The game needs 100+ visits and must not be under moderation.
  - Limit: one notification per user per experience per day, plus an aggregate daily limit across all experiences.
  - Delivery is not guaranteed, and a spam-prevention system scales reach with user engagement.

  — [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Notification limit history.** The cap was relaxed from the older "1 notification per 3 days" (2024); over-limit sends return a 429 error. — [DevForum: Updates to Notification Rate Limits](https://devforum.roblox.com/t/updates-to-notification-rate-limits/3007106); [Open Cloud: Experience Notifications](https://create.roblox.com/docs/cloud/open-cloud/experience-notifications)
- **Opt-in prompt:**
  - `ExperienceNotificationService:PromptOptIn()` uses standard prompt text that can't be customized.
  - It is not shown to under-13s, to users already opted in, or to users who saw it in the last 30 days.
  - Call `CanPromptOptInAsync()` in a pcall first.
  - Do not require notifications to be enabled in order to play or progress.

  — [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Notification content and tracking:**
  - Templates are at most 99 characters with parameters such as `{userId-friend}`.
  - `launchData` (≤200 bytes) is readable via `Player:GetJoinData()`.
  - The dashboard shows opted-in users, impressions, clicks, CTR, turn-off rate and dismiss rate.
  - Good examples: "two races from completing a weekly challenge", and "a friend beat your record, take revenge".
  - Prohibited: disguised ads, false time pressure, bait-and-switch rewards, and tricking users into purchases.

  — [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **Notifications in Roblox's discovery guidance.** The Discovery page lists notifications as a way to deliver milestones, high scores and friend activity and to "resurrect lapsed users", but does not say they affect RFY ranking. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Experience Events.** Keep events current; users can opt in to be notified. Creators can add "up to 5 thumbnails" and a primary event type. There is no stated direct ranking effect. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **Friend Referral System:**
  - Players share referral links from invite prompts or the default invite menu.
  - Developers can reward both inviter and invitee.
  - The inviter's ID arrives as `ReferredByPlayerId` in `GetJoinData()`.
  - An Invite Friends pop-up and a Friend Referral Rewards banner are part of the system.

  — [Creator Hub: Friend Invite Reward System](https://create.roblox.com/docs/production/promotion/referral-system); [DevForum: Friend Referral System announcement](https://devforum.roblox.com/t/announcing-the-new-friend-referral-system-for-your-experiences/3623795)
- **Referral implementation.** Referral systems should use `SocialService:PromptGameInvite`. `GetFriendsOnline` now returns only friends whose online status the creator can view. — [DevForum: Upcoming changes to GetFriendsOnline](https://devforum.roblox.com/t/upcoming-changes-to-the-getfriendsonline-api/3632813)
- **Co-play definition.** Intentional co-play is counted from joins, invites and private servers. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- **(older) Invite spam.** Developers criticized "invite N friends to get X" spam after the original 2019 SocialService invites; a reward for each invite sent is not a real referral program. — [DevForum: SocialService Game Invites are Live (2019)](https://devforum.roblox.com/t/socialservice-game-invites-are-live/246554/73)

### Inferences
- **Daily return loop for Reel It In.** Combine three things:
  - A daily login reward or streak (`DailyRewardService` exists). Make it forgiving: no streak loss shaming, with catch-up.
  - Offline earnings, already built: 25% for 2 h.
  - Three daily quests, already built.

  Then add one personalized notification per day, for example "Your pond earned 12.4k gold while you were away", "A Storm is active, Storm-Charged mutations are up", or "Friend X beat your heaviest catch". Pass launchData so the player spawns at their pond or the relevant fishing zone.
- **Opt-in prompt timing.** Prompt for notifications after a positive moment, such as the first pond placement or claiming a daily reward, never at spawn. The 30-day re-prompt cooldown makes the first ask precious.
- **Referrals.** Wire the Friend Referral System so both players get a non-Robux reward, such as premium bait or a cosmetic, when the invitee reaches a milestone (for example, their first catch). Rewarding real engagement rather than invites sent avoids spam and earns co-play-day signal.
- **Party and co-play features.** The CLAUDE.md best-practices list mentions the Party API (`Player.PartyId`, SocialService) replacing TeleportPartyAsync. A party fishing bonus or "fishing together" buff fits the co-play signal.

### Gaps
- No published Roblox data on notification CTR or lift in return rate.
- No official quantitative data on daily-reward or streak effectiveness on Roblox.
- Experience Events ("Highlights") docs and Party API docs were not fetched in this pass.
- No primary source confirms whether Experience Events or notifications feed RFY signals directly. They feed play days and co-play days indirectly.

## 5. Monetization policy and best practice: paid random items, passes vs products, subscriptions, pricing, rewarded ads, pay-to-win, under-13s

### Takeaway
Any random outcome bought directly or indirectly with Robux is a "paid random item":

- Exact numeric odds summing to 100% must be shown before purchase, including for gacha bought with Robux-purchased currency.
- Luck or pity modifiers must be explained numerically, and the displayed odds must update live.
- `PolicyService:GetPolicyInfoForPlayerAsync()` must gate the item for restricted users.

Rewarded video ads (Nov 2025, expanded Feb 2026) are for 13+ users only and cannot grant Robux. Roblox Plus ($4.99/mo, Apr 2026) pays creators when players subscribe in their game. In-experience subscriptions reportedly lift overall spend about 7%. Monetization itself is a ranking signal (spend days, Robux per user), but only after retention is fixed.

### Cited Findings
- **Paid random items, definition.** Random outcomes bought directly or indirectly with Robux, including through paid in-game currency. This covers capsule (eggs, chests, wheels), enhancement (random-duration potions, chance-based upgrades), combination, and probability-modifier items (luck boosts, pity systems, rate-ups). Random rewards from non-paid actions need no odds disclosure. — [Creator Hub: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Odds disclosure:**
  - Show all outcomes with numeric percentage odds summing to exactly 100%; long decimals may be rounded with a disclaimer.
  - Large lists can go in a popup, but its trigger must be labelled with a word such as "Info" or "Details". A bare (i) icon is not sufficient.
  - Items that share the same odds can use one header line: "Odds for each item listed below: X%".
  - If an outcome can be obtained only once, update the remaining odds per user.
  - Disclose before the paid currency is spent.
  - Odds-boosting items must be explained numerically before purchase, and the displayed odds must update dynamically while the boost is active.

  — [Creator Hub: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **PolicyService.** If `ArePaidRandomItemsRestricted` is true, the user must not use paid random generators, whether bought with Robux or with Robux-bought currency. The creator must do one of the following:
  - offer an earnable free path;
  - offer outcomes in a disclosed, non-random order;
  - sell specific outcomes directly at expected value;
  - hide the item;
  - block the purchase with an error;
  - remove the user from the area.

  If `IsPaidItemTradingAllowed` is false, the user must not trade paid random outcomes or other paid items. The page cites "regulations in various countries" without listing them, and states no age rule or penalties. — [Creator Hub: Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)
- **Monetization as a ranking signal.** Spend days per user and Robux spent per user are "Important" RFY signals. Roblox advises improving monetization once retention is strong. — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery); [Discovery FAQ](https://create.roblox.com/docs/discovery-faq)
- **Rewarded video ads:**
  - Announced 11 Nov 2025 and updated 18 Feb 2026.
  - Eligibility: a public experience with more than 2,000 unique monthly visitors, an ID-verified creator with 2SV, a completed Maturity & Compliance Questionnaire, and no free-form user creation (games using AI Interaction became eligible in Feb 2026).
  - Creators may be 13+. Users under 13 are not ad-eligible, so use `GetAdAvailabilityNowAsync` to show the ad offer only when an ad is available.
  - Rewards are granted through a developer product, and "you cannot reward users with Robux".
  - A toggle can reduce ads for likely payers.

  — [DevForum: Rewarded Video ads available to all ads-eligible creators](https://devforum.roblox.com/t/rewarded-video-ads-are-now-available-to-all-ads-eligible-creators/4063278)
- **(older, Aug 2025) Rewarded video projection.** Rewarded video was projected at up to about 3% of creator earnings early on. Over 100 experiences used it, and users spent more time and money after engaging with a reward (no figures given). — [DevForum: More Creators Can Now Use Rewarded Video Ads](https://devforum.roblox.com/t/more-creators-can-now-use-rewarded-video-ads/3838678); [DevForum: Ads for Creators RDC recap](https://devforum.roblox.com/t/ads-for-creators-rdc-recap-and-what%E2%80%99s-next/3929106)
- **(older) Subscriptions.** Developers who added in-experience subscriptions saw about a 7% average increase in overall in-experience spend. — [DevForum: Increased Payouts for Subscriptions Within Experiences](https://devforum.roblox.com/t/increased-payouts-for-subscriptions-within-experiences/2963619)
- **Roblox Plus.** A $4.99/mo subscription launched 30 Apr 2026; creators earn for each player who subscribes to Plus within their game. — [DevForum: Introducing Roblox Plus](https://devforum.roblox.com/t/introducing-roblox-plus/4567894/1)
- **Price optimization.** It tests price points on subsets of users for passes and developer products and has been folded into "managed pricing". No public revenue results were found. — [Creator Hub: Monetization](https://create.roblox.com/docs/production/monetization)
- **Revenue share.** Creators generally earn 70% of Robux sales in their game, 30% of Marketplace sales, and up to 90% of real-money sales. — [Creator Hub: Monetize](https://create.roblox.com/docs/monetize)

### Inferences
- **Paid random items in Reel It In.**
  - The Rod Gacha (25k gold) and crates are bought with earned gold, so they fall outside the paid-random-items rules. They become regulated if gold or pulls are ever sold for Robux, or if a Robux luck boost affects them.
  - Odds and pity are already published in the shop, which is good practice. If Robux is ever involved:
    - list every outcome's percentage (summing to 100%) behind a button labelled "Odds" or "Info";
    - show live odds while a luck potion is active;
    - gate the pull with `ArePaidRandomItemsRestricted`;
    - block trading for `IsPaidItemTradingAllowed = false` users.
  - The paid-random-item policy also covers paid luck boosts and pity systems.
- **Product mix.** Favour permanent, non-random gamepasses (for example, an extra pond slot, auto-sell, or 2x offline earnings cap). Add cheap consumable dev products (bait packs, a luck potion with disclosed effect) for frequent small spend days, and possibly a subscription (a monthly cosmetic plus daily bait). Rewarded video, for 13+ users only, could double offline earnings or give a free bait, granted via a developer product.

### Gaps
- No official Roblox document found that explicitly bans "pay-to-win". Roblox's guidance on fairness is indirect: Kids/Select review, Community Standards, and the prohibited notification tactics.
- No official price-optimization lift figures.
- Gamepass vs developer-product best-practice numbers were not found from primary sources.

## 6. Roblox rules for young audiences and against manipulative design (age gates, maturity labels, loot boxes, dark patterns)

### Takeaway
Since 2026, Roblox gates which games under-16s can see:

- Roblox Kids (5-8) sees Minimal/Mild content maturity only.
- Roblox Select (9-15) sees up to Moderate.
- A game must pass an evaluation: a trial with age-checked 16+ users, then 100 unique plays by "highly engaged" age-checked users within 60 days, plus a safety review.
- The creator must be age-checked and ID-verified, with 2SV, and either a refundable fee or a Roblox Plus/Premium subscription of 2+ months.

Explicit monetization dark-pattern bans are thin. The clearest official prohibitions are in the notifications policy (no false urgency, bait-and-switch, disguised ads or tricking users into purchases), the paid-random-item odds and PolicyService rules, no rewarded ads or personalized notifications for under-13s, and a reported 2026 rule excluding "reward-driven media feeds" from Kids/Select. External scrutiny of Roblox monetization grew sharply in 2025-2026.

### Cited Findings
- **Kids and Select:**
  - Kids (5-8) allows Minimal and Mild maturity labels; Select (9-15) allows Minimal, Mild and Moderate; Restricted content is 18+ only.
  - Creator requirements: age-checked, verified (facial age estimation if under 18, government ID if 18+), and 2SV.
  - Plus either a one-time refundable per-game fee or an active Roblox Plus or Premium subscription of 2+ consecutive months.
  - Evaluation: a trial phase open only to age-checked users 16+; hourly analysis of "highly engaged" players (account tenure, playtime, and a minimum purchase anywhere on Roblox in the last 60 days); and a safety review.
  - Threshold: "100 unique plays by highly engaged age-checked users" within 60 days. Free-to-play games qualify.
  - An optional expedited review costs a refundable "50,000 Robux per game".

  — [Creator Hub: Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)
- **Launch and alternate path.** Age-based accounts were announced in April 2026. A refundable 1,000 Robux per-game fee became an alternative path from 19 May 2026. A secondary source gives the global launch as 16 June 2026, and an earlier AMA cited 500 plays, so the thresholds may have changed. — [Roblox Newsroom: Roblox Kids and Select accounts (Apr 2026)](https://about.roblox.com/newsroom/2026/04/introducing-roblox-kids-and-select-accounts); [DevForum: Alternate Publishing Requirements](https://devforum.roblox.com/t/alternate-publishing-requirements-for-roblox-kids-and-select/4630944/1); [bloxguidesgg (secondary)](https://bloxguidesgg.com/blog/roblox-kids-select-accounts-global-launch-june-16-2026)
- **Reward-driven media feeds (secondary source).** Games combining a media feed, autoplay or infinite scroll, and rewards for continued viewing are reportedly no longer allowed in Kids/Select unless the mechanic is redesigned. Not verified on an official page. — [Blox News (secondary)](https://bloxnetwork.org/news/article/roblox-introduces-new-restrictions-on-reward-driven-media-feeds)
- **Under-13 limits:** no personalized notifications and no opt-in prompt for under-13s ([Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)); no rewarded ads for under-13 users ([DevForum: Rewarded Video](https://devforum.roblox.com/t/rewarded-video-ads-are-now-available-to-all-ads-eligible-creators/4063278)).
- **Prohibited notification tactics:** disguised ads, false time pressure, bait-and-switch rewards, tricking users into purchases, and making notifications required to progress. — [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- **External scrutiny:**
  - A University of Sydney study (May 2026) found deceptive or misleading purchases in 14 of 15 Roblox games, including countdown timers, limited-time offers, misleading pricing and pay-to-progress features. — [University of Sydney (May 2026)](https://www.sydney.edu.au/news-opinion/news/2026/05/17/inside-the-pay-to-play-world-of-roblox-targeting-children-.html)
  - An academic crawl found deceptive monetization in 59 of 82 worlds (71.9%). — [Eiger et al., ConPro 2025](https://ieee-security.org/TC/SPW2025/ConPro/papers/eiger-conpro25.pdf)
  - SOUPS 2025 interviews report that developers knowingly deploy predatory designs. — [Song et al., SOUPS 2025](https://www.usenix.org/system/files/soups2025-song.pdf)
  - Fairplay and NCOSE asked the FTC to investigate Roblox (20 May 2026). — [Fairplay/NCOSE FTC request (May 2026)](https://fairplayforkids.org/wp-content/uploads/2026/05/Fairplay-and-NCOSE_Request-for-FTC-Investigation-of-Roblox_05.20.26.pdf)
  - Roblox monetization was the subject of US Senate Judiciary testimony on 17 Nov 2026. — [Senate Judiciary testimony 17 Nov 2026](https://www.judiciary.senate.gov/imo/media/doc/7ee48461-d814-439c-b127-18439c1095b1/2026-11-17-PM_Testimony_James_ed7bc575-5003-475f-b4bf-6b9a58f4204b.pdf)
- **Third-party audit claims (unverified blog, Jan-Feb 2026).** An audit of the top 50 games claims no built-in odds-disclosure tools, no mandatory age gating for randomized purchases, and no platform spending caps for under-13s. — [gowavesapp audit](https://gowavesapp.com/most-popular-roblox-games-for-exploitative-design/)

### Inferences
- **Reaching the 9-15 audience.** A fishing/creature-collecting pond tycoon is squarely in the 9-15 Select audience, and likely Kids too. Reaching it requires:
  - a Minimal/Mild maturity questionnaire result;
  - an age-checked, verified creator with 2SV, plus the fee or subscription;
  - passing the 100-highly-engaged-plays evaluation.

  Plan launch marketing (ads, social media) to drive age-checked 16+ engaged players during the trial phase.
- **Ethical-design checklist (combining official rules and research red flags):**
  - Disclosed odds and pity on every random purchase, even gold-based (already done).
  - No fake countdowns. Weather events must be real and time-boxed, not used for selling.
  - No "limited-time" offers that recur constantly.
  - No obscured prices.
  - Paid items clearly labelled.
  - No notification required to progress.
  - Under-13 users get no rewarded ads or personalized pushes.
  - The free path is complete.

  These match the project's existing Experience Designer rules and reduce regulatory risk while external scrutiny is high.

### Gaps
- No official, consolidated Roblox "monetization standards" page banning specific dark patterns was found. The Community Standards and Advertising Standards pages were not fetched in this pass.
- Content maturity questionnaire details and how monetization answers affect the label were not researched.
- Whether paid random items are age-restricted (not just region-restricted) via PolicyService is not stated in official docs.
