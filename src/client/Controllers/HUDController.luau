--!strict
-- Exploration HUD: driftwood-and-brass Gold card, weather chip, Kelp [E] CAST CTA,
-- illustrated navigation tray, and management panels.
--
-- Colour follows the lagoon design system (UI/Tokens.luau; reports/Reel It In UI redesign.md,
-- "Give every colour a job"): Sun = Gold earned or spent, Kelp = go, Lagoon = navigation and
-- info, Coral = alerts / cancel / remove, Robux = paid only; panels Abyss on Ink, frames
-- Driftwood with Brass trim.
--
-- Everything shown here comes from ClientState; every button sends a request
-- and waits for the server's answer. Nothing is predicted locally.
--
-- First session and every return (retention plan F2, Config/Onboarding):
--   * the dock grows with the player: a tile shows once server state makes its system useful
--     (Onboarding.DockUnlocked), a tile revealed mid-session wears a static NEW badge (no pulse)
--     until opened, and a tile never hides again once shown; the 1-7 hotkeys follow the shown tiles;
--   * toasts wait for Player.Presence (a phone's pre-roll ad) and then play in order;
--   * the welcome-back card (UI/WelcomeBack) after a long break, and the free welcome rod pull as
--     the finale of Learn the Ropes;
--   * every place name comes from Config/Glossary.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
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
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)
local Biomes = require(Shared.Config.Biomes)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local IndexRewards = require(Shared.Config.IndexRewards)
local Titles = require(Shared.Config.Titles)
local Seasons = require(Shared.Config.Seasons)
local Travel = require(Shared.Config.Travel)
local WeatherConfig = require(Shared.Config.Weather)
local Onboarding = require(Shared.Config.Onboarding)
local Glossary = require(Shared.Config.Glossary)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local DockArt = require(script.Parent.Parent.UI.DockArt)
local GuideModal = require(script.Parent.Parent.UI.GuideModal)
local Kit = require(script.Parent.Parent.UI.Kit)
local ManagementPanel = require(script.Parent.Parent.UI.ManagementPanel)
local OddsModal = require(script.Parent.Parent.UI.OddsModal)
local CatchOdds = require(script.Parent.Parent.UI.CatchOdds)
local SettingsModal = require(script.Parent.Parent.UI.SettingsModal)
local SpectacleBanner = require(script.Parent.Parent.UI.SpectacleBanner)
local TidePage = require(script.Parent.Parent.UI.TidePage)
local StorePage = require(script.Parent.Parent.UI.StorePage)
local PondFullModal = require(script.Parent.Parent.UI.PondFullModal)
local WelcomeBack = require(script.Parent.Parent.UI.WelcomeBack)
local StyleRows = require(script.Parent.Parent.UI.StyleRows)
local Modal = require(script.Parent.Parent.UI.Modal)
local Tokens = require(script.Parent.Parent.UI.Tokens)
local Effects = require(script.Parent.Parent.Visual.Effects)
local FloatingText = require(script.Parent.Parent.Visual.FloatingText)
local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local GachaRevealController = require(script.Parent.GachaRevealController)

type Snapshot = Types.Snapshot
type CreatureInstance = Types.CreatureInstance
type Rarity = Types.Rarity
type MutationId = Types.MutationId
type WeatherId = Types.WeatherId
type Role = Tokens.Role

type RowButton = ManagementPanel.Action
type RowPill = ManagementPanel.Pill
type Row = ManagementPanel.Row
type SortMode = ManagementPanel.SortMode
type FilterMode = ManagementPanel.FilterMode
type DailyView = {
	canClaim: boolean?,
	streak: number?,
	day: number?,
	nextIn: number?,
	nextDay: number?,
	rewardPreview: { { day: number, label: string, title: string? } }?,
}
type MerchantStock = {
	rotationId: number,
	resetsAt: number,
	baitId: string,
	bundle: number,
	originalPrice: number,
	price: number,
	discountPct: number,
	maxBundles: number,
	bought: number,
	remaining: number,
}

local Color = Kit.Color
local TextSize = Tokens.Text
local Radius = Tokens.Radius
local Stroke = Tokens.Stroke
local Space = Tokens.Space
-- Neutral white: the base under a UIGradient (the gradient carries the colour) and
-- white highlight overlays. Not a palette colour.
local WHITE = Color3.new(1, 1, 1)
local player = Players.LocalPlayer
local rng = Random.new()

local HUDController = {}

-- Set by ReelController: called when the cast button is pressed.
HUDController.OnCastPressed = nil :: (() -> ())?

