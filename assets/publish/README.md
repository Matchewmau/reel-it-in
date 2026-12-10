# Creator Hub publishing kit — Reel It In

Everything needed to set up the game's Creator Hub page and Robux catalog: the images, and
the exact names, descriptions, prices and settings to type in. Use it whenever an item is
created, recreated or changed.

**Source of truth.** The in-game Store reads names, descriptions, prices and grants from
`src/shared/Config/Monetization.luau`. If you change an item there, change it here and in
Creator Hub too, so all three say the same thing. `lune run tools/sim/economy.luau` audits
the catalog (nothing sold for Robux grants Gold, Luck, odds, travel or space; disclosed odds
match the roll).

All dashboard paths below start at **create.roblox.com → Creations → Reel it in**.

---

## 1. Experience icon and thumbnails

**Publish settings → Game details** (icon and thumbnails).

| File | Size | Slot | Shows |
| :--- | :--- | :--- | :--- |
| `game_icon.png` | 1024 × 1024 | Experience icon | Blocky fisherman with cosmic trident rod facing a Void-Touched Abyssal Angler |
| `thumbnail_1_hero.png` | 1376 × 768 | Thumbnail 1 (hero) | Cliff-ringed basin, tiered waterfall, boardwalks, personal ponds, Abyssal Angler catch |
| `thumbnail_2_pond.png` | 1376 × 768 | Thumbnail 2 (pond tycoon) | Personal pond with Golden Koi, Manta Ray, Pufferfish, Angler, passive Gold |
| `thumbnail_3_gacha.png` | 1376 × 768 | Thumbnail 3 (Rod Shrine) | Rod Gacha Shrine with Mythic/Legendary/Epic rods and Star Shards |
| `thumbnail_4_weather.png` | 1376 × 768 | Thumbnail 4 (storm) | Night storm over the Abyss, Storm-Charged catch |

---

## 2. Robux catalog

Item icons must be **512 × 512 or smaller** and keep the subject inside the circle Roblox
crops them to. Upload the `*_512.png` copies of the painted icons, not the 1024 px originals.

### Passes — **Monetization → Passes → Create pass**

Prices are the base prices set in Creator Hub. **Managed pricing is off** for these passes, so
every player sees the base price. If you turn it on, Roblox shows each player a regional price
and a Studio test may show less (for example 39 for a 99 pass). The game's creator owns every
pass automatically, so test the buy prompt from a second account.

The create page has no price. After **Save**, open the pass, turn on **For Sale** and set
the price. Copy the id with **⋯ → Copy Asset ID** on the pass thumbnail.

| Config key | Icon | Name | Price | Pass id | Description |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `PondExpansionI` | `pass_pond_expansion_1_512.png` | Pond Expansion I | 99 | 2118163425 | +2 permanent pond slots, on top of every slot you buy with Gold. They stay through a Tide Reset. |
| `MasterAquarium` | `pass_master_aquarium_512.png` | Master Aquarium | 199 | 2118247434 | +2 permanent pond slots and a Gold Aura shimmering around your pond for everyone to see. The slots stay through a Tide Reset. |
| `SkinTidalGlass` | `pass_skin_tidal_glass.png` | Tidal Glass Rod Finish | 99 | 2116435439 | Sea-glass finish for every rod you own. Cosmetic only: no stat changes. |
| `SkinEmberForge` | `pass_skin_ember_forge.png` | Ember Forge Rod Finish | 149 | 2117941487 | Forge-dark rods with glowing ember accents, for every rod you own. Cosmetic only: no stat changes. |
| `SkinRoyalGold` | `pass_skin_royal_gold.png` | Royal Gold Rod Finish | 199 | 2117521370 | Polished gold leaf for every rod you own. Cosmetic only: no stat changes. |

### Subscription — **Monetization → Subscriptions → Create Subscription**

| Field | Value |
| :--- | :--- |
| Config key | `AnglersClub` |
| Image | `subscription_anglers_club.png` |
| Name | Angler's Club |
| Description | A CLUB tag on your pond sign, the members-only Aurora rod finish, and a free bundle of everyday bait (10 Earthworm + 10 Krill Paste) each day. No Gold, Luck or odds. |
| Payment | **Subscribers pay Robux**, 120 per month (minimum 49; Regional Pricing is always on, so a player may see less, e.g. 50) |
| Product type | **Durable** |
| After creating | **⋮ → Activate**. The first activation asks for a short game name, which can never be changed. Until then the Store shows the Club with a disabled "Not on sale" button. |
| Id | `EXP-2057832500794884605` (created, **Inactive** until activated) |

Roblox requires subscription benefits to be described exactly as delivered and honoured for
the whole term. Only list perks the game actually gives (`Monetization.Club.Perks`).

### Developer products — **Monetization → Developer Products → Create developer product**

Managed pricing can stay off (it only changes regional prices).

