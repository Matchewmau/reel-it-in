--!strict
-- Co-play, referral and notification presentation (improvement plan Phase 2.4 / 2.5).
--
--   * Status pills (top centre, under the weather forecast): the ride-along Luck buff
--     (Player attributes RideAlongLuckPct / RideAlongLuckUntil) and co-op storm-summon
--     progress (CoopAnglers / CoopSummonProgress, Workspace StormSummonReadyAt).
--   * "Social" remote: the Mythic/Colossal ride-along ring, the storm-summon banner,
--     referral banners, the launchData route on join, and the notification opt-in card.
--   * Opt-in card: shown only after the server flags a positive moment AND
--     ExperienceNotificationService:CanPromptOptInAsync() is true (Roblox's 13+, already-
--     opted-in and 30-day checks). "Turn on" opens Roblox's own prompt; nothing is gated.
--
--
-- F1 social hooks (retention build plan, Group A, 2026-12-19). Every Roblox prompt opens on the
-- player's own tap or is asked once per account; nothing here is ever rewarded:
--   * PromptInvite(context?): Roblox's invite prompt with ExperienceInviteOptions ("Come fish at my
--     pond!", launchData rii1:visit:<me>), so a friend who accepts is walked to this pond
--     (NotificationService -> "Route" { destination = "Pond", plot }). Callers: the HUD INVITE
--     button (Group B, PromptInvite("hud")), the Friends leaderboard, the context cards below.
--   * Context invite cards (Social.Invite): 1-2 anglers in a zone while a storm summon is possible,
--     or fishing a running shoal alone. A card with an Invite button; never in the first 5 min,
--     one per 20 min, three a session.
--   * One favorite card per account after the guide and 10 min of play (Social.Favorite).
--   * CanShare / ShareCapture: the catch card's SHARE (Mythic, Secret, Colossal) through
--     CaptureService; a failing capture hides the button for the session (Social.Share).
--   * Every card shown and every Roblox answer is reported through the SocialAction remote
--     (spaced by Social.Actions.RateLimitSeconds, in order) for analytics only.
--
-- This module does not require HUDController at load (toasts look it up lazily), so the HUD and
-- the sidebar can require SocialController for their INVITE button without a require cycle.
--
-- Read-only: every value shown comes from the server; the requests are the opt-in card report
-- (NotifyOptIn), the SocialAction reports and the Teleport a launchData route asks for.

