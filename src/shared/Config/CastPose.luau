--!strict
-- Procedural cast / reel body pose (improvement plan 2.7), used by
-- client/Controllers/CastPoseController for EVERY player's character, driven only by
-- the replicated Player attribute `FishingState` (Idle / Waiting / Biting).
--
-- Why procedural and not an Animation Graph (the plan's suggestion): there is no
-- authored animation asset and none can be uploaded from this pipeline. The pose is
-- layered on top of the default Animate script by multiplying an offset into each
-- joint's `Transform` in RunService.PreSimulation (works for Motor6D and for the
-- AnimationConstraint joints of the Avatar Joint Upgrade).
--
-- Swapping in an Animation Graph later:
--   1. Author one graph asset (Avatar tab > Graph Editor) with a state machine on a
--      number parameter `FishingState` (0 Idle, 1 Waiting, 2 Biting) and a boolean
--      `CastFlick` that the Idle -> Waiting transition plays once; mask it to the
--      upper body so the walk cycle keeps the legs.
--   2. In CastPoseController, load it on each character's Animator, keep the
--      attribute -> state mapping it already has, and call
--      track:SetParameter("FishingState", n) instead of writing joints.
--   3. Set `CastPose.Enabled = false` (or delete the joint layer).
--
-- Angles are degrees, per joint, as Vector3(pitch X, yaw Y, roll Z) in the joint's
-- C0 frame. R15 conventions (same as HoldVisualController): +X on a shoulder swings
-- the arm forward/up, +X on an elbow bends it, -X on the waist leans back. R6 rigs
-- have no elbows or waist: only the shoulders' X is used (about the R6 joint's Z).

export type JointKey = "RightShoulder" | "RightElbow" | "LeftShoulder" | "LeftElbow" | "Waist"
-- Keyed by JointKey; typed by string so fields can be read with dot access.
export type Pose = { [string]: Vector3 }

local CastPose = {}

CastPose.Enabled = true

-- Joint keys in a fixed order (so poses blend and write deterministically).
CastPose.Joints = { "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "Waist" } :: { JointKey }

-- Cast timeline, seconds from the moment FishingState goes Idle -> Waiting.
-- `flightTime` is also the bobber's flight / rod whip in FishingVisualController, so
-- the arm flick, the rod snapping forward and the bobber landing finish together.
CastPose.Cast = {
	windUpTime = 0.12, -- arm swings up and back over the shoulder
	flightTime = 0.55, -- end of the forward flick (rod whip and bobber flight end here)
	settleTime = 0.3, -- follow-through eases back into the relaxed hold
}

CastPose.Blend = {
	toBite = 0.12, -- snap into the braced lean when a fish strikes (a jolt, not a drift)
	toWait = 0.3, -- back to the relaxed hold (Biting -> Waiting, or joined mid-cast)
	release = 0.4, -- easing back to the animation-only pose on Idle
}

-- Key poses. The rod is held in the right hand; the left hand works the reel.
CastPose.Poses = {
	-- Line out, waiting: relaxed, rod hand forward, reel hand resting near the reel.
	Hold = {
		RightShoulder = Vector3.new(40, 0, -8),
		RightElbow = Vector3.new(22, 0, 0),
		LeftShoulder = Vector3.new(30, 0, 18),
		LeftElbow = Vector3.new(50, 0, 0),
		Waist = Vector3.new(-3, 5, 0),
	},
	-- Top of the wind-up: rod arm cocked up and back, torso twisted away from the water.
	WindUp = {
		RightShoulder = Vector3.new(150, 0, 14),
		RightElbow = Vector3.new(42, 0, 0),
		LeftShoulder = Vector3.new(18, 0, 10),
		LeftElbow = Vector3.new(30, 0, 0),
		Waist = Vector3.new(-8, -16, 0),
	},
	-- End of the flick: arm thrown forward, torso following through toward the water.
	Flick = {
		RightShoulder = Vector3.new(62, 0, -6),
		RightElbow = Vector3.new(8, 0, 0),
		LeftShoulder = Vector3.new(36, 0, 14),
		LeftElbow = Vector3.new(40, 0, 0),
		Waist = Vector3.new(7, 9, 0),
	},
	-- Fish on: braced lean back, rod arm high, reel hand up at the reel.
	Brace = {
		RightShoulder = Vector3.new(56, 0, -6),
		RightElbow = Vector3.new(36, 0, 0),
		LeftShoulder = Vector3.new(48, 0, 20),
		LeftElbow = Vector3.new(68, 0, 0),
		Waist = Vector3.new(-11, 10, 0),
	},
} :: { [string]: Pose }

-- Continuous motion layered on the key poses (all skipped under reduced motion).
CastPose.Motion = {
	breathSpeed = 1.8, -- rad/s, idle breathing sway while Waiting
	breathAmplitude = 2.2, -- degrees on the shoulders
	crankSpeed = 16, -- rad/s, reel-crank circle while Biting (matches the rod's reel spin)
	crankReelArm = Vector3.new(16, 8, 10), -- degrees, circle on the reel (left) shoulder
	crankReelElbow = 22, -- degrees, forearm pumping on the reel arm
	crankRodArm = Vector3.new(4, 0, 3), -- degrees, small answering wobble on the rod arm
	trembleSpeed = 30, -- rad/s, strain shudder on the rod elbow (matches the rod shake)
	trembleAmplitude = 3, -- degrees
	waistSwaySpeed = 8, -- rad/s, the fish tugging the body while Biting
	waistSwayAmplitude = 2.5, -- degrees
}

-- Performance: the local character is always posed; other players only within this
-- many studs of the camera, and at most this many at once (nearest first).
CastPose.RemoteRadius = 110
CastPose.RemoteRadiusLowVfx = 55 -- when the player turned on the "low VFX" setting
CastPose.MaxRemotePosed = 8

-- Reduced motion: no wind-up swing or crank, slower blends; the poses still read.
CastPose.ReducedMotionBlendScale = 1.8

function CastPose.GetPose(name: string): Pose
	local pose = CastPose.Poses[name]
	assert(pose, "unknown cast pose " .. name)
	return pose
end

return CastPose
