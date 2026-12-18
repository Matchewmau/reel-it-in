--!strict
-- Two one-screen cards for the moments a session turns (retention build plan F2):
--
--   * Welcome back: after Onboarding.WelcomeBack.MinAwaySeconds away. One screen: what the pond
--     earned while away, the login claim if it is ready, what the water is doing now (weather and
--     the true forecast, any live Shoal Run), the Logbook week, and one button that goes fishing.
--     Read-only: every line comes from the snapshot or replicated attributes; the only actions
--     are the existing remotes the HUD already calls (ClaimDaily, Teleport).
--   * Learn the Ropes finale: when the last guide step completes, the free welcome rod pull is
--     the celebration ("end onboarding on a designed moment of joy"). The pull is the Rod Shrine's
--     own free first pull, so pressing it twice or later from the Shop can never pay twice.
--
-- Group A's Shoal attributes (ShoalZone / ShoalEndsAt / ShoalNext / ShoalNextAt on Workspace,
-- zone ids from Config/Shoals) and Group C's Logbook view may be absent: every read is guarded and
-- a missing one just drops its line.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Weather = require(Shared.Config.Weather)
local Shoals = require(Shared.Config.Shoals)
local Rods = require(Shared.Config.Rods)
local Glossary = require(Shared.Config.Glossary)

local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)
local Tokens = require(script.Parent.Tokens)

local T = Tokens
local C = Tokens.Color

type Snapshot = Types.Snapshot

export type Actions = {
	claimDaily: () -> (), -- the HUD's ClaimDaily request (toast + reveal included)
	goFish: () -> (), -- travel to the water the equipped bait works in
	welcomePull: () -> (), -- RodPull(1) through the HUD, with the reveal
}

export type WelcomeInfo = {
	awaySeconds: number,
	offlineGold: number?,
}

export type Handle = {
	OpenWelcome: (info: WelcomeInfo, snapshot: Snapshot?) -> (),
	OpenFinale: () -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	Window: GuiObject, -- for the finale's confetti
}

local MODAL_ZINDEX = 58 -- under PondFull (60) and the reveal, over the HUD
local WINDOW_WIDTH = 440
local DESKTOP_BUTTON_HEIGHT = 44

local WelcomeBack = {}

-- Lines ---------------------------------------------------------------------------------

local function weatherName(id: any): string?
	if Weather.IsWeatherId(id) then
		return Weather.Get(id).name
	end
	return nil
end

-- "Rain now · Storm in 3m": the forecast is always true (WeatherService rolls it in advance).
function WelcomeBack.WeatherLine(): string?
	local now = weatherName(Workspace:GetAttribute("Weather"))
	if not now then
		return nil
	end
	local nextName = weatherName(Workspace:GetAttribute("WeatherNext"))
	local endsAt = Workspace:GetAttribute("WeatherEndsAt")
	if nextName and nextName ~= now and type(endsAt) == "number" then
		local inSeconds = math.max(0, endsAt - Workspace:GetServerTimeNow())
		return `{now} now · {nextName} in {Format.Duration(inSeconds)}`
	end
	return `{now} now`
end

-- A Shoals zone id -> "the Abyss"; an unknown id spaced out ("FreshwaterRiver" -> "Freshwater River").
local function zoneName(zone: string): string
	local def = Shoals.GetZone(zone)
	if def then
		return def.name
	end
	return (string.gsub(zone, "(%l)(%u)", "%1 %2"))
end

-- Group A's Shoal Runs (F4): a live shoal, else the next one. Nil when the feature is not live.
function WelcomeBack.ShoalLine(): string?
	local now = Workspace:GetServerTimeNow()
	local zone = Workspace:GetAttribute("ShoalZone")
	local endsAt = Workspace:GetAttribute("ShoalEndsAt")
	if type(zone) == "string" and zone ~= "" and type(endsAt) == "number" and endsAt > now then
		return `A shoal is running in {zoneName(zone)} for {Format.Duration(endsAt - now)}!`
	end
	local nextZone = Workspace:GetAttribute("ShoalNext")
	local nextAt = Workspace:GetAttribute("ShoalNextAt")
	if type(nextZone) == "string" and nextZone ~= "" and type(nextAt) == "number" and nextAt > now then
		return `Next shoal: {zoneName(nextZone)} in {Format.Duration(nextAt - now)}`
	end
	return nil
end

