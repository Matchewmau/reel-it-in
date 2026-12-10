--!strict
-- Casting input + the reeling minigame overlay + caught fish celebration modal.
--
-- The minigame is simulated here for instant feedback: hold to push your catch
-- zone right, release to let it drift left, keep the fish inside the zone to
-- fill the bar. The server already knows what is on the line and only accepts
-- this client's win/lose report if it is plausible (see FishingService).
--
-- Reel mastery (plan 2.2): each species moves with a personality the server sends
-- in the Bite payload (Config/ReelProfiles), and a reel where the fish never left
-- the zone is reported as a Perfect (Config/ReelMastery), which the server checks
-- and rewards. The catch reveal escalates by rarity (plan 2.7, ReelMastery.Reveal).

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Prestige = require(Shared.Config.Prestige)
local Baits = require(Shared.Config.Baits)
local Biomes = require(Shared.Config.Biomes)
local ReelProfiles = require(Shared.Config.ReelProfiles)
local ReelMastery = require(Shared.Config.ReelMastery)
local Performance = require(Shared.Config.Performance)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local ClientState = require(script.Parent.Parent.ClientState)
local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local FishingVisualController = require(script.Parent.FishingVisualController)
local HUDController = require(script.Parent.HUDController)
local Kit = require(script.Parent.Parent.UI.Kit)
local ModelPreview = require(script.Parent.Parent.UI.ModelPreview)
local Effects = require(script.Parent.Parent.Visual.Effects)
local Lod = require(script.Parent.Parent.Visual.Lod)

type ReelDifficulty = Rarities.ReelDifficulty
type BitePayload = {
	castId: number,
	speciesId: string,
	rarity: Types.Rarity,
	reel: ReelDifficulty,
	motion: ReelProfiles.ReelMotion?, -- movement personality (absent from an older server)
	combo: number?, -- current Perfect streak
	assisted: boolean?, -- the reel assist setting shaped this reel
}

local Theme = Kit.Theme
local player = Players.LocalPlayer

local ZONE_ACCEL = 2.6 -- bar-lengths / s^2
local ZONE_MAX_SPEED = 1.3
local BITE_GRACE = 0.6 -- seconds before progress can drain
local CLIENT_REEL_TIMEOUT = 60
-- Unattended catches are kept after ReelMastery.Reveal(...).hold seconds. Casting again keeps one immediately.
local CATCH_CARD_DELAY = 0.80 -- Lets the 0.75s parabolic fish leap into raised hands finish cleanly.
local CARD_SLIDE_TWEEN = TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SINK_ACTION = "ReelItInReelSink"
local CAST_HELP_TIME = 8 -- seconds a blocked-cast fix-it prompt stays up
local CAST_RETRY_GAP = 0.85 -- FishingService rate-limits Cast to one per 0.75 s; plus latency slack
local SNAP_STAMP_TIME = 0.75 -- seconds the "SNAP!" stamp is on screen
local SNAP_TRAUMA = 0.3 -- camera shake when the line breaks
local SNAP_RECENT_CAST = 3 -- seconds back to look for the bobber position
local REVEAL_BURST_STAGGER = 0.12 -- seconds between the reveal's voxel bursts
local REVEAL_BURST_RADIUS = 3 -- studs around the player the bursts ring out at
local GLOW_IDLE_TRANSPARENCY = 0.72 -- rarity glow behind the specimen at rest
local GLOW_PULSE_TRANSPARENCY = 0.4 -- ...and at the top of an Epic+ pulse

local HOLD_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.E] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonR2] = true,
}

local PROGRESS_HEALTHY_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 253, 255)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(132, 232, 250)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(58, 178, 224)),
})

local PROGRESS_LOW_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 168, 136)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(242, 86, 72)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 36, 36)),
})

local TENSION_TRACK_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("#2E141A")),
	ColorSequenceKeypoint.new(0.2, Color3.fromHex("#0D1420")),
	ColorSequenceKeypoint.new(0.8, Color3.fromHex("#0D1420")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("#2E141A")),
})

local ZONE_INSIDE_GRADIENT = ColorSequence.new(Color3.fromHex("#52FF88"), Color3.fromHex("#1ED65A"))
local ZONE_OUTSIDE_GRADIENT = ColorSequence.new(Color3.fromHex("#26D45C"), Color3.fromHex("#138A38"))
local ZONE_EDGE_OUTSIDE = Color3.fromHex("#B8FFD0")
local ZONE_EDGE_INSIDE = Color3.fromHex("#FFFFFF")
local FISH_OUTSIDE_STROKE = Color3.fromHex("#0A101A")
local FISH_INSIDE_STROKE = Color3.fromHex("#FFFFFF")
local TEXT_INK = Color3.fromRGB(14, 19, 28)

local HOVER_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local ReelController = {}

local rng = Random.new()
type State = "Idle" | "Casting" | "Waiting" | "Reeling" | "Result"
local state: State = "Idle"
local castId = 0
local heldInputs = 0
local promptsShown = 0
local reelConnection: RBXScriptConnection? = nil

local gui: ScreenGui
local statusLabel: TextLabel

-- Reeling HUD refs
local reelFrame: Frame
local reelTitle: TextLabel
local reelBannerAccent: UIStroke
local progressLabel: TextLabel
local comboLabel: TextLabel
local flawlessLabel: TextLabel
local progressFill: Frame
local progressGradient: UIGradient
local track: Frame
local zoneFrame: Frame
local zoneGradient: UIGradient
local zoneStroke: UIStroke
local zoneLeftEdge: Frame
local zoneRightEdge: Frame
local fishNeedle: Frame
local fishMarker: Frame
local fishMarkerScale: UIScale
local fishMarkerStroke: UIStroke

-- Catch celebration modal refs
local card: Frame
local cardScale: UIScale
local previewGlow: Frame
local previewOuterStroke: UIStroke
local previewMountGradient: UIGradient
local previewStroke: UIStroke
local cardBanner: TextLabel
local cardTag: TextLabel
local cardTagStroke: UIStroke
local colossalBadge: TextLabel
local cardName: TextLabel
local cardDetail: TextLabel
local cardIncome: TextLabel
local cardPreview: Frame
local keepButton: TextButton
local sellButton: TextButton
local saleLabel: TextLabel
local keepCaption: TextLabel

-- Line snap stamp + blocked-cast fix-it prompt refs
local snapLabel: TextLabel
local snapScale: UIScale
local perfectLabel: TextLabel
local perfectScale: UIScale
local perfectCombo: TextLabel
local perfectSeq = 0
local castHelp: Frame
local castHelpScale: UIScale
local castHelpText: TextLabel
local castHelpButton: TextButton
local castHelpCaption: TextLabel
local castHelpAction: (() -> ())? = nil
local castHelpSeq = 0
local lastCastAttempt = -math.huge
local autoSellNoticeShown = false

local catchUid: string? = nil
local catchAutoSold = false -- the shown catch was sold to make backpack room
local catchRevealSeq = 0
local cardSlideTween: Tween? = nil
local cardScaleTween: Tween? = nil
local glowTween: Tween? = nil
local selling = false
local previousSelection: GuiObject? = nil

type SavedMovement = {
	humanoid: Humanoid,
	walkSpeed: number,
	jumpPower: number,
	jumpHeight: number,
	useJumpPower: boolean,
}
local savedMovement: SavedMovement? = nil

local function setMovementLocked(locked: boolean)
	if locked then
		if savedMovement then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		savedMovement = {
			humanoid = humanoid,
			walkSpeed = humanoid.WalkSpeed,
			jumpPower = humanoid.JumpPower,
			jumpHeight = humanoid.JumpHeight,
			useJumpPower = humanoid.UseJumpPower,
		}
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	else
		local saved = savedMovement
		savedMovement = nil
		if saved and saved.humanoid.Parent then
			saved.humanoid.UseJumpPower = saved.useJumpPower
			saved.humanoid.WalkSpeed = saved.walkSpeed
			saved.humanoid.JumpPower = saved.jumpPower
			saved.humanoid.JumpHeight = saved.jumpHeight
		end
	end
end

-- Reads `state` without the analyzer narrowing it to whatever the enclosing
-- function last assigned (deferred callbacks run after it has changed).
local function inState(expected: State): boolean
	return state == expected
