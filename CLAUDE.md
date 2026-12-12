> **NON-NEGOTIABLE RULE**
>
> Edit scripts ONLY as .luau files on disk inside src/ (synced via Rojo). NEVER create or edit scripts inside Roblox Studio via MCP, or Rojo will overwrite them. Use Studio MCP strictly for: (1) building 3D models, rigs, and maps in Workspace and ReplicatedStorage/Assets, (2) starting playtests, and (3) reading Output console logs and taking screenshots.

# Reel It In

6-player social creature-collecting pond tycoon for Roblox. Design source of truth: `docs/GDD.md`. Visual targets: the images in `reference/` (VoxelMorph rigs, HUD, economy flow). The world follows `reference/revised map.jpeg` (the cliff-ringed basin); `world and map.jpeg` is the superseded first layout.

**Autonomy:** you have full creative and technical autonomy to refine and improve upon `docs/GDD.md` wherever it elevates game feel and retention. When you deviate, record it under "GDD deviations" below with the reason and the evidence (usually a `tools/sim` run), and keep the original GDD value visible in a comment next to the new one.

## Commands

Tools are pinned in `rokit.toml` (`rokit install`). Run all of these before calling work done:

```sh
rojo sourcemap default.project.json -o sourcemap.json    # refresh after adding/moving files
luau-lsp analyze --sourcemap sourcemap.json --definitions <globalTypes.d.luau> --base-luaurc .luaurc --no-strict-dm-types src
selene src
stylua src tools
lune run tools/sim/economy.luau      # config self-test + balance simulation (runs the real configs)
lune run tools/sim/longhorizon.luau --strict  # 10-hour Gold ladder, 200 runs (~30 s); fails if a pacing target is missed
lune run tools/studio/dryrun.luau    # headless check of the map + creature builders
lune run tools/studio/dryrun_gear.luau         # rods, baits, bobber
lune run tools/studio/dryrun_environment.luau  # set-dressing (runs BuildGreybox first)
rojo serve                           # live sync into Studio
```

`globalTypes.d.luau` is the Roblox type definition file from the luau-lsp repo (`scripts/globalTypes.d.luau`); it is not vendored.

## Layout

```
default.project.json   Rojo map. Only the three src/ folders are managed; Workspace and
                       ReplicatedStorage.Assets are never touched ($ignoreUnknownInstances).
src/shared  -> ReplicatedStorage.Shared
  Types.luau           All shared types (Profile, Snapshot, CreatureInstance, PondSnapshot)
  Net.luau             The only place remotes are declared, created and looked up
  Config/              Rarities, Creatures, Mutations, Rods, Baits, Weather, PondConfig, Travel, Quests,
                       MutationIndex, ReelProfiles, ReelMastery, LiveEvents, DailyRewards, Social, CastPose, Audio,
                       Prestige (Tide Reset), Seasons (rotating species), Biomes, Monetization, Performance, Admin (who may use `/admin`)
  Util/                Weighted (RNG picks), Format (display strings)
src/server  -> ServerScriptService.Server   (init.server.luau = bootstrap only)
  Services/            DataService, WeatherService, PondService, FishingService, GachaService,
                       TravelService (spawn at your pond, fast travel, sea rescue),
                       QuestService (guide chain + dailies), BestCatchService (server board),
                       ShowcaseService (which creature each player is carrying),
                       DailyRewardService (pausing weekly login ladder), IndexService (Fish Index milestones + Mutation Index),
                       LeaderboardService (persistent OrderedDataStore boards, Friends board, leaderstats), SocialBonusService
                       (friends + party bonus, ride-along Luck), LiveConfigService (ConfigService multipliers,
                       event calendar, weekly update slot, ScaleGold), CoopService (storm summon), ReferralService
                       (Friend Referral rewards), NotificationService (Experience Notification opt-in/sending),
                       AnalyticsBridgeService (GameEvents -> AnalyticsService funnel/economy/custom events),
                       PrestigeService (Tide Reset, Pearl upgrades, biome unlocks), MonetizationService (the only
                       ProcessReceipt; passes, Club, rewarded ad, PolicyService gate, rod finishes),
                       DevService (QA commands: the Studio-only DevCommand remote, and DevService.Run for
                       AdminService), AdminService (owner-only `/admin` chat commands, live servers too)
  Util/                RateLimiter, GameEvents (server-side gameplay event bus, incl. AutoSell)
src/client  -> StarterPlayer.StarterPlayerScripts.Client   (init.client.luau = bootstrap only)
  ClientState.luau     Read-only mirror of server state; controllers subscribe here
  GoalTracker.luau     Guide-step actions/targets and post-guide NEXT GOALS; the one client price lookup
  Controllers/         HUDController, ReelController, PondVisualController,
                       FishingVisualController (rods, line, bobber, splashes for every player),
                       HoldVisualController (creatures carried in hand), AmbientController (map decor motion),
                       SidebarController (left column: QUESTS button with dailies "n/3" + Coral done-since-opened
                       badge, trophy, Daily claim + guide row, pinned guide / next-goal card; the Quests pop-up
                       holds Guide (chain dots + step), Next Goals, Daily Quests; `HudQuestsMode` "Sidebar" docks
                       the same sections open in the column instead),
                       GachaRevealController (pull reveal animation),
                       LeaderboardController (all-time boards + Friends filter for Heaviest, This Server tab = Server Best Catches),
                       LiveEventController (live-event / next-update chip), SocialController (spectacle, ride-along,
                       storm-summon pills, opt-in card, launchData routing), CastPoseController (procedural cast/reel
                       body pose for every player, from FishingState), AudioController (Sound SFX + Audio API music)
  UI/                  Kit (UI builders + theme), Tokens (lagoon palette, roles, type/space/motion scales), ModelPreview (3D item icons: creature / rod / bait),
                       ManagementPanel, TidePage, StorePage (Robux store), OddsModal (odds + pity for random items),
                       CatchOdds (catch-odds sheet data for OddsModal, from the GetCatchOdds response),
                       PondFullModal (no free slot: next Gold slot, Robux pond passes, swap a fish)
  Visual/              CreatureModel (the one creature factory: species + weight + mutation -> model),
                       Effects (blocky splashes, bursts, line snap), PlaceholderRig (stand-in when art is missing),
                       Lod (low-end profile, Low VFX, frustum test, streaming-safe lookups)
tools/                 NOT synced by Rojo
  sim/economy.luau     Offline balance sim + config assertions (first hour: slot pacing)
  sim/longhorizon.luau Long-horizon sim: 10 h of slots, rods and fusion against the pacing targets
  sim/social.luau      Social bonus cap, ride-along uptime, storm summons, referral (run from economy.luau)
  sim/prestige.luau    Tide Reset timing, Pearl payout and run-2 speed-up (run from economy.luau)
  sim/loader.luau      Loads the real src/ modules under Lune for both sims
  studio/Build*.luau   World/rig builders to run through Studio MCP `execute_luau` (no scripts created):
                       BuildGreybox (the basin map), BuildEnvironment (set-dressing in Map.Decor),
                       BuildCreatures (29 species), BuildAbyssalAngler, BuildGear (rods, baits, bobber),
                       ApplyStreaming (instance streaming settings + Persistent/Atomic/SLIM model modes)
  studio/dryrun*.luau  Run the builders headlessly and check the contracts below
                       (dryrun = map + creatures, dryrun_gear, dryrun_environment)
  studio/mcp_call.py   Fallback stdio client for the Studio MCP server (see "Studio MCP workflow")
  studio/RenderRodIcon.luau  Temporary photo rig for rod-finish icons (run in Edit mode, then `_G.RodIconCleanup()`)
  publish/make_icons.py      Builds the 512 px Creator Hub icons; the upload guide is `assets/publish/README.md`
.agents/               Cloned agency-agents personas (git-ignored; not part of the game)
```

