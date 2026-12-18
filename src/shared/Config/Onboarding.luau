--!strict
-- First 3 minutes and every return (retention build plan F2; audit P2-2: UX-3, UX-9, UX-10,
-- ECO-6, UX-11; PERF-15).
--
--   * Progressive dock: a tile shows once its system is useful, judged from server state in the
--     snapshot (never a new save field), so a returning player gets every tile their progress
--     earns at once and nothing they already used disappears. Display only: every system also
--     opens from its vendor prompt in the world, so nothing is locked behind time.
--   * Presence gate: on phones a pre-roll video ad can play after PlayerAdded; Player.Presence
--     turns Connected once the game is loaded and the ad is over. Toasts, the welcome-back card,
--     guide hints and the funnel's "Playing" step wait for it.
--   * Welcome back: one card after a long break (offline Gold, the login claim, weather, any
--     live Shoal, Logbook progress, one "Go fish" button).
--
-- Roblox: show the fun within minutes, keep early thresholds low, put short / mid / long goals
-- on screen and end onboarding on "an intentionally designed moment of joy"
-- (create.roblox.com/docs/production/game-design/onboarding); first-play bounce under 60 s and
-- 61-180 s are top-band ranking negatives (create.roblox.com/docs/discovery).

local Types = require(script.Parent.Parent.Types)
local Quests = require(script.Parent.Quests)
local PondConfig = require(script.Parent.PondConfig)

type Snapshot = Types.Snapshot

-- One dock tile's rule. Every field present must hold, except the `or*` fields, which are an
-- alternative: the tile shows if the main condition OR the alternative holds.
export type DockRule = {
	always: boolean?,
	catches: number?, -- lifetime catches (snapshot.stats.catches)
	guideStep: string?, -- a Quests.Guide id: shown once the guide reaches it (or is finished)
	discovered: number?, -- species discovered, any tier
	rodsOwned: number?,
	boughtSlots: number?, -- Gold-ladder slots bought (slotsUnlocked - PondConfig.FreeSlots)
	orTide: number?, -- ... or this Tide level
}

local Onboarding = {}

-- Dock tiles (HUDController TAB_ORDER) and when each appears. A new player sees BACKPACK and
-- BAITS; the rest arrive one at a time over the first ~20 minutes.
Onboarding.DockUnlocks = {
	Backpack = { always = true },
	Baits = { always = true }, -- the bait tile beside CAST also opens it
	Pond = { catches = 1 }, -- plan: { event = "Catch", count = 1 }; guide step 2 places that fish
	Shop = { guideStep = "FirstSale" }, -- Rod Shrine + Bait Crate matter from the "Sell a fish" step
	Index = { discovered = 3 }, -- the Discover3 milestone is then claimable
	Rods = { rodsOwned = 2 }, -- nothing to equip or fuse with one rod
	-- The Tide Reset becomes a goal once a few Gold slots are bought (~17-21 min on the 2026-12-19
	-- ladder). Counted from PondConfig.FreeSlots so a new slot ladder never needs this edited.
	Tide = { boughtSlots = 3, orTide = 1 },
} :: { [string]: DockRule }

-- The ROBUX STORE button under the pinned card waits until the guide is finished (a player who
-- owns anything from the store keeps it). Paid items stay one tap away after that.
Onboarding.StoreButtonAfterGuide = true
-- INVITE (SidebarController, beside the store) after the first landed fish: inviting a friend
-- means more once there is something to show them.
Onboarding.InviteAfterCatches = 1

-- Presence gate (Player.Presence / Enum.PlayerPresence). A pre-roll ad is short; past this the
-- wait gives up and reports "not present", so a server thread never waits forever.
Onboarding.Presence = {
	WaitTimeoutSeconds = 180,
	PollSeconds = 0.25,
}

-- Welcome-back card.
Onboarding.WelcomeBack = {
	MinAwaySeconds = 4 * 3600, -- plan: after >= 4 h away (a same-day return keeps the plain toasts)
	FirstSessionOff = true, -- a first session has nothing to welcome back to (lastSeen = 0)
	MinCatches = 1, -- a player who never landed a fish gets the guide, not a summary
	-- PondService's offline toast starts with this; the card replaces it (HUDController drops it
	-- while the card is due). Keep in step with PondService.grantOfflineEarnings.
	OfflineToastPrefix = "Welcome back!",
}

-- Player attributes TravelService sets on join for the card (server time; nil = not known).
Onboarding.Attributes = {
	AwaySeconds = "ReturnAwaySeconds", -- seconds since the last save of the previous session
	OfflineGold = "ReturnOfflineGold", -- the offline payout banked on this join (OfflineEarnings)
}

