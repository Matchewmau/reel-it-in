--!strict
-- Single source of truth for remotes. The server creates them at boot; the
-- client waits for them. Nothing else may create or look up remotes by path.
--
-- Convention:
--   * RemoteFunctions are client -> server requests and return
--     { ok: boolean, error: string?, ... }. The server never invokes a client.
--   * RemoteEvents are server -> client only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local Net = {}

-- Server -> client
Net.Events = {
	"StateSync", -- (snapshot: Types.Snapshot) owner-only profile state
	"PondSync", -- (pond: Types.PondSnapshot) public pond state, all clients
	"PondEvent", -- (plot: number, kind: string, data: any) Starfall / Static Surge VFX
	"Bite", -- (payload) a fish is on the line: start the reeling minigame
	"Notify", -- (text: string, kind: string?) toast for one player
	"Announce", -- (text: string, rarity: string?, userId: number?) server-wide banner
	"BestCatches", -- (catches: { Types.BestCatch }) server best catches board
	-- Phase 2.4/2.5 (SocialController): (kind: string, data: { [string]: any })
	--   "Spectacle"     all clients: Mythic/Colossal catch { userId, rarity, colossal, radius, riders }
	--   "StormSummoned" all clients: co-op Storm { names, biome, duration }
	--   "OptInMoment"   one client: a good moment to offer notification opt-in { reason }
	--   "Route"         one client: launchData route on join { destination }
	--   "Referral"      one client: referral status / reward { role, gold?, baitId?, baitAmount?, name? }
	"Social",
}

-- Client -> server
Net.Functions = {
	"GetState",
	"GetPonds",
	"Cast",
	"CancelCast",
	"ReelFinish",
	-- () -> { ok, cleared, baitRefunded } ends the line whatever its state (FishingService.ResetLine):
	--   the client's watchdog sends it when a cast or reel request never answered. Death and
	--   respawn reset the line on the server without it.
	"ResetLine",
	"Equip",
	-- HUD plan step 4 (FishingService): (biome: string, baitId: string?) -> { ok, biome, baitId,
	--   weather, odds: { [Rarity]: pct }, baseOdds: { [Rarity]: pct }, species: { [Rarity]: { { id?, known, pct } } }
	--   (per-species chance; id omitted for a species the player has not caught, undiscovered ones weigh
	--   Creatures.Discovery.UndiscoveredWeight within their tier),
	--   modifiers: { { label, value } } } read-only catch odds from the cast's own roll context
	--   (FishingService.BuildRollContext). baitId omitted = equipped bait, "" = bare hook. Refusals
	--   carry `reason` "BiomeLocked" / "BaitMismatch" like Cast. One call per second.
	"GetCatchOdds",
	"PondPlace",
	"PondRemove",
	"BuySlot",
	"SellCreature",
	"SellBulk",
	"ToggleLock",
	"Bless",
	"RodPull",
	"BuyBait",
	"BaitCrate",
	"Teleport",
	"GetBestCatches",
	"Hold",
	"ClaimDailyReward",
	"GetLeaderboards", -- () -> { ok, boards = { heaviest, richest, mythics: { LeaderboardEntry } }, updatedAt }
	"GetFriendsLeaderboard", -- (board: "heaviest"?) -> { ok, board, entries: { LeaderboardEntry }, friendCount, updatedAt }
	"GetMerchantStock",
	"BuyMerchantBait",
	"FuseRod",
	"ClaimIndexReward",
	"ClaimTitle", -- (titleId: string) -> { ok, titleId, equipped } claim an earned Index title (Config/Titles)
	"EquipTitle", -- (titleId: string) -> { ok, equipped } wear an owned title; "" takes it off
	"EquipBestPond",
	"SaveSettings",
	"NotifyOptIn", -- (action: "Shown" | "Accepted" | "Declined") -> { ok } opt-in card result (Phase 2.5)
	-- Phase 3.1 Tide Reset (PrestigeService)
	"TideReset", -- (confirm: true, expectedLevel: number) -> { ok, pearls, level, currency }
	"BuyTideUpgrade", -- (upgradeId: string) -> { ok, upgradeId, level, currency }
	"BuyTideShopItem", -- (itemId: string) -> { ok, itemId, level, currency }
	"SetTideToggle", -- (itemId: string, enabled: boolean) -> { ok, itemId, enabled }
	-- Phase 3.3 (MonetizationService). Grants never come from these: only from receipts,
	-- pass ownership and subscription status.
	"GetStore", -- () -> { ok, items, paidRandomRestricted, randomOffered, skins, club, offlineDouble }
	"PurchaseIntent", -- (key: string) -> { ok, kind, id?, subscriptionId? } validated; the client then prompts
	"EquipRodSkin", -- (skinId: string) -> { ok, rodSkin } "" = no finish
	"WatchOfflineAd", -- () -> { ok, result } shows a rewarded video; the reward comes from the receipt
	-- Retention build (2026-12-19). Logbook, Expedition and Shoal state ride on the snapshot and
	-- Workspace attributes, so they need no remote.
	-- F1 (NotificationService): (kind: string, result: string, context: string?) -> { ok }
	--   reports a social prompt the client showed or Roblox answered (Social.Actions: kinds
	--   "InvitePrompt" | "InviteClosed" | "FavoriteAsk" | "FavoriteResult" | "ShareResult"). Records
	--   into profile.prompts and fires GameEvents "SocialAction". Never rewarded.
	"SocialAction",
	-- F6 (PrestigeService): (ruleId: string) -> { ok, challenge, started } arm a Challenge Tide rule
	--   (Tide 3+, nothing armed, line in). It starts now on a fresh run, else at the next Tide
	--   Reset. Casts and rod equips a rule refuses answer reason "ChallengeRule".
	"ChooseChallengeTide",
	-- Gear styles (LogbookService; Config/GearStyles): (kind: "Bobber" | "Line" | "PondTrim",
	--   styleId: string) -> { ok, kind, equipped } wear an owned Logbook piece or Challenge trim;
	--   "" takes it off. Sets the Player attribute GearStyles.Attributes[kind].
	"EquipStyle",
	-- F6 (PrestigeService): () -> { ok, challenge } drop the current Challenge Tide rule (no reward, no penalty).
	"AbandonChallengeTide",
}

