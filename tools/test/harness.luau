-- Headless test harness: runs the REAL server modules under Lune against fake Roblox services.
--
--   local Harness = require("./harness")
--   local h = Harness.new({ timeScale = 0.02 })
--   h.Stub("src/server/Services/PondService.luau", { GetIncome = function() return 0 end })
--   local DataService = h.Require("src/server/Services/DataService.luau")
--
-- Every module is loaded from disk with its own `game` (the fakes below), a scaled `task` and
-- `os.clock` (so a 6 s retry takes 0.12 s), and `script` nodes that mirror the Rojo tree, so
-- `require(script.Parent.DataService)` and `ReplicatedStorage.Shared.Config.X` resolve to the
-- real files. Modules named in `Stub` are replaced by the given table (services not under test).
--
-- Tooling only: not under src/, so Rojo never syncs it. Run tests from the repository root.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local lunetask = require("@lune/task")

local Loader = require("../sim/loader")

local Harness = {}

-- Checks -------------------------------------------------------------------------------------

local failures = 0
local passes = 0

function Harness.check(label: string, condition: any)
	local ok = condition and true or false
	print(`  [{if ok then "PASS" else "FAIL"}] {label}`)
	if ok then
		passes += 1
	else
		failures += 1
	end
	return ok
end

function Harness.section(title: string)
	print(`== {title} ==`)
end

-- Prints the totals and exits (services start endless loops, so the process must be ended).
function Harness.finish(name: string)
	local process = require("@lune/process")
	print("")
	if failures > 0 then
		print(`{name}: {failures} check(s) FAILED, {passes} passed`)
		process.exit(1)
	end
	print(`{name}: all {passes} checks passed.`)
	process.exit(0)
end

function Harness.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = Harness.deepCopy(inner)
	end
	return copy
end

-- Signals --------------------------------------------------------------------------------------

local function newSignal(): any
	local signal = { _handlers = {} :: { (...any) -> () } }
	function signal.Connect(self: any, fn: (...any) -> ()): any
		table.insert(self._handlers, fn)
		local connection = { Connected = true }
		function connection.Disconnect(conn: any)
			conn.Connected = false
			local index = table.find(self._handlers, fn)
			if index then
				table.remove(self._handlers, index)
			end
		end
		return connection
	end
	function signal.Once(self: any, fn: (...any) -> ()): any
		local connection
		connection = self:Connect(function(...)
			connection:Disconnect()
			fn(...)
		end)
		return connection
	end
	-- Handlers run in their own threads, like RBXScriptSignal (a yielding handler does not block).
	function signal.Fire(self: any, ...: any)
		for _, fn in table.clone(self._handlers) do
			lunetask.spawn(fn, ...)
		end
	end
	return signal
end
Harness.Signal = newSignal

-- Harness instance -----------------------------------------------------------------------------

