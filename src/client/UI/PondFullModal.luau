--!strict
-- "Pond full" pop-up: shown when the player tries to place a creature (from the catch card
-- or the Backpack) and every pond slot is taken. It offers every way to make room, each
-- clearly labelled by currency: the next Gold slot (Sun), the Robux pond passes not yet owned
-- (Robux role, Roblox's own purchase prompt), and the Pond tab to swap a fish out (Lagoon).
-- Nothing here grants anything: the buttons call back into HUDController, which goes
-- through the server (BuySlot, PurchaseIntent, PondPlace).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local PondConfig = require(Shared.Config.PondConfig)
local Monetization = require(Shared.Config.Monetization)

local Kit = require(script.Parent.Kit)
local Modal = require(script.Parent.Modal)
local Tokens = require(script.Parent.Tokens)

local T = Tokens
local C = Tokens.Color

type Snapshot = Types.Snapshot

export type Actions = {
	unlockSlot: () -> (), -- BuySlot for the next Gold slot
	buyPass: (key: string) -> (), -- Robux pond pass by Monetization key
	managePond: () -> (), -- open the Pond tab to swap a fish out
	priceFor: (key: string) -> number?, -- regional Robux price once the Store has loaded
}

export type Handle = {
	Open: (snapshot: Snapshot) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
}

local MODAL_ZINDEX = 60 -- above the catch card and Backpack it opens from
local WINDOW_WIDTH = 420
local DESKTOP_BUTTON_HEIGHT = 40

local PondFullModal = {}

function PondFullModal.Create(parentGui: ScreenGui, actions: Actions): Handle
	-- Option buttons render at 44 pt or more on phones (decision D6).
	local buttonHeight = Modal.ActionHeight(DESKTOP_BUTTON_HEIGHT)

	-- The shared shell (UI/Modal) owns the scrim, sign, close button, Escape / ButtonB, focus,
	-- the panel-in pop and one-at-a-time. Coral sign: this is an alert (the action was
	-- refused), so it wears the alert colour. The window grows with its options.
	local modal = Modal.Create(parentGui, {
		name = "PondFull",
		title = "POND FULL",
		headerRole = "Coral",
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

	local detail = Kit.Label({
		Name = "Detail",
		Font = Kit.FontBody,
		TextSize = T.Text.Body,
		TextColor3 = C.Mist,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		ZIndex = 62,
		Parent = root,
	})

	local options = Kit.Frame({
		Name = "Options",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 62,
		Parent = root,
	})
	Kit.List(options, Enum.FillDirection.Vertical, T.Space.XS)

	local close = modal.Close

	local function addOption(name: string, text: string, role: Tokens.Role, order: number, onClick: () -> ())
		local button = Kit.RoleButton({
			Name = name,
			Text = text,
			-- Kit.RoleButton's default (14) drew 10 pt on phones (studio pass 2).
			TextSize = T.Text.Button,
			Size = UDim2.new(1, 0, 0, buttonHeight),
			LayoutOrder = order,
			ZIndex = 63,
			Parent = options,
		}, role, buttonHeight)
		button.Activated:Connect(function()
			close()
			onClick()
		end)
	end

	local function render(snapshot: Snapshot)
		for _, child in options:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		detail.Text = `All {snapshot.maxSlots} pond slots are taken. Make room:`

		local order = 0
		local nextSlot = snapshot.slotsUnlocked + 1
		local nextCost = PondConfig.GetSlotCost(nextSlot)
		if nextSlot <= PondConfig.MaxGoldSlots and nextCost then
			order += 1
			local short = math.max(0, nextCost - snapshot.gold)
			-- Compact figures (studio pass 2): "Unlock slot 9: 38,000,000 Gold (37,412,880 to go)"
			-- clipped on a phone-width button; the Pond tab keeps the exact price.
			local text = if short > 0
				then `Slot {nextSlot}: {Format.Compact(nextCost)} Gold ({Format.Compact(short)} to go)`
				else `Unlock slot {nextSlot}: {Format.Compact(nextCost)} Gold`
			addOption("UnlockSlot", text, if short > 0 then "Disabled" else "Sun", order, actions.unlockSlot)
		end

		local owned = if snapshot.store then snapshot.store.ownedKeys else {}
		for _, item in Monetization.Items do
			if item.category == "Pond" and not owned[item.key] then
				order += 1
				local price = actions.priceFor(item.key) or item.fallbackRobux
				local slots = item.grants.pondSlots or 0
				local key = item.key
				addOption(
					`Pass_{key}`,
					`{item.name}: +{slots} slots · {Format.Number(price)} Robux`,
					"Robux",
					order,
					function()
						actions.buyPass(key)
					end
				)
			end
		end

		order += 1
		addOption("ManagePond", "Swap a fish out", "Lagoon", order, actions.managePond)
	end

	return {
		Open = function(snapshot: Snapshot)
			render(snapshot)
			modal.Open()
		end,
		Close = close,
		IsOpen = modal.IsOpen,
	}
end

return PondFullModal
