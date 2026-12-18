--!strict
-- Client performance budgets (improvement plan 3.5, mobile performance): distance
-- LOD for creature animation, culling of other players' cosmetic visuals, ambient
-- decor motion, and the low-end device profile. Read only by client code.
--
-- How the distances were picked. On screen, a feature of size s (studs) at distance
-- d spans about  s / (2 d tan(FOV / 2)) * H  pixels, with the default camera
-- FOV = 70 degrees (tan 35 = 0.70) and the HUD's design height H = 820 px (phones
-- run nearer 375 px, so every number below is generous for them):
--   * fin flap: 0.28 rad on a ~0.5-stud fin moves ~0.14 studs  -> 1 px at ~70 studs
--   * tail sweep: 0.32 rad on a ~1-stud tail moves ~0.3 studs   -> 1 px at ~150 studs
--   * swim path: <= 6.5 studs/s (PondVisualController speed cap); at 10 Hz a step is
--     <= 0.65 studs                                              -> ~1.5 px at ~260 studs
--   * a 2-stud fish (the smallest species is 1.6 studs at 1x)   -> ~3.5 px at ~330 studs
-- So fin and tail motion is cut where it falls under a pixel, the path is decimated
-- where a step is a pixel or two, and only fish that shrink to a few pixels are
-- hidden. The map is ~480 studs across (ponds 158 studs from the hub, 316 apart at
-- most), so from any pond the opposite ponds are the only ones that reach Hide.
-- None of this is measured on a device yet: profile with the MicroProfiler tags
-- listed in Performance.ProfilerTags and tune here.

local Performance = {}

-- MicroProfiler scope names (debug.profilebegin). One scope per per-frame loop, so a
-- capture (or LibMP FindTimerIds("RII.*")) shows exactly what each system costs;
-- automatic script scopes only show up as "$Script".
Performance.ProfilerTags = {
	PondSwim = "RII.PondSwim", -- pond creature paths (PondVisualController, PreSimulation)
	CreatureJoints = "RII.CreatureJoints", -- fin/tail Motor6D writes, nested in PondSwim
	PondAmbient = "RII.PondAmbient", -- gold popups, starfall, weather ripples (0.15 s loop)
	FishingVisual = "RII.FishingVisual", -- rods, lines, bobbers, dangling bait for every player
	HoldVisual = "RII.HoldVisual", -- creatures carried in hand (incl. their joints)
	CastPose = "RII.CastPose", -- procedural cast/reel body pose
	AmbientDecor = "RII.AmbientDecor", -- Map.Decor bob/sway/orbit
	ReelMinigame = "RII.ReelMinigame", -- the reel bar while a fish is on
	HubNpc = "RII.HubNpc", -- vendor/guide NPC idle motion
	Waypoint = "RII.Waypoint", -- guide beam + own-pond beacon
	Waterfall = "RII.Waterfall", -- waterfall curtains, vortex, abyss glow
}

-- Pond creatures (PondVisualController). Distances are from the camera to the
-- nearest edge of the pond's bounding sphere, so a whole pond changes tier at once.
Performance.Creature = {
	NearDistance = 70, -- full rate: swim path and every joint each frame (fin motion >= 1 px)
	MidDistance = 150, -- joints at JointRateMid (tail sweep still >= 1 px); path every frame
	JointRateMid = 15, -- Hz: joint updates in the Mid tier (staggered per fish)
	FarDistance = 260, -- beyond Mid: joints frozen; path at PathRateFar
	PathRateFar = 10, -- Hz: root CFrame updates in the Far tier (step <= ~1.5 px)
	-- Beyond Far the pond is frozen (path time still advances, nothing is written).
	-- Was ANIMATE_DISTANCE = 320 in PondVisualController before 3.5.
	FrozenDistance = 320,
	-- Fish are unparented (not rendered at all) beyond HideDistance x max(1, length /
	-- HideReferenceLength), so a Colossal leviathan stays visible much farther than a
	-- minnow. HideHysteresis stops a fish at the boundary flickering in and out.
	HideDistance = 330,
	HideReferenceLength = 2, -- studs
	HideHysteresis = 15,
	AuraDistance = 120, -- mutation/rarity particles and lights off beyond this
	AuraDistanceLowVfx = 45, -- the same with the Low VFX setting (or a low-end device)
	HighlightDistance = 140, -- Mythic / Void / Storm pond Highlights only within this (pool cap is 18)
	ViewMargin = 8, -- studs added to a pond's bounding sphere for the frustum test (big fish poke out)
	-- Fish per pond that draw mutation / rarity auras (best earners first; the rest swim without
	-- particles). 2026-12-19: ponds grew to 14 Gold slots (18 with passes), so a full late pond could
	-- run 18 x 3 auras x ~23/s; 12 is the old ladder's largest pond (8 Gold + 4 pass slots), so no
	-- pond draws more aura particles than one could before. Highlights stay capped by their pool (18).
	MaxAuraFishPerPond = 12,
	-- Off-screen ponds closer than NearDistance still animate (the camera can swing
	-- round in one frame); farther off-screen ponds only advance path time.
}