-- `root`: a directory holding another checkout's `src/` (an old build extracted with git archive);
-- default "" = this repository.
function Harness.new(options: { timeScale: number?, studio: boolean?, jobId: string?, root: string? }?): any
	local opts = options or {}
	local ROOT = opts.root or ""
	local SCALE = opts.timeScale or 0.02
	local h: any = {
		scale = SCALE,
		warnings = {} :: { string },
		fired = {} :: { { name: string, player: any, args: { any } } },
		handlers = {} :: { [string]: (...any) -> any },
		stubs = {} :: { [string]: any },
		timeOffset = 0, -- scaled seconds added to os.time (simulate days passing)
	}

	-- Scaled time ------------------------------------------------------------------------------
	local realClock = os.clock
	local startReal = realClock()
	local baseTime = os.time()
	local fakeOs = setmetatable({
		clock = function(): number
			return realClock() / SCALE
		end,
		time = function(t: any?): number
			if t ~= nil then
				return os.time(t)
			end
			return math.floor(baseTime + (realClock() - startReal) / SCALE + h.timeOffset)
		end,
	}, { __index = os })
	h.os = fakeOs
	local fakeTask = {
		wait = function(seconds: number?): number
			local before = realClock()
			lunetask.wait(math.max(0, seconds or 0) * SCALE)
			return (realClock() - before) / SCALE
		end,
		spawn = lunetask.spawn,
		defer = lunetask.defer,
		cancel = lunetask.cancel,
		delay = function(seconds: number, fn: any, ...: any): any
			return lunetask.delay(math.max(0, seconds or 0) * SCALE, fn, ...)
		end,
	}
	h.task = fakeTask
	-- Waits `seconds` of game time.
	function h.wait(seconds: number)
		fakeTask.wait(seconds)
	end

	local function recordWarn(...: any)
		local parts = {}
		for i = 1, select("#", ...) do
			table.insert(parts, tostring((select(i, ...))))
		end
		local text = table.concat(parts, " ")
		table.insert(h.warnings, text)
		if h.echoWarnings then
			print("    warn: " .. text)
		end
	end
	function h.warnedWith(pattern: string): boolean
		for _, text in h.warnings do
			if string.find(text, pattern, 1, true) then
				return true
			end
		end
		return false
	end

	-- Instances ----------------------------------------------------------------------------------
	local function attributes(object: any)
		object._attributes = {}
		object._attributeSignals = {}
		function object.SetAttribute(self: any, name: string, value: any)
			self._attributes[name] = value
			local signal = self._attributeSignals[name]
			if signal then
				signal:Fire()
			end
		end
		function object.GetAttribute(self: any, name: string): any
			return self._attributes[name]
		end
		function object.GetAttributeChangedSignal(self: any, name: string): any
			local signal = self._attributeSignals[name]
			if not signal then
				signal = newSignal()
				self._attributeSignals[name] = signal
			end
			return signal
		end
	end

	-- Players --------------------------------------------------------------------------------------
	local Players: any = {
		Name = "Players",
		PlayerAdded = newSignal(),
		PlayerRemoving = newSignal(),
		UserSubscriptionStatusChanged = newSignal(),
		_list = {} :: { any },
		names = {} :: { [number]: string },
	}
	function Players.GetPlayers(self: any): { any }
		return table.clone(self._list)
	end
	function Players.GetPlayerByUserId(self: any, userId: number): any
		for _, player in self._list do
			if player.UserId == userId then
				return player
			end
		end
		return nil
	end
	Players.nameDelay = 0.05 -- game seconds GetNameFromUserIdAsync takes
	function Players.GetNameFromUserIdAsync(self: any, userId: number): string
		fakeTask.wait(self.nameDelay)
		return self.names[userId] or `User{userId}`
	end
	h.Players = Players

	-- Creates a player (not yet in game). `opts.joinData` = Player:GetJoinData().
	h.friendsDelay = 0.05 -- game seconds each IsFriendsWithAsync takes
	function h.newPlayer(userId: number, playerOpts: any?): any
		local po = playerOpts or {}
		local player: any = {
			ClassName = "Player",
			UserId = userId,
			Name = po.name or `Player{userId}`,
			DisplayName = po.name or `Player{userId}`,
			Parent = nil,
			PartyId = po.partyId or "",
			kicked = nil :: string?,
			friends = po.friends or {} :: { [number]: boolean },
			joinData = po.joinData or {},
		}
		attributes(player)
		function player.IsA(_self: any, className: string): boolean
			return className == "Player" or className == "Instance"
		end
		function player.IsDescendantOf(self: any, ancestor: any): boolean
			return ancestor == Players and self.Parent == Players
		end
		function player.GetJoinData(self: any): any
			return self.joinData
		end
		function player.IsFriendsWithAsync(self: any, otherId: number): boolean
			-- A real wait has a floor of about one frame of real time, which the time scale turns
			-- into ~1 game second: set h.friendsDelay = 0 where many lookups run back to back.
			if h.friendsDelay > 0 then
				fakeTask.wait(h.friendsDelay)
			end
			if self.friendsError then
				error("fake web error")
			end
			return self.friends[otherId] == true
		end
		function player.GetPropertyChangedSignal(self: any, _name: string): any
			self._propertySignal = self._propertySignal or newSignal()
			return self._propertySignal
		end
		function player.Kick(self: any, message: string?)
			self.kicked = message or ""
			h.removePlayer(self)
		end
		Players.names[userId] = player.Name
		return player
	end

	function h.addPlayer(player: any)
		player.Parent = Players
		table.insert(Players._list, player)
		Players.PlayerAdded:Fire(player)
	end

	function h.removePlayer(player: any)
		local index = table.find(Players._list, player)
		if not index then
			return
		end
		Players.PlayerRemoving:Fire(player) -- handlers start while the player is still parented
		lunetask.defer(function()
			player.Parent = nil
			local i = table.find(Players._list, player)
			if i then
				table.remove(Players._list, i)
			end
		end)
	end

	-- DataStores -----------------------------------------------------------------------------------
	-- Values are deep-copied in and out; the transform runs between the request and response legs
	-- (LATENCY each); `failNext` makes the next N calls throw, `failWhen(key)` decides per call.
	local stores: { [string]: any } = {}
	function h.newStore(name: string): any
		local store: any = {
			name = name,
			data = {} :: { [string]: any },
			failNext = 0,
			failWhen = nil :: ((key: string) -> boolean)?,
			calls = 0,
			latency = 0.5, -- game seconds each way
		}
		function store.UpdateAsync(self: any, key: string, transform: (any) -> any): any
			self.calls += 1
			fakeTask.wait(self.latency)
			if self.failNext > 0 then
				self.failNext -= 1
				error("fake 503 Service Unavailable")
			end
			if self.failWhen and self.failWhen(key) then
				error("fake 503 Service Unavailable")
			end
			local result = transform(Harness.deepCopy(self.data[key]))
			if result ~= nil then
				self.data[key] = Harness.deepCopy(result)
			end
			fakeTask.wait(self.latency)
			return Harness.deepCopy(result)
		end
		function store.GetAsync(self: any, key: string): any
			fakeTask.wait(self.latency)
			return Harness.deepCopy(self.data[key])
		end
		function store.SetAsync(self: any, key: string, value: any)
			fakeTask.wait(self.latency)
			self.data[key] = Harness.deepCopy(value)
		end
		stores[name] = store
		return store
	end
	local DataStoreService: any = {}
	function DataStoreService.GetDataStore(_self: any, name: string): any
		return stores[name] or h.newStore(name)
	end
	function DataStoreService.GetOrderedDataStore(_self: any, name: string): any
		return stores[name] or h.newStore(name)
	end
	h.stores = stores
	h.DataStoreService = DataStoreService

	-- Other services -------------------------------------------------------------------------------
	local Workspace: any = { Name = "Workspace" }
	attributes(Workspace)
	function Workspace.GetServerTimeNow(_self: any): number
		return fakeOs.clock()
	end
	function Workspace.FindFirstChild(_self: any, _name: string): any
		return nil -- no map: services fall back to their map-less behaviour
	end
	h.Workspace = Workspace

	local RunService: any = {}
	function RunService.IsStudio(_self: any): boolean
		return opts.studio == true
	end
	function RunService.IsServer(_self: any): boolean
		return true
	end
	function RunService.IsClient(_self: any): boolean
		return false
	end

	local guidCount = 0
	local HttpService: any = {}
	function HttpService.GenerateGUID(_self: any, _braces: boolean?): string
		guidCount += 1
		return `guid-{guidCount}`
	end

	-- Marketplace: `ownership[userId][passId]` = true / false / "error"; a list is consumed one
	-- answer per call (the last one repeats), so "error then true" is { "error", true }.
	local MarketplaceService: any = {
		PromptGamePassPurchaseFinished = newSignal(),
		ProcessReceipt = nil,
		ownership = {} :: { [number]: { [number]: any } },
		ownsCalls = 0,
	}
	MarketplaceService.ownsCallsByPass = {} :: { [number]: number }
	function MarketplaceService.UserOwnsGamePassAsync(self: any, userId: number, passId: number): boolean
		self.ownsCalls += 1
		self.ownsCallsByPass[passId] = (self.ownsCallsByPass[passId] or 0) + 1
		fakeTask.wait(0.05)
		local perUser = self.ownership[userId]
		local answer = if perUser then perUser[passId] else false
		if type(answer) == "table" then
			local value = if #answer > 1 then table.remove(answer, 1) else answer[1]
			answer = value
		end
		if answer == "error" then
			error("fake HTTP 500 (UserOwnsGamePassAsync)")
		end
		return answer == true
	end
	function MarketplaceService.GetProductInfoAsync(_self: any, _id: number, _infoType: any): any
		return { PriceInRobux = 99, IsForSale = true }
	end
	function MarketplaceService.GetUserSubscriptionStatusAsync(_self: any, _player: any, _id: string): any
		return { IsSubscribed = false }
	end
	h.MarketplaceService = MarketplaceService

	local PolicyService: any = { restricted = false }
	function PolicyService.GetPolicyInfoForPlayerAsync(self: any, _player: any): any
		return { ArePaidRandomItemsRestricted = self.restricted }
	end
	h.PolicyService = PolicyService

	local MessagingService: any = { published = {} :: { any }, subscribers = {} :: { [string]: (any) -> () } }
	function MessagingService.PublishAsync(self: any, topic: string, message: any)
		table.insert(self.published, { topic = topic, message = message })
		local subscriber = self.subscribers[topic]
		if subscriber then
			lunetask.spawn(subscriber, { Data = message, Sent = 0 })
		end
	end
	function MessagingService.SubscribeAsync(self: any, topic: string, fn: (any) -> ()): any
		self.subscribers[topic] = fn
		return { Disconnect = function() end }
	end
	h.MessagingService = MessagingService

	local SocialService: any = { parties = {} :: { [string]: { any } } }
	function SocialService.GetPlayersByPartyId(self: any, partyId: string): { any }
		return table.clone(self.parties[partyId] or {})
	end
	h.SocialService = SocialService

	local AdService: any = {}

	local services: { [string]: any } = {
		Players = Players,
		DataStoreService = DataStoreService,
		Workspace = Workspace,
		RunService = RunService,
		HttpService = HttpService,
		MarketplaceService = MarketplaceService,
		PolicyService = PolicyService,
		MessagingService = MessagingService,
		SocialService = SocialService,
		AdService = AdService,
	}
	local game: any = { JobId = opts.jobId or "job-test", GameId = 1, PlaceId = 1, closeCallbacks = {} }
	function game.GetService(_self: any, name: string): any
		local service = services[name]
		assert(service ~= nil, `Harness: no fake for game:GetService("{name}")`)
		return service
	end
	function game.BindToClose(self: any, fn: () -> ())
		table.insert(self.closeCallbacks, fn)
	end
	h.game = game

	-- Fake Net: records every server -> client event and keeps the request handlers.
	local Net: any = { Events = {}, Functions = {} }
	function Net.Handle(name: string, fn: (...any) -> any)
		h.handlers[name] = fn
	end
	function Net.SetupServer() end
	local events: { [string]: any } = {}
	function Net.Event(name: string): any
		local event = events[name]
		if not event then
			event = { Name = name, OnClientEvent = newSignal() }
			function event.FireClient(_self: any, player: any, ...: any)
				table.insert(h.fired, { name = name, player = player, args = { ... } })
			end
			function event.FireAllClients(_self: any, ...: any)
				table.insert(h.fired, { name = name, player = nil, args = { ... } })
			end
			events[name] = event
		end
		return event
	end
	h.Net = Net
	-- Events fired to `player` named `name` (optionally only those whose first arg is `first`).
	function h.firedTo(player: any, name: string, first: any?): { { any } }
		local found = {}
		for _, entry in h.fired do
			if entry.name == name and entry.player == player and (first == nil or entry.args[1] == first) then
				table.insert(found, entry.args)
			end
		end
		return found
	end
	-- Calls a remote handler the way a client request would.
	function h.invoke(player: any, name: string, ...: any): any
		local handler = h.handlers[name]
		assert(handler, `Harness: no handler for {name}`)
		return handler(player, ...)
	end

	-- Module tree ----------------------------------------------------------------------------------
	local ReplicatedStorage: any = { Name = "ReplicatedStorage" }
	services.ReplicatedStorage = ReplicatedStorage
	local cache: { [any]: any } = {}

	local function makeNode(path: string, name: string, parent: any): any
		local node = { Name = name, Parent = parent, _path = path, _children = {} }
		setmetatable(node, {
			__index = function(self, key)
				local child = rawget(self, "_children")[key]
				if child == nil then
					error(`Harness: {rawget(self, "_path")} has no child "{key}"`, 2)
				end
				return child
			end,
		})
		if fs.isDir(path) then
			for _, entry in fs.readDir(path) do
				local childName = string.gsub(entry, "%.luau$", "")
				node._children[childName] = makeNode(path .. "/" .. entry, childName, node)
			end
		end
		return node
	end

	local requireNode
	local env = {
		game = game,
		task = fakeTask,
		os = fakeOs,
		warn = recordWarn,
		print = print,
		typeof = function(value: any): string
			if type(value) == "table" and rawget(value, "ClassName") then
				return "Instance"
			end
			return typeof(value)
		end,
		Random = Loader.Random,
		Color3 = (roblox :: any).Color3,
		Vector3 = (roblox :: any).Vector3,
		Vector2 = (roblox :: any).Vector2,
		CFrame = (roblox :: any).CFrame,
		Enum = (roblox :: any).Enum,
		NumberRange = (roblox :: any).NumberRange,
		DateTime = (roblox :: any).DateTime,
	}
	h.env = env

	requireNode = function(node: any): any
		local path = rawget(node, "_path")
		local stub = h.stubs[path]
		if stub ~= nil then
			return stub
		end
		if cache[node] ~= nil then
			return cache[node]
		end
		-- Lune copies the environment's own keys (a metatable __index is not followed).
		local moduleEnv: { [string]: any } = { script = node, require = requireNode }
		for key, value in env do
			moduleEnv[key] = value
		end
		local chunk = luau.load(fs.readFile(path), {
			debugName = path,
			environment = moduleEnv :: any,
		})
		local result = chunk()
		cache[node] = result
		return result
	end

	local shared = makeNode(ROOT .. "src/shared", "Shared", ReplicatedStorage)
	ReplicatedStorage.Shared = shared
	local server = makeNode(ROOT .. "src/server", "Server", nil)
	local client = makeNode(ROOT .. "src/client", "Client", nil)
	h.SharedNode, h.ServerNode, h.ClientNode = shared, server, client

	local function nodeFor(path: string): any
		local root, rest
		if string.sub(path, 1, 11) == "src/shared/" then
			root, rest = shared, string.sub(path, 12)
		elseif string.sub(path, 1, 11) == "src/server/" then
			root, rest = server, string.sub(path, 12)
		elseif string.sub(path, 1, 11) == "src/client/" then
			root, rest = client, string.sub(path, 12)
		else
			error(`Harness: path must start with src/shared, src/server or src/client: {path}`)
		end
		local node = root
		for part in string.gmatch(string.gsub(rest, "%.luau$", ""), "[^/]+") do
			node = node[part]
		end
		return node
	end

	-- Replaces a module (by repo path) with `value` for every later require.
	function h.Stub(path: string, value: any)
		h.stubs[ROOT .. path] = value
	end
	function h.Require(path: string): any
		return requireNode(nodeFor(path))
	end

	-- The real Net is never loaded: every service gets the fake above.
	h.Stub("src/shared/Net.luau", Net)

	return h
end

return Harness
