--!strict
-- The Ember Grotto (the Thermal water): client presentation tunables for GrottoController.
-- The cave itself is built by tools/studio/BuildGreybox.luau (greybox v5) as
-- Workspace.Map.EmberGrotto; the Tide gate is Prestige.BiomeLevel(Grotto.Biome), and the
-- server refuses Thermal casts and travel below it whatever the client shows.

local Grotto = {}

-- Names the client looks up under Workspace.Map (contract with BuildGreybox).
Grotto.MapName = "EmberGrotto"
Grotto.InteriorName = "Interior" -- invisible chamber volume, floor to roof
Grotto.SealSpotName = "SealSpot" -- invisible mouth-sized box where the lava plug goes
Grotto.Biome = "Thermal"

-- How often the local character is tested against the Interior volume. 5 Hz is quick
-- enough that the grade starts as the player steps through the mouth.
Grotto.PollSeconds = 0.2

-- The cave grade: a ColorCorrectionEffect the controller owns (Lighting.Brightness and
-- Lighting.Ambient stay with the day/night cycle). Warm, a little darker, more contrast,
-- so the orange vents and teal water read against the basalt.
Grotto.Grade = {
	Name = "GrottoGrade",
	TweenIn = 1.2, -- seconds
	TweenOut = 1.0,
	Brightness = -0.06,
	Contrast = 0.12,
	Saturation = 0.05,
	Tint = Color3.fromRGB(255, 226, 196),
}

-- Cave acoustics for the SFX and ambience beds while inside (AudioController).
Grotto.Reverb = Enum.ReverbType.Cave

-- The cooled lava plug a player below the unlock Tide sees in the mouth. Local to that
-- client, anchored and colliding; the server's Tide check is the real gate.
Grotto.Seal = {
	Name = "GrottoLavaPlug",
	Color = Color3.fromRGB(44, 40, 48), -- cooled basalt crust
	Material = Enum.Material.Basalt,
	CrackColor = Color3.fromRGB(255, 124, 40), -- the faint heat still in it
	CrackTransparency = 0.45,
	CrackCount = 5,
	TextColor = Color3.fromRGB(255, 196, 140),
	-- {level} is Prestige.BiomeLevel(Grotto.Biome).
	Text = "Sealed by cooled lava - opens at Tide level {level}",
}

return Grotto
