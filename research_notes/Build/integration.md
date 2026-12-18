# Retention build: integration pass

Branch `worktree-agent-ad48aea0180c23ade`, fast-forwarded to `feat/audit-fixes-retention` (`2012e8f`) first, then one commit (plus this handoff). Not pushed. Inputs: the "left for the integrator" / "requests" sections of `step0_stubs.md`, `groupA_social_shoals.md`, `groupB_first_session.md`, `groupC_long_loops.md`.

Out of scope (the economy agent works on them in parallel, untouched here): Config numbers, GachaService, PondService, PrestigeService, DataService migration, PondVisualController, pity / odds UI, `tools/sim`.

## Checks run (all clean)

- `rojo sourcemap default.project.json -o sourcemap.json`
- `luau-lsp analyze --sourcemap sourcemap.json --definitions <globalTypes.d.luau> --base-luaurc .luaurc --no-strict-dm-types src`: no errors.
- `selene src`: 0 errors, 0 warnings.
- `stylua` on every changed / new file (`stylua --check` passes on them).
- `lune run tools/sim/economy.luau`: "All config checks passed." (includes 7b's vocabulary check).
- `lune run tools/test/datasession.luau`: "All session checks passed."
- **New: every file under `src/` compiles with Lune's Luau compiler** (`luau.compile`, script below). Before this pass `HUDController.luau` failed it.
- A throwaway Lune script (not committed) loaded `Config/GearStyles` through `tools/sim/loader.luau`: 12 styles, ownership truth table, and 45 changed strings (Travel, Quest titles, style names and hints) free of the forbidden words.

Nothing was run in Studio (the brief ruled it out). Everything below is **untested in a playtest**; the checklist is at the end.

## 1. Quests pop-up: LOGBOOK & EXPEDITIONS (`SidebarController`)

- A fourth section under DAILY QUESTS, "LOGBOOK & EXPEDITIONS", built like the others (`section(...)`, LayoutOrder 4), so it shows in the pop-up and in the docked "Sidebar" variant alike.
- Two rows, built with the NEXT GOALS row builder (`buildGoalRow(parent, index)`, now taking its parent), so they get the same phone sizes (`Kit.Compact.ButtonHeight` action, `TOUCH_FLOOR` rules unchanged) and the Lagoon "navigate" button:
  - **Angler's Logbook** (`Glossary.Logbook`): count = pages filled `n/30`; bar = stamps toward the next page; detail = `120 / 240 stamps to page 8 · weekly goals 2/5` (past page 30: "to a bonus page"). OPEN -> `LogbookPage.Open()`.
  - **Expeditions** (`Glossary.Expeditions`): `Expeditions.NextStep(snapshot)`; bar = its progress, count = percent; detail = `<step title> · <NextStep detail>`; every open chain finished -> "Every open expedition is finished.", bar full, "DONE". OPEN -> `ExpeditionPage.Open()`.
- Data: only `snapshot.logbook` (LogbookService view), `snapshot.expeditions` and `snapshot.prestige.level`, through the same pure helpers GoalTracker uses (`Logbook.PagesFor`, `Expeditions.NextStep`). Rendered on every `ClientState.OnState`.
- Hidden until the guide is done (`GoalTracker.GuideComplete`) and while `snapshot.logbook` is missing, the same rule as NEXT GOALS, so a first session sees only the guide and the dailies.
- The pages now load through normal requires (`UI/LogbookPage`, `UI/ExpeditionPage`); the guarded `openOptionalPage` lookup from before Group C merged is gone. NEXT GOALS' `Logbook` / `Expedition` actions open them directly too. (GoalTracker still uses its own guarded `optionalHelper`; harmless, left alone.)

## 2. Economy dashboard (`AnalyticsBridgeService`)

Audit: every `DataService.AddGold` call in `src/server` was matched to the GameEvent fired beside it, and every event that carries `gold` against `sourceFor`. Two were missing, both Group C's:

| Event | Transaction type | SKU |
| :--- | :--- | :--- |
| `LogbookPage` | Gameplay | `LogbookPage` |
| `ExpeditionStep` | Gameplay | `Expedition_<chainId>` (`Expedition_River`, ...) |

Already mapped and unchanged: Sell, AutoSell (incl. the Auto-Appraiser), PondIncome, DailyClaim, OfflineEarnings, QuestReward, IndexClaim, IndexDiscovery, RodRefund, ReferralReward (both roles), AdReward, ShoalHaul, AdminGrant, RobuxPurchase, and the Tide Reset Seed Purse (logged inside the TideReset branch). No other Gold source exists.

Custom events added for the non-Gold beats: `LogbookWeeklyGoal` (goalId), `SecretCompass` (biome), `ChallengeTideStart` (ruleId), `ChallengeTideComplete` (value = Tide level, ruleId).

## 3. Gear styles: equip UI, remote and bobber / line rendering

Ownership existed (`profile.logbook.cosmetics`; Challenge trims derived from the rule's title) with no way to wear anything. Built:

- **`Config/GearStyles.luau` (new):** one list of wearable styles: the 9 Logbook season pieces (from `Logbook.Cosmetics`) and the 3 Challenge Tide trims (from `Prestige.ChallengeTides.Rules`, the three One Water rules share one). `Get`, `KindFromValue`, `Owns(id, cosmetics, titles)`, `FromAttribute(player, kind)`, the Player attribute names, `EquipRateSeconds = 0.5` (the EquipTitle limit). Challenge trims had no colours, so display colours live here (weathered iron, driftwood, sage stone; off the rarity hues).
- **Remote `EquipStyle(kind, styleId) -> { ok, kind, equipped }`** (Net, handled in `LogbookService`): rate limit -> profile loaded -> kind must be `Bobber` / `Line` / `PondTrim`, id a string of 64 chars or less -> the style must exist, be that kind and be owned -> save. `""` takes the kind off. Refusals: "Slow down!", "Still loading your data...", "Invalid request.", "Unknown style.", "You haven't earned that style yet."
- **Save:** `profile.logbook.equipped` (kind -> id), an optional field (`Types.LogbookState.equipped`). No DataService change: DataService keeps the logbook table and repairs only its own fields; `LogbookService` drops unknown, wrong-kind or no-longer-owned styles on load (like `sanitizeCosmetics`). The snapshot view carries `logbook.equipped`.
- **Replication:** Player attributes `BobberStyle`, `LineStyle`, `PondTrimStyle` (style id, nil = default), set on load and on every equip.
- **UI:** a "Gear Style · n/12" section in the Fish Index tab, right after Titles (`UI/StyleRows.luau`, appended by `HUDController.indexRows`). One row per owned style with the Titles pattern: `Wear` (Kelp) / `Take Off` (Lagoon), "WEARING" / "OWNED", a kind pill in the style's colour plus the kind as text, and how it was earned. With none owned, one hint row says where they come from.
- **Rendering (built for bobber and line):** `FishingVisualController` reads the attributes for every player. The bobber's top float takes `colors[1]` and the bottom `colors[2]` (part names from `BuildGear`'s `BOBBER_DESIGN`, plus the stand-in's `Top` / `RootPart`); the line Beam takes `colors[1]`. A style change rebuilds that player's visual, like a rod change (`styleKey` in the rebuild check).
- **Not built:** the pond trim renderer (it belongs on PondVisualController's banks, which the economy agent owns now). The trim is saved and replicated; its Fish Index row says it is "drawn on the pond banks in a later update". Expedition pond decor: a Studio builder task (specs in `groupC_long_loops.md`); not trivial, not started.

## 4. Wording (Config/Glossary vocabulary)

- `Config/Travel.luau` Hub: "The market: Rod Shrine, Bait Shop and Fish Appraiser." (was "Rod Gacha Shrine, Bait Merchant").
- `Config/Quests.luau` daily titles: "Catch 10 fish", "Catch 6 freshwater fish", "Catch 6 saltwater fish", "Catch a mutated fish", "Catch 2 fish at 2x weight or more", "Sell 5 fish" (text only; ids and rewards unchanged).
- `GachaRevealController`: the reveal header reads `ROD SHRINE` / `ROD SHRINE · 10 PULLS` from `Glossary.RodShrine` (was "ROD GACHA SHRINE", player-visible on every pull).
- grep of `src/` for player-visible "gacha" / "creature" / "teleport" after the fix: remaining hits are code identifiers, comments, remote names or attribute names, except these in files the economy agent owns (**not edited, please take them**):
  - `src/shared/Config/PondConfig.luau:339` "+12% chance to hook Rare+ creatures." -> "fish".
  - `src/server/Services/PondService.luau:456, 594, 624` "You don't own that creature."; `:597` "Unlock this creature before selling it."; `:687` "All selected creatures are locked."; `:689` "No sellable creatures selected." -> "fish".

## 5. `SetAway` QA command (welcome-back card)

- `DevCommand SetAway { seconds, gold? }` and `/admin away <time> [gold]` (`5h`, `90m`, `45s`, `2d` or plain seconds; gold takes the usual `k/m/b` suffixes). Sets `ReturnOfflineGold` (nil when no gold given) then `ReturnAwaySeconds` on the Player: the same attributes TravelService writes on join (`Onboarding.Attributes`). Display only: no Gold is paid.
- Validation: seconds a whole number 0..`Admin.MaxAwaySeconds` (30 days), gold nil or 0..`Admin.MaxAwayGold` (1e12, SetOffline's ceiling).
- **Studio only** (not in `Admin.LiveCommands`): the card would show an offline Gold figure the player was never paid. The admin help line says so.
- The card still opens once per session and needs at least 1 real catch (`Onboarding.WelcomeBack.MinCatches`). On a profile with 0 catches the first SetAway marks the card done for the session, so land a fish first.

## 6. Group A requests

- **Opt-in card gated on Presence:** `NotificationService.offerOptIn` now waits for `Onboarding.WaitForPresence(player)` before sending `OptInMoment` (the offline-payout moment fires on join, during a pre-roll ad); a player who never becomes present is not offered this session. The client's wait loop in `SocialController.onOptInMoment` also waits for `Onboarding.IsPresent`. The favorite and context-invite cards already wait 5-10 min into a session, so they were left as they are.
- **ShoalController** now runs from `init.client.luau` (between SocialController and LiveEventController, which reads it); `LiveEventController` no longer calls its Init / Start.

## 7. HUDController register limit

**Finding:** Luau allows 200 locals per function. `HUDController.luau` had 233 top-level locals, and Lune's compiler (`luau.compile`) failed with "Out of local registers when trying to allocate shortCountdown: exceeded limit 200". Group B reported this as pre-existing.

**Fix (behaviour unchanged):**
- 25 tunables used in one or two places moved into a `Const` table (`Const.ZONE_PADDING`, `Const.TRAY_TILE_COMPACT`, `Const.WEATHER_TEXT_INSET`, ...).
- 43 file-private functions used in one to three places moved into an `Fn` table (`Fn.announce`, `Fn.refreshFromState`, the seven tab row builders `Fn.backpackRows` ... `Fn.indexRows`, ...).
- Done with a scripted rename (declaration -> field, every use -> `Const.X` / `Fn.X`, field accesses and other names untouched). Every moved name had been checked to appear only as its declaration plus 1-2 uses, with no shadowing local and no table-key use. A comment above the two tables says to add new tunables and helpers there rather than as top-level locals.
- **Result: 169 top-level locals (was 233), so 31 of headroom.** This pass's own new require (`StyleRows`) is included in that count.

**Verified by compiler, not by eye.** `luau.compile` under Lune over every `.luau` in `src/` reports "All files compile." `luau-lsp` strict analysis is clean. The script:

```luau
-- lune run compile_check.luau <path to src>
local fs = require("@lune/fs"); local luau = require("@lune/luau"); local process = require("@lune/process")
local failed = 0
local function walk(dir)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then walk(path)
		elseif string.sub(name, -5) == ".luau" then
			local ok, err = pcall(luau.compile, fs.readFile(path))
			if not ok then failed += 1; print("FAIL " .. path .. ": " .. tostring(err)) end
		end
	end
end
walk(process.args[1])
print(if failed == 0 then "All files compile." else failed .. " file(s) failed.")
```

Suggestion for the owner: add this as `tools/test/compile.luau` to the "run before done" list, so the limit is caught before Studio.

**Merge note:** the HUD diff touches about 170 lines spread through the file (declarations and call sites). A branch that edits HUDController in parallel may conflict on those lines. Resolve with this rule: a name in the `Const` / `Fn` lists is referenced as `Const.NAME` / `Fn.NAME`.

## Files

- New: `src/shared/Config/GearStyles.luau`, `src/client/UI/StyleRows.luau`.
- Changed: `src/client/Controllers/{SidebarController, HUDController, FishingVisualController, GachaRevealController, SocialController, LiveEventController}.luau`, `src/client/init.client.luau`, `src/server/Services/{AnalyticsBridgeService, LogbookService, DevService, AdminService, NotificationService}.luau`, `src/shared/{Net, Types}.luau`, `src/shared/Config/{Admin, Quests, Travel}.luau`.

## CLAUDE.md rows (not edited here)

**Layout:**
- Config list: add `GearStyles (wearable bobber / line / pond-trim styles: Logbook pieces + Challenge trims, ownership, attributes)`.
- UI list: add `StyleRows (Fish Index "Gear Style" rows: wear / take off earned styles)`.
- SidebarController line: "... the Quests pop-up holds Guide (chain dots + step), Next Goals, Daily Quests, **Logbook & Expeditions (one OPEN row each, after the guide)**".
- DevService line / playtest step 4: add `SetAway` (Studio only).
- Commands block: optionally add `lune run tools/test/compile.luau src` if the compile script is adopted.

**Contracts table, new rows:**

| Instance | Requirement | Used by |
| :--- | :--- | :--- |
| `EquipStyle(kind, styleId)` -> `{ ok, kind, equipped }`; Player attributes `BobberStyle`, `LineStyle`, `PondTrimStyle`; `profile.logbook.equipped`, snapshot `logbook.equipped` | kind `Bobber` / `Line` / `PondTrim`; the style must be owned (`GearStyles.Owns`: Logbook piece in `logbook.cosmetics`, Challenge trim through its title); `""` takes it off; 0.5 s rate limit; unowned or unknown styles are dropped on load; the attributes hold a `Config/GearStyles` id (nil = default look) and every client draws that player's bobber (`colors[1]` top float, `colors[2]` bottom) and line (`colors[1]`) from them; the pond trim is not drawn yet | LogbookService, StyleRows, FishingVisualController, (future PondVisualController) |
| `HUDController.luau` top-level locals | Luau's limit is 200 locals per function; the file is at 169. New tunables go in `Const`, new private helpers in `Fn` | HUDController |

**Admin commands paragraph:** add `away 5h 12k` (Studio only: sets the welcome-back attributes, pays nothing).

**Not built yet:** pond trim renderer (Logbook trims and Challenge trims; attribute `PondTrimStyle`); Expedition pond decor models (`Assets.PondDecor.*`, Studio builder); remove "An equip UI for Logbook pieces", "The Quests pop-up rows" and "The AnalyticsBridge SKUs" from Group C's not-built list.

**GDD deviations:** none (no tunable changed; wording and wiring only).

## Playtest checklist (UNTESTED)

1. `rojo serve`, start play: `[ReelItIn] Server ready`, no script errors. **The HUD loads** and behaves as before: gold pop, weather chip and forecast, daily button countdown, travel flyout, Backpack sort / filter / search / bulk sell, Baits catch-odds sheet, Fish Index, prompts (`Fn.onPromptTriggered`), announcements (`Fn.announce`).
2. Fresh profile: the Quests pop-up has no LOGBOOK & EXPEDITIONS section. `DevCommand CompleteGuide`: the section appears with "Angler's Logbook 0/30, 0 / 240 stamps to page 1 · weekly goals 0/5" and the River / Abyss expedition step. OPEN on each opens its page above the closed pop-up. Same in the `HudQuestsMode = "Sidebar"` docked variant.
3. Finish a daily quest (+100 stamps): the Logbook bar moves. Land River fish: the Expedition count moves.
4. Gear styles, from the Client datamodel:
   - `Net.Invoke("EquipStyle", "Bobber", "MistBobber")` before owning it -> "You haven't earned that style yet."
   - Bad input -> "Invalid request." for `("Hat", "MistBobber")`, `(1, "x")` and a 65-char id; `("Bobber", "MistLine")` -> "Unknown style."
   - Two calls inside 0.5 s -> "Slow down!".
   - Earn the pieces (`/admin weekoffset` plus stamps, or grant through the Logbook pages) and/or a Challenge title. The Fish Index shows "Gear Style · n/12" rows with Wear.
   - Wear the bobber and line: your bobber and line recolour, and a second client sees them too.
   - Take Off: back to red / white and a white line. The attributes go nil.
   - Rejoin: the worn styles persist.
   - Wear a trim: the row says WEARING and `PondTrimStyle` is set (nothing drawn yet).
5. `DevCommand SetAway { seconds = 5 * 3600, gold = 12345 }` after landing one fish: the welcome-back card opens with "5h" and 12,345 Gold. Also check:
   - `/admin away 5h 12k` gives the same result.
   - Bad input is refused: `seconds = -1`, `1.5`, `31 days`, `gold = -5`.
   - On a live server `/admin away` answers "That command only works in Studio."
6. Opt-in card: unchanged in Studio (Presence is Connected at once). On a device with a pre-roll ad, it never shows during the ad.
7. Shoal Runs still work with ShoalController started from the bootstrap: `/admin shoal abyss` shows the chip, ring and gulls.
8. Analytics (debug log): a Logbook page payout logs Economy source `LogbookPage`; an Expedition step logs `Expedition_<chainId>`; a weekly goal logs `LogbookWeeklyGoal`.
9. Words: the Travel panel's Hub line, the daily quest titles, the rod pull reveal header ("ROD SHRINE").
10. Phones (iPhone 7 preset): the new pop-up section's OPEN buttons are full compact height and the rows wrap. The Gear Style rows fit the Fish Index cards.