-- QA-only request, created by the server only when it is running inside Studio
-- (see DevService). It does not exist in a live game.
Net.StudioFunction = "DevCommand"

local function getFolder(): Instance
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		assert(folder, "Net.SetupServer() must run before remotes are used")
		return folder
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

function Net.SetupServer()
	assert(RunService:IsServer(), "Net.SetupServer is server-only")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		created.Parent = ReplicatedStorage
		folder = created
	end
	assert(folder, "Remotes folder missing")

	for _, name in Net.Events do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	local functions = table.clone(Net.Functions)
	if RunService:IsStudio() then
		table.insert(functions, Net.StudioFunction)
	end
	for _, name in functions do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteFunction")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

function Net.Event(name: string): RemoteEvent
	local folder = getFolder()
	local remote = if RunService:IsServer() then folder:FindFirstChild(name) else folder:WaitForChild(name)
	assert(remote and remote:IsA("RemoteEvent"), `Unknown RemoteEvent "{name}"`)
	return remote
end

function Net.Function(name: string): RemoteFunction
	local folder = getFolder()
	local remote = if RunService:IsServer() then folder:FindFirstChild(name) else folder:WaitForChild(name)
	assert(remote and remote:IsA("RemoteFunction"), `Unknown RemoteFunction "{name}"`)
	return remote
end

-- Server: registers a request handler. Handler errors are caught so a bug can
-- never leave a client's InvokeServer hanging on a raw error.
function Net.Handle(name: string, handler: (player: Player, ...any) -> { [string]: any })
	assert(RunService:IsServer(), "Net.Handle is server-only")
	Net.Function(name).OnServerInvoke = function(player: Player, ...: any): { [string]: any }
		local ok, result = pcall(handler, player, ...)
		if not ok then
			warn(`[Net] {name} handler failed for {player.Name}: {result}`)
			return { ok = false, error = "Something went wrong. Try again." }
		end
		return result
	end
end

-- Client: invokes a request and always returns a response table.
function Net.Invoke(name: string, ...: any): { [string]: any }
	assert(RunService:IsClient(), "Net.Invoke is client-only")
	local ok, result = pcall(function(...: any): any
		return Net.Function(name):InvokeServer(...)
	end, ...)
	if not ok or type(result) ~= "table" then
		return { ok = false, error = "Connection problem. Try again." }
	end
	return result
end

return Net