-- Guide -----------------------------------------------------------------------------------

Onboarding.GuideLength = #Quests.Guide
-- Learn the Ropes finale: seconds after the last step completes before the welcome-pull card
-- opens, so the "Quest complete" toast and its Gold land first.
Onboarding.FinaleDelaySeconds = 2.5

local guideIndexById: { [string]: number } = {}
for index, def in Quests.Guide do
	guideIndexById[def.id] = index
end

-- Index of the guide step a Quests.Guide id names (nil for an unknown id).
function Onboarding.GuideIndexOf(questId: string): number?
	return guideIndexById[questId]
end

-- The player's guide position from the snapshot: 1..n for the open step, n + 1 once the chain is
-- finished, nil before the first snapshot. QuestService sends a "Guide" view only for the open step.
function Onboarding.GuideIndex(snapshot: Snapshot?): number?
	if not snapshot or not snapshot.quests then
		return nil
	end
	for _, quest in snapshot.quests do
		if quest.kind == "Guide" then
			return guideIndexById[quest.id]
		end
	end
	return #Quests.Guide + 1
end

function Onboarding.GuideFinished(snapshot: Snapshot?): boolean
	local index = Onboarding.GuideIndex(snapshot)
	return index ~= nil and index > #Quests.Guide
end

-- Dock ------------------------------------------------------------------------------------

local function countTrue(map: { [string]: boolean }): number
	local count = 0
	for _, value in map do
		if value then
			count += 1
		end
	end
	return count
end

local function countKeys(map: { [string]: any }): number
	local count = 0
	for _ in map do
		count += 1
	end
	return count
end

-- "The player already used this", from server state: a tile they have used never hides.
local function alreadyUsed(tab: string, snapshot: Snapshot): boolean
	if tab == "Pond" then
		return next(snapshot.pond) ~= nil
	elseif tab == "Shop" then
		return (snapshot.rodPullsBought or 0) > 0 or (snapshot.pity.bait or 0) > 0
	elseif tab == "Index" then
		local index = snapshot.index
		if index then
			for _, milestone in index.milestones do
				if milestone.claimed then
					return true
				end
			end
		end
	elseif tab == "Tide" then
		local prestige = snapshot.prestige
		return prestige ~= nil and (prestige.level > 0 or prestige.currency > 0)
	end
	return false
end

-- Whether a dock tile shows for this snapshot. Unknown tabs always show; with no snapshot yet only
-- the `always` tiles do.
function Onboarding.DockUnlocked(tab: string, snapshot: Snapshot?): boolean
	local rule = Onboarding.DockUnlocks[tab]
	if not rule or rule.always then
		return true
	end
	if not snapshot then
		return false
	end
	if alreadyUsed(tab, snapshot) then
		return true
	end
	local alternative = false
	if rule.orTide then
		local prestige = snapshot.prestige
		alternative = prestige ~= nil and prestige.level >= rule.orTide
	end
	local ok = true
	if rule.catches and (snapshot.stats.catches or 0) < rule.catches then
		ok = false
	end
	if rule.guideStep then
		local need = guideIndexById[rule.guideStep]
		local at = Onboarding.GuideIndex(snapshot)
		if not need or not at or at < need then
			ok = false
		end
	end
	if rule.discovered and countTrue(snapshot.discovered) < rule.discovered then
		ok = false
	end
	if rule.rodsOwned and countKeys(snapshot.rods) < rule.rodsOwned then
		ok = false
	end
	if rule.boughtSlots and snapshot.slotsUnlocked - PondConfig.FreeSlots < rule.boughtSlots then
		ok = false
	end
	return ok or alternative
end

-- Presence --------------------------------------------------------------------------------

-- True once the player's device has loaded the game and any pre-roll ad has ended. Fails open
-- (true) where the engine has no Player.Presence, so Studio and older clients never wait.
function Onboarding.IsPresent(player: Player): boolean
	local ok, present = pcall(function(): boolean
		local presence = (player :: any).Presence
		if presence == nil then
			return true
		end
		return presence == (Enum :: any).PlayerPresence.Connected
	end)
	return not ok or present
end

-- Yields until the player is present (true), or they leave / the timeout passes (false).
function Onboarding.WaitForPresence(player: Player, timeoutSeconds: number?): boolean
	local deadline = os.clock() + (timeoutSeconds or Onboarding.Presence.WaitTimeoutSeconds)
	while not Onboarding.IsPresent(player) do
		if player.Parent == nil or os.clock() >= deadline then
			return false
		end
		task.wait(Onboarding.Presence.PollSeconds)
	end
	return player.Parent ~= nil
end

return Onboarding
