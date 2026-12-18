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
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Baits = require(Shared.Config.Baits)
local ReelProfiles = require(Shared.Config.ReelProfiles)
local ReelMastery = require(Shared.Config.ReelMastery)
local Performance = require(Shared.Config.Performance)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local ClientState = require(script.Parent.Parent.ClientState)
local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local FishingVisualController = require(script.Parent.FishingVisualController)
local HUDController = require(script.Parent.HUDController)
local SocialController = require(script.Parent.SocialController) -- F1: catch-card SHARE
local Kit = require(script.Parent.Parent.UI.Kit)
local ButtonIcon = require(script.Parent.Parent.UI.ButtonIcon)
local Tokens = require(script.Parent.Parent.UI.Tokens)
local ModelPreview = require(script.Parent.Parent.UI.ModelPreview)
local Effects = require(script.Parent.Parent.Visual.Effects)
local Lod = require(script.Parent.Parent.Visual.Lod)

type ReelDifficulty = Rarities.ReelDifficulty
type BitePayload = {
	castId: number,
	-- Only for a species the player has landed: an undiscovered one is never named before the
	-- catch (the server leaves it out while `known` is false).
	speciesId: string?,
	rarity: Types.Rarity,
	reel: ReelDifficulty,
	motion: ReelProfiles.ReelMotion?, -- movement personality (absent from an older server)
	combo: number?, -- current Perfect streak
	known: boolean?, -- false: never landed, so the name stays "???" (nil from an older server)
}

-- Design tokens (UI/Tokens.luau, "Give every colour a job"): Abyss body, Deep wells,
-- Driftwood + Brass header, Kelp catch zone, Coral for danger and loss, Sun only for
-- Gold and the earned Perfect, Foam / Mist text, Ink outlines.
local C = Kit.Color
local T = Tokens
local WHITE = Color3.new(1, 1, 1) -- neutral base under a UIGradient (the gradient carries the colour)
local player = Players.LocalPlayer

local ZONE_ACCEL = 2.6 -- bar-lengths / s^2
local ZONE_MAX_SPEED = 1.3
local BITE_GRACE = 0.6 -- seconds before progress can drain (counted from the end of the settle)
-- Settle cue (ReelMastery.Settle): the centred zone's border breathes once from its resting
-- 2.5 px to this, and the bar label reads READY. Reduced Motion holds it at the midpoint.
local SETTLE_EDGE_THICKNESS = 3.6
local SETTLE_EDGE_REST = 2.5
local SETTLE_LABEL = "READY"
local CLIENT_REEL_TIMEOUT = 60
-- A Cast or ReelFinish request that has not answered after this many seconds is treated as lost:
-- the line resets on both sides (ResetLine) instead of leaving the player stuck in "Casting...".
-- Server answers take well under a second; 12 s covers a bad mobile connection.
local REQUEST_WATCHDOG_SECONDS = 12
-- Unattended catches are kept after ReelMastery.Reveal(...).hold seconds. Casting again keeps one immediately.
-- First-catch name reveal: "???" on the card, then the name pops in (Fish Index mystery).
local NAME_REVEAL_DELAY = 0.45
local NAME_REVEAL_POP = 1.35
local NAME_REVEAL_TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CATCH_CARD_DELAY = 0.80 -- Lets the 0.75s parabolic fish leap into raised hands finish cleanly.
local CARD_SLIDE_TWEEN = T.Motion.CardSlide
local SINK_ACTION = "ReelItInReelSink"
local CAST_HELP_TIME = 8 -- seconds a blocked-cast fix-it prompt stays up
local CAST_RETRY_GAP = 0.85 -- FishingService rate-limits Cast to one per 0.75 s; plus latency slack
-- Seconds past the server's bite delay before a bite that never arrived counts as lost and the
-- line is reset on both sides (ResetLine).
local BITE_SAFETY_SECONDS = 8
local SNAP_STAMP_TIME = 0.75 -- seconds the "SNAP!" stamp is on screen
local SNAP_TRAUMA = 0.3 -- camera shake when the line breaks
local SNAP_RECENT_CAST = 3 -- seconds back to look for the bobber position
local REVEAL_BURST_STAGGER = 0.12 -- seconds between the reveal's voxel bursts
local REVEAL_BURST_RADIUS = 3 -- studs around the player the bursts ring out at
local GLOW_IDLE_TRANSPARENCY = 0.72 -- rarity glow behind the specimen at rest
local GLOW_PULSE_TRANSPARENCY = 0.4 -- ...and at the top of an Epic+ pulse
-- Catch card: PLACE NOW is a full-width primary row above Keep / Sell. The card grows by
-- that row, and on phones it sits a little higher so its bottom-right corner stays above
-- the jump button (iPhone 7 landscape, HUD scale 0.72).
local CARD_ROW_GAP = 6 -- px between the PLACE NOW row and the Keep / Sell row
local CARD_BUTTON_INSET = 10 -- px from the card's bottom edge to the Keep / Sell row
local CARD_Y_COMPACT = 0.45
local CARD_Y = 0.50

local HOLD_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.E] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonR2] = true,
}

-- Catch progress is information (Lagoon); under 25% it turns Coral (about to lose the fish).
local PROGRESS_HEALTHY_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C.Lagoon:Lerp(C.Foam, 0.75)),
	ColorSequenceKeypoint.new(0.45, C.Lagoon:Lerp(C.Foam, 0.3)),
	ColorSequenceKeypoint.new(1, C.Lagoon),
})

local PROGRESS_LOW_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C.Coral:Lerp(C.Foam, 0.4)),
	ColorSequenceKeypoint.new(0.5, C.Coral),
	ColorSequenceKeypoint.new(1, C.CoralDark),
})

-- A Deep well whose ends warm toward Coral: the edges are where fish escape.
local TRACK_DANGER = C.Deep:Lerp(C.CoralDark, 0.45)
local TENSION_TRACK_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, TRACK_DANGER),
	ColorSequenceKeypoint.new(0.2, C.Deep),
	ColorSequenceKeypoint.new(0.8, C.Deep),
	ColorSequenceKeypoint.new(1, TRACK_DANGER),
})

-- The catch zone is a "go" surface (Kelp); it brightens while the fish is inside.
local ZONE_INSIDE_GRADIENT = ColorSequence.new(C.Kelp:Lerp(C.Foam, 0.3), C.Kelp)
local ZONE_OUTSIDE_GRADIENT = ColorSequence.new(C.Kelp, C.KelpDark)
local ZONE_EDGE_OUTSIDE = C.Kelp:Lerp(C.Foam, 0.6)
local ZONE_EDGE_INSIDE = C.Foam
local FISH_OUTSIDE_STROKE = C.Ink
local FISH_INSIDE_STROKE = C.Foam
-- The fish needle goes Coral while the fish is outside the zone (progress is draining).
local NEEDLE_OUTSIDE = C.Coral
local NEEDLE_INSIDE = C.Foam