end

local function setStatus(text: string?)
	statusLabel.Text = text or ""
	statusLabel.Visible = text ~= nil
end

local function isHoldInput(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or HOLD_KEYS[input.KeyCode] == true
end

-- Catch reveal ------------------------------------------------------------------------

local function dismissCatch()
	if selling or not catchUid then
		return
	end
	catchRevealSeq += 1
	if cardSlideTween then
		cardSlideTween:Cancel()
		cardSlideTween = nil
	end
	if cardScaleTween then
		cardScaleTween:Cancel()
		cardScaleTween = nil
	end
	if glowTween then
		glowTween:Cancel()
		glowTween = nil
	end
	previewGlow.BackgroundTransparency = GLOW_IDLE_TRANSPARENCY
	if GuiService.SelectedObject == keepButton or GuiService.SelectedObject == sellButton then
		GuiService.SelectedObject = if previousSelection and previousSelection.Parent then previousSelection else nil
	end
	previousSelection = nil
	catchUid = nil
	catchAutoSold = false
	card.Visible = false
	cardPreview:ClearAllChildren()
	state = "Idle"
end

local function sellCatch()
	local uid = catchUid
	if selling or not uid then
		return
	end
	if catchAutoSold then
		dismissCatch()
		return
	end
	selling = true
	local priceLabel = saleLabel.Text
	saleLabel.Text = "SELLING…"
	local response = Net.Invoke("SellCreature", uid)
	selling = false
	saleLabel.Text = priceLabel
	if response.ok then
		dismissCatch()
		HUDController.Toast(`Sold for {Format.Number(response.gold)} Gold.`, "good")
	else
		HUDController.Toast(tostring(response.error or "Couldn't sell this catch."), "bad")
		if HUDController.IsPanelOpen() then
			dismissCatch()
		end
	end
end

local function celebrateCatch(rarityColor: Color3, count: number)
	local colors = {
		Theme.Gold,
		rarityColor,
		Color3.fromRGB(85, 224, 212),
		Color3.fromRGB(255, 134, 152),
		Color3.fromRGB(255, 244, 168),
	}
	for i = 1, count do
		local side = if i % 2 == 0 then -1 else 1
		local startX = 0.5 + side * rng:NextNumber(0.06, 0.44)
		local startY = rng:NextNumber(0.02, 0.22)
		local w = rng:NextInteger(5, 8)
		local h = rng:NextInteger(7, 12)
		local fleck = Kit.Frame({
			Name = "Confetti",
			BackgroundColor3 = colors[(i - 1) % #colors + 1],
			Position = UDim2.fromScale(startX, startY),
			Size = UDim2.fromOffset(w, h),
			Rotation = rng:NextNumber(-75, 75),
			ZIndex = 20,
			Parent = card,
		})
		Kit.Corner(fleck, 2)
		local duration = rng:NextNumber(0.65, 1.15)
		local driftX = side * rng:NextNumber(0.06, 0.2)
		local dropY = rng:NextNumber(0.32, 0.56)
		TweenService:Create(fleck, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(startX + driftX, startY + dropY),
			Rotation = fleck.Rotation + side * rng:NextNumber(120, 260),
			BackgroundTransparency = 1,
		}):Play()
		Debris:AddItem(fleck, duration)
	end
end

-- Short "PERFECT!" stamp (plus the combo and the weight it added) the moment the
-- server confirms a Perfect. Same spot as the "SNAP!" stamp: they never overlap.
local function playPerfectStamp(combo: number, bonus: number)
	perfectSeq += 1
	local seq = perfectSeq
	local cfg = ReelMastery.PerfectStamp
	local bonusText = `+{string.format("%.3g", bonus * 100)}% weight`
	perfectCombo.Text = if combo >= 2 then `COMBO x{combo}  •  {bonusText}` else bonusText
	perfectLabel.Visible = true
	perfectLabel.TextTransparency = 0
	perfectCombo.TextTransparency = 0
	perfectLabel.Rotation = rng:NextNumber(-6, 6)
	perfectScale.Scale = 0.5
	TweenService:Create(perfectScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1.08,
	}):Play()
	AudioController.Play(cfg.Sound, 1 + math.max(combo - 1, 0) * cfg.ComboPitchStep, cfg.Volume)

	local fadeInfo =
		TweenInfo.new(cfg.Time * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, cfg.Time * 0.5)
	TweenService:Create(perfectCombo, fadeInfo, { TextTransparency = 1 }):Play()
	local fade = TweenService:Create(perfectLabel, fadeInfo, { TextTransparency = 1 })
	fade.Completed:Once(function(playbackState: Enum.PlaybackState)
		if playbackState == Enum.PlaybackState.Completed and perfectSeq == seq then
			perfectLabel.Visible = false
		end
	end)
	fade:Play()
end

-- The reveal's blocky bursts: one at the player's feet, the rest ringed around them.
local function playRevealBursts(color: Color3, beat: ReelMastery.RevealBeat, lowVfx: boolean)
	local bursts = if lowVfx then math.min(beat.bursts, 1) else beat.bursts
	if bursts <= 0 or beat.cubes <= 0 then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local cubes = if lowVfx then math.ceil(beat.cubes / 2) else beat.cubes
	local feet = root.Position - Vector3.new(0, root.Size.Y * 0.5 + 2, 0)
	for i = 1, bursts do
		local offset = Vector3.zero
		if i > 1 then
			local angle = (i - 1) / math.max(bursts - 1, 1) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * REVEAL_BURST_RADIUS
		end
		task.delay((i - 1) * REVEAL_BURST_STAGGER, function()
			Effects.VoxelBurst(feet + offset, color, cubes, if i == 1 then 1.2 else 0.9)
		end)
	end
end