local gui: ScreenGui
local goldLabel: TextLabel
local goldScale: UIScale
local rateLabel: TextLabel
local rateFill: Frame
local weatherLabel: TextLabel
local weatherIcon: TextLabel
local weatherNote: TextLabel
local weatherTimer: TextLabel
local weatherForecast: TextLabel
local weatherInteriorGradient: UIGradient
local weatherLeftWing: Frame
local weatherRightWing: Frame
local weatherSirenGlow: Frame
local weatherPulseTweens: { Tween } = {}
local weatherHolder: Frame
local weatherPanel: Frame
local weatherCenterWidth = 300 -- build() sets the layout's base chip width
local weatherWingWidth = 46
local buffPanel: Frame
local buffLabel: TextLabel
local teleportPanel: Frame
-- Compact only: the destination list opens as a flyout beside the right column (below the
-- header it would run into the CAST button on a phone).
local teleportFlyout: Frame? = nil
local hudScale: UIScale
local menuTopFromBottom = 110 -- design px from the screen bottom to the dock tray's top edge
local refreshTeleportLocks: () -> () = function() end
local layoutTeleportFlyout: () -> () = function() end
-- Coral "!" dots on dock tiles (milestone to claim, backpack full), apart from the count.
local alertDots: { [string]: TextLabel } = {}
local dailyButton: TextButton
local dailyGlow: Frame
local dailyLabel: TextLabel
local dailyLabelStroke: UIStroke
local castButton: TextButton
-- PUT AWAY over the dock while a shown-off fish is carried (one table: near the local limit).
local putAway: { button: TextButton?, busy: boolean } = { button = nil, busy = false }
local castSubLabel: TextLabel
local castSubStroke: UIStroke
-- The equipped-bait tile beside CAST (one table: this module is near Luau's 200-local limit).
type BaitTileView = {
	tile: TextButton,
	stroke: UIStroke,
	iconHolder: Frame,
	empty: TextLabel,
	count: TextLabel,
	shownId: string?, -- bait in the 3D icon ("" = bare hook, nil = not built yet)
}
local baitTileView: BaitTileView? = nil
local toastHolder: Frame
local panel: ManagementPanel.View
local guideModal: GuideModal.Handle
local oddsModal: OddsModal.Handle
local pondFullModal: PondFullModal.Handle? = nil
local settingsModal: SettingsModal.Handle
local menuLabels: { [string]: TextLabel } = {}

local currentTab: string? = nil
-- F2 state in one table (this module is near Luau's 200-local limit).
local onboard = {
	present = false, -- Player.Presence seen Connected (or not supported)
	queued = {} :: { { text: string, kind: string? } }, -- toasts raised before that
	tiles = {} :: { [string]: GuiObject }, -- dock tiles by tab
	shown = {} :: { [string]: boolean }, -- tiles shown this session (never hidden again)
	newBadges = {} :: { [string]: GuiObject }, -- static NEW badge per revealed tile
	baselined = false, -- the first snapshot sets what was already shown (no NEW for those)
	relayoutTray = nil :: (() -> ())?,
	welcome = nil :: WelcomeBack.Handle?,
	welcomeDone = false, -- the card was shown (or is not due) this session
	guideIndex = nil :: number?, -- guide position at the last snapshot
}
local backpackSort: SortMode = "Income"
local backpackFilter: FilterMode = "All"
local backpackSearch = ""
local visibleUnlockedUids: { string } = {}
local bulkSelling = false
local equippingBest = false
local merchantStock: MerchantStock? = nil
local merchantFetching = false
-- Earliest server time a stale Merchant deal may be refetched again (see Const.MERCHANT_REFETCH_GAP).
local merchantNextFetchAt = 0
local buyingMerchant = false
local lastGold: number? = nil
local lastCoinSoundAt = 0
local goldPopTween: Tween? = nil
local rateFillTween: Tween? = nil
local dailyPulseTween: Tween? = nil
local claimingDaily = false
local rightMargin = 20
local rightWidth = 226
local stackGap = 10
local rightStackTopY = 124
local utilityRowFrame: Frame? = nil
-- Luau allows 200 locals per function, and this file's top level had passed it ("Out of local
-- registers"). Tunables and private helpers used in only a few places live in these two
-- tables instead of top-level locals; add new ones here rather than as more top-level locals.
local Const = {}
local Fn = {}

Const.ZONE_PADDING = 6 -- Mirrors FishingService.ZONE_PADDING
Const.BUFF_LINE_HEIGHT = TextSize.Caption + Space.XS -- one buff line at Caption size
-- Index milestone cards list at most this many reward items; the rest are behind WHAT YOU GET
-- (studio pass 2: four-item rewards ran the card to three lines on phones, the capstone has seven).
Const.MILESTONE_REWARD_PARTS = 2

-- Smallest size a fitted label may shrink to: the Caption floor (14 authored, ~10 px at the
-- 0.72 compact scale). Was 9, which put the compact dock labels at ~6.5 px. Layouts that
-- cannot fit at the floor shorten their text or grow their box instead of shrinking.
Const.MIN_FIT_TEXT = TextSize.Caption
-- The CAST title on desktop; Display (40) overflows "[E] CANCEL".
Const.CAST_TITLE_DESKTOP = 36
-- CAST and the equipped-bait tile beside it (a 3D icon over the quantity). Desktop: the tile
-- sits right of CAST. Phones: left of it (CAST is pinned to the right edge above jump).
local CAST_LOADOUT = {
	-- "[E] CANCEL" is 172 px at Const.CAST_TITLE_DESKTOP, so 204 leaves room for its outline and the
	-- rope ends. Was 244; narrowed so CAST + the tile still end left of the dock tray on a 4:3
	-- window (design width ~1205, tray left edge ~306).
	DesktopWidth = 204,
	TileDesktop = Vector2.new(60, 68), -- as tall as CAST
	TileCompact = Vector2.new(52, 52), -- as tall as the compact CAST
	TileGap = 14, -- was 8: CAST and the tile read as one block (owner, 2026-12-15)
	-- Gap between CAST's bottom rim and the rod / bait-warning label under it. Was 6, which the
	-- bottom brass braid (it straddles the rim) all but closed.
	SubLabelGap = 12,
	CountHeight = 18, -- quantity line under the icon (Caption)
	-- ModelPreview zoom for the tile's still icon: ~50 design px is small, and long baits
	-- (Earthworm) framed by their full diagonal filled about a third of it.
	IconZoom = 1.55, -- 1.7 put Phoenix Ember's flame against the top edge
}
-- Desktop width of the tray count badges ("30/30"), widened from 36 so Caption text fits
-- (grows further if the measured sample needs it).
Const.TRAY_BADGE_WIDTH = 48
-- Both layouts (compact was 15: Caption text needs 20); grows with a larger Caption (Tokens).
Const.TRAY_BADGE_HEIGHT = math.max(20, TextSize.Caption + 4)
-- Desktop dock tile width; grows if the longest tile label needs more at Caption.
Const.TRAY_TILE_DESKTOP = 74
-- Phones: the widest a tray tile gets. The tray holds the 7 tabs plus the Settings tile (8), and
-- the tiles narrow (to Const.TRAY_TILE_COMPACT_MIN) until the tray fits between the thumbstick and
-- jump clearances (Kit.Compact); at 52 the tray is 461 design px wide.
Const.TRAY_TILE_COMPACT = 52
-- Phones: the narrowest a tray tile gets (the 34 px tile art plus a little margin). A 568x320 pt
-- phone (789 design px at the 0.72 floor) leaves 409 px between the clearances: 8 tiles at 44.
Const.TRAY_TILE_COMPACT_MIN = 40
-- Teleport destination buttons: Kit.HudRow.CompactHeight on phones, 32 on desktop.
Const.TELEPORT_BUTTON_DESKTOP = 32
Const.CRATE_MULTI = 10 -- Bait Crate multi-open; GachaService accepts 1-10 per request
-- Seconds between Merchant refetches once its deal looks expired. The rotation is the server's
-- (GachaService, its os.time()); the HUD reads Workspace:GetServerTimeNow(), which can still sit
-- a moment before the server's rotation, so an unchanged answer waits this long, never 1 s.
Const.MERCHANT_REFETCH_GAP = 5
Const.TELEPORT_DOT = 12 -- biome swatch on each destination button
Const.LOCK_GLYPH = "🔒"
Const.WEATHER_TIMER_WIDTH = 48 -- "10:00" at Caption size, widened from 42
-- Weather chip text column = chip width - 12 (interior inset) - this (icon 42 + timer + gap).
Const.WEATHER_TEXT_INSET = 42 + Const.WEATHER_TIMER_WIDTH + Space.S
-- Widest the weather chip may grow to fit its note at Caption (base: 300 desktop, 224 phone).
Const.WEATHER_MAX_WIDTH_DESKTOP = 440
Const.WEATHER_MAX_WIDTH_COMPACT = 300
Const.GOLD_POP_SCALE = 1.1

Const.COIN_SOUND_COOLDOWN = 1.2
Const.GOLD_POP_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
Const.RATE_FILL_TWEEN = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Weather chip interior: a bright lagoon sky when clear, sinking through Shoal to Ink as the
-- weather turns, so the chip reads the sky at a glance.
Const.CLEAR_PALETTE = { top = Color.Lagoon, bottom = Color.Lagoon:Lerp(Color.Foam, 0.45) }
local WEATHER_PALETTES: { [WeatherId]: { top: Color3, bottom: Color3 } } = {
	Clear = Const.CLEAR_PALETTE,
	Rain = { top = Color.Shoal, bottom = Color.Deep },
	Storm = { top = Color.Deep, bottom = Color.Ink },
}

local WEATHER_ICONS: { [WeatherId]: string } = {
	Clear = "☀️",
	Rain = "🌧️",
	Storm = "⛈️",
}

-- Handbook (GuideModal) page that explains each panel. The first time a player who has not
-- used that system yet opens it (see Fn.handbookStillNew), a toast points at "?" and the
-- handbook is set to that page. It never opens by itself: popping it over the panel the
-- player just asked for read as a dock button opening the wrong window (2026-12-15).
-- Pages are the Learn the Ropes steps (Quests.Guide order): 1 Catch, 2 Stock your pond,
-- 3 Keep fishing (+ Fish Index), 4 Big earners, 5 Sell, 6 Fish the Abyss (bait per water),
-- 7 Grow your pond (+ the welcome rod pull). F2 moved Baits 3 -> 6, Index 7 -> 3, Shop / Rods 6 -> 7.
local HANDBOOK_PAGE_FOR_TAB: { [string]: number } = {
	Pond = 2,
	Baits = 6,
	Shop = 7,
	Rods = 7,
	Index = 3,
}
local handbookShown: { [number]: boolean } = {}

-- Toasts draw over the management panel (ZIndex 3), which covers the toast spot at the top
-- centre, and stay under the rare-catch banner (30) and pop-ups (45+). At the default 1 every
-- toast raised while a panel was open (a refused purchase, the handbook hint) was hidden.
Const.TOAST_ZINDEX = 20
Const.TOAST_TOP = 146 -- design px: under the weather chip and its forecast line
Const.PANEL_DOCK_GAP = 4 -- design px between a phone panel's bottom and the dock's top
Const.PANEL_COMPACT_HEIGHT = 0.92 -- share of the screen a phone panel may use above the dock
Const.TOAST_WIDTH_COMPACT = 330 -- design px (420 overlapped the guide card on an iPhone 7)
Const.TOAST_PANEL_INSET = 4 -- design px above an open panel's bottom edge (over its footer hint)

-- Travel destinations are navigation, so every button is Lagoon; the place is named by a small
-- swatch on the left (the waters use their Config/Biomes colour, matching the biome pills;
-- the hub is driftwood like its signs, your pond Foam). Was a full button face per
-- destination, which borrowed Sun (pond brass), Epic (Abyss violet) and Coral (Ember Grotto).
local TRAVEL_DOTS: { [string]: Color3 } = {
	MyPond = Color.Foam,
	Hub = Color.Driftwood,
	Freshwater = Biomes.Get("Freshwater").color,
	Saltwater = Biomes.Get("Saltwater").color,
	Thermal = Biomes.Get("Thermal").color,
}

-- Is a Travel destination open at the player's Tide level (Prestige.BiomeUnlocks)? Display
-- only: the server enforces the gate and refuses with its own message.
local function travelUnlocked(destinationId: string): boolean
	local tide = player:GetAttribute("TideLevel")
	return Prestige.IsBiomeUnlocked(if type(tide) == "number" then tide else 0, destinationId)
end

-- Dynamic single-line text: shrinks to fit its box, never past `maxSize` nor under the
-- Caption floor. Callers size the box so their longest text fits at the floor.
function Fn.fitToBox(label: TextLabel, maxSize: number)
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.None
	label.TextScaled = true
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = maxSize
	constraint.MinTextSize = math.min(Const.MIN_FIT_TEXT, maxSize)
	constraint.Parent = label
end

-- Width of `text` on one line at `size` in `font` (design pixels).
local function textWidth(text: string, size: number, font: Enum.Font): number
	return TextService:GetTextSize(text, size, font, Vector2.new(math.huge, math.huge)).X
end

-- Toasts ------------------------------------------------------------------------------

-- Toast rim by kind: good = Kelp, bad = Coral (alerts), anything else (info) = Lagoon.
function Fn.toastRim(kind: string?): Color3
	if kind == "good" then
		return Color.Kelp
	elseif kind == "bad" then
		return Color.Coral
	end
	return Color.Lagoon
end

-- The welcome-back card is due this session (it carries the offline payout itself).
-- (Fields of `onboard`, not locals: this module is near Luau's 200-local limit.)
function onboard.welcomeBackDue(): boolean
	local away = player:GetAttribute(Onboarding.Attributes.AwaySeconds)
	return not onboard.welcomeDone and type(away) == "number" and away >= Onboarding.WelcomeBack.MinAwaySeconds
end

function HUDController.Toast(text: string, kind: string?)
	if not toastHolder then
		return
	end
	-- PondService's offline toast is replaced by the welcome-back card when that card is due.
	local prefix = Onboarding.WelcomeBack.OfflineToastPrefix
	if string.sub(text, 1, #prefix) == prefix and onboard.welcomeBackDue() then
		return
	end
	-- Not before the player can read it: a pre-roll ad may still be playing (Player.Presence).
	if not onboard.present then
		onboard.present = Onboarding.IsPresent(player)
		if not onboard.present then
			if #onboard.queued < 8 then
				table.insert(onboard.queued, { text = text, kind = kind })
			end
			return
		end
	end
	Fn.placeToasts()
	local toast = Kit.Label({
		Text = text,
		Font = Kit.Font,
		TextSize = TextSize.Body,
		TextColor3 = Color.Foam,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = Color.Abyss,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = toastHolder,
	})
	Kit.Corner(toast, Radius.S)
	local outline = Kit.Stroke(toast, Fn.toastRim(kind), Stroke.Rim)
	Kit.Padding(toast, Space.M, Space.S)

	task.delay(3.5, function()
		local fade = TweenInfo.new(0.4)
		-- Fade the outline with the text and fill; otherwise an empty outlined box lingers.
		TweenService:Create(outline, fade, { Transparency = 1 }):Play()
		local tween = TweenService:Create(toast, fade, { TextTransparency = 1, BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		toast:Destroy()
	end)
end

-- Toasts sit under the weather chip, which is exactly where an open panel's sign is: with a
-- panel up they move to the panel's footer strip (a one-line hint) instead of covering its
-- title and first row (sweep 2026-12-19: "New here? Tap ?..." sat on the Shop sign).
function Fn.placeToasts()
	local layout = toastHolder:FindFirstChildOfClass("UIListLayout")
	local root = if panel then panel.root else nil
	if currentTab and root and root.Visible and root.AbsoluteSize.Y > 0 then
		local scale = if hudScale and hudScale.Scale > 0 then hudScale.Scale else 1
		local bottom = (root.AbsolutePosition.Y + root.AbsoluteSize.Y) / scale
		local centreX = (root.AbsolutePosition.X + root.AbsoluteSize.X / 2) / scale
		toastHolder.AnchorPoint = Vector2.new(0.5, 1)
		toastHolder.Position = UDim2.fromOffset(centreX, bottom - Const.TOAST_PANEL_INSET)
		if layout then
			layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
		end
	else
		toastHolder.AnchorPoint = Vector2.new(0.5, 0)
		toastHolder.Position = UDim2.new(0.5, 0, 0, Const.TOAST_TOP)
		if layout then
			layout.VerticalAlignment = Enum.VerticalAlignment.Top
		end
	end
end

function Fn.announce(text: string, rarity: string?, userId: number?)
	local info: Rarities.RarityInfo? = nil
	if type(rarity) == "string" then
		for _, r: Types.Rarity in Rarities.Order do
			if r == rarity then
				info = Rarities.Get(r)
				break
			end
		end
	end
	local rarityColor = if info then info.color else Color.Brass
	local title = if info then `★ {string.upper(info.id)} CATCH! ★` else "★ RARE DISCOVERY! ★"
	SpectacleBanner.Show(title, text, rarityColor, 4.4)
	AudioController.Play("CatchEpic", nil, 0.45)

	if type(userId) == "number" then
		local catcher = Players:GetPlayerByUserId(userId)
		local character = if catcher then catcher.Character else nil
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			Effects.Skybeam(hrp.Position, rarityColor, 4.0, 1.15)
		end
	end
end

-- Requests ----------------------------------------------------------------------------

-- Sends a request off the UI thread; shows the server's error as a toast.
local function request(name: string, onSuccess: ((response: { [string]: any }) -> ())?, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local response = Net.Invoke(name, table.unpack(args, 1, args.n))
		if not response.ok then
			HUDController.Toast(tostring(response.error or "That didn't work."), "bad")
		elseif onSuccess then
			onSuccess(response)
		end
	end)
end

-- Text helpers ------------------------------------------------------------------------

-- A creature's name, rarity colour, rarity, and its tag pill text. Stacking (2026-12-18): the
-- name carries every mutation as a prefix ("Golden Albino Spotted Koi") and the panel draws one
-- mutation icon each, so the tag is the Colossal mark and, for a stack, the combined value
-- ("Colossal · x3.75"); nil for a plain fish. The rarity goes in the row's `rarity` field (the
-- panel draws its own rarity pill), so one pill never mixes rarity and mutation.
-- The species' display name, nil for an unknown id.
function Fn.speciesName(speciesId: string): string?
	local species = Creatures.Get(speciesId)
	return if species then species.name else nil
end

function Fn.creatureTitle(creature: CreatureInstance): (string, Color3, Rarity?, string?)
	local species = Creatures.Get(creature.speciesId)
	if not species then
		return "Unknown", Color.Foam, nil, nil
	end
	local mutations = Mutations.ListOf(creature)
	local tags: { string } = {}
	if creature.colossal then
		table.insert(tags, "Colossal")
	end
	if #mutations > 1 then
		table.insert(tags, `x{Format.Multiplier(Mutations.CombinedMultiplier(mutations))}`)
	end
	local rarity: Rarity = species.rarity
	local rarityInfo = Rarities.Get(rarity)
	return Mutations.WithPrefix(mutations, species.name),
		rarityInfo.color,
		rarity,
		if #tags > 0 then table.concat(tags, " · ") else nil
end

-- "1.14M Gold" on buttons and labels: a bare "1.14Mg" reads as megagrams.
local function goldText(amount: number): string
	return `{Format.Number(amount)} Gold`
end

-- Round prices on narrow buttons: "225.00M Gold" -> "225M Gold" (the shrine and crate rows).
local function shortGoldText(amount: number): string
	return `{(string.gsub(Format.Number(amount), "%.00(%a)$", "%1"))} Gold`
end

function Fn.slottedUids(snapshot: Snapshot): { [string]: string }
	local map: { [string]: string } = {}
	for slotKey, uid in snapshot.pond do
		map[uid] = slotKey
	end
	return map
end

function Fn.backpackCount(snapshot: Snapshot): number
	local total = 0
	for _ in snapshot.creatures do
		total += 1
	end
	local slotted = 0
	for _ in snapshot.pond do
		slotted += 1
	end
	return total - slotted
end

function Fn.firstEmptySlot(snapshot: Snapshot): number?
	for slot = 1, snapshot.maxSlots do
		if not snapshot.pond[tostring(slot)] then
			return slot
		end
	end
	return nil
end

function Fn.equipBestPond()
	if equippingBest then
		return
	end
	equippingBest = true
	task.spawn(function()
		local response = Net.Invoke("EquipBestPond")
		equippingBest = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Couldn't equip best fish right now."), "bad")
			return
		end
		AudioController.Play("QuestComplete")
		local equippedCount = if type(response.equipped) == "number"
			then response.equipped
			elseif type(response.count) == "number" then response.count
			elseif type(response.placed) == "number" then response.placed
			else nil
		local totalRate = if type(response.incomeTotal) == "number"
			then response.incomeTotal
			elseif type(response.goldPerSec) == "number" then response.goldPerSec
			elseif type(response.totalIncome) == "number" then response.totalIncome
			else nil
		if equippedCount and totalRate then
			HUDController.Toast(`Equipped best {equippedCount} fish ({Format.Rate(totalRate)})!`, "good")
		elseif equippedCount then
			HUDController.Toast(`Equipped best {equippedCount} fish!`, "good")
		elseif type(response.message) == "string" and response.message ~= "" then
			HUDController.Toast(response.message, "good")
		else
			HUDController.Toast("Equipped your best fish into My Pond!", "good")
		end
	end)
end

-- Forward declaration for tabs that trigger live refreshes (Merchant stock, Sort/Filter).
local refreshPanel: () -> ()

function Fn.fetchMerchantStock()
	if merchantFetching then
		return
	end
	merchantFetching = true
	task.spawn(function()
		local response = Net.Invoke("GetMerchantStock")
		merchantFetching = false
		if response.ok and type(response.baitId) == "string" then
			merchantStock = {
				rotationId = if type(response.rotationId) == "number" then response.rotationId else 0,
				resetsAt = if type(response.resetsAt) == "number"
					then response.resetsAt
					else Workspace:GetServerTimeNow() + Baits.Merchant.RotationSeconds,
				baitId = response.baitId,
				bundle = if type(response.bundle) == "number" then response.bundle else 1,
				originalPrice = if type(response.originalPrice) == "number" then response.originalPrice else 0,
				price = if type(response.price) == "number" then response.price else 0,
				discountPct = if type(response.discountPct) == "number" then response.discountPct else 20,
				maxBundles = if type(response.maxBundles) == "number" then response.maxBundles else 3,
				bought = if type(response.bought) == "number" then response.bought else 0,
				remaining = if type(response.remaining) == "number" then response.remaining else 0,
			}
			if currentTab == "Baits" and refreshPanel then
				refreshPanel()
			end
		end
	end)
end

function Fn.isCreatureLocked(creature: CreatureInstance): boolean
	return (creature :: any).locked == true
end

function Fn.matchesBackpackFilter(creature: CreatureInstance, filterMode: FilterMode): boolean
	if filterMode == "All" then
		return true
	end
	if filterMode == "Mutated" then
		return #Mutations.ListOf(creature) > 0
	end
	local species = Creatures.Get(creature.speciesId)
	if not species then
		return false
	end
	local filterBiome: Types.Biome? = Biomes.FromValue(filterMode)
	if filterBiome then
		return species.biome == filterBiome
	elseif filterMode == "EpicPlus" then
		return Rarities.IsAtLeast(species.rarity, "Epic")
	end
	return true
end

function Fn.matchesBackpackSearch(creature: CreatureInstance, query: string): boolean
	local trimmed = string.match(query, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return true
	end
	local needle = string.lower(trimmed)
	local species = Creatures.Get(creature.speciesId)
	if species then
		if string.find(string.lower(species.name), needle, 1, true) then
			return true
		end
		if string.find(string.lower(species.rarity), needle, 1, true) then
			return true
		end
		if string.find(string.lower(species.biome), needle, 1, true) then
			return true
		end
	end
	for _, id: MutationId in Mutations.ListOf(creature) do
		if string.find(string.lower(Mutations.Get(id).name), needle, 1, true) then
			return true
		end
	end
	if creature.colossal and string.find("colossal", needle, 1, true) then
		return true
	end
	if Fn.isCreatureLocked(creature) and string.find("locked", needle, 1, true) then
		return true
	end
	return false
end

function Fn.sortKeyForCreature(creature: CreatureInstance, sortMode: SortMode): number
	if sortMode == "Sell" then
		return PondConfig.SellValue(creature)
	elseif sortMode == "Weight" then
		return creature.weight
	elseif sortMode == "Rarity" then
		local species = Creatures.Get(creature.speciesId)
		return if species then Rarities.Get(species.rarity).order else 0
	elseif sortMode == "Mutation" then
		return Mutations.CombinedMultiplier(Mutations.ListOf(creature))
	end
	return Creatures.BaseIncome(creature)
end

function Fn.bulkSellUnlocked()
	if bulkSelling or #visibleUnlockedUids == 0 then
		return
	end
	local uids = table.clone(visibleUnlockedUids)
	bulkSelling = true
	task.spawn(function()
		local response = Net.Invoke("SellBulk", uids)
		bulkSelling = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Couldn't bulk sell fish right now."), "bad")
			return
		end
		AudioController.Play("SellCoins")
		local soldCount = if type(response.sold) == "number"
			then response.sold
			elseif type(response.count) == "number" then response.count
			else #uids
		local earnedGold = if type(response.gold) == "number" then response.gold else 0
		HUDController.Toast(`Sold {soldCount} fish for {Format.Number(earnedGold)} Gold!`, "good")
	end)
end

-- Panel tabs --------------------------------------------------------------------------

function Fn.backpackRows(snapshot: Snapshot): ({ Row }, string)
	local slotted = Fn.slottedUids(snapshot)

	-- Compute Pond comparison baseline (open slot count + lowest earning slotted fish)
	local emptySlotCount = 0
	local lowestPondIncome: number? = nil
	for slot = 1, snapshot.maxSlots do
		local pondUid = snapshot.pond[tostring(slot)]
		local pondCreature = if pondUid then snapshot.creatures[pondUid] else nil
		if pondCreature then
			local inc = Creatures.BaseIncome(pondCreature)
			if lowestPondIncome == nil or inc < lowestPondIncome then
				lowestPondIncome = inc
			end
		else
			emptySlotCount += 1
		end
	end

	local unslottedTotal = 0
	local list: { CreatureInstance } = {}
	for uid, creature in snapshot.creatures do
		if not slotted[uid] then
			unslottedTotal += 1
			if
				Fn.matchesBackpackFilter(creature, backpackFilter)
				and Fn.matchesBackpackSearch(creature, backpackSearch)
			then
				table.insert(list, creature)
			end
		end
	end
	ManagementPanel.SetBackpackFilterState(panel, backpackSort, backpackFilter, unslottedTotal)

	table.sort(list, function(a: CreatureInstance, b: CreatureInstance): boolean
		local ka = Fn.sortKeyForCreature(a, backpackSort)
		local kb = Fn.sortKeyForCreature(b, backpackSort)
		if ka ~= kb then
			return ka > kb
		end
		local ia, ib = Creatures.BaseIncome(a), Creatures.BaseIncome(b)
		if ia ~= ib then
			return ia > ib
		end
		return a.uid < b.uid
	end)

	local nextUnlockedUids: { string } = {}
	local visibleUnlockedGold = 0
	local visibleLockedCount = 0
	local rows: { Row } = {}
	for _, creature in list do
		local title, color, rarity: Rarity?, quality = Fn.creatureTitle(creature)
		local uid = creature.uid
		-- Phase 3.1 Appraiser's Favour, then the live Gold event (as the server pays it).
		local rawSellValue = Prestige.SellValue(snapshot.prestige, creature)
		local sellValue = ClientState.ScaleGold(rawSellValue)
		local fishIncome = Creatures.BaseIncome(creature)
		local holding = player:GetAttribute("HeldUid") == uid
		local locked = Fn.isCreatureLocked(creature)
		-- Tidekeeper's Exchange Keepsake Tank trophy: locked for good, no pond, no sale.
		local keepsake = (creature :: any).keepsake == true
		if locked then
			visibleLockedCount += 1
		else
			table.insert(nextUnlockedUids, uid)
			visibleUnlockedGold += rawSellValue -- the bulk sell scales its sum once
		end

		local contextNote: string? = nil
		local contextColor: Color3? = nil
		if emptySlotCount > 0 then
			if locked then
				contextNote = `LOCKED · ▲ Open Pond Slot ({Format.Rate(fishIncome)})`
				contextColor = Color.Brass
			else
				contextNote = `▲ Open Pond Slot ({Format.Rate(fishIncome)})`
				contextColor = Color.Kelp
			end
		elseif lowestPondIncome ~= nil and fishIncome > lowestPondIncome then
			local delta = fishIncome - lowestPondIncome
			if locked then
				contextNote = `LOCKED · ▲ {Format.Rate(delta)} Pond Upgrade!`
				contextColor = Color.Brass
			else
				contextNote = `▲ {Format.Rate(delta)} Pond Upgrade!`
				contextColor = Color.Kelp
			end
		elseif locked then
			contextNote = "LOCKED - Protected from Bulk Sell"
			contextColor = Color.Brass
		end
		if keepsake then
			contextNote = "KEEPSAKE - a trophy from a past tide (show it off)"
			contextColor = Color.Brass
		end

		table.insert(rows, {
			uid = uid,
			tag = Format.Weight(creature.weight),
			badge = if holding then "HELD" elseif creature.colossal then "★" else nil,
			locked = locked,
			contextNote = contextNote,
			contextColor = contextColor,
			title = title,
			-- The species alone when the mutation prefix does not fit the featured card.
			shortTitle = if #Mutations.ListOf(creature) > 0 then Fn.speciesName(creature.speciesId) else nil,
			quality = quality,
			rarity = rarity,
			color = color,
			subtitle = `{Format.Weight(creature.weight)} · {Format.Rate(fishIncome)}`,
			preview = {
				kind = "Creature",
				id = creature.speciesId,
				mutation = creature.mutation,
				mutations = Mutations.ListOf(creature),
			},
			buttons = if keepsake
				then {
					{
						text = if holding then "Put Away" else "Show Off",
						icon = if holding then "PutAway" else "ShowOff",
						color = Color.Lagoon,
						onClick = function()
							if holding then
								request("Hold", nil, false)
							else
								request("Hold", function()
									HUDController.ClosePanel()
								end, uid)
							end
						end,
					},
					{
						text = "Keepsake",
						icon = "Lock",
						color = Color.Disabled,
						disabled = true,
						onClick = function() end,
					},
				}
				else {
					{
						text = "Place",
						icon = "Place",
						color = Color.Kelp,
						onClick = function()
							task.spawn(HUDController.PlaceCreature, uid)
						end,
					},
					{
						text = if locked then "Unlock" else "Lock",
						icon = if locked then "Unlock" else "Lock",
						color = Color.Lagoon,
						onClick = function()
							request("ToggleLock", nil, uid)
						end,
					},
					{
						-- Carry it in your hands so other players can see it at full size.
						text = if holding then "Put Away" else "Show Off",
						icon = if holding then "PutAway" else "ShowOff",
						color = Color.Lagoon,
						onClick = function()
							if holding then
								request("Hold", nil, false)
							else
								request("Hold", function()
									HUDController.ClosePanel()
								end, uid)
							end
						end,
					},
					{
						-- Compact figure: "Sell 289,630 Gold" clipped to "Sell..." on both layouts.
						text = if locked then "Locked" else `Sell {Format.Compact(sellValue)}`,
						icon = if locked then "Lock" else "Sell",
						color = if locked then Color.Disabled else Color.Sun,
						disabled = locked,
						onClick = function()
							if locked then
								return
							end
							request("SellCreature", function(response: { [string]: any })
								AudioController.Play("SellCoins")
								HUDController.Toast(`Sold for {Format.Number(response.gold)} Gold.`, "good")
							end, uid)
						end,
					},
				},
		})
	end

	visibleUnlockedUids = nextUnlockedUids
	local unlockedValText = goldText(ClientState.ScaleGold(visibleUnlockedGold))
	local summaryText = if #list == unslottedTotal
		then `{unslottedTotal} fish · {visibleLockedCount} Locked · {unlockedValText}`
		else `Showing {#list} of {unslottedTotal} · {visibleLockedCount} Locked · {unlockedValText}`
	ManagementPanel.SetBackpackSummary(panel, {
		shownCount = #list,
		totalCount = unslottedTotal,
		capacity = snapshot.backpackCap,
		lockedCount = visibleLockedCount,
		unlockedCount = #nextUnlockedUids,
		unlockedValueText = unlockedValText,
		summaryText = summaryText,
	})

	local footerPrefix = if #list == unslottedTotal
		then `{unslottedTotal}/{snapshot.backpackCap} fish`
		else `Showing {#list} of {unslottedTotal} fish`
	return rows, `{footerPrefix} · Fish Appraiser pays {PondConfig.SellSeconds}s of income`
end

function Fn.rodRows(snapshot: Snapshot): ({ Row }, string)
	local owned: { Rods.RodDef } = {}
	for rodId in snapshot.rods do
		local def = Rods.Get(rodId)
		if def then
			table.insert(owned, def)
		end
	end
	table.sort(owned, function(a: Rods.RodDef, b: Rods.RodDef): boolean
		return Rarities.Get(a.rarity).order > Rarities.Get(b.rarity).order
	end)

	local rows: { Row } = {}
	for _, def in owned do
		local state = snapshot.rods[def.id]
		local stats = Rods.GetStats(def.id, state.stars)
		local rarityInfo = Rarities.Get(def.rarity)
		local maxed = state.stars >= Rods.Stars.Max
		local needed = if maxed then 1 else (Rods.Stars.ShardsToNext[state.stars] or 1)
		local fuseCost = Rods.FuseCost(def, state.stars)
		local barText: string = if stats.barSizeBonus > 0
			then string.format(" · +%d%% Catch Bar", math.floor(stats.barSizeBonus * 100 + 0.5))
			else ""
		-- Tier-pass stats (Rods.Defs): shown only when the rod has them.
		if stats.resilience > 0 then
			barText ..= string.format(" · %d%% less line slip", math.floor(stats.resilience * 100 + 0.5))
		end
		if stats.colossalBonus > 0 then
			barText ..= string.format(" · +%d%% Colossal", math.floor(stats.colossalBonus * 100 + 0.5))
		end
		local starBonusPct = math.floor((state.stars - 1) * Rods.Stars.LuckPerStar * 100 + 0.5)
		local starBoostNote = if starBonusPct > 0 then ` (+{starBonusPct}% ★ boost)` else ""
		local equipped = snapshot.equippedRod == def.id
		local rodId = def.id
		local rodName = def.name

		local pills: { RowPill } = {
			{
				text = if maxed then "★5 MAXED" else `★{state.stars} → ★{state.stars + 1}`,
				color = if maxed then Color.Brass else Color.Lagoon,
			},
		}

		local buttons: { RowButton } = {
			{
				text = if equipped then "Equipped" else "Equip",
				color = if equipped then Color.Disabled else Color.Kelp,
				onClick = function()
					if not equipped then
						request("Equip", nil, "Rod", rodId)
					end
				end,
			},
		}
		if not maxed then
			table.insert(buttons, {
				text = `Fuse +1 Shard ({goldText(fuseCost)})`,
				color = Color.Sun,
				onClick = function()
					request("FuseRod", function(response: { [string]: any })
						local gained = if type(response.starsGained) == "number" then response.starsGained else 0
						if gained > 0 then
							AudioController.Play("QuestComplete")
							HUDController.Toast(`{rodName} ascended to ★{response.stars}!`, "good")
						else
							AudioController.Play("CoinGain")
							HUDController.Toast(
								`Fused +1 shard onto {rodName} ({response.shards}/{response.shardsNeeded}).`,
								"good"
							)
						end
					end, rodId, false)
				end,
			})
		end

		table.insert(rows, {
			title = `{def.name}  {string.rep("★", state.stars)}{string.rep("☆", Rods.Stars.Max - state.stars)}`,
			rarity = def.rarity,
			pills = pills,
			progress = {
				current = if maxed then 1 else state.shards,
				max = needed,
				label = if maxed
					then "MAX ★5 (+32% Luck · +16% Weight)"
					else `Shards {state.shards}/{needed}  (+8% Luck & +4% Weight per ★)`,
				color = if maxed then Color.Brass else rarityInfo.color,
			},
			preview = { kind = "Rod", id = def.id },
			color = rarityInfo.color,
			subtitle = string.format(
				"%.2fx Luck · %.2fx Weight · +%d%% Mutation%s%s\n%s",
				stats.luck,
				stats.weight,
				math.floor(stats.mutationBonus * 100 + 0.5),
				barText,
				starBoostNote,
				def.description
			),
			buttons = buttons,
		})
	end
	return rows, "Fuse shards or pull duplicates to raise any owned rod from ★1 to ★5."
end

local function biomePillFor(biome: Types.Biome?): RowPill
	if biome then
		local def = Biomes.Get(biome)
		return { text = def.name, color = def.color }
	end
	return { text = "All Waters", color = Color.Brass }
end

-- Catch odds (HUD plan step 4) -----------------------------------------------------------
-- The sheet renders the latest GetCatchOdds response; the server owns every modifier, so
-- it is refetched (not recomputed) when the weather, the live Luck multiplier or the
-- equipped bait changes while the sheet is open.
Const.CATCH_ODDS_REFETCH_DELAY = 1.25 -- GetCatchOdds allows one call per second, plus latency slack
local catchOddsData: { [string]: any }? = nil
local catchOddsOpen = false -- our sheet was the last one opened (cleared once the modal closes)
local catchOddsQueued = false
local catchOddsWired = false

-- The water the sheet describes: the fishing zone the player stands in when the equipped
-- bait works there, else the equipped bait's own water, else Freshwater. (Same zone test as
-- Fn.getCurrentWaterBiome further down, which is declared after these rows.)
local function catchOddsBiome(): Types.Biome
	local baitId = player:GetAttribute("BaitId") -- "" when no bait is left (bare hook)
	local baitDef = if type(baitId) == "string" then Baits.Get(baitId) else nil
	local zoneBiome: Types.Biome? = nil
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local map = Workspace:FindFirstChild("Map")
	local zones = if map then map:FindFirstChild("FishingZones") else nil
	if root and root:IsA("BasePart") and zones then
		for _, zone in zones:GetChildren() do
			if zone:IsA("BasePart") then
				local rel = zone.CFrame:PointToObjectSpace(root.Position)
				local half = zone.Size / 2 + Vector3.one * Const.ZONE_PADDING
				if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
					local biome: Types.Biome? = Biomes.FromValue(zone:GetAttribute("Biome"))
					if biome then
						zoneBiome = biome
						break
					end
				end
			end
		end
	end
	if zoneBiome and (not baitDef or Baits.IsCompatible(baitDef.id, zoneBiome)) then
		return zoneBiome
	end
	local baitBiome: Types.Biome? = if baitDef then baitDef.biome else nil
	return baitBiome or zoneBiome or "Freshwater"
end

local function catchOddsShowing(): boolean
	if catchOddsOpen and not oddsModal.IsOpen() then
		catchOddsOpen = false
	end
	return catchOddsOpen
end

-- Refetches once, a rate-limit interval after the change, while our sheet is open.
local function queueCatchOddsRefetch()
	if catchOddsQueued or not catchOddsShowing() then
		return
	end
	catchOddsQueued = true
	task.delay(Const.CATCH_ODDS_REFETCH_DELAY, function()
		catchOddsQueued = false
		if not catchOddsShowing() then
			return
		end
		local response = Net.Invoke("GetCatchOdds", catchOddsBiome())
		if response.ok and catchOddsShowing() then
			catchOddsData = response
			oddsModal.Refresh()
		elseif response.error == "Slow down!" then
			queueCatchOddsRefetch()
		end
	end)
end

local function openCatchOdds()
	if not catchOddsWired then
		catchOddsWired = true
		Workspace:GetAttributeChangedSignal("Weather"):Connect(queueCatchOddsRefetch)
		Workspace:GetAttributeChangedSignal("LiveLuck"):Connect(queueCatchOddsRefetch)
		player:GetAttributeChangedSignal("BaitId"):Connect(queueCatchOddsRefetch)
	end
	task.spawn(function()
		local response = Net.Invoke("GetCatchOdds", catchOddsBiome())
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Couldn't load the catch odds."), "bad")
			return
		end
		catchOddsData = response
		catchOddsOpen = true
		oddsModal.Open(function()
			return CatchOdds.Sheet(catchOddsData or response)
		end)
	end)
end

local function catchOddsButton(): RowButton
	return { text = "Catch Odds", role = "Lagoon", onClick = openCatchOdds }
end

-- What a bait's rarity tier adds (Baits.TierPerks and the floor rule), so every perk the cast
-- applies is one tap away: the card shows the bait's own effect and a TIER PERKS button opens
-- these (the card used to carry both, up to 164 characters, UI declutter 2026-12-19).
function Fn.baitPerkDetails(def: Baits.BaitDef): ManagementPanel.RowDetails?
	local parts: { string } = {}
	if def.minRarity then
		table.insert(parts, `{def.minRarity}+ only`)
	end
	if def.mutationBonus and def.mutationBonus > 0 then
		table.insert(parts, `+{math.floor(def.mutationBonus * 100 + 0.5)}% mutations`)
	end
	if def.weightPowerMult and def.weightPowerMult > 1 then
		table.insert(parts, string.format("heavier ×%.2f", def.weightPowerMult))
	end
	if def.fishSlow and def.fishSlow > 0 then
		table.insert(parts, `fish {math.floor(def.fishSlow * 100 + 0.5)}% slower`)
	end
	if #parts == 0 then
		return nil
	end
	for i, part in parts do
		parts[i] = string.upper(string.sub(part, 1, 1)) .. string.sub(part, 2)
	end
	return {
		label = "TIER PERKS",
		title = def.name,
		sections = {
			{ lines = { def.description } },
			{ heading = `{def.rarity} tier perks`, lines = parts },
		},
	}
end

-- The card line for a bait: its description without the leading water phrase ("Any water.",
-- "Saltwater only."), which the water pill on the same card already says (studio pass 2). The
-- full sentence stays in the TIER PERKS sheet.
function Fn.baitCardText(def: Baits.BaitDef): string
	local text = string.gsub(def.description, "^Any water%.%s*", "")
	text = string.gsub(text, "^%a+ only%.%s*", "")
	return if text == "" then def.description else text
end

function Fn.baitRows(snapshot: Snapshot): ({ Row }, string)
	local rows: { Row } = {
		{
			title = "Catch Odds",
			color = Color.Lagoon,
			subtitle = "Your chances on the next cast, right now.",
			buttons = { catchOddsButton() },
		},
	}

	-- Rotating Merchant Special banner at the top of Baits tab
	local stock = merchantStock
	if stock then
		local dealDef = Baits.Get(stock.baitId)
		if dealDef then
			local remainingSecs = math.max(0, math.floor(stock.resetsAt - Workspace:GetServerTimeNow()))
			local soldOut = stock.remaining <= 0
			table.insert(rows, {
				title = `{Glossary.BaitDeal}: {dealDef.name} x{stock.bundle}`,
				rarity = dealDef.rarity,
				pills = {
					biomePillFor(dealDef.biome),
					-- (No "% OFF" pill: the ribbon already says it.)
					{
						text = `Stock {stock.remaining}/{stock.maxBundles}`,
						color = if soldOut then Color.Coral else Color.Lagoon,
					},
				},
				highlight = `★ {stock.discountPct}% OFF DEAL`,
				countBadge = `x{stock.bundle}`,
				countBadgeColor = Color.SunDark,
				preview = { kind = "Bait", id = dealDef.id },
				spinPreview = true,
				color = Color.Sun, -- the Merchant deal wears a Sun ribbon (a Gold deal)
				subtitle = `Now {goldText(stock.price)} (was {Format.Number(stock.originalPrice)}) · New deal in {Format.Duration(
					remainingSecs
				)}\n{Fn.baitCardText(dealDef)}`,
				buttons = {
					{
						text = if soldOut then "Sold Out" else `Buy Special ({goldText(stock.price)})`,
						color = if soldOut then Color.Disabled else Color.Sun,
						disabled = soldOut,
						onClick = function()
							if soldOut or buyingMerchant then
								return
							end
							buyingMerchant = true
							task.spawn(function()
								local response = Net.Invoke("BuyMerchantBait", 1)
								buyingMerchant = false
								if not response.ok then
									HUDController.Toast(tostring(response.error or "Couldn't buy special."), "bad")
									return
								end
								AudioController.Play("Purchase")
								if merchantStock then
									if type(response.remaining) == "number" then
										merchantStock.remaining = response.remaining
									end
									if type(response.resetsAt) == "number" then
										merchantStock.resetsAt = response.resetsAt
									end
								end
								HUDController.Toast(
									`Bought {Glossary.BaitDeal}: {dealDef.name} x{response.amount}!`,
									"good"
								)
								if currentTab == "Baits" then
									refreshPanel()
								end
							end)
						end,
					},
				},
			})
		end
	end

	for _, baitId in Baits.DisplayOrder do
		local def = Baits.Defs[baitId]
		local count = snapshot.baits[baitId] or 0
		local equipped = snapshot.equippedBait == baitId
		local hasBait = count > 0
		local equipBtn: RowButton
		if not hasBait then
			equipBtn = {
				text = "No Bait",
				color = Color.Disabled,
				disabled = true,
				onClick = function() end,
			}
		else
			equipBtn = {
				text = if equipped then "Equipped" else "Equip",
				color = if equipped then Color.Disabled else Color.Kelp,
				onClick = function()
					if not equipped then
						request("Equip", nil, "Bait", baitId)
					end
				end,
			}
		end
		local buttons: { RowButton } = { equipBtn }
		if def.price then
			local canAfford = snapshot.gold >= def.price
			table.insert(buttons, {
				text = `Buy x{def.bundle} ({goldText(def.price)})`,
				-- Unaffordable stays tappable (the server explains why) but reads as Disabled.
				color = if canAfford then Color.Sun else Color.Disabled,
				onClick = function()
					request("BuyBait", function()
						AudioController.Play("Purchase")
					end, baitId, 1)
				end,
			})
		end
		table.insert(rows, {
			title = def.name,
			rarity = def.rarity,
			pills = { biomePillFor(def.biome) },
			countBadge = if hasBait then "x" .. count else "0",
			countBadgeColor = if hasBait then Color.KelpDark else Color.CoralDark,
			preview = { kind = "Bait", id = baitId },
			color = Rarities.Get(def.rarity).color,
			subtitle = Fn.baitCardText(def),
			details = Fn.baitPerkDetails(def),
			buttons = buttons,
		})
	end
	return rows,
		-- One line: the footer strip is a single caption line on phones (iPhone 7: 443 px wide), and
		-- each card already names its water in a pill ("Freshwater", "All Waters", ...).
		"Each bait works only in the water on its pill. All Waters baits work anywhere."
end

-- Asks the server to move us; closes the panel on arrival.
local function travelTo(kind: string, plot: number?)
	request("Teleport", function(response: { [string]: any })
		HUDController.ClosePanel()
		HUDController.Toast(`Arrived at {tostring(response.name)}.`, "good")
	end, kind, plot)
end

function Fn.travelRows(_snapshot: Snapshot): ({ Row }, string)
	local rows: { Row } = {
		{
			title = Glossary.MyPond,
			landmark = "Pond",
			color = Color.Brass, -- the card frame (Brass is frame trim; the button stays Lagoon)
			subtitle = "Your own pond plot. Look for your face floating above it.",
			buttons = {
				{
					text = "Go",
					color = Color.Lagoon,
					onClick = function()
						travelTo("MyPond")
					end,
				},
			},
		},
	}
	for _, destination in Travel.Destinations do
		local id = destination.id
		-- Locked waters (Ember Grotto before Tide 1) read Disabled with a lock but stay tappable:
		-- the server refuses and its message explains the gate.
		local unlocked = travelUnlocked(id)
		local travelRole: Role = if unlocked then "Lagoon" else "Disabled"
		table.insert(rows, {
			title = if unlocked then destination.name else `{destination.name} {Const.LOCK_GLYPH}`,
			landmark = id,
			color = if unlocked then TRAVEL_DOTS[id] or Color.Lagoon else Color.Disabled,
			subtitle = if unlocked
				then destination.description
				else `{destination.description}\nOpens at Tide {Prestige.BiomeLevel(id)}.`,
			buttons = {
				{
					text = if unlocked then "Go" else `Locked {Const.LOCK_GLYPH}`,
					color = if unlocked then Color.Lagoon else Color.Disabled,
					role = travelRole,
					onClick = function()
						travelTo(id)
					end,
				},
			},
		})
	end

	local plots: { number } = {}
	for plot, pond in ClientState.Ponds do
		if pond.ownerUserId ~= 0 and pond.ownerUserId ~= player.UserId then
			table.insert(plots, plot)
		end
	end
	table.sort(plots)
	for _, plot in plots do
		local pond = ClientState.Ponds[plot]
		table.insert(rows, {
			title = `{pond.ownerName}'s Pond`,
			landmark = "Pond",
			color = Color.Brass,
			subtitle = `Pond {plot} · {Format.Rate(pond.total)} · Feed it: +15% Luck`,
			buttons = {
				{
					text = "Visit",
					color = Color.Lagoon,
					onClick = function()
						travelTo("Pond", plot)
					end,
				},
			},
		})
	end
	return rows, `Reel in your line first. {Travel.Cooldown} s between trips.`
end

function Fn.pondRows(snapshot: Snapshot): ({ Row }, string)
	local unique: { [string]: boolean } = {}
	local slottedCount = 0
	for slot = 1, snapshot.maxSlots do
		local uid = snapshot.pond[tostring(slot)]
		local creature = if uid then snapshot.creatures[uid] else nil
		if creature then
			slottedCount += 1
			unique[creature.speciesId] = true
		end
	end
	local uniqueCount = 0
	for _ in unique do
		uniqueCount += 1
	end

	local slotCap = math.max(PondConfig.MaxGoldSlots, snapshot.maxSlots)
	local plotText = if snapshot.plot > 0 then tostring(snapshot.plot) else "—"
	local rows: { Row } = {
		{
			title = `My Pond • Plot #{plotText}`,
			quality = `Total Income: {Format.Rate(snapshot.incomeTotal)}`,
			landmark = "Pond",
			color = Color.Brass,
			subtitle = `Fish {slottedCount}/{snapshot.maxSlots} · Slots {snapshot.maxSlots}/{slotCap} · {uniqueCount} species`,
			buttons = {
				{
					text = "★ EQUIP BEST",
					color = Color.Kelp,
					onClick = Fn.equipBestPond,
				},
				{
					text = `{Glossary.Travel} to {Glossary.MyPond}`,
					color = Color.Lagoon,
					onClick = function()
						travelTo("MyPond")
					end,
				},
			},
		},
	}

	for slot = 1, snapshot.maxSlots do
		local slotKey = tostring(slot)
		local uid = snapshot.pond[slotKey]
		local creature = if uid then snapshot.creatures[uid] else nil
		if creature and uid then
			local creatureUid = uid
			local title, color, rarity: Rarity?, quality = Fn.creatureTitle(creature)
			local aura = PondConfig.GetAuraOf(creature)
			local auraLine = if aura then `\nAura · {aura.name}: {aura.description}` else ""
			table.insert(rows, {
				title = `Slot {slot} • {title}`,
				quality = quality,
				rarity = rarity,
				preview = {
					kind = "Creature",
					id = creature.speciesId,
					mutation = creature.mutation,
					mutations = Mutations.ListOf(creature),
				},
				color = color,
				subtitle = `Weight: {Format.Weight(creature.weight)} • Gain: {Format.Rate(
					snapshot.incomePerSlot[slotKey] or 0
				)}{auraLine}`,
				buttons = {
					{
						text = "Show Off",
						icon = "ShowOff",
						color = Color.Lagoon,
						onClick = function()
							local fState = player:GetAttribute("FishingState")
							if fState == "Waiting" or fState == "Biting" then
								HUDController.Toast("Reel in your line first.", "bad")
								return
							end
							request("PondRemove", function()
								request("Hold", function()
									HUDController.ClosePanel()
								end, creatureUid)
							end, slot)
						end,
					},
					{
						text = "Remove",
						icon = "Remove",
						color = Color.Coral,
						onClick = function()
							request("PondRemove", nil, slot)
						end,
					},
				},
			})
		else
			table.insert(rows, {
				title = `Slot {slot} • Empty`,
				quality = "Open slot",
				color = Color.Mist,
				subtitle = "Place a fish here to earn Gold/s.",
				buttons = {
					{
						text = "+ Place a Fish",
						color = Color.Kelp,
						onClick = function()
							HUDController.OpenTab("Backpack")
						end,
					},
				},
			})
		end
	end

	local nextSlot = snapshot.slotsUnlocked + 1
	local nextCost = PondConfig.GetSlotCost(nextSlot)
	if nextSlot <= PondConfig.MaxGoldSlots and nextCost then
		table.insert(rows, {
			title = `Slot {nextSlot} • LOCKED`,
			quality = "Gold upgrade",
			color = Color.Sun,
			subtitle = `{snapshot.slotsUnlocked}/{PondConfig.MaxGoldSlots} Gold slots unlocked.`,
			buttons = {
				{
					text = `Unlock ({Format.Number(nextCost)} Gold)`,
					color = Color.Sun,
					onClick = function()
						request("BuySlot", function()
							AudioController.Play("Purchase")
							HUDController.Toast(`Slot {nextSlot} unlocked!`, "good")
						end)
					end,
				},
			},
		})
	end
	-- Robux pond passes live in the Robux Store (Config/Monetization), apart from Gold items.
	table.insert(rows, {
		title = "More pond slots",
		quality = "Robux store",
		color = Color.RobuxText, -- paid items wear the Robux colour, never Sun
		subtitle = "Pond passes: +2 slots each. In the Robux Store.",
		buttons = {
			{
				text = "Open Robux Store",
				color = Color.RobuxText,
				onClick = function()
					HUDController.OpenTab("Store")
				end,
			},
		},
	})

	return rows, `{uniqueCount} species in your pond · Epic+ fish glow` -- income is on the card's pill
end

function Fn.shopRows(snapshot: Snapshot): ({ Row }, string)
	local gacha = Rods.Gacha
	-- Gold pulls' three pity counters (Rods.PityTiers): Epic+ 50, Legendary+ 100, Mythic 200.
	local pity = Rods.PityFromSave(snapshot.pity)

	-- The server has already granted the pulls; hand the results to the reveal
	-- animation. The panel closes so the reveal has the whole screen.
	local function showPulls(response: { [string]: any })
		HUDController.ClosePanel()
		GachaRevealController.PlayRods(response.results)
	end

	local welcomeFree = Rods.IsWelcomePull(snapshot.rodPullsBought or 0, 1)
	local welcomeWaiting = welcomeFree and not Onboarding.GuideFinished(snapshot)

	local rows: { Row } = {
		{
			title = Glossary.RodShrine, -- was "Rod Gacha Shrine" (Glossary: never "gacha")
			landmark = "Shrine",
			-- A destination card: Lagoon, never a rarity colour (it was Epic violet, so the
			-- shrine itself read as an Epic item).
			color = Color.Lagoon,
			-- Odds and pity live only in the pop-up behind the worded "Odds & Pity" button
			-- (Roblox paid-random-items policy allows a labelled pop-up shown before purchase).
			subtitle = `A random rod per pull. Epic+ guaranteed within {Rods.Gacha.PityThreshold}.`,
			buttons = {
				{
					text = "Odds & Pity",
					color = Color.Lagoon,
					onClick = function()
						oddsModal.Open(function()
							local current = ClientState.Snapshot
							return OddsModal.ShrineSheet(
								if current then Rods.PityFromSave(current.pity) else pity,
								Rods.IsWelcomePull(if current then current.rodPullsBought or 0 else 0, 1)
							)
						end)
					end,
				},
				{
					-- One flat price (Rods.Gacha); the first Gold pull ever is the free welcome pull.
					-- F2: that pull is Learn the Ropes' finale, so it reads as waiting until the guide
					-- ends (display only: the server would grant it either way).
					text = if welcomeWaiting
						then "1 Pull (FREE after Learn the Ropes)"
						elseif welcomeFree then "1 Pull (FREE)"
						else `1 Pull ({shortGoldText(Rods.GetPullCost(snapshot.rodPullsBought or 0))})`,
					color = if welcomeWaiting then Color.Disabled else Color.Sun,
					onClick = function()
						if welcomeWaiting then
							HUDController.Toast(
								`Finish Learn the Ropes and your free {Glossary.WelcomePull} is waiting!`,
								"info"
							)
							return
						end
						request("RodPull", showPulls, 1)
					end,
				},
				{
					text = `{gacha.MultiCount} Pulls ({shortGoldText(Rods.GetMultiCost(snapshot.rodPullsBought or 0))})`,
					color = Color.Sun,
					onClick = function()
						request("RodPull", showPulls, gacha.MultiCount)
					end,
				},
			},
		},
		(function(): Row
			-- Crate stock restocks with the Merchant rotation (Baits.Crate.StockPerRotation), on
			-- the server's clock: a phone with a wrong clock must not show the wrong stock.
			local crate = Baits.Crate
			local serverNow = Workspace:GetServerTimeNow()
			local rotationId = serverNow // Baits.Merchant.RotationSeconds
			local crateState = snapshot.crate
			local opened = if crateState and crateState.rotationId == rotationId then crateState.opened else 0
			local left = math.max(0, crate.StockPerRotation - opened)
			local restockIn = math.max(0, math.floor((rotationId + 1) * Baits.Merchant.RotationSeconds - serverNow))
			local multi = math.min(Const.CRATE_MULTI, crate.MultiCount)
			local function openCrates(count: number)
				request("BaitCrate", function(response: { [string]: any })
					HUDController.ClosePanel()
					GachaRevealController.PlayBaits(response.results)
				end, count)
			end
			return {
				title = "Bait Crate",
				landmark = "Crate",
				color = Color.Kelp,
				pills = {
					{
						text = `Stock {left}/{crate.StockPerRotation}`,
						color = if left > 0 then Color.Lagoon else Color.Coral,
					},
				},
				subtitle = `Random bait, up to Starlight Roe. Restocks in {Format.Duration(math.max(0, restockIn))}.`,
				buttons = {
					{
						text = "Odds & Pity",
						color = Color.Lagoon,
						onClick = function()
							oddsModal.Open(function()
								local current = ClientState.Snapshot
								return OddsModal.CrateSheet(if current then current.pity.bait else 0)
							end)
						end,
					},
					{
						text = `Open ({shortGoldText(crate.Cost)})`,
						color = if left >= 1 then Color.Sun else Color.Disabled,
						onClick = function()
							openCrates(1)
						end,
					},
					{
						-- Same price each, no bulk discount; the server refuses more than the stock left.
						text = `Open {multi} ({shortGoldText(crate.Cost * multi)})`,
						color = if left >= multi then Color.Sun else Color.Disabled,
						onClick = function()
							openCrates(multi)
						end,
					},
				},
			}
		end)(),
		{
			title = Glossary.BaitShop, -- was "Bait Merchant"
			landmark = "Merchant",
			color = Color.Lagoon,
			subtitle = "Buy everyday bait by the bundle.",
			buttons = {
				{
					text = "Browse Baits",
					color = Color.Lagoon,
					onClick = function()
						HUDController.OpenTab("Baits")
					end,
				},
			},
		},
	}
	return rows, "Tap Odds for every outcome. Shrine and crate use Gold only."
end

-- Fish Index progress: (discovered, total) over the species that count toward the roster goals
-- (Rarities.CountsForCompletion), then (found, total) for the Secret tier, which counts toward no
-- roster goal (only Secret Keeper), so "x/67" could never fill. Seasonal species stay in the
-- total: they are never out more than a week (Config/Seasons).
local function indexProgressCount(snapshot: Snapshot): (number, number, number, number)
	local count, total, secretCount, secretTotal = 0, 0, 0, 0
	for _, species in Creatures.List do
		local found = snapshot.discovered[species.id] == true
		if Rarities.CountsForCompletion(species.rarity) then
			total += 1
			if found then
				count += 1
			end
		else
			secretTotal += 1
			if found then
				secretCount += 1
			end
		end
	end
	return count, total, secretCount, secretTotal
end

function Fn.hasReadyIndexMilestone(snapshot: Snapshot): boolean
	local rawIndex: any = (snapshot :: any).index
	if type(rawIndex) ~= "table" then
		return false
	end
	local rawMilestones = rawIndex.milestones or rawIndex.rewards
	if type(rawMilestones) ~= "table" then
		return false
	end
	local claimedMap: any = if type(rawIndex.claimed) == "table" then rawIndex.claimed else {}
	local discoveredCount, totalSpecies = indexProgressCount(snapshot)
	for _, ms in rawMilestones do
		if type(ms) == "table" then
			local msId = tostring(ms.id or "")
			local goal = if type(ms.goal) == "number"
				then ms.goal
				elseif type(ms.target) == "number" then ms.target
				elseif type(ms.required) == "number" then ms.required
				else totalSpecies
			local progress = if type(ms.progress) == "number" then ms.progress else discoveredCount
			local claimed = ms.claimed == true or claimedMap[msId] == true
			local ready = not claimed
				and (ms.canClaim == true or ms.ready == true or ms.completed == true or progress >= goal)
			if ready then
				return true
			end
		end
	end
	return false
end

function Fn.collectMutationBadges(rawMutations: any): { RowPill }
	local badges: { RowPill } = {}
	if type(rawMutations) ~= "table" then
		return badges
	end
	local found: { [MutationId]: boolean } = {}
	for k, v in rawMutations do
		local idCandidate: any = if type(k) == "string" and v then k elseif type(v) == "string" then v else nil
		if type(idCandidate) == "string" then
			for _, mutId: MutationId in Mutations.RollOrder do
				if mutId == idCandidate then
					found[mutId] = true
					break
				end
			end
		end
	end
	for _, mutId: MutationId in Mutations.RollOrder do
		if found[mutId] then
			local def = Mutations.Get(mutId)
			table.insert(badges, {
				text = def.name,
				color = Mutations.BadgeColor(mutId),
			})
		end
	end
	return badges
end

function Fn.indexRows(snapshot: Snapshot): ({ Row }, string)
	local rawIndex: any = (snapshot :: any).index
	local entriesMap: any = if type(rawIndex) == "table" then (rawIndex.entries or rawIndex.species) else nil
	local claimedMap: any = if type(rawIndex) == "table" and type(rawIndex.claimed) == "table"
		then rawIndex.claimed
		else {}

	local discoveredCount, totalSpecies, secretCount, secretTotal = indexProgressCount(snapshot)
	local luckPct = 0
	if type(rawIndex) == "table" then
		if type(rawIndex.luckBonusPct) == "number" then
			luckPct = math.floor(rawIndex.luckBonusPct + 0.5)
		elseif type(rawIndex.luckBonus) == "number" then
			luckPct = if rawIndex.luckBonus <= 2
				then math.floor(rawIndex.luckBonus * 100 + 0.5)
				else math.floor(rawIndex.luckBonus + 0.5)
		elseif type(rawIndex.permanentLuck) == "number" then
			luckPct = if rawIndex.permanentLuck <= 2
				then math.floor(rawIndex.permanentLuck * 100 + 0.5)
				else math.floor(rawIndex.permanentLuck + 0.5)
		end
	end

	local rows: { Row } = {
		{
			title = Glossary.FishIndex, -- was "Angler's Fish Index"
			-- One count (the bar) and one line: the count used to appear four times here (quality
			-- tag, pill, bar label, footer) plus a two-line paragraph (UI declutter 2026-12-19).
			pills = if luckPct > 0 then { { text = `+{luckPct}% LUCK`, color = Color.Kelp } } else nil,
			progress = {
				current = discoveredCount,
				max = totalSpecies,
				label = `{discoveredCount} / {totalSpecies} species`,
				color = if discoveredCount >= totalSpecies then Color.Brass else Color.Kelp,
			},
			color = Color.Brass,
			subtitle = if secretTotal > 0
				then `Milestones pay Gold and permanent Luck. Secret fish: {secretCount}/{secretTotal}.`
				else "Milestones pay Gold and permanent Luck.",
			buttons = { catchOddsButton() },
		},
	}

	-- Milestone cards: every reward spelled out (Gold, each bait, Luck, pull, title) with the
	-- best bait as the card art, so a milestone shows what it pays before it is reached.
	local rawMilestones: any = if type(rawIndex) == "table" then rawIndex.milestones else nil
	local milestonesList: { any } = if type(rawMilestones) == "table" then rawMilestones else {}
	if #milestonesList > 0 then
		table.insert(rows, { title = "Discovery Milestones" })
	end
	for _, ms in milestonesList do
		if type(ms) ~= "table" then
			continue
		end
		local msId = tostring(ms.id or "")
		local goal = if type(ms.goal) == "number" then ms.goal else totalSpecies
		local progress = if type(ms.progress) == "number" then ms.progress else discoveredCount
		local claimed = ms.claimed == true or claimedMap[msId] == true
		local ready = not claimed and (ms.completed == true or progress >= goal)
		local msTitle = tostring(ms.title or `Discover {goal} Species`)
		local reward: any = if type(ms.reward) == "table" then ms.reward else {}
		local parts: { string } = {}
		if type(reward.gold) == "number" and reward.gold > 0 then
			table.insert(parts, `{Format.Number(reward.gold)} Gold`)
		end
		local grants: { any } = if type(reward.baits) == "table" then reward.baits else {}
		if #grants == 0 and type(reward.baitId) == "string" then
			grants = { { baitId = reward.baitId, count = reward.baitCount or 1 } }
		end
		local artBait: string? = nil
		local artValue = -1
		for _, grant in grants do
			local baitDef = if type(grant) == "table" then Baits.Get(grant.baitId) else nil
			if baitDef then
				table.insert(parts, `{grant.count}x {baitDef.name}`)
				local value = Rarities.Get(baitDef.rarity).order
				if value > artValue then
					artValue, artBait = value, baitDef.id
				end
			end
		end
		if type(reward.luckBonus) == "number" and reward.luckBonus > 0 then
			table.insert(parts, `+{Format.Percent(reward.luckBonus)} Permanent Luck`)
		end
		if reward.freeRodPull == true then
			table.insert(parts, "Free Rod Pull")
		end
		local titleDef = if type(reward.titleId) == "string" then Titles.Get(reward.titleId) else nil
		if titleDef then
			table.insert(parts, `"{titleDef.name}" title`)
		end
		local capstone = msId == "CompleteAll"
		-- SecretKeeper (2026-12-18): a luck milestone of its own. Secret species count toward no
		-- other milestone or the capstone (IndexRewards: Rarities.CountsForCompletion), so the
		-- card says so and wears a SECRET mark instead of reading like a roster goal.
		local msDef = IndexRewards.Get(msId)
		local secretMilestone = ms.secret == true or (msDef ~= nil and msDef.secret == true)
		local secretNote = if secretMilestone then "\nSecrets don't count toward other milestones." else ""

		local buttons: { RowButton }? = nil
		if ready and msId ~= "" then
			buttons = {
				{
					text = "Claim Reward",
					icon = "Claim",
					color = Color.Sun, -- claiming earns Gold
					onClick = function()
						request("ClaimIndexReward", function(response: { [string]: any })
							AudioController.Play("IndexMilestone")
							AudioController.Play("CoinGain")
							local gold = if type(response.gold) == "number" then response.gold else 0
							HUDController.Toast(`{msTitle} claimed! +{Format.Number(gold)} Gold`, "good")
						end, msId)
					end,
				},
			}
		end

		table.insert(rows, {
			title = msTitle,
			quality = if claimed then "CLAIMED ✓" elseif ready then "READY TO CLAIM!" else nil, -- the progress bar already shows the count
			highlight = if ready
				then "★ READY!"
				elseif capstone and not claimed then "CAPSTONE"
				elseif secretMilestone and not claimed then "SECRET"
				else nil,
			color = if ready
				then Color.Sun
				elseif claimed then Color.Kelp
				elseif capstone then Color.Pearl
				else Color.Shoal,
			preview = if artBait then { kind = "Bait", id = artBait } else nil,
			progress = if claimed
				then nil
				else {
					current = math.min(progress, goal),
					max = goal,
					label = `{math.min(progress, goal)} / {goal}`,
					color = if ready then Color.Sun else Color.Kelp,
				},
			-- Long reward lists (the capstone has seven) show the first three and "+N more"; the
			-- WHAT YOU GET sheet lists every item (studio pass 2: the card ran past two lines).
			subtitle = `{tostring(ms.description or "")}\nReward: {if #parts > Const.MILESTONE_REWARD_PARTS
				then `{table.concat(parts, " · ", 1, Const.MILESTONE_REWARD_PARTS)} · +{#parts - Const.MILESTONE_REWARD_PARTS} more`
				else table.concat(parts, " · ")}{secretNote}`,
			details = if #parts > Const.MILESTONE_REWARD_PARTS
				then {
					label = "WHAT YOU GET",
					title = msTitle,
					sections = {
						{ lines = { tostring(ms.description or "") } },
						{ heading = "Reward", lines = parts },
					},
				}
				else nil,
			buttons = buttons,
		})
	end

	-- Titles: every Index title, earned or not, shown as it looks over your head. Claim one when
	-- its rule is met, then wear it (one at a time) or take it off.
	local titleViews: any = if type(rawIndex) == "table" then rawIndex.titles else nil
	if type(titleViews) == "table" and #titleViews > 0 then
		local equipped = if type(rawIndex.equippedTitle) == "string" then rawIndex.equippedTitle else ""
		local owned = 0
		for _, view in titleViews do
			if type(view) == "table" and view.owned == true then
				owned += 1
			end
		end
		table.insert(rows, { title = `Titles · {owned}/{#titleViews}` })
		for _, view in titleViews do
			local def = if type(view) == "table" then Titles.Get(tostring(view.id)) else nil
			if not def then
				continue
			end
			local isOwned = view.owned == true
			local claimable = not isOwned and view.earned == true
			local worn = isOwned and equipped == def.id
			local buttons: { RowButton }? = nil
			if claimable then
				buttons = {
					{
						text = "Claim Title",
						icon = "Claim",
						color = Color.Kelp,
						onClick = function()
							request("ClaimTitle", function()
								AudioController.Play("IndexMilestone")
							end, def.id)
						end,
					},
				}
			elseif worn then
				buttons = {
					{
						text = "Take Off",
						icon = "PutAway",
						color = Color.Lagoon,
						onClick = function()
							request("EquipTitle", nil, "")
						end,
					},
				}
			elseif isOwned then
				buttons = {
					{
						text = "Wear",
						icon = "Equip",
						color = Color.Kelp,
						onClick = function()
							request("EquipTitle", function()
								AudioController.Play("UiClick")
							end, def.id)
						end,
					},
				}
			end
			local progressNow = if type(view.progress) == "number" then view.progress else 0
			local goalNow = if type(view.goal) == "number" then view.goal else 1
			table.insert(rows, {
				title = def.name,
				titleTag = def.id,
				quality = if worn
					then "WEARING"
					elseif isOwned then "OWNED"
					elseif claimable then "READY TO CLAIM!"
					else `LOCKED · {math.min(progressNow, goalNow)}/{goalNow}`,
				highlight = if claimable then "★ NEW TITLE" else nil,
				color = if claimable
					then Color.Kelp
					elseif worn then Color.Pearl
					elseif isOwned then Color.Lagoon
					else Color.Shoal,
				pills = { { text = string.upper(Titles.TierNames[def.tier] or ""), color = def.colors[1] } },
				subtitle = `{def.flavor}\n{Titles.Requirement(def)}`,
				buttons = buttons,
			})
		end
	end

	-- Gear Style: earned bobbers, lines and pond trims, worn like titles (UI/StyleRows).
	StyleRows.Append(rows, snapshot, request)

	-- Every species (discovered = spinning 3D preview + records; undiscovered = dark silhouette)
	local now = workspace:GetServerTimeNow()
	for _, species in Creatures.List do
		local entry: any = if type(entriesMap) == "table" then entriesMap[species.id] else nil
		local discovered = snapshot.discovered[species.id] == true
			or (type(entry) == "table" and entry.discovered ~= false)
		local rarityInfo = Rarities.Get(species.rarity)
		local season = Seasons.Describe(species.id, now)
		local seasonSuffix = if season ~= "" then `\nSeasonal: {season}` else ""

		if discovered then
			local bestWeight = if type(entry) == "table"
				then (entry.bestWeight or entry.heaviest or entry.maxWeight)
				else nil
			local catchCount = if type(entry) == "table" then (entry.count or entry.catches or entry.caught) else nil
			local pills: { RowPill } = { biomePillFor(species.biome) }
			if type(entry) == "table" then
				for _, mutBadge in Fn.collectMutationBadges(entry.mutations) do
					table.insert(pills, mutBadge)
				end
			end

			local statsParts: { string } = {}
			if type(bestWeight) == "number" and bestWeight > 0 then
				table.insert(statsParts, `Best: {Format.Weight(bestWeight)}`)
			end
			if type(catchCount) == "number" and catchCount > 0 then
				table.insert(statsParts, `Caught: {catchCount}`)
			end
			if #statsParts == 0 then
				table.insert(statsParts, `Base Weight: {Format.Weight(species.baseWeight)}`)
			end

			table.insert(rows, {
				title = species.name,
				rarity = species.rarity,
				pills = pills,
				preview = { kind = "Creature", id = species.id, mutation = "Normal" },
				spinPreview = true,
				color = rarityInfo.color,
				subtitle = `{table.concat(statsParts, " · ")}\n{species.description}{seasonSuffix}`,
			})
		else
			local water = Biomes.Get(species.biome)
			local biomeHint = `Found in {water.place} ({water.name}).`
			table.insert(rows, {
				title = "???",
				rarity = species.rarity, -- the rarity was already shown for undiscovered species
				pills = { biomePillFor(species.biome) },
				silhouette = true,
				color = Color.Disabled,
				subtitle = `Undiscovered species — {biomeHint}{seasonSuffix}`,
			})
		end
	end

	return rows, `{discoveredCount}/{totalSpecies} discovered`
end

-- Phase 3.1: the Tide Reset page builds its rows in UI/TidePage.
local tideContext: TidePage.Context = {
	request = request,
	refresh = function()
		refreshPanel()
	end,
	toast = function(text: string, kind: string?)
		HUDController.Toast(text, kind)
	end,
}

local TABS: { [string]: { title: string, build: (Snapshot) -> ({ Row }, string) } } = {
	Backpack = { title = "BACKPACK", build = Fn.backpackRows },
	Rods = { title = "RODS", build = Fn.rodRows },
	Baits = { title = "BAITS", build = Fn.baitRows },
	Pond = { title = "MY POND", build = Fn.pondRows },
	Index = { title = "FISH INDEX", build = Fn.indexRows },
	Shop = { title = "SHOP", build = Fn.shopRows },
	Travel = { title = "TRAVEL", build = Fn.travelRows },
	Tide = {
		title = "TIDE RESET",
		build = function(snapshot: Snapshot): ({ Row }, string)
			return TidePage.Rows(snapshot, tideContext)
		end,
	},
	Store = { title = "ROBUX STORE", build = StorePage.Rows }, -- Phase 3.3
}
-- The bottom tray and the 1-7 hotkeys: the only way between panel tabs (the in-panel tab
-- strip was removed so players learn the tray). The Robux Store opens from its own button under
-- the pinned NEXT GOAL card in the quest column (SidebarController). Seven
-- 52 px tiles still fit between the thumbstick and the jump button on the smallest phone.
local TAB_ORDER = { "Backpack", "Rods", "Baits", "Pond", "Index", "Shop", "Tide" }

-- F2 progressive dock: is this tab's tile shown? Server state decides (Onboarding.DockUnlocked);
-- a tile shown once this session stays (nothing the player used disappears).
function onboard.tileShown(tabName: string): boolean
	return onboard.shown[tabName] == true or Onboarding.DockUnlocked(tabName, ClientState.Snapshot)
end

-- The dock tabs in tray order that are shown right now (the 1-7 hotkeys follow this list).
function onboard.shownTabs(): { string }
	local list: { string } = {}
	for _, tabName in TAB_ORDER do
		if onboard.tileShown(tabName) then
			table.insert(list, tabName)
		end
	end
	return list
end

-- Panel rendering -----------------------------------------------------------------------

refreshPanel = function()
	local snapshot = ClientState.Snapshot
	local tabName = currentTab
	local tab = if tabName then TABS[tabName] else nil
	if not tab or not tabName or not snapshot then
		panel.root.Visible = false
		return
	end
	local rows, footer = tab.build(snapshot)
	local slottedCount = 0
	for _ in snapshot.pond do
		slottedCount += 1
	end
	local discoveredCount, totalSpecies = indexProgressCount(snapshot)
	local count = if tabName == "Backpack"
		then `{Fn.backpackCount(snapshot)}/{snapshot.backpackCap}`
		elseif tabName == "Pond" then `{slottedCount}/{snapshot.maxSlots}`
		elseif tabName == "Index" then `{discoveredCount}/{totalSpecies}`
		else nil
	ManagementPanel.Render(panel, tabName, tab.title, rows, footer, count, snapshot.backpackCap)
end

-- "Has this player not used the system yet?", read from server state so the
-- handbook page shows once per player without a new save field: once they act
-- (place a fish, buy bait, pull a rod, discover species) it never auto-opens again.
-- Within a session each page auto-opens at most once.
function Fn.handbookStillNew(tabName: string, snapshot: Snapshot): boolean
	if tabName == "Pond" then
		return next(snapshot.pond) == nil
	elseif tabName == "Baits" then
		for baitId, count in snapshot.baits do
			if count > 0 and Baits.Starter[baitId] == nil then
				return false
			end
		end
		return true
	elseif tabName == "Shop" or tabName == "Rods" then
		local owned = 0
		for _ in snapshot.rods do
			owned += 1
		end
		return owned <= 1 and snapshot.pity.rod == 0
	elseif tabName == "Index" then
		local discovered = 0
		for _, isDiscovered in snapshot.discovered do
			if isDiscovered then
				discovered += 1
			end
		end
		local first = IndexRewards.Milestones[1]
		return first ~= nil and discovered < first.goal
	end
	return false
end

-- Points at the handbook page for this panel (a toast; "?" then opens on that chapter).
function Fn.maybeShowHandbook(tabName: string)
	local page = HANDBOOK_PAGE_FOR_TAB[tabName]
	local snapshot = ClientState.Snapshot
	if not page or not snapshot or handbookShown[page] or not guideModal then
		return
	end
	-- The handbook is the guide quest: once the chain is done there is no step to point at
	-- (studio pass 2: "Tap ? for Step 7" still showed after the guide was finished).
	if GoalTracker.GuideComplete(snapshot) then
		return
	end
	if not Fn.handbookStillNew(tabName, snapshot) then
		return
	end
	handbookShown[page] = true
	guideModal.SetPage(page)
	local chapter = GuideModal.ChapterName(page)
	if chapter then
		HUDController.Toast(`New here? Tap ? for {chapter}.`)
	end
end

-- PUT AWAY shows while the player carries a fish they chose to show off. Fresh catches stow
-- themselves after a beat (ShowcaseService), so they don't flash it; it steps aside while a
-- panel is open (the Backpack has its own toggle) and while a fish is biting.
local function refreshPutAway()
	local button = putAway.button
	if not button then
		return
	end
	local held = player:GetAttribute("HeldUid")
	button.Visible = type(held) == "string"
		and held ~= ""
		and player:GetAttribute("HeldFromCatch") ~= true
		and currentTab == nil
		and player:GetAttribute("FishingState") ~= "Biting"
end

local panelOpenCallbacks: { (tabName: string) -> () } = {}

-- Runs whenever a panel tab opens, from any source (dock, prompts, NPCs, guide actions), so
-- other pop-ups (Quests, Leaderboards) can close and only one window is up at a time.
function HUDController.OnPanelOpen(callback: (tabName: string) -> ())
	table.insert(panelOpenCallbacks, callback)
end

function HUDController.OpenTab(tabName: string)
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	if not TABS[tabName] then
		return
	end
	if guideModal then
		guideModal.Close()
	end
	if settingsModal then
		settingsModal.Close()
	end
	currentTab = tabName
	gui:SetAttribute("ActiveTab", tabName)
	-- F2: a tab opened from anywhere (a vendor prompt, an NPC) joins the dock and loses its NEW.
	local newBadge = onboard.newBadges[tabName]
	if newBadge then
		newBadge:Destroy()
		onboard.newBadges[tabName] = nil
	end
	if onboard.tiles[tabName] and not onboard.shown[tabName] then
		onboard.shown[tabName] = true
		if onboard.relayoutTray then
			onboard.relayoutTray()
		end
	end
	for _, callback in panelOpenCallbacks do
		task.spawn(callback, tabName)
	end
	panel.list.CanvasPosition = Vector2.zero
	if tabName == "Baits" then
		Fn.fetchMerchantStock()
	elseif tabName == "Store" then
		StorePage.Fetch(ClientState.Snapshot)
	end
	refreshPanel()
	Fn.maybeShowHandbook(tabName)
	refreshPutAway()
end

function HUDController.ClosePanel()
	currentTab = nil
	gui:SetAttribute("ActiveTab", nil)
	panel.root.Visible = false
	ManagementPanel.Clear(panel)
	refreshPutAway()
	if guideModal then
		guideModal.Close()
	end
	if settingsModal then
		settingsModal.Close()
	end
end

function HUDController.OpenGuide(page: number?)
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	HUDController.ClosePanel()
	if guideModal then
		guideModal.Open(page)
	end
end

function HUDController.OpenSettings()
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	HUDController.ClosePanel()
	if settingsModal then
		settingsModal.Open()
	end
end

function HUDController.IsPanelOpen(): boolean
	return currentTab ~= nil
end

-- How to start fishing on this device (UserInputService.PreferredInput).
function Fn.castHint(): string
	local input = Kit.PreferredInput()
	if input == "Touch" then
		return "Walk to the water's edge and tap CAST."
	elseif input == "Gamepad" then
		return "Walk to the water's edge and press CAST."
	end
	return "Walk to the water's edge and press E (or click CAST)."
end

-- The free welcome rod pull (Rods.IsWelcomePull) with its reveal: Learn the Ropes' finale and
-- the "Your free welcome rod pull" goal. The server decides whether it is still free.
function HUDController.WelcomePull()
	request("RodPull", function(response: { [string]: any })
		HUDController.ClosePanel()
		GachaRevealController.PlayRods(response.results)
	end, 1)
end

-- Runs a one-tap guide / goal action (sidebar buttons, Deckhand Wren). The Quests / Logbook /
-- Expedition kinds open sidebar pop-ups, so SidebarController handles them before calling this.
function HUDController.RunAction(action: GoalTracker.Action)
	if action.kind == "Travel" then
		local target = GoalTracker.ResolveTravelTarget(ClientState.Snapshot, action.target)
		local function travel()
			request("Teleport", function(response: { [string]: any })
				HUDController.ClosePanel()
				HUDController.Toast(`Arrived at {tostring(response.name)}.`, "good")
				if Biomes.FromValue(target) ~= nil then
					HUDController.Toast(Fn.castHint(), "info")
				end
			end, target)
		end
		-- F2 "Catch a fish in the Abyss": hook on the water's bait first (when owned), so the first
		-- saltwater cast is never refused for the wrong bait.
		local bait = action.bait
		local snapshot = ClientState.Snapshot
		if bait and snapshot and (snapshot.baits[bait] or 0) > 0 and snapshot.equippedBait ~= bait then
			request("Equip", function()
				local baitDef = Baits.Get(bait)
				HUDController.Toast(`Hooked on {if baitDef then baitDef.name else bait}.`, "good")
				travel()
			end, "Bait", bait)
		else
			travel()
		end
	elseif action.kind == "WelcomePull" then
		HUDController.WelcomePull()
	elseif action.kind == "Tab" then
		HUDController.OpenTab(action.target)
	end
end

-- Status widgets ------------------------------------------------------------------------

local function refreshGold()
	local gold = player:GetAttribute("Gold")
	local rate = player:GetAttribute("GoldPerSec")
	local numericGold = if type(gold) == "number" then gold else 0
	local numericRate = if type(rate) == "number" then rate else 0

	goldLabel.Text = Format.Number(numericGold)
	if type(gold) == "number" then
		if lastGold ~= nil and numericGold > lastGold then
			local delta = numericGold - lastGold
			local now = os.clock()
			if delta > numericRate * 2 and (now - lastCoinSoundAt) >= Const.COIN_SOUND_COOLDOWN then
				lastCoinSoundAt = now
				AudioController.Play("CoinGain")
			end
			-- The pop is a scale bounce, so Reduced Motion skips it (the number still updates).
			if goldScale and not Kit.ReducedMotion() then
				if goldPopTween then
					goldPopTween:Cancel()
				end
				goldScale.Scale = Const.GOLD_POP_SCALE
				local tween = TweenService:Create(goldScale, Const.GOLD_POP_TWEEN, { Scale = 1 })
				goldPopTween = tween
				tween:Play()
			end
		end
		lastGold = numericGold
	end

	rateLabel.Text = Format.Rate(numericRate)
	local fillScale = if numericRate > 0 then math.clamp(math.log10(numericRate + 1) / 4, 0.18, 1) else 0
	if rateFillTween then
		rateFillTween:Cancel()
		rateFillTween = nil
	end
	if fillScale > 0 then
		if not rateFill.Visible then
			rateFill.Size = UDim2.fromScale(0, 1)
			rateFill.Visible = true
		end
		if Kit.ReducedMotion() then
			rateFill.Size = UDim2.fromScale(fillScale, 1)
			return
		end
		local tween = TweenService:Create(rateFill, Const.RATE_FILL_TWEEN, {
			Size = UDim2.fromScale(fillScale, 1),
		})
		rateFillTween = tween
		tween:Play()
	else
		rateFill.Visible = false
		rateFill.Size = UDim2.fromScale(0, 1)
	end
end

function Fn.stopWeatherPulse()
	for _, tween in weatherPulseTweens do
		tween:Cancel()
	end
	table.clear(weatherPulseTweens)
end

local function refreshWeatherTimer()
	local endsAt = Workspace:GetAttribute("WeatherEndsAt")
	if type(endsAt) == "number" then
		local remaining = math.max(0, endsAt - Workspace:GetServerTimeNow())
		weatherTimer.Text = Format.Duration(remaining)
		weatherTimer.Visible = remaining > 0
	else
		weatherTimer.Visible = false
	end
end

-- Forecast chip under the weather banner. Reads the server's own schedule
-- (Workspace attributes WeatherNext + WeatherEndsAt), so it is always truthful;
-- hidden when the server publishes no forecast. Plain wording, no purchase link.
local function refreshWeatherForecast()
	if not weatherForecast then
		return
	end
	local nextId = Workspace:GetAttribute("WeatherNext")
	local endsAt = Workspace:GetAttribute("WeatherEndsAt")
	local nextDef = if type(nextId) == "string" then WeatherConfig.Defs[nextId :: WeatherId] else nil
	local remaining = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 0
	if not nextDef or remaining <= 0 then
		weatherForecast.Visible = false
		return
	end
	local currentId = Workspace:GetAttribute("Weather")
	local currentIsClear = currentId == nil or currentId == "Clear"
	local when = GoalTracker.ApproxDuration(remaining)
	local icon = WEATHER_ICONS[nextDef.id] or ""
	if nextDef.id ~= "Clear" then
		weatherForecast.Text = `{icon} {nextDef.name} in {when}`
	elseif currentIsClear then
		weatherForecast.Text = `{icon} Clear skies for at least {when}`
	else
		weatherForecast.Text = `{icon} Clear skies in {when}`
	end
	weatherForecast.Visible = true
end

-- Sizes the weather chip so its title and buff note read at full size: the chip widens (up to
-- WEATHER_MAX_WIDTH_*) to fit the note on one line at Caption, first in the heavy font, then in
-- the narrower bold body font; past that the note wraps onto two lines in place of the title
-- (the icon, the chip palette and the wings still name the weather).
function Fn.layoutWeatherChip(noteText: string)
	local maxWidth = if Kit.IsCompact() then Const.WEATHER_MAX_WIDTH_COMPACT else Const.WEATHER_MAX_WIDTH_DESKTOP
	local maxColumn = maxWidth - 12 - Const.WEATHER_TEXT_INSET
	local column = textWidth(weatherLabel.Text, weatherLabel.TextSize, weatherLabel.Font) + Space.S
	local wrap = false
	weatherNote.Font = Kit.FontHeavy
	if noteText ~= "" then
		local noteWidth = textWidth(noteText, TextSize.Caption, Kit.FontHeavy) + Space.S
		if noteWidth > maxColumn then
			weatherNote.Font = Kit.Font
			noteWidth = textWidth(noteText, TextSize.Caption, Kit.Font) + Space.S
		end
		if noteWidth > maxColumn then
			wrap = true
			noteWidth = maxColumn
		end
		column = math.max(column, noteWidth)
	end
	local width = math.clamp(column + 12 + Const.WEATHER_TEXT_INSET, weatherCenterWidth, maxWidth)
	weatherPanel.Size = UDim2.fromOffset(width, weatherPanel.Size.Y.Offset)
	weatherHolder.Size = UDim2.fromOffset(width + weatherWingWidth * 2 + 12, weatherHolder.Size.Y.Offset)

	weatherNote.Text = noteText
	weatherNote.Visible = noteText ~= ""
	weatherNote.TextWrapped = wrap
	weatherLabel.Visible = not wrap
	if wrap then
		weatherNote.Position = UDim2.fromOffset(42, 3)
		weatherNote.Size = UDim2.new(1, -Const.WEATHER_TEXT_INSET, 1, -6)
	else
		weatherNote.Position = UDim2.fromOffset(42, 23)
		weatherNote.Size = UDim2.new(1, -Const.WEATHER_TEXT_INSET, 0, 17)
	end
	weatherLabel.Position = UDim2.fromOffset(42, if noteText ~= "" then 1 else 10)
end

function Fn.refreshWeather()
	local id = Workspace:GetAttribute("Weather")
	local def = if type(id) == "string" then WeatherConfig.Defs[id :: WeatherId] else nil
	local weather = def or WeatherConfig.Get("Clear")
	local weatherId: WeatherId = weather.id

	weatherIcon.Text = WEATHER_ICONS[weatherId] or ""
	-- Compact chips have ~114 design px between icon and timer: the name alone fits at Caption.
	weatherLabel.Text = if Kit.IsCompact()
		then string.upper(weather.name)
		else "WEATHER: " .. string.upper(weather.name)

	local palette = WEATHER_PALETTES[weatherId] or Const.CLEAR_PALETTE
	weatherInteriorGradient.Color = ColorSequence.new(palette.top, palette.bottom)

	local isAlert = weatherId == "Storm" or weatherId == "Rain"
	-- The note comes from Config/Weather so the banner always matches the real buff.
	local noteText = if weather.hudNote then string.upper(weather.hudNote) else ""
	Fn.layoutWeatherChip(noteText)

	Fn.stopWeatherPulse()
	weatherLeftWing.Visible = isAlert
	weatherRightWing.Visible = isAlert
	weatherSirenGlow.BackgroundTransparency = 0.15
	if isAlert and not Kit.ReducedMotion() then
		local pulseInfo = TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		local glowTween = TweenService:Create(weatherSirenGlow, pulseInfo, { BackgroundTransparency = 0.72 })
		glowTween:Play()
		table.insert(weatherPulseTweens, glowTween)
	end

	refreshWeatherTimer()
	refreshWeatherForecast()
end

local function updateRightStackLayout()
	if not buffPanel or not teleportPanel then
		return
	end
	local nextY = rightStackTopY
	if buffPanel.Visible then
		buffPanel.Position = UDim2.new(1, -rightMargin, 0, nextY)
		nextY += buffPanel.Size.Y.Offset + stackGap
	end
	-- Desktop: TELEPORT starts on the mid band (Kit.HudBand), level with the left quest column,
	-- and rises toward the Gold card only when the window is too short to clear the dock tray.
	-- Phones: it stays under Gold. The left column there can drop only a little before it meets
	-- the thumbstick, and a band-placed toggle would sit a few pixels above CAST (a mis-tap).
	local top = nextY
	if not Kit.IsCompact() then
		local scale = if hudScale and hudScale.Scale > 0 then hudScale.Scale else 1
		local screenHeight = gui.AbsoluteSize.Y / scale
		local panelHeight = teleportPanel.AbsoluteSize.Y / scale
		top = Kit.BandTop(screenHeight, nextY, screenHeight - menuTopFromBottom - stackGap - panelHeight)
	end
	local position = UDim2.new(1, -rightMargin, 0, top)
	if teleportPanel.Position ~= position then
		teleportPanel.Position = position
	end
	layoutTeleportFlyout()
end

function Fn.applyClientSettings(settings: ClientSettings.Settings)
	CameraController.SetReducedMotion(ClientSettings.ReducesMotion(settings))
	FloatingText.SetEnabled(settings.floatingGold)
	SpectacleBanner.SetEnabled(settings.rareBanners)

	local audioAny: any = AudioController
	if type(audioAny.ApplySettings) == "function" then
		audioAny.ApplySettings(settings)
		return
	end

	AudioController.SetMuted(settings.masterVolume <= 0)
	local master = SoundService:FindFirstChild("Master")
	if master and master:IsA("SoundGroup") then
		master.Volume = settings.masterVolume
		local sfx = master:FindFirstChild("SFX")
		if sfx and sfx:IsA("SoundGroup") then
			sfx.Volume = settings.sfxVolume
		end
		local ui = master:FindFirstChild("UI")
		if ui and ui:IsA("SoundGroup") then
			ui.Volume = settings.sfxVolume
		end
		local ambience = master:FindFirstChild("Ambience")
		if ambience and ambience:IsA("SoundGroup") then
			ambience.Volume = settings.ambienceVolume
		end
		local music = master:FindFirstChild("Music")
		if music and music:IsA("SoundGroup") then
			music.Volume = settings.ambienceVolume
		end
	end
end

function Fn.getDailyState(snapshot: Snapshot?): DailyView?
	if not snapshot then
		return nil
	end
	local raw = (snapshot :: any).daily
	if type(raw) == "table" then
		return raw :: DailyView
	end
	return nil
end

function Fn.stopDailyPulse()
	if dailyPulseTween then
		dailyPulseTween:Cancel()
		dailyPulseTween = nil
	end
end

-- Seconds until the next claim opens, counted down from the snapshot (0 = open now).
function Fn.dailySecondsLeft(daily: DailyView?): number
	if not daily or daily.canClaim == true then
		return 0
	end
	local nextIn = daily.nextIn
	return if type(nextIn) == "number" then ClientState.Remaining(nextIn) else 0
end

-- "5h 12m", "42m", "<1m": the daily pill only has room for minutes.
function Fn.shortCountdown(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return `{s // 3600}h {(s % 3600) // 60}m`
	elseif s >= 60 then
		return `{s // 60}m`
	end
	return "<1m"
end

local dailyTickerStarted = false
local dailyRole: Role? = nil

-- Repaint the daily button in a role; its text lives on the child label.
function Fn.setDailyRole(role: Role)
	if dailyRole == role then
		return
	end
	dailyRole = role
	local style = Tokens.Role(role)
	Kit.SetRole(dailyButton, role)
	dailyLabel.TextColor3 = style.text
	dailyLabelStroke.Color = style.textStroke
end

local function refreshDailyButton(snapshot: Snapshot?)
	if not dailyButton then
		return
	end
	-- Keep the countdown moving between StateSyncs (and flip to CLAIM at UTC midnight).
	if not dailyTickerStarted then
		dailyTickerStarted = true
		task.spawn(function()
			while true do
				task.wait(20)
				refreshDailyButton(ClientState.Snapshot)
			end
		end)
	end

	local daily = Fn.getDailyState(snapshot)
	local secondsLeft = Fn.dailySecondsLeft(daily)
	-- The server re-checks the UTC day on claim, so a finished countdown is claimable.
	local canClaim = daily ~= nil and (daily.canClaim == true or secondsLeft <= 0)
	local streak = if daily and type(daily.streak) == "number"
		then daily.streak
		elseif daily and type(daily.day) == "number" then daily.day
		else 0
	local nextDay = if daily and type(daily.nextDay) == "number" then daily.nextDay else streak + 1

	if canClaim then
		-- Claiming pays Gold: Sun. A pulsing glow, static under Reduced Motion.
		Fn.setDailyRole("Sun")
		dailyLabel.Text = `★ CLAIM DAY {nextDay}`
		dailyGlow.Visible = true
		if not dailyPulseTween then
			dailyGlow.BackgroundTransparency = 0.25
		end
		if not dailyPulseTween and not Kit.ReducedMotion() then
			local pulse = TweenService:Create(
				dailyGlow,
				TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = 0.78 }
			)
			dailyPulseTween = pulse
			pulse:Play()
		end
	else
		Fn.stopDailyPulse()
		dailyGlow.Visible = false
		-- Waiting: a driftwood sign with the countdown (tapping shows what the next claim pays).
		Fn.setDailyRole("Driftwood")
		dailyLabel.Text = if daily ~= nil and streak > 0
			then `DAY {streak} ✓ · {Fn.shortCountdown(secondsLeft)}`
			elseif daily ~= nil then `DAILY · {Fn.shortCountdown(secondsLeft)}`
			else "DAILY"
	end
end

function Fn.spawnUiConfetti(anchor: GuiObject, count: number)
	-- Particles: none under Reduced Motion.
	if Kit.ReducedMotion() then
		return
	end
	local colors = { Color.Sun, Color.Brass, Color.Kelp, Color.Lagoon, Color.Foam }
	for i = 1, count do
		local w = rng:NextInteger(5, 8)
		local h = rng:NextInteger(6, 11)
		local fleck = Kit.Frame({
			Name = "DailyConfetti",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = colors[(i - 1) % #colors + 1],
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			Rotation = rng:NextNumber(-70, 70),
			ZIndex = 40,
			Active = false,
			Parent = anchor,
		})
		Kit.Corner(fleck, 2)
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(46, 108)
		local dx = math.cos(angle) * dist
		local dy = math.sin(angle) * dist + rng:NextNumber(14, 42)
		local duration = rng:NextNumber(0.55, 0.95)
		TweenService:Create(fleck, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, math.round(dx), 0.5, math.round(dy)),
			Rotation = fleck.Rotation + rng:NextNumber(-220, 220),
			BackgroundTransparency = 1,
		}):Play()
		Debris:AddItem(fleck, duration)
	end
end

function Fn.claimDailyReward()
	if claimingDaily then
		return
	end
	local snapshot = ClientState.Snapshot
	local daily = Fn.getDailyState(snapshot)
	local secondsLeft = Fn.dailySecondsLeft(daily)
	if daily and not daily.canClaim and secondsLeft > 0 then
		-- Show exactly what the next claim pays (the server's own preview).
		local preview = daily.rewardPreview
		local nextReward = if type(preview) == "table" then preview[1] else nil
		local what = if nextReward
			then `Day {nextReward.day}{if nextReward.title then " " .. nextReward.title else ""}: {nextReward.label}`
			else "Your next reward"
		HUDController.Toast(`{what} in {Format.Duration(secondsLeft)}. Missed days never reset your ladder.`, "info")
		return
	end

	claimingDaily = true
	task.spawn(function()
		local response = Net.Invoke("ClaimDailyReward")
		claimingDaily = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Daily reward isn't ready right now."), "info")
			return
		end

		AudioController.Play("CoinGain")
		AudioController.Play("QuestComplete")
		Fn.spawnUiConfetti(dailyButton, 18)

		local streakNum = if type(response.streak) == "number"
			then response.streak
			elseif type(response.day) == "number" then response.day
			else nil
		local goldAwarded = if type(response.gold) == "number" then response.gold else nil
		local customMsg = if type(response.message) == "string" and response.message ~= ""
			then response.message
			else nil

		local weekNote = ""
		if type(response.week) == "number" and response.week > 1 and response.weekDay == 1 then
			local bonus = if type(response.weekScale) == "number"
				then ` (+{math.round((response.weekScale - 1) * 100)}% Gold)`
				else ""
			weekNote = ` Week {response.week} begins{bonus}!`
		end

		local toastText: string
		if customMsg then
			toastText = customMsg
		elseif goldAwarded and streakNum then
			toastText = `Day {streakNum} claimed! +{Format.Number(goldAwarded)} Gold!{weekNote}`
		elseif goldAwarded then
			toastText = `Daily Reward claimed! +{Format.Number(goldAwarded)} Gold!`
		elseif streakNum then
			toastText = `Day {streakNum} Daily Reward claimed!`
		else
			toastText = "Daily Reward claimed!"
		end
		HUDController.Toast(toastText, "good")

		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			Effects.Burst(hrp.Position + Vector3.new(0, 2, 0), Color.Sun, 1.8)
			FloatingText.Spawn(
				hrp.Position + Vector3.new(0, 3.5, 0),
				if goldAwarded then `+{goldText(goldAwarded)} DAILY!` else "★ DAILY CLAIMED!",
				Color.Sun,
				1.15
			)
		end
	end)
end

function Fn.getCurrentWaterBiome(): Types.Biome?
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return nil
	end
	local map = Workspace:FindFirstChild("Map")
	local zones = if map then map:FindFirstChild("FishingZones") else nil
	if not zones then
		return nil
	end
	local pos = hrp.Position
	local pad = Vector3.new(Const.ZONE_PADDING, Const.ZONE_PADDING, Const.ZONE_PADDING)
	for _, zone in zones:GetChildren() do
		if zone:IsA("BasePart") then
			local localPos = zone.CFrame:PointToObjectSpace(pos)
			local half = zone.Size / 2 + pad
			if math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z then
				local biome: Types.Biome? = Biomes.FromValue(zone:GetAttribute("Biome"))
				if biome then
					return biome
				end
			end
		end
	end
	return nil
end

local function refreshCastSubLabel()
	if not castSubLabel then
		return
	end
	local snapshot = ClientState.Snapshot
	if not snapshot then
		return
	end
	local rod = Rods.Get(snapshot.equippedRod)
	local bait = Baits.Get(snapshot.equippedBait)
	local baitCount = snapshot.baits[snapshot.equippedBait] or 0
	local zoneBiome: Types.Biome? = Fn.getCurrentWaterBiome()

	local refused = zoneBiome ~= nil and bait ~= nil and baitCount > 0 and not Baits.IsCompatible(bait.id, zoneBiome)
	if refused and bait then
		local baitBiome: Types.Biome? = bait.biome
		local allowedBiome = if baitBiome then Biomes.Get(baitBiome).name else "matching water"
		castSubLabel.Text = `! {bait.name} is {allowedBiome}-only`
		castSubLabel.TextColor3 = Color.Coral -- an alert: this cast will be refused
		if castSubStroke then
			castSubStroke.Color = Color.Coral
		end
	else
		-- The bait itself is in the tile beside CAST; the label names the rod.
		castSubLabel.Text = if rod then rod.name else "No rod"
		castSubLabel.TextColor3 = Color.Foam
		if castSubStroke then
			castSubStroke.Color = Color.Shoal
		end
	end

	local view = baitTileView
	if view then
		local shownId = if bait then bait.id else ""
		if view.shownId ~= shownId then
			view.shownId = shownId
			for _, child in view.iconHolder:GetChildren() do
				if child:IsA("ViewportFrame") then
					child:Destroy()
				end
			end
			if bait then
				-- Required here, not at the top: this module is at Luau's 200-local limit.
				local ModelPreview = require(script.Parent.Parent.UI.ModelPreview)
				local icon = ModelPreview.Create({ kind = "Bait", id = bait.id, zoom = CAST_LOADOUT.IconZoom })
				icon.Name = "Model"
				icon.Size = UDim2.fromScale(1, 1)
				icon.Parent = view.iconHolder
			end
			view.empty.Visible = bait == nil
		end
		view.count.Text = if bait then `x{baitCount}` else "Hook"
		-- Coral is the alert colour: out of this bait, or this water refuses it.
		view.count.TextColor3 = if bait and baitCount == 0 then Color.Coral else Color.Foam
		view.stroke.Color = if refused then Color.Coral else Color.Brass
		view.stroke.Thickness = if refused then Stroke.Rim else Stroke.Hairline
	end
end

local function refreshBuffs()
	local parts: { string } = {}
	local snapshot = ClientState.Snapshot
	if snapshot then
		local luck = ClientState.Remaining(snapshot.luckBuffRemaining)
		if luck > 0 then
			table.insert(
				parts,
				`+{math.floor(PondConfig.Blessing.LuckBonus * 100 + 0.5)}% LUCK {Format.Duration(luck)}`
			)
		end
		local starfall = ClientState.Remaining(snapshot.starfallRemaining)
		if starfall > 0 then
			table.insert(parts, `STARFALL x2 {Format.Duration(starfall)}`)
		end
	end
	local friendBonus = player:GetAttribute("FriendBonusPct")
	if type(friendBonus) == "number" and friendBonus > 0 then
		table.insert(parts, `+{math.floor(friendBonus + 0.5)}% SOCIAL`)
	end
	buffLabel.Text = table.concat(parts, "\n")
	local visible = #parts > 0
	buffPanel.Visible = visible
	if visible then
		buffPanel.Size = UDim2.fromOffset(rightWidth, #parts * Const.BUFF_LINE_HEIGHT + Space.M)
	end
	updateRightStackLayout()
end

function Fn.setAlertDot(tabName: string, show: boolean)
	local dot = alertDots[tabName]
	if dot then
		dot.Visible = show
	end
end

function Fn.refreshFromState(snapshot: Snapshot)
	ClientSettings.ApplyServer((snapshot :: any).settings)
	-- First run: a player with Roblox's Reduced Motion on starts with it on in game too.
	ClientSettings.SeedFromPlatform(snapshot.stats.catches == 0)
	refreshCastSubLabel()

	-- Tray counters are plain information and stay neutral Deep (a Coral ratio read as an
	-- error). "Look here" is a separate Coral "!" dot (Kit.Badge): a full backpack, an Index
	-- milestone to claim.
	local bpCount = Fn.backpackCount(snapshot)
	menuLabels.Backpack.Text = `{bpCount}/{snapshot.backpackCap}`
	Fn.setAlertDot("Backpack", snapshot.backpackCap > 0 and bpCount >= snapshot.backpackCap)

	local slotted = 0
	for _ in snapshot.pond do
		slotted += 1
	end
	menuLabels.Pond.Text = `{slotted}/{snapshot.maxSlots}`

	if menuLabels.Index then
		local discoveredCount, totalSpecies = indexProgressCount(snapshot)
		menuLabels.Index.Text = `{discoveredCount}/{totalSpecies}`
		Fn.setAlertDot("Index", Fn.hasReadyIndexMilestone(snapshot))
	end

	refreshDailyButton(snapshot)
	refreshBuffs()
	if onboard.relayoutTray then
		onboard.relayoutTray()
	end
	-- F2 finale: the last guide step just completed in this session and the welcome pull is
	-- unused, so it opens as the celebration (after the quest toast has had a beat).
	local guideIndex = Onboarding.GuideIndex(snapshot)
	local previous = onboard.guideIndex
	onboard.guideIndex = guideIndex
	if
		previous
		and guideIndex
		and previous <= Onboarding.GuideLength
		and guideIndex > Onboarding.GuideLength
		and Rods.IsWelcomePull(snapshot.rodPullsBought or 0, 1)
	then
		task.delay(Onboarding.FinaleDelaySeconds, function()
			local welcome = onboard.welcome
			if welcome and not Modal.IsAnyOpen() and player:GetAttribute("FishingState") ~= "Biting" then
				HUDController.ClosePanel()
				welcome.OpenFinale()
				AudioController.Play("QuestComplete")
				Fn.spawnUiConfetti(welcome.Window, 24)
			end
		end)
	end
	if currentTab then
		refreshPanel()
	end
end

-- The welcome-back card, once per session, when the player is present, the server reported a
-- long enough break (TravelService attributes) and they have played before.
function onboard.maybeShowWelcomeBack()
	local snapshot = ClientState.Snapshot
	local welcome = onboard.welcome
	if not welcome or not snapshot or not onboard.welcomeBackDue() or not onboard.present then
		return
	end
	if (snapshot.stats.catches or 0) < Onboarding.WelcomeBack.MinCatches then
		onboard.welcomeDone = true
		return
	end
	if Modal.IsAnyOpen() or player:GetAttribute("FishingState") == "Biting" then
		return -- try again on the next snapshot / attribute change
	end
	onboard.welcomeDone = true
	local offline = player:GetAttribute(Onboarding.Attributes.OfflineGold)
	welcome.OpenWelcome({
		awaySeconds = player:GetAttribute(Onboarding.Attributes.AwaySeconds) :: number,
		offlineGold = if type(offline) == "number" then offline else nil,
	}, snapshot)
	AudioController.Play("QuestComplete")
end

-- Construction --------------------------------------------------------------------------

-- Set a GuiObject's corner radius, reusing the UICorner Kit.Button already made (two UICorners
-- on one object fight each other).
local function setCorner(object: GuiObject, radius: number)
	local corner = object:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, radius)
	else
		Kit.Corner(object, radius)
	end
end

local function build()
	gui = Kit.ScreenGui("HUD", 10)
	hudScale = Kit.AutoScale(gui)
	local compact = Kit.IsCompact()
	rightMargin = if compact then 12 else 20
	local topMargin = if compact then 10 else 16
	rightWidth = if compact then 204 else 226
	stackGap = if compact then 8 else 10

	-- Top right: the Gold card, a driftwood sign with brass trim; the number itself is Sun,
	-- then the utility row, active buffs and the teleport stack (unified rightWidth).
	local goldPanel = Kit.Panel({
		Name = "GoldPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, topMargin),
		Size = UDim2.fromOffset(rightWidth, 68),
		Parent = gui,
	})
	Kit.Gradient(goldPanel, Color.Driftwood, Color.DriftwoodDark)
	Kit.Trim(goldPanel, Color.Brass)
	Kit.Gloss(goldPanel)

	local wallet = Kit.Frame({
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 1, -12),
		Parent = goldPanel,
	})
	local goldTag = Kit.Label({
		Text = "GOLD",
		Font = Kit.FontHeavy,
		TextColor3 = Color.Sun,
		TextSize = TextSize.Caption,
		Size = UDim2.fromOffset(60, 28),
		Parent = wallet,
	})
	Kit.TextStroke(goldTag, Color.Ink, 1.4)

	goldLabel = Kit.Label({
		Text = "0",
		Font = Kit.FontHeavy,
		TextColor3 = Color.Sun,
		TextSize = TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, 15),
		Size = UDim2.new(1, -48, 0, 30),
		Parent = wallet,
	})
	Kit.TextStroke(goldLabel, Color.Ink, 1.8)
	goldScale = Instance.new("UIScale")
	goldScale.Scale = 1
	goldScale.Parent = goldLabel

	local rateBar = Kit.Frame({
		Name = "RateBar",
		BackgroundColor3 = Color.Ink,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 20),
		ClipsDescendants = true,
		Parent = wallet,
	})
	Kit.Corner(rateBar, Radius.XS)
	Kit.Stroke(rateBar, Color.DriftwoodDark, Stroke.Hairline)

	rateFill = Kit.Frame({
		Name = "RateFill",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromScale(0, 1),
		Visible = false,
		ZIndex = 2,
		Parent = rateBar,
	})
	Kit.Corner(rateFill, Radius.XS)
	-- Income flows from the lagoon into kelp green as the rate grows.
	local rateGradient = Instance.new("UIGradient")
	rateGradient.Rotation = 0
	rateGradient.Color = ColorSequence.new(Color.Lagoon, Color.Kelp)
	rateGradient.Parent = rateFill
	Kit.Frame({
		Name = "FillSheen",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.82,
		Size = UDim2.fromScale(1, 0.45),
		Active = false,
		ZIndex = 3,
		Parent = rateFill,
	})
	Kit.Frame({
		Name = "LeadingGlow",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Color.Foam,
		BackgroundTransparency = 0.25,
		Active = false,
		ZIndex = 3,
		Parent = rateFill,
	})

	rateLabel = Kit.Label({
		Text = "+0.0/s",
		Font = Kit.Font,
		TextColor3 = Color.Foam,
		TextSize = TextSize.Caption,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -12, 1, 0),
		ZIndex = 4,
		Parent = rateBar,
	})
	Kit.TextStroke(rateLabel, Color.Ink, 1.4)

	-- Daily claim + Guide (?) row. It lives in the left column (SidebarController.MountUtility,
	-- wired by the client bootstrap through HUDController.GetUtilityRow); the right column keeps
	-- Gold and the teleports. Until it is mounted it is not shown.
	-- Phones: Kit.HudRow.CompactHeight, like the rest of the left column.
	-- Same size as the QUESTS / trophy row above it (Kit.HudRow), so the two rows line up.
	local utilityHeight = if compact then Kit.HudRow.CompactHeight else Kit.HudRow.Height
	local iconPillWidth = utilityHeight
	local utilityGap = Space.S -- 8, the QUESTS row's gap
	local utilityRow = Kit.Frame({
		Name = "UtilityRow",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(rightWidth, utilityHeight),
	})
	utilityRowFrame = utilityRow
	rightStackTopY = topMargin + 68 + stackGap

	local dailyHolder = Kit.Frame({
		Name = "DailyHolder",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -(iconPillWidth + utilityGap), 1, 0),
		Parent = utilityRow,
	})
	dailyGlow = Kit.Frame({
		Name = "DailyGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, Space.S, 1, Space.S),
		BackgroundColor3 = Color.Sun,
		BackgroundTransparency = 0.4,
		Visible = false,
		ZIndex = 1,
		Active = false,
		Parent = dailyHolder,
	})
	Kit.Corner(dailyGlow, Radius.M)

	-- Daily claim: a Sun lip button when Gold is waiting, a driftwood sign while counting down
	-- (refreshDailyButton repaints it). The text lives on the "Label" child.
	dailyButton = Kit.RoleButton({
		Name = "DailyRewardButton",
		Text = "",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = dailyHolder,
	}, "Driftwood")
	dailyLabel = Kit.Label({
		Name = "Label",
		Text = "DAILY",
		Font = Kit.FontHeavy,
		TextColor3 = Tokens.Role("Driftwood").text,
		TextSize = TextSize.Caption,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = dailyButton.ZIndex + 1,
		Parent = dailyButton,
	})
	Fn.fitToBox(dailyLabel, TextSize.Caption)
	dailyLabelStroke = Kit.TextStroke(dailyLabel, Tokens.Role("Driftwood").textStroke, 1.3)
	dailyRole = "Driftwood"
	dailyButton.Activated:Connect(Fn.claimDailyReward)

	-- Guide (?): information, so Lagoon.
	local guideButton = Kit.RoleButton({
		Name = "GuideButton",
		Text = "",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, iconPillWidth, 1, 0),
		ZIndex = 2,
		Parent = utilityRow,
	}, "Lagoon")
	local guideLabel = Kit.Label({
		Name = "Label",
		Text = "?",
		Font = Kit.FontHeavy,
		TextColor3 = Tokens.Role("Lagoon").text,
		TextSize = if compact then TextSize.Button else TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = guideButton.ZIndex + 1,
		Parent = guideButton,
	})
	Kit.TextStroke(guideLabel, Tokens.Role("Lagoon").textStroke, 1.4)
	guideButton.Activated:Connect(function()
		if guideModal and guideModal.IsOpen() then
			guideModal.Close()
		else
			HUDController.OpenGuide()
		end
	end)

	-- Active buffs pill beneath the Gold/Utility stack: an Abyss chip with a Kelp rim (good news).
	buffPanel = Kit.Frame({
		Name = "BuffPill",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, rightStackTopY),
		Size = UDim2.fromOffset(rightWidth, 28),
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(buffPanel, Radius.S)
	Kit.Gradient(buffPanel, Color.Abyss, Color.Ink)
	Kit.Stroke(buffPanel, Color.Kelp, Stroke.Hairline)
	Kit.Gloss(buffPanel)
	buffLabel = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = TextSize.Caption,
		TextColor3 = Color.Kelp,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(Space.S, 2),
		Size = UDim2.new(1, -Space.L, 1, -4),
		Parent = buffPanel,
	})
	Kit.TextStroke(buffLabel, Color.Ink, 1.2)

	-- Right-side TELEPORT panel on the mid band (updateRightStackLayout), below Gold and the
	-- buff pill: an Abyss panel with brass trim.
	-- Desktop: every destination is always shown under a "TELEPORT" title, one click away.
	-- Phones: one Lagoon "TELEPORT +" toggle opens the list in a flyout beside the column (a
	-- five-button list under the toggle would run into CAST above the jump button).
	teleportPanel = Kit.Panel({
		Name = "TeleportPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, rightStackTopY),
		Size = UDim2.fromOffset(rightWidth, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Kit.Gradient(teleportPanel, Color.Abyss, Color.Ink)
	Kit.Trim(teleportPanel, Color.Brass)

	local teleportPad = 10
	local teleportContent = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = teleportPanel,
	})
	Kit.Padding(teleportContent, teleportPad, teleportPad)
	Kit.List(teleportContent, Enum.FillDirection.Vertical, Space.S)

	local teleportBtnHeight = if compact then Kit.HudRow.CompactHeight else Const.TELEPORT_BUTTON_DESKTOP
	local teleportExpanded = false
	local teleportHeaderLabel: TextLabel
	local teleportButtons: GuiObject

	-- Phones: the toggle opens the list (Lagoon, navigation; Kit grows it to the compact
	-- height). Desktop: a plain title, since the list is always open.
	local headerBtn: TextButton? = nil
	if compact then
		local toggleButton = Kit.RoleButton({
			Name = "Header",
			Text = "",
			Size = UDim2.new(1, 0, 0, teleportBtnHeight),
			LayoutOrder = 1,
			Parent = teleportContent,
		}, "Lagoon", teleportBtnHeight)
		headerBtn = toggleButton
		teleportHeaderLabel = Kit.Label({
			Name = "Label",
			Text = `{string.upper(Glossary.Travel)} +`,
			Font = Kit.FontHeavy,
			TextColor3 = Tokens.Role("Lagoon").text,
			TextSize = TextSize.Caption,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = toggleButton.ZIndex + 1,
			Parent = toggleButton,
		})
		Kit.TextStroke(teleportHeaderLabel, Tokens.Role("Lagoon").textStroke, 1.3)
	else
		teleportHeaderLabel = Kit.Label({
			Name = "Title",
			Text = string.upper(Glossary.Travel),
			Font = Kit.FontHeavy,
			TextColor3 = Color.Foam,
			TextSize = TextSize.Caption,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = 1,
			Parent = teleportContent,
		})
		Kit.TextStroke(teleportHeaderLabel, Color.Ink, 1.3)
	end

	local quickDestinations = {
		{ name = "MyPond", label = "My Pond" },
		{ name = "Hub", label = "Player Hub" },
		{ name = "Freshwater", label = "Freshwater" },
		{ name = "Saltwater", label = "The Abyss" },
		-- Opened by a Tide Reset: painted Disabled with a lock until then (travelUnlocked), but
		-- still tappable; the server refuses the trip and travelTo toasts its message.
		{ name = "Thermal", label = "Ember Grotto" },
	}
	local listHeight = #quickDestinations * teleportBtnHeight + (#quickDestinations - 1) * Space.S

	if compact then
		local flyout = Kit.Panel({
			Name = "TeleportFlyout",
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.fromOffset(rightWidth, listHeight + teleportPad * 2),
			Visible = false,
			Parent = gui,
		})
		Kit.Gradient(flyout, Color.Abyss, Color.Ink)
		Kit.Trim(flyout, Color.Brass)
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = "Buttons"
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Position = UDim2.fromOffset(teleportPad, teleportPad)
		scroll.Size = UDim2.new(1, -teleportPad * 2, 1, -teleportPad * 2)
		scroll.CanvasSize = UDim2.new()
		scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.ScrollBarThickness = 6
		scroll.ScrollBarImageColor3 = Color.Mist
		scroll.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
		scroll.Parent = flyout
		Kit.List(scroll, Enum.FillDirection.Vertical, Space.S)
		teleportButtons = scroll
		teleportFlyout = flyout

		-- Beside the right column, top-aligned with the toggle, and capped above the dock tray
		-- (it scrolls when a short phone cannot show all five).
		layoutTeleportFlyout = function()
			local scale = if hudScale and hudScale.Scale > 0 then hudScale.Scale else 1
			local screenHeight = gui.AbsoluteSize.Y / scale
			local top = teleportPanel.Position.Y.Offset
			local available = screenHeight - menuTopFromBottom - stackGap - top
			local full = listHeight + teleportPad * 2
			local minimum = teleportBtnHeight + teleportPad * 2
			flyout.Position = UDim2.new(1, -(rightMargin + rightWidth + stackGap), 0, top)
			flyout.Size = UDim2.fromOffset(rightWidth, math.clamp(available, minimum, full))
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTeleportFlyout)
		hudScale:GetPropertyChangedSignal("Scale"):Connect(layoutTeleportFlyout)
	else
		teleportButtons = Kit.Frame({
			Name = "Buttons",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Visible = true,
			LayoutOrder = 2,
			Parent = teleportContent,
		})
		Kit.List(teleportButtons, Enum.FillDirection.Vertical, Space.S)
	end

	local function setTeleportExpanded(expanded: boolean)
		teleportExpanded = expanded
		if teleportFlyout then
			teleportHeaderLabel.Text = `{string.upper(Glossary.Travel)} {if expanded then "-" else "+"}`
			layoutTeleportFlyout()
			teleportFlyout.Visible = expanded
		end
	end
	if headerBtn then
		headerBtn.Activated:Connect(function()
			setTeleportExpanded(not teleportExpanded)
		end)
	end

	type GatedDestination = {
		id: string,
		text: string,
		button: TextButton,
		label: TextLabel,
		outline: UIStroke,
		swatch: Frame,
	}
	local gated: { GatedDestination } = {}
	local scrollAllowance = if compact then 8 else 0 -- room for the flyout's scroll bar
	for index, dest in quickDestinations do
		local btn = Kit.RoleButton({
			Name = dest.name .. "TeleportButton",
			Text = "",
			Size = UDim2.new(1, -scrollAllowance, 0, teleportBtnHeight),
			LayoutOrder = index,
			Parent = teleportButtons,
		}, "Lagoon", teleportBtnHeight)

		-- The place is a small swatch on the left; the button itself is navigation (Lagoon).
		local swatch = Kit.Frame({
			Name = "Swatch",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, Space.S, 0.5, 0),
			Size = UDim2.fromOffset(Const.TELEPORT_DOT, Const.TELEPORT_DOT),
			BackgroundColor3 = TRAVEL_DOTS[dest.name] or Color.Foam,
			Active = false,
			ZIndex = btn.ZIndex + 1,
			Parent = btn,
		})
		Kit.Corner(swatch, Const.TELEPORT_DOT // 2)
		Kit.Stroke(swatch, Color.Ink, Stroke.Hairline)

		local labelInset = Space.S * 2 + Const.TELEPORT_DOT
		local lbl = Kit.Label({
			Name = "Label",
			Text = dest.label,
			Font = Kit.FontHeavy,
			TextColor3 = Tokens.Role("Lagoon").text,
			TextSize = TextSize.Caption,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = false,
			Position = UDim2.fromOffset(labelInset, 0),
			Size = UDim2.new(1, -(labelInset + Space.S), 1, 0),
			ZIndex = btn.ZIndex + 1,
			Parent = btn,
		})
		local outline = Kit.TextStroke(lbl, Tokens.Role("Lagoon").textStroke, 1.3)

		if Prestige.BiomeLevel(dest.name) > 0 then
			table.insert(gated, {
				id = dest.name,
				text = dest.label,
				button = btn,
				label = lbl,
				outline = outline,
				swatch = swatch,
			})
		end

		local destKind = dest.name
		btn.Activated:Connect(function()
			travelTo(destKind)
			if teleportFlyout then
				setTeleportExpanded(false) -- a phone flyout closes once a trip is chosen
			end
		end)
	end

	-- Locked destinations (Ember Grotto before Tide 1): Disabled role, lock glyph, dimmed swatch.
	-- Start() re-runs this when the TideLevel attribute changes.
	refreshTeleportLocks = function()
		for _, entry in gated do
			local open = travelUnlocked(entry.id)
			local role: Role = if open then "Lagoon" else "Disabled"
			local style = Tokens.Role(role)
			Kit.SetRole(entry.button, role)
			entry.label.Text = if open then entry.text else `{entry.text} {Const.LOCK_GLYPH}`
			entry.label.TextColor3 = style.text
			entry.outline.Color = style.textStroke
			entry.swatch.BackgroundTransparency = if open then 0 else 0.55
		end
	end
	refreshTeleportLocks()

	-- Top centre: driftwood weather chip with flanking warning & siren wings.
	local centerWidth = if compact then 224 else 300
	local wingWidth = if compact then 34 else 46
	weatherCenterWidth = centerWidth
	weatherWingWidth = wingWidth
	weatherHolder = Kit.Frame({
		Name = "WeatherHolder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, topMargin),
		Size = UDim2.fromOffset(centerWidth + wingWidth * 2 + 12, 58),
		Parent = gui,
	})

	weatherLeftWing = Kit.Frame({
		Name = "WarningWing",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(wingWidth, 34),
		Visible = false,
		Parent = weatherHolder,
	})
	Kit.Corner(weatherLeftWing, Radius.S)
	Kit.Gradient(weatherLeftWing, Color.Driftwood, Color.DriftwoodDark)
	Kit.Stroke(weatherLeftWing, Color.Brass, Stroke.Rim)
	local warnIcon = Kit.Label({
		Text = "⚠",
		Font = Kit.FontHeavy,
		TextSize = if compact then 16 else 20,
		TextColor3 = Color.Brass,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = weatherLeftWing,
	})
	Kit.TextStroke(warnIcon, Color.Ink, 2)

	-- The siren is an alert: Coral.
	weatherRightWing = Kit.Frame({
		Name = "SirenWing",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(wingWidth, 34),
		Visible = false,
		Parent = weatherHolder,
	})
	Kit.Corner(weatherRightWing, Radius.S)
	Kit.Gradient(weatherRightWing, Color.Coral, Color.CoralDark)
	Kit.Stroke(weatherRightWing, Color.Coral:Lerp(Color.Foam, 0.35), Stroke.Rim)
	weatherSirenGlow = Kit.Frame({
		Name = "SirenGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color.Coral:Lerp(Color.Foam, 0.2),
		BackgroundTransparency = 0.2,
		Parent = weatherRightWing,
	})
	Kit.Corner(weatherSirenGlow, 11)
	local sirenIcon = Kit.Label({
		Text = "🚨",
		Font = Kit.FontHeavy,
		TextSize = if compact then 15 else 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = weatherRightWing,
	})
	Kit.TextStroke(sirenIcon, Color.Ink, 1.5)

	weatherPanel = Kit.Panel({
		Name = "WeatherPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(centerWidth, 56),
		Parent = weatherHolder,
	})
	Kit.Gradient(weatherPanel, Color.Driftwood, Color.DriftwoodDark)
	Kit.Trim(weatherPanel, Color.Brass)

	local weatherInterior = Kit.Frame({
		Name = "Interior",
		Position = UDim2.fromOffset(6, 5),
		Size = UDim2.new(1, -12, 1, -10),
		Parent = weatherPanel,
	})
	Kit.Corner(weatherInterior, Radius.S)
	weatherInteriorGradient = Kit.Gradient(weatherInterior, Const.CLEAR_PALETTE.top, Const.CLEAR_PALETTE.bottom)
	Kit.Stroke(weatherInterior, Color.Ink, Stroke.Hairline)

	-- Text column between the icon (42 px) and the timer chip.
	local weatherTextInset = Const.WEATHER_TEXT_INSET
	weatherIcon = Kit.Label({
		Text = "",
		TextSize = 27,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(40, 42),
		Parent = weatherInterior,
	})
	weatherLabel = Kit.Label({
		Text = "WEATHER: CLEAR",
		Font = Kit.FontHeavy,
		TextColor3 = Color.Foam,
		TextSize = if compact then TextSize.Caption else TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Position = UDim2.fromOffset(42, 10),
		Size = UDim2.new(1, -weatherTextInset, 0, 22),
		Parent = weatherInterior,
	})
	Kit.TextStroke(weatherLabel, Color.Ink, 1.6)

	-- The buff note is long ("STORM-CHARGED & +50% MUTATIONS!"). It stays at Caption (it used
	-- to shrink to ~6 px on phones); Fn.layoutWeatherChip widens the chip to fit it, and wraps it
	-- onto two lines when even the widest chip is too narrow.
	weatherNote = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = TextSize.Caption,
		TextColor3 = Color.Brass,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Position = UDim2.fromOffset(42, 23),
		Size = UDim2.new(1, -weatherTextInset, 0, 17),
		Parent = weatherInterior,
	})
	Kit.TextStroke(weatherNote, Color.Ink, 1.2)

	weatherTimer = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = TextSize.Caption,
		TextColor3 = Color.Foam,
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(Const.WEATHER_TIMER_WIDTH, 20),
		Visible = false,
		Parent = weatherInterior,
	})
	Kit.Corner(weatherTimer, Radius.XS)
	Kit.Stroke(weatherTimer, Color.Shoal, Stroke.Hairline)

	-- Forecast chip ("Storm in ~4 min") just under the weather banner. It grows to fit its
	-- text (never truncated) and is at least as wide as before.
	weatherForecast = Kit.Label({
		Name = "WeatherForecast",
		Text = "",
		Font = Kit.Font,
		TextSize = TextSize.Caption,
		TextColor3 = Color.Foam,
		BackgroundColor3 = Color.Ink,
		BackgroundTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, topMargin + 60),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(weatherForecast, Radius.S)
	Kit.Stroke(weatherForecast, Color.Shoal, Stroke.Hairline)
	Kit.Padding(weatherForecast, Space.S, 0)
	local forecastMin = Instance.new("UISizeConstraint")
	forecastMin.MinSize = Vector2.new(centerWidth - 24, 0)
	forecastMin.Parent = weatherForecast

	toastHolder = Kit.Frame({
		Name = "Toasts",
		BackgroundTransparency = 1,
		ZIndex = Const.TOAST_ZINDEX,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Const.TOAST_TOP),
		-- Phones: narrow enough to stay between the left quest column and the right stack.
		Size = UDim2.fromOffset(if compact then Const.TOAST_WIDTH_COMPACT else 420, 300),
		Parent = gui,
	})
	local toastLayout = Kit.List(toastHolder, Enum.FillDirection.Vertical, 6)
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	-- Bottom left: the [E] CAST CTA, a Kelp lip button ("go") with a brass rope border.
	-- On touch screens the bottom-left corner belongs to the thumbstick, so the cast
	-- button moves to the right, above the jump button, where the thumb already is.
	local castSize = if compact then Vector2.new(172, 52) else Vector2.new(CAST_LOADOUT.DesktopWidth, 68)
	castButton = Kit.RoleButton({
		Name = "CastButton",
		Text = "",
		AnchorPoint = if compact then Vector2.new(1, 1) else Vector2.new(0, 1),
		Position = if compact
			then UDim2.new(1, -rightMargin, 1, -Kit.Compact.JumpClearance)
			else UDim2.new(0, 20, 1, -50),
		Size = UDim2.fromOffset(castSize.X, castSize.Y),
		Parent = gui,
	}, "Kelp")
	setCorner(castButton, Radius.M)
	-- The title gets its own box above the lip (below), so drop Kit's lip padding: it would
	-- also shift the bottom rope braid and the loadout label hanging under the button.
	local castLipPadding = castButton:FindFirstChild("LipPadding")
	if castLipPadding then
		castLipPadding:Destroy()
	end

	-- Braided brass rope along the top & bottom rims + an inner highlight rim.
	for _, isTop in { true, false } do
		local ropeBar = Kit.Frame({
			Name = if isTop then "TopGoldBraid" else "BottomGoldBraid",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, if isTop then 0 else 1),
			Size = UDim2.new(1, -28, 0, 5),
			BackgroundColor3 = WHITE,
			Active = false,
			ZIndex = castButton.ZIndex + 1,
			Parent = castButton,
		})
		Kit.Corner(ropeBar, 3)
		Kit.Gradient(ropeBar, Color.Brass:Lerp(Color.Foam, 0.4), Color.BrassDark)
		Kit.Stroke(ropeBar, Color.DriftwoodDark, 1)
	end

	local castInnerRim = Kit.Frame({
		Name = "InnerHighlight",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Active = false,
		ZIndex = castButton.ZIndex + 1,
		Parent = castButton,
	})
	Kit.Corner(castInnerRim, Radius.S)
	local castInnerStroke = Kit.Stroke(castInnerRim, Color.Kelp:Lerp(Color.Foam, 0.55), Stroke.Hairline)
	castInnerStroke.Transparency = 0.22

	local castTitle = Kit.Label({
		Name = "Title",
		Text = if compact then "CAST" else "[E] CAST",
		Font = Kit.FontHeavy,
		TextColor3 = Tokens.Role("Kelp").text,
		TextSize = if compact then TextSize.Number else Const.CAST_TITLE_DESKTOP,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1 - Tokens.LipShare),
		ZIndex = castButton.ZIndex + 2,
		Parent = castButton,
	})
	Kit.TextStroke(castTitle, Color.Ink, 2.2)

	-- Rod (or a bait warning) under the button and the bait tile. It grows to fit (never
	-- truncated): rightwards from the left-anchored desktop button, leftwards from the
	-- right-anchored compact one, and is at least as wide as CAST and the tile together.
	castSubLabel = Kit.Label({
		Text = "",
		Font = Kit.Font,
		TextColor3 = Color.Foam,
		TextSize = TextSize.Caption,
		AnchorPoint = if compact then Vector2.new(1, 0) else Vector2.new(0, 0),
		Position = if compact
			then UDim2.new(1, -2, 1, CAST_LOADOUT.SubLabelGap)
			else UDim2.new(0, 2, 1, CAST_LOADOUT.SubLabelGap),
		BackgroundTransparency = 0.08,
		BackgroundColor3 = Color.Ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		TextWrapped = false,
		Parent = castButton,
	})
	castSubLabel.TextStrokeTransparency = 1
	Kit.Corner(castSubLabel, Radius.S)
	Kit.Padding(castSubLabel, Space.S, 0)
	castSubStroke = Kit.Stroke(castSubLabel, Color.Shoal, Stroke.Hairline)
	local castSubMin = Instance.new("UISizeConstraint")
	local baitTileSize = if compact then CAST_LOADOUT.TileCompact else CAST_LOADOUT.TileDesktop
	local tileGap = CAST_LOADOUT.TileGap
	local countHeight = CAST_LOADOUT.CountHeight
	castSubMin.MinSize = Vector2.new(castSize.X + tileGap + baitTileSize.X - 4, 0)
	castSubMin.Parent = castSubLabel

	-- Equipped bait: a navigation tile (opens Baits), an Abyss well with Brass trim like the
	-- dock tiles, so it reads as part of the loadout rather than a second action. The 3D icon
	-- comes from UI/ModelPreview (the same model as on the rod tip); the quantity sits under
	-- it. refreshCastSubLabel fills it: Coral rim when this water refuses the bait, Coral "x0"
	-- when it has run out, "None" on a bare hook.
	local tile = Kit.Button({
		Name = "BaitTile",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = if compact then Vector2.new(1, 1) else Vector2.new(0, 1),
		Position = if compact
			then UDim2.new(1, -(rightMargin + castSize.X + tileGap), 1, -Kit.Compact.JumpClearance)
			else UDim2.new(0, 20 + castSize.X + tileGap, 1, -50),
		Size = UDim2.fromOffset(baitTileSize.X, baitTileSize.Y),
		BackgroundColor3 = Color.Abyss,
		Parent = gui,
	})
	Kit.Corner(tile, Radius.M)
	Kit.Gradient(tile, Color.Abyss, Color.Ink)
	local tileStroke = Kit.Stroke(tile, Color.Brass, Stroke.Hairline)
	Kit.HoverScale(tile)
	local iconHolder = Kit.Frame({
		Name = "Icon",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 3),
		Size = UDim2.new(1, -8, 1, -(countHeight + 3)),
		Active = false,
		Parent = tile,
	})
	local emptyLabel = Kit.Label({
		Name = "Empty",
		Text = "None",
		Font = Kit.FontHeavy,
		TextColor3 = Color.Mist,
		TextSize = TextSize.Caption,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = iconHolder,
	})
	local countLabel = Kit.Label({
		Name = "Count",
		Text = "",
		Font = Kit.FontHeavy,
		TextColor3 = Color.Foam,
		TextSize = TextSize.Caption,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -2),
		Size = UDim2.new(1, 0, 0, countHeight),
		Parent = tile,
	})
	Kit.TextStroke(countLabel, Color.Ink, 1.3)
	tile.Activated:Connect(function()
		HUDController.OpenTab("Baits")
	end)
	baitTileView = {
		tile = tile,
		stroke = tileStroke,
		iconHolder = iconHolder,
		empty = emptyLabel,
		count = countLabel,
		shownId = nil,
	}

	-- Idle = Kelp (go), Waiting = Coral (cancel), Biting = Disabled while the reel runs, and
	-- Disabled while a panel tab is open (the press is ignored then, so a bright "go" lied).
	local function paintCast(role: Role)
		Kit.SetRole(castButton, role)
		local style = Tokens.Role(role)
		castTitle.TextColor3 = style.text
		castInnerStroke.Color = style.face:Lerp(Color.Foam, 0.55)
		castInnerStroke.Transparency = if role == "Disabled" then 0.52 else 0.22
	end

	local function refreshCast()
		local state = player:GetAttribute("FishingState")
		local castText = if compact then "CAST" else "[E] CAST"
		local cancelText = if compact then "CANCEL" else "[E] CANCEL"
		if state == "Biting" then
			castButton.Interactable = false
			paintCast("Disabled")
			castTitle.Text = "REELING"
		elseif currentTab ~= nil then
			-- The panel swallows the press (cast or cancel), so the button says so.
			castButton.Interactable = false
			paintCast("Disabled")
			castTitle.Text = if state == "Waiting" then cancelText else castText
		elseif state == "Waiting" then
			castButton.Interactable = true
			paintCast("Coral")
			castTitle.Text = cancelText
		else
			castButton.Interactable = true
			paintCast("Kelp")
			castTitle.Text = if compact then "CAST" else "[E] CAST"
		end
	end
	refreshCast()
	player:GetAttributeChangedSignal("FishingState"):Connect(refreshCast)
	-- OpenTab / ClosePanel set ActiveTab after currentTab, so this sees the new state.
	gui:GetAttributeChangedSignal("ActiveTab"):Connect(refreshCast)
	castButton.Activated:Connect(function()
		local callback = HUDController.OnCastPressed
		if callback and not currentTab then
			callback()
		end
	end)

	-- Bottom centre: Navigation Tray, an Abyss panel with brass trim and 7 illustrated tiles.
	-- Labels sit at the Caption floor on both layouts. Phones get short labels on tiles of at
	-- most 52 px, plus Settings as an eighth icon-only tile, narrowed until all eight fit between
	-- the thumbstick and jump clearances (compactTileWidth); desktop tiles grow to fit the
	-- longest full label. (Was: one size fitted down to 9 for every tile, which "SETTINGS"
	-- dragged to ~6.5 px on a phone.)
	local dockTitles: { [string]: string } = if compact
		then {
			Backpack = "BAG",
			Rods = "RODS",
			Baits = "BAIT",
			Pond = "POND",
			Index = "INDEX",
			Shop = "SHOP",
			Tide = "TIDE",
		}
		else {
			Backpack = "BACKPACK",
			Rods = "RODS",
			Baits = "BAITS",
			Pond = "MY POND",
			Index = "INDEX",
			Shop = "SHOP",
			Tide = "TIDE",
		}
	-- The Settings tile shows only its icon on phones.
	local settingsTitle = if compact then "" else "SETTINGS"
	local tileTextSize = TextSize.Caption
	local menuButtonWidth = Const.TRAY_TILE_COMPACT
	if not compact then
		local widest = textWidth(settingsTitle, tileTextSize, Kit.FontHeavy)
		for _, title in dockTitles do
			widest = math.max(widest, textWidth(title, tileTextSize, Kit.FontHeavy))
		end
		menuButtonWidth = math.max(Const.TRAY_TILE_DESKTOP, math.ceil(widest) + Space.S)
	end
	local menuGap = if compact then 5 else 8
	local menuPadX = if compact then 8 else 12
	local menuPadY = if compact then 6 else 9
	-- Phones: Settings is the tray's last tile, so nothing sits in the bottom corners (thumbstick
	-- left, jump right). Desktop: its own dock at the bottom right.
	-- F2: only the shown tiles count (onboard.relayoutTray recomputes it as tiles appear).
	local trayTileCount = #onboard.shownTabs() + (if compact then 1 else 0)
	local function trayWidthFor(tileWidth: number): number
		return trayTileCount * tileWidth + (trayTileCount - 1) * menuGap + menuPadX * 2
	end
	-- Phones: the widest tile (up to Const.TRAY_TILE_COMPACT) whose tray fits the design width left
	-- between Kit.Compact's thumbstick and jump clearances. Unknown viewport: the widest.
	local function compactTileWidth(): number
		local camera = Workspace.CurrentCamera
		local scale = if hudScale and hudScale.Scale > 0 then hudScale.Scale else 1
		local viewportX = if camera then camera.ViewportSize.X else 0
		if viewportX < Kit.Compact.MinPlausibleHeight then
			return Const.TRAY_TILE_COMPACT
		end
		local free = viewportX / scale - Kit.Compact.ThumbstickClearance - Kit.Compact.JumpClearance
		local fit = math.floor((free - menuPadX * 2 - (trayTileCount - 1) * menuGap) / trayTileCount)
		return math.clamp(fit, Const.TRAY_TILE_COMPACT_MIN, Const.TRAY_TILE_COMPACT)
	end
	if compact then
		menuButtonWidth = compactTileWidth()
	end
	local menuWidth = trayWidthFor(menuButtonWidth)
	local menuBottom = if compact then 12 else 18
	local menuHeight = if compact then 68 else 92
	menuTopFromBottom = menuBottom + menuHeight
	local menu = Kit.Panel({
		Name = "Menu",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -menuBottom),
		-- Phones: tiles narrow (compactTileWidth) so all 8 fit between the thumbstick and jump clearances.
		Size = UDim2.fromOffset(menuWidth, menuHeight),
		Parent = gui,
	})
	Kit.Gradient(menu, Color.Abyss, Color.Ink)
	Kit.Trim(menu, Color.Brass)

	local trayButtons = Kit.Frame({
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = menu,
	})
	Kit.Padding(trayButtons, menuPadX, menuPadY)
	Kit.List(trayButtons, Enum.FillDirection.Horizontal, menuGap)

	-- PUT AWAY: centred just above the dock. Lagoon, like the catch card's Keep (it only stows
	-- the fish); phones keep the HUD-row height (Kit.HudRow.CompactHeight).
	local putAwayHeight = if compact then Kit.HudRow.CompactHeight else 40
	local putAwayButton = Kit.RoleButton({
		Name = "PutAwayButton",
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(menuTopFromBottom + Space.S)),
		Size = UDim2.fromOffset(if compact then 150 else 168, putAwayHeight),
		Visible = false,
		Parent = gui,
	}, "Lagoon", putAwayHeight)
	local putAwayLabel = Kit.Label({
		Name = "Label",
		Text = "PUT AWAY",
		Font = Kit.FontHeavy,
		TextColor3 = Tokens.Role("Lagoon").text,
		TextSize = TextSize.Body,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = putAwayButton.ZIndex + 1,
		Parent = putAwayButton,
	})
	Kit.TextStroke(putAwayLabel, Tokens.Role("Lagoon").textStroke, 1.4)
	putAway.button = putAwayButton
	putAwayButton.Activated:Connect(function()
		if putAway.busy then
			return
		end
		putAway.busy = true
		request("Hold", function()
			putAway.busy = false
		end, "")
		task.delay(0.5, function()
			putAway.busy = false
		end)
	end)
	for _, attribute in { "HeldUid", "HeldFromCatch", "FishingState" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshPutAway)
	end
	refreshPutAway()

	-- Each tile wears a hue the world teaches (reports/Reel It In UI redesign.md, "HUD: four
	-- always-on things"): Backpack the Appraiser's driftwood amber, Rods ocean Lagoon, Baits
	-- the bait stall's Kelp, My Pond pond-water teal, Index logbook parchment, Shop Sun
	-- (it is where Gold is spent). Tiles are navigation, so a hue names the place.
	local tileHues: { [string]: Color3 } = {
		Backpack = Color.Driftwood,
		Rods = Color.Lagoon,
		Baits = Color.Kelp,
		Pond = Color.Kelp:Lerp(Color.Lagoon, 0.5),
		Index = Color.Foam:Lerp(Color.Driftwood, 0.55),
		Shop = Color.Sun, -- the Shop spends Gold (Sun = Gold); was the Epic purple, which read as a rarity
		Tide = Color.Pearl, -- Pearl is the Tide Reset's own colour
	}
	-- Count badges ("12/30") at Caption, 20 tall. Desktop: top-right of the tile, widened if
	-- the sample needs it. Phones: centred on the tile's top edge, nearly the tile's width, in
	-- the narrower bold body font if the heavy one would not fit.
	local badgeSample = "88/88"
	local badgeFont = Kit.FontHeavy
	local badgeNeed = math.ceil(textWidth(badgeSample, TextSize.Caption, badgeFont)) + Space.S
	-- Sized for the widest phone tile; relayoutCompactTray shrinks it with a narrower tile.
	local compactBadgeMax = Const.TRAY_TILE_COMPACT - Space.XS
	if compact and badgeNeed > compactBadgeMax then
		badgeFont = Kit.Font
		badgeNeed = math.ceil(textWidth(badgeSample, TextSize.Caption, badgeFont)) + Space.S
	end
	local badgeWidth = if compact
		then math.min(compactBadgeMax, math.max(Const.TRAY_BADGE_HEIGHT * 2, badgeNeed))
		else math.max(Const.TRAY_BADGE_WIDTH, badgeNeed)

	-- Phones: every tile and count badge, resized together when the viewport changes.
	local trayTiles: { GuiObject } = {}
	local trayBadges: { GuiObject } = {}
	for index, tabName in TAB_ORDER do
		local button = Kit.Button({
			Name = tabName .. "Button", -- stable names so playtests can click by path
			Text = "",
			BackgroundColor3 = WHITE,
			Size = UDim2.new(0, menuButtonWidth, 1, 0),
			LayoutOrder = index,
			Visible = onboard.tileShown(tabName),
			Parent = trayButtons,
		})
		table.insert(trayTiles, button)
		onboard.tiles[tabName] = button
		setCorner(button, Radius.M)
		local color = tileHues[tabName] or Color.Shoal
		Kit.Gradient(button, color, color:Lerp(Color.Ink, 0.72))
		local baseRim = color:Lerp(Color.Foam, 0.32)
		local rim = Kit.Stroke(button, baseRim, Stroke.Hairline)
		Kit.Gloss(button)
		Kit.HoverScale(button, 1.05)

		-- The open tab's tile gets the brass active-tab rim.
		gui:GetAttributeChangedSignal("ActiveTab"):Connect(function()
			local active = gui:GetAttribute("ActiveTab") == tabName
			rim.Color = if active then Color.Brass else baseRim
			rim.Thickness = if active then Stroke.Rim else Stroke.Hairline
		end)

		local art = Kit.Frame({
			Name = "Art",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 2),
			Size = UDim2.fromOffset(if compact then 34 else 50, if compact then 34 else 50),
			Parent = button,
		})
		DockArt.Draw(art, tabName)

		local tileLabel = Kit.Label({
			Text = dockTitles[tabName] or TABS[tabName].title,
			Font = Kit.FontHeavy,
			TextColor3 = Color.Foam,
			TextSize = tileTextSize,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -1),
			Size = UDim2.new(1, 0, 0, if compact then TextSize.Caption + 2 else math.max(20, TextSize.Caption + 6)),
			Parent = button,
		})
		Kit.TextStroke(tileLabel, Color.Ink, 1.2)

		if tabName == "Backpack" or tabName == "Pond" or tabName == "Index" then
			-- Counter pill: neutral information, always Deep (Fn.refreshFromState sets the text).
			local badge = Kit.Label({
				Text = "…",
				TextSize = TextSize.Caption,
				Font = badgeFont,
				TextColor3 = Color.Foam,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = false,
				AnchorPoint = if compact then Vector2.new(0.5, 0.5) else Vector2.new(1, 0),
				Position = if compact then UDim2.fromScale(0.5, 0) else UDim2.new(1, 4, 0, -4),
				Size = UDim2.fromOffset(badgeWidth, Const.TRAY_BADGE_HEIGHT),
				BackgroundColor3 = Color.Deep,
				BackgroundTransparency = 0,
				ZIndex = button.ZIndex + 2,
				Parent = button,
			})
			Kit.Corner(badge, Radius.S)
			Kit.Stroke(badge, Color.Ink, Stroke.Hairline)
			Kit.TextStroke(badge, Color.Ink, 1.1)
			menuLabels[tabName] = badge
			table.insert(trayBadges, badge)
		end
		if tabName == "Backpack" or tabName == "Index" then
			-- The Coral "look here" dot, apart from the count. Desktop: just left of this tile's
			-- own count chip (chip right edge at +4, 20 tall, top at -4), so it reads as this
			-- tile's alert; top-left sat beside the neighbouring tile's overhanging chip.
			-- Phones: at the left edge under the count chip.
			local dot = Kit.Badge(button, "!")
			dot.Name = "AlertDot"
			dot.Position = if compact
				then UDim2.new(0, Space.XS, 0.45, 0)
				else UDim2.new(1, 4 - badgeWidth - Space.XS - 10, 0, -4 + Const.TRAY_BADGE_HEIGHT / 2)
			dot.Visible = false
			alertDots[tabName] = dot
		end
		button.Activated:Connect(function()
			if currentTab == tabName then
				HUDController.ClosePanel()
			else
				HUDController.OpenTab(tabName)
			end
		end)
	end

	-- Settings. Desktop: its own dock tile at the bottom right, in the tray's style. Phones: the
	-- tray's last tile (the bottom-right corner belongs to the jump button, Kit.Compact; it used
	-- to be a dock right of the tray, which reached into the jump clearance with 7 tabs).
	local settingsHost: GuiObject
	if compact then
		settingsHost = trayButtons
	else
		local settingsDock = Kit.Panel({
			Name = "SettingsDock",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -rightMargin, 1, -18),
			Size = UDim2.fromOffset(menuButtonWidth + menuPadX * 2, menuHeight),
			Parent = gui,
		})
		Kit.Gradient(settingsDock, Color.Abyss, Color.Ink)
		Kit.Trim(settingsDock, Color.Brass)

		local settingsDockInner = Kit.Frame({
			Name = "Inner",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = settingsDock,
		})
		Kit.Padding(settingsDockInner, menuPadX, menuPadY)
		settingsHost = settingsDockInner
	end

	local settingsDockColor = Color.Shoal
	local settingsDockButton = Kit.Button({
		Name = "SettingsButton",
		Text = "",
		BackgroundColor3 = WHITE,
		Size = if compact then UDim2.new(0, menuButtonWidth, 1, 0) else UDim2.fromScale(1, 1),
		LayoutOrder = #TAB_ORDER + 1,
		Parent = settingsHost,
	})
	if compact then
		table.insert(trayTiles, settingsDockButton)
	end
	-- Shows the tiles the player's state has earned (F2) and re-fits the tray: on a phone the
	-- tiles widen again as the count drops (compactTileWidth), on desktop the tray just narrows.
	-- A tile that appears after the first snapshot wears a static NEW badge until it is opened
	-- (no pulse: a fact, not a nag) and a one-line toast names it.
	local function relayoutTray()
		local snapshot = ClientState.Snapshot
		local shownCount = 0
		for _, tabName in TAB_ORDER do
			local dockTile = onboard.tiles[tabName]
			if dockTile then
				local show = onboard.tileShown(tabName)
				if show and snapshot and not onboard.shown[tabName] then
					onboard.shown[tabName] = true
					if onboard.baselined and not dockTile.Visible and not onboard.newBadges[tabName] then
						local badge = Kit.Badge(dockTile, "NEW")
						badge.Name = "NewBadge"
						-- Desktop: the free top-left corner (the count chip is top-right). Phones: over
						-- the art, since the count chip spans the top edge there.
						badge.Position = if compact then UDim2.fromScale(0.5, 0.5) else UDim2.fromOffset(6, 4)
						onboard.newBadges[tabName] = badge
						HUDController.Toast(`New in your dock: {TABS[tabName].title}`, "info")
					end
				end
				dockTile.Visible = show
				if show then
					shownCount += 1
				end
			end
		end
		if snapshot then
			onboard.baselined = true
		end
		trayTileCount = shownCount + (if compact then 1 else 0)
		local width = if compact then compactTileWidth() else menuButtonWidth
		menu.Size = UDim2.fromOffset(trayWidthFor(width), menuHeight)
		if compact then
			for _, trayTile in trayTiles do
				trayTile.Size = UDim2.new(0, width, 1, 0)
			end
			for _, badge in trayBadges do
				badge.Size = UDim2.fromOffset(math.min(badgeWidth, width - Space.XS), Const.TRAY_BADGE_HEIGHT)
			end
		end
	end
	onboard.relayoutTray = relayoutTray
	relayoutTray()
	if compact then
		-- Re-fit the tray when the viewport or the HUD scale changes (a resize, a rotation).
		hudScale:GetPropertyChangedSignal("Scale"):Connect(relayoutTray)
		local camera = Workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayoutTray)
		end
	end
	setCorner(settingsDockButton, Radius.M)
	Kit.Gradient(settingsDockButton, settingsDockColor, settingsDockColor:Lerp(Color.Ink, 0.72))
	Kit.Stroke(settingsDockButton, settingsDockColor:Lerp(Color.Foam, 0.34), Stroke.Hairline)
	Kit.Gloss(settingsDockButton)
	Kit.HoverScale(settingsDockButton, 1.05)

	local settingsArt = Kit.Frame({
		Name = "Art",
		BackgroundTransparency = 1,
		-- Icon only on phones (no label), so it centres in the tile.
		AnchorPoint = if compact then Vector2.new(0.5, 0.5) else Vector2.new(0.5, 0),
		Position = if compact then UDim2.fromScale(0.5, 0.5) else UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(if compact then 34 else 50, if compact then 34 else 50),
		Parent = settingsDockButton,
	})
	DockArt.Draw(settingsArt, "Settings")

	local settingsDockLabel = Kit.Label({
		Text = settingsTitle,
		Font = Kit.FontHeavy,
		TextColor3 = Color.Foam,
		TextSize = tileTextSize,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, if compact then TextSize.Caption + 2 else math.max(20, TextSize.Caption + 6)),
		Visible = settingsTitle ~= "",
		Parent = settingsDockButton,
	})
	Kit.TextStroke(settingsDockLabel, Color.Ink, 1.2)
	settingsDockButton.Activated:Connect(function()
		if settingsModal and settingsModal.IsOpen() then
			settingsModal.Close()
		else
			HUDController.OpenSettings()
		end
	end)

	-- Centre: management panel + Guide & Settings modals.
	panel = ManagementPanel.Create(gui, HUDController.ClosePanel)
	if compact then
		-- Phones: the panel stops just above the dock, so the dock (the one way to switch tabs)
		-- stays visible and tappable while a panel is open. Centred at 84% height it covered the
		-- dock's icons on an iPhone 7 (sweep 2026-12-19) and a tab tap hit the panel instead.
		panel.root.AnchorPoint = Vector2.new(0.5, 1)
		panel.root.Position = UDim2.new(0.5, 0, 1, -(menuTopFromBottom + Const.PANEL_DOCK_GAP))
		panel.root.Size = UDim2.new(0.92, -8, Const.PANEL_COMPACT_HEIGHT, -(menuTopFromBottom + Const.PANEL_DOCK_GAP))
	end
	ManagementPanel.SetBackpackHandlers(panel, {
		onSortChanged = function(nextSort: SortMode)
			backpackSort = nextSort
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onFilterChanged = function(nextFilter: FilterMode)
			backpackFilter = nextFilter
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onSearchChanged = function(nextQuery: string)
			backpackSearch = nextQuery
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onBulkSell = Fn.bulkSellUnlocked,
		onEquipBest = Fn.equipBestPond,
	})
	guideModal = GuideModal.Create(gui, { onAction = HUDController.RunAction })
	oddsModal = OddsModal.Create(gui)
	onboard.welcome = WelcomeBack.Create(gui, {
		claimDaily = Fn.claimDailyReward,
		goFish = function()
			HUDController.RunAction({ kind = "Travel", target = "Fishing", label = "" })
		end,
		welcomePull = HUDController.WelcomePull,
	})
	pondFullModal = PondFullModal.Create(gui, {
		unlockSlot = function()
			request("BuySlot", function()
				AudioController.Play("Purchase")
				HUDController.Toast("Pond slot unlocked! Place your catch from the Backpack.", "good")
			end)
		end,
		buyPass = StorePage.Buy,
		managePond = function()
			HUDController.OpenTab("Pond")
		end,
		priceFor = StorePage.PriceFor,
	})
	StorePage.SetHandlers({
		toast = HUDController.Toast,
		refresh = function()
			if currentTab == "Store" then
				refreshPanel()
			end
		end,
		openTab = HUDController.OpenTab,
		openOdds = function(buildSheet: () -> OddsModal.OddsSheet)
			oddsModal.Open(buildSheet)
		end,
	})
	settingsModal = SettingsModal.Create(gui)

	refreshDailyButton(ClientState.Snapshot)
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The mid-band position depends on the viewport, the UI scale and the panel's own height.
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateRightStackLayout)
	hudScale:GetPropertyChangedSignal("Scale"):Connect(updateRightStackLayout)
	teleportPanel:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateRightStackLayout)
	updateRightStackLayout()
