# Roblox Publishing Image Kit — Reel It In

Ready-to-upload images for publishing **Reel It In** to the Roblox Creator Hub. All assets are styled to match the game's VoxelMorph 3D aesthetic (`reference/reel it in.jpeg`).

## Experience Icon & Thumbnails

Upload these under **Creator Hub → Creations → Experience → Places / Configure Experience**:

| File | Dimensions | Roblox Slot | Description |
| :--- | :--- | :--- | :--- |
| `game_icon.png` | 1024 × 1024 (1:1) | **Experience Icon** | Blocky fisherman with cosmic trident rod facing a Void-Touched Abyssal Angler |
| `thumbnail_1_hero.png` | 1376 × 768 (16:9) | **Thumbnail 1 (Hero)** | Cliff-ringed basin, tiered waterfall, boardwalks, personal ponds, and Abyssal Angler catch |
| `thumbnail_2_pond.png` | 1376 × 768 (16:9) | **Thumbnail 2 (Pond Tycoon)** | Personal square pond with Golden Koi, Manta Ray, Pufferfish, Angler, and passive Gold coins |
| `thumbnail_3_gacha.png` | 1376 × 768 (16:9) | **Thumbnail 3 (Rod Gacha Shrine)** | Rod Gacha Shrine beaming starlight with Mythic/Legendary/Epic rods and Star Shards |
| `thumbnail_4_weather.png` | 1376 × 768 (16:9) | **Thumbnail 4 (Storm & Mutations)** | Night thunderstorm over the Abyss pier reeling in a Storm-Charged Sea Leviathan |

## Game Passes & Developer Products

Upload these under **Creator Hub → Monetization**, then paste each generated ID into the matching config entry:

| File | Dimensions | Type | Config Key & File |
| :--- | :--- | :--- | :--- |
| `pass_pond_expansion_1.png` | 1024 × 1024 (1:1) | **Game Pass** | `PondExpansionI` in `src/shared/Config/PondConfig.luau` (`robux = 199`) |
| `pass_master_aquarium.png` | 1024 × 1024 (1:1) | **Game Pass** | `MasterAquarium` in `src/shared/Config/PondConfig.luau` (`robux = 499`) |
| `product_guaranteed_epic.png` | 1024 × 1024 (1:1) | **Developer Product** | `GuaranteedEpicPull` in `src/shared/Config/Rods.luau` |
| `product_lucky_multipull.png` | 1024 × 1024 (1:1) | **Developer Product** | `LuckyMultiPull` in `src/shared/Config/Rods.luau` |