local HOVER_TWEEN = T.Motion.Fade
-- Meter frame tint toward the hooked rarity: a little under Kit.RarityFrame's card default
-- (0.4), because text and the track sit directly on this surface.
local REEL_FRAME_TINT = 0.3
local RARITY_CHIP_PIP_GAP = 2 -- Kit.RarityPips spaces its diamonds 2 px apart
local RARITY_CHIP_INSET = 4 -- chip gap to the header plate's edge
local RARITY_CHIP_SLACK = 4 -- rotated pips poke ~1 px past their layout box at each end

local ReelController = {}

local rng = Random.new()
type State = "Idle" | "Casting" | "Waiting" | "Reeling" | "Result"
local state: State = "Idle"
local castId = 0
-- Bumped by every hard reset (death, respawn, watchdog). A request started under an older
-- generation drops its answer, so a late reply can never put a reset line back.
local lineGen = 0
local heldInputs = 0
-- True while a CancelCast is in flight: a cast pressed then would be refused as LineOut.
local cancelling = false
-- True during the one automatic re-cast after a LineOut refusal (see tryCast).
local lineOutRetried = false
-- Proximity prompts on screen right now ([E] belongs to them). A set rather than a counter: a
-- prompt destroyed or streamed out while shown may never fire PromptHidden, so stale entries
-- are dropped when read (promptBlocksCast) instead of blocking [E] for the session.
local shownPrompts: { [ProximityPrompt]: true } = {}
local reelConnection: RBXScriptConnection? = nil

local gui: ScreenGui
local statusLabel: TextLabel

-- Reeling HUD refs
local reelFrame: Frame
local reelTitle: TextLabel
local reelBannerAccent: UIStroke
local reelRarityChip: Frame -- tier name + pips in the header plate (rarity foreshadowing)
local reelRarityChipStroke: UIStroke
local reelRarityName: TextLabel
local reelChipPipSize = 6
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
local placeButton: TextButton
local placeCaption: TextLabel
local cardBaseHeight = 0 -- catch card height without the PLACE NOW row (set in build)
local cardPlaceRowHeight = 0 -- extra height the PLACE NOW row adds (set in build)
local saleLabel: TextLabel
local keepCaption: TextLabel
local shareButton: TextButton -- F1: Mythic / Secret / Colossal catches (SocialController.CanShare)
local shareContext = "catch"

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
local placing = false -- a PLACE NOW request is in flight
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
	if selling or placing or not catchUid then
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
	local selected = GuiService.SelectedObject
	if selected == keepButton or selected == sellButton or selected == placeButton then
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
	if selling or placing or not uid then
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

-- True when the pond has an unlocked slot with nothing in it (ClientState mirror).
local function pondHasFreeSlot(): boolean
	local snapshot = ClientState.Snapshot
	if not snapshot then
		return false
	end
	for slot = 1, snapshot.maxSlots do
		if snapshot.pond[tostring(slot)] == nil then
			return true
		end
	end
	return false
end

-- PLACE NOW when a slot is free; POND FULL (Coral, an alert) when not. Pressing either
-- goes through HUDController.PlaceCreature, which opens the upgrade pop-up when full.
local function refreshPlaceButton()
	if not placeButton or placing then
		return
	end
	local free = pondHasFreeSlot()
	local role: Tokens.Role = if free then "Kelp" else "Coral"
	placeCaption.Text = if free then "PLACE NOW" else "POND FULL"
	Kit.SetRole(placeButton, role)
	-- Same paint as roleCaption (defined with the builders below).
	local style = T.Role(role)
	placeCaption.TextColor3 = style.text
	local stroke = placeCaption:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = style.textStroke
	end
end

local function placeCatch()
	local uid = catchUid
	if selling or placing or not uid or catchAutoSold then
		return
	end
	placing = true
	local shown = placeCaption.Text
	placeCaption.Text = "PLACING…"
	local placed = HUDController.PlaceCreature(uid)
	placing = false
	placeCaption.Text = shown
	if catchUid ~= uid then
		return
	end
	if placed or HUDController.IsPanelOpen() then
		dismissCatch()
	else
		refreshPlaceButton()
	end
end

