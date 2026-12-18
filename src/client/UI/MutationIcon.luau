--!strict
-- Pixel-art mutation icons (Albino pearl, Golden crown, Bioluminescent spark, Storm-Charged
-- bolt, Void-Touched vortex) drawn from 7 x 7 bitmaps on a round Ink coin, so a mutation reads
-- by shape as well as colour on any rarity-tinted card. Replaces the rarity pip bars on the
-- Backpack / Pond tiles (2026-12-15: the tiles already show the tier letter, the rarity frame
-- and the name pill; the pips were one element too many) and labels mutations in the handbook.
--
-- Built from Frames only (one per horizontal run of a bitmap row) and no UIStroke, so a full
-- 30-slot grid stays inside the HUD's stroke budget. Normal and unknown ids draw nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Mutations = require(Shared.Config.Mutations)

local Kit = require(script.Parent.Kit)

local C = Kit.Color
local GRID = 7
-- Runs overlap by this fraction of a cell so scaled rows never show hairline seams.
local SEAM = 0.02
-- The coin is the icon's own backing: Ink, slightly see-through so the card tint shows.
local COIN_TRANSPARENCY = 0.12
-- Bitmap inset inside the coin (fraction of the icon size, each side).
local INSET = 0.16

-- '#' = main colour, '+' = highlight, '.' = empty. Rows are exactly GRID wide.
type IconDef = { rows: { string }, main: Color3, light: Color3 }

local function badge(id: string): Color3
	return Mutations.BadgeColor(id :: any)
end

local ICONS: { [string]: IconDef } = {
	-- A pearl with a highlight.
	Albino = {
		rows = {
			"..###..",
			".#++##.",
			"##+####",
			"#######",
			"#######",
			".#####.",
			"..###..",
		},
		main = badge("Albino"),
		light = Color3.new(1, 1, 1),
	},
	-- A three-point crown with gems.
	Golden = {
		rows = {
			".......",
			"#..#..#",
			"##.#.##",
			"#######",
			"#+#+#+#",
			"#######",
			".......",
		},
		main = badge("Golden"),
		light = Color3.fromRGB(255, 244, 190),
	},
	-- A four-point glow spark with a white core.
	Bioluminescent = {
		rows = {
			"...#...",
			"...#...",
			"..###..",
			"###+###",
			"..###..",
			"...#...",
			"...#...",
		},
		main = badge("Bioluminescent"),
		light = Color3.new(1, 1, 1),
	},
	-- A lightning bolt.
	StormCharged = {
		rows = {
			"...###.",
			"..###..",
			".###...",
			"#####+#",
			"...###.",
			"..##...",
			".#.....",
		},
		main = badge("StormCharged"),
		light = Color3.new(1, 1, 1),
	},
	-- A ring around a glowing core. The badge itself is near-black (60,40,80), so the ring takes
	-- its light rim and the core a violet that still reads on the Ink coin.
	VoidTouched = {
		rows = {
			"..###..",
			".#...#.",
			"#.....#",
			"#..+..#",
			"#.....#",
			".#...#.",
			"..###..",
		},
		main = Mutations.BadgeRimColor("VoidTouched"),
		light = Color3.fromRGB(176, 120, 240),
	},
}

local MutationIcon = {}

-- True when `mutationId` has an icon (every mutation except Normal).
function MutationIcon.Has(mutationId: string?): boolean
	return mutationId ~= nil and ICONS[mutationId] ~= nil
end

