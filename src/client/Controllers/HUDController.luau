--!strict
-- Exploration HUD: nautical brass gold card, dynamic riveted-steel weather banner,
-- focus [E] CAST CTA, illustrated navigation tray, and management panels.
--
-- Everything shown here comes from ClientState; every button sends a request
-- and waits for the server's answer. Nothing is predicted locally.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Types = require(Shared.Types)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Rarities = require(Shared.Config.Rarities)
local Creatures = require(Shared.Config.Creatures)
local Mutations = require(Shared.Config.Mutations)
local Rods = require(Shared.Config.Rods)
local Baits = require(Shared.Config.Baits)
local Biomes = require(Shared.Config.Biomes)
local PondConfig = require(Shared.Config.PondConfig)
local Prestige = require(Shared.Config.Prestige)
local IndexRewards = require(Shared.Config.IndexRewards)
local Seasons = require(Shared.Config.Seasons)
local Travel = require(Shared.Config.Travel)
local WeatherConfig = require(Shared.Config.Weather)

local ClientSettings = require(script.Parent.Parent.ClientSettings)
local ClientState = require(script.Parent.Parent.ClientState)
local GoalTracker = require(script.Parent.Parent.GoalTracker)
local DockArt = require(script.Parent.Parent.UI.DockArt)
local GuideModal = require(script.Parent.Parent.UI.GuideModal)
local Kit = require(script.Parent.Parent.UI.Kit)
local ManagementPanel = require(script.Parent.Parent.UI.ManagementPanel)
local OddsModal = require(script.Parent.Parent.UI.OddsModal)
local SettingsModal = require(script.Parent.Parent.UI.SettingsModal)
local SpectacleBanner = require(script.Parent.Parent.UI.SpectacleBanner)
local TidePage = require(script.Parent.Parent.UI.TidePage)
local StorePage = require(script.Parent.Parent.UI.StorePage)
local Effects = require(script.Parent.Parent.Visual.Effects)
local FloatingText = require(script.Parent.Parent.Visual.FloatingText)
local AudioController = require(script.Parent.AudioController)
local CameraController = require(script.Parent.CameraController)
local GachaRevealController = require(script.Parent.GachaRevealController)

type Snapshot = Types.Snapshot
type CreatureInstance = Types.CreatureInstance
type Rarity = Types.Rarity
type MutationId = Types.MutationId
type WeatherId = Types.WeatherId

type RowButton = ManagementPanel.Action
type RowPill = ManagementPanel.Pill
type Row = ManagementPanel.Row
type SortMode = ManagementPanel.SortMode
type FilterMode = ManagementPanel.FilterMode
type DailyView = {
	canClaim: boolean?,
	streak: number?,
	day: number?,
	nextIn: number?,
	nextDay: number?,
	rewardPreview: { { day: number, label: string, title: string? } }?,
}
type MerchantStock = {
	rotationId: number,
	resetsAt: number,
	baitId: string,
	bundle: number,
	originalPrice: number,
	price: number,
	discountPct: number,
	maxBundles: number,
	bought: number,
	remaining: number,
}

local Theme = Kit.Theme
local player = Players.LocalPlayer
local rng = Random.new()

local HUDController = {}

-- Set by ReelController: called when the cast button is pressed.
HUDController.OnCastPressed = nil :: (() -> ())?

local gui: ScreenGui
local goldLabel: TextLabel
local goldScale: UIScale
local rateLabel: TextLabel
local rateFill: Frame
local weatherLabel: TextLabel
local weatherIcon: TextLabel
local weatherNote: TextLabel
local weatherTimer: TextLabel
local weatherForecast: TextLabel
local weatherInteriorGradient: UIGradient
local weatherLeftWing: Frame
local weatherRightWing: Frame
local weatherSirenGlow: Frame
local weatherPulseTweens: { Tween } = {}
local buffPanel: Frame
local buffLabel: TextLabel
local teleportPanel: Frame
local dailyButton: TextButton
local dailyGradient: UIGradient
local dailyStroke: UIStroke
local dailyGlow: Frame
local dailyLabel: TextLabel
local castButton: TextButton
local castSubLabel: TextLabel
local castSubStroke: UIStroke
local toastHolder: Frame
local panel: ManagementPanel.View
local guideModal: GuideModal.Handle
local oddsModal: OddsModal.Handle
local settingsModal: SettingsModal.Handle
local menuLabels: { [string]: TextLabel } = {}

local currentTab: string? = nil
local backpackSort: SortMode = "Income"
local backpackFilter: FilterMode = "All"
local backpackSearch = ""
local visibleUnlockedUids: { string } = {}
local bulkSelling = false
local equippingBest = false
local merchantStock: MerchantStock? = nil
local merchantFetching = false
local buyingMerchant = false
local lastGold: number? = nil
local lastCoinSoundAt = 0
local goldPopTween: Tween? = nil
local rateFillTween: Tween? = nil
local dailyPulseTween: Tween? = nil
local claimingDaily = false
local rightMargin = 20
local rightWidth = 226
local stackGap = 10
local rightStackTopY = 124
local ZONE_PADDING = 6 -- Mirrors FishingService.ZONE_PADDING

local MUTATION_BADGE_COLORS: { [MutationId]: Color3 } = {
	Normal = Color3.fromRGB(168, 180, 198),
	Albino = Color3.fromRGB(238, 232, 255),
	Golden = Color3.fromRGB(255, 208, 68),
	Bioluminescent = Color3.fromRGB(62, 234, 255),
	StormCharged = Color3.fromRGB(130, 188, 255),
	VoidTouched = Color3.fromRGB(196, 104, 255),
}

local COIN_SOUND_COOLDOWN = 1.2
local GOLD_POP_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RATE_FILL_TWEEN = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local CLEAR_PALETTE = { top = Color3.fromRGB(86, 174, 238), bottom = Color3.fromRGB(168, 218, 248) }
local WEATHER_PALETTES: { [WeatherId]: { top: Color3, bottom: Color3 } } = {
	Clear = CLEAR_PALETTE,
	Rain = { top = Color3.fromRGB(54, 82, 118), bottom = Color3.fromRGB(26, 40, 64) },
	Storm = { top = Color3.fromRGB(36, 48, 72), bottom = Color3.fromRGB(16, 23, 38) },
}

local WEATHER_ICONS: { [WeatherId]: string } = {
	Clear = "☀️",
	Rain = "🌧️",
	Storm = "⛈️",
}

-- Handbook (GuideModal) page that explains each panel, auto-shown the first time
-- a player who has not used that system yet opens it (see handbookStillNew).
-- Pages: 1 Casting, 2 Bait rules, 3 Reeling, 4 Pond & Auras, 5 Weather, 6 Rods/Fusion/Index.
local HANDBOOK_PAGE_FOR_TAB: { [string]: number } = {
	Pond = 4,
	Baits = 2,
	Shop = 6,
	Rods = 6,
	Index = 6,
}
local handbookShown: { [number]: boolean } = {}

local TRAVEL_COLORS: { [string]: Color3 } = {
	Hub = Color3.fromRGB(196, 144, 72),
	Freshwater = Color3.fromRGB(56, 170, 244),
	Saltwater = Color3.fromRGB(88, 114, 242),
	Thermal = Biomes.Get("Thermal").color,
}

-- Toasts ------------------------------------------------------------------------------

function HUDController.Toast(text: string, kind: string?)
	if not toastHolder then
		return
	end
	local color = if kind == "good" then Theme.Good elseif kind == "bad" then Theme.Bad else Theme.Brass
	local toast = Kit.Label({
		Text = text,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundColor3 = Theme.Panel,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = toastHolder,
	})
	Kit.Corner(toast, 8)
	Kit.Stroke(toast, color, 2)
	Kit.Padding(toast, 12, 8)

	task.delay(3.5, function()
		local tween =
			TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		toast:Destroy()
	end)
end

local function announce(text: string, rarity: string?, userId: number?)
	local info: Rarities.RarityInfo? = nil
	if type(rarity) == "string" then
		for _, r: Types.Rarity in Rarities.Order do
			if r == rarity then
				info = Rarities.Get(r)
				break
			end
		end
	end
	local rarityColor = if info then info.color else Theme.Gold
	local title = if info then `★ {string.upper(info.id)} CATCH! ★` else "★ RARE DISCOVERY! ★"
	SpectacleBanner.Show(title, text, rarityColor, 4.4)
	AudioController.Play("CatchEpic", nil, 0.45)

	if type(userId) == "number" then
		local catcher = Players:GetPlayerByUserId(userId)
		local character = if catcher then catcher.Character else nil
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			Effects.Skybeam(hrp.Position, rarityColor, 4.0, 1.15)
		end
	end
end

-- Requests ----------------------------------------------------------------------------

-- Sends a request off the UI thread; shows the server's error as a toast.
local function request(name: string, onSuccess: ((response: { [string]: any }) -> ())?, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local response = Net.Invoke(name, table.unpack(args, 1, args.n))
		if not response.ok then
			HUDController.Toast(tostring(response.error or "That didn't work."), "bad")
		elseif onSuccess then
			onSuccess(response)
		end
	end)
end

-- Text helpers ------------------------------------------------------------------------

local function creatureTitle(creature: CreatureInstance): (string, Color3, string)
	local species = Creatures.Get(creature.speciesId)
	if not species then
		return "Unknown", Theme.Text, ""
	end
	local tags = ""
	if creature.colossal then
		tags ..= " · ★ COLOSSAL"
	end
	if creature.mutation ~= "Normal" then
		tags ..= " · " .. Mutations.Get(creature.mutation).name
	end
	local rarityInfo = Rarities.Get(species.rarity)
	return species.name, rarityInfo.color, `[{species.rarity}]{tags}`
end

local function slottedUids(snapshot: Snapshot): { [string]: string }
	local map: { [string]: string } = {}
	for slotKey, uid in snapshot.pond do
		map[uid] = slotKey
	end
	return map
end

local function backpackCount(snapshot: Snapshot): number
	local total = 0
	for _ in snapshot.creatures do
		total += 1
	end
	local slotted = 0
	for _ in snapshot.pond do
		slotted += 1
	end
	return total - slotted
end

local function firstEmptySlot(snapshot: Snapshot): number?
	for slot = 1, snapshot.maxSlots do
		if not snapshot.pond[tostring(slot)] then
			return slot
		end
	end
	return nil
end

local function equipBestPond()
	if equippingBest then
		return
	end
	equippingBest = true
	task.spawn(function()
		local response = Net.Invoke("EquipBestPond")
		equippingBest = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Couldn't equip best fish right now."), "bad")
			return
		end
		AudioController.Play("QuestComplete")
		local equippedCount = if type(response.equipped) == "number"
			then response.equipped
			elseif type(response.count) == "number" then response.count
			elseif type(response.placed) == "number" then response.placed
			else nil
		local totalRate = if type(response.incomeTotal) == "number"
			then response.incomeTotal
			elseif type(response.goldPerSec) == "number" then response.goldPerSec
			elseif type(response.totalIncome) == "number" then response.totalIncome
			else nil
		if equippedCount and totalRate then
			HUDController.Toast(`Equipped best {equippedCount} fish ({Format.Rate(totalRate)})!`, "good")
		elseif equippedCount then
			HUDController.Toast(`Equipped best {equippedCount} fish!`, "good")
		elseif type(response.message) == "string" and response.message ~= "" then
			HUDController.Toast(response.message, "good")
		else
			HUDController.Toast("Equipped your best fish into My Pond!", "good")
		end
	end)
end

-- Forward declaration for tabs that trigger live refreshes (Merchant stock, Sort/Filter).
local refreshPanel: () -> ()

local function fetchMerchantStock()
	if merchantFetching then
		return
	end
	merchantFetching = true
	task.spawn(function()
		local response = Net.Invoke("GetMerchantStock")
		merchantFetching = false
		if response.ok and type(response.baitId) == "string" then
			merchantStock = {
				rotationId = if type(response.rotationId) == "number" then response.rotationId else 0,
				resetsAt = if type(response.resetsAt) == "number" then response.resetsAt else os.time() + 900,
				baitId = response.baitId,
				bundle = if type(response.bundle) == "number" then response.bundle else 1,
				originalPrice = if type(response.originalPrice) == "number" then response.originalPrice else 0,
				price = if type(response.price) == "number" then response.price else 0,
				discountPct = if type(response.discountPct) == "number" then response.discountPct else 20,
				maxBundles = if type(response.maxBundles) == "number" then response.maxBundles else 3,
				bought = if type(response.bought) == "number" then response.bought else 0,
				remaining = if type(response.remaining) == "number" then response.remaining else 0,
			}
			if currentTab == "Baits" and refreshPanel then
				refreshPanel()
			end
		end
	end)
end

local function isCreatureLocked(creature: CreatureInstance): boolean
	return (creature :: any).locked == true
end

local function matchesBackpackFilter(creature: CreatureInstance, filterMode: FilterMode): boolean
	if filterMode == "All" then
		return true
	end
	if filterMode == "Mutated" then
		return creature.mutation ~= "Normal"
	end
	local species = Creatures.Get(creature.speciesId)
	if not species then
		return false
	end
	local filterBiome: Types.Biome? = Biomes.FromValue(filterMode)
	if filterBiome then
		return species.biome == filterBiome
	elseif filterMode == "EpicPlus" then
		return Rarities.IsAtLeast(species.rarity, "Epic")
	end
	return true
end

