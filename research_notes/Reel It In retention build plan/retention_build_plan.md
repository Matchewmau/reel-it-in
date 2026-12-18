# Reel It In: retention research and build plan (2026-12-18)

Scope: research and planning only. No file in `src/` or `tools/` was changed. Code facts were read at `main` @ `926a59c` (grep/read this session). "VERIFIED" = read in code or on a fetched primary page this session; "SUSPECTED" = inference, community-sourced or unconfirmed. Web pages were fetched 2026-12-18 unless a date is given; most Creator Hub pages carry no revision date.

"More addictive" is read here as: more reasons to come back (D1, D2-7, D8-28), longer sessions that still feel good, more co-play and sharing. Every proposal is checked against the project rules (free experience complete, no fake urgency, paid items separated, odds plus pity on randomized purchases, nothing Robux-bought touching odds) and against Roblox policy and the ICO Children's Code. Anything that crosses a line is in section 3, not in the build list.

---

## 1. Findings

### 1.1 What Roblox's ranking rewards in 2026, and which APIs feed it

#### Takeaway
Recommended For You ranks on per-user averages: play-through rate, first-play bounce (<60 s and 61-180 s), play days per user over Day 1 / Days 2-7 / Days 8-28, and playtime capped at 60 min per user per day (all "most important"). Intentional co-play days, qualified sessions, spend days and Robux per user are "important". Invites count toward co-play days. Favorites and notifications are **not** listed as ranking signals; they work only indirectly, through return days.