local function showCatch(response: { [string]: any })
	local creature = response.creature :: Types.CreatureInstance
	local species = Creatures.Get(creature.speciesId)
	if not species then
		state = "Idle"
		return
	end
	local info = Rarities.Get(species.rarity)
	local mutation = Mutations.Get(creature.mutation)

	catchUid = creature.uid
	local perfect = response.perfect == true
	local combo = if type(response.combo) == "number" then response.combo else 0
	local perfectBonus = if type(response.perfectBonus) == "number" then response.perfectBonus else 0
	if creature.colossal then
		cardBanner.Text = "★ COLOSSAL CATCH! ★"
	elseif response.isNew then
		cardBanner.Text = "YOU CAUGHT A NEW CREATURE!"
	elseif perfect then
		cardBanner.Text = if combo >= 2 then `★ PERFECT x{combo}! ★` else "★ PERFECT CATCH! ★"
	else
		cardBanner.Text = "YOU LANDED A CATCH!"
	end

	cardTag.Text = string.upper(species.rarity)
	cardTag.TextColor3 = info.color
	cardTagStroke.Color = info.color
	colossalBadge.Visible = creature.colossal

	cardName.Text = species.name
	local details = { `[{species.rarity}]`, Format.Weight(creature.weight) }
	if creature.mutation ~= "Normal" then
		table.insert(details, `{mutation.name} ×{mutation.multiplier}`)
	end
	if perfect then
		table.insert(details, `Perfect +{string.format("%.3g", perfectBonus * 100)}%`)
	end
	cardDetail.Text = table.concat(details, "  •  ")
	cardIncome.Text = `{Format.Rate(response.goldPerSec :: number)} in your pond`

	-- A full backpack sold this very fish (everything else was worth more or locked):
	-- still celebrate it, but the card reports the sale instead of offering one.
	local autoSold = response.autoSold
	catchAutoSold = type(autoSold) == "table" and autoSold.uid == creature.uid
	keepCaption.Text = if catchAutoSold then "NICE!" else "KEEP"
	sellButton.Interactable = not catchAutoSold
	sellButton.AutoButtonColor = not catchAutoSold
	previewGlow.BackgroundColor3 = info.color
	previewOuterStroke.Color = if creature.colossal then Theme.Gold else info.color
	previewStroke.Color = info.color:Lerp(Color3.new(1, 1, 1), 0.45)
	previewMountGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, info.color:Lerp(Color3.fromRGB(64, 74, 94), 0.55)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(48, 56, 72)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 30, 42)),
	})
	if catchAutoSold then
		saleLabel.Text = `AUTO-SOLD +{Format.Number(autoSold.gold :: number)}g`
		cardIncome.Text = "Backpack full: sold for space"
	else
		local snapshot = ClientState.Snapshot
		local prestige = if snapshot then snapshot.prestige else nil
		saleLabel.Text = `SELL FOR {Format.Number(Prestige.SellValue(prestige, creature))}g`
	end

	-- Spinning 3D model of the catch, in its mutation colours.
	cardPreview:ClearAllChildren()
	local preview = ModelPreview.Create({ kind = "Creature", id = species.id, mutation = creature.mutation })
	preview.Size = UDim2.fromScale(1, 1)
	preview.Parent = cardPreview
	ModelPreview.SetSpin(preview, true)

	-- Rarity-escalated reveal (plan 2.7, ReelMastery.Reveal). The catch sound plays as
	-- the fish erupts; the card lands when the 0.75 s leap into raised hands is over,
	-- plus a held beat that grows with rarity. Rare+ land it with a flash, a sting and
	-- blocky bursts; Commons slide straight in and are dismissed by the next cast.
	local beat = ReelMastery.Reveal(species.rarity, creature.colossal)
	local settings = ClientSettings.Get()
	local accent = if creature.colossal and not Rarities.IsAtLeast(species.rarity, "Legendary")
		then Theme.Gold
		else info.color
	AudioController.PlayCatchRarity(species.rarity)
	if beat.buildup then
		AudioController.Play(beat.buildup)
	end
	if perfect then
		playPerfectStamp(combo, perfectBonus)
	end

	catchRevealSeq += 1
	local mySeq = catchRevealSeq
	card.Visible = false
	task.delay(CATCH_CARD_DELAY + beat.pause, function()
		if catchRevealSeq ~= mySeq or catchUid ~= creature.uid then
			return
		end

		-- The landing beat (CameraController skips shake, punch and flash on Reduced Motion).
		if beat.flash > 0 then
			CameraController.FlashScreen(accent, beat.flash, 0.35)
		end
		if beat.fovPunch > 0 then
			CameraController.PunchFOV(beat.fovPunch, 0.35)
		end
		if beat.trauma > 0 then
			CameraController.AddTrauma(beat.trauma)
		end
		if beat.sting then
			AudioController.Play(beat.sting, beat.stingPitch, beat.stingVolume)
		end
		playRevealBursts(accent, beat, settings.lowVfx or Lod.LowVfx())

		local compact = Kit.IsCompact()
		local targetY = if compact then 0.48 else 0.50
		local targetOffsetX = if compact then -12 else -22
		card.Position = UDim2.new(1, 40, targetY, 0)
		cardScale.Scale = 0.92
		card.Visible = true

		if cardSlideTween then
			cardSlideTween:Cancel()
		end
		if cardScaleTween then
			cardScaleTween:Cancel()
		end
		local slideTween =
			TweenService:Create(card, CARD_SLIDE_TWEEN, { Position = UDim2.new(1, targetOffsetX, targetY, 0) })
		local scaleTween = TweenService:Create(cardScale, CARD_SLIDE_TWEEN, { Scale = 1 })
		cardSlideTween = slideTween
		cardScaleTween = scaleTween
		slideTween:Play()
		scaleTween:Play()

		local confetti = math.max(beat.confetti, if response.isNew or perfect then 14 else 0)
		if settings.lowVfx or Lod.LowVfx() then
			confetti = math.ceil(confetti / 2)
		end
		if confetti > 0 then
			celebrateCatch(accent, confetti)
		end

		-- Epic+ keep a slow rarity glow breathing behind the specimen while the card is up.
		if glowTween then
			glowTween:Cancel()
			glowTween = nil
		end
		previewGlow.BackgroundTransparency = GLOW_IDLE_TRANSPARENCY
		if beat.glowPulse and not settings.reducedMotion then
			local pulse = TweenService:Create(
				previewGlow,
				TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = GLOW_PULSE_TRANSPARENCY }
			)
			glowTween = pulse
			pulse:Play()
		end

		if string.find(UserInputService:GetLastInputType().Name, "Gamepad") then
			previousSelection = GuiService.SelectedObject
			GuiService.SelectedObject = keepButton
		end

		-- Unattended catches stay in the backpack. Leave the choice open for gamepad focus.
		task.delay(beat.hold, function()
			if
				catchRevealSeq == mySeq
				and catchUid == creature.uid
				and GuiService.SelectedObject ~= keepButton
				and GuiService.SelectedObject ~= sellButton
			then
				dismissCatch()
			end
		end)
	end)
end

-- Minigame ----------------------------------------------------------------------------

-- The lost-fish moment: the line visibly breaks between rod tip and bobber, a
-- sharp twang, a small camera jolt and a short "SNAP!" stamp. Kept brief so the
-- next cast is one tap away.
local function playLineSnap()
	local rodTip = FishingVisualController.GetRodTip(player)
	local water = FishingVisualController.GetRecentCastPoint(player, SNAP_RECENT_CAST)
	if water and rodTip then
		Effects.LineSnap(rodTip, water)
	elseif water then
		Effects.LineSnap(water + Vector3.new(0, 5, 0), water)
	end
	AudioController.Play("LineSnap")
	CameraController.AddTrauma(SNAP_TRAUMA)

	snapLabel.Visible = true
	snapLabel.TextTransparency = 0
	snapLabel.Rotation = rng:NextNumber(-8, 8)
	snapScale.Scale = 0.6
	TweenService:Create(snapScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1.1,
	}):Play()
	local fade = TweenService:Create(
		snapLabel,
		TweenInfo.new(
			SNAP_STAMP_TIME * 0.5,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			0,
			false,
			SNAP_STAMP_TIME * 0.5
		),
		{ TextTransparency = 1 }
	)
	fade.Completed:Once(function(playbackState: Enum.PlaybackState)
		if playbackState == Enum.PlaybackState.Completed then
			snapLabel.Visible = false
		end
	end)
	fade:Play()
end

-- `perfect`: the fish never left the zone (a claim the server checks; see FishingService).
local function finishReel(success: boolean, perfect: boolean)
	if state ~= "Reeling" then
		return
	end
	state = "Result"
	setMovementLocked(false)
	AudioController.StopLoop("reel")
	CameraController.SetTargetFOV(nil)
	ContextActionService:UnbindAction(SINK_ACTION)
	if reelConnection then
		reelConnection:Disconnect()
		reelConnection = nil
	end
	reelFrame.Visible = false

	-- A lost reel snaps right away (the bobber is still drawn); a "win" the server
	-- refuses snaps once the answer arrives.
	if not success then
		playLineSnap()
	end
	local response = Net.Invoke("ReelFinish", castId, success, success and perfect)
	if response.ok and response.caught then
		showCatch(response)
	else
		if success then
			playLineSnap()
		end
		HUDController.Toast(
			if response.baitRefunded == true then "The fish got away. Your bait was saved." else "The fish got away.",
			"info"
		)
		task.wait(0.6)
		state = "Idle"
	end
end