end

-- World prompts (vendors + neighbour feeding) ---------------------------------------------

function Fn.onPromptTriggered(prompt: ProximityPrompt)
	local openPanel = prompt:GetAttribute("OpenPanel")
	if type(openPanel) == "string" then
		HUDController.OpenTab(openPanel)
		return
	end

	if prompt:GetAttribute("Action") == "Bless" then
		local pondModel = prompt:FindFirstAncestorWhichIsA("Model")
		while pondModel and pondModel:GetAttribute("Plot") == nil do
			pondModel = pondModel:FindFirstAncestorWhichIsA("Model")
		end
		local plot = if pondModel then pondModel:GetAttribute("Plot") else nil
		local pond = if type(plot) == "number" then ClientState.Ponds[plot] else nil
		if not pond or pond.ownerUserId == 0 then
			HUDController.Toast("This pond has no owner yet.", "info")
		elseif pond.ownerUserId == player.UserId then
			HUDController.Toast("Visit a neighbour's pond to share a blessing.", "info")
		else
			request("Bless", function()
				AudioController.Play("Blessing")
				local character = player.Character
				local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") then
					FloatingText.Spawn(
						hrp.Position + Vector3.new(0, 3.5, 0),
						`+{math.floor(PondConfig.Blessing.LuckBonus * 100 + 0.5)}% LUCK!`,
						Color.Kelp:Lerp(Color.Foam, 0.3),
						1.1
					)
				end
			end, pond.ownerUserId)
		end
	end
