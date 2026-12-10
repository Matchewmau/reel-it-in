--!strict
-- Procedural cast / reel body pose for EVERY player's character (improvement plan 2.7).
--
-- Driven only by the replicated Player attribute `FishingState` (Idle / Waiting /
-- Biting); the server simulates nothing here. Each state has a key pose
-- (Config/CastPose.luau) and this controller blends between them:
--   Idle -> Waiting  wind-up over the shoulder, forward flick timed to the rod whip
--                    and bobber flight, follow-through into a relaxed hold
--   Waiting          relaxed hold with a breathing sway
--   Biting           braced lean back, reel hand cranking, rod elbow straining
--   -> Idle          eases back to the animation-only pose
--
-- Layering: the pose is an offset multiplied into each joint's `Transform`
-- (`offset * Transform`) in RunService.PreSimulation, after the Animator has written
-- the Animate script's tracks, so walking and idling keep playing underneath. Both
-- Motor6D and AnimationConstraint joints (Avatar Joint Upgrade) are accepted, on
-- R15 (shoulders, elbows, waist) and R6 (shoulders only); rigs without the joints
-- are skipped. If no Animator rewrote a joint since our last write, the stored base
-- is reused so offsets never accumulate, and the base is restored on release.
--
-- Ownership: FishingVisualController draws the rod at the right hand's position (its
-- angle comes from the same FishingState timing), so this only moves the hand the
-- rod follows. HoldVisualController owns the arms while a fish is carried (`Held*`
-- attributes), so posing stops for that player as soon as they hold one.
--
-- Performance: the local character is always posed; other players only within
-- `CastPose.RemoteRadius` studs of the camera (halved with the low-VFX setting or on a
-- low-end device, Visual/Lod) and at most `CastPose.MaxRemotePosed` of them, nearest
-- first; characters whose Animator is throttled by the engine are skipped that frame,
-- and streamed-out characters are never posed. Tagged RII.CastPose in the MicroProfiler.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local CastPose = require(Shared.Config.CastPose)
local Performance = require(Shared.Config.Performance)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Lod = require(script.Parent.Parent.Visual.Lod)

type JointKey = CastPose.JointKey
type Pose = CastPose.Pose

type JointSlot = {
	joint: Instance, -- Motor6D or AnimationConstraint
	base: CFrame, -- the animation's Transform this frame (what our offset multiplies)
	lastWritten: CFrame?, -- what we wrote, to tell whether the Animator overwrote it
}

type Rig = {
	character: Model,
	isR6: boolean,
	joints: { [string]: JointSlot }, -- by JointKey
	animator: Animator?,
	humanoid: Humanoid?,
}

type Entry = {
	rig: Rig?,
	rigCheckedAt: number,
	seen: boolean, -- false until this player's state has been observed once
	state: string,
	stateAt: number,
	casting: boolean, -- this Waiting began with an Idle -> Waiting we saw (play the cast)
	from: Pose, -- pose at the last state change (blends start here)
	current: Pose, -- pose applied last frame
	active: boolean, -- currently writing joints
}

local RIG_RETRY_SECONDS = 1 -- how often a character without the needed joints is rechecked

local LocalPlayer = Players.LocalPlayer

local CastPoseController = {}

local entries: { [Player]: Entry } = {}
local reducedMotion = false

-- Pose helpers -------------------------------------------------------------------------

local function zeroPose(): Pose
	local pose: Pose = {}
	for _, key: JointKey in CastPose.Joints do
		pose[key] = Vector3.zero
	end
	return pose
end

local ZERO = zeroPose()

local function copyInto(out: Pose, source: Pose)
	for _, key: JointKey in CastPose.Joints do
		out[key] = source[key] or Vector3.zero
	end
end

local function lerpInto(out: Pose, a: Pose, b: Pose, t: number)
	for _, key: JointKey in CastPose.Joints do
		local va = a[key] or Vector3.zero
		local vb = b[key] or Vector3.zero
		out[key] = va:Lerp(vb, t)
	end
end

local function easeOut(t: number): number
	local c = math.clamp(t, 0, 1)
	return 1 - (1 - c) * (1 - c)
end