local function startReel(payload: BitePayload)
	local species = Creatures.Get(payload.speciesId)
	local info = Rarities.Get(payload.rarity)
	local reel = payload.reel

	state = "Reeling"
	HUDController.ClosePanel()
	heldInputs = 0
	-- Swallow the hold keys while reeling so Space doesn't also make the character
	-- jump. UserInputService still reports them (as processed), which is what the
	-- hold tracking below listens to.
	ContextActionService:BindActionAtPriority(
		SINK_ACTION,
		function(): Enum.ContextActionResult
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Space,
		Enum.KeyCode.E,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonR2
	)
	setStatus(nil)
	reelTitle.Text =
		`REELING: {string.upper(if species then species.name else "Unknown")} ({string.upper(payload.rarity)})`
	reelBannerAccent.Color = info.color
	-- Movement personality (server-built, Config/ReelProfiles). Neutral when absent.
	local motion = payload.motion
	local motionName = if motion then motion.name else "STEADY"
	local pauseChance = if motion then motion.pauseChance else 0
	local pauseMin = if motion then motion.pauseMin else 0
	local pauseMax = if motion then math.max(motion.pauseMin, motion.pauseMax) else 0
	local edgeBias = if motion then motion.edgeBias else 0
	local edgeBand = if motion then motion.edgeBand else 0
	local zigzag = if motion then motion.zigzag else 0
	local swayAmp = if motion then motion.swayAmp else 0
	local swayFreq = if motion then motion.swayFreq else 0
	local streak = if type(payload.combo) == "number" then payload.combo else 0
	local comboBits = {}
	if streak > 0 then
		table.insert(comboBits, `COMBO x{streak}`)
	end
	if payload.assisted == true then
		table.insert(comboBits, "ASSIST")
	end
	comboLabel.Text = table.concat(comboBits, " • ")
	comboLabel.Visible = #comboBits > 0
	flawlessLabel.Visible = true
	flawlessLabel.TextTransparency = 0
	zoneFrame.Size = UDim2.fromScale(reel.zoneSize, 1)
	zoneFrame.BackgroundTransparency = 0.03
	zoneStroke.Color = ZONE_EDGE_OUTSIDE
	zoneStroke.Thickness = 2.5
	zoneLeftEdge.BackgroundColor3 = ZONE_EDGE_OUTSIDE
	zoneRightEdge.BackgroundColor3 = ZONE_EDGE_OUTSIDE
	fishMarkerStroke.Color = FISH_OUTSIDE_STROKE
	fishNeedle.BackgroundColor3 = Color3.fromHex("#FFD45C")
	progressGradient.Color = PROGRESS_HEALTHY_GRADIENT
	zoneGradient.Color = ZONE_OUTSIDE_GRADIENT
	fishMarkerScale.Scale = 1
	reelFrame.Visible = true
	AudioController.StartLoop("reel", "ReelLoop", 0.9, 0.32)
	CameraController.SetTargetFOV(64)

	local fishPos = 0.5
	local fishTarget = 0.5
	local fishSpeed = reel.fishSpeed
	local retargetIn = 0.4
	local zonePos = 0.5
	local zoneVel = 0
	local progress = reel.startProgress
	local startedAt = os.clock()
	local half = reel.zoneSize / 2
	local wasInside = false
	local wasLow = false
	local markerScale = 1
	local flawless = true -- the fish has not left the zone yet (a Perfect so far)
	local lastTick = startedAt

	-- Next spot the fish heads for, shaped by its personality: divers favour the
	-- ends of the bar, zigzaggers cross to the other half, the rest wander.
	local function pickTarget(): number
		if rng:NextNumber() < edgeBias then
			return if rng:NextNumber() < 0.5
				then rng:NextNumber(0.04, 0.04 + edgeBand)
				else rng:NextNumber(0.96 - edgeBand, 0.96)
		end
		if rng:NextNumber() < zigzag then
			return if fishPos < 0.5 then rng:NextNumber(0.55, 0.96) else rng:NextNumber(0.04, 0.45)
		end
		return rng:NextNumber(0.04, 0.96)
	end

	reelConnection = RunService.RenderStepped:Connect(function(dt: number)
		debug.profilebegin(Performance.ProfilerTags.ReelMinigame)
		local now = os.clock()
		local elapsed = now - startedAt
		-- Progress integrates wall-clock time, not dt, so a reel can never finish
		-- sooner than its real duration (the server's Perfect check relies on it).
		local step = math.max(now - lastTick, 0)
		lastTick = now

		-- Fish: wanders between targets, sometimes dashing; lurkers and darters also
		-- stop dead for a moment (a pause holds the current spot).
		retargetIn -= dt
		if retargetIn <= 0 then
			if rng:NextNumber() < pauseChance then
				fishTarget = fishPos
				retargetIn = rng:NextNumber(pauseMin, math.max(pauseMax, pauseMin + 0.01))
			else
				local dash = rng:NextNumber() < reel.dashChance
				fishTarget = pickTarget()
				fishSpeed = reel.fishSpeed * (if dash then 2.2 else rng:NextNumber(0.5, 1))
				retargetIn = rng:NextNumber(reel.retargetMin, reel.retargetMax)
			end
		end
		fishPos += math.clamp(fishTarget - fishPos, -fishSpeed * dt, fishSpeed * dt)
		local sway = if swayAmp > 0 then math.sin(elapsed * math.pi * 2 * swayFreq) * swayAmp else 0
		local shownFish = math.clamp(fishPos + math.sin(elapsed * 18) * reel.thrash + sway, 0, 1)

		-- Player zone: hold accelerates right, release accelerates left.
		zoneVel = math.clamp(
			zoneVel + (if heldInputs > 0 then ZONE_ACCEL else -ZONE_ACCEL) * dt,
			-ZONE_MAX_SPEED,
			ZONE_MAX_SPEED
		)
		zonePos += zoneVel * dt
		if zonePos < half then
			zonePos = half
			zoneVel = 0
		elseif zonePos > 1 - half then
			zonePos = 1 - half
			zoneVel = 0
		end

		local inside = math.abs(shownFish - zonePos) <= half
		if inside then
			progress += reel.gainRate * step
			CameraController.AddTrauma(math.min(dt, 0.05) * 0.18)
		elseif elapsed > BITE_GRACE then
			progress -= reel.drainRate * step
			CameraController.AddTrauma(math.min(dt, 0.05) * 0.18)
		end
		if flawless and not inside then
			flawless = false
			TweenService:Create(flawlessLabel, HOVER_TWEEN, { TextTransparency = 1 }):Play()
		end

		-- Micro-juice: crisp scale pop on entering the green zone + pulsing border glow.
		if inside ~= wasInside then
			wasInside = inside
			zoneGradient.Color = if inside then ZONE_INSIDE_GRADIENT else ZONE_OUTSIDE_GRADIENT
			zoneFrame.BackgroundTransparency = if inside then 0 else 0.03
			local edgeColor = if inside then ZONE_EDGE_INSIDE else ZONE_EDGE_OUTSIDE
			zoneLeftEdge.BackgroundColor3 = edgeColor
			zoneRightEdge.BackgroundColor3 = edgeColor
			fishMarkerStroke.Color = if inside then FISH_INSIDE_STROKE else FISH_OUTSIDE_STROKE
			fishNeedle.BackgroundColor3 = if inside then FISH_INSIDE_STROKE else Color3.fromHex("#FFD45C")
			if inside then
				markerScale = 1.15
			end
		end
		local targetScale = if inside then 1.05 else 1.0
		markerScale += (targetScale - markerScale) * math.min(1, dt * 14)
		fishMarkerScale.Scale = markerScale

		if inside then
			local pulse = 0.5 + 0.5 * math.sin(elapsed * 12)
			zoneStroke.Color = ZONE_EDGE_INSIDE
			zoneStroke.Thickness = 3.0 + pulse * 0.6
		else
			zoneStroke.Color = ZONE_EDGE_OUTSIDE
			zoneStroke.Thickness = 2.5
		end

		zoneFrame.Position = UDim2.fromScale(zonePos, 0.5)
		fishNeedle.Position = UDim2.fromScale(shownFish, 0.5)
		fishMarker.Position = UDim2.fromScale(shownFish, 0.5)

		local clampedProgress = math.clamp(progress, 0, 1)
		AudioController.SetLoopPitch("reel", 0.85 + clampedProgress * 0.58)
		progressFill.Size = UDim2.fromScale(clampedProgress, 1)
		local isLow = clampedProgress < 0.25
		if isLow ~= wasLow then
			wasLow = isLow
			progressGradient.Color = if isLow then PROGRESS_LOW_GRADIENT else PROGRESS_HEALTHY_GRADIENT
		end
		progressLabel.Text = `{motionName}  •  {math.floor(clampedProgress * 100)}%`

		if progress >= 1 then
			task.spawn(finishReel, true, flawless)
		elseif progress <= 0 or elapsed > CLIENT_REEL_TIMEOUT then
			task.spawn(finishReel, false, false)
		end
		debug.profileend()
	end)
end

-- Casting -----------------------------------------------------------------------------

local function cancelCast()
	if state ~= "Waiting" then
		return
	end
	state = "Idle"
	setMovementLocked(false)
	AudioController.StopLoop("reel")
	CameraController.SetTargetFOV(nil)
	setStatus(nil)
	local response = Net.Invoke("CancelCast")
	HUDController.Toast(
		if response.ok and response.baitRefunded == true
			then "Line reeled in. Your bait was saved."
			else "Line reeled in.",
		"info"
	)
end

-- Blocked-cast fix-it prompt ------------------------------------------------------------
-- A refused cast shows its reason with one button that fixes it (equip a bait that
-- works here, go to the water, open the backpack) instead of a dead-end toast.

local tryCast: () -> ()

local function hideCastHelp()
	castHelpSeq += 1
	castHelpAction = nil
	if GuiService.SelectedObject == castHelpButton then
		GuiService.SelectedObject = nil
	end
	castHelp.Visible = false
end

local function showCastHelp(message: string, buttonText: string, action: () -> ())
	castHelpSeq += 1
	local seq = castHelpSeq
	castHelpText.Text = message
	castHelpCaption.Text = buttonText
	castHelpAction = action
	castHelpScale.Scale = 0.9
	castHelp.Visible = true
	TweenService:Create(castHelpScale, HOVER_TWEEN, { Scale = 1 }):Play()
	if string.find(UserInputService:GetLastInputType().Name, "Gamepad") then
		GuiService.SelectedObject = castHelpButton
	end
	task.delay(CAST_HELP_TIME, function()
		if castHelpSeq == seq then
			hideCastHelp()
		end
	end)
end

local function equipAndCast(baitId: string)
	local response = Net.Invoke("Equip", "Bait", baitId)
	if not response.ok then
		HUDController.Toast(tostring(response.error or "Couldn't switch bait."), "bad")
		return
	end
	-- Wait out the server's Cast rate limit (the refused cast counted).
	local wait = CAST_RETRY_GAP - (os.clock() - lastCastAttempt)
	if wait > 0 then
		task.wait(wait)
	end
	tryCast()
end

local function travelTo(destination: string)
	local response = Net.Invoke("Teleport", destination)
	if response.ok then
		HUDController.Toast(`Welcome to {tostring(response.name)}! Walk to the water and cast.`, "good")
	else
		HUDController.Toast(tostring(response.error or "You can't travel right now."), "bad")
	end
end

local function showCastBlocked(response: { [string]: any })
	local message = tostring(response.error or "You can't cast right now.")
	local reason = response.reason
	if reason == "BaitMismatch" and type(response.suggestedBait) == "string" then
		local baitId: string = response.suggestedBait
		local def = Baits.Get(baitId)
		local label = if def then `Equip {def.name}` else "Fish with bare hook"
		showCastHelp(message, label, function()
			equipAndCast(if def then baitId else "")
		end)
	elseif reason == "NoZone" then
		local destination = if type(response.suggestedTravel) == "string"
			then response.suggestedTravel
			else "Freshwater"
		showCastHelp(message, "Go fish", function()
			travelTo(destination)
		end)
	elseif reason == "BackpackFull" then
		showCastHelp(message, "Open Backpack", function()
			HUDController.OpenTab("Backpack")
		end)
	else
		HUDController.Toast(message, "bad")
	end
end

tryCast = function()
	if state == "Waiting" then
		cancelCast()
		return
	end
	if catchUid and not selling then
		dismissCatch()
	end
	if state ~= "Idle" then
		return
	end
	hideCastHelp()
	state = "Casting"
	setMovementLocked(true)
	setStatus("Casting...")

	lastCastAttempt = os.clock()
	local response = Net.Invoke("Cast")
	if not response.ok then
		setMovementLocked(false)
		setStatus(nil)
		state = "Idle"
		showCastBlocked(response)
		return
	end

	castId = response.castId
	state = "Waiting"
	local castBiome: Types.Biome? = Biomes.FromValue(response.biome)
	local waterName = if castBiome then Biomes.Get(castBiome).waterName else "water"
	setStatus(`Line's in the {waterName}... Press [E] to cancel`)
	if response.baitId == nil then
		HUDController.Toast("No matching bait: casting a bare hook (less luck).", "info")
	end
	if response.backpackFull == true and not autoSellNoticeShown then
		autoSellNoticeShown = true
		HUDController.Toast("Backpack full: each catch sells your cheapest unlocked fish.", "info")
	end

	-- Safety net: if the bite never arrives, don't strand the player in Waiting.
	local thisCast = castId
	task.delay((response.biteDelay :: number) + 8, function()
		if inState("Waiting") and castId == thisCast then
			setMovementLocked(false)
			setStatus(nil)
			state = "Idle"
		end
	end)
end

-- Construction ------------------------------------------------------------------------

local function centeredText(
	parent: Instance,
	name: string,
	text: string,
	position: UDim2,
	size: UDim2,
	fontSize: number,
	strokeThickness: number?,
	font: Enum.Font?
): TextLabel
	local label = Kit.Label({
		Name = name,
		Text = text,
		Position = position,
		Size = size,
		TextSize = fontSize,
		Font = font or Kit.FontHeavy,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextStrokeTransparency = 1,
		Parent = parent,
	})
	if strokeThickness and strokeThickness > 0 then
		Kit.TextStroke(label, TEXT_INK, strokeThickness)
	end
	return label
end

-- Small drawn fish silhouette used both on the progress bar and inside FishMarker.
local function addFishIcon(parent: Instance, color: Color3, eyeColor: Color3, scale: number)
	local holder = Kit.Frame({
		Name = "FishSilhouette",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(math.floor(18 * scale), math.floor(11 * scale)),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local tail = Kit.Frame({
		Name = "Tail",
		Rotation = 45,
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.18, 0.5),
		Size = UDim2.fromOffset(math.floor(6 * scale), math.floor(6 * scale)),
		Parent = holder,
	})
	Kit.Corner(tail, 1)
	local body = Kit.Frame({
		Name = "Body",
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.62, 0.5),
		Size = UDim2.fromOffset(math.floor(13 * scale), math.floor(9 * scale)),
		Parent = holder,
	})
	Kit.Corner(body, 5)
	local eye = Kit.Frame({
		Name = "Eye",
		BackgroundColor3 = eyeColor,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.76, 0.38),
		Size = UDim2.fromOffset(math.max(2, math.floor(2.4 * scale)), math.max(2, math.floor(2.4 * scale))),
		Parent = body,
	})
	Kit.Corner(eye, 2)