local function celebrateCatch(rarityColor: Color3, count: number)
	local colors = {
		C.Sun,
		rarityColor,
		C.Lagoon,
		C.Kelp,
		C.Foam,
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
	-- Stamp motion token (slams in from 1.25); Reduced Motion: no tilt, no pop, just the fade.
	if Kit.ReducedMotion() then
		perfectLabel.Rotation = 0
		perfectScale.Scale = 1
	else
		perfectLabel.Rotation = rng:NextNumber(-6, 6)
		perfectScale.Scale = T.Motion.StampFrom
		TweenService:Create(perfectScale, T.Motion.Stamp, { Scale = 1 }):Play()
	end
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
	-- Stacking: every mutation, rarest first; the name carries them as a prefix.
	local mutations = Mutations.ListOf(creature)
	local fullName = Mutations.WithPrefix(mutations, species.name)

	catchUid = creature.uid
	local perfect = response.perfect == true
	local combo = if type(response.combo) == "number" then response.combo else 0
	local perfectBonus = if type(response.perfectBonus) == "number" then response.perfectBonus else 0
	if creature.colossal then
		cardBanner.Text = "★ COLOSSAL CATCH! ★"
	elseif response.isNew then
		cardBanner.Text = "NEW SPECIES DISCOVERED!"
	elseif perfect then
		cardBanner.Text = if combo >= 2 then `★ PERFECT x{combo}! ★` else "★ PERFECT CATCH! ★"
	else
		cardBanner.Text = "YOU LANDED A CATCH!"
	end

	cardTag.Text = string.upper(species.rarity)
	cardTag.TextColor3 = info.color
	cardTagStroke.Color = info.color
	colossalBadge.Visible = creature.colossal

	-- A first catch lands as "???" and the name is revealed once the card is up.
	local revealName = response.isNew == true
	-- A stacked prefix that cannot fit at the Caption floor gives way to the species name (the
	-- detail line carries the mutation count and value): studio pass 2 saw "Void-Touched
	-- Storm-Charged Golden" with the species cut off. Checked once the label has laid out.
	local function showFullName()
		cardName.Text = fullName
		if fullName ~= species.name then
			task.delay(0.1, function()
				if catchUid == creature.uid and cardName.Text == fullName and not cardName.TextFits then
					cardName.Text = species.name
				end
			end)
		end
	end
	if revealName then
		cardName.Text = "???"
	else
		showFullName()
	end
	-- The rarity is on the pill over the name, so the line starts at the weight (studio pass 2:
	-- "[Mythic] • 1,234.5kg • 5 mutations ×46.25" ran out of the card on phones).
	local details = { Format.Weight(creature.weight) }
	-- The bonus figure only; "PERFECT" is already the banner unless a Colossal or new-species
	-- banner took its place. With a Perfect on the line the mutation part is just its value, so
	-- the line still fits a phone card (about 30 characters at the Caption floor).
	local perfectOnLine = perfect and (creature.colossal or response.isNew)
	if #mutations > 0 then
		local multiplier = Format.Multiplier(Mutations.CombinedMultiplier(mutations))
		if perfectOnLine then
			table.insert(details, `×{multiplier}`)
		elseif #mutations == 1 then
			table.insert(details, `{Mutations.Get(mutations[1]).name} ×{multiplier}`)
		else
			-- The name lists them; the detail gives the combined value (Mutations.CombinedMultiplier).
			table.insert(details, `{#mutations} mutations ×{multiplier}`)
		end
	end
	if perfectOnLine then
		table.insert(details, `Perfect +{string.format("%.3g", perfectBonus * 100)}%`)
	elseif perfect then
		table.insert(details, `+{string.format("%.3g", perfectBonus * 100)}% weight`)
	end
	cardDetail.Text = table.concat(details, " • ")
	cardIncome.Text = `{Format.Rate(response.goldPerSec :: number)} in your pond`

	-- A full backpack sold this very fish (everything else was worth more or locked):
	-- still celebrate it, but the card reports the sale instead of offering one.
	local autoSold = response.autoSold
	catchAutoSold = type(autoSold) == "table" and autoSold.uid == creature.uid
	-- Epic+ and Colossal catches arrive locked (Rarities.AutoLock): the server would refuse
	-- the sale, so the card says so instead of offering it.
	local catchAutoLocked = response.autoLocked == true and not catchAutoSold
	keepCaption.Text = if catchAutoSold then "NICE!" else "KEEP"
	ButtonIcon.Attach(sellButton, if catchAutoLocked then "Lock" else "Sell", saleLabel)
	sellButton.Interactable = not catchAutoSold and not catchAutoLocked
	Kit.SetRole(sellButton, if catchAutoLocked then "Disabled" else "Sun")
	-- PLACE NOW row: hidden (and the card shorter) when this fish was auto-sold.
	placeButton.Visible = not catchAutoSold
	card.Size = UDim2.fromOffset(card.Size.X.Offset, cardBaseHeight + (if catchAutoSold then 0 else cardPlaceRowHeight))
	refreshPlaceButton()
	-- F1 SHARE: only on the catches worth a capture; one tap per catch, then it hides.
	shareButton.Visible = not catchAutoSold and SocialController.CanShare(species.rarity, creature.colossal)
	shareContext = if creature.colossal then "catch_Colossal" else `catch_{species.rarity}`
	previewGlow.BackgroundColor3 = info.color
	previewOuterStroke.Color = if creature.colossal then C.Sun else info.color
	previewStroke.Color = info.color:Lerp(WHITE, 0.45)
	previewMountGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, info.color:Lerp(C.Shoal, 0.55)),
		ColorSequenceKeypoint.new(0.55, C.Deep),
		ColorSequenceKeypoint.new(1, C.Abyss:Lerp(C.Ink, 0.5)),
	})
	if catchAutoSold then
		-- Compact figures: the half-width button holds about nine characters on a phone (studio
		-- pass 2: "SELL FOR 999,999g" lost its first letters). The exact sum is in the sell toast.
		saleLabel.Text = `SOLD +{Format.Compact(autoSold.gold :: number)}`
		cardIncome.Text = "Backpack full: sold for space"
	elseif catchAutoLocked then
		saleLabel.Text = "LOCKED"
	else
		local snapshot = ClientState.Snapshot
		local prestige = if snapshot then snapshot.prestige else nil
		-- With the live Gold event, as the server pays it (display only).
		saleLabel.Text = `SELL {Format.Compact(ClientState.SellPrice(prestige, creature))}`
	end

	-- Spinning 3D model of the catch, in its mutation colours.
	cardPreview:ClearAllChildren()
	local preview = ModelPreview.Create({
		kind = "Creature",
		id = species.id,
		mutation = creature.mutation,
		mutations = mutations,
	})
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
		then C.Sun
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
		local targetY = if compact then CARD_Y_COMPACT else CARD_Y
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

		if revealName then
			task.delay(NAME_REVEAL_DELAY, function()
				if catchRevealSeq ~= mySeq then
					return
				end
				showFullName()
				local pop = cardName:FindFirstChild("RevealScale") :: UIScale?
				if not pop then
					local created = Instance.new("UIScale")
					created.Name = "RevealScale"
					created.Parent = cardName
					pop = created
				end
				local scale = pop :: UIScale
				AudioController.Play("IndexMilestone")
				if ClientSettings.Get().reducedMotion then
					scale.Scale = 1
				else
					scale.Scale = NAME_REVEAL_POP
					TweenService:Create(scale, NAME_REVEAL_TWEEN, { Scale = 1 }):Play()
				end
			end)
		end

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
		if beat.glowPulse and not Kit.ReducedMotion() then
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
			GuiService.SelectedObject = if placeButton.Visible then placeButton else keepButton
		end

		-- Unattended catches stay in the backpack. Leave the choice open for gamepad focus.
		task.delay(beat.hold, function()
			if
				catchRevealSeq == mySeq
				and catchUid == creature.uid
				and GuiService.SelectedObject ~= keepButton
				and GuiService.SelectedObject ~= sellButton
				and GuiService.SelectedObject ~= placeButton
				and not placing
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
	-- Stamp motion token; Reduced Motion keeps only the fade (CameraController drops the jolt).
	if Kit.ReducedMotion() then
		snapLabel.Rotation = 0
		snapScale.Scale = 1
	else
		snapLabel.Rotation = rng:NextNumber(-8, 8)
		snapScale.Scale = T.Motion.StampFrom
		TweenService:Create(snapScale, T.Motion.Stamp, { Scale = 1 }):Play()
	end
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
	local gen = lineGen
	task.delay(REQUEST_WATCHDOG_SECONDS, function()
		if lineGen == gen and inState("Result") and not catchUid then
			ReelController.ResetLine(true, "Lost the connection to the fish. Your line was reset.")
		end
	end)
	local response = Net.Invoke("ReelFinish", castId, success, success and perfect)
	if lineGen ~= gen then
		-- Reset while waiting: the catch (if any) is already in the backpack.
		if response.ok and response.caught then
			HUDController.Toast("Your catch went to your Backpack.", "good")
		end
		return
	end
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
		if lineGen == gen then
			state = "Idle"
		end
	end
end

-- The header's tier chip: "EPIC" plus one pip per tier on a rarity-tinted pill. The species
-- title shrinks (and truncates) to leave the chip room, so nothing overflows the plate.
local function setRarityChip(rarity: Types.Rarity, color: Color3)
	local name = string.upper(rarity)
	reelRarityName.Text = name
	reelRarityChip.BackgroundColor3 = color:Lerp(C.Ink, 0.55)
	reelRarityChipStroke.Color = color
	local pips = Kit.RarityPips(reelRarityChip, rarity, reelChipPipSize)
	pips.LayoutOrder = 2

	local tier = Kit.RarityTier(rarity)
	local textWidth =
		TextService:GetTextSize(name, reelRarityName.TextSize, reelRarityName.Font, Vector2.new(1000, 100)).X
	local pipsWidth = tier * reelChipPipSize + (tier - 1) * RARITY_CHIP_PIP_GAP
	local chipWidth = math.ceil(textWidth + pipsWidth + T.Space.XS + T.Space.S * 2 + RARITY_CHIP_SLACK)
	reelRarityChip.Size = UDim2.new(0, chipWidth, 1, -RARITY_CHIP_INSET * 2)
	-- Title spans from 10 px in to a 6 px gap before the chip.
	reelTitle.Size = UDim2.new(1, -(10 + RARITY_CHIP_INSET + 6 + chipWidth), 1, 0)
end

local function startReel(payload: BitePayload)
	local species = if type(payload.speciesId) == "string" then Creatures.Get(payload.speciesId) else nil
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
	-- Rarity foreshadowing (true information: the server put it in the Bite payload). The
	-- frame rim, the header's inner rim and the tier chip take the rarity colour, and the chip
	-- also spells the tier and shows its pips, so rarity never rides on colour alone.
	local rarity: Types.Rarity = payload.rarity
	-- A species never landed stays a mystery until it is: "???" (the rarity still shows).
	local speciesName = if payload.known == false or not species then "???" else string.upper(species.name)
	reelTitle.Text = if Kit.IsCompact() then speciesName else `REELING: {speciesName}`
	setRarityChip(rarity, info.color)
	reelBannerAccent.Color = info.color
	Kit.RarityFrame(reelFrame, rarity, { tint = REEL_FRAME_TINT, pips = false })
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
	fishNeedle.BackgroundColor3 = NEEDLE_OUTSIDE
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
	-- Settle (ReelMastery.Settle): zone and fish start pinned to the centre with the bar
	-- frozen; the reel proper (fish motion, BITE_GRACE, gain/drain) starts at `startedAt`.
	local settleSeconds = ReelMastery.Settle.Seconds
	local settleStart = os.clock()
	local startedAt = settleStart + settleSeconds
	local half = reel.zoneSize / 2
	local wasInside = false
	local wasLow = false
	local markerScale = 1
	local flawless = true -- the fish has not left the zone yet (a Perfect so far)
	local lastTick = startedAt -- progress integrates from the end of the settle only
	-- Reduced Motion: no marker pop and no pulsing zone border (colours still change).
	local reducedMotion = Kit.ReducedMotion()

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

		-- Settle: fish and zone held at the centre, no input, no gain or drain. The
		-- zone border breathes once and the bar reads READY.
		if elapsed < 0 then
			local settleT = math.clamp((now - settleStart) / settleSeconds, 0, 1)
			local breath = if reducedMotion then 0.5 else math.sin(settleT * math.pi)
			zoneVel = 0
			zoneFrame.Position = UDim2.fromScale(zonePos, 0.5)
			fishNeedle.Position = UDim2.fromScale(fishPos, 0.5)
			fishMarker.Position = UDim2.fromScale(fishPos, 0.5)
			zoneStroke.Color = ZONE_EDGE_INSIDE
			zoneStroke.Thickness = SETTLE_EDGE_REST + (SETTLE_EDGE_THICKNESS - SETTLE_EDGE_REST) * breath
			local shownProgress = math.clamp(progress, 0, 1)
			progressFill.Size = UDim2.fromScale(shownProgress, 1)
			AudioController.SetLoopPitch("reel", 0.85 + shownProgress * 0.58)
			progressLabel.Text = `{motionName}  •  {SETTLE_LABEL}`
			debug.profileend()
			return
		end
		-- The frame that ends the settle moves things only for the time since it ended.
		dt = math.min(dt, elapsed)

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
			fishNeedle.BackgroundColor3 = if inside then NEEDLE_INSIDE else NEEDLE_OUTSIDE
			if inside and not reducedMotion then
				markerScale = 1.15
			end
		end
		local targetScale = if inside and not reducedMotion then 1.05 else 1.0
		markerScale += (targetScale - markerScale) * math.min(1, dt * 14)
		fishMarkerScale.Scale = markerScale

		if inside then
			local pulse = if reducedMotion then 0.5 else 0.5 + 0.5 * math.sin(elapsed * 12)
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

-- Asks the server to end whatever line it still has out, after the client already went Idle
-- (a refused or rate-limited cancel, a bite that never arrived). Sent only while the client is
-- still Idle, so it can never reach the server after a newer Cast and end that one. Returns the
-- ResetLine answer ({} when it was not sent).
local function syncLineReset(): { [string]: any }
	if state ~= "Idle" then
		return {}
	end
	return Net.Invoke("ResetLine")
end

-- True while a prompt that still exists, is enabled and is in the world is on screen.
local function promptBlocksCast(): boolean
	for prompt in shownPrompts do
		if prompt.Enabled and prompt:IsDescendantOf(Workspace) then
			return true
		end
		shownPrompts[prompt] = nil
	end
	return false
end

local function cancelCast()
	if state ~= "Waiting" then
		return
	end
	state = "Idle"
	castId = 0 -- a Bite already on its way for this cast no longer matches
	cancelling = true
	setMovementLocked(false)
	AudioController.StopLoop("reel")
	CameraController.SetTargetFOV(nil)
	setStatus(nil)
	local gen = lineGen
	local response = Net.Invoke("CancelCast")
	-- A cancel the server refused ("Slow down!", or an older server that only cancels before
	-- the bite) would leave its session out behind this Idle client: end it explicitly.
	local refunded = response.ok == true and response.baitRefunded == true
	if not response.ok and lineGen == gen then
		local reset = syncLineReset()
		refunded = reset.ok == true and reset.baitRefunded == true
	end
	cancelling = false
	if lineGen ~= gen then
		return -- a hard reset ran meanwhile and said its own piece
	end
	HUDController.Toast(
		if response.ok and response.lostBite == true
			then (if refunded then "The fish got away. Your bait was saved." else "The fish got away.")
			elseif refunded then "Line reeled in. Your bait was saved."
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
	castHelp.Visible = true
	if Kit.ReducedMotion() then
		castHelpScale.Scale = 1
	else
		castHelpScale.Scale = T.Motion.PanelInFrom
		TweenService:Create(castHelpScale, T.Motion.PanelIn, { Scale = 1 }):Play()
	end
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
	elseif reason == "NoZone" or (reason == "ChallengeRule" and type(response.suggestedTravel) == "string") then
		-- NoZone, and a One Water Challenge Tide cast in the wrong water: both name a water.
		local destination = if type(response.suggestedTravel) == "string"
			then response.suggestedTravel
			else "Freshwater"
		-- Name the water on the button when the refusal is a Challenge Tide rule (required inline:
		-- this file is at the top-level local limit).
		local place = if reason == "ChallengeRule" then require(Shared.Config.Travel).Get(destination) else nil
		showCastHelp(message, if place then `Go to {place.name}` else "Go fish", function()
			travelTo(destination)
		end)
	elseif reason == "ChallengeRule" and response.suggestedBait == "" then
		-- A Challenge Tide refused the equipped bait: one tap casts with a bare hook.
		showCastHelp(message, "Fish with bare hook", function()
			equipAndCast("")
		end)
	elseif reason == "BackpackFull" then
		showCastHelp(message, "Open Backpack", function()
			HUDController.OpenTab("Backpack")
		end)
	else
		HUDController.Toast(message, "bad")
	end
end

-- Hard reset: puts the line, the reel HUD, the catch card and movement back to Idle whatever
-- state they are in. Runs on death (Reset Character), on every respawn, and from the request
-- watchdog. `askServer` also clears the server's session (death and respawn already do that
-- on the server, FishingService.watchCharacter).
function ReelController.ResetLine(askServer: boolean, message: string?)
	lineGen += 1
	castId = 0 -- a Bite for the old cast no longer matches (server ids start at 1)
	if reelConnection then
		reelConnection:Disconnect()
		reelConnection = nil
	end
	ContextActionService:UnbindAction(SINK_ACTION)
	reelFrame.Visible = false
	heldInputs = 0
	AudioController.StopLoop("reel")
	CameraController.SetTargetFOV(nil)
	setStatus(nil)
	hideCastHelp()
	-- A sell or place still in flight no longer pins the card; its late answer finds no card.
	selling = false
	placing = false
	dismissCatch()
	state = "Idle"
	setMovementLocked(false)
	if askServer then
		task.spawn(function()
			local response = Net.Invoke("ResetLine")
			if response.ok and response.baitRefunded == true then
				HUDController.Toast("Line reset. Your bait was saved.", "info")
			end
		end)
	end
	if message then
		HUDController.Toast(message, "info")
	end
end

tryCast = function()
	if state == "Waiting" then
		cancelCast()
		return
	end
	if cancelling then
		return -- the cancel is still in flight; a Cast now would be refused as LineOut
	end
	if catchUid and not selling and not placing then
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
	local gen = lineGen
	task.delay(REQUEST_WATCHDOG_SECONDS, function()
		if lineGen == gen and inState("Casting") then
			ReelController.ResetLine(true, "The cast didn't go through. Your line was reset.")
		end
	end)
	local response = Net.Invoke("Cast")
	if lineGen ~= gen then
		-- Reset while the cast was in flight: make sure the server drops it too.
		if response.ok then
			task.spawn(Net.Invoke, "ResetLine")
		end
		return
	end
	if not response.ok then
		setMovementLocked(false)
		setStatus(nil)
		state = "Idle"
		if response.reason == "LineOut" and not lineOutRetried then
			-- The client is Idle, so a line the server still holds is a leftover (a lost
			-- cancel, a dropped Bite). End it and cast again, once.
			local reset = syncLineReset()
			if reset.ok == true and lineGen == gen and state == "Idle" then
				local wait = CAST_RETRY_GAP - (os.clock() - lastCastAttempt)
				if wait > 0 then
					task.wait(wait)
				end
				if lineGen == gen and state == "Idle" then
					lineOutRetried = true
					tryCast()
					lineOutRetried = false
					return
				end
			end
		end
		showCastBlocked(response)
		return
	end

	castId = response.castId
	state = "Waiting"
	-- No "Line's in the ..." banner while waiting (removed 2026-12-15, owner): the CAST button
	-- already reads "[E] CANCEL" and the bobber is on the water.
	setStatus(nil)
	if response.baitId == nil then
		HUDController.Toast("No matching bait: casting a bare hook (less luck).", "info")
	end
	if response.backpackFull == true and not autoSellNoticeShown then
		autoSellNoticeShown = true
		HUDController.Toast("Backpack full: each catch sells your cheapest unlocked fish.", "info")
	end

	-- Safety net: if the bite never arrives, don't strand the player in Waiting, and tell the
	-- server so its session (now Biting, or about to be) does not keep the line out.
	local thisCast = castId
	task.delay((response.biteDelay :: number) + BITE_SAFETY_SECONDS, function()
		if inState("Waiting") and castId == thisCast then
			ReelController.ResetLine(true, "The fish slipped away. Your line was reset.")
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
		Kit.TextStroke(label, C.Ink, strokeThickness)
	end
	return label
end

-- Colour a caption that sits on a role button the way Kit paints that role's own text.
local function roleCaption(label: TextLabel, role: Tokens.Role)
	local style = T.Role(role)
	label.TextColor3 = style.text
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = style.textStroke
	end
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
): (TextLabel, UIStroke, Frame)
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
			Kit.Corner(tail, T.Radius.XS)
			Kit.Gradient(tail, C.Driftwood, C.DriftwoodDark)
			Kit.Stroke(tail, C.Ink, 2)
		end
	end

	-- A driftwood sign with a brass inner rim (the rim takes the rarity colour on the meter).
	-- The instance keeps its old "BrassPlaque" name.
	local plate = Kit.Frame({
		Name = "BrassPlaque",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = WHITE,
		ZIndex = 4,
		Parent = parent,
	})
	Kit.Corner(plate, T.Radius.S)
	Kit.Stroke(plate, C.Ink, T.Stroke.Rim)
	Kit.Gradient(plate, C.Driftwood:Lerp(C.Brass, 0.25), C.DriftwoodDark)

	local innerRim = Kit.Frame({
		Name = "AccentRim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = plate,
	})
	Kit.Corner(innerRim, T.Radius.XS + 1)
	local accentStroke = Kit.Stroke(innerRim, C.Brass, 2)

	local heading =
		centeredText(plate, "Heading", "", UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0), fontSize, strokeThickness)
	heading.TextColor3 = C.Foam
	heading.ZIndex = 6
	return heading, accentStroke, plate
