# Handoff: chase baits and bait audit (2026-12-12)

Nothing is committed. All work is uncommitted on `main` (`git status` shows it). Full design and evidence: `reports/Epic and Legend bait design.md`.

## Done
- **Chase baits** (`Config/Baits.luau`): Amethyst Lure (Epic, x6 on Rare+), Phoenix Ember (Legendary, Epic floor), Starlight Roe (Mythic, Legendary floor + weight x1.5 + Void-Touched x2). All work in every water. Floors use a capped Luck tilt (`Creatures.Floor.TiltCap`). Supply is Merchant + rewards only (not the counter or the crate). Merchant purchases now persist in `profile.merchant`.
- **Models** built via `tools/studio/BuildGear.luau`; place saved (cloud version 99, before this session's second half).
- **Docs**: CLAUDE.md "Chase baits" row, Bait biome / Gacha / Merchant rows, `docs/GDD.md` section 5.
- **Bait audit (this turn)**: all 9 baits are configured and consumed in `FishingService.handleCast`. Only Mineral Geode (min size 1.25x, Golden x2), Squid Ink (Bioluminescent x2 + unlock) and Starlight Roe (size + Void) touch size or mutations. Amethyst, Phoenix and the commons have none, by design.
  - Moved the rod x bait merge into `Mutations.MergeAffinity` / `MergeUnlocks` (shared) so the sim tests the real code.
  - `FishingService.describeModifiers` now lists minimum size and mutation boosts on the Catch Odds sheet.
  - New `tools/sim/economy.luau` section 6d: per-bait weight and mutation ledger (14 checks).

## Verified
- `economy.luau` passes, `longhorizon --strict` passes, `dryrun_gear` passes, `selene` 0, `stylua` clean, analyzer clean on the edited files after filtering missing-Roblox-global noise.
- Playtest through real remotes: floors hold (22 casts), failed reel spends the bait, pre-bite cancel refunds, counter and crate never sell chase baits, Merchant caps hold, new odds-sheet lines show up, 14 live Roe catches (5 + 9, all 5 of the first batch Legendary) never fell under 1.5x and averaged about 3.6x vs 3.25x in the sim.

## Open
1. ~~Roe size sample~~ **Resolved.** 14 live Roe catches (5, then 9) average about 3.6x vs the sim's 3.25x, lightest exactly 1.50x. The first 5 (4.79x) were luck.
2. Play mode is stopped. `studio_id` changes if Studio restarts; call `list_roblox_studios`.
3. ~~CLAUDE.md not yet updated~~ **Done 2026-12-15**: layout note for economy section 6d, the `Mutations.MergeAffinity` / `MergeUnlocks` convention, the GetCatchOdds `Bait:` line contract, and the audit evidence in the Chase baits row.
4. ~~Visual and phone check~~ **Done 2026-12-15** (Roblox skills loaded, `rbx-device-simulator-lua` followed):
   - All 9 bait models exist in `ReplicatedStorage.Assets.Baits` with `PrimaryPart = RootPart`; a 3x preview row in Edit mode showed each one. Amethyst Lure reads as a purple lure with a gold cap, Phoenix Ember as a yellow-orange flame in a gold cradle with red horns, Starlight Roe as a pale pink-violet cluster.
   - Playtest on the iPhone 7 preset (667x375, viewport 666x374; the smallest phone by area; game is LandscapeSensor so portrait was skipped): Baits tab opens, the Merchant card (Phoenix Ember deal) fits, the three chase-bait cards show their 3D icons, rarity pills, the `All Waters` pill and Equip / Equipped, and the idle HUD shows `Starlight Roe x10` under CAST. Console: `[ReelItIn] Server ready`, no script errors (only the known `rbxassetid://203785492` asset-type error from `reports/ui-before`).
   - **Fixed:** the Baits-tab footer was two sentences in a one-line strip and cut off on phones (`TextFits = false`). It is now one line, `Each bait works only in the water on its pill. All Waters baits work anywhere.` (`HUDController.luau`), and fits on the iPhone 7.
   - Pre-existing, not from this work: the three `Common` rarity pills report `TextFits = false`, but the text (38 px) is narrower than the pill (49.5 px) and is not visibly cut; likely sub-pixel height rounding.
   - Studio reset to the default viewport, the preview row deleted, play stopped, place not re-saved (no MCP-built change to keep).
5. Full check suite re-run 2026-12-15: sourcemap, stylua, selene, all three dry runs, `economy.luau` (328 ok, 0 FAIL), `longhorizon --strict` all pass.

## Not verified
- The rod-tip bait render up close (the HUD equip state was seen, the dangling bait was not inspected), and the Technical Artist bar of reviewing the models under target lighting in a real pond scene.
- Full `luau-lsp` with definitions (no `globalTypes.d.luau` on this machine; not downloaded).
- A mutation observed live (Void is ~1%; checked by sim on the shared functions only).
- Mineral Geode live (Thermal is locked before Tide 1).
- Merchant record surviving a rejoin, Index-milestone timing with the new rewards, the Baits tab on other phones (only the iPhone 7 preset was checked).
- A player holding only chase baits after a mismatch (code skips them; untested live).

## Decisions for the user
- Should Amethyst Lure / Phoenix Ember also lift size or mutations? Currently they do not (the brief asked for rarity only).
- Ids `AmethystLure` / `PhoenixEmber` / `StarlightRoe` become permanent save keys.
- Reward rebalance (Roe quest rewards became 3 Amethyst; Index Roe grants trimmed), crate no longer holds Roe, Merchant prices and caps are placeholders.

## Resume
```
rojo sourcemap default.project.json -o sourcemap.json
lune run tools/sim/economy.luau
lune run tools/sim/longhorizon.luau --strict
```
Keep `Workspace.StudioSavesEnabled` unset.
