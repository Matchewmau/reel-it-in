--!strict
-- Element effects for the rod finishes (Config/Monetization.RodSkins), drawn by every client
-- from the replicated Player attribute `RodSkin` (client/Visual/FinishFx, driven by
-- FishingVisualController). Purely cosmetic: nothing here changes a stat, an odd or a roll.
--
-- Escalation follows price (reports/Robux rod finish effects.md): each tier adds a new KIND of
-- feedback, not just more particles.
--   Tier 1 (Tidal Glass, 99):    its own rod shape (Assets/RodFinishes), rod particles, a tip
--                                ribbon, bubbles round the feet, a cast splash and a catch splash.
--   Tier 2 (Ember Forge, 149;    + a body aura around the player, a warm light, a catch burst.
--          Club Aurora, the Club)  Club Aurora's body aura is a pair of orbiting aurora curtains.
--   Tier 3 (Royal Gold, 199):    + a floating crown over the player's head and the largest bursts.
-- Pearlescent is earned with Tide Pearls, never sold: a faint rod shimmer only, so it stays below
-- every paid finish and is never confused with one.
--
-- Readability rules (research: Riot's VFX style guide, WCAG 2.3.1):
--   * The bobber, the line and the bite "!" are the gameplay signal; finishes are secondary.
--     Nothing is drawn at the water, and auras drop to `FishingAuraScale` while a line is out.
--   * Only the cast and the catch get a bright moment (a single burst, never a strobe). Loops
--     are slow (<= 1 Hz) and each player's loops start at a random phase, so six never pulse
--     together. No camera shake, no screen tint.
--   * Colours stay off the reserved hues: Mythic rose-magenta (255,70,170), Legendary orange
--     (255,150,36), the Gold-currency Sun (255,200,48) and the bite's Foam / Coral.
--
-- Budget (research: "up to 100 particles per second per emitter on mobile"; not yet profiled on
-- a device): the busiest finish (Ember Forge) is 16.5 particles/s, six players ~100/s across ~24
-- emitters (tools/sim/economy.luau checks every finish against MaxRatePerPlayer). Other
-- players' auras show only within `AuraDistance`, their rod particles within `RodDistance`; Low
-- VFX (or a low-end device) scales rates by Performance.Particles.LowVfxRateScale, turns lights
-- off and hides other players' auras. `Emit()` bursts are not scaled by the engine, so they are
-- scaled here too.

local FinishFx = {}

-- Built-in engine textures (content/textures/particles), so no upload can go missing.
FinishFx.Textures = {
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Spark = "rbxasset://textures/particles/fire_sparks_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Glow = "rbxasset://textures/particles/forcefield_glow_main.dds",
}

export type Emitter = {
	texture: string,
	colors: { Color3 }, -- spread evenly over the particle's life
	size: { number }, -- studs, spread evenly over life
	transparency: { number }, -- spread evenly over life
	lifetime: NumberRange,
	rate: number, -- particles per second at full quality (0 = bursts only)
	speed: NumberRange,
	spread: number, -- degrees, both axes
	acceleration: Vector3,
	drag: number,
	lightEmission: number, -- 1 = additive glow
	rotSpeed: NumberRange?,
	direction: Enum.NormalId?, -- default Top
}

export type Ribbon = {
	colors: { Color3 }, -- start (at the emitter) to end (oldest)
	transparency: { number },
	lifetime: number, -- seconds
	width: number, -- studs between the two trail attachments
}

export type Crown = {
	color: Color3,
	count: number, -- gems in the ring
	radius: number, -- studs
	height: number, -- studs above the head top
	gemSize: number,
	spinSpeed: number, -- radians per second
	bobAmplitude: number, -- studs
	bobHz: number, -- <= 1 Hz (photosensitivity)
}

export type Curtains = {
	count: number,
	colors: { Color3 },
	transparency: { number },
	lifetime: number,
	height: number, -- studs, curtain height
	radius: number, -- studs from the root
	spinSpeed: number, -- radians per second
	riseAmplitude: number, -- studs
}

export type Light = {
	color: Color3,
	range: number,
	brightness: number,
	pulseHz: number, -- slow breathing, <= 1 Hz; 0 = steady
}

export type Def = {
	tier: number,
	rodShaft: Emitter?, -- from the rod's blank (Shaft part volume)
	rodTip: Emitter?, -- from the Tip attachment; also bursts on the cast
	ribbon: Ribbon?, -- a ribbon trailing the tip whenever the rod moves
	ground: Emitter?, -- around the player's feet
	body: Emitter?, -- around the player's body; also bursts on a catch
	curtains: Curtains?,
	crown: Crown?,
	light: Light?,
	castBurst: number, -- particles from rodTip on a cast
	catchBurst: number, -- particles from body (else ground) on a catch
}

local rgb = Color3.fromRGB

-- Distances are studs from the camera, times Lod.DistanceScale on low-end devices. The rod
-- itself is drawn out to Performance.Fishing.RemoteDistance; its particles stop sooner.
FinishFx.RodDistance = 110
FinishFx.AuraDistance = 45
-- While the line is out or a fish fights, auras run at this share and the crown / curtains
-- fade, so the reel and the bite stay the focus.
FinishFx.FishingAuraScale = 0.35
-- How far below the root the feet are when the Humanoid can't tell us (R15 default).
FinishFx.DefaultGroundDrop = 3
-- Head top above the root when the Head part isn't there (R15 default, measured 2.09).
FinishFx.DefaultHeadTop = 2.1
FinishFx.GroundSize = Vector3.new(4.5, 0.2, 4.5) -- emission area under the feet
FinishFx.BodySize = Vector3.new(3, 4.5, 3) -- emission volume around the body
FinishFx.LowVfxBurstScale = 0.5 -- Emit() bursts are not scaled by the engine

FinishFx.Defs = {
	-- Tier 1: water and sea glass. Droplets fall from the tip, glints run along the glass,
	-- bubbles rise round the feet, and the cast throws a little splash of spray.
	TidalGlass = {
		tier = 1,
		rodShaft = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(200, 250, 255), rgb(120, 214, 230) },
			size = { 0.18, 0.28, 0 },
			transparency = { 0.2, 0.35, 1 },
			lifetime = NumberRange.new(0.5, 0.9),
			rate = 2,
			speed = NumberRange.new(0, 0.2),
			spread = 180,
			acceleration = Vector3.zero,
			drag = 2,
			lightEmission = 0.8,
			rotSpeed = NumberRange.new(-40, 40),
		},
		rodTip = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(170, 245, 255), rgb(64, 188, 180) },
			size = { 0.16, 0.1 },
			transparency = { 0.1, 1 },
			lifetime = NumberRange.new(0.6, 0.9),
			rate = 3,
			speed = NumberRange.new(0.2, 0.6),
			spread = 25,
			acceleration = Vector3.new(0, -9, 0),
			drag = 0,
			lightEmission = 0.6,
			direction = Enum.NormalId.Bottom,
		},
		ribbon = {
			colors = { rgb(170, 245, 255), rgb(64, 188, 180) },
			transparency = { 0.35, 1 },
			lifetime = 0.35,
			width = 0.16,
		},
		ground = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(150, 236, 250), rgb(64, 188, 180) },
			size = { 0.12, 0.26, 0.05 },
			transparency = { 0.3, 0.4, 1 },
			lifetime = NumberRange.new(1.4, 2.2),
			rate = 4,
			speed = NumberRange.new(0.8, 1.4),
			spread = 8,
			acceleration = Vector3.new(0, 0.4, 0),
			drag = 0.6,
			lightEmission = 0.5,
		},
		castBurst = 14,
		catchBurst = 18,
	},

	-- Tier 2: the forge. Embers drift off the iron, the hot hook licks flame, sparks and a
	-- warm glow rise round the player; the catch throws a shower of sparks. Coal colours stay
	-- yellow-white at the core (not Legendary orange) with a red ratio of 0.6-0.7.
	EmberForge = {
		tier = 2,
		rodShaft = {
			texture = FinishFx.Textures.Spark,
			colors = { rgb(255, 214, 140), rgb(255, 120, 48), rgb(120, 40, 24) },
			size = { 0.14, 0.1, 0 },
			transparency = { 0, 0.3, 1 },
			lifetime = NumberRange.new(0.6, 1.1),
			rate = 4,
			speed = NumberRange.new(0.6, 1.4),
			spread = 30,
			acceleration = Vector3.new(0, 2.5, 0),
			drag = 1,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-90, 90),
		},
		rodTip = {
			texture = FinishFx.Textures.Fire,
			colors = { rgb(255, 236, 170), rgb(255, 150, 70), rgb(110, 60, 50) },
			size = { 0.32, 0.22, 0 },
			transparency = { 0.15, 0.4, 1 },
			lifetime = NumberRange.new(0.35, 0.55),
			rate = 6,
			speed = NumberRange.new(0.5, 1),
			spread = 15,
			acceleration = Vector3.new(0, 3, 0),
			drag = 1,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-60, 60),
		},
		ribbon = {
			colors = { rgb(255, 214, 140), rgb(200, 70, 30) },
			transparency = { 0.25, 1 },
			lifetime = 0.3,
			width = 0.18,
		},
		ground = {
			texture = FinishFx.Textures.Smoke,
			colors = { rgb(110, 70, 56), rgb(60, 50, 50) },
			size = { 0.6, 1.4 },
			transparency = { 0.75, 1 },
			lifetime = NumberRange.new(1.6, 2.4),
			rate = 1.5,
			speed = NumberRange.new(0.4, 0.8),
			spread = 10,
			acceleration = Vector3.new(0, 0.3, 0),
			drag = 0.5,
			lightEmission = 0,
		},
		body = {
			texture = FinishFx.Textures.Spark,
			colors = { rgb(255, 222, 150), rgb(255, 120, 48), rgb(140, 40, 24) },
			size = { 0.16, 0.12, 0 },
			transparency = { 0, 0.25, 1 },
			lifetime = NumberRange.new(1, 1.8),
			rate = 5,
			speed = NumberRange.new(0.6, 1.6),
			spread = 35,
			acceleration = Vector3.new(0, 1.8, 0),
			drag = 0.8,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-120, 120),
		},
		light = { color = rgb(255, 150, 80), range = 9, brightness = 0.9, pulseHz = 0.6 },
		castBurst = 20,
		catchBurst = 30,
	},

	-- Tier 3: royal gold. A few sharp glints rather than a constant glow, gold dust round the
	-- feet, sparkles round the body and a gem crown turning over the head. Burst confetti is
	-- paler than the Gold-currency Sun.
	RoyalGold = {
		tier = 3,
		rodShaft = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(255, 246, 200), rgb(255, 222, 130) },
			size = { 0.3, 0.4, 0 },
			transparency = { 0, 0.2, 1 },
			lifetime = NumberRange.new(0.35, 0.6),
			rate = 2.5,
			speed = NumberRange.new(0, 0.1),
			spread = 180,
			acceleration = Vector3.zero,
			drag = 3,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-30, 30),
		},
		rodTip = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(255, 250, 220), rgb(255, 214, 120) },
			size = { 0.34, 0.2, 0 },
			transparency = { 0, 0.3, 1 },
			lifetime = NumberRange.new(0.5, 0.8),
			rate = 3,
			speed = NumberRange.new(0.4, 0.9),
			spread = 180,
			acceleration = Vector3.new(0, -1, 0),
			drag = 1.5,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-60, 60),
		},
		ribbon = {
			colors = { rgb(255, 240, 180), rgb(232, 184, 72) },
			transparency = { 0.2, 1 },
			lifetime = 0.4,
			width = 0.2,
		},
		ground = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(255, 236, 170), rgb(220, 170, 70) },
			size = { 0.14, 0.22, 0 },
			transparency = { 0.2, 0.3, 1 },
			lifetime = NumberRange.new(1.2, 2),
			rate = 4,
			speed = NumberRange.new(0.5, 1.1),
			spread = 12,
			acceleration = Vector3.new(0, 0.2, 0),
			drag = 0.8,
			lightEmission = 0.8,
		},
		body = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(255, 248, 214), rgb(255, 214, 120) },
			size = { 0.2, 0.3, 0 },
			transparency = { 0.1, 0.25, 1 },
			lifetime = NumberRange.new(0.6, 1.1),
			rate = 4,
			speed = NumberRange.new(0.2, 0.6),
			spread = 180,
			acceleration = Vector3.new(0, 0.6, 0),
			drag = 1.2,
			lightEmission = 1,
			rotSpeed = NumberRange.new(-80, 80),
		},
		crown = {
			color = rgb(255, 222, 130),
			count = 6,
			radius = 0.85,
			-- Close over the head: at 1.6 studs up the crown sat behind the top-centre weather /
			-- event chips on small phones (iPhone 7 preset, 2026-12-18).
			height = 0.55,
			gemSize = 0.24,
			spinSpeed = 0.9,
			bobAmplitude = 0.12,
			bobHz = 0.5,
		},
		light = { color = rgb(255, 220, 140), range = 10, brightness = 0.8, pulseHz = 0.4 },
		castBurst = 24,
		catchBurst = 40,
	},

	-- Club (tier 2): aurora. Green over teal, a lilac lower edge (never Mythic pink), slow fades.
	-- Two curtains of light orbit the player; the rod's star tip trails a long aurora ribbon.
	ClubAurora = {
		tier = 2,
		rodShaft = {
			texture = FinishFx.Textures.Glow,
			colors = { rgb(120, 255, 214), rgb(84, 220, 255), rgb(168, 136, 255) },
			size = { 0.2, 0.32, 0 },
			transparency = { 0.4, 0.5, 1 },
			lifetime = NumberRange.new(0.8, 1.3),
			rate = 3,
			speed = NumberRange.new(0.1, 0.4),
			spread = 180,
			acceleration = Vector3.new(0, 0.5, 0),
			drag = 1,
			lightEmission = 1,
		},
		rodTip = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(200, 255, 236), rgb(120, 255, 214) },
			size = { 0.24, 0.12, 0 },
			transparency = { 0.1, 0.4, 1 },
			lifetime = NumberRange.new(0.6, 1),
			rate = 2,
			speed = NumberRange.new(0.2, 0.6),
			spread = 180,
			acceleration = Vector3.zero,
			drag = 1,
			lightEmission = 1,
		},
		ribbon = {
			colors = { rgb(120, 255, 214), rgb(84, 220, 255), rgb(168, 136, 255) },
			transparency = { 0.3, 1 },
			lifetime = 0.7,
			width = 0.3,
		},
		body = {
			texture = FinishFx.Textures.Glow,
			colors = { rgb(120, 255, 214), rgb(168, 136, 255) },
			size = { 0.2, 0.36, 0 },
			transparency = { 0.4, 0.55, 1 },
			lifetime = NumberRange.new(1.4, 2.2),
			rate = 3,
			speed = NumberRange.new(0.2, 0.5),
			spread = 180,
			acceleration = Vector3.new(0, 0.5, 0),
			drag = 0.6,
			lightEmission = 1,
		},
		curtains = {
			count = 2,
			colors = { rgb(120, 255, 214), rgb(84, 220, 255), rgb(168, 136, 255) },
			transparency = { 0.45, 0.7, 1 },
			lifetime = 0.9,
			height = 2.2,
			radius = 2,
			spinSpeed = 1.3,
			riseAmplitude = 0.35,
		},
		light = { color = rgb(120, 255, 214), range = 8, brightness = 0.6, pulseHz = 0.3 },
		castBurst = 16,
		catchBurst = 28,
	},

	-- Earned, never sold: a faint pearly shimmer on the tinted rod. No player effect, no light.
	Pearlescent = {
		tier = 0,
		rodShaft = {
			texture = FinishFx.Textures.Sparkle,
			colors = { rgb(240, 236, 230), rgb(150, 236, 220) },
			size = { 0.14, 0.2, 0 },
			transparency = { 0.35, 0.5, 1 },
			lifetime = NumberRange.new(0.6, 1),
			rate = 1,
			speed = NumberRange.new(0, 0.1),
			spread = 180,
			acceleration = Vector3.zero,
			drag = 2,
			lightEmission = 0.6,
		},
		castBurst = 0,
		catchBurst = 0,
	},
} :: { [string]: Def }

function FinishFx.Get(skinId: string): Def?
	return FinishFx.Defs[skinId]
end

-- Steady-state particles per second for one player wearing the finish at full quality (the
-- economy self-test keeps every finish inside the budget, and a paid tier above the one below).
function FinishFx.ParticleRate(def: Def): number
	local total = 0
	for _, emitter in { def.rodShaft, def.rodTip, def.ground, def.body } :: { Emitter? } do
		if emitter then
			total += emitter.rate
		end
	end
	return total
end

FinishFx.MaxRatePerPlayer = 25 -- per player at full quality; six at the cap would be 150/s

return FinishFx