end

local function ribbonBanner(
	parent: Frame,
	width: number,
	height: number,
	fontSize: number,
	withRibbonTails: boolean,
	strokeThickness: number
): (TextLabel, UIStroke)
	local woodDark = Color3.fromRGB(76, 46, 20)
	if withRibbonTails then
		for _, side in { -1, 1 } do
			local tail = Kit.Frame({
				Name = if side < 0 then "RibbonTailL" else "RibbonTailR",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, side * (width * 0.5 - 4), 0, 5),
				Size = UDim2.fromOffset(22, height - 10),
				Rotation = side * 8,
				ZIndex = 2,
				Parent = parent,
			})
			Kit.Corner(tail, 4)
			Kit.Gradient(tail, Color3.fromRGB(196, 134, 52), Color3.fromRGB(118, 68, 22))
			Kit.Stroke(tail, woodDark, 2)
		end
	end

	local plate = Kit.Frame({
		Name = "BrassPlaque",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 4,
		Parent = parent,
	})
	Kit.Corner(plate, 8)
	Kit.Stroke(plate, woodDark, 3)
	Kit.Gradient(plate, Color3.fromRGB(252, 212, 118), Color3.fromRGB(154, 92, 32))

	local innerRim = Kit.Frame({
		Name = "AccentRim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = plate,
	})
	Kit.Corner(innerRim, 5)
	local accentStroke = Kit.Stroke(innerRim, Color3.fromRGB(255, 232, 152), 1.8)

	local heading =
		centeredText(plate, "Heading", "", UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0), fontSize, strokeThickness)
	heading.ZIndex = 6
	return heading, accentStroke
end