local function matchesBackpackSearch(creature: CreatureInstance, query: string): boolean
	local trimmed = string.match(query, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return true
	end
	local needle = string.lower(trimmed)
	local species = Creatures.Get(creature.speciesId)
	if species then
		if string.find(string.lower(species.name), needle, 1, true) then
			return true
		end
		if string.find(string.lower(species.rarity), needle, 1, true) then
			return true
		end
		if string.find(string.lower(species.biome), needle, 1, true) then
			return true
		end
	end
	if creature.mutation ~= "Normal" then
		local mutDef = Mutations.Get(creature.mutation)
		if string.find(string.lower(mutDef.name), needle, 1, true) then
			return true
		end
	end
	if creature.colossal and string.find("colossal", needle, 1, true) then
		return true
	end
	if isCreatureLocked(creature) and string.find("locked", needle, 1, true) then
		return true
	end
	return false
end

local function sortKeyForCreature(creature: CreatureInstance, sortMode: SortMode): number
	if sortMode == "Sell" then
		return PondConfig.SellValue(creature)
	elseif sortMode == "Weight" then
		return creature.weight
	elseif sortMode == "Rarity" then
		local species = Creatures.Get(creature.speciesId)
		return if species then Rarities.Get(species.rarity).order else 0
	elseif sortMode == "Mutation" then
		return Mutations.GetMultiplier(creature.mutation)
	end
	return Creatures.BaseIncome(creature)
end

local function bulkSellUnlocked()
	if bulkSelling or #visibleUnlockedUids == 0 then
		return
	end
	local uids = table.clone(visibleUnlockedUids)
	bulkSelling = true
	task.spawn(function()
		local response = Net.Invoke("SellBulk", uids)
		bulkSelling = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Couldn't bulk sell fish right now."), "bad")
			return
		end
		AudioController.Play("CoinGain")
		local soldCount = if type(response.sold) == "number"
			then response.sold
			elseif type(response.count) == "number" then response.count
			else #uids
		local earnedGold = if type(response.gold) == "number" then response.gold else 0
		HUDController.Toast(`Sold {soldCount} fish for {Format.Number(earnedGold)} Gold!`, "good")
	end)
end

-- Panel tabs --------------------------------------------------------------------------

local function backpackRows(snapshot: Snapshot): ({ Row }, string)
	local slotted = slottedUids(snapshot)

	-- Compute Pond comparison baseline (open slot count + lowest earning slotted fish)
	local emptySlotCount = 0
	local lowestPondIncome: number? = nil
	for slot = 1, snapshot.maxSlots do
		local pondUid = snapshot.pond[tostring(slot)]
		local pondCreature = if pondUid then snapshot.creatures[pondUid] else nil
		if pondCreature then
			local inc = Creatures.BaseIncome(pondCreature)
			if lowestPondIncome == nil or inc < lowestPondIncome then
				lowestPondIncome = inc
			end
		else
			emptySlotCount += 1
		end
	end

	local unslottedTotal = 0
	local list: { CreatureInstance } = {}
	for uid, creature in snapshot.creatures do
		if not slotted[uid] then
			unslottedTotal += 1
			if matchesBackpackFilter(creature, backpackFilter) and matchesBackpackSearch(creature, backpackSearch) then
				table.insert(list, creature)
			end
		end
	end
	ManagementPanel.SetBackpackFilterState(panel, backpackSort, backpackFilter, unslottedTotal)

	table.sort(list, function(a: CreatureInstance, b: CreatureInstance): boolean
		local ka = sortKeyForCreature(a, backpackSort)
		local kb = sortKeyForCreature(b, backpackSort)
		if ka ~= kb then
			return ka > kb
		end
		local ia, ib = Creatures.BaseIncome(a), Creatures.BaseIncome(b)
		if ia ~= ib then
			return ia > ib
		end
		return a.uid < b.uid
	end)

	local nextUnlockedUids: { string } = {}
	local visibleUnlockedGold = 0
	local visibleLockedCount = 0
	local rows: { Row } = {}
	for _, creature in list do
		local title, color, quality = creatureTitle(creature)
		local uid = creature.uid
		local sellValue = Prestige.SellValue(snapshot.prestige, creature) -- Phase 3.1 Appraiser's Favour
		local fishIncome = Creatures.BaseIncome(creature)
		local holding = player:GetAttribute("HeldUid") == uid
		local locked = isCreatureLocked(creature)
		if locked then
			visibleLockedCount += 1
		else
			table.insert(nextUnlockedUids, uid)
			visibleUnlockedGold += sellValue
		end

		local contextNote: string? = nil
		local contextColor: Color3? = nil
		if emptySlotCount > 0 then
			if locked then
				contextNote = `LOCKED · ▲ Open Pond Slot ({Format.Rate(fishIncome)})`
				contextColor = Theme.Gold
			else
				contextNote = `▲ Open Pond Slot ({Format.Rate(fishIncome)})`
				contextColor = Theme.Good
			end
		elseif lowestPondIncome ~= nil and fishIncome > lowestPondIncome then
			local delta = fishIncome - lowestPondIncome
			if locked then
				contextNote = `LOCKED · ▲ {Format.Rate(delta)} Pond Upgrade!`
				contextColor = Theme.Gold
			else
				contextNote = `▲ {Format.Rate(delta)} Pond Upgrade!`
				contextColor = Theme.Good
			end
		elseif locked then
			contextNote = "LOCKED - Protected from Bulk Sell"
			contextColor = Theme.Gold
		end

		table.insert(rows, {
			uid = uid,
			tag = Format.Weight(creature.weight),
			badge = if holding then "HELD" elseif creature.colossal then "★" else nil,
			locked = locked,
			contextNote = contextNote,
			contextColor = contextColor,
			title = title,
			quality = quality,
			color = color,
			subtitle = `{Format.Weight(creature.weight)} · {Format.Rate(fishIncome)}`,
			preview = { kind = "Creature", id = creature.speciesId, mutation = creature.mutation },
			buttons = {
				{
					text = "Place",
					color = Theme.Good,
					onClick = function()
						local latest = ClientState.Snapshot
						local slot = if latest then firstEmptySlot(latest) else nil
						if not slot then
							HUDController.Toast("Your pond is full. Remove a fish or unlock a slot.", "bad")
							return
						end
						request("PondPlace", nil, uid, slot)
					end,
				},
				{
					text = if locked then "Unlock" else "Lock",
					color = if locked then Theme.Brass else Theme.PanelLight,
					onClick = function()
						request("ToggleLock", nil, uid)
					end,
				},
				{
					-- Carry it in your hands so other players can see it at full size.
					text = if holding then "Put Away" else "Show Off",
					color = if holding then Theme.PanelLight else Theme.Accent,
					onClick = function()
						if holding then
							request("Hold", nil, false)
						else
							request("Hold", function()
								HUDController.ClosePanel()
							end, uid)
						end
					end,
				},
				{
					text = if locked then "Locked" else `Sell {Format.Number(sellValue)}g`,
					color = if locked then Theme.PanelLight else Theme.Gold,
					disabled = locked,
					onClick = function()
						if locked then
							return
						end
						request("SellCreature", function(response: { [string]: any })
							AudioController.Play("CoinGain")
							HUDController.Toast(`Sold for {Format.Number(response.gold)} Gold.`, "good")
						end, uid)
					end,
				},
			},
		})
	end

	visibleUnlockedUids = nextUnlockedUids
	local unlockedValText = `{Format.Number(visibleUnlockedGold)}g`
	local summaryText = if #list == unslottedTotal
		then `{unslottedTotal} fish · {visibleLockedCount} Locked · {unlockedValText}`
		else `Showing {#list} of {unslottedTotal} · {visibleLockedCount} Locked · {unlockedValText}`
	ManagementPanel.SetBackpackSummary(panel, {
		shownCount = #list,
		totalCount = unslottedTotal,
		capacity = snapshot.backpackCap,
		lockedCount = visibleLockedCount,
		unlockedCount = #nextUnlockedUids,
		unlockedValueText = unlockedValText,
		summaryText = summaryText,
	})

	local footerPrefix = if #list == unslottedTotal
		then `{unslottedTotal}/{snapshot.backpackCap} creatures`
		else `Showing {#list} of {unslottedTotal} creatures`
	return rows, `{footerPrefix} · Fish Appraiser pays {PondConfig.SellSeconds}s of income`
end

local function rodRows(snapshot: Snapshot): ({ Row }, string)
	local owned: { Rods.RodDef } = {}
	for rodId in snapshot.rods do
		local def = Rods.Get(rodId)
		if def then
			table.insert(owned, def)
		end
	end
	table.sort(owned, function(a: Rods.RodDef, b: Rods.RodDef): boolean
		return Rarities.Get(a.rarity).order > Rarities.Get(b.rarity).order
	end)

	local rows: { Row } = {}
	for _, def in owned do
		local state = snapshot.rods[def.id]
		local stats = Rods.GetStats(def.id, state.stars)
		local rarityInfo = Rarities.Get(def.rarity)
		local maxed = state.stars >= Rods.Stars.Max
		local needed = if maxed then 1 else (Rods.Stars.ShardsToNext[state.stars] or 1)
		local fuseCost = Rods.FuseCost(def, state.stars)
		local barText = if stats.barSizeBonus > 0
			then string.format(" · +%d%% Catch Bar", math.floor(stats.barSizeBonus * 100 + 0.5))
			else ""
		local starBonusPct = math.floor((state.stars - 1) * Rods.Stars.LuckPerStar * 100 + 0.5)
		local starBoostNote = if starBonusPct > 0 then ` (+{starBonusPct}% ★ boost)` else ""
		local equipped = snapshot.equippedRod == def.id
		local rodId = def.id
		local rodName = def.name

		local pills: { RowPill } = {
			{
				text = if maxed then "★5 MAXED" else `★{state.stars} → ★{state.stars + 1}`,
				color = if maxed then Theme.Gold else Theme.Brass,
			},
		}

		local buttons: { RowButton } = {
			{
				text = if equipped then "Equipped" else "Equip",
				color = if equipped then Theme.PanelLight else Theme.Accent,
				onClick = function()
					if not equipped then
						request("Equip", nil, "Rod", rodId)
					end
				end,
			},
		}
		if not maxed then
			table.insert(buttons, {
				text = `Fuse +1 Shard ({Format.Number(fuseCost)}g)`,
				color = Theme.Gold,
				onClick = function()
					request("FuseRod", function(response: { [string]: any })
						local gained = if type(response.starsGained) == "number" then response.starsGained else 0
						if gained > 0 then
							AudioController.Play("QuestComplete")
							HUDController.Toast(`{rodName} ascended to ★{response.stars}!`, "good")
						else
							AudioController.Play("CoinGain")
							HUDController.Toast(
								`Fused +1 shard onto {rodName} ({response.shards}/{response.shardsNeeded}).`,
								"good"
							)
						end
					end, rodId, false)
				end,
			})
		end

		table.insert(rows, {
			title = `{def.name}  {string.rep("★", state.stars)}{string.rep("☆", Rods.Stars.Max - state.stars)}`,
			quality = `[{def.rarity}]`,
			pills = pills,
			progress = {
				current = if maxed then 1 else state.shards,
				max = needed,
				label = if maxed
					then "MAX ★5 (+32% Luck · +16% Weight)"
					else `Shards {state.shards}/{needed}  (+8% Luck & +4% Weight per ★)`,
				color = if maxed then Theme.Gold else rarityInfo.color,
			},
			preview = { kind = "Rod", id = def.id },
			color = rarityInfo.color,
			subtitle = string.format(
				"%.2fx Luck · %.2fx Weight · +%d%% Mutation%s%s\n%s",
				stats.luck,
				stats.weight,
				math.floor(stats.mutationBonus * 100 + 0.5),
				barText,
				starBoostNote,
				def.description
			),
			buttons = buttons,
		})
	end
	return rows, "Fuse shards or pull duplicates to raise any owned rod from ★1 to ★5."
end

local function biomePillFor(biome: Types.Biome?): RowPill
	if biome then
		local def = Biomes.Get(biome)
		return { text = `[{def.name}]`, color = def.color }
	end
	return { text = "[All Waters]", color = Theme.Gold }
end

local function baitRows(snapshot: Snapshot): ({ Row }, string)
	local rows: { Row } = {}

	-- Rotating Merchant Special banner at the top of Baits tab
	local stock = merchantStock
	if stock then
		local dealDef = Baits.Get(stock.baitId)
		if dealDef then
			local remainingSecs = math.max(0, stock.resetsAt - os.time())
			local soldOut = stock.remaining <= 0
			table.insert(rows, {
				title = `Merchant Special: {dealDef.name} x{stock.bundle}`,
				quality = `[{dealDef.rarity}]`,
				pills = {
					biomePillFor(dealDef.biome),
					{ text = `{stock.discountPct}% OFF`, color = Theme.Good },
					{
						text = `Stock {stock.remaining}/{stock.maxBundles}`,
						color = if soldOut then Theme.Bad else Theme.Gold,
					},
				},
				highlight = `★ {stock.discountPct}% OFF DEAL`,
				countBadge = `x{stock.bundle}`,
				countBadgeColor = Theme.Gold,
				preview = { kind = "Bait", id = dealDef.id },
				spinPreview = true,
				color = Theme.Gold,
				subtitle = `Was {Format.Number(stock.originalPrice)}g → Now {Format.Number(stock.price)}g · Resets in {Format.Duration(
					remainingSecs
				)}\n{dealDef.description}`,
				buttons = {
					{
						text = if soldOut then "Sold Out" else `Buy Special ({Format.Number(stock.price)}g)`,
						color = if soldOut then Theme.PanelLight else Theme.Good,
						disabled = soldOut,
						onClick = function()
							if soldOut or buyingMerchant then
								return
							end
							buyingMerchant = true
							task.spawn(function()
								local response = Net.Invoke("BuyMerchantBait", 1)
								buyingMerchant = false
								if not response.ok then
									HUDController.Toast(tostring(response.error or "Couldn't buy special."), "bad")
									return
								end
								AudioController.Play("CoinGain")
								if merchantStock then
									if type(response.remaining) == "number" then
										merchantStock.remaining = response.remaining
									end
									if type(response.resetsAt) == "number" then
										merchantStock.resetsAt = response.resetsAt
									end
								end
								HUDController.Toast(
									`Bought Merchant Special: {dealDef.name} x{response.amount}!`,
									"good"
								)
								if currentTab == "Baits" then
									refreshPanel()
								end
							end)
						end,
					},
				},
			})
		end
	end

	for _, baitId in Baits.DisplayOrder do
		local def = Baits.Defs[baitId]
		local count = snapshot.baits[baitId] or 0
		local equipped = snapshot.equippedBait == baitId
		local hasBait = count > 0
		local equipBtn: RowButton
		if not hasBait then
			equipBtn = {
				text = "No Bait",
				color = Theme.PanelLight,
				disabled = true,
				onClick = function() end,
			}
		else
			equipBtn = {
				text = if equipped then "Equipped" else "Equip",
				color = if equipped then Theme.PanelLight else Theme.Accent,
				onClick = function()
					if not equipped then
						request("Equip", nil, "Bait", baitId)
					end
				end,
			}
		end
		local buttons: { RowButton } = { equipBtn }
		if def.price then
			local canAfford = snapshot.gold >= def.price
			table.insert(buttons, {
				text = `Buy x{def.bundle} ({Format.Number(def.price)}g)`,
				color = if canAfford then Theme.Gold else Color3.fromRGB(116, 98, 72),
				onClick = function()
					request("BuyBait", nil, baitId, 1)
				end,
			})
		end
		table.insert(rows, {
			title = def.name,
			quality = `[{def.rarity}]`,
			pills = { biomePillFor(def.biome) },
			countBadge = if hasBait then "x" .. count else "0",
			countBadgeColor = if hasBait then Color3.fromRGB(32, 136, 78) else Color3.fromRGB(132, 46, 50),
			preview = { kind = "Bait", id = baitId },
			color = Rarities.Get(def.rarity).color,
			subtitle = def.description,
			buttons = buttons,
		})
	end
	return rows,
		"Freshwater baits only work in Freshwater, Saltwater baits only in The Abyss and Thermal baits only in the Hot Springs. Starlight Roe works in any water."
end

-- Asks the server to move us; closes the panel on arrival.
local function travelTo(kind: string, plot: number?)
	request("Teleport", function(response: { [string]: any })
		HUDController.ClosePanel()
		HUDController.Toast(`Arrived at {tostring(response.name)}.`, "good")
	end, kind, plot)
end

local function travelRows(_snapshot: Snapshot): ({ Row }, string)
	local rows: { Row } = {
		{
			title = "My Pond",
			landmark = "Pond",
			color = Color3.fromRGB(232, 168, 56),
			subtitle = "Your own pond plot. Look for your face floating above it.",
			buttons = {
				{
					text = "Teleport",
					color = Theme.Good,
					onClick = function()
						travelTo("MyPond")
					end,
				},
			},
		},
	}
	for _, destination in Travel.Destinations do
		local id = destination.id
		table.insert(rows, {
			title = destination.name,
			landmark = id,
			color = TRAVEL_COLORS[id] or Theme.Accent,
			subtitle = destination.description,
			buttons = {
				{
					text = "Teleport",
					color = Theme.Good,
					onClick = function()
						travelTo(id)
					end,
				},
			},
		})
	end

	local plots: { number } = {}
	for plot, pond in ClientState.Ponds do
		if pond.ownerUserId ~= 0 and pond.ownerUserId ~= player.UserId then
			table.insert(plots, plot)
		end
	end
	table.sort(plots)
	for _, plot in plots do
		local pond = ClientState.Ponds[plot]
		table.insert(rows, {
			title = `{pond.ownerName}'s Pond`,
			landmark = "Pond",
			color = Theme.Brass,
			subtitle = `Pond {plot} · {Format.Rate(pond.total)} · feed it once every 10 minutes for +15% Luck each`,
			buttons = {
				{
					text = "Visit",
					color = Theme.Good,
					onClick = function()
						travelTo("Pond", plot)
					end,
				},
			},
		})
	end
	return rows, `Travel has a {Travel.Cooldown} second cooldown. Reel in your line before travelling.`
end

local function pondRows(snapshot: Snapshot): ({ Row }, string)
	local unique: { [string]: boolean } = {}
	local slottedCount = 0
	for slot = 1, snapshot.maxSlots do
		local uid = snapshot.pond[tostring(slot)]
		local creature = if uid then snapshot.creatures[uid] else nil
		if creature then
			slottedCount += 1
			unique[creature.speciesId] = true
		end
	end
	local uniqueCount = 0
	for _ in unique do
		uniqueCount += 1
	end

	local slotCap = math.max(PondConfig.MaxGoldSlots, snapshot.maxSlots)
	local plotText = if snapshot.plot > 0 then tostring(snapshot.plot) else "—"
	local rows: { Row } = {
		{
			title = `My Pond • Plot #{plotText}`,
			quality = `Total Income: {Format.Rate(snapshot.incomeTotal)}`,
			landmark = "Pond",
			color = Theme.Brass,
			subtitle = `Unlocked Slots: {snapshot.maxSlots}/{slotCap} • Active Fish: {slottedCount}/{snapshot.maxSlots} • {uniqueCount} unique species`,
			buttons = {
				{
					text = "★ EQUIP BEST",
					color = Theme.Gold,
					onClick = equipBestPond,
				},
				{
					text = "Teleport to My Pond",
					color = Theme.Good,
					onClick = function()
						travelTo("MyPond")
					end,
				},
			},
		},
	}

	for slot = 1, snapshot.maxSlots do
		local slotKey = tostring(slot)
		local uid = snapshot.pond[slotKey]
		local creature = if uid then snapshot.creatures[uid] else nil
		if creature and uid then
			local creatureUid = uid
			local title, color, quality = creatureTitle(creature)
			local aura = PondConfig.GetAuraOf(creature)
			local auraLine = if aura then `\nAura [{aura.name}]: {aura.description}` else ""
			table.insert(rows, {
				title = `Slot {slot} • {title}`,
				quality = quality,
				preview = { kind = "Creature", id = creature.speciesId, mutation = creature.mutation },
				color = color,
				subtitle = `Weight: {Format.Weight(creature.weight)} • Gain: {Format.Rate(
					snapshot.incomePerSlot[slotKey] or 0
				)}{auraLine}`,
				buttons = {
					{
						text = "Show Off",
						color = Theme.Accent,
						onClick = function()
							local fState = player:GetAttribute("FishingState")
							if fState == "Waiting" or fState == "Biting" then
								HUDController.Toast("Reel in your line first.", "bad")
								return
							end
							request("PondRemove", function()
								request("Hold", function()
									HUDController.ClosePanel()
								end, creatureUid)
							end, slot)
						end,
					},
					{
						text = "Remove",
						color = Theme.Danger,
						onClick = function()
							request("PondRemove", nil, slot)
						end,
					},
				},
			})
		else
			table.insert(rows, {
				title = `Slot {slot} • Empty`,
				quality = "[OPEN SLOT]",
				color = Color3.fromRGB(112, 136, 166),
				subtitle = "Empty water slot — place a creature from your Backpack to earn passive Gold/s.",
				buttons = {
					{
						text = "+ Equip Creature",
						color = Theme.Accent,
						onClick = function()
							HUDController.OpenTab("Backpack")
						end,
					},
				},
			})
		end
	end

	local nextSlot = snapshot.slotsUnlocked + 1
	local nextCost = PondConfig.GetSlotCost(nextSlot)
	if nextSlot <= PondConfig.MaxGoldSlots and nextCost then
		table.insert(rows, {
			title = `Slot {nextSlot} • LOCKED`,
			quality = "[GOLD UPGRADE]",
			color = Theme.Gold,
			subtitle = `Expand your pond capacity ({snapshot.slotsUnlocked}/{PondConfig.MaxGoldSlots} Gold slots unlocked).`,
			buttons = {
				{
					text = `Unlock ({Format.Number(nextCost)} Gold)`,
					color = Theme.Gold,
					onClick = function()
						request("BuySlot", function()
							HUDController.Toast(`Slot {nextSlot} unlocked!`, "good")
						end)
					end,
				},
			},
		})
	end
	-- Robux pond passes live in the Robux Store (Config/Monetization), apart from Gold items.
	table.insert(rows, {
		title = "More pond slots",
		quality = "[ROBUX STORE]",
		color = Theme.Accent,
		subtitle = "Pond passes (+2 permanent slots each) and the Master Aquarium's Gold Aura are in the Robux Store.",
		buttons = {
			{
				text = "Open Robux Store",
				color = Theme.Accent,
				onClick = function()
					HUDController.OpenTab("Store")
				end,
			},
		},
	})

	return rows,
		`Total Income: {Format.Rate(snapshot.incomeTotal)} • {uniqueCount} unique species • Epic+ creatures project pond auras`
end

local function oddsText(weights: { [Rarity]: number }): string
	local parts: { string } = {}
	for _, rarity: Rarity in Rarities.Order do
		if weights[rarity] then
			table.insert(parts, `{rarity} {weights[rarity]}%`)
		end
	end
	return table.concat(parts, " · ")
end

local function shopRows(snapshot: Snapshot): ({ Row }, string)
	local gacha = Rods.Gacha
	local pity = snapshot.pity.rod
	local untilPity = Rods.PullsUntilPity(pity)
	local crateOdds: { string } = {}
	for _, entry in Baits.GetCrateOdds() do
		local def = Baits.Get(entry.baitId)
		table.insert(crateOdds, `{if def then def.name else entry.baitId} x{entry.amount} {Format.Odds(entry.pct)}`)
	end

	-- The server has already granted the pulls; hand the results to the reveal
	-- animation. The panel closes so the reveal has the whole screen.
	local function showPulls(response: { [string]: any })
		HUDController.ClosePanel()
		GachaRevealController.PlayRods(response.results)
	end

	local rows: { Row } = {
		{
			title = "Rod Gacha Shrine",
			landmark = "Shrine",
			color = Rarities.Get("Epic").color,
			subtitle = `Odds: {oddsText(gacha.RarityWeights)}\n{if untilPity <= 1
				then "Epic+ guaranteed on your next pull."
				else `Epic+ guaranteed in {untilPity} pulls.`} Long-run Epic+ rate with pity: {Format.Odds(
				Rods.ConsolidatedEpicRate() * 100
			)} per pull.`,
			buttons = {
				{
					text = "Odds",
					color = Theme.Brass,
					onClick = function()
						oddsModal.Open(function()
							local current = ClientState.Snapshot
							return OddsModal.ShrineSheet(if current then current.pity.rod else pity)
						end)
					end,
				},
				{
					-- Prices grow with Gold pulls bought; same shared formula the server charges.
					text = `1 Pull ({Format.Number(Rods.GetPullCost(snapshot.rodPullsBought or 0))}g)`,
					color = Theme.Gold,
					onClick = function()
						request("RodPull", showPulls, 1)
					end,
				},
				{
					text = `{gacha.MultiCount} Pulls ({Format.Number(Rods.GetMultiCost(snapshot.rodPullsBought or 0))}g)`,
					color = Theme.Gold,
					onClick = function()
						request("RodPull", showPulls, gacha.MultiCount)
					end,
				},
			},
		},
		{
			title = "Bait Crate",
			landmark = "Crate",
			color = Theme.Good,
			subtitle = "Odds: " .. table.concat(crateOdds, " · "),
			buttons = {
				{
					text = "Odds",
					color = Theme.Brass,
					onClick = function()
						oddsModal.Open(OddsModal.CrateSheet)
					end,
				},
				{
					text = `Open ({Format.Number(Baits.Crate.Cost)}g)`,
					color = Theme.Gold,
					onClick = function()
						request("BaitCrate", function(response: { [string]: any })
							HUDController.ClosePanel()
							GachaRevealController.PlayBaits(response.results)
						end, 1)
					end,
				},
			},
		},
		{
			title = "Bait Merchant",
			landmark = "Merchant",
			color = Theme.Accent,
			subtitle = "Buy everyday bait by the bundle.",
			buttons = {
				{
					text = "Browse Baits",
					color = Theme.Accent,
					onClick = function()
						HUDController.OpenTab("Baits")
					end,
				},
			},
		},
		{
			title = "Robux Store",
			quality = "[ROBUX]",
			color = Color3.fromRGB(0, 176, 111),
			subtitle = "Pond passes, rod finishes and the Angler's Club. Robux never buys Gold, Luck or odds.",
			buttons = {
				{
					text = "Open Robux Store",
					color = Color3.fromRGB(0, 176, 111),
					onClick = function()
						HUDController.OpenTab("Store")
					end,
				},
			},
		},
	}
	return rows, "Tap Odds for every outcome. Shrine and crate use Gold only."
end

local function indexProgressCount(snapshot: Snapshot): (number, number)
	local total = #Creatures.List
	local rawIndex = (snapshot :: any).index
	if type(rawIndex) == "table" then
		if type(rawIndex.discoveredCount) == "number" then
			return rawIndex.discoveredCount,
				if type(rawIndex.totalSpecies) == "number" then rawIndex.totalSpecies else total
		end
		local entries = rawIndex.entries or rawIndex.species
		if type(entries) == "table" then
			local count = 0
			for _, species in Creatures.List do
				local entry = entries[species.id]
				if (type(entry) == "table" and entry.discovered ~= false) or snapshot.discovered[species.id] then
					count += 1
				end
			end
			return count, total
		end
	end
	local count = 0
	for _, species in Creatures.List do
		if snapshot.discovered[species.id] then
			count += 1
		end
	end
	return count, total
end

local function hasReadyIndexMilestone(snapshot: Snapshot): boolean
	local rawIndex: any = (snapshot :: any).index
	if type(rawIndex) ~= "table" then
		return false
	end
	local rawMilestones = rawIndex.milestones or rawIndex.rewards
	if type(rawMilestones) ~= "table" then
		return false
	end
	local claimedMap: any = if type(rawIndex.claimed) == "table" then rawIndex.claimed else {}
	local discoveredCount, totalSpecies = indexProgressCount(snapshot)
	for _, ms in rawMilestones do
		if type(ms) == "table" then
			local msId = tostring(ms.id or "")
			local goal = if type(ms.goal) == "number"
				then ms.goal
				elseif type(ms.target) == "number" then ms.target
				elseif type(ms.required) == "number" then ms.required
				else totalSpecies
			local progress = if type(ms.progress) == "number" then ms.progress else discoveredCount
			local claimed = ms.claimed == true or claimedMap[msId] == true
			local ready = not claimed
				and (ms.canClaim == true or ms.ready == true or ms.completed == true or progress >= goal)
			if ready then
				return true
			end
		end
	end
	return false
end

local function collectMutationBadges(rawMutations: any): { RowPill }
	local badges: { RowPill } = {}
	if type(rawMutations) ~= "table" then
		return badges
	end
	local found: { [MutationId]: boolean } = {}
	for k, v in rawMutations do
		local idCandidate: any = if type(k) == "string" and v then k elseif type(v) == "string" then v else nil
		if type(idCandidate) == "string" then
			for _, mutId: MutationId in Mutations.RollOrder do
				if mutId == idCandidate then
					found[mutId] = true
					break
				end
			end
		end
	end
	for _, mutId: MutationId in Mutations.RollOrder do
		if found[mutId] then
			local def = Mutations.Get(mutId)
			table.insert(badges, {
				text = def.name,
				color = MUTATION_BADGE_COLORS[mutId] or Theme.Brass,
			})
		end
	end
	return badges
end

local function indexRows(snapshot: Snapshot): ({ Row }, string)
	local rawIndex: any = (snapshot :: any).index
	local entriesMap: any = if type(rawIndex) == "table" then (rawIndex.entries or rawIndex.species) else nil
	local claimedMap: any = if type(rawIndex) == "table" and type(rawIndex.claimed) == "table"
		then rawIndex.claimed
		else {}

	local discoveredCount, totalSpecies = indexProgressCount(snapshot)
	local luckPct = 0
	if type(rawIndex) == "table" then
		if type(rawIndex.luckBonusPct) == "number" then
			luckPct = math.floor(rawIndex.luckBonusPct + 0.5)
		elseif type(rawIndex.luckBonus) == "number" then
			luckPct = if rawIndex.luckBonus <= 2
				then math.floor(rawIndex.luckBonus * 100 + 0.5)
				else math.floor(rawIndex.luckBonus + 0.5)
		elseif type(rawIndex.permanentLuck) == "number" then
			luckPct = if rawIndex.permanentLuck <= 2
				then math.floor(rawIndex.permanentLuck * 100 + 0.5)
				else math.floor(rawIndex.permanentLuck + 0.5)
		end
	end

	local rows: { Row } = {
		{
			title = "Angler's Fish Index",
			quality = `{discoveredCount}/{totalSpecies} DISCOVERED`,
			pills = if luckPct > 0
				then { { text = `+{luckPct}% PERMANENT LUCK`, color = Theme.Good } }
				else { { text = "CATCH NEW SPECIES FOR LUCK", color = Theme.Brass } },
			progress = {
				current = discoveredCount,
				max = totalSpecies,
				label = `{discoveredCount} / {totalSpecies} Species Discovered · +{luckPct}% Permanent Luck`,
				color = if discoveredCount >= totalSpecies then Theme.Gold else Theme.Good,
			},
			color = Theme.Brass,
			subtitle = `Discover all {totalSpecies} species to claim Gold milestones and permanent Luck bonuses!`,
		},
	}

	-- Milestone Reward Cards (read from IndexService snapshot or graceful fallback)
	local rawMilestones: any = if type(rawIndex) == "table" then (rawIndex.milestones or rawIndex.rewards) else nil
	local milestonesList: { any } = {}
	if type(rawMilestones) == "table" and #rawMilestones > 0 then
		milestonesList = rawMilestones
	else
		milestonesList = {
			{ id = "index_3", title = "Novice Collector (3 Species)", goal = 3, reward = "+5% Permanent Luck & Gold" },
			{ id = "index_6", title = "Basin Explorer (6 Species)", goal = 6, reward = "+10% Permanent Luck & Gold" },
			{
				id = "index_9",
				title = "Master Naturalist (9 Species)",
				goal = 9,
				reward = "+15% Permanent Luck & Gold",
			},
			{
				id = "index_12",
				title = "Grand Ichthyologist (12 Species)",
				goal = 12,
				reward = "+25% Permanent Luck & Mythic Bonus",
			},
		}
	end

	for _, ms in milestonesList do
		if type(ms) == "table" then
			local msId = tostring(ms.id or "")
			local goal = if type(ms.goal) == "number"
				then ms.goal
				elseif type(ms.target) == "number" then ms.target
				elseif type(ms.required) == "number" then ms.required
				else totalSpecies
			local progress = if type(ms.progress) == "number" then ms.progress else discoveredCount
			local claimed = ms.claimed == true or claimedMap[msId] == true
			local ready = not claimed
				and (ms.canClaim == true or ms.ready == true or ms.unlocked == true or progress >= goal)
			local rewardText = if type(ms.reward) == "string" and ms.reward ~= ""
				then ms.reward
				elseif type(ms.rewardText) == "string" and ms.rewardText ~= "" then ms.rewardText
				elseif type(ms.description) == "string" and ms.description ~= "" then ms.description
				elseif type(ms.gold) == "number" then `+{Format.Number(ms.gold)} Gold`
				else "Milestone Reward"
			local msTitle = tostring(ms.title or ms.name or ms.label or `Discover {goal} Species`)

			local buttons: { RowButton }? = nil
			if ready and msId ~= "" then
				buttons = {
					{
						text = "★ Claim Reward",
						color = Theme.Good,
						onClick = function()
							request("ClaimIndexReward", function(response: { [string]: any })
								AudioController.Play("QuestComplete")
								AudioController.Play("CoinGain")
								local msg = if type(response.message) == "string" and response.message ~= ""
									then response.message
									elseif type(response.gold) == "number" then `Milestone claimed! +{Format.Number(
										response.gold
									)} Gold!`
									else `Claimed {msTitle}!`
								HUDController.Toast(msg, "good")
							end, msId)
						end,
					},
				}
			end

			table.insert(rows, {
				title = msTitle,
				quality = if claimed
					then "CLAIMED ✓"
					elseif ready then "READY TO CLAIM!"
					else `{math.min(progress, goal)}/{goal}`,
				highlight = if ready then "★ READY!" else nil,
				color = if ready then Theme.Gold elseif claimed then Theme.Good else Theme.Steel,
				subtitle = `Reward: {rewardText}`,
				buttons = buttons,
			})
		end
	end

	-- Every species (discovered = spinning 3D preview + records; undiscovered = dark silhouette)
	local now = workspace:GetServerTimeNow()
	for _, species in Creatures.List do
		local entry: any = if type(entriesMap) == "table" then entriesMap[species.id] else nil
		local discovered = snapshot.discovered[species.id] == true
			or (type(entry) == "table" and entry.discovered ~= false)
		local rarityInfo = Rarities.Get(species.rarity)
		local season = Seasons.Describe(species.id, now)
		local seasonSuffix = if season ~= "" then `\nSeasonal: {season}` else ""

		if discovered then
			local bestWeight = if type(entry) == "table"
				then (entry.bestWeight or entry.heaviest or entry.maxWeight)
				else nil
			local catchCount = if type(entry) == "table" then (entry.count or entry.catches or entry.caught) else nil
			local pills: { RowPill } = { biomePillFor(species.biome) }
			if type(entry) == "table" then
				for _, mutBadge in collectMutationBadges(entry.mutations) do
					table.insert(pills, mutBadge)
				end
			end

			local statsParts: { string } = {}
			if type(bestWeight) == "number" and bestWeight > 0 then
				table.insert(statsParts, `Best: {Format.Weight(bestWeight)}`)
			end
			if type(catchCount) == "number" and catchCount > 0 then
				table.insert(statsParts, `Caught: {catchCount}`)
			end
			if #statsParts == 0 then
				table.insert(statsParts, `Base Weight: {Format.Weight(species.baseWeight)}`)
			end

			table.insert(rows, {
				title = species.name,
				quality = `[{species.rarity}]`,
				pills = pills,
				preview = { kind = "Creature", id = species.id, mutation = "Normal" },
				spinPreview = true,
				color = rarityInfo.color,
				subtitle = `{table.concat(statsParts, " · ")}\n{species.description}{seasonSuffix}`,
			})
		else
			local water = Biomes.Get(species.biome)
			local biomeHint = `Found in {water.place} ({water.name}).`
			table.insert(rows, {
				title = "???",
				quality = `[{species.rarity}]`,
				pills = { biomePillFor(species.biome) },
				silhouette = true,
				color = Color3.fromRGB(96, 110, 130),
				subtitle = `Undiscovered species — {biomeHint}{seasonSuffix}`,
			})
		end
	end

	return rows, `{discoveredCount}/{totalSpecies} species discovered · Complete milestones for permanent Luck!`
end

-- Phase 3.1: the Tide Reset page builds its rows in UI/TidePage.
local tideContext: TidePage.Context = {
	request = request,
	refresh = function()
		refreshPanel()
	end,
	toast = function(text: string, kind: string?)
		HUDController.Toast(text, kind)
	end,
}

local TABS: { [string]: { title: string, build: (Snapshot) -> ({ Row }, string) } } = {
	Backpack = { title = "BACKPACK", build = backpackRows },
	Rods = { title = "RODS", build = rodRows },
	Baits = { title = "BAITS", build = baitRows },
	Pond = { title = "MY POND", build = pondRows },
	Index = { title = "FISH INDEX", build = indexRows },
	Shop = { title = "SHOP", build = shopRows },
	Travel = { title = "TRAVEL", build = travelRows },
	Tide = {
		title = "TIDE RESET",
		build = function(snapshot: Snapshot): ({ Row }, string)
			return TidePage.Rows(snapshot, tideContext)
		end,
	},
	Store = { title = "ROBUX STORE", build = StorePage.Rows }, -- Phase 3.3
}
-- The bottom tray and the 1-6 hotkeys. The Tide page (Phase 3.1) and the Robux Store
-- (Phase 3.3) open from the pill strip inside the panel and from in-panel buttons, so the
-- tray keeps six tiles that fit between the thumbstick and the jump button on phones.
local TAB_ORDER = { "Backpack", "Rods", "Baits", "Pond", "Index", "Shop" }

-- Panel rendering -----------------------------------------------------------------------

refreshPanel = function()
	local snapshot = ClientState.Snapshot
	local tabName = currentTab
	local tab = if tabName then TABS[tabName] else nil
	if not tab or not tabName or not snapshot then
		panel.root.Visible = false
		return
	end
	local rows, footer = tab.build(snapshot)
	local slottedCount = 0
	for _ in snapshot.pond do
		slottedCount += 1
	end
	local discoveredCount, totalSpecies = indexProgressCount(snapshot)
	local count = if tabName == "Backpack"
		then `{backpackCount(snapshot)}/{snapshot.backpackCap}`
		elseif tabName == "Pond" then `{slottedCount}/{snapshot.maxSlots}`
		elseif tabName == "Index" then `{discoveredCount}/{totalSpecies}`
		else nil
	ManagementPanel.Render(panel, tabName, tab.title, rows, footer, count, snapshot.backpackCap)
end

-- "Has this player not used the system yet?", read from server state so the
-- handbook page shows once per player without a new save field: once they act
-- (place a fish, buy bait, pull a rod, discover species) it never auto-opens again.
-- Within a session each page auto-opens at most once.
local function handbookStillNew(tabName: string, snapshot: Snapshot): boolean
	if tabName == "Pond" then
		return next(snapshot.pond) == nil
	elseif tabName == "Baits" then
		for baitId, count in snapshot.baits do
			if count > 0 and Baits.Starter[baitId] == nil then
				return false
			end
		end
		return true
	elseif tabName == "Shop" or tabName == "Rods" then
		local owned = 0
		for _ in snapshot.rods do
			owned += 1
		end
		return owned <= 1 and snapshot.pity.rod == 0
	elseif tabName == "Index" then
		local discovered = 0
		for _, isDiscovered in snapshot.discovered do
			if isDiscovered then
				discovered += 1
			end
		end
		local first = IndexRewards.Milestones[1]
		return first ~= nil and discovered < first.goal
	end
	return false
end

-- Opens the handbook page over the panel (the panel stays open underneath).
local function maybeShowHandbook(tabName: string)
	local page = HANDBOOK_PAGE_FOR_TAB[tabName]
	local snapshot = ClientState.Snapshot
	if not page or not snapshot or handbookShown[page] or not guideModal then
		return
	end
	if not handbookStillNew(tabName, snapshot) then
		return
	end
	handbookShown[page] = true
	guideModal.Open(page)
end

function HUDController.OpenTab(tabName: string)
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	if not TABS[tabName] then
		return
	end
	if guideModal then
		guideModal.Close()
	end
	if settingsModal then
		settingsModal.Close()
	end
	currentTab = tabName
	gui:SetAttribute("ActiveTab", tabName)
	panel.list.CanvasPosition = Vector2.zero
	if tabName == "Baits" then
		fetchMerchantStock()
	elseif tabName == "Store" then
		StorePage.Fetch(ClientState.Snapshot)
	end
	refreshPanel()
	maybeShowHandbook(tabName)
end

function HUDController.ClosePanel()
	currentTab = nil
	gui:SetAttribute("ActiveTab", nil)
	panel.root.Visible = false
	ManagementPanel.Clear(panel)
	if guideModal then
		guideModal.Close()
	end
	if settingsModal then
		settingsModal.Close()
	end
end

function HUDController.OpenGuide(page: number?)
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	HUDController.ClosePanel()
	if guideModal then
		guideModal.Open(page)
	end
end

function HUDController.OpenSettings()
	if player:GetAttribute("FishingState") == "Biting" then
		return
	end
	HUDController.ClosePanel()
	if settingsModal then
		settingsModal.Open()
	end
end

function HUDController.IsPanelOpen(): boolean
	return currentTab ~= nil
end

-- How to start fishing on this device (UserInputService.PreferredInput).
local function castHint(): string
	local input = Kit.PreferredInput()
	if input == "Touch" then
		return "Walk to the water's edge and tap CAST."
	elseif input == "Gamepad" then
		return "Walk to the water's edge and press CAST."
	end
	return "Walk to the water's edge and press E (or click CAST)."
end

-- Runs a one-tap guide / goal action (sidebar buttons, Deckhand Wren).
function HUDController.RunAction(action: GoalTracker.Action)
	if action.kind == "Travel" then
		local target = GoalTracker.ResolveTravelTarget(ClientState.Snapshot, action.target)
		request("Teleport", function(response: { [string]: any })
			HUDController.ClosePanel()
			HUDController.Toast(`Arrived at {tostring(response.name)}.`, "good")
			if Biomes.FromValue(target) ~= nil then
				HUDController.Toast(castHint(), "info")
			end
		end, target)
	else
		HUDController.OpenTab(action.target)
	end
end

-- Status widgets ------------------------------------------------------------------------

local function refreshGold()
	local gold = player:GetAttribute("Gold")
	local rate = player:GetAttribute("GoldPerSec")
	local numericGold = if type(gold) == "number" then gold else 0
	local numericRate = if type(rate) == "number" then rate else 0

	goldLabel.Text = Format.Number(numericGold)
	if type(gold) == "number" then
		if lastGold ~= nil and numericGold > lastGold then
			local delta = numericGold - lastGold
			local now = os.clock()
			if delta > numericRate * 2 and (now - lastCoinSoundAt) >= COIN_SOUND_COOLDOWN then
				lastCoinSoundAt = now
				AudioController.Play("CoinGain")
			end
			if goldScale then
				if goldPopTween then
					goldPopTween:Cancel()
				end
				goldScale.Scale = 1.10
				local tween = TweenService:Create(goldScale, GOLD_POP_TWEEN, { Scale = 1 })
				goldPopTween = tween
				tween:Play()
			end
		end
		lastGold = numericGold
	end

	rateLabel.Text = Format.Rate(numericRate)
	local fillScale = if numericRate > 0 then math.clamp(math.log10(numericRate + 1) / 4, 0.18, 1) else 0
	if rateFillTween then
		rateFillTween:Cancel()
		rateFillTween = nil
	end
	if fillScale > 0 then
		if not rateFill.Visible then
			rateFill.Size = UDim2.fromScale(0, 1)
			rateFill.Visible = true
		end
		local tween = TweenService:Create(rateFill, RATE_FILL_TWEEN, {
			Size = UDim2.fromScale(fillScale, 1),
		})
		rateFillTween = tween
		tween:Play()
	else
		rateFill.Visible = false
		rateFill.Size = UDim2.fromScale(0, 1)
	end
end

local function stopWeatherPulse()
	for _, tween in weatherPulseTweens do
		tween:Cancel()
	end
	table.clear(weatherPulseTweens)
end

local function refreshWeatherTimer()
	local endsAt = Workspace:GetAttribute("WeatherEndsAt")
	if type(endsAt) == "number" then
		local remaining = math.max(0, endsAt - Workspace:GetServerTimeNow())
		weatherTimer.Text = Format.Duration(remaining)
		weatherTimer.Visible = remaining > 0
	else
		weatherTimer.Visible = false
	end
end

-- Forecast chip under the weather banner. Reads the server's own schedule
-- (Workspace attributes WeatherNext + WeatherEndsAt), so it is always truthful;
-- hidden when the server publishes no forecast. Plain wording, no purchase link.
local function refreshWeatherForecast()
	if not weatherForecast then
		return
	end
	local nextId = Workspace:GetAttribute("WeatherNext")
	local endsAt = Workspace:GetAttribute("WeatherEndsAt")
	local nextDef = if type(nextId) == "string" then WeatherConfig.Defs[nextId :: WeatherId] else nil
	local remaining = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 0
	if not nextDef or remaining <= 0 then
		weatherForecast.Visible = false
		return
	end
	local currentId = Workspace:GetAttribute("Weather")
	local currentIsClear = currentId == nil or currentId == "Clear"
	local when = GoalTracker.ApproxDuration(remaining)
	local icon = WEATHER_ICONS[nextDef.id] or ""
	if nextDef.id ~= "Clear" then
		weatherForecast.Text = `{icon} {nextDef.name} in {when}`
	elseif currentIsClear then
		weatherForecast.Text = `{icon} Clear skies for at least {when}`
	else
		weatherForecast.Text = `{icon} Clear skies in {when}`
	end
	weatherForecast.Visible = true
end

local function refreshWeather()
	local id = Workspace:GetAttribute("Weather")
	local def = if type(id) == "string" then WeatherConfig.Defs[id :: WeatherId] else nil
	local weather = def or WeatherConfig.Get("Clear")
	local weatherId: WeatherId = weather.id

	weatherIcon.Text = WEATHER_ICONS[weatherId] or ""
	weatherLabel.Text = "WEATHER: " .. string.upper(weather.name)

	local palette = WEATHER_PALETTES[weatherId] or CLEAR_PALETTE
	weatherInteriorGradient.Color = ColorSequence.new(palette.top, palette.bottom)

	local isAlert = weatherId == "Storm" or weatherId == "Rain"
	-- The note comes from Config/Weather so the banner always matches the real buff.
	local noteText = if weather.hudNote then `({string.upper(weather.hudNote)})` else ""
	weatherNote.Text = noteText
	weatherNote.Visible = noteText ~= ""
	weatherLabel.Position = UDim2.fromOffset(42, if noteText ~= "" then 1 else 10)

	stopWeatherPulse()
	weatherLeftWing.Visible = isAlert
	weatherRightWing.Visible = isAlert
	if isAlert then
		weatherSirenGlow.BackgroundTransparency = 0.15
		local pulseInfo = TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		local glowTween = TweenService:Create(weatherSirenGlow, pulseInfo, { BackgroundTransparency = 0.72 })
		glowTween:Play()
		table.insert(weatherPulseTweens, glowTween)
	end

	refreshWeatherTimer()
	refreshWeatherForecast()
end

local function updateRightStackLayout()
	if not buffPanel or not teleportPanel then
		return
	end
	local nextY = rightStackTopY
	if buffPanel.Visible then
		buffPanel.Position = UDim2.new(1, -rightMargin, 0, nextY)
		nextY += buffPanel.Size.Y.Offset + stackGap
	end
	teleportPanel.Position = UDim2.new(1, -rightMargin, 0, nextY)
end

local function applyClientSettings(settings: ClientSettings.Settings)
	CameraController.SetReducedMotion(settings.reducedMotion)
	FloatingText.SetEnabled(settings.floatingGold)
	SpectacleBanner.SetEnabled(settings.rareBanners)

	local audioAny: any = AudioController
	if type(audioAny.ApplySettings) == "function" then
		audioAny.ApplySettings(settings)
		return
	end

	AudioController.SetMuted(settings.masterVolume <= 0)
	local master = SoundService:FindFirstChild("Master")
	if master and master:IsA("SoundGroup") then
		master.Volume = settings.masterVolume
		local sfx = master:FindFirstChild("SFX")
		if sfx and sfx:IsA("SoundGroup") then
			sfx.Volume = settings.sfxVolume
		end
		local ui = master:FindFirstChild("UI")
		if ui and ui:IsA("SoundGroup") then
			ui.Volume = settings.sfxVolume
		end
		local ambience = master:FindFirstChild("Ambience")
		if ambience and ambience:IsA("SoundGroup") then
			ambience.Volume = settings.ambienceVolume
		end
		local music = master:FindFirstChild("Music")
		if music and music:IsA("SoundGroup") then
			music.Volume = settings.ambienceVolume
		end
	end
end

local function getDailyState(snapshot: Snapshot?): DailyView?
	if not snapshot then
		return nil
	end
	local raw = (snapshot :: any).daily
	if type(raw) == "table" then
		return raw :: DailyView
	end
	return nil
end

local function stopDailyPulse()
	if dailyPulseTween then
		dailyPulseTween:Cancel()
		dailyPulseTween = nil
	end
end

-- Seconds until the next claim opens, counted down from the snapshot (0 = open now).
local function dailySecondsLeft(daily: DailyView?): number
	if not daily or daily.canClaim == true then
		return 0
	end
	local nextIn = daily.nextIn
	return if type(nextIn) == "number" then ClientState.Remaining(nextIn) else 0
end

-- "5h 12m", "42m", "<1m": the daily pill only has room for minutes.
local function shortCountdown(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	if s >= 3600 then
		return `{s // 3600}h {(s % 3600) // 60}m`
	elseif s >= 60 then
		return `{s // 60}m`
	end
	return "<1m"
end

local dailyTickerStarted = false

local function refreshDailyButton(snapshot: Snapshot?)
	if not dailyButton then
		return
	end
	-- Keep the countdown moving between StateSyncs (and flip to CLAIM at UTC midnight).
	if not dailyTickerStarted then
		dailyTickerStarted = true
		task.spawn(function()
			while true do
				task.wait(20)
				refreshDailyButton(ClientState.Snapshot)
			end
		end)
	end

	local daily = getDailyState(snapshot)
	local secondsLeft = dailySecondsLeft(daily)
	-- The server re-checks the UTC day on claim, so a finished countdown is claimable.
	local canClaim = daily ~= nil and (daily.canClaim == true or secondsLeft <= 0)
	local streak = if daily and type(daily.streak) == "number"
		then daily.streak
		elseif daily and type(daily.day) == "number" then daily.day
		else 0
	local nextDay = if daily and type(daily.nextDay) == "number" then daily.nextDay else streak + 1

	if canClaim then
		dailyGradient.Color = ColorSequence.new(Color3.fromRGB(255, 214, 86), Color3.fromRGB(194, 120, 26))
		dailyStroke.Color = Color3.fromRGB(255, 244, 174)
		dailyLabel.Text = `★ CLAIM DAY {nextDay}`
		dailyLabel.TextColor3 = Color3.new(1, 1, 1)
		dailyGlow.Visible = true
		if not dailyPulseTween then
			dailyGlow.BackgroundTransparency = 0.25
			local pulse = TweenService:Create(
				dailyGlow,
				TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = 0.78 }
			)
			dailyPulseTween = pulse
			pulse:Play()
		end
	else
		stopDailyPulse()
		dailyGlow.Visible = false
		dailyGradient.Color = ColorSequence.new(Color3.fromRGB(66, 82, 104), Color3.fromRGB(28, 38, 54))
		dailyStroke.Color = Theme.Brass
		dailyLabel.Text = if daily ~= nil and streak > 0
			then `DAY {streak} ✓ · {shortCountdown(secondsLeft)}`
			elseif daily ~= nil then `DAILY · {shortCountdown(secondsLeft)}`
			else "DAILY"
		dailyLabel.TextColor3 = Color3.fromRGB(238, 232, 212)
	end
end

local function spawnUiConfetti(anchor: GuiObject, count: number)
	local colors = {
		Theme.Gold,
		Theme.Brass,
		Theme.Good,
		Color3.fromRGB(92, 224, 244),
		Color3.fromRGB(255, 138, 168),
	}
	for i = 1, count do
		local w = rng:NextInteger(5, 8)
		local h = rng:NextInteger(6, 11)
		local fleck = Kit.Frame({
			Name = "DailyConfetti",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = colors[(i - 1) % #colors + 1],
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			Rotation = rng:NextNumber(-70, 70),
			ZIndex = 40,
			Active = false,
			Parent = anchor,
		})
		Kit.Corner(fleck, 2)
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(46, 108)
		local dx = math.cos(angle) * dist
		local dy = math.sin(angle) * dist + rng:NextNumber(14, 42)
		local duration = rng:NextNumber(0.55, 0.95)
		TweenService:Create(fleck, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, math.round(dx), 0.5, math.round(dy)),
			Rotation = fleck.Rotation + rng:NextNumber(-220, 220),
			BackgroundTransparency = 1,
		}):Play()
		Debris:AddItem(fleck, duration)
	end
