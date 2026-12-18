--!strict
-- F5 Expeditions pop-up (retention build, Group C). One-way API: ExpeditionPage.Open().
-- Group B adds the entry point (a Quests pop-up row; see research_notes/Build/groupC_long_loops.md).
--
-- One card per water: the chain's five-step track, the active step with its progress, what the
-- step pays, and what finishing pays (title, pond decoration, Phoenix Ember, the Secret
-- Compass). Once a chain is done its card shows the Compass: casts counted and casts left to a
-- guaranteed Secret, the same numbers the catch odds sheet discloses (Expeditions.PityStatus
-- over snapshot.expeditions + snapshot.secretPity; the server decides, this only reads).
-- Step Gold is shown as a word, not a number: it scales with pond income at the moment the step
-- is paid, and the client never predicts currency.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Baits = require(Shared.Config.Baits)
local Biomes = require(Shared.Config.Biomes)
local Creatures = require(Shared.Config.Creatures)
local Expeditions = require(Shared.Config.Expeditions)
local Prestige = require(Shared.Config.Prestige)
local Titles = require(Shared.Config.Titles)

local ClientState = require(script.Parent.Parent.ClientState)
local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)

local C = Kit.Color
local T = Kit.Tokens

local DISPLAY_ORDER = 30
local Z = 50
local CARD_HEIGHT = 168
local DOT_SIZE = 14
local BAR_HEIGHT = 10
local SECRET_COLOR = Color3.fromRGB(30, 236, 190) -- Rarities Secret hue (spectral aquamarine)

local ExpeditionPage = {}

local modal: Modal.Handle? = nil
local detailsSheet: Kit.DetailsSheet? = nil -- HOW IT WORKS, over the Expeditions window

local function label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local lbl = Kit.Label({
		Text = text,
		TextSize = T.Text.Caption,
		TextColor3 = C.Foam,
		Size = UDim2.new(1, -24, 0, 20),
		ZIndex = Z + 4,
		Parent = parent,
	})
	if props then
		for key, value in props do
			(lbl :: any)[key] = value
		end
	end
	return lbl
end

local function baitText(bait: { id: string, amount: number }?): string?
	local def = if bait then Baits.Get(bait.id) else nil
	return if bait and def then `{bait.amount}x {def.name}` else nil
end

