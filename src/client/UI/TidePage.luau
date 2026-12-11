--!strict
-- Phase 3.1 "Tide Reset" page for the management panel (the "Tide" tab).
--
-- Builds ManagementPanel rows from `snapshot.prestige` (Types.PrestigeView) and the shared
-- Config/Prestige.luau, so the numbers on screen are the ones the server uses. Nothing is
-- predicted: every button sends a request and the page redraws from the next StateSync.
--
-- The reset is a two-step confirm: the first tap arms the button for
-- Prestige.ConfirmWindowSeconds, the second sends TideReset(true, level shown). The server
-- re-checks everything and refuses a stale level.
--
-- Layout: plain panel rows, so the panel's compact (phone) layout applies unchanged; each
-- row keeps to one or two buttons with short labels.
--
-- Colour (UI/Tokens.luau): Pearl is prestige's own colour and appears only on the Tide
-- Reset card and the Pearl upgrades. The armed confirm is Coral (a destructive confirm);
-- locked and maxed states use the Disabled role.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Format = require(Shared.Util.Format)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local Travel = require(Shared.Config.Travel)

local Kit = require(script.Parent.Kit)
local Tokens = require(script.Parent.Tokens)
local ManagementPanel = require(script.Parent.ManagementPanel)

type Row = ManagementPanel.Row
type Snapshot = Types.Snapshot

export type Context = {
	-- HUDController's request helper: shows the server's error as a toast on failure.
	request: (name: string, onSuccess: ((response: { [string]: any }) -> ())?, ...any) -> (),
	refresh: () -> (),
	toast: (text: string, kind: string?) -> (),
}

local C = Kit.Color
local PEARL_COLOR = C.Pearl -- Tide Reset and prestige only (was the same 132,222,236)
local LOCKED_COLOR = C.Disabled -- was 96,110,130

local TidePage = {}

local armedUntil = 0 -- os.clock() deadline of the armed reset button; 0 = not armed
local armedLevel = -1
local resetting = false
local buying = false

local function pearls(amount: number): string
	return `{Format.Number(amount)} {if amount == 1 then Prestige.CurrencySingular else Prestige.CurrencyName}`
end

-- An action painted in a Kit role. `color` carries the role's face colour (what the panel
-- paints today); `role` rides along so the panel can paint the full role (Kit.SetRole)
-- once ManagementPanel.Action accepts it.
local function roleAction(role: Tokens.Role, action: ManagementPanel.Action): ManagementPanel.Action
	action.color = Tokens.Role(role).face;
	(action :: any).role = role
	return action
end

local function noop() end

local function percent(fraction: number): string
	return `{math.floor(fraction * 100 + 0.5)}%`
end

-- Current total effect of an upgrade, in words ("+30% pond Gold/sec").
local function effectText(def: Prestige.UpgradeDef, level: number): string
	if level <= 0 then
		return "not bought yet"
	end
	local parts: { string } = {}
	for _, effect in def.effects do
		local total = effect.perLevel * level
		if effect.key == "OfflineRate" then
			table.insert(parts, `offline pay {percent(PondConfig.Offline.Rate * (1 + total))} of income`)
		elseif effect.key == "OfflineCap" then
			local hours = PondConfig.Offline.MaxSeconds * (1 + total) / 3600
			table.insert(parts, `up to {string.format("%.1f", hours)} h away`)
		elseif effect.key == "PondIncome" then
			table.insert(parts, `+{percent(total)} pond Gold/sec`)
		elseif effect.key == "SellPrice" then
			table.insert(parts, `+{percent(total)} sell price`)
		elseif effect.key == "ReelZone" then
			table.insert(parts, `+{percent(total)} catch zone`)
		end
	end
	return "Now: " .. table.concat(parts, ", ")
end

local function destinationName(id: string): string
	local destination = Travel.Get(id)
	if destination then
		return destination.name
	end
	return if id == "Thermal" then "Thermal Springs" else id
end

local function resetButton(view: Types.PrestigeView, ctx: Context): ManagementPanel.Action
	local armed = armedUntil > os.clock() and armedLevel == view.level
	if not view.canReset then
		return roleAction("Disabled", { text = "LOCKED", disabled = true, onClick = noop })
	end
	if armed then
		-- Armed: Coral, the destructive-confirm colour.
		return roleAction("Coral", {
			text = "TAP TO CONFIRM",
			onClick = function()
				if resetting then
					return
				end
				resetting = true
				armedUntil = 0
				ctx.request("TideReset", function(response: { [string]: any })
					resetting = false
					if type(response.pearls) == "number" then
						ctx.toast(`Tide level {tostring(response.level)}! +{pearls(response.pearls)}`, "good")
					end
					ctx.refresh()
				end, true, view.level)
				-- The request helper only calls back on success; unlock the button either way.
				task.delay(2, function()
					resetting = false
				end)
				ctx.refresh()
			end,
		})
	end
	return roleAction("Pearl", {
		text = `TIDE RESET +{Format.Number(view.pending)}`,
		onClick = function()
			armedUntil = os.clock() + Prestige.ConfirmWindowSeconds
			armedLevel = view.level
			ctx.refresh()
			-- Disarm the button on screen when the window runs out.
			task.delay(Prestige.ConfirmWindowSeconds + 0.05, ctx.refresh)
		end,
	})