local AvatarEditorService = game:GetService("AvatarEditorService")
local CaptureService = game:GetService("CaptureService")
local ExperienceNotificationService = game:GetService("ExperienceNotificationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Baits = require(Shared.Config.Baits)
local Social = require(Shared.Config.Social)
local Onboarding = require(Shared.Config.Onboarding)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local Kit = require(script.Parent.Parent.UI.Kit)
local Tokens = require(script.Parent.Parent.UI.Tokens)
local SpectacleBanner = require(script.Parent.Parent.UI.SpectacleBanner)
local Modal = require(script.Parent.Parent.UI.Modal) -- the opt-in card waits out open pop-ups
local Effects = require(script.Parent.Parent.Visual.Effects)
local Lod = require(script.Parent.Parent.Visual.Lod)
local LiveEventController = require(script.Parent.LiveEventController)
local ShoalController = require(script.Parent.ShoalController)

-- Lagoon tokens. Pills are info (Kelp for the Luck buff the player has, Lagoon for the co-op
-- storm count); Gold rewards announce in Sun; Coral is never used here (nothing is an alert).
local C = Kit.Color
local T = Kit.Tokens
local player = Players.LocalPlayer

local DISPLAY_ORDER = 9 -- under the HUD (10), so its banner and toasts draw on top
local PILL_TOP = 98 -- design px: below the weather forecast chip (HUD topMargin + 60 .. + 82)
local PILL_WIDTH = 270
local PILL_WIDTH_COMPACT = 236
local PILL_HEIGHT = 24
local REFRESH_SECONDS = 0.25
local RING_SECONDS = 3.2
local ROUTE_DELAY = 2.5 -- seconds after the character spawns before a launchData trip
local OPT_IN_MAX_WAIT = 30 -- seconds the card waits for the line to come in
local STORM_COLOR = C.Lagoon
local RIDE_COLOR = C.Kelp
local PILL_GAP = 4 -- design px between the live-event / shoal chip and the pills under it
local CONTEXT_CHECK_SECONDS = 2
local FAVORITE_CHECK_SECONDS = 5
local CARD_TOP_SHARE = 0.3 -- context cards: top of the card at 30% of the screen height
local REPORT_SPACING = 0.05 -- seconds of slack on top of Social.Actions.RateLimitSeconds

type Report = { kind: string, result: string, context: string? }
type CardSpec = {
	name: string,
	title: string,
	body: string,
	primaryText: string,
	primaryRole: Tokens.Role,
	secondaryText: string,
	seconds: number,
	topShare: number?, -- nil = centred on screen
	onPrimary: () -> (),
	onSecondary: () -> (), -- also the timeout
}

local SocialController = {}

local gui: ScreenGui
local pillHolder: Frame
local ridePill: TextLabel
local coopPill: TextLabel
local activeCard: Frame? = nil -- the one card on screen (opt-in, favorite or invite)
local fxFolder: Folder? = nil

local sessionStart = os.clock()
local reportQueue: { Report } = {}
local reporting = false
local inviteContext = "hud" -- where the open invite prompt came from (for InviteClosed)
local inviteUnavailable = false -- CanSendGameInviteAsync said no: no more context cards this session
local contextShown = 0
local lastContextAt = -math.huge
local aloneInShoalSince: number? = nil
local favoriteAsked = false -- this session (the snapshot confirms it across sessions)
local sharesThisSession = 0
local captureUnavailable = false
local sharing = false

-- Helpers ---------------------------------------------------------------------------------

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function rarityColor(rarity: any): Color3
	if type(rarity) == "string" then
		for _, tier: Types.Rarity in Rarities.Order do
			if tier == rarity then
				return Kit.RarityColor(tier)
			end
		end
	end
	return C.Brass
end

-- Kit.Pill sizes itself to its text, so a long co-op line never truncates; the holder centres it.
local function makePill(name: string, color: Color3, order: number): TextLabel
	local pill = Kit.Pill({
		Name = name,
		Text = "",
		TextSize = T.Text.Caption,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		LayoutOrder = order,
		Visible = false,
		Parent = pillHolder,
	}, color)
	Kit.TextStroke(pill, C.Ink, 1.2)
	return pill
end

local function getFxFolder(): Folder
	local folder = fxFolder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "SocialFx"
	created.Parent = Workspace
	fxFolder = created
	return created
end

-- Streaming: a far catcher's character may be streamed out; Lod.CharacterRoot returns nil
-- then, so no ring is drawn at a stale position.
local function rootOf(target: Player?): BasePart?
	return if target then Lod.CharacterRoot(target) else nil
end

-- HUD toast, looked up at call time (no load-time require of HUDController; see the header).
local function toast(text: string, kind: string)
	local module = script.Parent:FindFirstChild("HUDController")
	if not module or not module:IsA("ModuleScript") then
		return
	end
	local ok, hud = pcall(require, module)
	if ok and type(hud) == "table" and type(hud.Toast) == "function" then
		hud.Toast(text, kind)
	end
end

-- `context` as the SocialAction remote accepts it ([%w_], Social.Actions.MaxContextLength).
local function cleanContext(context: string?): string
	local raw = if type(context) == "string" then context else "hud"
	local cleaned = string.sub((string.gsub(raw, "[^%w_]", "")), 1, Social.Actions.MaxContextLength)
	return if cleaned == "" then "hud" else cleaned
end

-- Reports go out one at a time, in order, spaced by the remote's rate limit, so a card's "Shown"
-- and the tap that follows it are never refused as "Slow down!".
local function report(kind: string, result: string, context: string?)
	table.insert(reportQueue, { kind = kind, result = result, context = context })
	if reporting then
		return
	end
	reporting = true
	task.spawn(function()
		while #reportQueue > 0 do
			local item = table.remove(reportQueue, 1) :: Report
			Net.Invoke("SocialAction", item.kind, item.result, item.context)
			task.wait(Social.Actions.RateLimitSeconds + REPORT_SPACING)
		end
		reporting = false
	end)
end

local function isFishing(): boolean
	local state = player:GetAttribute("FishingState")
	return type(state) == "string" and state ~= "Idle"
end

-- Status pills ----------------------------------------------------------------------------

local function refreshPills()
	-- Ride-along Luck
	local ridePct = player:GetAttribute("RideAlongLuckPct")
	local rideUntil = player:GetAttribute("RideAlongLuckUntil")
	local rideLeft = if type(rideUntil) == "number" then rideUntil - serverNow() else 0
	if type(ridePct) == "number" and rideLeft > 0 then
		ridePill.Text = `RIDE-ALONG +{ridePct}% LUCK  {Format.Duration(math.ceil(rideLeft))}`
		ridePill.Visible = true
	else
		ridePill.Visible = false
	end

	-- Co-op storm summon (only once there is company in the zone)
	local anglers = player:GetAttribute("CoopAnglers")
	local progress = player:GetAttribute("CoopSummonProgress")
	local cfg = Social.StormSummon
	local text: string? = nil
	if type(anglers) == "number" and anglers >= 2 then
		local readyAt = Workspace:GetAttribute("StormSummonReadyAt")
		local cooldown = if type(readyAt) == "number" then readyAt - serverNow() else 0
		local storming = Workspace:GetAttribute("Weather") == Social.GetSummonWeather()
		if storming then
			text = nil
		elseif type(progress) == "number" then
			text = `SUMMONING A STORM {math.floor(progress * 100 + 0.5)}%  ({anglers} anglers)`
		elseif cooldown > 0 and anglers >= cfg.MinAnglers then
			text = `Storm summon recharging {Format.Duration(math.ceil(cooldown))}`
		elseif anglers < cfg.MinAnglers then
			local missing = cfg.MinAnglers - anglers
			text = `CO-OP {anglers}/{cfg.MinAnglers} anglers: {missing} more here calls a Storm`
		end
	end
	coopPill.Text = text or ""
	coopPill.Visible = text ~= nil
	pillHolder.Visible = ridePill.Visible or coopPill.Visible
	-- Under the live-event / shoal chip while it shows, so the two never overlap.
	local chipBottom = LiveEventController.ChipBottom()
	local top = if chipBottom then math.max(PILL_TOP, chipBottom + PILL_GAP) else PILL_TOP
	if pillHolder.Position.Y.Offset ~= top then
		pillHolder.Position = UDim2.new(0.5, 0, 0, top)
	end
end

local function layoutPills()
	local compact = Kit.IsCompact()
	pillHolder.Size = UDim2.fromOffset(if compact then PILL_WIDTH_COMPACT else PILL_WIDTH, PILL_HEIGHT * 2 + 4)
	-- The Caption floor on both layouts (Kit.Pill's default; ~10 px at the 0.72 compact scale).
	ridePill.TextSize = T.Text.Caption
	coopPill.TextSize = T.Text.Caption
end

-- Spectacle: the ride-along ring ----------------------------------------------------------

local function drawRideAlongRing(position: Vector3, radius: number, color: Color3)
	local ring = Instance.new("Part")
	ring.Name = "RideAlongRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.55
	ring.Size = Vector3.new(0.15, 4, 4)
	-- Cylinder axis is X: lay it flat on the ground under the catcher.
	ring.CFrame = CFrame.new(position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = getFxFolder()
	local grow = TweenService:Create(
		ring,
		TweenInfo.new(RING_SECONDS * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.15, radius * 2, radius * 2), Transparency = 0.7 }
	)
	grow:Play()
	task.delay(RING_SECONDS * 0.4, function()
		local fade =
			TweenService:Create(ring, TweenInfo.new(RING_SECONDS * 0.6, Enum.EasingStyle.Sine), { Transparency = 1 })
		fade:Play()
		fade.Completed:Wait()
		ring:Destroy()
	end)
end

local function onSpectacle(data: { [string]: any })
	local catcher = if type(data.userId) == "number" then Players:GetPlayerByUserId(data.userId) else nil
	local root = rootOf(catcher)
	-- Colossal owns the gold display treatment (Brass), a Mythic or Secret keeps its own colour.
	local keepsTier = data.rarity == "Mythic" or data.rarity == "Secret"
	local color = if data.colossal == true and not keepsTier then C.Brass else rarityColor(data.rarity)
	local radius = if type(data.radius) == "number" then data.radius else Social.RideAlong.Radius
	if root and not Lod.LowVfx() then
		drawRideAlongRing(root.Position, radius, color)
		Effects.Burst(root.Position + Vector3.new(0, 2, 0), color, 2.5)
	end
	local riders = data.riders
	if type(riders) == "table" and table.find(riders, player.UserId) and root then
		Effects.Burst(root.Position, RIDE_COLOR, 1.2)
	end
end

-- Banners -----------------------------------------------------------------------------------

local function onStormSummoned(data: { [string]: any })
	local names = if type(data.names) == "table" then data.names else {}
	local who = table.concat(names, ", ")
	local duration = if type(data.duration) == "number" then data.duration else Social.StormSummon.DurationSeconds
	SpectacleBanner.Show(
		"~ STORM SUMMONED ~",
		`{who} fished together: Rare+ and mutation odds up for {Format.Duration(duration)}!`,
		STORM_COLOR,
		5.5
	)
end

local function baitText(data: { [string]: any }): string
	local baitId = data.baitId
	local amount = data.baitAmount
	local def = if type(baitId) == "string" then Baits.Get(baitId) else nil
	if def and type(amount) == "number" then
		return ` + {amount}x {def.name}`
	end
	return ""
end

local function onReferral(data: { [string]: any })
	local name = if type(data.name) == "string" then data.name else "your friend"
	local gold = if type(data.gold) == "number" then Format.Number(data.gold) else "?"
	-- Banners can be switched off in Settings; a reward should still be visible.
	if not ClientSettings.Get().rareBanners and data.role ~= "Welcome" then
		toast(`Friend referral reward: +{gold} Gold{baitText(data)} ({name})`, "good")
		return
	end
	if data.role == "Welcome" then
		-- The invitee's gift comes with their first catch; the inviter's thank-you only once the
		-- invitee has landed ServerGuards.Referral.InviterCreditCatches fish (anti alt-farming).
		local catches = if type(data.inviterCatches) == "number" then data.inviterCatches else nil
		local subtitle = if catches
			then `Land your first catch for a welcome gift. {name} gets a thank-you once you have landed {catches} fish.`
			else "Land your first catch for a welcome gift!"
		SpectacleBanner.Show(`INVITED BY {string.upper(name)}`, subtitle, C.Brass, 5.5)
	elseif data.role == "Invitee" then
		SpectacleBanner.Show("FRIEND REFERRAL REWARD!", `+{gold} Gold{baitText(data)}, thanks to {name}`, C.Sun, 5.5)
	elseif data.role == "Inviter" then
		local catches = if type(data.inviteeCatches) == "number" then data.inviteeCatches else nil
		SpectacleBanner.Show(
			if catches
				then `{string.upper(name)} HAS LANDED {catches} FISH!`
				else `{string.upper(name)} IS HOOKED ON FISHING!`,
			`Thanks for the invite: +{gold} Gold{baitText(data)}`,
			C.Sun,
			5.5
		)
	end
end

-- launchData route -------------------------------------------------------------------------

local function onRoute(data: { [string]: any })
	local destination = data.destination
	if type(destination) ~= "string" or destination == "MyPond" then
		return -- players already arrive at their own pond
	end
	-- F1 invite / shared capture: the host's pond ("Pond", plot), still checked by TravelService.
	local plot = if destination == "Pond" and type(data.plot) == "number" then data.plot else nil
	if destination == "Pond" and not plot then
		return
	end
	task.spawn(function()
		local character = player.Character or player.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(ROUTE_DELAY)
		local response = Net.Invoke("Teleport", destination, plot)
		if response.ok then
			if plot then
				toast(`Welcome! Taking you to {response.name or "your friend's pond"}.`, "good")
			else
				toast(`Welcome back! Taking you to {response.name or destination}.`, "good")
			end
		end
	end)
end

-- Cards ---------------------------------------------------------------------------------------
-- One card at a time (opt-in, favorite, context invite). Each has a primary and a neutral
-- secondary answer; declining is never greyed out. A card that times out calls onSecondary.

local function closeCard(card: Frame)
	if activeCard == card then
		activeCard = nil
	end
	card:Destroy()
end

local function showCard(spec: CardSpec): Frame?
	if activeCard then
		return nil
	end
	local compact = Kit.IsCompact()
	local width = if compact then 340 else 380
	-- Pop-up controls render at 44 pt on the smallest phone (Kit.Compact.TouchFloor, decision D6).
	local buttonHeight = if compact then Kit.Compact.TouchFloor else 38
	local position = if spec.topShare
		then UDim2.fromScale(0.5, spec.topShare)
		else UDim2.new(0.5, 0, 0.5, if compact then 10 else 40)
	local card = Kit.Panel({
		Name = spec.name,
		AnchorPoint = Vector2.new(0.5, if spec.topShare then 0 else 0.5),
		Position = position,
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Abyss,
		Parent = gui,
	})
	Kit.Trim(card, C.Brass)
	-- Content goes in an inner frame: a list layout on the trimmed card itself would stack
	-- Kit.Trim's four corner plates down its left edge.
	local content = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = card,
	})
	Kit.Padding(content, 14, 12)
	Kit.List(content, Enum.FillDirection.Vertical, 8)
	activeCard = card

	local title = Kit.Label({
		Name = "Title",
		Text = spec.title,
		Font = Kit.FontHeavy,
		TextSize = T.Text.Button,
		TextColor3 = C.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = content,
	})
	Kit.TextStroke(title, C.Ink, T.Stroke.Hairline)
	Kit.Label({
		Name = "Body",
		Text = spec.body,
		Font = Kit.FontBody,
		TextSize = T.Text.Body,
		TextColor3 = C.Mist,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = content,
	})

	local row = Kit.Frame({
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, buttonHeight),
		LayoutOrder = 3,
		Parent = content,
	})
	local rowLayout = Kit.List(row, Enum.FillDirection.Horizontal, 10)
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local answered = false
	local function answer(primary: boolean)
		if answered then
			return
		end
		answered = true
		closeCard(card)
		if primary then
			spec.onPrimary()
		else
			spec.onSecondary()
		end
	end

	local accept = Kit.RoleButton({
		Name = "Primary",
		Text = spec.primaryText,
		TextSize = T.Text.Button,
		Size = UDim2.fromOffset(150, buttonHeight),
		LayoutOrder = 1,
		Parent = row,
	}, spec.primaryRole, buttonHeight)
	local decline = Kit.RoleButton({
		Name = "Secondary",
		Text = spec.secondaryText,
		TextSize = T.Text.Button,
		Size = UDim2.fromOffset(150, buttonHeight),
		LayoutOrder = 2,
		Parent = row,
	}, "Lagoon", buttonHeight)
	accept.Activated:Connect(function()
		answer(true)
	end)
	decline.Activated:Connect(function()
		answer(false)
	end)
	task.delay(spec.seconds, function()
		answer(false)
	end)
	return card