end

function HUDController.Init()
	Kit.SetSoundHandler(function(eventName: string)
		AudioController.Play(eventName)
	end)
	build()
	SpectacleBanner.Init(gui)
	ClientSettings.OnChanged(Fn.applyClientSettings)
	refreshGold()
	Fn.refreshWeather()
	refreshBuffs()
end

function HUDController.Start()
	player:GetAttributeChangedSignal("Gold"):Connect(refreshGold)
	player:GetAttributeChangedSignal("GoldPerSec"):Connect(refreshGold)
	player:GetAttributeChangedSignal("FriendBonusPct"):Connect(refreshBuffs)
	-- A Tide Reset opens the Ember Grotto: unlock its teleport button and Travel row.
	player:GetAttributeChangedSignal("TideLevel"):Connect(function()
		refreshTeleportLocks()
		if currentTab == "Travel" then
			refreshPanel()
		end
	end)
	Workspace:GetAttributeChangedSignal("Weather"):Connect(Fn.refreshWeather)
	Workspace:GetAttributeChangedSignal("WeatherEndsAt"):Connect(function()
		refreshWeatherTimer()
		refreshWeatherForecast()
	end)
	Workspace:GetAttributeChangedSignal("WeatherNext"):Connect(refreshWeatherForecast)
	ClientState.OnState(Fn.refreshFromState)
	ClientState.OnState(function(snapshot: Snapshot)
		StorePage.OnSnapshot(snapshot)
		-- Odds follow live state (pity) while the sheet is open.
		if oddsModal then
			oddsModal.Refresh()
		end
	end)
	player:GetAttributeChangedSignal("HeldUid"):Connect(function()
		if currentTab == "Backpack" then
			refreshPanel()
		end
	end)
	-- Sell prices include the live Gold event (ClientState.SellPrice): redraw them when it changes.
	Workspace:GetAttributeChangedSignal("LiveGold"):Connect(function()
		if currentTab == "Backpack" then
			refreshPanel()
		end
	end)
	-- The Travel tab lists neighbours' ponds, which change as players join and leave.
	ClientState.OnPond(function()
		if currentTab == "Travel" then
			refreshPanel()
		end
	end)

	Net.Event("Notify").OnClientEvent:Connect(function(text: string, kind: string?)
		HUDController.Toast(text, kind)
	end)

	-- F2: once the player can play (Player.Presence; a pre-roll ad may run first), play the
	-- toasts raised meanwhile in order and check for the welcome-back card.
	task.spawn(function()
		Onboarding.WaitForPresence(player, math.huge)
		onboard.present = true
		local queued = onboard.queued
		onboard.queued = {}
		for index, entry in queued do
			task.delay((index - 1) * 0.6, HUDController.Toast, entry.text, entry.kind)
		end
		onboard.maybeShowWelcomeBack()
	end)
	ClientState.OnState(function()
		onboard.maybeShowWelcomeBack()
	end)
	for _, attribute in { Onboarding.Attributes.AwaySeconds, Onboarding.Attributes.OfflineGold } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			-- A beat, so the offline Gold (set right after the time away) lands on the same card.
			task.delay(1, onboard.maybeShowWelcomeBack)
		end)
	end
	Net.Event("Announce").OnClientEvent:Connect(Fn.announce)
	ProximityPromptService.PromptTriggered:Connect(Fn.onPromptTriggered)

	-- PC keyboard shortcuts: Esc closes open panel/modals; 1..7 switches tabs when no TextBox is focused.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			-- A pop-up (Odds, Guide, Settings, Pond Full) closes itself on Escape through the
			-- Modal shell; only the top layer closes, so the panel under it stays open.
			if Modal.IsAnyOpen() then
				return
			end
			if
				currentTab ~= nil
				or (guideModal and guideModal.IsOpen())
				or (settingsModal and settingsModal.IsOpen())
			then
				HUDController.ClosePanel()
			end
			return
		end
		if gameProcessed or currentTab == nil then
			return
		end
		local tabIndex: number? = nil
		if input.KeyCode == Enum.KeyCode.One then
			tabIndex = 1
		elseif input.KeyCode == Enum.KeyCode.Two then
			tabIndex = 2
		elseif input.KeyCode == Enum.KeyCode.Three then
			tabIndex = 3
		elseif input.KeyCode == Enum.KeyCode.Four then
			tabIndex = 4
		elseif input.KeyCode == Enum.KeyCode.Five then
			tabIndex = 5
		elseif input.KeyCode == Enum.KeyCode.Six then
			tabIndex = 6
		elseif input.KeyCode == Enum.KeyCode.Seven then
			tabIndex = 7
		end
		if tabIndex then
			local targetTab = onboard.shownTabs()[tabIndex] -- F2: the n-th tile the player can see
			if targetTab and targetTab ~= currentTab then
				HUDController.OpenTab(targetTab)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			refreshCastSubLabel()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			refreshBuffs()
			refreshWeatherTimer()
			refreshWeatherForecast()
			if currentTab == "Baits" and merchantStock then
				local serverNow = Workspace:GetServerTimeNow()
				if serverNow >= merchantStock.resetsAt then
					if serverNow >= merchantNextFetchAt then
						merchantNextFetchAt = serverNow + Const.MERCHANT_REFETCH_GAP
						Fn.fetchMerchantStock()
					end
				else
					refreshPanel()
				end
			elseif currentTab == "Index" and #Seasons.List > 0 then
				-- Seasonal countdowns; the panel diffs rows and only rebuilds the grid
				-- when a countdown's minute changes.
				refreshPanel()
			end
		end
	end)
