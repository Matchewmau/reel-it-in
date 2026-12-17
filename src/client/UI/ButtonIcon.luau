--!strict
-- Pixel-art button icons (Quests, Place, Remove, Lock, Unlock, Show Off, Put Away, Sell, Claim,
-- Equip, Title), drawn from 9 x 9 bitmaps: a Foam glyph with an Ink outline, so the same icon
-- reads on every lip role (Sun, Kelp, Lagoon, Coral, Disabled) without a backing coin.
--
-- Icons always sit beside a text label, never instead of one (NN/g: only home, print and search
-- are universal icons; labelled buttons were predicted correctly 88% of the time vs 60% without,
-- `reports/Fish Index titles and rewards.md`). Built from Frames only (one per horizontal run)
-- and no UIStroke, like UI/MutationIcon, so a card full of buttons stays inside the stroke budget.

local Kit = require(script.Parent.Kit)
local Tokens = require(script.Parent.Tokens)

local C = Kit.Color
local GRID = 9
-- Runs overlap by this fraction of a cell so scaled rows never show hairline seams.
local SEAM = 0.02
-- Icon side as a share of the button height (Material: a 24 dp icon in a 56 dp bar is ~43%).
local HEIGHT_SHARE = 0.46
-- Gap between icon and label, and the outer side margin, as shares of the button height.
local GAP_SHARE = 0.12
local MARGIN_SHARE = 0.14

-- '#' = glyph (Foam), 'o' = outline (Ink), '.' = empty. Rows are exactly GRID wide.
local ICONS: { [string]: { string } } = {
	-- A page of quest lines.
	Quests = {
		"ooooooooo",
		"o#######o",
		"o#ooooo#o",
		"o#######o",
		"o#ooooo#o",
		"o#######o",
		"o#ooo###o",
		"o#######o",
		"ooooooooo",
	},
	-- An arrow dropping into a tray (put the fish in the pond).
	Place = {
		"...ooo...",
		"...o#o...",
		".ooo#ooo.",
		".o#####o.",
		"..o###o..",
		"o..o#o..o",
		"o#..o..#o",
		"o#######o",
		"ooooooooo",
	},
	-- An arrow lifting out of the tray.
	Remove = {
		"....o....",
		"...o#o...",
		"..o###o..",
		".o#####o.",
		".ooo#ooo.",
		"o..o#o..o",
		"o#.ooo.#o",
		"o#######o",
		"ooooooooo",
	},
	-- A closed padlock with a keyhole.
	Lock = {
		"..ooooo..",
		".o#ooo#o.",
		".o#o.o#o.",
		".o#o.o#o.",
		"ooooooooo",
		"o#######o",
		"o###o###o",
		"o#######o",
		"ooooooooo",
	},
	-- The padlock with its shackle swung open.
	Unlock = {
		"...ooooo.",
		"..o#ooo#o",
		"..o#o.o#o",
		"..o#o..o.",
		"ooooooo..",
		"o#####o..",
		"o##o##o..",
		"o#####o..",
		"ooooooo..",
	},
	-- A five-point star (show the fish to everyone).
	ShowOff = {
		"....o....",
		"...o#o...",
		"ooo###ooo",
		"o#######o",
		".o#####o.",
		"..o###o..",
		".o##o##o.",
		".o#o.o#o.",
		".oo...oo.",
	},
	-- A satchel (put the fish back in the backpack).
	PutAway = {
		"...ooo...",
		"..o...o..",
		".ooooooo.",
		"o#######o",
		"o##ooo##o",
		"o##o#o##o",
		"o##ooo##o",
		"o#######o",
		".ooooooo.",
	},
	-- A Gold coin stamped with a G.
	Sell = {
		"..ooooo..",
		".o#####o.",
		"o##ooo##o",
		"o#o#####o",
		"o#o#oo##o",
		"o#o###o#o",
		"o##ooo##o",
		".o#####o.",
		"..ooooo..",
	},
	-- A ribboned gift box.
	Claim = {
		"..oo.oo..",
		".o#o.o#o.",
		"ooooooooo",
		"o###o###o",
		"ooooooooo",
		".o##o##o.",
		".o##o##o.",
		".o##o##o.",
		".ooooooo.",
	},
	-- A check mark.
	Equip = {
		".........",
		".......oo",
		"......o#o",
		".....o#o.",
		"oo..o#o..",
		"o#oo#o...",
		".o##o....",
		"..oo.....",
		".........",
	},
	-- A crown (titles).
	Title = {
		".........",
		"o...o...o",
		"oo.o#o.oo",
		"o#oo#oo#o",
		"o#######o",
		"o#######o",
		"ooooooooo",
		"o#######o",
		"ooooooooo",
	},
}