-- Draws the icon into a fresh square Frame (size in pixels; scale it with Size afterwards if
-- needed). Returns nil for Normal / unknown ids.
function MutationIcon.Create(mutationId: string?, size: number, zIndex: number?): Frame?
	local def = if mutationId then ICONS[mutationId] else nil
	if not def then
		return nil
	end
	local z = zIndex or 1
	local coin = Kit.Frame({
		Name = "MutationIcon",
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = COIN_TRANSPARENCY,
		Size = UDim2.fromOffset(size, size),
		Active = false,
		ZIndex = z,
	})
	coin:SetAttribute("Mutation", mutationId)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = coin

	local canvas = Kit.Frame({
		Name = "Pixels",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(INSET, INSET),
		Size = UDim2.fromScale(1 - INSET * 2, 1 - INSET * 2),
		Active = false,
		ZIndex = z + 1,
		Parent = coin,
	})

	local cell = 1 / GRID
	for rowIndex, row in def.rows do
		local col = 1
		while col <= GRID do
			local char = string.sub(row, col, col)
			if char == "." then
				col += 1
				continue
			end
			local runEnd = col
			while runEnd < GRID and string.sub(row, runEnd + 1, runEnd + 1) == char do
				runEnd += 1
			end
			Kit.Frame({
				Name = `R{rowIndex}C{col}`,
				BackgroundColor3 = if char == "+" then def.light else def.main,
				Position = UDim2.fromScale((col - 1) * cell, (rowIndex - 1) * cell),
				Size = UDim2.fromScale((runEnd - col + 1) * cell + SEAM, cell + SEAM),
				Active = false,
				ZIndex = z + 1,
				Parent = canvas,
			})
			col = runEnd + 1
		end
	end
	return coin
end

-- Overlap between coins in a stack, as a fraction of the coin size.
local STACK_STEP = 0.62

-- Stacked mutations (2026-12-18) in a small space (a Backpack / Pond tile): up to `maxIcons`
-- coins fanned left to right, rarest first and on top, then a "+N" coin for the rest
-- (reports/Mutation stacking and roster expansion.md: prefixes for one or two, then a badge
-- row with "+N"). Frames and a label only, no UIStroke. Returns nil when there is nothing to draw.
function MutationIcon.CreateStack(ids: { string }, size: number, zIndex: number?, maxIcons: number?): Frame?
	local drawable: { string } = {}
	for _, id in ids do
		if ICONS[id] then
			table.insert(drawable, id)
		end
	end
	if #drawable == 0 then
		return nil
	end
	local z = zIndex or 1
	local shown = math.min(#drawable, math.max(1, maxIcons or #drawable))
	local rest = #drawable - shown
	local step = math.floor(size * STACK_STEP + 0.5)
	local slots = shown + (if rest > 0 then 1 else 0)
	-- The "+N" badge text never drops under the Caption floor (studio pass 2: it drew at 7 pt on
	-- a phone's Backpack tile), so the badge grows into a pill when the coin is smaller than that.
	local moreText = Kit.Tokens.Text.Caption
	local moreHeight = math.max(size, moreText + 2)
	local moreWidth = math.max(size, math.ceil(moreText * 1.3))
	local width = if rest > 0 then shown * step + moreWidth else size + (slots - 1) * step
	local holder = Kit.Frame({
		Name = "MutationStack",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, if rest > 0 then moreHeight else size),
		Active = false,
		ZIndex = z,
	})
	for index = 1, shown do
		-- Earlier (rarer) coins sit above later ones; each coin uses two ZIndex layers.
		local coinZ = z + (shown - index + 1) * 2
		local coin = MutationIcon.Create(drawable[index], size, coinZ)
		if coin then
			coin.Position = UDim2.fromOffset((index - 1) * step, 0)
			coin.Parent = holder
		end
	end
	if rest > 0 then
		local more = Kit.Frame({
			Name = "More",
			BackgroundColor3 = C.Ink,
			BackgroundTransparency = COIN_TRANSPARENCY,
			Position = UDim2.fromOffset(shown * step, 0),
			Size = UDim2.fromOffset(moreWidth, moreHeight),
			Active = false,
			ZIndex = z,
			Parent = holder,
		})
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = more
		Kit.Label({
			Name = "Count",
			Text = `+{rest}`,
			Font = Kit.FontHeavy,
			TextSize = moreText,
			TextColor3 = C.Foam,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = z + 1,
			Parent = more,
		})
	end
	return holder
end

return MutationIcon