end

-- Places a backpack creature in the first free pond slot (catch card "Place now" and the
-- Backpack's Place). Yields. A full pond opens the Pond Full pop-up (next Gold slot, Robux
-- pond passes, swap a fish out) instead of failing with a toast. Returns true if placed.
function HUDController.PlaceCreature(uid: string): boolean
	local snapshot = ClientState.Snapshot
	if not snapshot then
		return false
	end
	local slot = Fn.firstEmptySlot(snapshot)
	if not slot then
		if pondFullModal then
			pondFullModal.Open(snapshot)
		end
		return false
	end
	local response = Net.Invoke("PondPlace", uid, slot)
	if not response.ok then
		HUDController.Toast(tostring(response.error or "Couldn't place that fish."), "bad")
		return false
	end
	HUDController.Toast("Placed in your pond!", "good")
	return true
end

-- Whether the pond has a free slot right now (the catch card labels its button from this).
function HUDController.HasFreePondSlot(): boolean
	local snapshot = ClientState.Snapshot
	return snapshot ~= nil and Fn.firstEmptySlot(snapshot) ~= nil
end

-- The Daily claim + Guide (?) row, for the left column (SidebarController.MountUtility).
function HUDController.GetUtilityRow(): Frame
	return utilityRowFrame :: Frame
end

return HUDController