local ButtonIcon = {}

-- Layout listeners per button, dropped when the icon is swapped or removed.
local listeners: { [TextButton]: { RBXScriptConnection } } = setmetatable({}, { __mode = "k" }) :: any

function ButtonIcon.Has(id: string?): boolean
	return id ~= nil and ICONS[id] ~= nil
end

-- Draws the icon into a fresh transparent square Frame of `size` pixels (rescale with Size
-- afterwards if needed). nil for unknown ids.
function ButtonIcon.Create(id: string?, size: number, zIndex: number?, glyph: Color3?): Frame?
	local rows = if id then ICONS[id] else nil
	if not rows then
		return nil
	end
	local z = zIndex or 1
	local canvas = Kit.Frame({
		Name = "ButtonIcon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Active = false,
		ZIndex = z,
	})
	canvas:SetAttribute("Icon", id)
	local cell = 1 / GRID
	local main = glyph or C.Foam
	for rowIndex, row in rows do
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
				BackgroundColor3 = if char == "o" then C.Ink else main,
				Position = UDim2.fromScale((col - 1) * cell, (rowIndex - 1) * cell),
				Size = UDim2.fromScale((runEnd - col + 1) * cell + SEAM, cell + SEAM),
				Active = false,
				ZIndex = z,
				Parent = canvas,
			})
			col = runEnd + 1
		end
	end
	return canvas
end

-- Puts `id` to the left of a button's label and keeps the pair centred as the text, text size or
-- button size changes. `label` is the text to sit beside: the button itself (default) or a
-- full-size caption label inside it. Everything is in scale (never offset), so Kit.AutoScale's
-- UIScale cannot double-scale it. Reuses the button's LipPadding (one UIPadding per instance)
-- for the room the icon takes; the icon is a child too, so it is placed inside the padded box.
-- Calling it again swaps the icon; `nil` removes it.
function ButtonIcon.Attach(button: TextButton, id: string?, label: (TextLabel | TextButton)?)
	local old = button:FindFirstChild("ButtonIcon")
	if old then
		old:Destroy()
	end
	local previous: { RBXScriptConnection } = listeners[button] or {}
	for _, connection in previous do
		connection:Disconnect()
	end
	listeners[button] = nil
	local padding = button:FindFirstChild("LipPadding")
	if not (padding and padding:IsA("UIPadding")) then
		local created = Instance.new("UIPadding")
		created.Name = "LipPadding"
		created.Parent = button
		padding = created
	end
	local pad = padding :: UIPadding
	local textSource: TextLabel | TextButton = label or button
	local icon = ButtonIcon.Create(id, 18, math.max(button.ZIndex, textSource.ZIndex) + 1)
	if not icon then
		pad.PaddingLeft = UDim.new(0, Tokens.Space.XS)
		return
	end
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Parent = button

	local function layout()
		local width = button.AbsoluteSize.X
		local height = button.AbsoluteSize.Y
		if width <= 0 or height <= 0 then
			return
		end
		-- The padded content box (the lip padding at the bottom keeps its share).
		local top = pad.PaddingTop.Scale * height
		local bottom = pad.PaddingBottom.Scale * height
		local contentHeight = math.max(1, height - top - bottom)
		local iconSide = contentHeight * HEIGHT_SHARE
		local gap = contentHeight * GAP_SHARE
		local margin = math.min(contentHeight * MARGIN_SHARE, width * 0.08)
		local text = (textSource :: any).Text :: string
		local hasText = text ~= ""
		local left = margin + (if hasText then iconSide + gap else 0)
		pad.PaddingLeft = UDim.new(left / width, 0)
		pad.PaddingRight = UDim.new(margin / width, 0)
		local contentWidth = math.max(1, width - left - margin)
		-- The label is centred in the content box; the icon hugs its left edge.
		local textWidth = math.min(textSource.TextBounds.X, contentWidth)
		local x = if hasText then left + contentWidth / 2 - textWidth / 2 - gap - iconSide else (width - iconSide) / 2
		x = math.max(margin * 0.5, x)
		icon.Size = UDim2.fromScale(iconSide / contentWidth, HEIGHT_SHARE)
		icon.Position = UDim2.fromScale((x - left) / contentWidth, 0.5)
	end
	local connections = {
		button:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout),
		textSource:GetPropertyChangedSignal("TextBounds"):Connect(layout),
		textSource:GetPropertyChangedSignal("Text"):Connect(layout),
	}
	listeners[button] = connections
	layout()
end

return ButtonIcon