local function easeIn(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c
end

local function blendTime(seconds: number): number
	return if reducedMotion then seconds * CastPose.ReducedMotionBlendScale else seconds
end

-- Continuous motion on top of a key pose (breathing, crank, strain). Writes into `out`.
local function addMotion(out: Pose, state: string, now: number)
	if reducedMotion then
		return
	end
	local m = CastPose.Motion
	if state == "Waiting" then
		local breath = math.sin(now * m.breathSpeed) * m.breathAmplitude
		out.RightShoulder = (out.RightShoulder or Vector3.zero) + Vector3.new(breath, 0, 0)
		out.LeftShoulder = (out.LeftShoulder or Vector3.zero) + Vector3.new(breath * 0.5, 0, 0)
	elseif state == "Biting" then
		local angle = now * m.crankSpeed
		local s, c = math.sin(angle), math.cos(angle)
		local reel = m.crankReelArm
		out.LeftShoulder = (out.LeftShoulder or Vector3.zero) + Vector3.new(s * reel.X, c * reel.Y, c * reel.Z)
		out.LeftElbow = (out.LeftElbow or Vector3.zero) + Vector3.new(c * m.crankReelElbow, 0, 0)
		local rod = m.crankRodArm
		local tremble = math.sin(now * m.trembleSpeed) * m.trembleAmplitude
		out.RightShoulder = (out.RightShoulder or Vector3.zero) + Vector3.new(s * rod.X, 0, c * rod.Z)
		out.RightElbow = (out.RightElbow or Vector3.zero) + Vector3.new(tremble, 0, 0)
		local sway = math.sin(now * m.waistSwaySpeed) * m.waistSwayAmplitude
		out.Waist = (out.Waist or Vector3.zero) + Vector3.new(sway, 0, 0)
	end
end

-- The pose this player should have right now. Returns whether it is fully at rest
-- (Idle and the release blend finished), so joints can be handed back.
local scratch: Pose = zeroPose()
local function evaluate(entry: Entry, now: number, out: Pose): boolean
	local since = now - entry.stateAt
	local state = entry.state

	if state == "Waiting" and entry.casting and not reducedMotion then
		local cast = CastPose.Cast
		if since < cast.windUpTime then
			lerpInto(out, entry.from, CastPose.GetPose("WindUp"), easeOut(since / cast.windUpTime))
			return false
		elseif since < cast.flightTime then
			-- Accelerating like the rod's whip (t^2), so the hand and rod snap forward together.
			local t = (since - cast.windUpTime) / (cast.flightTime - cast.windUpTime)
			lerpInto(out, CastPose.GetPose("WindUp"), CastPose.GetPose("Flick"), easeIn(t))
			return false
		elseif since < cast.flightTime + cast.settleTime then
			copyInto(scratch, CastPose.GetPose("Hold"))
			addMotion(scratch, state, now)
			lerpInto(out, CastPose.GetPose("Flick"), scratch, easeOut((since - cast.flightTime) / cast.settleTime))
			return false
		end
		-- Cast finished: plain hold from here on.
		copyInto(out, CastPose.GetPose("Hold"))
		addMotion(out, state, now)
		return false
	end

	local goalName: string?
	local duration: number
	if state == "Biting" then
		goalName = "Brace"
		duration = blendTime(CastPose.Blend.toBite)
	elseif state == "Waiting" then
		goalName = "Hold"
		duration = blendTime(CastPose.Blend.toWait)
	else
		goalName = nil
		duration = blendTime(CastPose.Blend.release)
	end

	if goalName then
		copyInto(scratch, CastPose.GetPose(goalName))
		addMotion(scratch, state, now)
	else
		copyInto(scratch, ZERO)
	end
	local t = if duration > 0 then since / duration else 1
	lerpInto(out, entry.from, scratch, easeOut(t))
	return goalName == nil and t >= 1
end

-- Rig discovery ------------------------------------------------------------------------

local function isJoint(instance: Instance): boolean
	-- Accept both joint kinds: Avatar Joint Upgrade rigs use AnimationConstraint.
	return instance:IsA("AnimationConstraint") or instance:IsA("Motor6D")
end

local function findJoint(character: Model, partName: string, jointName: string): Instance?
	local part = character:FindFirstChild(partName)
	local direct = part and part:FindFirstChild(jointName)
	if direct and isJoint(direct) then
		return direct
	end
	-- Fall back to a name search in case a rig parents its joints elsewhere.
	for _, descendant in character:GetDescendants() do
		if descendant.Name == jointName and isJoint(descendant) then
			return descendant
		end
	end
	return nil
end

local function slot(joint: Instance?): JointSlot?
	if not joint then
		return nil
	end
	return { joint = joint, base = (joint :: any).Transform, lastWritten = nil }
end

local function buildRig(character: Model): Rig?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local joints: { [string]: JointSlot } = {}

	local isR6 = (humanoid ~= nil and humanoid.RigType == Enum.HumanoidRigType.R6)
		or (character:FindFirstChild("Torso") ~= nil and character:FindFirstChild("UpperTorso") == nil)
	if isR6 then
		joints.RightShoulder = slot(findJoint(character, "Torso", "Right Shoulder")) :: JointSlot
		joints.LeftShoulder = slot(findJoint(character, "Torso", "Left Shoulder")) :: JointSlot
	else
		joints.RightShoulder = slot(findJoint(character, "RightUpperArm", "RightShoulder")) :: JointSlot
		joints.RightElbow = slot(findJoint(character, "RightLowerArm", "RightElbow")) :: JointSlot
		joints.LeftShoulder = slot(findJoint(character, "LeftUpperArm", "LeftShoulder")) :: JointSlot
		joints.LeftElbow = slot(findJoint(character, "LeftLowerArm", "LeftElbow")) :: JointSlot
		joints.Waist = slot(findJoint(character, "UpperTorso", "Waist")) :: JointSlot
	end
	-- The rod arm is the minimum; without it there is nothing worth posing.
	if joints.RightShoulder == nil then
		return nil
	end
	return {
		character = character,
		isR6 = isR6,
		joints = joints,
		animator = animator,
		humanoid = humanoid,
	}
end

local function rigValid(rig: Rig, character: Model): boolean
	if rig.character ~= character then
		return false
	end
	for _, jointSlot in rig.joints do
		if jointSlot.joint.Parent == nil then
			return false
		end
	end
	return true
end

-- Joint writes -------------------------------------------------------------------------

local function offsetFor(rig: Rig, key: JointKey, degrees: Vector3): CFrame?
	if rig.isR6 then
		-- R6 shoulders pitch about their own Z axis, mirrored for the left arm.
		if key == "RightShoulder" then
			return CFrame.Angles(0, 0, math.rad(degrees.X))
		elseif key == "LeftShoulder" then
			return CFrame.Angles(0, 0, -math.rad(degrees.X))
		end
		return nil
	end
	return CFrame.Angles(math.rad(degrees.X), math.rad(degrees.Y), math.rad(degrees.Z))
end

local function writeJoint(jointSlot: JointSlot, offset: CFrame)
	local joint = jointSlot.joint :: any
	local current: CFrame = joint.Transform
	-- If nothing rewrote the joint since our last frame (no Animator, or no track on
	-- it), our own previous result is still there: reuse the stored base instead of
	-- stacking another offset on top of it.
	local lastWritten = jointSlot.lastWritten
	local base = if lastWritten ~= nil and current == lastWritten then jointSlot.base else current
	jointSlot.base = base
	local value = offset * base
	joint.Transform = value
	jointSlot.lastWritten = value
end

local function releaseRig(rig: Rig)
	for _, jointSlot in rig.joints do
		local joint = jointSlot.joint :: any
		-- Only restore if our write is still in place (another controller, e.g. the
		-- carried-fish pose, may have taken the joint over this frame).
		if jointSlot.lastWritten ~= nil and joint.Parent ~= nil and joint.Transform == jointSlot.lastWritten then
			joint.Transform = jointSlot.base
		end
		jointSlot.lastWritten = nil
	end
end

local function applyPose(rig: Rig, pose: Pose)
	for _, key: JointKey in CastPose.Joints do
		local jointSlot = rig.joints[key]
		local degrees = pose[key]
		if jointSlot and degrees then
			local offset = offsetFor(rig, key, degrees)
			if offset then
				writeJoint(jointSlot, offset)
			end
		end
	end
end

-- Per-player update --------------------------------------------------------------------

local function newEntry(): Entry
	return {
		rig = nil,
		rigCheckedAt = -math.huge,
		seen = false,
		state = "Idle",
		stateAt = 0,
		casting = false,
		from = zeroPose(),
		current = zeroPose(),
		active = false,
	}
end

local function stop(entry: Entry)
	local rig = entry.rig
	if entry.active and rig then
		releaseRig(rig)
	end
	entry.active = false
	copyInto(entry.current, ZERO)
end

local function observeState(entry: Entry, player: Player, now: number)
	local raw = player:GetAttribute("FishingState")
	local state = if raw == "Waiting" or raw == "Biting" then raw else "Idle"
	if not entry.seen then
		-- First look at this player: if they are already mid-cast, skip the flick.
		entry.seen = true
		entry.state = state
		entry.stateAt = now
		entry.casting = false
		copyInto(entry.from, entry.current)
		return
	end
	if state ~= entry.state then
		entry.casting = entry.state == "Idle" and state == "Waiting"
		entry.state = state
		entry.stateAt = now
		copyInto(entry.from, entry.current)
	end
end

local function getRig(entry: Entry, character: Model, now: number): Rig?
	local rig = entry.rig
	if rig and rigValid(rig, character) then
		return rig
	end
	if rig then
		stop(entry)
		entry.rig = nil
	end
	if now - entry.rigCheckedAt < RIG_RETRY_SECONDS then
		return nil
	end
	entry.rigCheckedAt = now
	entry.rig = buildRig(character)
	return entry.rig
end

-- Whether this player's character may be posed at all this frame (rod out, alive,
-- not carrying a fish).
local function poseable(player: Player): Model?
	if type(player:GetAttribute("RodId")) ~= "string" then
		return nil
	end
	if player:GetAttribute("HeldSpecies") ~= nil then
		return nil -- HoldVisualController owns the arms
	end
	local character = player.Character
	-- A streamed-out character is parented to nil but keeps its parts: skip it.
	if not character or not character:IsDescendantOf(Workspace) or not character:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return nil
	end
	return character