#### Cited Findings
- "Most important": play-through rate, first-play bounce (<60 s and 61-180 s), play days per user over Day 1, Days 2-7 and Days 8-28, playtime per user "capped at 60 minutes per user, per game, per day". "Important": intentional co-play days, qualified play sessions, spend days, Robux spent. Signals are per-user averages ("focused on per user engagement, not total engagement") — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery) (fetched 2026-12-18)
- Intentional co-play days: unique days users return to play with friends, "including co-play days through join, invites, or private servers" — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- The Discovery page does not mention favorites or parties. Notifications "can help resurrect lapsed users" but are not a ranking signal. Experience Events tell users about upcoming events (up to 5 thumbnails) and are not a ranking signal. A custom thumbnail is required for homepage impressions. Titles implying monetary rewards, mismatched metadata and near-duplicate games are deprioritized — [Creator Hub: Discovery](https://create.roblox.com/docs/discovery)
- The 15 June 2026 RFY rebuild moved retention to the 28-day window — [DevForum: RFY algorithm improvements](https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575) (as cited in `reports/Reel It In improvement plan.md`; not re-fetched)
- Roblox retention guide: D1 = clear core loop and a short FTUE ("Avoid a complex or time consuming FTUE"); D7 = clear short- and long-term goals and content variety; D30 = "smaller updates on the existing mechanics every 2-4 weeks, and bigger updates of new features every 2-3 months" plus social mechanics (trading, parties, guilds, PvP, tournaments, leaderboards) — [Creator Hub: Retention](https://create.roblox.com/docs/production/analytics/retention)

**Platform APIs (VERIFIED on the reference pages unless noted):**
- `SocialService:PromptGameInvite(player, experienceInviteOptions)`; `CanSendGameInviteAsync(player, recipientId?)` (the sample pcalls it and prompts only when true); `GameInvitePromptClosed(player, recipientIds)`; `GetPlayersByPartyId(partyId)`; `PromptLinkSharingAsync(player, options)` with `LinkSharingOptions` (`ExpirationSeconds`, `PreviewTitle`, `PreviewDescription`, `LaunchData`); `PromptPhoneBook` and `PromptLinkSharing` are deprecated — [SocialService](https://create.roblox.com/docs/reference/engine/classes/SocialService)
- `ExperienceInviteOptions` has `InviteMessageId`, `InviteUser`, `LaunchData`, `PromptMessage` (strings / number). The page gives no descriptions or length limits — [ExperienceInviteOptions](https://create.roblox.com/docs/reference/engine/classes/ExperienceInviteOptions)
- `AvatarEditorService:PromptSetFavorite(itemId, itemType, shouldFavorite)`, `PromptSetFavoriteCompleted(result)`, `GetFavoriteAsync` — [AvatarEditorService](https://create.roblox.com/docs/reference/engine/classes/AvatarEditorService). Using it for the experience itself is a **community** practice (PlaceId + `Enum.AvatarItemType.Asset`), not documented by Roblox; one thread passes a UniverseId instead. One developer reported 109 favorites from 713 visits with the prompt (anecdote, Jan 2024). Players complain about games that re-prompt "until you finally accept"; there is no way to read favorite status without inventory-read access — [DevForum thread (Nov 2023-Jan 2024)](https://devforum.roblox.com/t/is-there-any-way-to-prompt-a-player-to-favorite-the-game/2717433); [DevForum: Hiding PromptSetFavorite](https://devforum.roblox.com/t/hiding-promptsetfavorite/3900847); [DevForum: favorite status feature request](https://devforum.roblox.com/t/allow-us-to-check-favorite-status-without-requesting-inventory-read-access/3788626). An official in-game "like" prompt is only a feature request (14 Mar 2026; Roblox lists in-experience ratings as "considering") — [DevForum feature request](https://devforum.roblox.com/t/in-game-prompts-to-ask-a-user-to-like-your-game-and-ability-to-check-if-users-vote-status/4524009)
- `CaptureService`: `TakeScreenshotCaptureAsync`, `StartVideoCaptureAsync` / `StopVideoCapture`, `PromptSaveCapturesToGallery`, `PromptShareCapture(captureContent, launchData, onAccepted, onDenied)`, upload APIs. The page says nothing about recipients, `launchData` behaviour or age limits — [CaptureService](https://create.roblox.com/docs/reference/engine/classes/CaptureService)
- Roblox Moments (5 Sep 2025, updated 14 Jul 2026): a short-form feed built on captures; creators can "customize prompts for these captures" to celebrate in-game events and achievements; Moments is for users "aged 13 or older at launch" and carries a Moderate label; users tap "Join" to enter the highlighted experience; developers and players can turn captures off. Roblox said players recorded 240M+ videos since video captures launched (July 2025) — [DevForum: Roblox Moments](https://devforum.roblox.com/t/roblox-moments-a-new-era-of-user-generated-discovery-for-experiences-and-gameplay-is-here/3919813); [TechCrunch, 5 Sep 2025](https://techcrunch.com/2025/09/05/roblox-announces-short-form-video-feed-for-gameplay-clips-new-ai-tools-for-creators-and-more)
- Experience Notifications: personalized notifications only to opted-in users 13+ (under-13s get only "experience updates"); 100+ visits; "one notification per day from a given experience"; the opt-in modal is not shown to under-13s, users already opted in, or users who saw it in the last 30 days; good copy is personalized ("You're 2 races away from completing the weekly challenge!"); prohibited: disguised ads, false time pressure, bait-and-switch, tricks into purchases; "Games should not require users to turn on notifications in order to participate or advance"; launchData ≤ 200 bytes; reach grows with engagement — [Creator Hub: Experience Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)
- Party: groups of up to 6 connections; joining via Party puts all accepted members in one server; Party invites are separate from SocialService invites; the Party API does not work in Studio playtests — [Roblox newsroom, Dec 2024](https://about.roblox.com/newsroom/2024/12/join-the-party-on-roblox); [DevForum: Party Is Here](https://devforum.roblox.com/t/party-is-here-unlock-a-new-level-of-engagement/3282068); [Party FAQ](https://en.help.roblox.com/hc/tr/articles/32461054421012-Party-FAQ)
- `Player.Presence` + pre-roll ads: Roblox's own best-practices index lists "Player.Presence and pre-roll ads (wait for players to load)" as replacing "Starting rounds, timers, or tutorials on Players.PlayerAdded" (CLAUDE.md tool listing of `get_best_practices`); the audit found 0 uses in `src` (PERF-15) — [Roblox: Player](https://create.roblox.com/docs/reference/engine/classes/Player.md) (as cited in the audit)

#### What the codebase already has (VERIFIED)
- `SocialController.PromptInvite()` wraps `PromptGameInvite` and has **no caller** (`src/client/Controllers/SocialController.luau:438-445`). No `PromptSetFavorite`, no `CaptureService`, no `Presence` anywhere in `src` (grep).
- Notifications: opt-in card gated by `CanPromptOptInAsync`, PondVault sender built, `FriendRecord` payload with no trigger, `SendEnabled = false`, both `messageId = ""` (`src/shared/Config/Social.luau:106-151`).
- Launch routes: only `rii1:pond` and `rii1:zone:<Biome>` (`Social.ParseLaunchData`).
- Party bonus, ride-along Luck, storm summon, referral on the invitee's first catch all exist (`Social.Bonus`, `RideAlong`, `StormSummon`, `Referral`).
- Funnel step 1 `Joined` already exists (`AnalyticsBridgeService.luau:63-64`). No weekly quests (grep `Weekly` in `Quests.luau` / `QuestService.luau`: none).

#### Inferences
- The cheapest ranking lever in this codebase is co-play: the server is 6 seats, Party caps at 6, the party bonus exists, and invites count toward co-play days, yet nothing ever opens the invite prompt.
- Favorites and captures are not ranking signals, but they feed return days (favorites list) and new-user discovery (Moments "Join"). Both must be offered once, on a positive moment, behind a player tap.

#### Gaps
- No primary page documents `ExperienceInviteOptions` field semantics or limits (PromptMessage length, InviteMessageId setup), or whether `PromptShareCapture`'s `launchData` reaches the joiner's `GetJoinData()`.
- No Roblox statement on whether rewarding favorites/likes is allowed; treated as off-limits (section 3).
- The exact `Player.Presence` enum and event names were not fetched; the implementer must call `get_best_practices(query: "Presence")` first.

### 1.2 What the 2025-2026 hits use for return, session length and co-play

#### Takeaway
The hits stack four things on an idle plot: (1) short real timers and server-wide events that make "now" special and give a reason to stay or come back (Grow a Garden's restocks and weather, Fisch's random server events, Fish It's admin events); (2) a weekly update beat; (3) long quest chains toward a top item (Fish It's Deep Sea → Element quests) and a free-plus-paid season pass (Grow a Garden); (4) visible social spectacle and co-op rituals (Steal a Brainrot meteor rituals, PS99 ride-along cutscenes). The failures are pay-to-win odds, permanently unobtainable exclusives, and trading exploits.

#### Cited Findings
- **Grow a Garden** season pass: 50 tiers, XP only from quests that "automatically reset every 24 hours" (400 XP each), free and premium tracks with "nearly identical rewards", premium 749 R$ with mutated pets and Exotic packs, Pass Points spent in a pass store; tier and whole-pass skips sold for Robux — [Beebom, updated 2 Nov 2025](https://beebom.com/grow-a-garden-season-pass-guide); Season 2 ran 1 Nov-6 Dec 2025, skips 49 R$ per tier / 1,699 R$ whole season (aggregator, SUSPECTED) — [Sportskeeda](https://www.sportskeeda.com/roblox-news/grow-garden-season-1-pass-all-tier-rewards-premium-price)
- Grow a Garden: 5-minute seed restocks, weekly Saturday updates, admin weather with stacked mutations, CCU records on update days — `research_notes/Reel It In improvement plan/roblox_hit_games.md` §2-3 (sources: [Sportskeeda](https://www.sportskeeda.com/roblox-news/when-next-grow-garden-update), [PocketGamer.biz](https://www.pocketgamer.biz/robloxs-grow-a-garden-hits-industry-record-213m-concurrent-users-surpassing-pubg-fortnite-and-more))
- **Fish It** long goals are multi-step quests: the Deep Sea Quest (e.g. 300 Rare/Epic fish in one area, 3 Mythics at a landmark) unlocks the Ghostfinn rod, and the Element Quest needs the Ghostfinn, a Secret catch in two named areas and three "Transcended Stones" made from Secret fish; sources disagree on locations and steps (2025 guides) — [Sportskeeda: Element Rod quest](https://www.sportskeeda.com/roblox-news/fish-it-element-rod-quest-guide); [Op.gg rods](https://op.gg/roblox/wiki/fish-it/rods); [Fandomwire, Dec 2025](https://fandomwire.com/roblox-fish-it-rod-tier-list-december-2025/)
- **Fisch** server events (e.g. Megalodon) start at random in any server "like weather events" and end for the server when one player catches the target; developer "admin" events are scheduled separately. Fish It's admin-event schedule is published only through community sites drawing on the developers' Discord (SUSPECTED) — [Pro Game Guides: Fisch Megalodon](https://progameguides.com/roblox/fisch-megalodon-event-guide/); [Pocket Tactics: Fisch seasons and weather](https://www.pockettactics.com/fisch-seasons); [Of Zen and Computing: Fish It admin times, Jun 2026](https://www.ofzenandcomputing.com/fish-it-admin-abuse-times)
- **Steal a Brainrot** co-op ritual: three players holding the same unit summon a meteor shower; **PS99** Gargantuan hatches run a server cutscene that up to four others ride along in — [Beebom, 31 Dec 2025](https://beebom.com/robloxs-steal-a-brainrot-delivered-a-2025-masterclass-in-player-engagement-and-gave-uefn-a-second-wind/); [RoWatcher: PS99](https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine)
- Failures: Fisch backlash over selling fixes to friction ([Ginx](https://www.ginx.tv/en/?p=71565)); PS99 power creep and permanently unobtainable exclusives ([RoWatcher](https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine)); Grow a Garden disabled gifting/trading after a dupe exploit ([Sportskeeda](https://www.sportskeeda.com/roblox-news/why-pet-gifting-disabled-grow-garden)); "the unlocks are the loop" so players leave at the cap ([RoWatcher](https://rowatcher.com/news/progression-systems-are-not-retention-roblox-devs-confuse-these))
- Bee Swarm Simulator's longevity is credited to steady, non-aggressive updates and odds transparency (2026 QoL update shows every bee's odds) — [RoWatcher](https://rowatcher.com/news/the-simulation-takeover-why-casual-sims-rule-roblox-in-2026); [Of Zen and Computing](https://www.ofzenandcomputing.com/bee-swarm-simulator-new-quality-of-life-update/)

#### Original-safe adaptations (no names, art or content copied)
| Hit mechanic | Generic pattern | Reel It In form (original) |
| :--- | :--- | :--- |
| Fisch/Fish It random server events | timed, forecast, zone-local event everyone can join | "Shoal Run": a shoal surfaces in one zone; faster bites + a shared server catch goal (no odds change) |
| GaG season pass (free track) | daily/weekly quests fill a reward track | "Angler's Logbook": free-only 4-week track fed by dailies + 5 weekly goals |
| Fish It quest chains | multi-step chain toward a prestige item | "Expeditions": one 5-step chain per water ending in a title, a pond decoration and Secret bad-luck protection |
| SAB rituals, PS99 ride-along | co-op trigger, shared spectacle | already built (storm summon, ride-along); add invite + share hooks at those moments |
| Prestige challenges (Trimps, Cookie Clicker) | opt-in rule-changing run | "Challenge Tides" after Tide 3, paying status only |

Names to avoid (already used elsewhere): Megalodon/Admin Abuse/Ghostfinn/Element/Transcended (Fish It/Fisch); Garden/Ascension/Season Pass branding of GaG; "Shark Hunt". "Shoal Run", "Angler's Logbook", "Expedition", "Challenge Tide" were **not** searched for conflicts (gap).

#### Gaps
- No per-game D1/D7/D30 data exists for any hit; all mechanics are pattern evidence, not measured effects.
- Fisch/Fish It guide pages conflict and two could not be fetched (Sportskeeda 405); event cadences are community-reported.

### 1.3 First session: time to first reward, progressive disclosure, guided goals

#### Takeaway
Roblox wants the fun shown "within minutes", low early thresholds, generous starter resources, short/mid/long goals visible in the world or UI, and onboarding that ends on "an intentionally designed moment of joy", measured by a funnel. Reel It In meets most of it, but shows all 7 dock tiles at second one, teaches a 25M gacha in guide step 6, teaches bait-for-the-water only by a refused cast, and has a 20-50 min window with nothing affordable.

#### Cited Findings
- "Keeping thresholds low for a player's early levels allows them to level up quickly"; free items and soft currency "allows players to engage with your systems early"; short/mid/long goals (skill trees, season passes, quests, collections) shown in visible places; end on "an intentionally designed moment of joy"; Day 1 retention "is gauged by the amount of players who make it through the FTUE"; A/B test tutorial steps with Experiments — [Creator Hub: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Audit findings UX-3 (all 7 tiles, `TAB_ORDER` built unconditionally, `HUDController.luau:1970, 3778-3800`), UX-9 (guide step `FirstWish` teaches a 25M pull, `Quests.luau`), UX-10 (bait-biome rule learned by refusal), ECO-6 (at 30 min the next item costs 40-48 min of income), UX-11 (four names for one vendor), PERF-15 (no Presence gate) — `reports/Reel It In full game audit.md` (VERIFIED there and re-checked: `TAB_ORDER` at `HUDController.luau:1970`; `FirstWish` in `Quests.luau`)
- GameAnalytics 2025: median daily playtime 16.8 min (P75 34.6); retention rises with session length (19-24 min cohort median D1/D7/D30 11.46/1.61/0.46%) — [GameAnalytics 2025 Roblox Report](https://www.gameanalytics.com/reports/2025-roblox-report) (via the improvement plan; not re-fetched)

#### Inferences
- The guide should end on the welcome pull as a celebration (moment of joy), not teach the pull as a repeatable action.
- A "welcome back" summary on return is the D2-7 equivalent of the FTUE: one screen that says what happened and what to do now.

### 1.4 Long-term loops for when content runs out

#### Takeaway
Roblox's own D30 advice is regular small updates plus social mechanics; Roblox describes season passes as "quest-based content systems that repeat at regular cadences each month" running "a week to a month". The safe long loops for this game are a free weekly/monthly goal track, long quest chains with bad-luck protection for the rarest fish, rule-changing prestige challenges, and forecast server events. Trading is the riskiest loop and stays off.

#### Cited Findings
- Season passes: "quest-based content systems that repeat at regular cadences each month"; seasons usually run a week to a month; players "complete quests to earn season XP"; a subscription can unlock a premium track — [Creator Hub: Subscription design](https://create.roblox.com/docs/production/game-design/subscription-design)
- Subscriptions may not require "additional tasks" to access paid benefits, with battle passes exempt — [Creator Hub: Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions) (via search snippet; also `design_ux_and_policy.md` §3)
- Trading: `IsPaidItemTradingAllowed` (from `GetPolicyInfoForPlayerAsync`) says whether a player may trade items bought with in-experience currency or Robux; paid random outcomes may not be traded for value; whether earned-plus-purchasable currencies fall under it is unresolved on the DevForum — [Creator Hub: Virtual items](https://create.roblox.com/docs/production/monetization/virtual-items); [Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items); [DevForum: IsPaidItemTradingAllowed clarifications](https://devforum.roblox.com/t/seeking-clarifications-for-ispaiditemtradingallowed/3623462)
- Prestige research already in the repo: rule-changing challenge runs keep resets "fresher" (Pecorella), challenge tides should pay "a unique title and pond cosmetic, never power" — `reports/Volcanic vents and prestige shop.md`
- Audit P2-3: nothing new after Tide 3, Gold ladder ends ~14 h, pull spam from hour 6, Secret Keeper median 25-28 h and paid less than the Bestiary (ECO-2, ECO-5, ECO-14) — `reports/Reel It In full game audit.md`
- ICO Children's Code standard 13: no nudges toward giving up data or privacy; pro-wellbeing nudges such as break-taking are encouraged. The 2018 draft named "reward loops ... (such as likes and streaks)" as engagement nudges; whether the final code keeps that example is unconfirmed (the ICO page returned 403 to the fetch) — [ICO standard 13](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/13-nudge-techniques/); [IAPP on the draft](https://iapp.org/news/a/ico-bans-use-of-nudge-techniques-in-new-draft-guidelines/)
- Self-determination research: "want to" play (autonomy, competence, relatedness) predicts harmonious passion; "have to" play predicts tension — [Przybylski et al. 2009](https://repository.essex.ac.uk/1605/) (via the improvement plan)

#### Inferences
- A free-only track avoids every paid-random-item and "pay to keep up" question; a Robux premium track would include bait (an odds modifier), so it is in "do not build".
- Missed time must never cost progress: tracks accumulate within a season, nothing resets for absence, and season cosmetics come back in later seasons.

---

## 2. Build list (prioritized)

Ranking: expected effect on the 2026 ranking signals per unit of work, in this codebase. The **smallest high-impact set is F1 + F2 + F3** (co-play and favorites, the bounce window, and D2-28 play days). F4-F6 add session length and the long tail. All rewards are Gold (income-scaled), Common-Rare bait, titles or cosmetics; nothing grants Luck, odds or Robux value, and nothing is sold.

**Prerequisites from the concurrent fix work** (must be merged first): CLI-1 stuck line (`ResetLine` on a failed cancel), ECO-1 separate live-mutation cap, ECO-9 referral gate, P1-1 "guided player" sim archetype (every economy check below runs against it), UX-6 `UpdateSchedule.enabled = false` by default.

### Step 0 (integrator, one small PR before the groups start): shared-file stubs

These files are touched by several features. One person lands all of these first, with neutral defaults, so the three groups never edit them:
- `src/shared/Net.luau`: Functions `SocialAction(kind, result, context?)`, `ChooseChallengeTide(ruleId)`, `AbandonChallengeTide()`; nothing else (Logbook, Expeditions and Shoal state ride on the snapshot and Workspace attributes).
- `src/shared/Types.luau`: `PromptState { favoriteAskedAt, favoriteResult, shareCount }`, `LogbookState { season, stamps, pagesClaimed, week, weekly: {QuestProgress} }`, `ExpeditionState { [chainId]: { step, progress } }`, `SecretPityState { [Biome]: number }`, `ChallengeState { ruleId, startedAt }`, and the matching `Snapshot` fields.
- `src/server/Services/DataService.luau`: DEFAULT profile + reconcile for those fields (after the P0-1 save fixes land).
- `src/server/Util/GameEvents.luau` `NAMES` + header list: `SaltwaterCatch`, `SocialAction`, `ShoalStart`, `ShoalCatch`, `ShoalHaul`, `WeeklyGoal`, `LogbookPage`, `ExpeditionStep`, `SecretPity`, `ChallengeTideStart`, `ChallengeTideComplete`.
- `src/server/Services/FishingService.luau` three hook calls, each to a function that returns a neutral value until its group fills it: `ShoalService.BiteDelayScale(player, zoneName) -> 1`, `ExpeditionService.SecretPityReady(player, biome) -> false`, `PrestigeService.ChallengeAllows(player, kind, id) -> true` (kinds `Bait`, `Rod`, `Biome`); plus `GameEvents.Fire(player, "SaltwaterCatch", 1, ...)` after a validated Saltwater catch. The same `ChallengeAllows` call in the rod-equip handler.
- `tools/sim/economy.luau`: empty section headers 7a-7f for each group to fill.
- `src/server/Services/DevService.luau` + `Config/Admin.luau`: QA commands `StartShoal <zone>`, `SetSecretPity <biome> <n>`, `CompleteGuide`, `ResetPrompts`, `SetWeekOffset <n>` (Studio and `/admin`, never Robux-related).
- CLAUDE.md: placeholder rows in "GDD deviations" and the contracts table.

### File ownership (after Step 0)

| Group | Features | Owns (only this group edits) |
| :--- | :--- | :--- |
| **A: Social and events** | F1, F4 | `client/Controllers/SocialController.luau`, `LeaderboardController.luau`, `LiveEventController.luau`, `ReelController.luau` (catch-card Share button only), new `client/Controllers/ShoalController.luau`; `server/Services/NotificationService.luau`, `CoopService.luau`, `LeaderboardService.luau` (FriendRecord trigger only), new `server/Services/ShoalService.luau`; `shared/Config/Social.luau`, new `shared/Config/Shoals.luau`; `tools/sim/social.luau` |
| **B: First session and HUD** | F2 | `client/Controllers/HUDController.luau`, `SidebarController.luau`, `HubNpcController.luau`, `WaypointController.luau`, `client/GoalTracker.luau`, `client/UI/GuideModal.luau`, `client/UI/Kit.luau`, new `client/UI/WelcomeBack.luau`; `server/Services/AnalyticsBridgeService.luau`, `TravelService.luau`, `QuestService.luau` guide-chain functions only; `shared/Config/Quests.luau` (`Guide` table only), new `shared/Config/Onboarding.luau`, new `shared/Config/Glossary.luau` |
| **C: Long-term loops** | F3, F5, F6 | new `server/Services/LogbookService.luau`, new `ExpeditionService.luau`, `PrestigeService.luau`, `IndexService.luau` (read helpers only); new `client/UI/LogbookPage.luau`, new `ExpeditionPage.luau`, `client/UI/TidePage.luau`, `client/UI/OddsModal.luau` + `CatchOdds.luau` (pity line); `shared/Config/Logbook.luau` (new), `Expeditions.luau` (new), `Prestige.luau` (`ChallengeTides` block), `Titles.luau`, `IndexRewards.luau` (SecretKeeper reward), `Creatures.luau` (pity hook in `ComposeRollContext` / `GetCatchOddsReport` only); `tools/sim/longhorizon.luau`, `tools/sim/prestige.luau` |

Cross-group calls are one-way APIs, not shared edits: B's Quests pop-up gets one row per C page and calls `LogbookPage.Open()` / `ExpeditionPage.Open()`; B's HUD gets one INVITE button that calls `SocialController.PromptInvite("hud")`; B's `GoalTracker` reads `Logbook.NextGoal(snapshot)` and `Expeditions.NextStep(snapshot)` (pure functions C exports from its configs). The welcome-back card (B) reads Shoal attributes (A) and the Logbook view (C) read-only.

---

### F1. Wire the social hooks: invite to my pond, one favorite ask, share a big catch, friend-record notice (Group A) — priority 1

**Player sees.**
- An **INVITE** button (left column, under ROBUX STORE; in the compact layout it lives in the TELEPORT menu). It opens Roblox's invite with the message "Come fish at my pond!"; a friend who accepts arrives at the inviter's pond.
- Context cards (a card with an Invite button; the Roblox prompt opens only on tap): when 1-2 anglers fish a zone and a storm summon is possible ("2 anglers here: 1 more calls a Storm"), and when a Shoal starts and the player fishes alone.
- After the guide's final step (and at least 10 min of play), one card: "Enjoying Reel It In? Add it to your Favorites to find your pond faster." Yes opens Roblox's favorite prompt. Not now = never asked again.
- A **SHARE** button on the catch card for Mythic, Secret and Colossal catches and on Index-milestone/title claims. It takes a screenshot with the catch card and opens Roblox's share prompt; joiners route to the sharer's pond.
- With notifications set up: "{friend} just landed a 312 kg catch, beating your best. Time for a rematch?" (FriendRecord), at most one per day.

**Why.** Invites count toward intentional co-play days ([Discovery](https://create.roblox.com/docs/discovery)); `PromptInvite` is dead code (UX-2); persona rule "favorite reminders at natural positive moments"; Moments turns captures into a discovery feed with "Join" ([DevForum](https://devforum.roblox.com/t/roblox-moments-a-new-era-of-user-generated-discovery-for-experiences-and-gameplay-is-here/3919813)); Roblox's own good-notification example is personalized friend activity ([Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)).

**Touches.** `SocialController` (invite with `ExperienceInviteOptions`, `CanSendGameInviteAsync` pcall, favorite card, share flow via `CaptureService:TakeScreenshotCaptureAsync` + `PromptShareCapture`, context cards), `ReelController` (Share button on the catch card), `LeaderboardController` (Invite button in the Friends filter), `Config/Social.luau`, `NotificationService` (FriendRecord sender), `LeaderboardService` (on a new personal best, find friends whose heaviest it beats), server handler for `SocialAction` in `SocialBonusService` or a small block in `NotificationService` (A's choice, inside A's files). Launch route `rii1:visit:<userId>` added to `Social.ParseLaunchData`, resolved by the existing `Route` event to `TravelService` (B owns `TravelService`; the existing route path already handles Travel ids, so A only returns `Pond<n>` of that user's plot if they are in the server, else `MyPond`).

**Tunables (`Config/Social.luau`).**
```
Social.Invite = {
  PromptMessage = "Come fish at my pond!",      -- player-facing, no reward promise
  InviteMessageId = "",                          -- Creator Hub invite message; "" = default text
  LaunchRoute = "visit",                         -- rii1:visit:<inviterUserId>
  ContextCooldownSeconds = 20 * 60,              -- one context card per 20 min
  MaxContextCardsPerSession = 3,
  ContextMinSessionSeconds = 5 * 60,             -- never in the first 5 min (bounce window)
}
Social.Favorite = {
  Enabled = true,                                -- kill switch: the API use is community, not documented
  Trigger = "GuideComplete",                     -- the onboarding "moment of joy"
  MinPlaySeconds = 10 * 60,
  AskOncePerAccount = true,                      -- persisted in profile.prompts
}
Social.Share = {
  MinRarity = "Mythic", OnColossal = true, OnSecret = true, OnTitleClaim = true,
  MaxPerSession = 5,                             -- the button just hides after this
}
Social.FriendRecord = { MaxFriendsNotifiedPerCatch = 3, MinBeatKg = 1 }  -- uses the existing 1/day log
```
Rationale: invite and favorite asks only after the bounce window and only on tap (persona rule; avoids the "spam until accept" complaint); share at Mythic+ keeps captures rare enough to be worth watching (Mythic+Colossal ≈ 1.8% of catches, `Social.RideAlong` comment).

**Contract.** Remote `SocialAction(kind: "InvitePrompt"|"InviteClosed"|"FavoriteAsk"|"FavoriteResult"|"ShareResult", result: string, context: string?) -> { ok }`: rate-limited (1/s), enum-checked, writes `profile.prompts`, fires `GameEvents "SocialAction"` for AnalyticsBridge custom events (funnel: card shown -> prompt opened -> invites sent count from `GameInvitePromptClosed` recipientIds). Snapshot field `prompts` (favorite asked?). No reward for any of these actions.

**Policy.** No reward per invite, favorite or share (rewards stay on the referral's invitee first catch). Roblox prompts open only on a tap. The favorite card is shown once per account. Notifications: 13+ only (Roblox enforces), opt-in, ≤1/day, no urgency words, never gate progress; FriendRecord names a real friend through `{userId-friend}`, which Roblox renders. Moments/captures are 13+ at launch: hide the Share button when the capture call fails (pcall) and respect the player's capture toggle. Owner tasks: Creator Hub notification strings and invite message, `SendEnabled = true`, publish the weekly update as an Experience Event.

**Verify.** `economy.luau` 7a: `ParseLaunchData("rii1:visit:123")` returns the visit route; malformed and >200-byte data return nil; context cooldown math. Playtest (Client datamodel): `Net.Invoke("SocialAction", "FavoriteAsk", "Yes")` once ok, again refused; bad enum refused; rate limit. Check the favorite card appears only after guide completion and 10 min (`DevCommand` to complete guide). Invite and Party flows do not run in Studio: verify on a published test place with two accounts (gap until then). Device Simulator: INVITE button placement on the smallest phone preset.

---

### F2. First 3 minutes and every return: progressive dock, a bait beat, the welcome pull as a celebration, Presence gate, welcome-back card (Group B) — priority 2

**Player sees.**
- At spawn the dock shows **BACKPACK, BAITS** only. **MY POND** appears with the first catch, **SHOP** (Rod Shrine + Bait Shop) at the guide's "Sell a fish" step, **FISH INDEX** at the third species, **RODS** when a second rod is owned, **TIDE** when slot 6 is bought or Tide ≥ 1. Each reveal is one gentle "New: Fish Index" tile glow and toast (no repeating pulse). Returning players get every tile their state earns at once.
- Guide step 6 becomes **"Catch a fish in the Abyss"**: step 5 pays 10 Krill Paste, the step's one-tap action equips Krill and travels to the Abyss, and the hint says "Saltwater fish want saltwater bait." The refusal path stays as a backup.
- The last guide step ("Unlock a pond slot") ends on the **welcome rod pull** as its reward, with the full reveal and a fanfare: the onboarding's moment of joy. The guide no longer teaches the 25M pull as a repeatable action.
- After the guide, NEXT GOALS always shows something reachable within ~10 min: the nearest Logbook weekly goal or Expedition step (from Group C's helpers), then the next slot.
- Returning after ≥ 4 h: one **Welcome back** card: offline Gold already banked, the day's login claim button, current weather and forecast, any live Shoal, this week's Logbook progress, and a single "Go fish" button to the best water for the equipped bait. Replaces the separate toasts.
- Gameplay timers (guide NPC hint, funnel steps after Joined, notification cards, welcome-back) start only when the player is actually present (`Player.Presence`), so mobile pre-roll ads do not eat the first minute.
- One vocabulary: "fish" everywhere (not "creatures"), "Rod Shrine", "Bait Shop" (counter + crate + deal), "Robux Store", "Fish Index", "Travel".

**Why.** Bounce <60 s and 61-180 s are top-band negatives ([Discovery](https://create.roblox.com/docs/discovery)); Roblox asks for low early thresholds, visible goals and a moment of joy ([Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)); audit UX-3, UX-9, UX-10, UX-11, ECO-6, PERF-15.

**Touches.** `HUDController` (`TAB_ORDER` filtered by `Onboarding.DockUnlocked(tab, snapshot)`; the compact tray width follows the visible count, which also fixes CLI-3), `SidebarController` (Quests pop-up rows for Logbook and Expeditions, INVITE button slot), `GoalTracker` (intermediate goals), `GuideModal` (new step page), `HubNpcController`/`WaypointController` (step 6 target `FishingSpot` Saltwater), `Config/Quests.luau` Guide (replace `FirstWish`, move the pull reward to `ExpandPond`), `QuestService` (grant a free welcome pull as a guide reward: `rewardFreeRodPull = true`, reusing the Index milestone's Free Rod Pull path), `AnalyticsBridgeService` (onboarding funnel step names in the new order; `CustomField01` stays the HUD arm), `TravelService` + server Presence gate, new `UI/WelcomeBack.luau`, new `Config/Onboarding.luau`, new `Config/Glossary.luau` (strings only).

**Tunables (`Config/Onboarding.luau`).**
```
Onboarding.DockUnlocks = {
  Backpack = { always = true }, Baits = { always = true },
  Pond  = { event = "Catch", count = 1 },
  Shop  = { guideStep = "FirstSale" },        -- the Bait Shop + Rod Shrine matter from here
  Index = { discovered = 3 },                 -- Discover3 milestone is then claimable
  Rods  = { rodsOwned = 2 },
  Tide  = { slotsUnlocked = 6, orTide = 1 },  -- ~17-21 min, the first time Tide is a visible goal
}
Onboarding.StoreButtonAfterGuide = true      -- ROBUX STORE button hidden until the guide ends
Onboarding.WelcomeBackMinAwaySeconds = 4 * 3600
Onboarding.WelcomeBackFirstSessionOff = true
```
Guide change (keep originals in comments): step 5 `FirstSale` adds `rewardBait = { id = "KrillPaste", amount = 10 }`; step 6 `FirstAbyss` (`event = "SaltwaterCatch"`, goal 1, 10k / 60 s, `rewardBait = SquidInkCapsule x5` moved from `FirstWish`); step 7 `ExpandPond` adds `rewardFreeRodPull = true`. Rationale: the guide stays 7 steps with the same Gold, so the guided-archetype sim moves only by when the pull lands (minute ~4 today vs. at slot 4 now, about the same time).

**Contract.** No new remote. Snapshot already carries quest counts, discovered, rods, slots, prestige. The Presence gate is server-side in `TravelService`/`AnalyticsBridgeService` (funnel step 2+ and the spawn routing wait for Presence); the client gates the welcome-back card on the same. New guide id `FirstAbyss` (funnel step renamed; old saves that finished `FirstWish` count as done: guide steps count lifetime totals, so a player with any Saltwater catch completes it at once).

**Policy.** No timers, no pressure. Gating is display-only: every system stays reachable through its vendor prompt in the world, so nothing is locked behind time. The ROBUX STORE stays one tap away after the guide (paid items clearly separated, not hidden from returning players).

**Verify.** `economy.luau`: guide events all in `GameEvents.NAMES`; guide Gold total unchanged; guided sim with the pull at step 7 still meets targets. Playtest on a fresh profile (`ClearPond`, new in-memory profile): time spawn → first catch (target < 60 s) and spawn → step 7; tiles appear in order; step 6 one-tap equips Krill and travels; the reveal plays at step 7. `SetOffline 20000` then rejoin: welcome-back card shows once with correct numbers. Device Simulator on the smallest phone preset (dock width, card fits, nothing in the thumbstick/jump corners).

---

### F3. Angler's Logbook: a free weekly goal board and 4-week track (Group C) — priority 3

**Player sees.** In the Quests pop-up, a **LOGBOOK** row. Each week (Saturday 14:00 UTC, the existing update beat) five **weekly goals** appear, e.g. "Catch 3 fish during a Storm", "Catch 15 Rare or better", "Fill 2 new Mutation Index cells", "Catch this week's seasonal fish", "Land 10 fish while a friend or party member is in the server", "Help fill a Shoal". Completing dailies (100 stamps each) and weeklies (300 stamps each) fills **pages** of a 30-page, 4-week track. Pages pay income-scaled Gold, Common-Rare bait, three cosmetic pond/bobber/line pieces and a season title on page 30. After page 30, bonus pages pay bait only. Nothing is lost by missing a day or a week inside the season; season rewards come back in a later season.

**Why.** D7 needs short and long goals; D30 needs a regular cadence ([Retention](https://create.roblox.com/docs/production/analytics/retention)); Roblox's own season model is "quest-based ... a week to a month" ([Subscription design](https://create.roblox.com/docs/production/game-design/subscription-design)); GaG's free track runs on daily quests ([Beebom](https://beebom.com/grow-a-garden-season-pass-guide)); the 28-day season matches RFY's Day 8-28 window. Uses the existing dailies, so it adds a goal, not a new chore.

**Touches.** new `LogbookService` (GameEvents listener: stamps from `QuestReward` kind Daily and its own weekly goals; weekly roll seeded by week number like `Baits.Merchant`), new `Config/Logbook.luau`, new `UI/LogbookPage.luau`, `Titles.luau` (season titles), `QuestService` untouched beyond what B owns (Logbook listens to `QuestReward` events instead). Weekly goal filters reuse `Quests` filter shapes (`biome`, `minRarity`, `mutated`, `minRatio`) plus new `weather` and `withFriend` filters evaluated in `LogbookService`.

**Tunables (`Config/Logbook.luau`).**
```
Logbook.SeasonSeconds = 28 * 86400            -- RFY Day 8-28 window; anchored to Seasons.Anchor
Logbook.WeekAnchor = Seasons.Anchor           -- Saturday 14:00 UTC
Logbook.WeeklyCount = 5
Logbook.StampsPerDaily = 100
Logbook.StampsPerWeekly = 300
Logbook.Pages = 30
Logbook.StampsPerPage = 250                   -- 7,500 to finish
Logbook.BonusPageBait = { id = "GlowingFirefly", amount = 3 }  -- after page 30, every 250 stamps
Logbook.PageGold = { flat = 5_000, incomeSeconds = 45 }        -- per page, like the dailies
Logbook.ChaseBaitPages = { [10] = "AmethystLure", [20] = "AmethystLure", [30] = "AmethystLure" } -- x2 each
```
Rationale: a player doing all dailies on 3 days a week plus 3 weeklies earns 4 x (900 + 900) = 7,200, about page 29; finishing needs roughly 3+ play days a week, the "want to" not "have to" level (a 7-day player finishes in ~2.5 weeks). Chase bait: 6 Amethyst a season (~0.2/day) is far under the crate's 7.8/h, so `SUPPLY_CEILING` is not at risk. Page Gold 30 pages x 45 s ≈ 22.5 min of income over 28 days.

**Contract.** Snapshot `logbook = { season, seasonEndsAt, week, weekEndsAt, stamps, page, weekly: {QuestView} }`. Rewards are granted automatically (project convention for quests); no claim remote. Events `WeeklyGoal`, `LogbookPage` (analytics: page reached per season = a D8-28 proxy).

**Policy.** Free only: no premium track, no skips (section 3). Weekly countdown is a real fixed schedule and never points at a purchase. No streak, nothing expires inside a season, cosmetics rotate back (never permanently unobtainable, plan rule 3.2). Withfriend goal is satisfiable by any friend or Party member present (no invite required, no chat required).

**Verify.** `economy.luau` 7c: every weekly event is in `GameEvents.NAMES`; finishing needs 10-16 active days of 28 at the modeled play (assert); Logbook Gold + login ladder + quests ≤ 15% of 28 sessions' pond income (the ladder alone is 10.3%; recheck, and cut `PageGold` if it exceeds); chase bait totals under `SUPPLY_CEILING`. Deterministic weekly roll (same seed → same goals on every server). Playtest: `SetClock`/a dev time offset to cross the week boundary; complete a daily and see 100 stamps; finish a weekly; page 1 reward toast.

---

### F4. Shoal Runs: forecast, zone-local server events with a shared goal (Group A) — priority 4

**Player sees.** A HUD chip "Shoal at the Abyss in 3:00" (a true forecast), then gulls and boiling water mark the zone for 3 minutes. Inside it, fish bite about 40% sooner. A server bar "Shoal haul 9/16" fills with every catch in the zone; when it fills, everyone who landed at least 3 fish there gets a **Shoal Haul** (Rare counter bait for that water + Gold). The bar target grows a little with each extra participant, so a crowd fills it faster per person. Three anglers in a shoal also start the existing storm summon.

**Why.** Random, server-wide fishing events are the genre's "stay a bit longer" beat (Fisch events, Fish It admin events) and the co-presence ritual is SAB's pattern; the weather work already showed a ~16 min cycle gives a 17-35 min session one or two events (CLAUDE.md Weather row). Bite speed, not Luck, so odds, disclosure and the ECO-1 permanence problem are untouched.

**Touches.** new `ShoalService` (schedule, zone pick among zones the server's players can fish; Thermal only if someone present is Tide ≥ 1; progress; payout via `DataService.AddGold` + bait grant firing `ShoalHaul` with `gold`), `FishingService` hook (Step 0: `BiteDelayScale`), new `Config/Shoals.luau`, new `ShoalController` (zone VFX within `Performance` budgets, under Low VFX a single ring), `LiveEventController` (forecast chip), `CoopService` (count shoal anglers toward the summon; no rule change), `tools/sim/social.luau`.

**Tunables (`Config/Shoals.luau`).**
```
Shoals.GapSeconds = { min = 18 * 60, max = 26 * 60 }  -- ~22 min cycle: one per typical session
Shoals.ForecastSeconds = 180
Shoals.DurationSeconds = 180
Shoals.BiteDelayScale = 0.6                    -- bites 40% sooner; odds unchanged
Shoals.Goal = { base = 12, perExtraAngler = 4, max = 32 }
Shoals.MinCatchesForHaul = 3
Shoals.Haul = { incomeSeconds = 45, flatGold = 5_000, bait = "RareCounterForWater", amount = 3 }
Shoals.WithFriendBonusBait = 1                 -- +1 bait if a friend/party member also qualified
Shoals.ZoneWeights = { FreshwaterRiver = 1, FreshwaterLagoon = 1, Abyss = 1, ThermalGrotto = 0.5 }
Shoals.Particles = { perZone = 30 }            -- per second, under the 100/s per-emitter mobile cap
```
Rationale: 180 s of 1,320 s ≈ 13.6% of server time; for a player always in the shoal that is about +9% catches per hour (13.6% x 1/0.6 - 13.6%), a bounded uplift the sim must confirm; Haul bait is Rare counter bait (Firefly/Squid Ink/Geode or Beetle), not chase bait.

**Contract.** Workspace attributes `ShoalZone`, `ShoalEndsAt`, `ShoalNext` (zone id), `ShoalNextAt`, `ShoalProgress`, `ShoalGoal`; nil = none; server time. Events `ShoalStart`, `ShoalCatch`, `ShoalHaul { gold, baitId }`. `GetCatchOdds` unchanged (bite speed is not an odds modifier). Contract-table row in CLAUDE.md.

**Policy.** Real, forecast timer; never sold, never skippable with Robux; no Robux offer shown during a shoal. No loss for missing one.

**Verify.** `social.luau`: shoal time share 12-15%; catches/hour uplift ≤ 10% for an always-present player; Haul Gold ≤ 3% of pond income per hour; `longhorizon.luau --strict` (guided archetype) still passes with shoals on. Playtest: `DevCommand` (`StartShoal <zone>`, added in Step 0) start a shoal, cast in and out of the zone and compare bite delays, fill the goal with grants, check the Haul toast, bait and `ShoalHaul` analytics; Low VFX on the smallest phone.

---

### F5. Expeditions: one long quest chain per water, ending in status and Secret bad-luck protection (Group C) — priority 5

**Player sees.** In the Quests pop-up (and as a NEXT GOAL), **River Expedition**, **Abyss Expedition**, and from Tide 1 **Grotto Expedition**: five steps each that use the whole game, e.g. Abyss: (1) catch 25 Saltwater fish; (2) catch 3 Rare+ in Rain or Storm; (3) land a 3x-weight fish at night; (4) fill 6 Saltwater Mutation Index cells; (5) catch 2 Legendary+ in the Abyss. Steps pay income-scaled Gold and bait; the last step pays the water's title, a pond decoration and the **Secret Compass** for that water: from then on, the odds sheet shows "Secret guaranteed within N casts here (n left)". Secret Keeper's reward is raised to match its difficulty.

**Why.** Fish It's top goals are exactly such chains; the 20-50 min dead zone needs intermediate goals (ECO-6); Secret Keeper takes a median 25-28 h with no bad-luck protection and pays less than the easier Bestiary (ECO-14); the project rule is "disclose odds ... and give it a pity system".

**Touches.** new `ExpeditionService` (GameEvents listener; reads `IndexService` cells and `WeatherService` state), new `Config/Expeditions.luau` (with an exported pure `Expeditions.NextStep(snapshot)` for B's GoalTracker), new `UI/ExpeditionPage.luau`, `Creatures.luau` (`ComposeRollContext` honours a `secretPityReady` flag: the Secret tier weight becomes the whole roll for that cast; `GetCatchOddsReport` adds the pity line), `OddsModal`/`CatchOdds` (show it), `FishingService` hook (Step 0), `IndexRewards.luau` SecretKeeper reward, `Titles.luau` (3 expedition titles, tier 4).

**Tunables.**
```
Expeditions.StepReward = { incomeSeconds = { 60, 90, 120, 180, 300 }, flatGold = { 5k, 10k, 20k, 40k, 80k } }
Expeditions.FinalBait = { id = "PhoenixEmber", amount = 1 }  -- one per water, lifetime
Creatures.SecretPity = { CastsPerWater = 2000, RequiresExpedition = true }
IndexRewards.SecretKeeper = { incomeSeconds = 900 (was 300), ... }   -- above the Bestiary's 600 s
```
Rationale: base Secret ≈ 1 in 5,000 casts (CLAUDE.md Secret tier row), so a 2,000-cast guarantee caps a water's worst case at about 2,000 casts (roughly 13-17 h of casting there at 120-150 casts/h, SUSPECTED rate) while the median stays luck-driven; it applies to bites, so the Secret's hard reel (MinReelTime 5.0 s) still has to be won, and a lost Secret keeps the counter at the threshold (refund-style), so pity cannot be burned by a fail. Requiring the expedition first keeps the pity a reward for engaging with the water.

**Contract.** Snapshot `expeditions` and `secretPity` (counter per biome); `GetCatchOdds` gains `pity = { biome, casts, threshold, ready }` (read-only, existing remote). Events `ExpeditionStep { chainId, step, gold }`, `SecretPity { biome }`. Pity counter increments only on validated casts in that biome; resets on any Secret bite.

**Policy.** Earned only; disclosed on the odds sheet with the counter (exceeds the paid-random-items bar voluntarily). No Robux path touches pity (and it must stay that way: a Robux skip would make it a paid probability modifier).

**Verify.** `economy.luau` 7e: odds report with `secretPityReady` shows Secret 100% and sums to 100; Monte Carlo of a pity run never exceeds the threshold; expedition events in `GameEvents.NAMES`. `longhorizon.luau`: Secret Keeper median drops from 25-28 h to a target 14-20 h (assert ≤ 20 h p90) and slot 8 / Mythic-rod targets still pass. Playtest: `DevCommand` to set the pity counter to threshold-1, cast twice in the Abyss, the second bite is a Secret with "???" title; bad input on `GetCatchOdds` unchanged.

---

### F6. Challenge Tides: optional rule-changing runs after Tide 3 (Group C) — priority 6

**Player sees.** From Tide 3, the Tide page offers one optional rule for the next run: **Bare Hook** (no bait), **Starter Rod** (only the Driftwood Rod; stars kept), **One Water** (only the water chosen). Reaching all 8 Gold slots and resetting under the rule pays a unique title (tier 4-5), a pond trim and a Tide badge on the leaderboard name; Pearls are paid normally. The rule can be dropped any time (no reward, no penalty).

**Why.** After Tide 3 a reset unlocks nothing (ECO-2); the repo's prestige research recommends rule changes that pay "a unique title and pond cosmetic, never power" (`reports/Volcanic vents and prestige shop.md`); Roblox's D30 advice is content and status beyond the unlocks ([Retention](https://create.roblox.com/docs/production/analytics/retention)).

**Touches.** `Config/Prestige.luau` (`ChallengeTides` block), `PrestigeService` (start, abandon, complete on reset; implements `ChallengeAllows`), `UI/TidePage.luau`, `Titles.luau`, `tools/sim/prestige.luau`. Hooks in FishingService and the rod-equip handler come from Step 0.

**Tunables.**
```
Prestige.ChallengeTides = {
  UnlockTide = 3,
  Rules = {
    BareHook  = { forbids = "Bait",  title = "Bare Hook Legend" },
    StarterRod = { forbids = "Rod", allowRod = "DriftwoodRod", title = "Driftwood Purist" },
    OneWater  = { forbids = "Biome", title = "Single-Water Sage" },
  },
  TargetRunRatio = { min = 1.3, max = 3.0 },  -- challenge run time / normal run time (sim)
}
```
Rationale: a ratio of 1.3-3x makes it a real challenge without turning it into a multi-day grind; no extra Pearls, so it never speeds the next run.

**Contract.** Remotes `ChooseChallengeTide(ruleId)` / `AbandonChallengeTide()` (rate-limited, enum-checked, refused while a line is out); snapshot `prestige.challenge`; refusals return `reason = "ChallengeRule"` with a message; events `ChallengeTideStart`, `ChallengeTideComplete`. `RodId` attribute unchanged (the rule just refuses other equips).

**Policy.** Optional, cosmetic/status only, no Robux, no leaderboard ranking by speed (avoids pressure to optimize at all costs).

**Verify.** `prestige.luau`: each rule's run time lands in `TargetRunRatio`; normal runs unchanged. Playtest: `SetTide 3 ...`, choose Bare Hook, a cast with bait refused with the clear message, bare-hook cast works; `SetSlots 8` + `TideReset` pays the title; abandon mid-run restores normal play; bad rule id and Tide-2 attempt refused.

---

## 3. Do not build (rejected for policy or ethics)

| Idea | Why not |
| :--- | :--- |
| **Trading or gifting fish** | Grow a Garden had to disable gifting/trading after a dupe exploit ([Sportskeeda](https://www.sportskeeda.com/roblox-news/why-pet-gifting-disabled-grow-garden)); PS99-style scams and real-money trading; `IsPaidItemTradingAllowed` applies to items bought with Robux or in-experience currency and its scope for earned-plus-paid value is unresolved ([Virtual items](https://create.roblox.com/docs/production/monetization/virtual-items); [DevForum](https://devforum.roblox.com/t/seeking-clarifications-for-ispaiditemtradingallowed/3623462)); Robux pond slots make Gold partly paid-derived (UX-1). Pond visits, Show Off and leaderboards carry the status instead. |
| **Stealing / poaching from ponds (SAB-style)** | Loss aversion and griefing aimed at children; `PondConfig.Poaching.Enabled = false` stays. |
| **Robux premium Logbook track, tier skips, or a paid season pass** | Rewards include bait, an odds modifier, so a paid track pulls the catch roll toward "paid probability modifiers" ([Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)); skips sell relief from a timer we created (the Fisch lesson). Owner decision only, and then cosmetic-only. |
| **Rewards for inviting, favoriting, liking, sharing or joining a group** | "Invite N friends" spam is the documented failure of invites ([DevForum 2019](https://devforum.roblox.com/t/socialservice-game-invites-are-live/246554/73)); paid-for votes/favorites risk being treated as engagement manipulation (no Roblox statement found, so precautionary). Referral rewards stay on the invitee's first catch. |
| **Auto-opening or repeating the favorite/invite/notification prompts** | Players report games that re-prompt "until you finally accept" ([DevForum](https://devforum.roblox.com/t/hiding-promptsetfavorite/3900847)); ICO nudge concerns; one ask per account for favorites, tap-to-open for invites. |
| **Login streaks that reset, "don't lose your streak" messages, decaying ponds** | "Having to" play predicts tension ([Przybylski et al. 2009](https://repository.essex.ac.uk/1605/)); the ladder already pauses; streak nudges are named in the ICO draft. |
| **Permanently unobtainable limited fish or cosmetics** | PS99 backlash ([RoWatcher](https://rowatcher.com/news/pet-simulator-99-inside-roblox-s-most-aggressive-monetization-machine)); plan rule 3.2. Season cosmetics rotate back. |
| **Mutation-multiplier "admin abuse" weekends** | Stacks are permanent, so one event inflates the economy forever (ECO-1). Use bite speed (Shoals) or weather instead. |
| **Countdown title tags ("[UPD]", "[15 MINS]") and default-on "Next update"** | Must be accurate ([Monetization](https://create.roblox.com/docs/production/monetization)); a solo dev will miss Saturdays (UX-6). Use them only for an update that is already built. |
| **Robux timer skips (Shoal, crate restock, Merchant), luck potions, Robux Shrine pulls** | Paid random items / paid odds; the crate and shrine would fall under the policy ([Paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items)); `SellRandomItems` stays false and the shared pity must be split first (UX-5). |
| **AFK auto-fishing** | Raises session minutes but not qualified play; conflicts with "idling never beats playing" and the server-validated skill reel; playtime counts only to 60 min/day anyway ([Discovery](https://create.roblox.com/docs/discovery)). |
| **Chat-dependent social features (chat quests, chat titles as goals)** | Age checks gate chat for many players; social features must work without chat (`design_ux_and_policy.md` §6). |
| **Notifications with urgency or sale content ("LAST CHANCE", "Storm ending!")** | Prohibited false time pressure / disguised ads ([Notifications](https://create.roblox.com/docs/production/promotion/experience-notifications)). Only personal facts: vault full, friend beat your record, weekly Logbook goal 1 away. |

## Open questions and gaps
- `ExperienceInviteOptions` field limits, `InviteMessageId` setup and whether `PromptShareCapture` launchData reaches `GetJoinData()` are undocumented; test on a published test place.
- Experience-favorite via `PromptSetFavorite` is community practice; keep the kill switch.
- No measured retention effect exists for any proposal; ship F1-F3 behind ConfigService flags and compare cohorts (experiments are underpowered below ~1,000 DAU).
- Proposed names (Shoal Run, Angler's Logbook, Expedition, Challenge Tide, Secret Compass) were not searched for conflicts.
- Casts-per-hour (used for the Secret pity sizing) is an estimate; read it from `ReelResult` analytics or the guided sim before fixing `CastsPerWater`.
