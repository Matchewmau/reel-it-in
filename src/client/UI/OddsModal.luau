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
	-- The explanations (how pity resets, long-run rates, what changes the odds), one tap away
	-- behind a DETAILS button at the top of the sheet (Kit.DetailsSheet). `notes` stays short:
	-- the price and the rounding note, which the policy wants beside the figures.
	details: { Kit.DetailsSection }?,
	detailsLabel: string?, -- the button text (default "DETAILS")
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

-- Gold pulls: one line per pity tier (Rods.PityTiers), then the rules and the long-run rates.
-- Shown behind the sheet's DETAILS button; the meters at the top already say how far each is.
local function shrinePityDetails(pity: Rods.RodPity): { Kit.DetailsSection }
	local counters: { string } = {}
	for _, tier in Rods.PityTiers do
		local left = Rods.PullsUntilPity(pity, tier.key)
		if left then
			local count = tier.threshold - left
			table.insert(
				counters,
				if left <= 1
					then `{tierLabel(tier.rarity)}: guaranteed on your next pull.`
					else `{tierLabel(tier.rarity)}: guaranteed within {tier.threshold} pulls ({count} so far, {left} to go).`
			)
		end
	end
	table.insert(counters, "Each counter resets when that tier or better lands.")
	table.insert(counters, "If two are due on the same pull, the higher one wins.")
	table.insert(counters, "Gold pulls and free pulls share these counters. Robux Shrine Blessings have their own.")
	return {
		{ heading = "Pity", lines = counters },
		{
			heading = "Long-run rates",
			lines = {
				`Epic+ {Format.Odds(Rods.ConsolidatedRate("Epic") * 100)} per pull with pity ({Format.Odds(
					Rods.ChanceAtLeast("Epic") * 100
				)} without).`,
				`Legendary+ {Format.Odds(Rods.ConsolidatedRate("Legendary") * 100)} ({Format.Odds(
					Rods.ChanceAtLeast("Legendary") * 100
				)} without).`,
				`Mythic {Format.Odds(Rods.ConsolidatedRate("Mythic") * 100)} ({Format.Odds(
					Rods.ChanceAtLeast("Mythic") * 100
				)} without).`,
			},
		},
		{ heading = "Boosts", lines = { NO_BOOST_NOTE } },
	}
end

-- Robux Shrine Blessings: their own Epic+ counter only.
local function blessingPityDetails(pity: number): { Kit.DetailsSection }
	local left = Rods.PullsUntilPity({ epic = pity }) or 1
	return {
		{
			heading = "Pity",
			lines = {
				if left <= 1
					then "Epic+ guaranteed on your next pull."
					else `Epic+ guaranteed within {Rods.Gacha.PityThreshold} pulls ({pity} so far, {left} to go).`,
				"Shrine Blessings keep their own counter, separate from Gold pulls. It resets on any Epic+.",
			},
		},
		{
			heading = "Long-run rates",
			lines = {
				`Epic+ {Format.Odds(Rods.ConsolidatedEpicRate() * 100)} per pull with pity ({Format.Odds(
					Rods.EpicPlusChance() * 100
				)} without).`,
			},
		},
		{ heading = "Boosts", lines = { NO_BOOST_NOTE } },
	}
end