end

function TidePage.Rows(snapshot: Snapshot, ctx: Context): ({ Row }, string)
	local view = snapshot.prestige
	if not view then
		return {
			{ title = "Tide Reset", subtitle = "Loading your tide...", color = C.Shoal },
		}, ""
	end

	local need = Prestige.Requirement.GoldSlots
	local armed = armedUntil > os.clock() and armedLevel == view.level
	local nextPearlIn = math.max(0, view.nextPearlAt - view.lifetimeSinceReset)
	local status = if view.canReset
		then `A reset now pays {pearls(view.pending)} for the {Format.Number(view.lifetimeSinceReset)} Gold you earned this run.`
		else `Requirement: {view.requirement} ({math.min(snapshot.slotsUnlocked, need)}/{need} owned). This run so far is worth {pearls(
			view.pending
		)}.`
	local rows: { Row } = {
		{
			title = `Tide Reset • Tide level {view.level}`,
			quality = pearls(view.currency),
			landmark = "Pond",
			color = PEARL_COLOR,
			highlight = if view.canReset then "READY" else nil,
			subtitle = if armed
				then `Are you sure? Tap again within {Prestige.ConfirmWindowSeconds} s: your Gold, pond slots and every fish reset now.`
				else `{status}\nNext Pearl after {Format.Number(nextPearlIn)} more Gold. A longer run pays more Pearls, but each extra Pearl costs more Gold.`,
			progress = { current = math.min(snapshot.slotsUnlocked, need), max = need, label = "Gold pond slots" },
			buttons = { resetButton(view, ctx) },
		},
		{
			title = "What a Tide Reset does",
			color = C.Shoal,
			subtitle = `Resets: your Gold, pond slots 4-{need} and every fish in your pond and backpack (locked fish too).\nKeeps: rods and their stars, baits, your Fish Index and Mutation Index (and their Luck), stats, leaderboards and Robux pond slots.\nYou get: Tide Pearls for upgrades that last forever, and Tide level +1.`,
		},
	}

	-- Waters behind a Tide level (the Thermal springs at Tide 1).
	local gated: { string } = {}
	for biome in Prestige.BiomeUnlocks do
		table.insert(gated, biome)
	end
	table.sort(gated, function(a: string, b: string): boolean
		local la, lb = Prestige.BiomeLevel(a), Prestige.BiomeLevel(b)
		if la ~= lb then
			return la < lb
		end
		return a < b
	end)
	for _, biome in gated do
		local needLevel = Prestige.BiomeLevel(biome)
		local open = Prestige.IsBiomeUnlocked(view.level, biome)
		table.insert(rows, {
			title = destinationName(biome),
			quality = if open then "UNLOCKED" else `Tide level {needLevel}`,
			landmark = biome,
			color = if open then C.Kelp else LOCKED_COLOR,
			silhouette = not open,
			subtitle = if open
				then "Open to you. Travel there from the Travel menu and cast in its waters."
				else `New water with its own fish. Opens at Tide level {needLevel}: do {needLevel - view.level} more Tide Reset{if needLevel
							- view.level
						== 1
					then ""
					else "s"}.`,
		})
	end

	for _, def in Prestige.Upgrades do
		local level = view.upgrades[def.id] or 0
		local cost = Prestige.UpgradeCost(def, level)
		local upgradeId = def.id
		local button: ManagementPanel.Action
		if not cost then
			button = roleAction("Disabled", { text = "MAX", disabled = true, onClick = noop })
		else
			local affordable = view.currency >= cost
			button = roleAction(if affordable then "Pearl" else "Disabled", {
				text = `Buy ({Format.Number(cost)})`,
				disabled = not affordable,
				onClick = function()
					if buying then
						return
					end
					buying = true
					ctx.request("BuyTideUpgrade", function()
						buying = false
						ctx.refresh()
					end, upgradeId)
					task.delay(0.5, function()
						buying = false
					end)
				end,
			})
		end
		table.insert(rows, {
			title = def.name,
			quality = `Lv {level}/{def.maxLevel}`,
			color = PEARL_COLOR,
			subtitle = `{def.description} per level. {effectText(def, level)}.{if cost
				then `\nNext level: {pearls(cost)}.`
				else "\nMaxed out."}`,
			progress = { current = level, max = def.maxLevel, color = PEARL_COLOR },
			buttons = { button },
		})
	end

	return rows,
		`{Prestige.CurrencyName} come only from Tide Resets (never Robux). Earned so far: {Format.Number(
			view.totalCurrencyEarned
		)}.`
end

return TidePage
