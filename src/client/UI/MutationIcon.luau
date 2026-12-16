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

return MutationIcon