-- Stacked mutations (2026-12-18) on one creature (Visual/CreatureModel). Each mutation aura is
-- two emitters at a combined Rate of at most 14; every aura is drawn, rarest first, up to
-- MaxAuras (owner: "every mutation adds its aura", capped for phones), and the stack's emitter
-- rates are scaled by StackRateScale[aura count]: 1 aura 14/s, 2 auras <= 19.6/s, 3 auras
-- <= 23.1/s, against the ~100/s mobile scene cap the Ember Grotto budget used. `economy.luau`:
-- 3+ stacks are 0% of clear-day starter-rod catches, 0.55% on a storm night, and ~7% on a storm
-- night with Void unlocked and the top rod + Mythic bait bonuses, so a full pond of 3-aura fish
-- is possible late; pond LOD (Performance.Creature.AuraDistance) still bounds what draws.
Performance.MutationAuras = {
	MaxAuras = 3,
	StackRateScale = { 1, 0.7, 0.55 },
}

-- Creatures carried in hand (HoldVisualController), one per player at most.
Performance.Hold = {
	NearDistance = 70, -- joints every frame
	MidDistance = 150, -- joints at JointRateMid
	JointRateMid = 15, -- Hz
	HideDistance = 260, -- carried fish (and their card) hidden beyond this, unless they are huge
	HideReferenceLength = 2, -- studs, as Creature.HideReferenceLength
	AuraDistance = 120, -- particles/lights off beyond this
}

-- Other players' rods, lines and bobbers (FishingVisualController). The local
-- player's own rod is never culled.
Performance.Fishing = {
	RemoteDistance = 220, -- other players' fishing visuals hidden beyond this (the bite "!" is 140)
	BaitSwayDistance = 60, -- dangling-bait sway physics only within this; farther baits hang still
}

-- Ambient Map.Decor motion (AmbientController). Were ANIMATE_DISTANCE / MAX_ANIMATED.
Performance.Ambient = {
	AnimateDistance = 450, -- studs from the camera; farther instances are frozen
	MaxAnimated = 30, -- instances moved per frame (budget: 30 models x 20 anchored parts)
	UpdateRate = 0, -- Hz; 0 = every frame
	LowEndAnimateDistance = 220,
	LowEndMaxAnimated = 14,
	LowEndUpdateRate = 20, -- Hz: buoys bob slowly, 20 Hz is indistinguishable
}

-- Low-end profile. A device counts as low-end when the HUD runs its compact (phone)
-- layout or the player has set Roblox's graphics quality to MaxSavedQualityLevel or
-- lower (Automatic quality cannot be read from a LocalScript, so it does not count).
Performance.LowEnd = {
	UseCompactLayout = true, -- Kit.IsCompact() (phones, touch-only screens) counts as low-end
	MaxSavedQualityLevel = 3, -- UserGameSettings.SavedQualityLevel 1..3 counts as low-end
	ImpliesLowVfx = true, -- low-end behaves as if the Low VFX setting were on
	DistanceScale = 0.75, -- every LOD distance above is multiplied by this on low-end devices
}

-- Particle emission scale (multiplies authored ParticleEmitter.Rate on creatures).
Performance.Particles = {
	LowVfxRateScale = 0.5, -- Low VFX setting or a low-end device
}

return Performance