end

-- Notification opt-in card --------------------------------------------------------------------

local function canPromptOptIn(): boolean
	local ok, canPrompt = pcall(function(): boolean
		return ExperienceNotificationService:CanPromptOptInAsync()
	end)
	if ok and canPrompt == true then
		return true
	end
	-- Studio cannot show Roblox's prompt; still show the card so its layout can be checked.
	return RunService:IsStudio()
end

local function showOptInCard(reason: string)
	-- "Turn on" is the go action (Kelp); "Not now" is the neutral secondary (Lagoon).
	showCard({
		name = "NotifyOptInCard",
		title = if reason == "OfflineEarnings" then "Your pond kept earning!" else "Nice catch!",
		-- Two lines on a phone (studio pass 2: three lines, 122 characters).
		body = "Get a heads-up when your pond's 2-hour vault is full? One a day at most; turn it off any time.",
		primaryText = "Turn on",
		primaryRole = "Kelp",
		secondaryText = "Not now",
		seconds = Social.Notifications.PromptCardSeconds,
		onPrimary = function()
			task.spawn(Net.Invoke, "NotifyOptIn", "Accepted")
			pcall(function()
				ExperienceNotificationService:PromptOptIn()
			end)
		end,
		onSecondary = function()
			task.spawn(Net.Invoke, "NotifyOptIn", "Declined")
		end,
	})
