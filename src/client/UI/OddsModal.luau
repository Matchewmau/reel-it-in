--!strict
-- "Odds" disclosure modal for every randomized purchase (Rod Shrine, Bait Crate,
-- Shrine Blessings). Paid-random-items policy: every outcome with its chance, the
-- chances summing to 100%, shown before purchase behind a labelled button, and kept
-- current (Refresh() rebuilds the open sheet when state such as pity changes).
--
-- Sheets are built from the same config the server rolls with (Rods.GetPullOdds,
-- Baits.GetCrateOdds), so the disclosure cannot drift from the roll.
--
-- Built on the shared pop-up shell (UI/Modal.luau): Abyss body with Brass trim, a Driftwood
-- sign header, Coral close top-right. Each outcome row carries its rarity three ways (colour
-- stripe, tier pips, tier name) so the table reads without colour, and the pity counter
-- sits at the top as a bar ("Epic+ guaranteed in 12 pulls") rather than in the footnotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)

local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)

type Rarity = Types.Rarity

export type OddsLine = {
	label: string,
	pct: number?, -- nil = section header
	color: Color3?,
	rarity: Rarity?, -- outcome rarity: drawn as stripe + pips + tier name
}

export type PityInfo = {
	current: number, -- pulls since the last Epic+
	threshold: number, -- the pull that is guaranteed Epic+
	unit: string?, -- what is counted: "pull" (nil), "crate" or "cast"
	reward: string?, -- what is guaranteed: "Epic+" (nil) or e.g. "A Secret" (the Secret Compass)
	color: Color3?, -- bar and rim colour (nil = the Epic rarity colour)
}