end

local function step(entry: Entry, character: Model, now: number)
	local rig = getRig(entry, character, now)
	if not rig then
		return
	end
	-- An engine-throttled Animator only re-evaluates some frames; layering on top of a
	-- stale Transform would compound, so skip that character this frame.
	local animator = rig.animator
	if animator and animator.Parent ~= nil and animator.EvaluationThrottled then
		return
	end

	local atRest = evaluate(entry, now, entry.current)
	if atRest then
		if entry.active then
			stop(entry)
		end
		return
	end
	applyPose(rig, entry.current)
	entry.active = true
end

local function update()
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	local cameraPos = if camera then camera.CFrame.Position else Vector3.zero
	-- Low VFX setting or a low-end device (Visual/Lod) poses fewer remote characters.
	local radius = if Lod.LowVfx() then CastPose.RemoteRadiusLowVfx else CastPose.RemoteRadius

	-- Remote candidates, nearest first, capped.
	local remote: { { player: Player, character: Model, distance: number } } = {}
	for _, player in Players:GetPlayers() do
		local entry = entries[player]
		if not entry then
			entry = newEntry()
			entries[player] = entry
		end
		observeState(entry, player, now)

		local character = poseable(player)
		if not character or (entry.state == "Idle" and not entry.active) then
			if entry.active then
				stop(entry)
			end
			continue
		end
		if player == LocalPlayer then
			step(entry, character, now)
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local distance = (root.Position - cameraPos).Magnitude
		if distance <= radius then
			table.insert(remote, { player = player, character = character, distance = distance })
		elseif entry.active then
			stop(entry)
		end
	end

	table.sort(remote, function(a, b)
		return a.distance < b.distance
	end)
	for index, candidate in remote do
		local entry = entries[candidate.player]
		if index <= CastPose.MaxRemotePosed then
			step(entry, candidate.character, now)
		elseif entry.active then
			stop(entry)
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------

function CastPoseController.Init()
	-- Read-only use of the player's preferences.
	ClientSettings.OnChanged(function(settings)
		reducedMotion = settings.reducedMotion
	end)
end

function CastPoseController.Start()
	if not CastPose.Enabled then
		return
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local entry = entries[player]
		if entry then
			stop(entry)
			entries[player] = nil
		end
	end)
	-- PreSimulation: after the Animator wrote this frame's tracks, before the joints
	-- are solved, which is where layered Transform offsets belong.
	RunService.PreSimulation:Connect(function()
		debug.profilebegin(Performance.ProfilerTags.CastPose)
		update()
		debug.profileend()
	end)
end

return CastPoseController