end

local function onOptInMoment(data: { [string]: any })
	local reason = if type(data.reason) == "string" then data.reason else ""
	local delay = if type(data.delay) == "number" then data.delay else Social.Notifications.PromptDelaySeconds
	task.spawn(function()
		task.wait(delay)
		-- Never interrupt a cast or a reel (wait for the line to come in), and never show over a
		-- pre-roll ad (the server already waited for Presence; this covers a late replication).
		-- Nor under a pop-up (studio pass 2: the card timed out unseen behind the welcome-back card).
		local waited = 0
		while isFishing() or not Onboarding.IsPresent(player) or Modal.IsAnyOpen() do
			if waited >= OPT_IN_MAX_WAIT then
				return
			end
			waited += task.wait(1)
		end
		if activeCard then
			return -- another card is up; the server offers the opt-in again in a later session
		end
		if canPromptOptIn() then
			-- Report first (it starts the persisted cooldown), so the answer that follows
			-- always reaches the server after it.
			Net.Invoke("NotifyOptIn", "Shown")
			showOptInCard(reason)
		end
	end)
end

-- Invites (F1) -------------------------------------------------------------------------------

local function canInvite(): boolean
	local ok, allowed = pcall(function(): boolean
		return SocialService:CanSendGameInviteAsync(player)
	end)
	return ok and allowed == true