## Studio MCP workflow

The Roblox Studio MCP server is registered with Claude Code as `roblox-studio` (local scope; it launches `%LOCALAPPDATA%\Roblox\mcp.bat`). Its tools (`mcp__roblox-studio__*`) load when a Claude Code session starts; Studio must be open with the place loaded, and `list_roblox_studios` returns the `studio_id` every call needs (it changes whenever Studio restarts or the place is re-saved). If the tools are not loaded in a session, drive the same server with the fallback client instead:

```sh
python tools/studio/mcp_call.py list_roblox_studios          # get the studio_id
python tools/studio/mcp_call.py execute_luau --args '{"studio_id":"<id>","datamodel_type":"Edit"}' --code-file tools/studio/BuildGreybox.luau
python tools/studio/mcp_call.py start_stop_play --args '{"studio_id":"<id>","is_start":true}'
python tools/studio/mcp_call.py get_console_output --args '{"studio_id":"<id>"}'
python tools/studio/mcp_call.py screen_capture --args '{"studio_id":"<id>","capture_id":"Shot_1"}'
```

Allowed MCP uses are exactly the three in the rule at the top. Never call the MCP script-editing tools (`multi_edit` and friends).

How to verify a change in a playtest (this is the expected bar for "done"):
1. `rojo serve` must be connected in Studio; confirm the edit arrived before starting play.
2. Start play, read the console, and require `[ReelItIn] Server ready` with no script errors.
3. Exercise the real remotes from the **Client** datamodel (`require(ReplicatedStorage.Shared.Net).Invoke(...)`), including bad input and cheat attempts, and assert on the responses.
4. Use `Net.Invoke("DevCommand", ...)` (see `DevService.luau`) to set up state: `GrantCreature`, `GrantGold`, `SetSlots`, `ClearPond`, `SetWeather`, `SetClock`, `SetTide`, `SetPolicy`, `SetEntitlement`, `Receipt`, `SetOffline`. Space calls by the remote's rate limit (`TideReset` allows one per 5 s) or the test sees "Slow down!" instead of the real answer. Code run through MCP has its own `require` cache, so it cannot reach live service state directly; go through remotes.
   The same commands (except the Robux ones) run from chat as `/admin ...`; see "Admin commands" below.
5. Screenshot what a player would see, then stop play. Known gap: `screen_capture` does not draw
   `AlwaysOnTop` BillboardGuis (pond owner markers, the bite "!"). Check their layout with
   `AlwaysOnTop` temporarily off, and their properties from the Client datamodel.