export type OddsSheet = {
	title: string,
	subtitle: string?,
	lines: { OddsLine },
	notes: { string },
	pity: PityInfo?, -- shown as a bar above the table
	pities: { PityInfo }?, -- several bars (the Rod Shrine's Epic+ / Legendary+ / Mythic), after `pity`
}

export type Handle = {
	Open: (build: () -> OddsSheet) -> (),
	Refresh: () -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local C = Kit.Color
local T = Kit.Tokens
local OddsModal = {}

-- Paid-random-items policy: rounding is allowed with a note that the rounded figures
-- may not total 100% (the unrounded chances do).
local ROUNDING_NOTE = "Rounded figures may not add up to exactly 100%."
local NO_BOOST_NOTE = "No boosts apply: Luck, weather and live events never change these odds."
-- Above the management panel it opens from (Shop, Store).
local MODAL_ZINDEX = 50

-- Sheet builders --------------------------------------------------------------------------

local function addPullLines(lines: { OddsLine }, pity: Rods.RodPity, guaranteeEpic: boolean, minRarity: Rarity?)
	local total = 0
	for _, entry in Rods.GetPullOdds(pity, guaranteeEpic, minRarity) do
		local def = Rods.Get(entry.rodId)
		local rarity: Rarity = entry.rarity
		table.insert(lines, {
			label = if def then def.name else entry.rodId,
			pct = entry.pct,
			color = Kit.RarityColor(rarity),
			rarity = rarity,
		})
		total += entry.pct
	end
	table.insert(lines, { label = "Total", pct = total, color = C.Mist })
end

local function tierLabel(rarity: Rarity): string
	return if rarity == "Mythic" then "Mythic" else `{rarity}+`
end

-- Gold pulls: one line per pity tier (Rods.PityTiers), then the long-run rates.
local function shrinePityNotes(pity: Rods.RodPity): { string }
	local notes: { string } = {}
	for _, tier in Rods.PityTiers do
		local left = Rods.PullsUntilPity(pity, tier.key)
		if left then
			local count = tier.threshold - left
			table.insert(
				notes,
				if left <= 1
					then `{tierLabel(tier.rarity)} guaranteed on your next pull.`
					else `{tierLabel(tier.rarity)} guaranteed in {left} pulls (pity {count}/{tier.threshold}).`
			)
		end
	end
	table.insert(
		notes,
		"Each counter resets when that tier or better lands. When two are due on the same pull, the higher one wins."
	)
	table.insert(
		notes,
		`With pity, the long-run rates are at least {Format.Odds(Rods.ConsolidatedRate("Epic") * 100)} Epic+, {Format.Odds(
			Rods.ConsolidatedRate("Legendary") * 100
		)} Legendary+ and {Format.Odds(Rods.ConsolidatedRate("Mythic") * 100)} Mythic per pull ({Format.Odds(
			Rods.ChanceAtLeast("Epic") * 100
		)} / {Format.Odds(Rods.ChanceAtLeast("Legendary") * 100)} / {Format.Odds(Rods.ChanceAtLeast("Mythic") * 100)} before pity).`
	)
	table.insert(notes, "Gold pulls and free pulls share these counters. Robux Shrine Blessings have their own.")
	table.insert(notes, NO_BOOST_NOTE)
	table.insert(notes, ROUNDING_NOTE)
	return notes
end

-- Robux Shrine Blessings: their own Epic+ counter only.
local function blessingPityNotes(pity: number): { string }
	local left = Rods.PullsUntilPity({ epic = pity }) or 1
	return {
		if left <= 1
			then "Epic+ guaranteed on your next pull."
			else `Epic+ guaranteed in {left} pulls (pity {pity}/{Rods.Gacha.PityThreshold}).`,
		`With pity, the long-run Epic+ rate is at least {Format.Odds(Rods.ConsolidatedEpicRate() * 100)} per pull ({Format.Odds(
			Rods.EpicPlusChance() * 100
		)} before pity).`,
		"Shrine Blessings keep their own pity counter, separate from Gold pulls, and it resets on any Epic+.",
		NO_BOOST_NOTE,
		ROUNDING_NOTE,
	}
end

-- One shrine pull at the player's current pity (Gold pulls). `welcome` = the next single pull is
-- the free welcome pull (Rods.IsWelcomePull), which is Rods.WelcomeMinRarity or better.
function OddsModal.ShrineSheet(pity: Rods.RodPity, welcome: boolean?): OddsSheet
	local lines: { OddsLine } = {}
	local notes = shrinePityNotes(pity)
	if welcome then
		local minRarity: Rarity = Rods.WelcomeMinRarity()
		table.insert(lines, { label = `Your free welcome pull ({minRarity} or better)` })
		addPullLines(lines, pity, false, minRarity)
		table.insert(lines, { label = "Every pull after it" })
		addPullLines(lines, pity, false)
		table.insert(notes, 1, `Your first pull is free and always a new rod ({minRarity} or better).`)
	else
		table.insert(lines, { label = "Your next pull" })
		addPullLines(lines, pity, false)
	end
	-- What each guarantee pull rolls (only the ones not already the next pull).
	local due = Rods.DuePity(pity)
	for index = #Rods.PityTiers, 1, -1 do
		local tier = Rods.PityTiers[index]
		local rarity: Rarity = tier.rarity
		if due ~= rarity then
			table.insert(lines, { label = `Pity pull (guaranteed {tierLabel(rarity)})` })
			addPullLines(lines, Rods.PityDueAt(rarity), false)
		end
	end
	table.insert(notes, 2, `Every Gold pull costs {Format.Number(Rods.Gacha.PullCost)} Gold, however many you buy.`)
	local pities: { PityInfo } = {}
	for _, tier in Rods.PityTiers do
		local left = Rods.PullsUntilPity(pity, tier.key)
		if left then
			local rarity: Rarity = tier.rarity
			table.insert(pities, {
				current = tier.threshold - left,
				threshold = tier.threshold,
				reward = tierLabel(rarity),
				color = Kit.RarityColor(rarity),
			})
		end
	end
	return {
		title = "ROD SHRINE ODDS",
		subtitle = "Each pull gives one rod. Duplicates add a shard toward the rod's next star.",
		lines = lines,
		notes = notes,
		pities = pities,
	}
end

-- A Robux Shrine Blessing: the first pull is guaranteed Epic+, the rest roll normally.
function OddsModal.BlessingSheet(name: string, pulls: number, pity: number): OddsSheet
	local lines: { OddsLine } = {}
	table.insert(lines, { label = "First pull (guaranteed Epic+)" })
	addPullLines(lines, { epic = pity }, true)
	if pulls > 1 then
		table.insert(lines, { label = `Pulls 2-{pulls} (each, pity applies)` })
		addPullLines(lines, { epic = 0 }, false)
	end
	return {
		title = string.upper(name) .. " ODDS",
		subtitle = `{pulls} pull{if pulls == 1 then "" else "s"}. Paid with Robux.`,
		lines = lines,
		notes = blessingPityNotes(pity),
		pity = { current = pity, threshold = Rods.Gacha.PityThreshold },
	}
end

local function addCrateLines(lines: { OddsLine }, pity: number)
	local total = 0
	for _, entry in Baits.GetCrateOdds(pity) do
		local def = Baits.Get(entry.baitId)
		local rarity: Rarity = entry.rarity
		table.insert(lines, {
			label = `{if def then def.name else entry.baitId} x{entry.amount}`,
			pct = entry.pct,
			color = Kit.RarityColor(rarity),
			rarity = rarity,
		})
		total += entry.pct
	end
	table.insert(lines, { label = "Total", pct = total, color = C.Mist })
end

-- One Bait Crate at the player's current crate pity.
function OddsModal.CrateSheet(pity: number?): OddsSheet
	local current = pity or 0
	local crate = Baits.Crate
	local lines: { OddsLine } = {}
	table.insert(lines, { label = "Your next crate" })
	addCrateLines(lines, current)
	if not Baits.IsCratePity(current) then
		table.insert(lines, { label = `Pity crate (guaranteed {crate.PityMinRarity}+ bait)` })
		addCrateLines(lines, crate.PityThreshold - 1)
	end
	local untilPity = math.max(1, crate.PityThreshold - current)
	return {
		title = "BAIT CRATE ODDS",
		subtitle = `One bundle per crate ({Format.Number(crate.Cost)} Gold each, however many you open).`,
		lines = lines,
		notes = {
			if untilPity <= 1
				then `{crate.PityMinRarity}+ bait guaranteed in your next crate.`
				else `{crate.PityMinRarity}+ bait guaranteed within {untilPity} crates (pity {current}/{crate.PityThreshold}).`,
			`With pity, the long-run {crate.PityMinRarity}+ rate is {Format.Odds(
				Baits.ConsolidatedCrateChaseRate() * 100
			)} per crate ({Format.Odds(Baits.CrateChaseChance() * 100)} before pity).`,
			`Stock: {crate.StockPerRotation} crates per player every {math.floor(Baits.Merchant.RotationSeconds / 60)} minutes.`,
			NO_BOOST_NOTE,
			ROUNDING_NOTE,
		},
		pity = { current = current, threshold = crate.PityThreshold, unit = "crate" },
	}
end

-- Modal ----------------------------------------------------------------------------------

local PIPS_WIDTH = 56 -- seven 6 px pips plus gaps (Secret), so names line up whatever the tier
local TIER_WIDTH = 100 -- room for the widest tier pill ("LEGENDARY")
local PCT_WIDTH = 68

function OddsModal.Create(parentGui: ScreenGui): Handle
	local compact = Kit.IsCompact()
	local builder: (() -> OddsSheet)? = nil

	-- The shared shell (UI/Modal) owns the scrim, sign, close button, Escape / ButtonB, focus
	-- and one-at-a-time; the window keeps the names playtests use (OddsWindow.Title,
	-- OddsWindow.Close, BackdropDismiss).
	local modal = Modal.Create(parentGui, {
		name = "Odds",
		title = "",
		subtitle = "",
		size = {
			desktop = UDim2.fromScale(0.5, 0.74),
			compact = UDim2.fromScale(0.88, 0.86),
			max = Vector2.new(480, 520),
		},
		zIndex = MODAL_ZINDEX,
		body = "Scroll",
		bodyName = "Lines",
	})
	local scroll = modal.Body :: ScrollingFrame
	Kit.List(scroll, Enum.FillDirection.Vertical, T.Space.XS)
	Kit.Padding(scroll, T.Space.XS, T.Space.XS)

	local rowHeight = if compact then 34 else 30

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	-- Pity on a Shoal card at the top of the table: the sentence plus a bar toward Epic+.
	local function addPityMeter(pity: PityInfo, order: number)
		local untilPity = math.max(1, pity.threshold - pity.current)
		local reward = pity.reward or "Epic+"
		local tint = pity.color or Kit.RarityColor("Epic")
		local card = Kit.Frame({
			Name = "PityMeter",
			BackgroundColor3 = C.Shoal,
			Size = UDim2.new(1, -8, 0, 52),
			LayoutOrder = order,
			ZIndex = 53,
			Parent = scroll,
		})
		Kit.Corner(card, T.Radius.S)
		Kit.Stroke(card, tint, T.Stroke.Hairline)
		local headline = Kit.Label({
			Text = if untilPity <= 1
				then `{reward} guaranteed on your next {pity.unit or "pull"}`
				else `{reward} guaranteed in {untilPity} {pity.unit or "pull"}s`,
			Font = Kit.FontHeavy,
			TextSize = 16,
			TextColor3 = C.Foam,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(10, 5),
			Size = UDim2.new(1, -(PCT_WIDTH + 20), 0, 22),
			ZIndex = 54,
			Parent = card,
		})
		Kit.TextStroke(headline, C.Ink, 1.2)
		Kit.Label({
			Text = `pity {pity.current}/{pity.threshold}`,
			TextSize = T.Text.Caption,
			TextColor3 = C.Mist,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 5),
			Size = UDim2.fromOffset(PCT_WIDTH + 20, 22),
			ZIndex = 54,
			Parent = card,
		})
		local bar = Kit.ProgressBar({
			Position = UDim2.fromOffset(10, 32),
			Size = UDim2.new(1, -20, 0, 10),
			ZIndex = 54,
			Parent = card,
		}, tint)
		bar.set(pity.current / math.max(1, pity.threshold), true)
	end

	local function addSectionHeader(text: string, order: number)
		local header = Kit.Label({
			Text = string.upper(text),
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Brass,
			Size = UDim2.new(1, -8, 0, 24),
			LayoutOrder = order,
			ZIndex = 53,
			Parent = scroll,
		})
		Kit.TextStroke(header, C.Ink, 1.1)
	end

	local function addOutcomeRow(line: OddsLine, pct: number, order: number)
		local maybeRarity: Rarity? = line.rarity
		local row = Kit.Frame({
			Size = UDim2.new(1, -8, 0, rowHeight),
			BackgroundColor3 = C.Deep,
			LayoutOrder = order,
			ZIndex = 53,
			Parent = scroll,
		})
		Kit.Corner(row, T.Radius.S)
		Kit.Stroke(row, C.Ink, T.Stroke.Hairline)

		local nameLeft = 10
		if maybeRarity then
			-- (Annotated local: the analyzer widens the narrowed union to string otherwise.)
			local rarity: Rarity = maybeRarity
			-- Colour stripe, tier pips and tier name: rarity never rides on colour alone.
			local stripe = Kit.Frame({
				Name = "RarityStripe",
				BackgroundColor3 = Kit.RarityColor(rarity),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.new(0, 5, 1, 0),
				ZIndex = 54,
				Parent = row,
			})
			Kit.Corner(stripe, 3)
			local pipsHolder = Kit.Frame({
				Name = "PipsHolder",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.new(0, PIPS_WIDTH, 1, 0),
				ZIndex = 54,
				Parent = row,
			})
			local pips = Kit.RarityPips(pipsHolder, rarity, 6)
			pips.AnchorPoint = Vector2.new(0, 0.5)
			pips.Position = UDim2.fromScale(0, 0.5)
			nameLeft = 12 + PIPS_WIDTH + 6

			Kit.Pill({
				Name = "Tier",
				Text = string.upper(rarity),
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -(PCT_WIDTH + 6), 0.5, 0),
				ZIndex = 54,
				Parent = row,
			}, Kit.RarityColor(rarity))
		end

		local isTotal = line.rarity == nil and line.color == C.Mist
		Kit.Label({
			Name = "Outcome",
			Text = line.label,
			TextSize = 15,
			TextColor3 = if isTotal then C.Mist else C.Foam,
			Position = UDim2.fromOffset(nameLeft, 0),
			Size = UDim2.new(1, -(nameLeft + (if maybeRarity then TIER_WIDTH else 0) + PCT_WIDTH + 12), 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			ZIndex = 54,
			Parent = row,
		})
		Kit.Label({
			Name = "Chance",
			Text = Format.Odds(pct),
			Font = Kit.FontHeavy,
			TextSize = 16,
			TextColor3 = if isTotal then C.Mist else C.Foam,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 0),
			Size = UDim2.new(0, PCT_WIDTH, 1, 0),
			ZIndex = 54,
			Parent = row,
		})
	end

	local function render()
		local build = builder
		if not build then
			return
		end
		local sheet = build()
		modal.SetTitle(sheet.title)
		modal.SetSubtitle(sheet.subtitle or "")
		clear()
		local order = 0
		local pity = sheet.pity
		if pity then
			order += 1
			addPityMeter(pity, order)
		end
		local extras: { PityInfo } = sheet.pities or {}
		for _, extra in extras do
			order += 1
			addPityMeter(extra, order)
		end
		for _, line in sheet.lines do
			order += 1
			local pct = line.pct
			if pct == nil then
				addSectionHeader(line.label, order)
			else
				addOutcomeRow(line, pct, order)
			end
		end
		for _, note in sheet.notes do
			order += 1
			Kit.Label({
				Text = "• " .. note,
				Font = Kit.FontBody,
				TextSize = T.Text.Caption,
				TextColor3 = C.Mist,
				Size = UDim2.new(1, -8, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = order,
				ZIndex = 53,
				Parent = scroll,
			})
		end
	end

	-- However it closes (X, scrim, Escape, ButtonB, a bite, another pop-up opening).
	modal.OnClose(function()
		builder = nil
		clear()
	end)

	return {
		Open = function(build: () -> OddsSheet)
			builder = build
			render()
			scroll.CanvasPosition = Vector2.zero
			modal.Open()
		end,
		Refresh = function()
			if modal.IsOpen() then
				render()
			end
		end,
		Close = modal.Close,
		IsOpen = modal.IsOpen,
	}
end

return OddsModal