end

local function claimDailyReward()
	if claimingDaily then
		return
	end
	local snapshot = ClientState.Snapshot
	local daily = getDailyState(snapshot)
	local secondsLeft = dailySecondsLeft(daily)
	if daily and not daily.canClaim and secondsLeft > 0 then
		-- Show exactly what the next claim pays (the server's own preview).
		local preview = daily.rewardPreview
		local nextReward = if type(preview) == "table" then preview[1] else nil
		local what = if nextReward
			then `Day {nextReward.day}{if nextReward.title then " " .. nextReward.title else ""}: {nextReward.label}`
			else "Your next reward"
		HUDController.Toast(`{what} in {Format.Duration(secondsLeft)}. Missed days never reset your ladder.`, "info")
		return
	end

	claimingDaily = true
	task.spawn(function()
		local response = Net.Invoke("ClaimDailyReward")
		claimingDaily = false
		if not response.ok then
			HUDController.Toast(tostring(response.error or "Daily reward isn't ready right now."), "info")
			return
		end

		AudioController.Play("CoinGain")
		AudioController.Play("QuestComplete")
		spawnUiConfetti(dailyButton, 18)

		local streakNum = if type(response.streak) == "number"
			then response.streak
			elseif type(response.day) == "number" then response.day
			else nil
		local goldAwarded = if type(response.gold) == "number" then response.gold else nil
		local customMsg = if type(response.message) == "string" and response.message ~= ""
			then response.message
			else nil

		local weekNote = ""
		if type(response.week) == "number" and response.week > 1 and response.weekDay == 1 then
			local bonus = if type(response.weekScale) == "number"
				then ` (+{math.round((response.weekScale - 1) * 100)}% Gold)`
				else ""
			weekNote = ` Week {response.week} begins{bonus}!`
		end

		local toastText: string
		if customMsg then
			toastText = customMsg
		elseif goldAwarded and streakNum then
			toastText = `Day {streakNum} claimed! +{Format.Number(goldAwarded)} Gold!{weekNote}`
		elseif goldAwarded then
			toastText = `Daily Reward claimed! +{Format.Number(goldAwarded)} Gold!`
		elseif streakNum then
			toastText = `Day {streakNum} Daily Reward claimed!`
		else
			toastText = "Daily Reward claimed!"
		end
		HUDController.Toast(toastText, "good")

		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			Effects.Burst(hrp.Position + Vector3.new(0, 2, 0), Theme.Gold, 1.8)
			FloatingText.Spawn(
				hrp.Position + Vector3.new(0, 3.5, 0),
				if goldAwarded then `+{Format.Number(goldAwarded)}g DAILY!` else "★ DAILY CLAIMED!",
				Theme.Gold,
				1.15
			)
		end
	end)
end

local function getCurrentWaterBiome(): Types.Biome?
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return nil
	end
	local map = Workspace:FindFirstChild("Map")
	local zones = if map then map:FindFirstChild("FishingZones") else nil
	if not zones then
		return nil
	end
	local pos = hrp.Position
	local pad = Vector3.new(ZONE_PADDING, ZONE_PADDING, ZONE_PADDING)
	for _, zone in zones:GetChildren() do
		if zone:IsA("BasePart") then
			local localPos = zone.CFrame:PointToObjectSpace(pos)
			local half = zone.Size / 2 + pad
			if math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z then
				local biome: Types.Biome? = Biomes.FromValue(zone:GetAttribute("Biome"))
				if biome then
					return biome
				end
			end
		end
	end
	return nil
end

local function refreshCastSubLabel()
	if not castSubLabel then
		return
	end
	local snapshot = ClientState.Snapshot
	if not snapshot then
		return
	end
	local rod = Rods.Get(snapshot.equippedRod)
	local bait = Baits.Get(snapshot.equippedBait)
	local baitCount = snapshot.baits[snapshot.equippedBait] or 0
	local zoneBiome: Types.Biome? = getCurrentWaterBiome()

	if zoneBiome ~= nil and bait ~= nil and baitCount > 0 and not Baits.IsCompatible(bait.id, zoneBiome) then
		local baitBiome: Types.Biome? = bait.biome
		local allowedBiome = if baitBiome then Biomes.Get(baitBiome).name else "matching water"
		castSubLabel.Text = `! {bait.name} is {allowedBiome}-only`
		castSubLabel.TextColor3 = Color3.fromRGB(255, 206, 78)
		if castSubStroke then
			castSubStroke.Color = Color3.fromRGB(235, 162, 42)
		end
	else
		castSubLabel.Text =
			`[{if rod then rod.name else "No Rod"} · {if bait then bait.name else "No Bait"} x{baitCount}]`
		castSubLabel.TextColor3 = Color3.fromRGB(238, 242, 248)
		if castSubStroke then
			castSubStroke.Color = Color3.fromRGB(78, 92, 112)
		end
	end
end

local function refreshBuffs()
	local parts: { string } = {}
	local snapshot = ClientState.Snapshot
	if snapshot then
		local luck = ClientState.Remaining(snapshot.luckBuffRemaining)
		if luck > 0 then
			table.insert(
				parts,
				`+{math.floor(PondConfig.Blessing.LuckBonus * 100 + 0.5)}% LUCK {Format.Duration(luck)}`
			)
		end
		local starfall = ClientState.Remaining(snapshot.starfallRemaining)
		if starfall > 0 then
			table.insert(parts, `STARFALL x2 {Format.Duration(starfall)}`)
		end
	end
	local friendBonus = player:GetAttribute("FriendBonusPct")
	if type(friendBonus) == "number" and friendBonus > 0 then
		table.insert(parts, `+{math.floor(friendBonus + 0.5)}% SOCIAL`)
	end
	buffLabel.Text = table.concat(parts, "\n")
	local visible = #parts > 0
	buffPanel.Visible = visible
	if visible then
		buffPanel.Size = UDim2.fromOffset(rightWidth, #parts * 18 + 10)
	end
	updateRightStackLayout()
end

local function refreshFromState(snapshot: Snapshot)
	ClientSettings.ApplyServer((snapshot :: any).settings)
	refreshCastSubLabel()

	local bpCount = backpackCount(snapshot)
	local bpRatio = if snapshot.backpackCap > 0 then bpCount / snapshot.backpackCap else 0
	menuLabels.Backpack.Text = `{bpCount}/{snapshot.backpackCap}`
	menuLabels.Backpack.BackgroundColor3 = if bpRatio >= 0.95
		then Theme.Danger
		elseif bpRatio >= 0.75 then Theme.Gold
		else Color3.fromRGB(48, 66, 92)

	local slotted = 0
	for _ in snapshot.pond do
		slotted += 1
	end
	menuLabels.Pond.Text = `{slotted}/{snapshot.maxSlots}`
	menuLabels.Pond.BackgroundColor3 = if snapshot.maxSlots > 0 and slotted >= snapshot.maxSlots
		then Theme.Good
		else Color3.fromRGB(48, 66, 92)

	if menuLabels.Index then
		local discoveredCount, totalSpecies = indexProgressCount(snapshot)
		menuLabels.Index.Text = `{discoveredCount}/{totalSpecies}`
		menuLabels.Index.BackgroundColor3 = if discoveredCount >= totalSpecies or hasReadyIndexMilestone(snapshot)
			then Theme.Good
			else Color3.fromRGB(42, 108, 178)
	end

	refreshDailyButton(snapshot)
	refreshBuffs()
	if currentTab then
		refreshPanel()
	end
end

-- Construction --------------------------------------------------------------------------

local function build()
	gui = Kit.ScreenGui("HUD", 10)
	Kit.AutoScale(gui)
	local compact = Kit.IsCompact()
	rightMargin = if compact then 12 else 20
	local topMargin = if compact then 10 else 16
	rightWidth = if compact then 204 else 226
	stackGap = if compact then 8 else 10

	-- Top right: brass-framed gold card + utility row + active buffs + teleport stack (unified rightWidth).
	local goldPanel = Kit.Panel({
		Name = "GoldPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, topMargin),
		Size = UDim2.fromOffset(rightWidth, 68),
		Parent = gui,
	})
	Kit.Gradient(goldPanel, Color3.fromRGB(146, 102, 42), Color3.fromRGB(48, 34, 24))
	Kit.Trim(goldPanel, Theme.Brass)
	Kit.Gloss(goldPanel)

	local wallet = Kit.Frame({
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 1, -12),
		Parent = goldPanel,
	})
	local goldTag = Kit.Label({
		Text = "GOLD",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.fromRGB(255, 226, 132),
		TextSize = 13,
		Size = UDim2.fromOffset(60, 28),
		Parent = wallet,
	})
	Kit.TextStroke(goldTag, Theme.PanelDark, 1.4)

	goldLabel = Kit.Label({
		Text = "0",
		Font = Kit.FontHeavy,
		TextColor3 = Theme.Gold,
		TextSize = 27,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0, 15),
		Size = UDim2.new(1, -48, 0, 30),
		Parent = wallet,
	})
	Kit.TextStroke(goldLabel, Color3.fromRGB(46, 26, 8), 1.8)
	goldScale = Instance.new("UIScale")
	goldScale.Scale = 1
	goldScale.Parent = goldLabel

	local rateBar = Kit.Frame({
		Name = "RateBar",
		BackgroundColor3 = Theme.PanelDark,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 20),
		ClipsDescendants = true,
		Parent = wallet,
	})
	Kit.Corner(rateBar, 5)
	Kit.Stroke(rateBar, Color3.fromRGB(84, 72, 48), 1.5)

	rateFill = Kit.Frame({
		Name = "RateFill",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.22,
		Size = UDim2.fromScale(0, 1),
		Visible = false,
		ZIndex = 2,
		Parent = rateBar,
	})
	Kit.Corner(rateFill, 4)
	local rateGradient = Instance.new("UIGradient")
	rateGradient.Rotation = 0
	rateGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 168, 196)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(42, 198, 132)),
	})
	rateGradient.Parent = rateFill
	Kit.Frame({
		Name = "FillSheen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
		Size = UDim2.fromScale(1, 0.45),
		Active = false,
		ZIndex = 3,
		Parent = rateFill,
	})
	Kit.Frame({
		Name = "LeadingGlow",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Color3.fromRGB(255, 250, 206),
		BackgroundTransparency = 0.25,
		Active = false,
		ZIndex = 3,
		Parent = rateFill,
	})

	rateLabel = Kit.Label({
		Text = "+0.0/s",
		Font = Kit.Font,
		TextColor3 = Color3.fromRGB(248, 240, 210),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -12, 1, 0),
		ZIndex = 4,
		Parent = rateBar,
	})
	Kit.TextStroke(rateLabel, Theme.PanelDark, 1.4)

	-- Compact top-right 2-pill utility row directly under GoldPanel: Daily Streak + Guide (?).
	local utilityHeight = if compact then Kit.Compact.ButtonHeight else 32
	local iconPillWidth = if compact then 44 else 38
	local utilityGap = 8
	local utilityY = topMargin + 68 + stackGap
	local utilityRow = Kit.Frame({
		Name = "UtilityRow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, utilityY),
		Size = UDim2.fromOffset(rightWidth, utilityHeight),
		Parent = gui,
	})
	rightStackTopY = utilityY + utilityHeight + stackGap

	local dailyHolder = Kit.Frame({
		Name = "DailyHolder",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -(iconPillWidth + utilityGap), 1, 0),
		Parent = utilityRow,
	})
	dailyGlow = Kit.Frame({
		Name = "DailyGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 8, 1, 8),
		BackgroundColor3 = Theme.Gold,
		BackgroundTransparency = 0.4,
		Visible = false,
		ZIndex = 1,
		Active = false,
		Parent = dailyHolder,
	})
	Kit.Corner(dailyGlow, 10)

	dailyButton = Kit.Button({
		Name = "DailyRewardButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = dailyHolder,
	})
	Kit.Corner(dailyButton, 8)
	dailyGradient = Kit.Gradient(dailyButton, Color3.fromRGB(66, 82, 104), Color3.fromRGB(28, 38, 54))
	dailyStroke = Kit.Stroke(dailyButton, Theme.Brass, 1.8)
	Kit.Gloss(dailyButton)
	Kit.HoverScale(dailyButton, 1.04)
	dailyLabel = Kit.Label({
		Name = "Label",
		Text = "DAILY",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		ZIndex = dailyButton.ZIndex + 1,
		Parent = dailyButton,
	})
	Kit.TextStroke(dailyLabel, Theme.PanelDark, 1.3)
	dailyButton.Activated:Connect(claimDailyReward)

	local guideButton = Kit.Button({
		Name = "GuideButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, iconPillWidth, 1, 0),
		ZIndex = 2,
		Parent = utilityRow,
	})
	Kit.Corner(guideButton, 8)
	Kit.Gradient(guideButton, Color3.fromRGB(62, 140, 206), Color3.fromRGB(26, 62, 108))
	Kit.Stroke(guideButton, Color3.fromRGB(146, 208, 255), 1.8)
	Kit.Gloss(guideButton)
	Kit.HoverScale(guideButton, 1.05)
	local guideLabel = Kit.Label({
		Name = "Label",
		Text = "?",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = if compact then 19 else 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = guideButton.ZIndex + 1,
		Parent = guideButton,
	})
	Kit.TextStroke(guideLabel, Theme.PanelDark, 1.4)
	guideButton.Activated:Connect(function()
		if guideModal and guideModal.IsOpen() then
			guideModal.Close()
		else
			HUDController.OpenGuide()
		end
	end)

	-- Active buffs pill beneath the Gold/Utility stack (riveted steel styling)
	buffPanel = Kit.Frame({
		Name = "BuffPill",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, rightStackTopY),
		Size = UDim2.fromOffset(rightWidth, 28),
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(buffPanel, 8)
	Kit.Gradient(buffPanel, Color3.fromRGB(64, 80, 102), Theme.PanelDark)
	Kit.Stroke(buffPanel, Color3.fromRGB(118, 138, 162), 2)
	Kit.Gloss(buffPanel)
	buffLabel = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(112, 236, 168),
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 2),
		Size = UDim2.new(1, -16, 1, -4),
		Parent = buffPanel,
	})
	Kit.TextStroke(buffLabel, Theme.PanelDark, 1.2)

	-- Right-side TELEPORT Quick-Bar anchored below the Gold/Utility/Buff stack.
	teleportPanel = Kit.Panel({
		Name = "TeleportPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -rightMargin, 0, rightStackTopY),
		Size = UDim2.fromOffset(rightWidth, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Kit.Corner(teleportPanel, 10)
	Kit.Gradient(teleportPanel, Color3.fromRGB(52, 66, 86), Theme.PanelDark)
	Kit.Trim(teleportPanel, Color3.fromRGB(116, 132, 152))

	local teleportContent = Kit.Frame({
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = teleportPanel,
	})
	Kit.Padding(teleportContent, 10, 10)
	Kit.List(teleportContent, Enum.FillDirection.Vertical, 8)

	local teleportExpanded = not compact
	local teleportHeaderLabel: TextLabel
	local teleportButtons: Frame

	if compact then
		local headerBtn = Kit.Button({
			Name = "Header",
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, 0, 0, 28),
			LayoutOrder = 1,
			Parent = teleportContent,
		})
		Kit.Corner(headerBtn, 6)
		Kit.Gradient(headerBtn, Color3.fromRGB(98, 114, 136), Color3.fromRGB(48, 58, 74))
		Kit.Stroke(headerBtn, Color3.fromRGB(132, 148, 170), 1.5)
		Kit.Gloss(headerBtn)
		Kit.HoverScale(headerBtn, 1.03)
		teleportHeaderLabel = Kit.Label({
			Name = "Label",
			Text = "TELEPORT +",
			Font = Kit.FontHeavy,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = headerBtn.ZIndex + 1,
			Parent = headerBtn,
		})
		Kit.TextStroke(teleportHeaderLabel, Theme.PanelDark, 1.3)
		headerBtn.Activated:Connect(function()
			teleportExpanded = not teleportExpanded
			teleportButtons.Visible = teleportExpanded
			teleportHeaderLabel.Text = if teleportExpanded then "TELEPORT -" else "TELEPORT +"
		end)
	else
		local headerStrip = Kit.Frame({
			Name = "Header",
			Size = UDim2.new(1, 0, 0, 26),
			LayoutOrder = 1,
			Parent = teleportContent,
		})
		Kit.Corner(headerStrip, 6)
		Kit.Gradient(headerStrip, Color3.fromRGB(98, 114, 136), Color3.fromRGB(48, 58, 74))
		Kit.Stroke(headerStrip, Color3.fromRGB(132, 148, 170), 1.5)
		Kit.Gloss(headerStrip)
		teleportHeaderLabel = Kit.Label({
			Name = "Label",
			Text = "TELEPORT",
			Font = Kit.FontHeavy,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = headerStrip.ZIndex + 1,
			Parent = headerStrip,
		})
		Kit.TextStroke(teleportHeaderLabel, Theme.PanelDark, 1.3)
	end

	teleportButtons = Kit.Frame({
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = teleportExpanded,
		LayoutOrder = 2,
		Parent = teleportContent,
	})
	Kit.List(teleportButtons, Enum.FillDirection.Vertical, 8)

	local quickDestinations = {
		{ name = "MyPond", label = "My Pond", kind = "MyPond", color = Color3.fromRGB(217, 155, 46) },
		{ name = "Hub", label = "Player Hub", kind = "Hub", color = Color3.fromRGB(184, 120, 58) },
		{ name = "Freshwater", label = "Freshwater", kind = "Freshwater", color = Color3.fromRGB(46, 150, 230) },
		{ name = "Saltwater", label = "The Abyss", kind = "Saltwater", color = Color3.fromRGB(90, 70, 200) },
		-- Opened by a Tide Reset; until then the server refuses the trip and travelTo
		-- toasts its message (nothing about the gate is decided here).
		{ name = "Thermal", label = "Hot Springs", kind = "Thermal", color = Biomes.Get("Thermal").color },
	}
	local teleportBtnHeight = if compact then 42 else 32
	for index, dest in quickDestinations do
		local btn = Kit.Button({
			Name = dest.name .. "TeleportButton",
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, 0, 0, teleportBtnHeight),
			LayoutOrder = index,
			Parent = teleportButtons,
		})
		Kit.Corner(btn, 7)
		Kit.Gradient(btn, dest.color, dest.color:Lerp(Theme.PanelDark, 0.45))
		Kit.Stroke(btn, dest.color:Lerp(Color3.new(1, 1, 1), 0.35), 1.5)
		Kit.Gloss(btn)
		Kit.HoverScale(btn, 1.04)

		local lbl = Kit.Label({
			Name = "Label",
			Text = dest.label,
			Font = Kit.FontHeavy,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			ZIndex = btn.ZIndex + 1,
			Parent = btn,
		})
		Kit.TextStroke(lbl, Theme.PanelDark, 1.3)

		local destKind = dest.kind
		btn.Activated:Connect(function()
			travelTo(destKind)
		end)
	end

	-- Top centre: riveted steel weather banner with flanking warning & siren wings.
	local centerWidth = if compact then 224 else 300
	local wingWidth = if compact then 34 else 46
	local weatherHolder = Kit.Frame({
		Name = "WeatherHolder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, topMargin),
		Size = UDim2.fromOffset(centerWidth + wingWidth * 2 + 12, 58),
		Parent = gui,
	})

	weatherLeftWing = Kit.Frame({
		Name = "WarningWing",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(wingWidth, 34),
		Visible = false,
		Parent = weatherHolder,
	})
	Kit.Corner(weatherLeftWing, 7)
	Kit.Gradient(weatherLeftWing, Color3.fromRGB(112, 86, 36), Color3.fromRGB(48, 36, 18))
	Kit.Stroke(weatherLeftWing, Theme.Brass, 2)
	local warnIcon = Kit.Label({
		Text = "⚠",
		Font = Kit.FontHeavy,
		TextSize = if compact then 16 else 20,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = weatherLeftWing,
	})
	Kit.TextStroke(warnIcon, Theme.PanelDark, 2)

	weatherRightWing = Kit.Frame({
		Name = "SirenWing",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(wingWidth, 34),
		Visible = false,
		Parent = weatherHolder,
	})
	Kit.Corner(weatherRightWing, 7)
	Kit.Gradient(weatherRightWing, Color3.fromRGB(142, 40, 36), Color3.fromRGB(64, 18, 18))
	Kit.Stroke(weatherRightWing, Color3.fromRGB(232, 88, 76), 2)
	weatherSirenGlow = Kit.Frame({
		Name = "SirenGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.fromRGB(255, 68, 56),
		BackgroundTransparency = 0.2,
		Parent = weatherRightWing,
	})
	Kit.Corner(weatherSirenGlow, 11)
	local sirenIcon = Kit.Label({
		Text = "🚨",
		Font = Kit.FontHeavy,
		TextSize = if compact then 15 else 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		Parent = weatherRightWing,
	})
	Kit.TextStroke(sirenIcon, Theme.PanelDark, 1.5)

	local weatherPanel = Kit.Panel({
		Name = "WeatherPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(centerWidth, 56),
		Parent = weatherHolder,
	})
	Kit.Gradient(weatherPanel, Color3.fromRGB(98, 114, 134), Color3.fromRGB(46, 56, 72))
	Kit.Trim(weatherPanel, Color3.fromRGB(128, 144, 166))

	local weatherInterior = Kit.Frame({
		Name = "Interior",
		Position = UDim2.fromOffset(6, 5),
		Size = UDim2.new(1, -12, 1, -10),
		Parent = weatherPanel,
	})
	Kit.Corner(weatherInterior, 6)
	weatherInteriorGradient = Kit.Gradient(weatherInterior, CLEAR_PALETTE.top, CLEAR_PALETTE.bottom)
	Kit.Stroke(weatherInterior, Theme.PanelDark, 1.5)

	weatherIcon = Kit.Label({
		Text = "",
		TextSize = 27,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(40, 42),
		Parent = weatherInterior,
	})
	weatherLabel = Kit.Label({
		Text = "WEATHER: CLEAR",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = if compact then 13 else 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(42, 10),
		Size = UDim2.new(1, -92, 0, 22),
		Parent = weatherInterior,
	})
	Kit.TextStroke(weatherLabel, Theme.PanelDark, 1.6)

	weatherNote = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = if compact then 10 else 11,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(42, 23),
		Size = UDim2.new(1, -92, 0, 17),
		Parent = weatherInterior,
	})
	Kit.TextStroke(weatherNote, Theme.PanelDark, 1.2)

	weatherTimer = Kit.Label({
		Text = "",
		Font = Kit.FontHeavy,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(232, 240, 250),
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(42, 20),
		Visible = false,
		Parent = weatherInterior,
	})
	Kit.Corner(weatherTimer, 5)
	Kit.Stroke(weatherTimer, Color3.fromRGB(96, 114, 138), 1)

	-- Forecast chip ("Storm in ~4 min") just under the weather banner.
	weatherForecast = Kit.Label({
		Name = "WeatherForecast",
		Text = "",
		Font = Kit.Font,
		TextSize = if compact then 12 else 13,
		TextColor3 = Color3.fromRGB(232, 240, 250),
		BackgroundColor3 = Theme.PanelDark,
		BackgroundTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, topMargin + 60),
		Size = UDim2.fromOffset(centerWidth - 24, 22),
		Visible = false,
		Parent = gui,
	})
	Kit.Corner(weatherForecast, 6)
	Kit.Stroke(weatherForecast, Color3.fromRGB(96, 114, 138), 1)

	toastHolder = Kit.Frame({
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 146),
		Size = UDim2.fromOffset(420, 300),
		Parent = gui,
	})
	local toastLayout = Kit.List(toastHolder, Enum.FillDirection.Vertical, 6)
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

	-- Bottom left: Focus [E] CAST CTA.
	-- On touch screens the bottom-left corner belongs to the thumbstick, so the cast
	-- button moves to the right, above the jump button, where the thumb already is.
	castButton = Kit.Button({
		Name = "CastButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = if compact then Vector2.new(1, 1) else Vector2.new(0, 1),
		Position = if compact
			then UDim2.new(1, -rightMargin, 1, -Kit.Compact.JumpClearance)
			else UDim2.new(0, 20, 1, -50),
		Size = if compact then UDim2.fromOffset(172, 52) else UDim2.fromOffset(244, 68),
		Parent = gui,
	})
	Kit.Corner(castButton, 11)
	local finish = Kit.Gradient(castButton, Color3.fromRGB(96, 232, 92), Color3.fromRGB(22, 146, 56))
	Kit.Trim(castButton, Theme.Gold)
	Kit.Gloss(castButton)
	Kit.HoverScale(castButton, 1.04)

	-- Braided gold rope accents along top & bottom rims + inner emerald highlight rim
	for _, isTop in { true, false } do
		local ropeBar = Kit.Frame({
			Name = if isTop then "TopGoldBraid" else "BottomGoldBraid",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, if isTop then 0 else 1),
			Size = UDim2.new(1, -28, 0, 5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Active = false,
			ZIndex = castButton.ZIndex + 1,
			Parent = castButton,
		})
		Kit.Corner(ropeBar, 3)
		Kit.Gradient(ropeBar, Color3.fromRGB(255, 236, 138), Color3.fromRGB(186, 124, 28))
		Kit.Stroke(ropeBar, Color3.fromRGB(64, 38, 12), 1)
	end

	local castInnerRim = Kit.Frame({
		Name = "InnerHighlight",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Active = false,
		ZIndex = castButton.ZIndex + 1,
		Parent = castButton,
	})
	Kit.Corner(castInnerRim, 8)
	local castInnerStroke = Kit.Stroke(castInnerRim, Color3.fromRGB(174, 255, 186), 1.5)
	castInnerStroke.Transparency = 0.22

	if not compact then
		local focusLabel = Kit.Label({
			Name = "FocusLabel",
			Text = "Focus",
			Font = Kit.FontHeavy,
			TextColor3 = Theme.Text,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -6),
			Size = UDim2.new(1, 0, 0, 20),
			Active = false,
			Parent = castButton,
		})
		Kit.TextStroke(focusLabel, Theme.PanelDark, 1.5)
	end

	local castTitle = Kit.Label({
		Name = "Title",
		Text = if compact then "CAST" else "[E] CAST",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = if compact then 27 else 36,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = castButton.ZIndex + 2,
		Parent = castButton,
	})
	Kit.TextStroke(castTitle, Color3.fromRGB(12, 42, 18), 2.2)

	castSubLabel = Kit.Label({
		Text = "",
		Font = Kit.Font,
		TextColor3 = Color3.fromRGB(238, 242, 248),
		TextSize = 13,
		Position = UDim2.new(0, 2, 1, 6),
		BackgroundTransparency = 0.08,
		BackgroundColor3 = Theme.PanelDark,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -4, 0, 24),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Parent = castButton,
	})
	castSubLabel.TextStrokeTransparency = 1
	Kit.Corner(castSubLabel, 6)
	castSubStroke = Kit.Stroke(castSubLabel, Color3.fromRGB(78, 92, 112), 1.5)

	local function refreshCast()
		local state = player:GetAttribute("FishingState")
		if state == "Waiting" then
			castButton.Interactable = true
			finish.Enabled = true
			finish.Color = ColorSequence.new(Color3.fromRGB(242, 159, 56), Color3.fromRGB(184, 90, 24))
			castInnerStroke.Color = Color3.fromRGB(255, 212, 148)
			castInnerStroke.Transparency = 0.22
			castButton.BackgroundColor3 = Color3.new(1, 1, 1)
			castTitle.Text = if compact then "CANCEL" else "[E] CANCEL"
		elseif state == "Biting" then
			castButton.Interactable = false
			finish.Enabled = false
			castInnerStroke.Color = Color3.fromRGB(168, 182, 198)
			castInnerStroke.Transparency = 0.52
			castButton.BackgroundColor3 = Theme.PanelLight
			castTitle.Text = "REELING"
		else
			castButton.Interactable = true
			finish.Enabled = true
			finish.Color = ColorSequence.new(Color3.fromRGB(96, 232, 92), Color3.fromRGB(22, 146, 56))
			castInnerStroke.Color = Color3.fromRGB(174, 255, 186)
			castInnerStroke.Transparency = 0.22
			castButton.BackgroundColor3 = Color3.new(1, 1, 1)
			castTitle.Text = if compact then "CAST" else "[E] CAST"
		end
	end
	refreshCast()
	player:GetAttributeChangedSignal("FishingState"):Connect(refreshCast)
	castButton.Activated:Connect(function()
		local callback = HUDController.OnCastPressed
		if callback and not currentTab then
			callback()
		end
	end)

	-- Bottom centre: riveted navy-steel Navigation Tray with 6 illustrated tiles.
	local menuButtonWidth = if compact then 52 else 74
	local menuGap = if compact then 5 else 8
	local menuPadX = if compact then 8 else 12
	local menuPadY = if compact then 6 else 9
	local menuWidth = #TAB_ORDER * menuButtonWidth + (#TAB_ORDER - 1) * menuGap + menuPadX * 2
	local menu = Kit.Panel({
		Name = "Menu",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if compact then -12 else -18),
		-- Narrower buttons in compact mode so all 6 tiles fit cleanly between thumbstick and jump button.
		Size = UDim2.fromOffset(menuWidth, if compact then 68 else 92),
		Parent = gui,
	})
	Kit.Corner(menu, 12)
	Kit.Gradient(menu, Color3.fromRGB(48, 60, 78), Theme.PanelDark)
	Kit.Trim(menu, Color3.fromRGB(114, 130, 152))

	local trayButtons = Kit.Frame({
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = menu,
	})
	Kit.Padding(trayButtons, menuPadX, menuPadY)
	Kit.List(trayButtons, Enum.FillDirection.Horizontal, menuGap)

	local tileTopColors = {
		Color3.fromRGB(168, 112, 70), -- Backpack (warm leather)
		Color3.fromRGB(64, 136, 186), -- Rods (ocean blue)
		Color3.fromRGB(186, 116, 62), -- Baits (amber earth)
		Color3.fromRGB(66, 162, 92), -- My Pond (lush green)
		Color3.fromRGB(58, 132, 156), -- Index (nautical logbook teal)
		Color3.fromRGB(172, 96, 66), -- Shop (market stall)
	}
	local dockTitles: { [string]: string } = {
		Backpack = "BACKPACK",
		Rods = "RODS",
		Baits = "BAITS",
		Pond = "MY POND",
		Index = "INDEX",
		Shop = "SHOP",
	}
	for index, tabName in TAB_ORDER do
		local button = Kit.Button({
			Name = tabName .. "Button", -- stable names so playtests can click by path
			Text = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(0, menuButtonWidth, 1, 0),
			LayoutOrder = index,
			Parent = trayButtons,
		})
		Kit.Corner(button, 10)
		local color = tileTopColors[index]
		Kit.Gradient(button, color, color:Lerp(Theme.PanelDark, 0.72))
		local baseRim = color:Lerp(Color3.new(1, 1, 1), 0.32)
		local rim = Kit.Stroke(button, baseRim, 1.5)
		Kit.Gloss(button)
		Kit.HoverScale(button, 1.05)

		gui:GetAttributeChangedSignal("ActiveTab"):Connect(function()
			local active = gui:GetAttribute("ActiveTab") == tabName
			rim.Color = if active then Theme.Gold else baseRim
			rim.Thickness = if active then 3 else 1.5
		end)

		local art = Kit.Frame({
			Name = "Art",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 2),
			Size = UDim2.fromOffset(if compact then 34 else 50, if compact then 34 else 50),
			Parent = button,
		})
		DockArt.Draw(art, tabName)

		local tileLabel = Kit.Label({
			Text = dockTitles[tabName] or TABS[tabName].title,
			Font = Kit.FontHeavy,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = if compact then 9 else 11,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -1),
			Size = UDim2.new(1, 0, 0, if compact then 16 else 20),
			Parent = button,
		})
		Kit.TextStroke(tileLabel, Theme.PanelDark, 1.2)

		if tabName == "Backpack" or tabName == "Pond" or tabName == "Index" then
			local badge = Kit.Label({
				Text = "…",
				TextSize = if compact then 9 else 11,
				Font = Kit.FontHeavy,
				TextColor3 = Color3.new(1, 1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 4, 0, -4),
				Size = UDim2.fromOffset(if compact then 30 else 36, if compact then 15 else 17),
				BackgroundColor3 = if tabName == "Index"
					then Color3.fromRGB(42, 108, 178)
					else Color3.fromRGB(48, 66, 92),
				BackgroundTransparency = 0,
				ZIndex = button.ZIndex + 2,
				Parent = button,
			})
			Kit.Corner(badge, 8)
			Kit.Stroke(badge, Theme.PanelDark, 1.5)
			Kit.TextStroke(badge, Theme.PanelDark, 1.1)
			menuLabels[tabName] = badge
		end
		button.Activated:Connect(function()
			if currentTab == tabName then
				HUDController.ClosePanel()
			else
				HUDController.OpenTab(tabName)
			end
		end)
	end

	-- Bottom-right: riveted Settings dock tile matching the bottom Navigation Tray style.
	-- On compact touch devices, sits directly to the right of the bottom Navigation Tray so it
	-- stays cleanly clear of the Jump button, Cast button, and right-hand Teleport stack.
	local settingsDockW = menuButtonWidth + menuPadX * 2
	local settingsDockH = if compact then 68 else 92
	local settingsDock = Kit.Panel({
		Name = "SettingsDock",
		AnchorPoint = if compact then Vector2.new(0, 1) else Vector2.new(1, 1),
		Position = if compact
			then UDim2.new(0.5, math.floor(menuWidth / 2) + 8, 1, -12)
			else UDim2.new(1, -rightMargin, 1, -18),
		Size = UDim2.fromOffset(settingsDockW, settingsDockH),
		Parent = gui,
	})
	Kit.Corner(settingsDock, 12)
	Kit.Gradient(settingsDock, Color3.fromRGB(48, 60, 78), Theme.PanelDark)
	Kit.Trim(settingsDock, Color3.fromRGB(114, 130, 152))

	local settingsDockInner = Kit.Frame({
		Name = "Inner",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = settingsDock,
	})
	Kit.Padding(settingsDockInner, menuPadX, menuPadY)

	local settingsDockColor = Color3.fromRGB(96, 114, 140)
	local settingsDockButton = Kit.Button({
		Name = "SettingsButton",
		Text = "",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		Parent = settingsDockInner,
	})
	Kit.Corner(settingsDockButton, 10)
	Kit.Gradient(settingsDockButton, settingsDockColor, settingsDockColor:Lerp(Theme.PanelDark, 0.72))
	Kit.Stroke(settingsDockButton, settingsDockColor:Lerp(Color3.new(1, 1, 1), 0.34), 1.5)
	Kit.Gloss(settingsDockButton)
	Kit.HoverScale(settingsDockButton, 1.05)

	local settingsArt = Kit.Frame({
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(if compact then 34 else 50, if compact then 34 else 50),
		Parent = settingsDockButton,
	})
	DockArt.Draw(settingsArt, "Settings")

	local settingsDockLabel = Kit.Label({
		Text = "SETTINGS",
		Font = Kit.FontHeavy,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = if compact then 9 else 11,
		TextXAlignment = Enum.TextXAlignment.Center,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, if compact then 16 else 20),
		Parent = settingsDockButton,
	})
	Kit.TextStroke(settingsDockLabel, Theme.PanelDark, 1.2)
	settingsDockButton.Activated:Connect(function()
		if settingsModal and settingsModal.IsOpen() then
			settingsModal.Close()
		else
			HUDController.OpenSettings()
		end
	end)

	-- Centre: management panel + Guide & Settings modals.
	panel = ManagementPanel.Create(gui, HUDController.ClosePanel)
	ManagementPanel.SetTabHandler(panel, function(tabName: string)
		HUDController.OpenTab(tabName)
	end)
	ManagementPanel.SetBackpackHandlers(panel, {
		onSortChanged = function(nextSort: SortMode)
			backpackSort = nextSort
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onFilterChanged = function(nextFilter: FilterMode)
			backpackFilter = nextFilter
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onSearchChanged = function(nextQuery: string)
			backpackSearch = nextQuery
			if currentTab == "Backpack" then
				refreshPanel()
			end
		end,
		onBulkSell = bulkSellUnlocked,
		onEquipBest = equipBestPond,
	})
	guideModal = GuideModal.Create(gui, HUDController.Toast)
	oddsModal = OddsModal.Create(gui)
	StorePage.SetHandlers({
		toast = HUDController.Toast,
		refresh = function()
			if currentTab == "Store" then
				refreshPanel()
			end
		end,
		openTab = HUDController.OpenTab,
		openOdds = function(buildSheet: () -> OddsModal.OddsSheet)
			oddsModal.Open(buildSheet)
		end,
	})
	settingsModal = SettingsModal.Create(gui)

	refreshDailyButton(ClientState.Snapshot)
	updateRightStackLayout()

	gui.Parent = player:WaitForChild("PlayerGui")