end

-- Opens Roblox's invite prompt: "Come fish at my pond!", and a friend who accepts is walked to
-- this player's pond (launchData rii1:visit:<userId>). `context` names the button or card that
-- opened it ("hud", "friends", "storm", "shoal"; [%w_] only) for the SocialAction report.
-- Opens only on a tap; nothing is rewarded. Never yields.
function SocialController.PromptInvite(context: string?)
	local ctx = cleanContext(context)
	task.spawn(function()
		if not Social.Invite.Enabled or not canInvite() then
			inviteUnavailable = true
			report("InvitePrompt", "Unavailable", ctx)
			toast("Invites aren't available right now.", "info")
			return
		end
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = Social.Invite.PromptMessage
		if Social.Invite.InviteMessageId ~= "" then
			options.InviteMessageId = Social.Invite.InviteMessageId
		end
		options.LaunchData = Social.BuildVisitLaunchData(player.UserId)
		inviteContext = ctx
		local ok = pcall(function()
			SocialService:PromptGameInvite(player, options)
		end)
		report("InvitePrompt", if ok then "Opened" else "Unavailable", ctx)
	end)
end

local function onInviteClosed(closer: Instance, recipientIds: { any })
	if closer ~= player then
		return
	end
	report("InviteClosed", if #recipientIds > 0 then "Sent" else "Closed", inviteContext)
end

local function showInviteCard(context: string, title: string, body: string)
	local card = showCard({
		name = "InviteCard",
		title = title,
		body = body,
		primaryText = "Invite",
		primaryRole = "Kelp",
		secondaryText = "Not now",
		seconds = Social.Invite.ContextCardSeconds,
		topShare = CARD_TOP_SHARE,
		onPrimary = function()
			SocialController.PromptInvite(context)
		end,
		onSecondary = function() end,
	})
	if card then
		contextShown += 1
		lastContextAt = os.clock()
		report("InvitePrompt", "Shown", context)
	end
end

-- The co-play moment right now, if any: ("shoal" | "storm", title, body).
local function contextMoment(): (string?, string, string)
	local anglers = player:GetAttribute("CoopAnglers")
	if type(anglers) ~= "number" or not isFishing() then
		aloneInShoalSince = nil
		return nil, "", ""
	end
	local root = Lod.LocalRoot()
	local shoalName = ShoalController.RunningZoneName()
	if anglers == 1 and shoalName and root and ShoalController.IsInRunningZone(root.Position) then
		local since = aloneInShoalSince or os.clock()
		aloneInShoalSince = since
		if os.clock() - since >= Social.Invite.ShoalAloneSeconds then
			return "shoal",
				"A shoal, all to yourself!",
				`Fish {shoalName} with a friend to fill the haul bar with fewer catches each.`
		end
		return nil, "", ""
	end
	aloneInShoalSince = nil
	local summon = Social.StormSummon
	if player:GetAttribute("FishingState") ~= "Waiting" or anglers >= summon.MinAnglers then
		return nil, "", ""
	end
	local readyAt = Workspace:GetAttribute("StormSummonReadyAt")
	local cooling = type(readyAt) == "number" and readyAt > serverNow()
	if cooling or Workspace:GetAttribute("Weather") == Social.GetSummonWeather() then
		return nil, "", ""
	end
	local missing = summon.MinAnglers - anglers
	local here = if anglers == 1 then "1 angler here" else `{anglers} anglers here`
	local more = if missing == 1 then "1 more calls" else `{missing} more call`
	return "storm", `{here}: {more} a Storm`, "Invite a friend to fish this spot with you."
end

local function checkContextCard()
	local cfg = Social.Invite
	if not cfg.Enabled or not cfg.ContextCards or inviteUnavailable or activeCard then
		return
	end
	if contextShown >= cfg.MaxContextCardsPerSession then
		return
	end
	local now = os.clock()
	if now - sessionStart < cfg.ContextMinSessionSeconds or now - lastContextAt < cfg.ContextCooldownSeconds then
		-- Still track how long the player has been alone in a shoal, so the card can follow.
		contextMoment()
		return
	end
	local context, title, body = contextMoment()
	if not context then
		return
	end
	if not canInvite() then
		inviteUnavailable = true -- e.g. invites off for this account: no cards this session
		return
	end
	if not activeCard and isFishing() then
		showInviteCard(context, title, body)
	end
end

-- Favorite ask (F1) ----------------------------------------------------------------------------

local function favoriteResultFor(result: Enum.AvatarPromptResult): string
	if result == Enum.AvatarPromptResult.Success then
		return "Favorited"
	elseif result == Enum.AvatarPromptResult.PermissionDenied then
		return "NotFavorited"
	end
	return "Failed"
end

local function openFavoritePrompt()
	report("FavoriteAsk", "Yes")
	local connection: RBXScriptConnection? = nil
	connection = AvatarEditorService.PromptSetFavoriteCompleted:Connect(function(result: Enum.AvatarPromptResult)
		if connection then
			connection:Disconnect()
			connection = nil
		end
		report("FavoriteResult", favoriteResultFor(result))
	end)
	local ok = pcall(function()
		AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
	end)
	if not ok then
		if connection then
			connection:Disconnect()
			connection = nil
		end
		report("FavoriteResult", "Failed")
	end
end

local function checkFavoriteCard()
	local cfg = Social.Favorite
	if not cfg.Enabled or favoriteAsked or activeCard or isFishing() then
		return
	end
	if os.clock() - sessionStart < cfg.MinPlaySeconds then
		return
	end
	local snapshot = ClientState.Snapshot
	local prompts = if snapshot then snapshot.prompts else nil
	if not prompts or prompts.favoriteAskedAt > 0 or not GoalTracker.GuideComplete(snapshot) then
		return
	end
	local card = showCard({
		name = "FavoriteCard",
		title = "Enjoying Reel It In?",
		body = "Add it to your Favorites to find your pond faster.",
		primaryText = "Favorite",
		primaryRole = "Kelp",
		secondaryText = "Not now",
		seconds = cfg.CardSeconds,
		onPrimary = openFavoritePrompt,
		onSecondary = function()
			report("FavoriteAsk", "NotNow") -- final: the card never comes back on this account
		end,
	})
	if card then
		favoriteAsked = true
	end
end

-- Share a big catch (F1) -----------------------------------------------------------------------

-- True when the catch card should offer SHARE for this catch (Social.Share).
function SocialController.CanShare(rarity: Types.Rarity, colossal: boolean): boolean
	local cfg = Social.Share
	if not cfg.Enabled or captureUnavailable or sharing or sharesThisSession >= cfg.MaxPerSession then
		return false
	end
	if colossal and cfg.OnColossal then
		return true
	end
	if rarity == "Secret" then
		return cfg.OnSecret
	end
	return Rarities.IsAtLeast(rarity, Social.GetShareMinRarity())
end

-- True when a title / Index claim may offer SHARE (Social.Share.OnTitleClaim).
function SocialController.CanShareTitle(): boolean
	local cfg = Social.Share
	return cfg.Enabled
		and cfg.OnTitleClaim
		and not captureUnavailable
		and not sharing
		and sharesThisSession < cfg.MaxPerSession
end

-- Screenshots the screen as it is now (UI included, so the card shows) and opens Roblox's share
-- prompt; a joiner routes to this player's pond. Returns false when nothing was started. A
-- capture that fails (no device support, captures off) hides SHARE for the rest of the session.
function SocialController.ShareCapture(context: string?): boolean
	local cfg = Social.Share
	if not cfg.Enabled or captureUnavailable or sharing or sharesThisSession >= cfg.MaxPerSession then
		return false
	end
	local ctx = cleanContext(context)
	sharing = true
	sharesThisSession += 1
	local function finish(result: string, broken: boolean?)
		sharing = false
		if broken then
			captureUnavailable = true
		end
		report("ShareResult", result, ctx)
	end
	local function onCaptureReady(result: any, capture: any)
		if result ~= Enum.ScreenshotCaptureResult.Success or capture == nil then
			finish("Failed", result == Enum.ScreenshotCaptureResult.NoDeviceSupport)
			return
		end
		local prompted = pcall(function()
			CaptureService:PromptShareCapture(
				Content.fromObject(capture),
				Social.BuildVisitLaunchData(player.UserId),
				function()
					finish("Shared")
				end,
				function()
					finish("Closed")
				end
			)
		end)
		if not prompted then
			finish("Failed", true)
		end
	end
	local started = pcall(function()
		CaptureService:TakeScreenshotCaptureAsync(onCaptureReady, { UICaptureMode = Enum.UICaptureMode.All })
	end)
	if not started then
		finish("Failed", true)
		return false
	end
	return true
end

-- Public --------------------------------------------------------------------------------------

function SocialController.Init()
	gui = Kit.ScreenGui("Social", DISPLAY_ORDER)
	Kit.AutoScale(gui)
	pillHolder = Kit.Frame({
		Name = "SocialPills",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, PILL_TOP),
		Size = UDim2.fromOffset(PILL_WIDTH, PILL_HEIGHT * 2 + 4),
		Visible = false,
		Parent = gui,
	})
	local layout = Kit.List(pillHolder, Enum.FillDirection.Vertical, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ridePill = makePill("RideAlong", RIDE_COLOR, 1)
	coopPill = makePill("CoopStorm", STORM_COLOR, 2)
	layoutPills()
	gui.Parent = player:WaitForChild("PlayerGui")
end

function SocialController.Start()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutPills)
	end
	for _, attribute in { "RideAlongLuckPct", "RideAlongLuckUntil", "CoopAnglers", "CoopSummonProgress" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshPills)
	end
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			refreshPills()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(CONTEXT_CHECK_SECONDS)
			checkContextCard()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(FAVORITE_CHECK_SECONDS)
			checkFavoriteCard()
		end
	end)
	SocialService.GameInvitePromptClosed:Connect(onInviteClosed)

	Net.Event("Social").OnClientEvent:Connect(function(kind: any, data: any)
		if type(kind) ~= "string" then
			return
		end
		local payload: { [string]: any } = if type(data) == "table" then data else {}
		if kind == "Spectacle" then
			onSpectacle(payload)
		elseif kind == "StormSummoned" then
			onStormSummoned(payload)
		elseif kind == "Referral" then
			onReferral(payload)
		elseif kind == "Route" then
			onRoute(payload)
		elseif kind == "OptInMoment" then
			onOptInMoment(payload)
		end
	end)
end

return SocialController