end

local function addBrassCornerBrackets(parent: Frame)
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
		Kit.Corner(bracket, T.Radius.XS)
		Kit.Gradient(bracket, C.Brass:Lerp(WHITE, 0.3), C.BrassDark)
		Kit.Stroke(bracket, C.Ink, T.Stroke.Hairline)
	end
end

local function build()
	gui = Kit.ScreenGui("Reel", 20)
	Kit.AutoScale(gui)
	local compact = Kit.IsCompact()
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
	statusLabel.BackgroundColor3 = C.Abyss
	statusLabel.Visible = false
	Kit.Corner(statusLabel, T.Radius.M)
	Kit.Stroke(statusLabel, C.Brass, T.Stroke.Hairline)

	-- Reeling Minigame Meter (sleek bottom-center placement leaving water & avatar unobstructed)
	local reelWidth = if compact then 356 else 520
	local reelHeight = if compact then 118 else 144
	-- Sit above HUDController's dock tray (bottom inset 18 + height 92 on desktop, 12 + 68
	-- compact) with a small gap. The old 78%-height centre put the meter's lower edge on the tray.
	local reelBottom = if compact then 12 + 68 + 8 else 18 + 92 + 10
	reelFrame = Kit.Frame({
		Name = "ReelMeter",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -reelBottom),
		Size = UDim2.fromOffset(reelWidth, reelHeight),
		BackgroundColor3 = WHITE,
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(reelFrame, T.Radius.M)
	-- Brass corner plates; Trim's edge stroke becomes the outer Ink outline, and the rarity
	-- rim (Kit.RarityFrame, repainted on every bite) sits just inside it.
	Kit.Trim(reelFrame, C.Brass)
	local outerEdge = reelFrame:FindFirstChildOfClass("UIStroke")
	if outerEdge then
		outerEdge.Color = C.Ink
		outerEdge.Thickness = 2
		outerEdge.BorderStrokePosition = Enum.BorderStrokePosition.Outer
	end
	Kit.RarityFrame(reelFrame, "Common", { tint = REEL_FRAME_TINT, pips = false })
	local rarityRim = reelFrame:FindFirstChild("RarityRim")
	if rarityRim and rarityRim:IsA("UIStroke") then
		rarityRim.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	end
	local plateHeight = if compact then 28 else 30
	local reelPlate
	reelTitle, reelBannerAccent, reelPlate = ribbonBanner(
		reelFrame,
		reelWidth - (if compact then 28 else 64),
		plateHeight,
		if compact then T.Text.Caption else 16,
		false,
		1.4
	)

	-- Tier chip at the plate's right end: name + pips on a rarity-tinted pill (setRarityChip).
	reelChipPipSize = if compact then 6 else 7
	reelRarityChip = Kit.Frame({
		Name = "RarityChip",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -RARITY_CHIP_INSET, 0.5, 0),
		Size = UDim2.new(0, 0, 1, -RARITY_CHIP_INSET * 2),
		BackgroundColor3 = C.Ink,
		ZIndex = 6,
		Parent = reelPlate,
	})
	local chipCorner = Kit.Corner(reelRarityChip, 0)
	chipCorner.CornerRadius = UDim.new(0.5, 0)
	reelRarityChipStroke = Kit.Stroke(reelRarityChip, C.Mist, T.Stroke.Hairline)
	Kit.Padding(reelRarityChip, T.Space.S, 0)
	local chipLayout = Kit.List(reelRarityChip, Enum.FillDirection.Horizontal, T.Space.XS)
	chipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	chipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	reelRarityName = Kit.Label({
		Name = "TierName",
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = 1,
		ZIndex = 7,
		Parent = reelRarityChip,
	})
	Kit.TextStroke(reelRarityName, C.Ink, 1.2)
	reelTitle.TextTruncate = Enum.TextTruncate.AtEnd
	setRarityChip("Common", Kit.RarityColor("Common"))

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
	addFishIcon(leftIcon, C.Mist, C.Ink, if compact then 0.95 else 1.15)

	-- Right hook icon flanking the progress bar (procedural J-hook so every font renders it cleanly)
	local hookColor = C.Mist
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
		BackgroundColor3 = C.Deep,
		Position = UDim2.fromOffset(barInset, progressY),
		Size = UDim2.new(1, -2 * barInset, 0, progressH),
		ClipsDescendants = true,
		Parent = reelFrame,
	})
	Kit.Corner(progressBack, T.Radius.S)
	Kit.Stroke(progressBack, C.Ink, 2)
	progressFill = Kit.Frame({
		Name = "ProgressFill",
		BackgroundColor3 = WHITE,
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
		T.Text.Caption,
		1.4
	)
	progressLabel.TextColor3 = C.Foam

	-- Mastery row (plan 2.2): the Perfect streak on the left, and a "PERFECT"
	-- pip on the right that stays lit while the fish has never left the zone.
	local sideWidth = if compact then 98 else 130
	local rowY = if compact then 35 else 46
	local rowH = if compact then 16 else 20
	comboLabel = centeredText(
		reelFrame,
		"ComboStreak",
		"",
		UDim2.fromOffset(inset, rowY),
		UDim2.fromOffset(sideWidth, rowH),
		T.Text.Caption,
		1.2
	)
	comboLabel.TextXAlignment = Enum.TextXAlignment.Left
	comboLabel.TextColor3 = C.Lagoon:Lerp(C.Foam, 0.45)
	comboLabel.Visible = false
	flawlessLabel = centeredText(
		reelFrame,
		"PerfectPip",
		"★ PERFECT",
		UDim2.new(1, -(inset + sideWidth), 0, rowY),
		UDim2.fromOffset(sideWidth, rowH),
		T.Text.Caption,
		1.2
	)
	flawlessLabel.TextXAlignment = Enum.TextXAlignment.Right
	-- Sun is earned-reward yellow; a Perfect is earned, never bought.
	flawlessLabel.TextColor3 = C.Sun
	flawlessLabel.Visible = false

	-- Catch / Tension Track
	local trackY = if compact then 54 else 70
	local trackH = if compact then 28 else 36
	track = Kit.Frame({
		Name = "TensionTrack",
		BackgroundColor3 = WHITE,
		Position = UDim2.fromOffset(inset, trackY),
		Size = UDim2.new(1, -2 * inset, 0, trackH),
		Parent = reelFrame,
	})
	Kit.Corner(track, T.Radius.S + 1)
	Kit.Stroke(track, C.Ink, 2)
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
	Kit.Corner(trackRecess, T.Radius.S)
	local recessStroke = Kit.Stroke(trackRecess, C.Ink, T.Stroke.Hairline)
	recessStroke.Transparency = 0.3

	-- Unclipped track container: zonePos is clamped to [half, 1 - half] so CatchZone
	-- never overflows horizontally, and leaving ClipsDescendants false keeps all 4
	-- sides of zoneStroke crisp and visible.
	local trackClip = Kit.Frame({
		Name = "TrackClip",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = track,
	})
	Kit.Corner(trackClip, T.Radius.S)

	for tick = 1, 15 do
		Kit.Frame({
			Name = "Tick",
			Position = UDim2.fromScale(tick / 16, 0.16),
			Size = UDim2.new(0, 1, 0.68, 0),
			BackgroundColor3 = C.Shoal,
			BackgroundTransparency = 0.35,
			Parent = trackClip,
		})
	end

	zoneFrame = Kit.Frame({
		Name = "CatchZone",
		BackgroundColor3 = WHITE,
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
		BackgroundColor3 = WHITE,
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
		BackgroundColor3 = NEEDLE_OUTSIDE,
		ZIndex = 3,
		Active = false,
		Parent = track,
	})
	Kit.Corner(fishNeedle, 1)
	Kit.Stroke(fishNeedle, FISH_OUTSIDE_STROKE, 1)

	fishMarker = Kit.Frame({
		Name = "FishMarker",
		BackgroundColor3 = WHITE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(if compact then 28 else 34, if compact then 34 else 44),
		ZIndex = 4,
		Parent = track,
	})
	Kit.Corner(fishMarker, T.Radius.M - 1)
	fishMarkerStroke = Kit.Stroke(fishMarker, FISH_OUTSIDE_STROKE, T.Stroke.Rim)
	-- A Foam float with an Ink fish: reads on the Deep track and on the Kelp zone alike.
	Kit.Gradient(fishMarker, C.Foam, C.Mist)
	fishMarkerScale = Instance.new("UIScale")
	fishMarkerScale.Scale = 1
	fishMarkerScale.Parent = fishMarker
	addFishIcon(fishMarker, C.Ink, C.Foam, if compact then 0.98 else 1.16)

	local hint = centeredText(
		reelFrame,
		"Controls",
		if compact
			then "HOLD →  •  RELEASE ←  •  keep the fish in the green zone"
			else "HOLD to pull right  •  RELEASE to drift left  •  keep the fish in the green zone",
		UDim2.fromOffset(8, if compact then 89 else 113),
		UDim2.new(1, -16, 0, 22),
		T.Text.Caption,
		0,
		Kit.Font
	)
	hint.TextColor3 = C.Mist

	-- Caught Fish Celebration Card (docked right so center avatar + hoisted fish stay 100% visible)
	local width = if compact then 278 else 356
	local height = if compact then 246 else 348
	-- The PLACE NOW row adds one button row; the scale-laid-out content keeps the
	-- original height inside `cardBody`, so it does not stretch.
	cardBaseHeight = height
	cardPlaceRowHeight = Kit.Compact.ButtonHeight + CARD_ROW_GAP
	card = Kit.Frame({
		Name = "CatchCard",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = if compact then UDim2.new(1, -12, CARD_Y_COMPACT, 0) else UDim2.new(1, -22, CARD_Y, 0),
		Size = UDim2.fromOffset(width, height + cardPlaceRowHeight),
		BackgroundColor3 = WHITE,
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(card, T.Radius.M + 2)
	Kit.Gradient(card, C.Abyss:Lerp(C.Shoal, 0.4), C.Abyss:Lerp(C.Ink, 0.5))
	Kit.Trim(card, C.Brass)
	addBrassCornerBrackets(card)
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card
	local cardBody = Kit.Frame({
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		Parent = card,
	})

	cardBanner = ribbonBanner(
		card,
		width - (if compact then 20 else 28),
		if compact then 34 else 44,
		if compact then T.Text.Caption else 17,
		true,
		2
	)

	-- Soft rarity glow halo behind the SpecimenMount
	previewGlow = Kit.Frame({
		Name = "SpecimenGlow",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.115),
		Size = UDim2.fromScale(0.67, 0.365),
		BackgroundColor3 = C.Sun,
		BackgroundTransparency = 0.72,
		ZIndex = 1,
		Parent = cardBody,
	})
	Kit.Corner(previewGlow, 15)

	local mount = Kit.Frame({
		Name = "SpecimenMount",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.125),
		Size = UDim2.fromScale(0.63, 0.345),
		BackgroundColor3 = WHITE,
		ZIndex = 2,
		Parent = cardBody,
	})
	Kit.Corner(mount, T.Radius.M)
	previewOuterStroke = Kit.Stroke(mount, C.Brass, 3)
	previewMountGradient = Instance.new("UIGradient")
	previewMountGradient.Rotation = 90
	previewMountGradient.Color = ColorSequence.new(C.Shoal, C.Abyss)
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
	previewStroke = Kit.Stroke(innerBorder, C.Mist, T.Stroke.Hairline)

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
		T.Text.Caption,
		1.4
	)
	cardTag.AnchorPoint = Vector2.new(0.5, 0.5)
	cardTag.BackgroundTransparency = 0
	cardTag.BackgroundColor3 = C.Ink
	cardTag.ZIndex = 6
	Kit.Corner(cardTag, T.Radius.S)
	cardTagStroke = Kit.Stroke(cardTag, C.Shoal, 2)

	-- Bright gold Colossal pill badge at the top-right of the preview frame
	colossalBadge = centeredText(
		mount,
		"ColossalBadge",
		"★ COLOSSAL ★",
		UDim2.new(1, 6, 0, -4),
		UDim2.fromOffset(if compact then 118 else 128, if compact then 22 else 25),
		T.Text.Caption,
		0
	)
	colossalBadge.AnchorPoint = Vector2.new(0.85, 0.25)
	colossalBadge.BackgroundTransparency = 0
	colossalBadge.TextColor3 = C.Ink
	colossalBadge.Visible = false
	colossalBadge.ZIndex = 7
	Kit.Corner(colossalBadge, T.Radius.S)
	-- Colossal owns gold display type (report: "Rarity, mutation and size are three axes").
	Kit.Gradient(colossalBadge, C.Sun:Lerp(WHITE, 0.35), C.SunDark)
	Kit.Stroke(colossalBadge, C.Ink, 2)

	cardName = centeredText(
		cardBody,
		"Species",
		"",
		UDim2.fromScale(0.04, 0.51),
		UDim2.fromScale(0.92, 0.105),
		if compact then 20 else 26,
		2
	)
	cardName.TextColor3 = C.Foam
	cardName.TextTruncate = Enum.TextTruncate.AtEnd
	-- Stacked mutation prefixes ("Void-Touched Storm-Charged Golden Koi") shrink to fit rather
	-- than cut the species name off; a plain name keeps its full size.
	cardName.TextScaled = true
	local nameSize = Instance.new("UITextSizeConstraint")
	nameSize.MaxTextSize = if compact then 20 else 26
	-- Never under the Caption floor (11 drew ~8 pt at the phone scale); a name that cannot fit
	-- falls back to the species alone (showCatch).
	nameSize.MinTextSize = if compact then T.Text.Caption else 13
	nameSize.Parent = cardName

	cardDetail = centeredText(
		cardBody,
		"CatchDetails",
		"",
		UDim2.fromScale(0.04, 0.615),
		UDim2.fromScale(0.92, 0.072),
		if compact then T.Text.Caption else 15,
		0,
		Kit.Font
	)
	cardDetail.TextColor3 = C.Mist
	cardDetail.TextTruncate = Enum.TextTruncate.AtEnd

	cardIncome = centeredText(
		cardBody,
		"PondIncome",
		"",
		UDim2.fromScale(0.10, 0.70),
		UDim2.fromScale(0.80, 0.095),
		if compact then T.Text.Caption else 17,
		1.4
	)
	cardIncome.BackgroundTransparency = 0
	cardIncome.BackgroundColor3 = C.Ink
	cardIncome.TextColor3 = C.Sun
	Kit.Corner(cardIncome, T.Radius.S + 2)
	Kit.Stroke(cardIncome, C.Brass, 1.8)

	-- Tactile role buttons (Kit lip paint + Kit.HoverScale, which respects Reduced Motion):
	-- PLACE NOW is the primary "go" action (Kelp, full width); Keep is the quiet default
	-- (Lagoon: it just stows the fish); Sell earns Gold (Sun).
	local function action(name: string, x: number, role: Tokens.Role): TextButton
		return Kit.RoleButton({
			Name = name,
			Text = "",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(x, 0, 1, -CARD_BUTTON_INSET),
			Size = UDim2.new(0.43, 0, 0, Kit.Compact.ButtonHeight),
			ZIndex = 4,
			Parent = card,
		}, role)
	end

	keepButton = action("Keep", 0.27, "Lagoon")
	sellButton = action("Sell", 0.73, "Sun")
	placeButton = Kit.RoleButton({
		Name = "PlaceNow",
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(CARD_BUTTON_INSET + Kit.Compact.ButtonHeight + CARD_ROW_GAP)),
		Size = UDim2.new(0.89, 0, 0, Kit.Compact.ButtonHeight),
		ZIndex = 4,
		Parent = card,
	}, "Kelp")
	placeCaption = centeredText(
		placeButton,
		"Caption",
		"PLACE NOW",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then T.Text.Body else 20,
		1.4
	)
	roleCaption(placeCaption, "Kelp")
	placeCaption.ZIndex = 6

	keepCaption = centeredText(
		keepButton,
		"Caption",
		"KEEP",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then T.Text.Caption else 18,
		1.4
	)
	roleCaption(keepCaption, "Lagoon")
	keepCaption.ZIndex = 6
	saleLabel = centeredText(
		sellButton,
		"Caption",
		"",
		UDim2.fromOffset(0, 0),
		UDim2.fromScale(1, 1),
		if compact then T.Text.Caption else 16,
		1.4
	)
	roleCaption(saleLabel, "Sun")
	saleLabel.ZIndex = 6

	ButtonIcon.Attach(placeButton, "Place", placeCaption)
	ButtonIcon.Attach(keepButton, "PutAway", keepCaption)
	ButtonIcon.Attach(sellButton, "Sell", saleLabel)

	keepButton.NextSelectionRight = sellButton
	sellButton.NextSelectionLeft = keepButton
	placeButton.NextSelectionDown = keepButton
	keepButton.NextSelectionUp = placeButton
	sellButton.NextSelectionUp = placeButton
	keepButton.Activated:Connect(dismissCatch)
	sellButton.Activated:Connect(sellCatch)
	placeButton.Activated:Connect(placeCatch)

	-- F1 SHARE (catch-card Share button, Group A): a square button in the card's left gutter, beside
	-- the specimen, so the screenshot it takes shows the whole card. Text label, never icon-only.
	local shareSide = if compact then Kit.Compact.ButtonHeight else 52
	shareButton = Kit.RoleButton({
		Name = "Share",
		Text = "SHARE",
		TextSize = T.Text.Caption,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.0925, 0.15),
		Size = UDim2.fromOffset(shareSide, shareSide),
		ZIndex = 4,
		Visible = false,
		Parent = cardBody,
	}, "Lagoon", shareSide)
	shareButton.Activated:Connect(function()
		if SocialController.ShareCapture(shareContext) then
			shareButton.Visible = false
		end
	end)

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
	snapLabel.TextColor3 = C.Coral -- a lost fish is the one loss on this screen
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
	perfectLabel.TextColor3 = C.Sun -- earned reward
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
	perfectCombo.TextColor3 = C.Foam
	perfectCombo.ZIndex = 8

	-- Blocked-cast fix-it prompt: bottom-centre (where the line status sits), so it
	-- stays clear of the thumbstick and jump corners on phones.
	castHelp = Kit.Frame({
		Name = "CastHelp",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -bottom),
		Size = UDim2.fromOffset(if compact then 332 else 400, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Abyss,
		BackgroundTransparency = 0.04,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Kit.Corner(castHelp, T.Radius.M)
	Kit.Stroke(castHelp, C.Coral, 2) -- a refused cast is an alert
	Kit.Padding(castHelp, T.Space.M, 10)
	local helpLayout = Kit.List(castHelp, Enum.FillDirection.Vertical, T.Space.S)
	helpLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	castHelpScale = Instance.new("UIScale")
	castHelpScale.Parent = castHelp

	castHelpText = Kit.Label({
		Name = "Message",
		Text = "",
		-- Caption on phones: 14 drew 10 pt at the compact scale (studio pass 2).
		TextSize = if compact then T.Text.Caption else 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = C.Foam,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		ZIndex = 7,
		Parent = castHelp,
	})

	castHelpButton = Kit.RoleButton({
		Name = "Fix",
		Text = "",
		Size = UDim2.new(1, 0, 0, Kit.Compact.ButtonHeight),
		LayoutOrder = 2,
		ZIndex = 7,
		Parent = castHelp,
	}, "Kelp")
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
	roleCaption(castHelpCaption, "Kelp")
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
	-- Keep PLACE NOW / POND FULL true while the card is up (a slot bought or freed).
	ClientState.OnState(function()
		if catchUid and not catchAutoSold then
			refreshPlaceButton()
		end
	end)
	-- Death (Reset Character included) and every respawn reset the line. The server ends its
	-- side of the cast on both too, so the client only cleans up locally here.
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				if player.Character == character then
					local busy = state ~= "Idle"
					ReelController.ResetLine(false, if busy then "Your line was reset." else nil)
				end
			end)
		end
	end
	player.CharacterAdded:Connect(function(character: Model)
		-- Usually already reset by Died; this covers a respawn without a death.
		local wasBusy = state ~= "Idle"
		ReelController.ResetLine(false, if wasBusy then "Your line was reset." else nil)
		table.clear(shownPrompts) -- a respawn moves the player away from every prompt
		watchCharacter(character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("HUD")
	hud:GetAttributeChangedSignal("ActiveTab"):Connect(function()
		if hud:GetAttribute("ActiveTab") then
			dismissCatch()
			hideCastHelp()
		end
	end)
	Net.Event("Bite").OnClientEvent:Connect(function(payload: BitePayload)
		if state == "Waiting" and payload.castId == castId then
			-- Only this client learns the rarity (FireClient), so only its own "!" is tinted.
			FishingVisualController.SetLocalBiteRarity(payload.rarity)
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
		if processed or promptBlocksCast() then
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

	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		shownPrompts[prompt] = nil
	end)
end

return ReelController