end

-- World prompts (vendors + neighbour feeding) ---------------------------------------------

local function onPromptTriggered(prompt: ProximityPrompt)
	local openPanel = prompt:GetAttribute("OpenPanel")
	if type(openPanel) == "string" then
		HUDController.OpenTab(openPanel)
		return
	end

	if prompt:GetAttribute("Action") == "Bless" then
		local pondModel = prompt:FindFirstAncestorWhichIsA("Model")
		while pondModel and pondModel:GetAttribute("Plot") == nil do
			pondModel = pondModel:FindFirstAncestorWhichIsA("Model")
		end
		local plot = if pondModel then pondModel:GetAttribute("Plot") else nil
		local pond = if type(plot) == "number" then ClientState.Ponds[plot] else nil
		if not pond or pond.ownerUserId == 0 then
			HUDController.Toast("This pond has no owner yet.", "info")
		elseif pond.ownerUserId == player.UserId then
			HUDController.Toast("Visit a neighbour's pond to share a blessing.", "info")
		else
			request("Bless", function()
				AudioController.Play("Blessing")
				local character = player.Character
				local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
				if hrp and hrp:IsA("BasePart") then
					FloatingText.Spawn(
						hrp.Position + Vector3.new(0, 3.5, 0),
						`+{math.floor(PondConfig.Blessing.LuckBonus * 100 + 0.5)}% LUCK!`,
						Color3.fromRGB(130, 255, 190),
						1.1
					)
				end
			end, pond.ownerUserId)
		end
	end