local function renderChain(body: Instance, order: number, chain: Expeditions.ChainDef, snapshot: { [string]: any })
	local tide = if type(snapshot.prestige) == "table" then snapshot.prestige.level or 0 else 0
	local state = if type(snapshot.expeditions) == "table" then snapshot.expeditions else nil
	local progress = Expeditions.ProgressOf(state, chain.id)
	local open = Expeditions.IsOpen(chain, tide)
	local finished = progress.step > Expeditions.StepCount
	local biome = Biomes.Get(chain.biome)

	local cardFrame = Kit.Frame({
		BackgroundColor3 = C.Shoal,
		Size = UDim2.new(1, -8, 0, CARD_HEIGHT),
		LayoutOrder = order,
		ZIndex = Z + 3,
		Parent = body,
	})
	Kit.Corner(cardFrame, T.Radius.M)
	Kit.Stroke(cardFrame, biome.color, T.Stroke.Hairline)

	local heading = label(cardFrame, `{chain.name} · {Expeditions.Place(chain)}`, {
		Font = Kit.FontHeavy,
		TextSize = T.Text.Body,
		TextColor3 = biome.color:Lerp(C.Foam, 0.35),
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 24),
	})
	Kit.TextStroke(heading, C.Ink, 1.2)

	-- Five-step track: filled = done, ringed = the active step.
	for index = 1, Expeditions.StepCount do
		local done = index < progress.step
		local dot = Kit.Frame({
			BackgroundColor3 = if done then C.Kelp else C.Deep,
			Position = UDim2.fromOffset(12 + (index - 1) * (DOT_SIZE + 8), 36),
			Size = UDim2.fromOffset(DOT_SIZE, DOT_SIZE),
			ZIndex = Z + 4,
			Parent = cardFrame,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = dot
		Kit.Stroke(dot, if index == progress.step and open then C.Brass else C.Ink, T.Stroke.Hairline)
	end
	label(
		cardFrame,
		if finished
			then "COMPLETE"
			else `Step {math.min(progress.step, Expeditions.StepCount)} of {Expeditions.StepCount}`,
		{
			Font = Kit.FontHeavy,
			TextColor3 = if finished then C.Kelp else C.Mist,
			Position = UDim2.fromOffset(12 + Expeditions.StepCount * (DOT_SIZE + 8) + 6, 33),
			Size = UDim2.fromOffset(160, 20),
		}
	)

	local title = Titles.Get(chain.titleId)
	local finalParts = {
		if title then `"{title.name}" title` else nil,
		chain.decorName,
		baitText(chain.finalBait),
		"the Secret Compass",
	}
	local finalList: { string } = {}
	for _, part in finalParts do
		if part then
			table.insert(finalList, part)
		end
	end

	if not open then
		label(cardFrame, `Opens at Tide level {Prestige.BiomeLevel(chain.biome)}.`, {
			TextColor3 = C.Mist,
			Position = UDim2.fromOffset(12, 60),
			Size = UDim2.new(1, -24, 0, 40),
		})
		label(cardFrame, `Finishing pays: {table.concat(finalList, ", ")}.`, {
			TextColor3 = C.Mist,
			Position = UDim2.fromOffset(12, 104),
			Size = UDim2.new(1, -24, 0, 40),
		})
		return
	end

	if finished then
		local pity = Expeditions.PityStatus(state, snapshot.secretPity, chain.biome)
		label(cardFrame, `Earned: {table.concat(finalList, ", ")}.`, {
			TextColor3 = C.Mist,
			Position = UDim2.fromOffset(12, 60),
			Size = UDim2.new(1, -24, 0, 40),
		})
		label(
			cardFrame,
			if pity.ready
				then "Secret Compass: your next cast here is a guaranteed Secret bite!"
				else `Secret Compass: a Secret is guaranteed within {pity.left} more casts here.`,
			{
				Font = Kit.FontHeavy,
				TextColor3 = SECRET_COLOR,
				Position = UDim2.fromOffset(12, 104),
				Size = UDim2.new(1, -24, 0, 22),
			}
		)
		local track = Kit.ProgressBar({
			Position = UDim2.new(0, 12, 1, -(BAR_HEIGHT + 12)),
			Size = UDim2.new(1, -24, 0, BAR_HEIGHT),
			ZIndex = Z + 4,
			Parent = cardFrame,
		}, SECRET_COLOR)
		track.set(math.clamp(pity.casts / math.max(1, pity.threshold - 1), 0, 1), true)
		return
	end

	local step = chain.steps[progress.step]
	local shown = if step.kind == "MutationCells" then progress.progress else math.min(progress.progress, step.goal)
	label(cardFrame, step.title, {
		Font = Kit.FontHeavy,
		Position = UDim2.fromOffset(12, 58),
		Size = UDim2.new(1, -110, 0, 22),
	})
	label(cardFrame, `{math.min(shown, step.goal)} / {step.goal}`, {
		Font = Kit.FontHeavy,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 58),
		Size = UDim2.fromOffset(90, 22),
	})
	local stepBar = Kit.ProgressBar({
		Position = UDim2.fromOffset(12, 84),
		Size = UDim2.new(1, -24, 0, BAR_HEIGHT),
		ZIndex = Z + 4,
		Parent = cardFrame,
	}, C.Lagoon)
	stepBar.set(math.clamp(shown / step.goal, 0, 1), true)
	local pays = { "Gold (grows with your pond)" }
	local bait = baitText(step.bait)
	if bait then
		table.insert(pays, bait)
	end
	label(cardFrame, `This step pays: {table.concat(pays, " + ")}`, {
		TextColor3 = C.Mist,
		Position = UDim2.fromOffset(12, 100),
		Size = UDim2.new(1, -24, 0, 20),
	})
	label(cardFrame, `Finishing pays: {table.concat(finalList, ", ")}.`, {
		TextColor3 = C.Mist,
		Position = UDim2.fromOffset(12, 122),
		Size = UDim2.new(1, -24, 0, 40),
	})
end

local function render()
	local handle = modal
	if not handle then
		return
	end
	local body = handle.Body
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local snapshot = ClientState.Snapshot :: any
	if type(snapshot) ~= "table" then
		return
	end
	for index, chain in Expeditions.Chains do
		renderChain(body, index, chain, snapshot)
	end
	-- The rules sit behind HOW IT WORKS (studio pass 2: a 267-character footer on phones).
	local howButton = Kit.DetailsButton({
		LayoutOrder = #Expeditions.Chains + 1,
		ZIndex = Z + 3,
		Parent = body,
	}, "HOW IT WORKS")
	howButton.Activated:Connect(function()
		local sheet = detailsSheet
		if sheet then
			sheet.Open("Expeditions", {
				{
					heading = "Steps",
					lines = {
						"Each water has one Expedition of five steps.",
						"Steps count in order, one at a time.",
						"Mutation Index cells you already have count at once.",
					},
				},
				{
					heading = "Secret Compass",
					lines = {
						"Finish an Expedition to get it for that water.",
						`Cast {Creatures.SecretPity.CastsPerWater} there without a landed Secret is a guaranteed Secret bite.`,
						"A lost Secret keeps the count.",
					},
				},
			})
		end
	end)
end

local function build(): Modal.Handle
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Kit.ScreenGui("Expeditions", DISPLAY_ORDER)
	Kit.AutoScale(gui)
	gui.Parent = playerGui
	local handle = Modal.Create(gui, {
		name = "Expeditions",
		title = "EXPEDITIONS",
		subtitle = "One long journey per water: a title, a pond piece and the Secret Compass.",
		size = {
			desktop = UDim2.fromScale(0.62, 0.8),
			compact = UDim2.fromScale(0.86, 0.88),
			max = Vector2.new(560, 640),
		},
		zIndex = Z,
		body = "Scroll",
	})
	detailsSheet = Kit.DetailsSheet(handle.Window)
	local layout = Kit.List(handle.Body, Enum.FillDirection.Vertical, T.Space.S)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	ClientState.OnState(function()
		if handle.IsOpen() then
			render()
		end
	end)
	return handle
end

function ExpeditionPage.Open()
	local handle: Modal.Handle = modal or build()
	modal = handle
	render()
	handle.Open()
end

function ExpeditionPage.Close()
	if modal then
		modal.Close()
	end
end

return ExpeditionPage