-- The Logbook week (Group C, F3) from the snapshot; nil before that feature ships.
function WelcomeBack.LogbookLine(snapshot: Snapshot?): string?
	local logbook = if snapshot then snapshot.logbook else nil
	if not logbook or type(logbook.weekly) ~= "table" or #logbook.weekly == 0 then
		return nil
	end
	local done = 0
	for _, goal in logbook.weekly do
		if goal.done then
			done += 1
		end
	end
	return `{Glossary.Logbook}: {done}/{#logbook.weekly} goals this week`
end

-- Card ----------------------------------------------------------------------------------

function WelcomeBack.Create(parentGui: ScreenGui, actions: Actions): Handle
	local buttonHeight = Modal.ActionHeight(DESKTOP_BUTTON_HEIGHT)

	local modal = Modal.Create(parentGui, {
		name = "WelcomeBack",
		title = "WELCOME BACK",
		headerRole = "Driftwood",
		titleAlign = "Center",
		size = {
			desktop = UDim2.fromOffset(WINDOW_WIDTH, 0),
			compact = UDim2.fromOffset(WINDOW_WIDTH, 0),
			max = Vector2.new(WINDOW_WIDTH, math.huge),
		},
		zIndex = MODAL_ZINDEX,
		body = "Auto",
		closeSize = DESKTOP_BUTTON_HEIGHT,
	})
	local root = modal.Body
	Kit.List(root, Enum.FillDirection.Vertical, T.Space.S)
	local close = modal.Close

	local function clear()
		for _, child in root:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local order = 0
	local function line(text: string, color: Color3?, size: number?, font: Enum.Font?)
		order += 1
		Kit.Label({
			Name = `Line{order}`,
			Text = text,
			RichText = false,
			Font = font or Kit.FontBody,
			TextSize = size or T.Text.Body,
			TextColor3 = color or C.Foam,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			ZIndex = MODAL_ZINDEX + 2,
			Parent = root,
		})
	end

	local function button(name: string, text: string, role: Tokens.Role, onClick: () -> ())
		order += 1
		local item = Kit.RoleButton({
			Name = name,
			Text = text,
			TextSize = T.Text.Button, -- was the Kit.Button default (14): small on a 44 px button
			Size = UDim2.new(1, 0, 0, buttonHeight),
			LayoutOrder = order,
			ZIndex = MODAL_ZINDEX + 3,
			Parent = root,
		}, role, buttonHeight)
		item.Activated:Connect(function()
			close()
			onClick()
		end)
	end

	local function openWelcome(info: WelcomeInfo, snapshot: Snapshot?)
		clear()
		order = 0
		modal.SetScrimCloses(true)
		modal.SetTitle("WELCOME BACK")
		line(`You were away {Format.Duration(info.awaySeconds)}.`, C.Mist)
		local offline = info.offlineGold
		if offline and offline > 0 then
			line(`Your pond earned {Format.Number(offline)} Gold`, C.Sun, T.Text.Title, Kit.FontHeavy)
		end
		local daily = if snapshot then snapshot.daily else nil
		if daily and daily.canClaim then
			-- A second button, not a second screen: the claim is the one other thing worth a tap.
			button("ClaimDaily", `Claim day {daily.nextDay or daily.streak + 1} reward`, "Kelp", actions.claimDaily)
		end
		local weather = WelcomeBack.WeatherLine()
		if weather then
			line(weather)
		end
		local shoal = WelcomeBack.ShoalLine()
		if shoal then
			line(shoal, C.Lagoon)
		end
		local logbook = WelcomeBack.LogbookLine(snapshot)
		if logbook then
			line(logbook, C.Mist)
		end
		button("Play", "GO FISH", "Sun", actions.goFish)
		modal.Open()
	end

	local function openFinale()
		clear()
		order = 0
		-- The free pull must never be lost to a mis-tap: only the X (or Escape / ButtonB)
		-- closes this card, and the pull stays in the Rod Shrine either way.
		modal.SetScrimCloses(false)
		modal.SetTitle("LEARN THE ROPES: DONE!")
		line("You know the loop: catch, place, sell, grow.", C.Foam)
		line(
			`Here's your free {Glossary.WelcomePull}: {Rods.WelcomeMinRarity()} or better.`,
			C.Sun,
			T.Text.Title,
			Kit.FontHeavy
		)
		button("Pull", "PULL MY ROD!", "Sun", actions.welcomePull)
		modal.Open()
	end

	return {
		OpenWelcome = openWelcome,
		OpenFinale = openFinale,
		Close = close,
		IsOpen = modal.IsOpen,
		Window = modal.Window,
	}
end

return WelcomeBack