end

function HUDController.Init()
	Kit.SetSoundHandler(function(eventName: string)
		AudioController.Play(eventName)
	end)
	build()
	SpectacleBanner.Init(gui)
	ClientSettings.OnChanged(applyClientSettings)
	refreshGold()
	refreshWeather()
	refreshBuffs()
end

function HUDController.Start()
	player:GetAttributeChangedSignal("Gold"):Connect(refreshGold)
	player:GetAttributeChangedSignal("GoldPerSec"):Connect(refreshGold)
	player:GetAttributeChangedSignal("FriendBonusPct"):Connect(refreshBuffs)
	Workspace:GetAttributeChangedSignal("Weather"):Connect(refreshWeather)
	Workspace:GetAttributeChangedSignal("WeatherEndsAt"):Connect(function()
		refreshWeatherTimer()
		refreshWeatherForecast()
	end)
	Workspace:GetAttributeChangedSignal("WeatherNext"):Connect(refreshWeatherForecast)
	ClientState.OnState(refreshFromState)
	ClientState.OnState(function(snapshot: Snapshot)
		StorePage.OnSnapshot(snapshot)
		-- Odds follow live state (pity) while the sheet is open.
		if oddsModal then
			oddsModal.Refresh()
		end
	end)
	player:GetAttributeChangedSignal("HeldUid"):Connect(function()
		if currentTab == "Backpack" then
			refreshPanel()
		end
	end)
	-- The Travel tab lists neighbours' ponds, which change as players join and leave.
	ClientState.OnPond(function()
		if currentTab == "Travel" then
			refreshPanel()
		end
	end)

	Net.Event("Notify").OnClientEvent:Connect(function(text: string, kind: string?)
		HUDController.Toast(text, kind)
	end)
	Net.Event("Announce").OnClientEvent:Connect(announce)
	ProximityPromptService.PromptTriggered:Connect(onPromptTriggered)

	-- PC keyboard shortcuts: Esc closes open panel/modals; 1..6 switches tabs when no TextBox is focused.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if
				currentTab ~= nil
				or (guideModal and guideModal.IsOpen())
				or (settingsModal and settingsModal.IsOpen())
			then
				HUDController.ClosePanel()
			end
			return
		end
		if gameProcessed or currentTab == nil then
			return
		end
		local tabIndex: number? = nil
		if input.KeyCode == Enum.KeyCode.One then
			tabIndex = 1
		elseif input.KeyCode == Enum.KeyCode.Two then
			tabIndex = 2
		elseif input.KeyCode == Enum.KeyCode.Three then
			tabIndex = 3
		elseif input.KeyCode == Enum.KeyCode.Four then
			tabIndex = 4
		elseif input.KeyCode == Enum.KeyCode.Five then
			tabIndex = 5
		elseif input.KeyCode == Enum.KeyCode.Six then
			tabIndex = 6
		end
		if tabIndex then
			local targetTab = TAB_ORDER[tabIndex]
			if targetTab and targetTab ~= currentTab then
				HUDController.OpenTab(targetTab)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.5)
			refreshCastSubLabel()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			refreshBuffs()
			refreshWeatherTimer()
			refreshWeatherForecast()
			if currentTab == "Baits" and merchantStock then
				if os.time() >= merchantStock.resetsAt then
					fetchMerchantStock()
				else
					refreshPanel()
				end
			elseif currentTab == "Index" and #Seasons.List > 0 then
				-- Seasonal countdowns; the panel diffs rows and only rebuilds the grid
				-- when a countdown's minute changes.
				refreshPanel()
			end
		end
	end)
end

return HUDController