local function attachHoverScale(button: TextButton)
	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = button
	local hovered = false

	button.MouseEnter:Connect(function()
		hovered = true
		TweenService:Create(scale, HOVER_TWEEN, { Scale = 1.04 }):Play()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		TweenService:Create(scale, HOVER_TWEEN, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, HOVER_TWEEN, { Scale = 0.97 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(scale, HOVER_TWEEN, { Scale = if hovered then 1.04 else 1 }):Play()
	end)
end

local function addBrassCornerBrackets(parent: Frame, brass: Color3, darkWood: Color3)
	for _, corner in
		{
			{ x = 0, y = 0, dx = -3, dy = -3 },
			{ x = 1, y = 0, dx = 3, dy = -3 },
			{ x = 0, y = 1, dx = -3, dy = 3 },
			{ x = 1, y = 1, dx = 3, dy = 3 },
		}
	do
		local bracket = Kit.Frame({
			Name = "BrassBracket",
			AnchorPoint = Vector2.new(corner.x, corner.y),
			Position = UDim2.new(corner.x, corner.dx, corner.y, corner.dy),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 3,
			Parent = parent,
		})
		Kit.Corner(bracket, 4)
		Kit.Gradient(bracket, Color3.fromRGB(246, 206, 118), brass)
		Kit.Stroke(bracket, darkWood, 1.5)
	end
end

local function build()
	gui = Kit.ScreenGui("Reel", 20)
	Kit.AutoScale(gui)
	local compact = Kit.IsCompact()
	local brass = Color3.fromRGB(205, 158, 80)
	local darkWood = Color3.fromRGB(72, 44, 18)
	local steel = Color3.fromRGB(118, 134, 152)
	local dark = Color3.fromRGB(19, 25, 37)
	local bottom = if compact then 78 else 112

	statusLabel = centeredText(
		gui,
		"LineStatus",
		"",
		UDim2.new(0.5, 0, 1, -bottom),
		UDim2.fromOffset(if compact then 332 else 430, 34),
		if compact then 15 else 17,
		1.4
	)
	statusLabel.AnchorPoint = Vector2.new(0.5, 1)
	statusLabel.BackgroundTransparency = 0.08
	statusLabel.BackgroundColor3 = dark
	statusLabel.Visible = false
	Kit.Corner(statusLabel, 12)
	Kit.Stroke(statusLabel, brass, 1.5)

	-- Reeling Minigame Meter (sleek bottom-center placement leaving water & avatar unobstructed)
	local reelWidth = if compact then 356 else 520
	local reelHeight = if compact then 118 else 144
	reelFrame = Kit.Frame({
		Name = "ReelMeter",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.78),
		Size = UDim2.fromOffset(reelWidth, reelHeight),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(reelFrame, 12)
	Kit.Gradient(reelFrame, Color3.fromRGB(48, 60, 78), Color3.fromRGB(17, 23, 35))
	Kit.Trim(reelFrame, steel)
	reelTitle, reelBannerAccent = ribbonBanner(
		reelFrame,
		reelWidth - (if compact then 28 else 64),
		if compact then 26 else 30,
		if compact then 13 else 15,
		false,
		1.4
	)
	reelTitle.TextColor3 = Color3.fromRGB(255, 245, 206)

	local inset = if compact then 16 else 22
	local iconSlot = if compact then 22 else 26
	local progressY = if compact then 19 else 25
	local progressH = if compact then 14 else 18

	-- Left fish icon flanking the progress bar
	local leftIcon = Kit.Frame({
		Name = "ProgressFishIcon",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(inset, progressY - 2),
		Size = UDim2.fromOffset(iconSlot, progressH + 4),
		Parent = reelFrame,
	})
	addFishIcon(leftIcon, Color3.fromRGB(224, 234, 242), dark, if compact then 0.95 else 1.15)

	-- Right hook icon flanking the progress bar (procedural J-hook so every font renders it cleanly)
	local hookColor = Color3.fromRGB(224, 234, 242)
	local rightHook = Kit.Frame({
		Name = "ProgressHookIcon",
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -(inset + iconSlot), 0, progressY - 2),
		Size = UDim2.fromOffset(iconSlot, progressH + 4),
		Parent = reelFrame,
	})
	local hookScale = if compact then 0.85 else 1.05
	local hookEye = Kit.Frame({
		Name = "Eye",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.58, 0.08),
		Size = UDim2.fromOffset(math.floor(5 * hookScale), math.floor(5 * hookScale)),
		Parent = rightHook,
	})
	Kit.Corner(hookEye, 4)
	Kit.Stroke(hookEye, hookColor, 2)
	local shank = Kit.Frame({
		Name = "Shank",
		BackgroundColor3 = hookColor,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.58, 0.28),
		Size = UDim2.fromOffset(2, math.floor(11 * hookScale)),
		Parent = rightHook,
	})
	Kit.Corner(shank, 1)
	local bend = Kit.Frame({
		Name = "Bend",
		BackgroundColor3 = hookColor,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.62, 0.88),
		Size = UDim2.fromOffset(math.floor(8 * hookScale), 2),
		Parent = rightHook,
	})
	Kit.Corner(bend, 2)
	local point = Kit.Frame({
		Name = "Point",
		BackgroundColor3 = hookColor,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0.28, 0.88),
		Size = UDim2.fromOffset(2, math.floor(6 * hookScale)),
		Parent = rightHook,
	})
	Kit.Corner(point, 1)
	local barb = Kit.Frame({
		Name = "Barb",
		BackgroundColor3 = hookColor,
		Rotation = 35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.35, 0.62),
		Size = UDim2.fromOffset(4, 2),
		Parent = rightHook,
	})
	Kit.Corner(barb, 1)

	local barInset = inset + iconSlot + 6
	local progressBack = Kit.Frame({
		Name = "Progress",
		BackgroundColor3 = Color3.fromRGB(14, 20, 30),
		Position = UDim2.fromOffset(barInset, progressY),
		Size = UDim2.new(1, -2 * barInset, 0, progressH),
		ClipsDescendants = true,
		Parent = reelFrame,
	})
	Kit.Corner(progressBack, 8)
	Kit.Stroke(progressBack, steel, 2)
	progressFill = Kit.Frame({
		Name = "ProgressFill",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0.35, 1),
		Parent = progressBack,
	})
	Kit.Corner(progressFill, 7)
	progressGradient = Instance.new("UIGradient")
	progressGradient.Rotation = 90
	progressGradient.Color = PROGRESS_HEALTHY_GRADIENT
	progressGradient.Parent = progressFill

	progressLabel = centeredText(
		reelFrame,
		"ProgressValue",
		"",
		UDim2.fromOffset(0, if compact then 35 else 46),
		UDim2.new(1, 0, 0, if compact then 16 else 20),
		if compact then 12 else 14,
		1.4
	)
	progressLabel.TextColor3 = Color3.fromRGB(255, 224, 128)

	-- Mastery row (plan 2.2): the Perfect streak / assist on the left, and a "PERFECT"
	-- pip on the right that stays lit while the fish has never left the zone.
	local sideWidth = if compact then 96 else 130
	local rowY = if compact then 35 else 46
	local rowH = if compact then 16 else 20
	comboLabel = centeredText(
		reelFrame,
		"ComboStreak",
		"",
		UDim2.fromOffset(inset, rowY),
		UDim2.fromOffset(sideWidth, rowH),
		if compact then 11 else 13,
		1.2
	)
	comboLabel.TextXAlignment = Enum.TextXAlignment.Left
	comboLabel.TextColor3 = Color3.fromRGB(150, 232, 255)
	comboLabel.Visible = false
	flawlessLabel = centeredText(
		reelFrame,
		"PerfectPip",
		"★ PERFECT",
		UDim2.new(1, -(inset + sideWidth), 0, rowY),
		UDim2.fromOffset(sideWidth, rowH),
		if compact then 11 else 13,
		1.2
	)
	flawlessLabel.TextXAlignment = Enum.TextXAlignment.Right
	flawlessLabel.TextColor3 = Theme.Gold
	flawlessLabel.Visible = false

	-- Catch / Tension Track
	local trackY = if compact then 54 else 70
	local trackH = if compact then 28 else 36
	track = Kit.Frame({
		Name = "TensionTrack",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(inset, trackY),
		Size = UDim2.new(1, -2 * inset, 0, trackH),
		Parent = reelFrame,
	})
	Kit.Corner(track, 9)
	Kit.Stroke(track, steel, 2)
	local trackGradient = Instance.new("UIGradient")
	trackGradient.Rotation = 0
	trackGradient.Color = TENSION_TRACK_GRADIENT
	trackGradient.Parent = track

	-- Crisp dark recessed inner rim so the empty track reads as a deep channel.
	local trackRecess = Kit.Frame({
		Name = "InnerShadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -2, 1, -2),
		BackgroundTransparency = 1,
		Parent = track,
	})
	Kit.Corner(trackRecess, 8)
	Kit.Stroke(trackRecess, Color3.fromHex("#060A11"), 1.5)

	-- Unclipped track container: zonePos is clamped to [half, 1 - half] so CatchZone
	-- never overflows horizontally, and leaving ClipsDescendants false keeps all 4
	-- sides of zoneStroke crisp and visible.
	local trackClip = Kit.Frame({
		Name = "TrackClip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = track,
	})
	Kit.Corner(trackClip, 8)

	for tick = 1, 15 do
		Kit.Frame({
			Name = "Tick",
			Position = UDim2.fromScale(tick / 16, 0.16),
			Size = UDim2.new(0, 1, 0.68, 0),
			BackgroundColor3 = Color3.fromHex("#26354A"),
			BackgroundTransparency = 0.25,
			Parent = trackClip,
		})
	end

	zoneFrame = Kit.Frame({
		Name = "CatchZone",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.03,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 1),
		ZIndex = 2,
		Parent = trackClip,
	})
	Kit.Corner(zoneFrame, 6)
	zoneStroke = Kit.Stroke(zoneFrame, ZONE_EDGE_OUTSIDE, 2.5)
	zoneGradient = Instance.new("UIGradient")
	zoneGradient.Rotation = 90
	zoneGradient.Color = ZONE_OUTSIDE_GRADIENT
	zoneGradient.Parent = zoneFrame

	local zoneGloss = Kit.Frame({
		Name = "Gloss",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.78,
		Position = UDim2.fromOffset(3, 2),
		Size = UDim2.new(1, -6, 0.42, 0),
		ZIndex = 3,
		Active = false,
		Parent = zoneFrame,
	})
	Kit.Corner(zoneGloss, 4)

	zoneLeftEdge = Kit.Frame({
		Name = "LeftEdge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.new(0, 3, 1, -4),
		BackgroundColor3 = ZONE_EDGE_OUTSIDE,
		ZIndex = 3,
		Active = false,
		Parent = zoneFrame,
	})
	Kit.Corner(zoneLeftEdge, 2)

	zoneRightEdge = Kit.Frame({
		Name = "RightEdge",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -2, 0.5, 0),
		Size = UDim2.new(0, 3, 1, -4),
		BackgroundColor3 = ZONE_EDGE_OUTSIDE,
		ZIndex = 3,
		Active = false,
		Parent = zoneFrame,
	})
	Kit.Corner(zoneRightEdge, 2)

	fishNeedle = Kit.Frame({
		Name = "FishNeedle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 2, 1, 8),
		BackgroundColor3 = Color3.fromHex("#FFD45C"),
		ZIndex = 3,
		Active = false,
		Parent = track,
	})
	Kit.Corner(fishNeedle, 1)
	Kit.Stroke(fishNeedle, FISH_OUTSIDE_STROKE, 1)

	fishMarker = Kit.Frame({
		Name = "FishMarker",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(if compact then 28 else 34, if compact then 34 else 44),
		ZIndex = 4,
		Parent = track,
	})
	Kit.Corner(fishMarker, 11)
	fishMarkerStroke = Kit.Stroke(fishMarker, FISH_OUTSIDE_STROKE, 2.5)
	Kit.Gradient(fishMarker, Color3.fromHex("#FFFDF0"), Color3.fromHex("#FFD45C"))
	fishMarkerScale = Instance.new("UIScale")
	fishMarkerScale.Scale = 1
	fishMarkerScale.Parent = fishMarker
	addFishIcon(fishMarker, Color3.fromHex("#101A28"), Color3.fromHex("#FFFDF0"), if compact then 0.98 else 1.16)

	local hint = centeredText(
		reelFrame,
		"Controls",
		if compact
			then "HOLD →  •  RELEASE ←  •  keep the fish in the green zone"
			else "HOLD to pull right  •  RELEASE to drift left  •  keep the fish in the green zone",
		UDim2.fromOffset(8, if compact then 89 else 113),
		UDim2.new(1, -16, 0, 22),
		if compact then 12 else 13,
		0,
		Kit.Font
	)
	hint.TextColor3 = Color3.fromHex("#F4F7FC")

	-- Caught Fish Celebration Card (docked right so center avatar + hoisted fish stay 100% visible)
	local width = if compact then 278 else 356
	local height = if compact then 246 else 348
	card = Kit.Frame({
		Name = "CatchCard",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = if compact then UDim2.new(1, -12, 0.48, 0) else UDim2.new(1, -22, 0.50, 0),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(card, 14)
	Kit.Gradient(card, Color3.fromRGB(46, 54, 70), Color3.fromRGB(17, 22, 34))
	Kit.Trim(card, brass)
	addBrassCornerBrackets(card, brass, darkWood)
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card

	cardBanner = ribbonBanner(
		card,
		width - (if compact then 20 else 28),
		if compact then 34 else 44,
		if compact then 13 else 17,
		true,
		2
	)
	cardBanner.TextColor3 = Color3.fromRGB(255, 244, 196)

	-- Soft rarity glow halo behind the SpecimenMount
	previewGlow = Kit.Frame({
		Name = "SpecimenGlow",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.115),
		Size = UDim2.fromScale(0.67, 0.365),
		BackgroundColor3 = Theme.Gold,
		BackgroundTransparency = 0.72,
		ZIndex = 1,
		Parent = card,
	})
	Kit.Corner(previewGlow, 15)

	local mount = Kit.Frame({
		Name = "SpecimenMount",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.125),
		Size = UDim2.fromScale(0.63, 0.345),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 2,
		Parent = card,
	})
	Kit.Corner(mount, 12)
	previewOuterStroke = Kit.Stroke(mount, brass, 3)
	previewMountGradient = Instance.new("UIGradient")
	previewMountGradient.Rotation = 90
	previewMountGradient.Color = ColorSequence.new(Color3.fromRGB(92, 102, 120), Color3.fromRGB(32, 38, 52))
	previewMountGradient.Parent = mount

	-- Crisp inner metallic border (double-border look)
	local innerBorder = Kit.Frame({
		Name = "InnerBorder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = mount,
	})
	Kit.Corner(innerBorder, 9)
	previewStroke = Kit.Stroke(innerBorder, Color3.fromRGB(218, 228, 240), 1.5)

	cardPreview = Kit.Frame({
		Name = "Specimen",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = mount,
	})

	-- Overlapping Rarity Pill Badge centered on the bottom edge of the preview frame
	cardTag = centeredText(
		mount,
		"Rarity",
		"",
		UDim2.fromScale(0.5, 1),
		UDim2.fromOffset(if compact then 110 else 128, if compact then 22 else 26),
		if compact then 12 else 14,
		1.4
	)
	cardTag.AnchorPoint = Vector2.new(0.5, 0.5)
	cardTag.BackgroundTransparency = 0
	cardTag.BackgroundColor3 = Color3.fromRGB(20, 26, 38)
	cardTag.ZIndex = 6
	Kit.Corner(cardTag, 8)
	cardTagStroke = Kit.Stroke(cardTag, steel, 2)

	-- Bright gold Colossal pill badge at the top-right of the preview frame
	colossalBadge = centeredText(
		mount,
		"ColossalBadge",
		"★ COLOSSAL ★",
		UDim2.new(1, 6, 0, -4),
		UDim2.fromOffset(if compact then 104 else 120, if compact then 22 else 25),
		if compact then 11 else 13,
		0
	)
	colossalBadge.AnchorPoint = Vector2.new(0.85, 0.25)
	colossalBadge.BackgroundTransparency = 0
	colossalBadge.TextColor3 = Color3.fromRGB(48, 26, 6)
	colossalBadge.Visible = false
	colossalBadge.ZIndex = 7
	Kit.Corner(colossalBadge, 8)
	Kit.Gradient(colossalBadge, Color3.fromRGB(255, 232, 112), Color3.fromRGB(222, 148, 28))
	Kit.Stroke(colossalBadge, darkWood, 2)

	cardName = centeredText(
		card,
		"Species",
		"",
		UDim2.fromScale(0.04, 0.51),
		UDim2.fromScale(0.92, 0.105),
		if compact then 20 else 26,
		2
	)
	cardName.TextColor3 = Color3.fromRGB(255, 214, 86)
	cardName.TextTruncate = Enum.TextTruncate.AtEnd

	cardDetail = centeredText(
		card,
		"CatchDetails",
		"",
		UDim2.fromScale(0.04, 0.615),
		UDim2.fromScale(0.92, 0.072),
		if compact then 12 else 15,
		0,
		Kit.Font
	)
	cardDetail.TextColor3 = Color3.fromRGB(234, 238, 244)
	cardDetail.TextTruncate = Enum.TextTruncate.AtEnd

	cardIncome = centeredText(
		card,
		"PondIncome",
		"",
		UDim2.fromScale(0.10, 0.70),
		UDim2.fromScale(0.80, 0.095),
		if compact then 13 else 17,
		1.4
	)
	cardIncome.BackgroundTransparency = 0
	cardIncome.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	cardIncome.TextColor3 = Theme.Gold
	Kit.Corner(cardIncome, 10)
	Kit.Stroke(cardIncome, brass, 1.8)

	local function action(name: string, x: number, top: Color3, base: Color3, borderColor: Color3): TextButton
		local button = Kit.Button({
			Name = name,
			Text = "",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(x, 0, 1, -10),
			Size = UDim2.new(0.43, 0, 0, Kit.Compact.ButtonHeight),
			BackgroundColor3 = Color3.new(1, 1, 1),
			ZIndex = 4,
			Parent = card,
		})
		Kit.Corner(button, 10)
		Kit.Gradient(button, top, base)
		Kit.Stroke(button, borderColor, 2.2)

		-- Subtle glossy top highlight strip
		local gloss = Kit.Frame({
			Name = "Gloss",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 3),
			Size = UDim2.new(1, -10, 0.38, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.76,
			ZIndex = 5,
			Parent = button,
		})
		Kit.Corner(gloss, 6)

		attachHoverScale(button)
		return button
	end

	keepButton =
		action("Keep", 0.27, Color3.fromRGB(98, 214, 88), Color3.fromRGB(30, 118, 52), Color3.fromRGB(34, 72, 34))
	sellButton = action("Sell", 0.73, Color3.fromRGB(255, 200, 78), Color3.fromRGB(172, 98, 24), darkWood)

	keepCaption = centeredText(
		keepButton,
		"Caption",
		"KEEP",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then 14 else 18,
		1.4
	)
	keepCaption.ZIndex = 6
	saleLabel = centeredText(
		sellButton,
		"Caption",
		"",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then 13 else 16,
		1.4
	)
	saleLabel.ZIndex = 6

	keepButton.NextSelectionRight = sellButton
	sellButton.NextSelectionLeft = keepButton
	keepButton.Activated:Connect(dismissCatch)
	sellButton.Activated:Connect(sellCatch)

	-- "SNAP!" stamp for a lost fish (above the reel meter's spot, clear of the avatar).
	snapLabel = centeredText(
		gui,
		"SnapStamp",
		"SNAP!",
		UDim2.fromScale(0.5, 0.64),
		UDim2.fromOffset(if compact then 180 else 240, if compact then 44 else 56),
		if compact then 34 else 44,
		2.5
	)
	snapLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	snapLabel.TextColor3 = Color3.fromRGB(255, 186, 104)
	snapLabel.Visible = false
	snapLabel.ZIndex = 8
	snapScale = Instance.new("UIScale")
	snapScale.Parent = snapLabel

	-- "PERFECT!" stamp (plan 2.2), same spot as SNAP!, with the combo line under it.
	perfectLabel = centeredText(
		gui,
		"PerfectStamp",
		"PERFECT!",
		UDim2.fromScale(0.5, 0.64),
		UDim2.fromOffset(if compact then 220 else 300, if compact then 44 else 56),
		if compact then 34 else 44,
		2.5
	)
	perfectLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	perfectLabel.TextColor3 = Theme.Gold
	perfectLabel.Visible = false
	perfectLabel.ZIndex = 8
	perfectScale = Instance.new("UIScale")
	perfectScale.Parent = perfectLabel
	perfectCombo = centeredText(
		perfectLabel,
		"Combo",
		"",
		UDim2.new(0, -40, 1, -2),
		UDim2.new(1, 80, 0, if compact then 18 else 22),
		if compact then 14 else 17,
		1.6
	)
	perfectCombo.TextColor3 = Color3.fromRGB(255, 244, 196)
	perfectCombo.ZIndex = 8

	-- Blocked-cast fix-it prompt: bottom-centre (where the line status sits), so it
	-- stays clear of the thumbstick and jump corners on phones.
	castHelp = Kit.Frame({
		Name = "CastHelp",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -bottom),
		Size = UDim2.fromOffset(if compact then 332 else 400, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = dark,
		BackgroundTransparency = 0.04,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Kit.Corner(castHelp, 12)
	Kit.Stroke(castHelp, Color3.fromRGB(235, 162, 42), 2)
	Kit.Padding(castHelp, 12, 10)
	local helpLayout = Kit.List(castHelp, Enum.FillDirection.Vertical, 8)
	helpLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	castHelpScale = Instance.new("UIScale")
	castHelpScale.Parent = castHelp

	castHelpText = Kit.Label({
		Name = "Message",
		Text = "",
		TextSize = if compact then 14 else 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(255, 232, 186),
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		ZIndex = 7,
		Parent = castHelp,
	})

	castHelpButton = Kit.Button({
		Name = "Fix",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 0, Kit.Compact.ButtonHeight),
		LayoutOrder = 2,
		ZIndex = 7,
		Parent = castHelp,
	})
	Kit.Corner(castHelpButton, 10)
	Kit.Gradient(castHelpButton, Color3.fromRGB(98, 214, 88), Color3.fromRGB(30, 118, 52))
	Kit.Stroke(castHelpButton, Color3.fromRGB(34, 72, 34), 2)
	attachHoverScale(castHelpButton)
	-- Caption is a child label: the button's gradient would tint its own text.
	castHelpCaption = centeredText(
		castHelpButton,
		"Caption",
		"",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then 17 else 19,
		1.4
	)
	castHelpCaption.ZIndex = 8
	castHelpButton.Activated:Connect(function()
		local fix = castHelpAction
		if not fix then
			return
		end
		hideCastHelp()
		task.spawn(fix)
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
end

function ReelController.Init()
	build()
	HUDController.OnCastPressed = function()
		task.spawn(tryCast)
	end
end

function ReelController.Start()
	player.CharacterAdded:Connect(function()
		setMovementLocked(false)
		if state == "Reeling" then
			AudioController.StopLoop("reel")
			CameraController.SetTargetFOV(nil)
		end
	end)
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("HUD")
	hud:GetAttributeChangedSignal("ActiveTab"):Connect(function()
		if hud:GetAttribute("ActiveTab") then
			dismissCatch()
			hideCastHelp()
		end
	end)
	Net.Event("Bite").OnClientEvent:Connect(function(payload: BitePayload)
		if state == "Waiting" and payload.castId == castId then
			AudioController.Play("BiteAlert")
			CameraController.AddTrauma(0.24)
			startReel(payload)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if state == "Reeling" then
			if isHoldInput(input) then
				heldInputs += 1
			end
			return
		end
		if processed or promptsShown > 0 then
			return
		end
		-- [E] casts, unless a vendor / feed prompt is using the key right now.
		if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonX then
			task.spawn(tryCast)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if isHoldInput(input) then
			heldInputs = math.max(0, heldInputs - 1)
		end
	end)

	ProximityPromptService.PromptShown:Connect(function()
		promptsShown += 1
	end)
	ProximityPromptService.PromptHidden:Connect(function()
		promptsShown = math.max(0, promptsShown - 1)
	end)
end

return ReelController