-- One shrine pull at the player's current pity (Gold pulls). `welcome` = the next single pull is
-- the free welcome pull (Rods.IsWelcomePull), which is Rods.WelcomeMinRarity or better.
function OddsModal.ShrineSheet(pity: Rods.RodPity, welcome: boolean?): OddsSheet
	local lines: { OddsLine } = {}
	local notes: { string } = {}
	if welcome then
		local minRarity: Rarity = Rods.WelcomeMinRarity()
		table.insert(lines, { label = `Your free welcome pull ({minRarity} or better)` })
		addPullLines(lines, pity, false, minRarity)
		table.insert(lines, { label = "Every pull after it" })
		addPullLines(lines, pity, false)
		table.insert(notes, `Your first pull is free and always a new rod ({minRarity} or better).`)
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
	table.insert(notes, `Every Gold pull costs {Format.Number(Rods.Gacha.PullCost)} Gold.`)
	table.insert(notes, ROUNDING_NOTE)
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
		subtitle = "One rod per pull. A duplicate adds a star shard.",
		lines = lines,
		notes = notes,
		pities = pities,
		details = shrinePityDetails(pity),
		detailsLabel = "HOW PITY WORKS",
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
		notes = { ROUNDING_NOTE },
		pity = { current = pity, threshold = Rods.Gacha.PityThreshold },
		details = blessingPityDetails(pity),
		detailsLabel = "HOW PITY WORKS",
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
		subtitle = `One bait bundle per crate. {Format.Number(crate.Cost)} Gold each.`,
		lines = lines,
		notes = { ROUNDING_NOTE },
		pity = { current = current, threshold = crate.PityThreshold, unit = "crate" },
		details = {
			{
				heading = "Pity",
				lines = {
					if untilPity <= 1
						then `{crate.PityMinRarity}+ bait guaranteed in your next crate.`
						else `{crate.PityMinRarity}+ bait guaranteed within {crate.PityThreshold} crates ({current} so far, {untilPity} to go).`,
					`The counter resets when {crate.PityMinRarity}+ bait lands.`,
				},
			},
			{
				heading = "Long-run rates",
				lines = {
					`{crate.PityMinRarity}+ {Format.Odds(Baits.ConsolidatedCrateChaseRate() * 100)} per crate with pity ({Format.Odds(
						Baits.CrateChaseChance() * 100
					)} without).`,
				},
			},
			{
				heading = "Stock",
				lines = {
					`{crate.StockPerRotation} crates per player every {math.floor(Baits.Merchant.RotationSeconds / 60)} minutes.`,
				},
			},
			{ heading = "Boosts", lines = { NO_BOOST_NOTE } },
		},
		detailsLabel = "HOW PITY WORKS",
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
		-- No reserved subtitle strip: the sheet's one-line intro shares the first row with the
		-- DETAILS button (phones gained two outcome rows from this).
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
	-- The rules and long-run rates open over the sheet (Kit.DetailsSheet), never in place of it.
	local details = Kit.DetailsSheet(modal.Window)
	local currentDetails: { Kit.DetailsSection }? = nil
	local currentTitle = ""

	local rowHeight = if compact then 34 else 30
	-- Phones: the colour stripe and the tier pill already carry the rarity (twice, never colour
	-- alone), so the pip column goes and the outcome name gets its 62 px back.
	local showPips = not compact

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

	-- Several pity counters (the Rod Shrine's Epic+ / Legendary+ / Mythic) share one card: a row
	-- each with the tier, a bar and the pulls to go, instead of three full-height meters.
	local function addPityCard(list: { PityInfo }, order: number)
		local rowH = 22
		local headerH = 20
		local card = Kit.Frame({
			Name = "PityCard",
			BackgroundColor3 = C.Shoal,
			Size = UDim2.new(1, -8, 0, headerH + #list * (rowH + 2) + 8),
			LayoutOrder = order,
			ZIndex = 53,
			Parent = scroll,
		})
		Kit.Corner(card, T.Radius.S)
		Kit.Stroke(card, C.Brass, T.Stroke.Hairline)
		local head = Kit.Label({
			Name = "Heading",
			Text = "PITY: GUARANTEED WITHIN",
			Font = Kit.FontHeavy,
			TextSize = T.Text.Caption,
			TextColor3 = C.Brass,
			TextWrapped = false,
			Position = UDim2.fromOffset(10, 3),
			Size = UDim2.new(1, -20, 0, headerH),
			ZIndex = 54,
			Parent = card,
		})
		Kit.TextStroke(head, C.Ink, 1.1)
		local labelW = if compact then 96 else 104
		local leftW = if compact then 96 else 110
		for index, pity in list do
			local untilPity = math.max(1, pity.threshold - pity.current)
			local tint = pity.color or Kit.RarityColor("Epic")
			local y = headerH + 4 + (index - 1) * (rowH + 2)
			local tier = Kit.Label({
				Name = `Tier{index}`,
				Text = pity.reward or "Epic+",
				Font = Kit.FontHeavy,
				TextSize = 16,
				TextColor3 = tint:Lerp(C.Foam, 0.35),
				TextWrapped = false,
				Position = UDim2.fromOffset(10, y),
				Size = UDim2.fromOffset(labelW, rowH),
				ZIndex = 54,
				Parent = card,
			})
			Kit.TextStroke(tier, C.Ink, 1.2)
			local bar = Kit.ProgressBar({
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromOffset(10 + labelW, y + rowH / 2),
				Size = UDim2.new(1, -(20 + labelW + leftW), 0, 10),
				ZIndex = 54,
				Parent = card,
			}, tint)
			bar.set(pity.current / math.max(1, pity.threshold), true)
			Kit.Label({
				Name = `Left{index}`,
				Text = if untilPity <= 1 then "next pull!" else `{untilPity} to go`,
				Font = Kit.FontHeavy,
				TextSize = if untilPity <= 1 then 16 else T.Text.Caption,
				TextColor3 = if untilPity <= 1 then C.Sun else C.Foam,
				TextWrapped = false,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, y),
				Size = UDim2.fromOffset(leftW - 8, rowH),
				ZIndex = 54,
				Parent = card,
			})
		end
	end

	-- The first row: the sheet's one-line intro on the left and, when the sheet has
	-- explanations, the DETAILS button on the right (it opens them over the sheet).
	local function addIntroRow(intro: string, label: string?, order: number)
		local buttonHeight = if compact then Kit.Compact.ButtonHeight else 30
		local row = Kit.Frame({
			Name = "IntroRow",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			ZIndex = 53,
			Parent = scroll,
		})
		local layout = Kit.List(row, Enum.FillDirection.Horizontal, T.Space.S)
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.HorizontalFlex = Enum.UIFlexAlignment.None
		local introLabel = Kit.Label({
			Name = "Intro",
			Text = intro,
			Font = Kit.FontBody,
			TextSize = T.Text.Caption,
			TextColor3 = C.Mist,
			Size = UDim2.fromOffset(0, if label then buttonHeight else 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			ZIndex = 54,
			Parent = row,
		})
		-- The intro takes whatever width the button leaves.
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = introLabel
		if label then
			local button = Kit.DetailsButton({
				LayoutOrder = 2,
				ZIndex = 54,
				Parent = row,
			}, label)
			button.Activated:Connect(function()
				local sections = currentDetails
				if sections then
					details.Open(currentTitle, sections)
				end
			end)
		end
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
			if showPips then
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
			else
				nameLeft = 14
			end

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
			TextSize = 16, -- 15 rendered at 10.8 pt on the 0.72 phone floor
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
		clear()
		currentDetails = sheet.details
		currentTitle = sheet.detailsLabel or sheet.title
		local order = 1
		if sheet.subtitle or sheet.details then
			addIntroRow(sheet.subtitle or "", if sheet.details then sheet.detailsLabel or "DETAILS" else nil, order)
		end
		local meters: { PityInfo } = {}
		if sheet.pity then
			table.insert(meters, sheet.pity :: PityInfo)
		end
		local extras: { PityInfo } = sheet.pities or {}
		for _, extra in extras do
			table.insert(meters, extra)
		end
		if #meters == 1 then
			order += 1
			addPityMeter(meters[1], order)
		elseif #meters > 1 then
			order += 1
			addPityCard(meters, order)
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
		currentDetails = nil
		details.Close()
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