**Admin commands (live servers too).** Type `/admin help` in chat. `gold 1m`, `fish AbyssalAngler 8 Golden 1`, `slots 5`, `clearpond`, `weather Storm 300`, `clock 20`, `tide 1 50`, `offline 5000`; add `@name` to act on another player in the server. Admins are decided on the server by `Config/Admin.luau`: `Admin.UserIds` (the developer's account is listed: the live experience is owned by group 425751972, although Studio reports a User creator), the experience owner (user-owned: `CreatorId`; group-owned: role rank >= `GroupMinRank`), and everyone in Studio. An ignored `/admin` from a non-admin prints `[Admin] ignored ...` with the owner it saw. Live runs are limited to `Admin.LiveCommands` (no faked receipts, passes or policy), live Gold grants do not count as earned (no Gold Earned board, no Tide Pearls), each use prints `[Admin] ...` to the server log, Gold grants fire `AdminGrant` (Economy SKU `AdminGrant`), and the affected player gets a toast. Needs `TextChatService` chat.

**Rebuilding the place from scratch.** Everything built through MCP is reproducible; run these in Edit mode, in order: `BuildGreybox` (wipes and rebuilds `Workspace.Map`, including `Map.Decor`), `BuildEnvironment`, `BuildCreatures`, `BuildAbyssalAngler`, `BuildGear`, `ApplyStreaming`. Then save the place in Studio: MCP-built instances exist only in the open session until it is saved.

Place state set up through MCP (not in source control): instance streaming is on (`ApplyStreaming`: target radius 512, `PauseOutsideLoadedArea`; `ModelStreamingBehavior` cannot be set from Edit-mode Luau, so set it to `Improved` in Workspace properties if the place still shows Legacy), `StarterGui.ScreenOrientation = LandscapeSensor` (the HUD is landscape-only), and the template `Baseplate` / `SpawnLocation` are parked in `ServerStorage._OriginalTemplate`.

**Saving in Studio playtests.** The place is published, so DataStores work in Studio, but `DataService` uses throwaway in-memory profiles in Studio unless `Workspace` has the attribute `StudioSavesEnabled = true`. Leave it off for normal testing so `DevCommand` grants never reach real save data.

## Agent personas

Specialist briefs live in `.agents/` (clone of `msitarzewski/agency-agents`). Read the relevant file before working in that discipline and hold the work to its "Critical Rules".

| Discipline | Persona | File |
| :--- | :--- | :--- |
| Roblox engineering | Roblox Systems Scripter | `.agents/game-development/roblox-studio/roblox-systems-scripter.md` |
| Retention, onboarding, monetization | Roblox Experience Designer | `.agents/game-development/roblox-studio/roblox-experience-designer.md` |
| Game design / core loop | Game Designer | `.agents/game-development/game-designer.md` |
| Economy balancing | Economy Designer | `.agents/game-development/economy-designer.md` |
| Voxel rigs, VFX, perf budgets | Technical Artist | `.agents/game-development/technical-artist.md` |
| Hub + pond layout | Level Designer | `.agents/game-development/level-designer.md` |
| HUD / UI | UI Designer, UX Architect | `.agents/design/design-ui-designer.md`, `.agents/design/design-ux-architect.md` |
| Juice | Whimsy Injector | `.agents/design/design-whimsy-injector.md` |
| QA | Reality Checker, Evidence Collector | `.agents/testing/testing-reality-checker.md`, `.agents/testing/testing-evidence-collector.md` |
| Review | Code Reviewer | `.agents/engineering/engineering-code-reviewer.md` |

Rules adopted from them that apply everywhere:

- **Systems Scripter:** the server is truth; validate type, range, ownership and rate on every request; `pcall` + retry every DataStore call; never `InvokeClient`.
- **Economy Designer:** no value ships without a rationale; simulate before shipping; disclose odds on every randomized purchase and give it a pity system.
- **Experience Designer:** the free experience must be complete; no fake urgency; paid items are clearly distinguished from earned ones.
- **Reality Checker:** "done" needs evidence. Say what was verified and how, and mark untested scope as untested.

## Coding conventions

**Luau**
- Every file starts with `--!strict`. Types shared across files live in `src/shared/Types.luau`; module-specific types are exported from the module (`Rods.RodDef`).
- Scripts (`init.*.luau`) only bootstrap. All logic is in ModuleScripts exposing `Init()` then `Start()`; `Init` registers handlers and callbacks, `Start` begins loops and connections.
- No magic numbers in services or controllers. Tunables live in `src/shared/Config/` with a comment giving the GDD reference or the reason.
- Analyzer quirks with string-literal union types (`Rarity`, `MutationId`, `Biome`, `WeatherId`). Follow these or strict mode fails:
  - Annotate loop variables: `for _, rarity: Rarity in Rarities.Order do`.
  - Annotate locals that receive a union from a call: `local rarity: Rarity = Creatures.RollRarity(...)`.
  - Never use dot/literal access on a union-keyed map; use the getter (`Rarities.Get("Epic")`, `Weather.Get("Clear")`).
  - Generic helpers widen unions; use `Weighted.PickIndex` and index the source array instead of `Weighted.Pick`.

**Server-authoritative RNG and validation**
- Every roll (rarity, species, weight, mutation, gacha, aura procs) uses a server-side `Random` and happens at request time. The client is never asked what it rolled or what it owns.
- Clients send intents only, through `RemoteFunction`s declared in `Net.luau`. Every handler: rate-limit, check the profile is loaded, type-check each argument, check ownership/affordability, then mutate. Handlers return `{ ok, error?, ... }`.
- Gold, creatures, rods, baits and pond slots change only inside server services. Spend through `DataService.TrySpendGold`.
- The reeling minigame runs on the client; the server validates the result (session exists, single use, Biting state, not faster than `Rarities.MinReelTime`).
- Systems that react to play (quests, leaderboards, later analytics) never get called directly. Gameplay services call `GameEvents.Fire(player, name, amount, context)` after a validated action, and listeners subscribe with `GameEvents.On`. Add new events to `GameEvents.NAMES` and the list at the top of `server/Util/GameEvents.luau`; `tools/sim/economy.luau` checks quest events against `GameEvents.NAMES` directly. `AnalyticsBridgeService` turns events into AnalyticsService calls: every Gold grant or spend must fire an event that carries its `gold` or `cost`, or it is missing from the Economy dashboard.
- Persistence is session-locked (`UpdateAsync`), retried, autosaved, saved on leave and `BindToClose`. A failed load kicks the player rather than saving defaults over real data.

**Client-side visual interpolation**
- The server never simulates anything cosmetic. Pond creatures swim on the client along cubic Bezier segments inside each pond's `Water` part; joints animate through `Motor6D.Transform` in `PreSimulation`.
- The client renders only from `ClientState` (StateSync / PondSync) and replicated attributes (`Gold`, `GoldPerSec`, `Plot`, `RodId`, `FishingState`, `Held*` on the Player; `Weather`, `WeatherEndsAt` and `WeatherNext` (the true forecast) on Workspace). It never predicts currency or inventory.
- Anything every player should see about another player (their rod, their line, the fish they are carrying) is drawn by each client from that player's attributes. The server never creates parts for it.
- Build creature models only through `Visual/CreatureModel` and item icons only through `UI/ModelPreview`, so a creature, rod or bait looks the same in the pond, in hand and in every menu. Both fall back to a stand-in when an asset is missing.
- Avatars may use `AnimationConstraint` joints instead of `Motor6D`; code that poses character limbs must accept both.
- UI is built in code under `src/client` (no Studio-authored ScreenGuis), so it stays in source control.
- **Phones first.** Layouts are authored for an 820-pixel-tall viewport and scaled by `Kit.AutoScale`. On small or touch-only screens `Kit.IsCompact()` is true: the scale has a floor (`Kit.Compact.MinScale`) and controllers must switch to the compact layout: nothing in the bottom-left (thumbstick) or bottom-right (jump) corners, buttons at least `Kit.Compact.ButtonHeight` tall, secondary panels collapsed behind a toggle. Check every new screen on the smallest phone preset with the `rbx-device-simulator-lua` skill (set the device in Edit mode before starting play; `StopSimulationAsync()` afterwards).

## Contracts between code and Studio-built instances

Game code finds world content by these names and attributes. Change both sides together.

| Instance | Requirement | Used by |
| :--- | :--- | :--- |
| `Workspace.Map` (Folder) | attribute `GreyboxVersion` (4); `Map.HotSprings` holds the Thermal pools; ground level is y = 0; the Abyss is the only drop and is ringed by `Barrier` parts | everything |
| `Workspace.Map.FishingZones.*` (BasePart; `FishingZones` is a Persistent Model) | attribute `Biome` = `"Freshwater"` (river, falls, lagoon), `"Saltwater"` (the Abyss) or `"Thermal"` (`ThermalSprings`, locked until `Prestige.BiomeUnlocks`); player must stand inside (+6 studs) to cast | FishingService |
| `Workspace.Map.Ponds.Pond1..Pond6` (Persistent Model) | attributes `Plot`, `OwnerUserId`, `OwnerName`; child BasePart `Water` = swim volume | PondService, PondVisualController |
| `...Pond<n>` descendant `OwnerLabel` (TextLabel) | sign text, written by the client | PondVisualController |
| `...Pond<n>` ProximityPrompt | attribute `Action = "Bless"` | HUDController |
| `...Pond<n>.Spawn` (BasePart) | where the owner spawns and visitors arrive, facing the water | TravelService |
| `Workspace.Map.TravelPoints.<id>` (BasePart; `TravelPoints` is a Persistent Model) | fast-travel markers named by `Travel.luau` ids (`Hub`, `Freshwater`, `Saltwater`, `Thermal`); arrival faces the marker's -Z | TravelService |
| `Workspace.Map.Vendors.*` ProximityPrompt | attribute `OpenPanel` = `Shop`, `Baits`, `Backpack`, `Rods` or `Pond` | HUDController, WaypointController (guide beam: `Backpack` = Appraiser, `Shop` = Rod Shrine) |
| `ReplicatedStorage.Assets.Creatures.<Biome>.<SpeciesId>` (Model; biomes `Freshwater`, `Saltwater`, `Thermal`) | VoxelMorph rig standard below | CreatureModel |
| `ReplicatedStorage.Assets.Rods.<RodId>` (Model) | points along -Z; `PrimaryPart` = `Handle` (only anchored part, has a `Grip` attachment); exactly one Attachment named `Tip` at the far end; optional `Reel` part joined to Handle by a Motor6D named `Reel` (spun about X) | FishingVisualController, ModelPreview |
| `ReplicatedStorage.Assets.Baits.<BaitId>` (Model) | `PrimaryPart` = `RootPart`; fits a 1.6-stud cube | ModelPreview |
| `ReplicatedStorage.Assets.Props.Bobber` (Model) | `PrimaryPart` = `RootPart` at the waterline; Attachment named `Line` on top | FishingVisualController |
| Player attributes `HeldUid`, `HeldSpecies`, `HeldWeight`, `HeldMutation`, `HeldSeq`, `HeldFromCatch` | set together by the server (all nil when nothing is held); `HeldSeq` bumps on every change | ShowcaseService, HoldVisualController, HUDController |
| `Workspace.Map.Decor` descendants | attributes `AmbientBob` (studs), `AmbientSway` (degrees), `AmbientOrbit` (studs radius), optional `AmbientPeriod` (s) on a Model/BasePart; `NightLight = true` on Light instances | AmbientController |
| Player attributes `RodId`, `FishingState` (`Idle` / `Waiting` / `Biting`) | set by the server; drive rod, line and bobber visuals for every player | FishingService, FishingVisualController |
| Workspace attributes `Weather`, `WeatherEndsAt`, `WeatherNext` | set by WeatherService; `WeatherNext` is the id that starts at `WeatherEndsAt` (rolled when the current weather starts, so the forecast is always true) | WeatherVisualController, HUDController (forecast chip) |
| Player `leaderstats` (`Best Catch` NumberValue kg, `Gold Earned` IntValue) | maintained by LeaderboardService for the built-in player list | Roblox player list |
| Workspace attributes `LiveEvent`, `LiveEventEndsAt`, `LiveEventKind`, `LiveEventSpecies`, `LiveEventBait`, `LiveEventNext`, `LiveEventNextAt`, `LiveLuck`, `LiveGold`, `LiveMutation`, `NextUpdateAt` | set by LiveConfigService from ConfigService (`EventCalendar`, `UpdateSchedule`); nil = none; server time | LiveEventController |
| Workspace `WeatherEvent`, `StormSummonReadyAt` | source of the running weather event (nil on the normal chain); next co-op summon time. Weather events go through `WeatherService.StartEvent(id, seconds, source)` (priority Dev > LiveEvent/UpdateBoost > others) and keep `WeatherNext` true | WeatherService, CoopService, SocialController |
| Player attribute `HudQuestsMode` (`"Popup"` / `"Sidebar"`) | set once per session by LiveConfigService from the ConfigService key `HudQuestsMode` (per-player snapshot, so an experiment on that key assigns it; players past the guide get the published value without enrollment); nil until assigned, read as `"Popup"` | SidebarController, AnalyticsBridgeService (funnel / guide-reward custom field) |
| Player attributes `FriendBonusPct` (friends + party), `PartyCount`, `RideAlongLuckPct`, `RideAlongLuckUntil`, `CoopAnglers`, `CoopSummonProgress`, `IndexTitle` | set by SocialBonusService / CoopService / IndexService | HUDController, SocialController |
| `GetCatchOdds(biome, baitId?)` -> `{ ok, biome, baitId, weather, odds, baseOdds, species, modifiers }` | read-only; built from `FishingService.BuildRollContext` (the cast's own context, composed by `Creatures.ComposeRollContext`) and `Creatures.GetCatchOddsReport`; `odds` / `baseOdds` are percent per rarity, `species` the in-season ids per tier (equal split); omitted `baitId` = equipped bait, `""` = bare hook; refuses unknown biomes, Thermal before Tide 1 (`reason = "BiomeLocked"`), unowned or wrong-water bait (`"BaitMismatch"`); one call per second; `economy.luau` asserts the odds equal `Creatures.GetRarityOdds` and sum to 100 | FishingService, HUDController (Baits / Index tabs), UI/CatchOdds |
| `Bite` payload `motion`, `combo`, `assisted`; `ReelFinish(castId, success, perfect?)` | server builds the reel (Config/ReelProfiles + ReelMastery); every reel opens with a `ReelMastery.Settle` (0.5 s: zone and fish centred, bar frozen), so a Perfect is accepted only if MinReelTime + Settle <= elapsed <= MinReelTime + Settle + 2 s (`ReelMastery.PerfectWindow`); the plain-catch floor stays MinReelTime x 0.85 | FishingService, ReelController |
| `SoundService.Music` | AudioPlayer per mood -> `MusicBus` AudioFader -> AudioDeviceOutput (Audio API); tracks in `Audio.Music` | AudioController |
| `ServerScriptService.OpenCloud` (optional, Creator Store package) | `V2.UserNotification`, used only when `Social.Notifications.SendEnabled` | NotificationService |
| Player attributes `TideLevel`, `RodSkin`, `AnglersClub` | set by PrestigeService / MonetizationService (`RodSkin` only while entitled; every client tints that player's rod from it) | HUDController, FishingVisualController |
| Snapshot `prestige` (level, Pearls, pending, upgrades, canReset) and `GetStore` (items, ownership, `randomOffered`); PondSnapshot `goldAura` | built by the server; the client never decides eligibility or price | TidePage, StorePage, PondVisualController |
| Streaming model modes | `Ponds.*`, `FishingZones`, `TravelPoints` Persistent; each Vendor and animated Decor / NPC model Atomic; cliff and forest decor SLIM (beta). Client code reaches characters through `Lod.CharacterRoot` and world parts through `Lod.InWorld` | ApplyStreaming, BuildGreybox, BuildEnvironment, every controller |
| Fishable water (river, lagoon, Abyss, hot springs) | `CanCollide = false` and queryable, so the bobber raycast can tell water from ground; pond water, rails and barriers are `CanQuery = false` | FishingVisualController |

If the map is missing, casting falls back to the equipped bait's biome and ponds work without visuals, so systems stay testable in an empty place.

**Creature pipeline.** All 30 species have authored rigs. `tools/studio/BuildCreatures.luau` holds 29 of them as data (the Abyssal Angler is hand-built): each is a `fish{...}` spec (proportions for the standard bones plus `extras` voxel lists for its silhouette), authored in design units and auto-scaled so the model length equals the species' `length` in `Creatures.luau`. To add or restyle a creature, edit its spec, run `lune run tools/studio/dryrun.luau` (validates bones, joint pivots and length against the config), run the script through Studio MCP, then look at it in a playtest pond with `DevCommand GrantCreature`. Hand-authored models are never overwritten (the script only replaces models it generated).

**VoxelMorph rig standard** (GDD §6, `reference/visual assets.jpeg`; reference implementation `tools/studio/BuildAbyssalAngler.luau`):
- Model named by species id (`AbyssalAngler`), `PrimaryPart = RootPart`. Faces **-Z**. Authored at 1.0x; the client applies `ModelScale = ratio ^ 0.65`, and the species' `length` in `Creatures.luau` must match the model.
- `RootPart`: invisible, the only anchored part, holds an `Attachment` named `AuraAttachment`.
- Bone parts are direct children of the Model: `Body`, `Head`, `Tail`, `LeftFin`, `RightFin`, `DorsalFin` (required), plus optional `Jaw`, `TailFin`, `Tail2`, `Tail3` (serpentine bodies), `Lure`.
- One `Motor6D` per bone, named after its `Part1`, parented to its `Part0`, with `C0`/`C1` at the hinge point. Chain: `RootPart>Body`, `Body>Head`, `Head>Jaw`, `Body>Tail`, `Tail>[Tail2>Tail3>]TailFin`, `Body>fins`, `Head>Lure`.
- Decorative voxels are children of their bone, joined by `WeldConstraint`. Nothing collides.
- Neon parts are authored glow and are skipped by mutation tinting; parts under `*Fin` bones and `Lure` take a mutation's neon colour.

## GDD deviations (and why)

| Area | GDD | Implemented | Reason |
| :--- | :--- | :--- | :--- |
| Slot prices | 500 / 2.5k / 12k / 60k / 250k | GDD prices x `PondConfig.PriceScale` (150), and from slot 6 on also x `PondConfig.LateGrowth` (1.9) per slot: 75k / 375k / 3.42M / 32.5M / 257M (150x alone: 75k / 375k / 1.8M / 9M / 37.5M) | Sim: at GDD prices a starter-rod player buys all five Gold slots in ~9.5 min; GDD targets 5-10 min for slot 4 alone. 150x fixed the early pace (slot 4 ~4 min, 5 ~8 min, unchanged since), but income grows ~5x per slot plus every rod, so slot 8 fell at ~1.2 h and the whole Gold ladder at ~1.3 h (`longhorizon.luau`). Phase 1.4 (`reports/Reel It In improvement plan.md`) adds the late growth (Pecorella: costs must outgrow income): `longhorizon.luau` at 85% reel, slots first: slot 6 ~19 min, 7 ~52 min, 8 ~2.3 h (target >= 2 h); `economy.luau` starter rod only: slot 8 ~3 h. |
| Weight roll | uniform 0.5x-4.0x, 0.5% Colossal 5.0x-8.0x | 0.75x-6.0x skewed (`u^1.9`), 1.5% Colossal 7.0x-12.0x; rod Weight stat flattens the skew | Bigger rolls and a higher Colossal range/chance make catching feel more rewarding while keeping rod Weight meaningful below the 6.0x cap. |
| Reel bar & rod progression | Tidebreaker +15%, Chronos +10%, others 0% | Base `zoneSize` bumped (+0.04 per tier), cap raised to `0.72`, progressive `barSizeBonus` across every rod tier (0% -> +10% -> +22% -> +30% -> +42% -> +55%) | Makes reeling feel fairer and guarantees every higher-rarity rod feels tangibly better on the bar. |
| Catch celebration auto-stow | unspecified | Fresh catches auto-stow after 2.2s (`ShowcaseService`) so the rod re-equips; manual "Show Off" stays held | Removes friction between casts while preserving social flex for chosen fish. |
| Luck | "Effective rate = base x luck" | weight x `luck ^ luckScaling` per tier (0 Common ... 1 Epic+) | Linear luck at 5x would push rare tiers past 100%. Sim: 5x luck gives Mythic 0.91%, Legendary 5.2%. |
| Rod "+X% Mutation" | unspecified | relative boost to every mutation chance | Additive percentage points would make top rods mutate almost every catch. |
| Bait biome | "forces" a biome | strict biome restriction: equipped Freshwater baits only work in Freshwater, Saltwater baits only in Saltwater (The Abyss), and Starlight Roe works anywhere; incompatible equipped bait blocks the cast with a clear prompt instead of silently swapping; bare hook (0.75x luck) is allowed only when equipped bait count is 0; a refused cast returns `reason` plus `suggestedBait` / `suggestedTravel`, and the client offers a one-tap fix (equip, bare hook = `Equip("Bait", "")`, or Go fish) | Makes the two biomes and bait selection mechanically meaningful and visible (equipped bait dangles from the rod tip) while keeping a 0-gold soft-lock impossible. |
| Fish Index & settings | not in GDD | Fish Index / Bestiary tab with 6 completion milestones (Gold, premium baits, up to +20% permanent Luck, Free Rod Pull), Backpack sort/filter + `EquipBestPond`, and persisted `PlayerSettings`. Milestone Gold pays max(flat, pond income x `incomeSeconds`): 60 s for 3 species up to 600 s for all 12 (flat 10k-500k kept as the floor) | Adds completionist meta-progression, reduces inventory friction, and supports accessibility/performance preferences. The flat Gold alone was under a second of income after hour one; Bestiary completion lands at ~4 h in `longhorizon.luau`. |
| Bioluminescent / Void-Touched unlocks | "Deep Bait", "Void Bait" (not in roster) | Squid Ink Capsule and Abyssal Trident unlock Bioluminescent by day; Starlight Roe and Chronos unlock Void-Touched | Maps the conditions onto baits and rods that exist. |
| Gacha / bait prices | none given | Gold rod pull = min(100M, 25k x 1.06^n), n = Gold pulls bought (`profile.rodPullsBought`; free and Robux pulls don't count); 10-pull = next 10 prices less 10%; pity Epic+ in 40; crate 20k, premium bait 15k per 5 (first pass: flat 25k pull, 225k for 10) | The flat 25k pull was under a second of income at hour one: a greedy player made ~280 pulls and owned the Mythic rod at ~1.2 h. Pull 1 is still 25k. `longhorizon.luau` (85% reel, slots first): Mythic median 8.8 h at the default seed, ~10-13 h over 200 runs x 40 h (p25 ~3.5 h, p90 ~35 h; odds unchanged, ~0.31% per pull); from hour 4 to 10 the next pull costs 4-6 min of income. The 100M ceiling (reached at pull ~143) keeps the Mythic reachable for unlucky players instead of walling them out. Odds are published in the shop UI; needs live tuning. |
| Rod fusion | duplicates only (30 per rod for ★5) | Gold can also buy one shard at a time: 20k x 3.5^(rarity tier) x 4^(stars - 1) (`Rods.Fusion`); all six rods to ★5 costs ~17.2B Gold (first pass: 10k x stars x rarity order, ~20.6M in all) | Deterministic path for unlucky players. The first pass cost less than slot 8 and was gone by ~1.3 h; now the per-star stage cost grows 8x per star and 3.5x per rarity, ~11 h of hour-10 income in all, while a Common ★1 shard is still 20k. |
| Merchant featured deal | not in GDD | `Baits.Merchant`: one non-starter bait 20% off, rotating every 15 min, 3 bundles per player per rotation, Gold only | A reason to check the shop between casts without paid urgency: the deal is Gold-priced and the timer is the real rotation. |
| Offline earnings | not in GDD | 25% of pond income for up to 2h away | Return hook for a tycoon loop; capped so idling never beats playing. |
| Poaching | optional | config only, `Enabled = false` | Designed as a non-destructive siphon; not built until it can be playtested. |
| World layout | hub island + ocean pier, ponds on a ring over the sea | "The Basin" from `reference/revised map.jpeg`: solid ground ringed by cliffs, The Falls and a river (freshwater), the Abyss hole (saltwater), three sunken ponds each side, a straight boardwalk from the hub to every pond | The first layout made players fall into the sea and walk around a ring to reach the hub. Solid ground removes the fall problem; `dryrun.luau` proves every pond, vendor and travel point is walkable from the hub and that the Abyss is fully railed. |
| Spawn + travel | not in GDD | players spawn at their own pond; Travel menu (My Pond, Hub, River, Abyss, neighbours' ponds) with a 3s cooldown, blocked while a line is out; anyone who gets into the Abyss is returned to their pond | The map is ~480 studs across; finding your pond and getting back to the fishing spots must be one click. |
| Showing off | "flex" is a design pillar, no mechanic given | a catch leaps into your hands; "Show Off" in the Backpack carries any unslotted creature at its true size (small ones at the chest, big ones overhead) with a name / rarity / weight card, visible to everyone | Makes weight and rarity socially visible outside your own pond. |
| First reels | one reel zone per rarity tier | `Rarities.BeginnerAssist`: +50% catch zone on a player's first landed catch, tapering to 0 by catch 10 (the 0.72 cap and the anti-cheat minimum reel time are unchanged) | First-session bounce is the costliest exit on Roblox (under 60 s / 61-180 s are ranking penalties); Stardew's designer said its minigame "starts out too hard". Only landed catches use the assist up. |
| Lost fish | bait consumed per cast | Common bait (Earthworm, Krill Paste) is refunded when a bite is Failed, Expired or TimedOut; any bait is refunded when a cast is cancelled before the bite; nothing on a Rejected (too-fast) reel. Ceiling: `Rarities.RefundsLostFishBait` | Losing the fish is the penalty, not the bait. Premium bait is not refunded because the bite reveals the rarity, so a refund would let players drop every non-Mythic bite and reuse one Starlight Roe forever. |
| Full backpack | 30 cap refuses casts | casting works when full; an overflowing catch auto-sells the cheapest unlocked, unslotted, not-held creature (backpack plus the new catch) at the Appraiser price and fires `AutoSell` (not `Sell`, so quests ignore it); the cast is refused only if every backpack creature is locked | Removes a management interrupt from the core loop (plan 1.7) without selling the player's chosen fish. |
| Guide presence + goals | not in GDD | Deckhand Wren stands at the player's own pond until the guide is done, each guide step has a one-tap action and a waypoint target (all 7 steps), handbook pages auto-open the first time a system is opened (judged from server state, once per session), and a NEXT GOALS block (next purchase with Gold to go and ETA, nearest Index milestone) follows the guide | Spawn-to-first-catch target is under 60 s, and players need a visible next goal after the 7-step guide runs out (plan 1.1, 1.3). |
| Leaderboards | HUD reference only | all-time Heaviest / Gold Earned / Mythics boards, Friends filter on Heaviest (`GetFriendsWhoPlayedAsync` + `BatchGetAsync`), and leaderstats | Progress as social currency; friends boards give a reason to come back and compare (plan 1.6). |
| Mutation Index | none | 12 species x 6 mutation cells plus a Colossal mark each; Bronze/Silver/Gold at 2/4/6 cells give +0.5/+0.5/+1% permanent Luck per species (+24% grid; all Index Luck capped at +50%, `MutationIndex.PermanentLuckCap`); 7 titles on the `IndexTitle` attribute; personal-best and new-cell toasts; per-species conditions in the Index | Collection ran out by ~hour 2; plan 2.1 asks for status that outlives the unlocks without Gold. `economy.luau`: full Index = x1.32 Mythic odds (under a Rare rod's x1.5); `longhorizon.luau` with/without (`--noindex`): no measurable pacing change. |
| Reel mastery | one reel per rarity tier | species movement personalities (`Config/ReelProfiles`, strength 0.4 Common to 1.0 Legendary+, fish speed within +/-20% of the rarity base); Perfect (never left the zone) +3% weight, +1% per combo step, max +7%, capped at 6.0x for non-Colossals; `reelAssist` setting (+25% zone, x0.75 speed and drain, half Perfect reward); catch reveal escalates by rarity (Commons unchanged at 0.8 s) | Plan 2.2/2.7: reward skill without gating the collection (Stardew's Perfect). `longhorizon.luau --perfect 0 / 0.3 / 1`: slot 8 2.5 / 2.5 / 2.4 h. No sourced retention data, so values are placeholders. |
| Live ops | none | ConfigService `EventCalendar` (UTC windows, weather override, featured species/bait, luck/gold/mutation 1-3x, effective capped at 5x) and `UpdateSchedule` (default Saturday 14:00 UTC with a Storm hour before it); the live Gold multiplier now scales every activity source (pond, offline, sells, auto-sell, quests, daily) but not Index milestones | Plan 2.3: a weekly beat with truthful countdowns. `economy.luau` 28-day walk: 0 forecast misses in 4,355 transitions; the Storm hour moves Storm from 12.5% to 13.0% of server time. The "next update" countdown is honest only if updates ship on the slot: set `UpdateSchedule.enabled = false` in weeks without one. |
| Login ladder | 7-day streak that resets after 48 h, Day 7 Free Rod Pull | never resets (a missed day just doesn't advance); repeating 7-day week, Gold = max(flat, income x 45-300 s) x (1 + 0.10 per week, max 1.5x); Day 7 "Captain's Chest" of premium bait instead of the pull | Plan 2.6: "having to" play predicts tension. `economy.luau`: 28 claims = 10.3% of 28 sessions' pond income (target 5-12%); a week of floors (67.5k) stays under the first Gold slot. |
| Co-play and referral | passive friend bonus (+5% each, cap 25%) | +5% per friend and per party member (`Player.PartyId`), combined cap 30%; Mythic/Colossal catches give players within 60 studs +15% Luck for 60 s; 3+ anglers in one zone for 20 s summon a 4 min Storm (30 min server cooldown); Friend Referral pays both players on the invitee's first catch (invitee 15k + 5 Glowing Firefly, inviter max(25k, 10 min income) + 1 Starlight Roe, 20 per inviter) | Plan 2.4: co-play days are a ranking signal. `social.luau`: worst-case social Luck x1.495 (under a Rare rod's x1.5); ride-along uptime 26% in a full server (36% at the first draft's 90 s); summons can lift Storm to at most 25.8% of server time; slot 8 at the 30% cap 141 min (>= 2 h). |
| Experience Notifications | none | opt-in card after the first offline payout or a Rare+ catch (once per session, once per 30 days, only when `CanPromptOptInAsync` allows); launchData routes to pond or zone; sending (vault-full notice, one per user per day) is built but off (`Social.Notifications.SendEnabled = false`) | Plan 2.5. Policy: 13+ only, opt-in, no false urgency, never gates progress. Needs Creator Hub setup first (see "Not built yet"). |
| Cast/reel body pose | plan 2.7: Animation Graphs | procedural pose layer (`CastPoseController` + `Config/CastPose`): offsets multiplied into Motor6D / AnimationConstraint `Transform` in PreSimulation on top of Animate, for every player within 110 studs | No authored animation asset exists and none can be uploaded from this pipeline; swap-in steps are in `Config/CastPose.luau`. |
| Quests | HUD reference only | a 7-step guide chain (catch, place, sell, gacha, expand) plus 3 random daily quests; rewards are granted automatically and pay the larger of a flat amount and N seconds of pond income, with premium bait on the harder ones | Gives new players a next step at all times and keeps rewards meaningful as income grows. Guide steps count lifetime totals, so doing a later step early is never wasted. |
| Server Best Catches | HUD reference only | each player's heaviest catch this server session, top 5, in memory only; shown in the Leaderboards window's "This Server" tab | Social flex board; not persisted. It is a ranking, not a quest, so it left the quest list (decision D3 in `reports/HUD content and popup panels.md`). |
| HUD quests | HUD reference only (an Active Quests sidebar, open at rest on desktop) | quests behind a QUESTS button (dailies progress "1/3" plus a Coral badge counting quests completed since the pop-up was last opened; "DONE" stamps inside; the reset time in plain Mist), the guide step pinned on screen on both layouts and handed to the top NEXT GOAL after the guide; QUESTS, trophy, card action and pop-up close at `Kit.Compact.TouchFloor` (62 design px, 44 pt) on phones. A/B flag `HudQuestsMode` ("Popup" default, "Sidebar" = the old docked list under the pinned card) via a ConfigService experiment; the onboarding funnel and guide rewards carry the arm as CustomField01 | `reports/HUD content and popup panels.md`: the guide is working memory and must stay in view (Andersen et al., CHI 2012: context-sensitive help +40% levels; an on-demand help button cut play 15%), while dailies are an occasional check that top collecting games keep behind a button. Desktop used to run a different onboarding design from phones; the flag measures the change on guide completion and D1 instead of assuming it. The badge reports a fact and never pulses (ICO Children's Code nudge guidance). |
| Weather / day-night | implied by mutations | `WeatherService` + `Config/Weather.luau` + `WeatherVisualController`. Chain: a 9-13 min Clear spell, then one event (Rain 60% / Storm 40%, 4-6 min each), then Clear again; the next weather is rolled when the current one starts and published as `WeatherNext`. Rain 1.5x mutations / +12% Rare+, Storm 2.5x / +35% Rare+ (was 2.0x / +25%), Storm-Charged 6%/15% | The old no-repeat chain kept Rain + Storm on ~71% of server time (Clear 29 / Rain 43 / Storm 28%), so storms were routine. Now (`Weather.TimeShares`, asserted in `economy.luau`): Clear ~69 / Rain ~19 / Storm ~12%; a ~16 min cycle, so a 17-35 min session sees one or two events, and a richer storm about every 40 min. The pre-rolled forecast is always what happens. |

| Prestige | none | "Tide Reset" (`Config/Prestige`): needs all 8 Gold slots; clears Gold, bought slots and every creature; keeps rods, baits, both Indexes, stats and Robux slots; pays Tide Pearls = floor(sqrt(Gold earned this run / 1M)) for 4 permanent upgrades (income +10%/level to 25, sell +10% to 10, offline +20% rate / +25% time to 5, reel zone +5% to 4); no Luck upgrade; Tide 1 opens the Hot Springs | Plan 3.1: a second loop after slot 8. `prestige.luau`: first reset ~2.8-3.0 h for ~21 Pearls; run 2 reaches slot 8 in ~1.07 h vs 2.4 h (ratio 0.42-0.47, target under 0.5 so a reset feels fast, not free). Luck stays out so Pearls never touch the rod gacha's odds. |
| Roster and seasons | 12 species | 30: 12 per starting water (6 new each: Reed Loach ... Maelstrom Kraken) plus 6 Thermal (Sulfur Sprat ... Sunforge Coelacanth); Bramble Sturgeon and Aurora Jelly rotate (`Config/Seasons`: in 7 days of every 14, offset a week, on the Saturday 14:00 UTC update beat), every rotating species shares its pool with a permanent one | Plan 3.2: collection ran out by hour ~2. `longhorizon.luau`: all 24 starting species at ~7.6 h. Seasonal species are never out more than a week, so no milestone is ever locked behind a rotation. |
| Index milestones (Phase 3) | Fish Index: 6 fixed milestones | goals derived from the starting waters (DiscoverHalf, DiscoverMost, CompleteAll = all 24) plus ThermalMaster (+5% Luck, all 6 Thermal); milestone Luck +25% in all. Mutation Index grid Luck is a fixed 0.24 budget split by tier share (0.25/0.25/0.5), so 30 species do not raise it; all Index Luck still capped at +50% | Adding species must not inflate Luck. Ids renamed: `Discover9` -> `DiscoverHalf`, `CompleteAll12` -> `CompleteAll` (existing claims of the old ids no longer match). |
| Thermal baits | none | Vent Shrimp (50 Gold per 10) and Mineral Geode (15k per 5), sold at the bait counter only (not in the Bait Crate, so crate odds are unchanged) | A Tide 1 player needs a bait for the new water without the crate odds moving. |
| Monetization | none | policy first (`Config/Monetization`): Angler's Club subscription (cosmetics + daily Common bait), Pond Expansion I / Master Aquarium passes (+2 slots each, Gold Aura), 3 rod-finish passes, a rewarded ad that pays the last offline payout again; nothing sold for Robux grants Gold, Luck, odds, travel or space; Robux shrine pulls are built (odds, pity, PolicyService gate that fails closed) but `SellRandomItems = false`; every id is 0 until created in Creator Hub | Plan 3.3. `economy.luau` audits the catalog and checks the disclosed odds against `RollPull`. Selling Luck-bearing rods for Robux is a policy decision left to the owner. |
| Rarity colours | Uncommon blue (64,156,255), Rare green (72,214,104), Legendary 255,176,46, Mythic red (255,72,88) | Uncommon green (88,212,96), Rare blue (56,150,255), Legendary orange (255,150,36), Mythic rose-magenta (255,70,170) with an animated prismatic rim in the UI; every rarity also shows its name and a pip count (1-6) | UI redesign (`reports/Reel It In UI redesign.md`): players arrive knowing the grey-green-blue-purple-orange ladder, Mythic red collided with every alert (red now has one job, Coral), and Legendary sat next to the Gold-currency yellow. Colour never carries rarity alone (Game Accessibility Guidelines). Mutation badge colours (`Mutations.badge`) were moved off the rarity hues for the same reason (Golden 230,200,90; Storm-Charged 240,240,150; Void-Touched 60,40,80 with a light rim). Display only; odds and values unchanged. |
| Mobile performance | none | `Config/Performance` + `Visual/Lod`: pond fish LOD at 70 / 150 / 260 / 320 studs (fins, tail, path rate, hide), low-end profile (phones, low quality) implies Low VFX, MicroProfiler scopes `RII.*`; instance streaming on; 2 cliff-top pines cut (48 -> 46) for the Hot Springs part budget | Plan 3.5. Distances come from a 1-pixel screen-size rule (comment in `Performance.luau`); not yet profiled on a device. |

## Not built yet

Creator Hub task (needs the published game): register the `TotalGold_v1` OrderedDataStore (integer, keyed by `tostring(UserId)`) as the active leaderboard to get the player-list Friends/Global tabs. Creator Hub setup for Phase 2: Referral Rewards banner (Engagement > Referral Rewards); an Experience Notification string from `Social.Notifications.Messages.PondVault.text` with its asset id in `messageId`, the Creator Store Open Cloud package at `ServerScriptService.OpenCloud`, then `SendEnabled = true`; paste an `EventCalendar` into Configs when an event is planned. Featured species/bait in live events are display-only (no odds or price effect yet). No HUD Invite button (`SocialController.PromptInvite()` is ready) and no trigger for the `FriendRecord` notification. Nothing renders the `IndexTitle` attribute in the world yet. A persisted "handbook page seen" flag (today handbook pages can reappear in a later session if the player opened a tab but never acted).

Creator Hub setup for Phase 3 (the owner's call; nothing was created): the two pond passes, the three rod-finish passes, the Angler's Club subscription and the rewarded-ad product, with their ids pasted into `Config/Monetization`; the Experience Questionnaire updated for the subscription and ads; Robux shrine pulls only if `SellRandomItems` is turned on (products, questionnaire, Player Emulator test). The Travel menu shows the Hot Springs button before Tide 1 (the server refuses it with a clear message; no lock icon yet). SLIM and streaming are unprofiled on a real phone. An authored Animation Graph for the cast/reel (a procedural pose stands in); poaching and pond locks; music tracks are APM Creator Store picks (`Audio.Music`) not yet auditioned; no catch or gacha music stingers. Creature, rod and bait models are a first design pass (blocky, 8-64 parts each): finer voxel detail and per-species idle animations are still to do.