| Config key | Icon | Name | Price | Item for sale | Product id | Description |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `GuaranteedEpicPull` | `product_guaranteed_epic_512.png` | Shrine Blessing | 99 | **Off** (see below) | 3742762423 | 1 Rod Shrine pull, guaranteed Epic or better. Odds for this pull: Epic 75%, Legendary 21.25%, Mythic 3.75%. See Odds in game before buying. |
| `LuckyMultiPull` | `product_lucky_multipull_512.png` | Shrine Blessing x10 | 449 | **Off** (see below) | 3742762883 | 10 Rod Shrine pulls. The first is guaranteed Epic or better (Epic 75%, Legendary 21.25%, Mythic 3.75%); the other nine use the normal shrine odds (Common 45%, Uncommon 30%, Rare 17%, Epic 6%, Legendary 1.7%, Mythic 0.3%), with an Epic or better guaranteed within 40 pulls. See Odds in game before buying. |
| `AdOfflineDouble` | none yet | Offline Bonus | 25 (never sold; Roblox needs ≥ 1) | On | not created | Collect your last offline earnings a second time. |

**Shrine Blessings are paid random items.** The game only offers them when
`Monetization.SellRandomItems = true`, and then only to players PolicyService allows. Creating
them is harmless; keep **Item for sale off** until you decide to sell them. To turn them on:
set `SellRandomItems = true`, turn sale on for both products, answer **Yes** to the
randomized-items question in the content-ratings questionnaire, and test with the Player
Emulator in a restricted region. If the shrine odds change (`Rods.Gacha`), update both
descriptions from the in-game Odds window.

**Offline Bonus (rewarded video ad): hold until eligible.** Rewarded ads need a public game
averaging 2,000 unique visitors a month, a 13+ ID-verified owner with 2-step verification, and
an approved content-ratings questionnaire. Roblox's ad rules also say the reward should be a
product normally sold in an in-game shop and must not inflate the currency; this one is never
sold and pays Gold, so review it before enabling. To enable: create the product, then
**Monetization → Ads → Settings → Rewarded Video → Serving enabled**, pick the product, and
optionally put a placement id in `Monetization.Ads.PlacementId`.

### Where the ids go

All in `src/shared/Config/Monetization.luau`, on the entry with the matching `key`:

| Kind | Field | Example |
| :--- | :--- | :--- |
| Pass | `id` | `id = 1234567890,` |
| Developer product | `id` | `id = 3456789012,` |
| Subscription | `subscriptionId` | `subscriptionId = "EXP-1234567890123456789",` |

Ids are also listed in the tables above. `0` / `""` means "not created": the item is hidden on live servers and shows "Coming soon" in
Studio. After pasting ids: run the checks in CLAUDE.md, test each prompt in a Studio playtest
(Studio purchases are free test purchases), commit, then **publish the place** (File → Publish
to Roblox) — code reaches players only after a publish.

---

## 3. Content-ratings questionnaire

**Publish settings → Content ratings → Get a new rating** whenever the catalog changes in a way
that changes an answer:

- "Does the app allow users to purchase digital goods?" → **Yes** once any pass, product or
  subscription is for sale.
- Randomized / paid random items → **No** while `SellRandomItems = false` (the Gold-priced Rod
  Shrine and Bait Crate are not bought with Robux). **Yes** if you turn the Shrine Blessings on.

Resubmitting pauses ads eligibility while it is reviewed, so resubmit only with the update
that changes an answer.

---

## 4. Checklist for a new catalog item

1. Add the item to `Monetization.Items` (id `0`), with a description that says exactly what it
   grants. Run `lune run tools/sim/economy.luau` (catalog policy audit).
2. Make a 512 × 512 icon (section 5) and add a row to this README.
3. Create it in Creator Hub with the name, description and price from this README.
4. Paste the id, test the prompt in Studio, commit, publish the place.
5. Update the questionnaire if an answer changed (section 3).

---

## 5. Rebuilding the icons

| Icon | How it is made |
| :--- | :--- |
| `pass_skin_*.png`, `subscription_anglers_club.png` | Studio render of the Abyssal Trident with the finish applied (`renders/<FinishId>.jpg`), composited by `tools/publish/make_icons.py` |
| `*_512.png` | `make_icons.py` downscales the painted 1024 px originals |
| painted originals (`game_icon`, thumbnails, `pass_pond_expansion_1`, `pass_master_aquarium`, `product_*`) | hand-made art; replace the file, then rerun `make_icons.py` for the 512 copy |

To re-render the rod finishes (after a rod model or finish colour changes, or for a new
finish):

1. Studio open in Edit mode with the place loaded. Run
   `tools/studio/RenderRodIcon.luau` through Studio MCP `execute_luau` (or
   `python tools/studio/mcp_call.py execute_luau --args '{"studio_id":"<id>","datamodel_type":"Edit"}' --code-file tools/studio/RenderRodIcon.luau`).
   It builds a temporary rig in `Workspace._IconStudio`, 3000 studs above the map.
2. For each finish in `Monetization.RodSkinOrder`: `execute_luau` `_G.RodIconSkin("<FinishId>")`,
   then `screen_capture`, and save the capture as `assets/publish/renders/<FinishId>.jpg`.
3. `execute_luau` `_G.RodIconCleanup()` — removes the rig and resets the camera. Never save the
   place with `_IconStudio` in it.
4. `python -I tools/publish/make_icons.py` (needs Pillow). It rewrites the four composited
   icons and the `*_512.png` copies. A new finish needs a palette entry in `ICONS` there.
5. Look at every icon at full size before uploading.
