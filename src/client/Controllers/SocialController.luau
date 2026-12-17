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
-- Read-only: every value shown comes from the server; the only requests are the opt-in
-- card report (NotifyOptIn) and the Teleport a notification route asks for.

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

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local Kit = require(script.Parent.Parent.UI.Kit)
local SpectacleBanner = require(script.Parent.Parent.UI.SpectacleBanner)
local Effects = require(script.Parent.Parent.Visual.Effects)
local Lod = require(script.Parent.Parent.Visual.Lod)
local HUDController = require(script.Parent.HUDController)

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

local SocialController = {}

local gui: ScreenGui
local pillHolder: Frame
local ridePill: TextLabel
local coopPill: TextLabel
local optInCard: Frame? = nil
local fxFolder: Folder? = nil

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
		HUDController.Toast(`Friend referral reward: +{gold} Gold{baitText(data)} ({name})`, "good")
		return
	end
	if data.role == "Welcome" then
		SpectacleBanner.Show(
			`INVITED BY {string.upper(name)}`,
			"Land your first catch and you both get a reward!",
			C.Brass,
			5.5
		)
	elseif data.role == "Invitee" then
		SpectacleBanner.Show("FRIEND REFERRAL REWARD!", `+{gold} Gold{baitText(data)}, thanks to {name}`, C.Sun, 5.5)
	elseif data.role == "Inviter" then
		SpectacleBanner.Show(
			`{string.upper(name)} LANDED THEIR FIRST CATCH!`,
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
	task.spawn(function()
		local character = player.Character or player.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(ROUTE_DELAY)
		local response = Net.Invoke("Teleport", destination)
		if response.ok then
			HUDController.Toast(`Welcome back! Taking you to {response.name or destination}.`, "good")
		end
	end)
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

local function closeCard(card: Frame)
	if optInCard == card then
		optInCard = nil
	end
	card:Destroy()
end

local function showOptInCard(reason: string)
	if optInCard then
		return
	end
	local compact = Kit.IsCompact()
	local width = if compact then 340 else 380
	local card = Kit.Panel({
		Name = "NotifyOptInCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, if compact then 10 else 40),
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
	optInCard = card

	local headline = if reason == "OfflineEarnings" then "Your pond kept earning!" else "Nice catch!"
	local title = Kit.Label({
		Name = "Title",
		Text = headline,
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
		Text = "Want a heads-up when your pond's 2-hour vault is full? At most one notification a day, and you can turn them off any time.",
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
		Size = UDim2.new(1, 0, 0, if compact then Kit.Compact.ButtonHeight else 38),
		LayoutOrder = 3,
		Parent = content,
	})
	local rowLayout = Kit.List(row, Enum.FillDirection.Horizontal, 10)
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local answered = false
	local function answer(action: "Accepted" | "Declined")
		if answered then
			return
		end
		answered = true
		closeCard(card)
		task.spawn(Net.Invoke, "NotifyOptIn", action)
		if action == "Accepted" then
			pcall(function()
				ExperienceNotificationService:PromptOptIn()
			end)
		end
	end

	-- "Turn on" is the go action (Kelp); "Not now" is the neutral secondary (Lagoon), never
	-- greyed out: declining is a first-class answer, not a disabled one.
	local accept = Kit.RoleButton({
		Name = "TurnOn",
		Text = "Turn on",
		TextSize = T.Text.Button,
		Size = UDim2.fromOffset(140, 38),
		LayoutOrder = 1,
		Parent = row,
	}, "Kelp")
	local decline = Kit.RoleButton({
		Name = "NotNow",
		Text = "Not now",
		TextSize = T.Text.Button,
		Size = UDim2.fromOffset(140, 38),
		LayoutOrder = 2,
		Parent = row,
	}, "Lagoon")
	accept.Activated:Connect(function()
		answer("Accepted")
	end)
	decline.Activated:Connect(function()
		answer("Declined")
	end)

	task.delay(Social.Notifications.PromptCardSeconds, function()
		answer("Declined")
	end)
end

local function onOptInMoment(data: { [string]: any })
	local reason = if type(data.reason) == "string" then data.reason else ""
	local delay = if type(data.delay) == "number" then data.delay else Social.Notifications.PromptDelaySeconds
	task.spawn(function()
		task.wait(delay)
		-- Never interrupt a cast or a reel: wait for the line to come in.
		local waited = 0
		while player:GetAttribute("FishingState") ~= nil and player:GetAttribute("FishingState") ~= "Idle" do
			if waited >= OPT_IN_MAX_WAIT then
				return
			end
			waited += task.wait(1)
		end
		if canPromptOptIn() then
			-- Report first (it starts the persisted cooldown), so the answer that follows
			-- always reaches the server after it.
			Net.Invoke("NotifyOptIn", "Shown")
			showOptInCard(reason)
		end
	end)
end

-- Public --------------------------------------------------------------------------------------

-- Opens Roblox's invite prompt (where referral links come from). For a HUD "Invite" button.
function SocialController.PromptInvite()
	task.spawn(function()
		local ok, canInvite = pcall(function(): boolean
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and canInvite then
			pcall(function()
				SocialService:PromptGameInvite(player)
			end)
		end
	end)
end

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
