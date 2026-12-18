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
local Creatures = require(Shared.Config.Creatures)
local Monetization = require(Shared.Config.Monetization)
local Mutations = require(Shared.Config.Mutations)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local Titles = require(Shared.Config.Titles)
local Travel = require(Shared.Config.Travel)

local Net = require(Shared.Net)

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

-- One busy flag for every Pearl request, cleared on success or after a short timeout.
local function pearlRequest(ctx: Context, name: string, ...: any)
	if buying then
		return
	end
	buying = true
	ctx.request(name, function()
		buying = false
		ctx.refresh()
	end, ...)
	task.delay(0.5, function()
		buying = false
	end)
end

local RARITY_TIER_TEXT = { "Commons", "Commons and Uncommons" }

local function creatureName(creature: Types.CreatureInstance): string
	local species = Creatures.Get(creature.speciesId)
	return Mutations.WithPrefix(Mutations.ListOf(creature), if species then species.name else creature.speciesId)
end

-- What the owned level of an Exchange item does now, in words.
local function shopEffectText(def: Prestige.ShopItemDef, level: number, snapshot: Snapshot): string
	if def.repeatable == true then
		return if level > 0 then `Bought {level} time{if level == 1 then "" else "s"}.` else "Buy as often as you like."
	end
	if level <= 0 then
		return "" -- the Lv 0/N pill already says so
	end
	local value = def.values[math.min(level, #def.values)] or 0
	if def.kind == "Keepsake" then
		local kept = Prestige.PickKeepsakes(snapshot.creatures, value)
		local names: { string } = {}
		for _, creature in kept do
			table.insert(names, creatureName(creature))
		end
		local list = if #names > 0 then table.concat(names, ", ") else "no fish yet"
		return `Trophies: no Gold, can't be sold or placed. A reset now keeps: {list}.`
	elseif def.kind == "SeedPurse" then
		return `Each run starts with {Format.Number(value)} Gold.`
	elseif def.kind == "Foundations" then
		local last = PondConfig.FreeSlots + value
		return `Pond slot{if value == 1 then "" else "s"} {if value == 1
			then tostring(last)
			else `{PondConfig.FreeSlots + 1}-{last}`} stay{if value == 1 then "s" else ""} yours through a reset.`
	elseif def.kind == "AutoAppraiser" then
		local on = Prestige.IsToggleOn(snapshot.prestige, def.id)
		return `{if on then "ON" else "OFF"}: sells plain repeat {RARITY_TIER_TEXT[value] or "catches"}. Never new species, mutations or Colossals.`
	elseif def.kind == "Finish" then
		return "Owned. Wear it from here; it shows on your rod to everyone."
	end
	return ""
end

local function nextLevelText(def: Prestige.ShopItemDef, level: number): string
	if def.repeatable == true or def.kind == "Finish" or level >= #def.values then
		return ""
	end
	local value = def.values[level + 1]
	if def.kind == "Keepsake" then
		return ` Next level: keep {value} fish.`
	elseif def.kind == "SeedPurse" then
		return ` Next level: start with {Format.Number(value)} Gold.`
	elseif def.kind == "Foundations" then
		return ` Next level: keep slot {PondConfig.FreeSlots + value} too.`
	elseif def.kind == "AutoAppraiser" then
		return ` Next level: {RARITY_TIER_TEXT[value] or "more"} too.`
	end
	return ""
end

local function shopButtons(
	def: Prestige.ShopItemDef,
	level: number,
	snapshot: Snapshot,
	ctx: Context
): { ManagementPanel.Action }
	local view = snapshot.prestige :: Types.PrestigeView
	local buttons: { ManagementPanel.Action } = {}
	local itemId = def.id
	if view.level < def.tideLevel then
		table.insert(
			buttons,
			roleAction("Disabled", { text = `TIDE {def.tideLevel}`, disabled = true, onClick = noop })
		)
		return buttons
	end
	local cost = Prestige.ShopCost(def, level)
	if cost then
		local affordable = view.currency >= cost
		table.insert(
			buttons,
			roleAction(if affordable then "Pearl" else "Disabled", {
				text = `Buy ({Format.Number(cost)})`,
				disabled = not affordable,
				onClick = function()
					pearlRequest(ctx, "BuyTideShopItem", itemId)
				end,
			})
		)
	elseif def.kind ~= "Finish" then
		table.insert(buttons, roleAction("Disabled", { text = "MAX", disabled = true, onClick = noop }))
	end
	if def.toggle == true and level > 0 then
		local on = Prestige.IsToggleOn(view, itemId)
		table.insert(
			buttons,
			roleAction(if on then "Kelp" else "Lagoon", {
				text = if on then "Turn off" else "Turn on",
				onClick = function()
					pearlRequest(ctx, "SetTideToggle", itemId, not on)
				end,
			})
		)
	end
	local skinId = def.rodSkin
	if skinId and level > 0 then
		local store = snapshot.store
		local wearing = store ~= nil and store.rodSkin == skinId
		local skin = Monetization.GetRodSkin(skinId)
		table.insert(
			buttons,
			roleAction(if wearing then "Lagoon" else "Kelp", {
				text = if wearing then "Remove" else `Wear`,
				onClick = function()
					if buying then
						return
					end
					buying = true
					task.spawn(function()
						local response = Net.Invoke("EquipRodSkin", if wearing then "" else skinId)
						buying = false
						if not response.ok then
							ctx.toast(tostring(response.error or "That didn't work."), "bad")
						else
							ctx.toast(
								if wearing
									then "Rod finish removed."
									else `Wearing {if skin then skin.name else skinId}.`,
								"good"
							)
						end
						ctx.refresh()
					end)
				end,
			})
		)
	end
	return buttons
end

local function percent(fraction: number): string
	return `{math.floor(fraction * 100 + 0.5)}%`
end

-- Current total effect of an upgrade, in words ("+30% pond Gold/sec").
local function effectText(def: Prestige.UpgradeDef, level: number): string
	if level <= 0 then
		return "" -- the Lv 0/N pill already says so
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
	return if id == "Thermal" then "The Ember Grotto" else id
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

-- Owned title ids, from the Fish Index view (IndexService sends every title with `owned`).
local function ownedTitles(snapshot: Snapshot): { [string]: boolean }
	local owned: { [string]: boolean } = {}
	local index = snapshot.index
	if index and index.titles then
		for _, title in index.titles do
			if title.owned then
				owned[title.id] = true
			end
		end
	end
	return owned
end

-- F6 Challenge Tides rows (appended to `rows`). The server decides everything (eligibility,
-- when the rule starts, what it refuses); these rows only show the state and send intents.
function TidePage.ChallengeRows(snapshot: Snapshot, ctx: Context, rows: { Row })
	local view = snapshot.prestige
	if not view then
		return
	end
	local config = Prestige.ChallengeTides
	local challenge = view.challenge
	local active = Prestige.ActiveChallenge(challenge)
	local pendingRule = if Prestige.ChallengePending(challenge) and challenge
		then Prestige.GetChallenge(challenge.ruleId)
		else nil
	local unlocked = view.level >= config.UnlockTide
	local headerText = if not unlocked
		then `Optional harder runs for a title and a pond trim. Open at Tide level {config.UnlockTide}.`
		elseif active then `This run: {active.name}. Finish the run with a Tide Reset to earn it.`
		elseif pendingRule then `{pendingRule.name} starts at your next Tide Reset.`
		else "Pick one rule for a whole run."
	local headerButtons: { ManagementPanel.Action } = {}
	if active or pendingRule then
		table.insert(
			headerButtons,
			roleAction("Coral", {
				text = "Drop",
				onClick = function()
					pearlRequest(ctx, "AbandonChallengeTide")
				end,
			})
		)
	end
	table.insert(rows, {
		title = "Challenge Tides",
		quality = if active then "ACTIVE" elseif pendingRule then "NEXT RUN" else nil,
		color = if unlocked then PEARL_COLOR else LOCKED_COLOR,
		silhouette = not unlocked,
		subtitle = headerText,
		buttons = headerButtons,
		details = if unlocked
			then {
				label = "HOW IT WORKS",
				title = "Challenge Tides",
				sections = {
					{
						lines = {
							"Pick one rule for a whole run.",
							"Chosen at the start of a run, it starts now. Later, it starts at your next Tide Reset.",
							"Buy every Gold slot and do a Tide Reset under the rule to earn it.",
						},
					},
					{
						heading = "Reward",
						lines = {
							"A title and a pond trim. Never power.",
							"Pearls are paid as normal.",
							"Dropping a rule costs nothing.",
						},
					},
				},
			}
			else nil,
	})
	if not unlocked then
		return
	end
	local owned = ownedTitles(snapshot)
	local busy = active ~= nil or pendingRule ~= nil
	for _, rule in config.Rules do
		local title = Titles.Get(rule.titleId)
		local earned = owned[rule.titleId] == true
		local waterOpen = rule.water == nil or Prestige.IsBiomeUnlocked(view.level, rule.water)
		local isCurrent = (active and active.id == rule.id) or (pendingRule and pendingRule.id == rule.id)
		local ruleId = rule.id
		local buttons: { ManagementPanel.Action } = {}
		if not isCurrent then
			local can = not busy and waterOpen
			table.insert(
				buttons,
				roleAction(if can then "Pearl" else "Disabled", {
					text = "Choose",
					disabled = not can,
					onClick = function()
						pearlRequest(ctx, "ChooseChallengeTide", ruleId)
					end,
				})
			)
		end
		table.insert(rows, {
			title = rule.name,
			quality = if isCurrent then (if active then "ACTIVE" else "NEXT RUN") elseif earned then "EARNED" else nil,
			color = if waterOpen then PEARL_COLOR else LOCKED_COLOR,
			silhouette = not waterOpen,
			subtitle = `{rule.description}\nReward: "{if title then title.name else rule.titleId}" title + {rule.trimName}.`,
			buttons = buttons,
		})
	end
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
	-- The card keeps two short lines (where you stand, what's next); what a reset takes and
	-- keeps moved behind WHAT RESETS? (it was a 297-character paragraph that clipped on phones).
	local status = if view.canReset
		then `A reset now pays {pearls(view.pending)}.`
		else `Needs {need} Gold pond slots. This run is worth {pearls(view.pending)} so far.`
	local resetsLines = {
		`Your Gold, pond slots 4-{need}, and every fish (locked ones too).`,
	}
	local keepsLines = {
		"Rods and their stars, and your baits.",
		"Fish Index, Mutation Index and their Luck.",
		"Stats, leaderboards and Robux pond slots.",
	}
	local keptFish = Prestige.KeptFish(view)
	if keptFish > 0 then
		table.insert(keepsLines, `Keepsake Tank: your best {keptFish} fish, as trophies.`)
	end
	local startingGold = Prestige.StartingGold(view)
	if startingGold > 0 then
		table.insert(keepsLines, `Seed Purse: you start with {Format.Number(startingGold)} Gold.`)
	end
	local keptSlots = Prestige.KeptSlots(view)
	if keptSlots > 0 then
		table.insert(
			keepsLines,
			`Deep Foundations: you keep {keptSlots} Gold pond slot{if keptSlots == 1 then "" else "s"}.`
		)
	end
	local rows: { Row } = {
		{
			title = `Tide Reset • Tide level {view.level}`,
			quality = pearls(view.currency),
			landmark = "Pond",
			color = PEARL_COLOR,
			highlight = if view.canReset then "READY" else nil,
			subtitle = if armed
				then `Tap again within {Prestige.ConfirmWindowSeconds} s: your Gold, slots and fish reset now.`
				else `{status}\nNext Pearl: {Format.Number(nextPearlIn)} more Gold.`,
			progress = { current = math.min(snapshot.slotsUnlocked, need), max = need, label = "Gold pond slots" },
			buttons = { resetButton(view, ctx) },
			details = {
				label = "WHAT RESETS?",
				title = "Tide Reset",
				sections = {
					{ heading = "Resets", lines = resetsLines },
					{ heading = "Keeps", lines = keepsLines },
					{
						heading = "You get",
						lines = {
							"Tide Pearls for upgrades that last forever.",
							"Tide level +1.",
							"A longer run pays more Pearls, but each extra Pearl costs more Gold.",
						},
					},
				},
			},
		},
	}

	-- Waters behind a Tide level (the Ember Grotto at Tide 1).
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
					pearlRequest(ctx, "BuyTideUpgrade", upgradeId)
				end,
			})
		end
		table.insert(rows, {
			title = def.name,
			quality = `Lv {level}/{def.maxLevel}`,
			color = PEARL_COLOR,
			subtitle = `{def.description} per level.{if level > 0 then ` {effectText(def, level)}.` else ""}{if cost
				then `\nNext level: {pearls(cost)}.`
				else "\nMaxed out."}`,
			progress = { current = level, max = def.maxLevel, color = PEARL_COLOR },
			buttons = { button },
		})
	end

	-- F6 Challenge Tides (Prestige.ChallengeTides): optional rules from Tide 3, title + trim only.
	TidePage.ChallengeRows(snapshot, ctx, rows)

	-- The Tidekeeper's Exchange: shelves that open by Tide level (Config/Prestige.luau).
	table.insert(rows, {
		title = "Tidekeeper's Exchange",
		quality = pearls(view.currency),
		color = PEARL_COLOR,
		subtitle = "Pearl upgrades for every run. Shelves open at Tide 1, 2 and 3. None change catch odds.",
	})
	for _, def in Prestige.Shop do
		local level = view.shop[def.id] or 0
		local locked = view.level < def.tideLevel
		local cost = Prestige.ShopCost(def, level)
		local maxed = cost == nil
		local quality = if locked
			then `Tide {def.tideLevel}`
			elseif def.repeatable == true then "Repeatable"
			elseif def.kind == "Finish" then (if level > 0 then "OWNED" else "Cosmetic")
			else `Lv {level}/{#def.costs}`
		local effect = if locked then "" else shopEffectText(def, level, snapshot)
		local subtitle = if locked
			then `{def.description}. Opens at Tide level {def.tideLevel}.`
			else `{def.description}.{if effect ~= "" then ` {effect}` else ""}{nextLevelText(def, level)}{if cost
				then `\nNext: {pearls(cost)}.`
				elseif maxed and def.kind ~= "Finish" then "\nMaxed out."
				else ""}`
		table.insert(rows, {
			title = def.name,
			quality = quality,
			color = if locked then LOCKED_COLOR else PEARL_COLOR,
			silhouette = locked,
			subtitle = subtitle,
			progress = if def.repeatable == true
					or def.kind == "Finish"
					or locked
				then nil
				else { current = level, max = #def.costs, color = PEARL_COLOR },
			buttons = shopButtons(def, level, snapshot, ctx),
		})
	end

	return rows,
		`{Prestige.CurrencyName} come only from Tide Resets (never Robux). Earned so far: {Format.Number(
			view.totalCurrencyEarned
		)}.`
end

return TidePage
