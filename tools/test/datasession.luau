-- Lune test for src/server/Util/ProfileSessions.luau (the DataService session lock and
-- in-flight registry), run against a fake DataStore with request latency and injected
-- failures. Covers the audit P0-1 scenarios (SEC-1..5) and the saved-purchase capture P0-2
-- relies on.
--
--   lune run tools/test/datasession.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local task = require("@lune/task")
local process = require("@lune/process")

local ProfileSessions = require("../../src/server/Util/ProfileSessions")

local LATENCY = 0.02 -- seconds each way for a fake DataStore request

local failures = 0
local function check(label: string, condition: boolean)
	print(`  [{if condition then "PASS" else "FAIL"}] {label}`)
	if not condition then
		failures += 1
	end
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

-- Fake DataStore: values are (de)serialized copies, the transform runs between the request
-- and response legs, and `failNext` makes the next N calls throw (like a 5xx).
local function newStore()
	local store = { data = {} :: { [string]: any }, failNext = 0, calls = 0 }
	function store.UpdateAsync(self: any, key: string, transform: (any) -> any): any
		self.calls += 1
		task.wait(LATENCY)
		if self.failNext > 0 then
			self.failNext -= 1
			error("fake 503 Service Unavailable")
		end
		local result = transform(deepCopy(self.data[key]))
		if result ~= nil then
			self.data[key] = deepCopy(result)
		end
		task.wait(LATENCY)
		return result
	end
	return store
end

local tokenCounter = 0
local function newCore(store: any, jobId: string?): any
	return ProfileSessions.new({
		store = store,
		jobId = jobId or "job-A",
		newToken = function(): string
			tokenCounter += 1
			return `token-{tokenCounter}`
		end,
		now = os.time,
		clock = os.clock,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		warn = function(_message: string) end,
		defaultData = function(): any
			return { gold = 0, purchases = {} }
		end,
		capture = function(data: any): any
			local set = {}
			for _, id in data.purchases do
				set[id] = true
			end
			return set
		end,
		lockTimeout = 15 * 60,
		loadAttempts = 3,
		saveAttempts = 3,
		loadRetryWait = function(_attempt: number, _locked: boolean): number
			return 0.05
		end,
		saveRetryWait = function(_attempt: number): number
			return 0.1
		end,
		userWaitTimeout = 2,
		userPollInterval = 0.01,
	})
end

local function always(): boolean
	return true
end

local KEY = ProfileSessions.KeyFor(1)

-- 1. Load, save, release -----------------------------------------------------------------
print("== load / save / release ==")
do
	local store = newStore()
	local core = newCore(store)
	local result, session = core.Load(1, always)
	check("a fresh profile loads", result == "Loaded" and session ~= nil)
	local lock = store.data[KEY].lock
	check("the lock carries the session token", lock ~= nil and lock.token == session.token and lock.jobId == "job-A")
	session.data.gold = 10
	check("a save succeeds", core.Save(session, false))
	check("the save wrote the data", store.data[KEY].data.gold == 10)
	check("the release succeeds", core.Release(session))
	check("the release cleared the lock", store.data[KEY].lock == nil)
	check("the registry is empty after the release", not core.AnyBusy())
	check("a save after the release is refused", core.Save(session, false) == false)
	check("...and did not re-take the lock", store.data[KEY].lock == nil)
end

-- 2. SEC-1: same-server rejoin while the old session is releasing -------------------------
print("== same-server rejoin during the release (SEC-1) ==")
do
	local store = newStore()
	local core = newCore(store)
	local _, old = core.Load(1, always)
	old.data.gold = 50
	core.Save(old, false) -- the last autosave: 50
	old.data.gold = 100 -- played on after it

	local newResult, newSession = nil, nil
	task.spawn(function()
		-- A slow release (callbacks + save) is still running when the rejoin loads.
		core.Release(old, function()
			task.wait(0.2)
		end)
	end)
	task.spawn(function()
		newResult, newSession = core.Load(1, always)
	end)
	task.wait(1)
	check("the rejoin loaded", newResult == "Loaded" and newSession ~= nil)
	check(
		"the rejoin read the release's data (100), not the last autosave (50)",
		newSession ~= nil and newSession.data.gold == 100
	)
	check(
		"the lock now carries the new session's token",
		newSession ~= nil and store.data[KEY].lock ~= nil and store.data[KEY].lock.token == newSession.token
	)
	if newSession then
		newSession.data.gold = 120
		check("the new session's autosave succeeds", core.Save(newSession, false))
		check("no rollback: the stored data is the new session's", store.data[KEY].data.gold == 120)
		core.Release(newSession)
	end
end

-- 3. SEC-2: a retrying autosave must not re-lock after the release -------------------------
print("== retrying autosave after the release (SEC-2) ==")
do
	local store = newStore()
	local core = newCore(store)
	local _, session = core.Load(1, always)
	store.failNext = 1 -- the autosave's first attempt fails, then it backs off 0.1 s
	local autosaveResult = nil
	task.spawn(function()
		autosaveResult = core.Save(session, false)
	end)
	task.wait(LATENCY * 3) -- the first attempt has failed; the autosave is in its backoff
	check("the release succeeds while the autosave backs off", core.Release(session))
	task.wait(0.5)
	check("the retrying autosave gave up", autosaveResult == false)
	check("the lock stays released (no 15 min lock-out)", store.data[KEY].lock == nil)

	-- Same guard at the DataStore: a save whose lock was released elsewhere (e.g. its
	-- request was already in flight) cancels its write.
	local _, again = core.Load(1, always)
	local data = store.data[KEY]
	data.lock = nil -- released by someone else meanwhile
	data.data.gold = 777
	again.data.gold = 1
	check("a save without its own lock is refused", core.Save(again, false) == false)
	check("...and wrote nothing", store.data[KEY].lock == nil and store.data[KEY].data.gold == 777)
	again.released = true -- drop it from the registry for the next scenarios
end

-- 4. SEC-3: BindToClose waits for a release PlayerRemoving already started ----------------
print("== shutdown waits for releases in flight (SEC-3) ==")
do
	local store = newStore()
	local core = newCore(store)
	local _, session = core.Load(1, always)
	session.data.gold = 5
	store.failNext = 1 -- the release save needs its retry
	task.spawn(function()
		core.Release(session)
	end)
	task.wait(0.01)
	check("the UserId is busy while its release is in flight", core.AnyBusy() and core.IsBusy(1))
	local start = os.clock()
	while core.AnyBusy() and os.clock() - start < 3 do
		task.wait(0.01)
	end
	check("the registry drains once the release lands", not core.AnyBusy())
	check(
		"the release (after a retry) saved and unlocked",
		store.data[KEY].data.gold == 5 and store.data[KEY].lock == nil
	)
end

-- 5. SEC-5: a profile that fails to reconcile is abandoned, not written -------------------
print("== abandon after a failed reconcile (SEC-5) ==")
do
	local store = newStore()
	store.data[KEY] = { data = { gold = 42, purchases = {} } }
	local core = newCore(store)
	local _, session = core.Load(1, always)
	session.data.gold = -999 -- a half-repaired copy
	check("abandon succeeds", core.Abandon(session))
	check("the lock is released", store.data[KEY].lock == nil)
	check("the stored data is untouched", store.data[KEY].data.gold == 42)
	check("an abandoned session cannot save", core.Save(session, false) == false)
	check("the registry is empty", not core.AnyBusy())
end

-- 6. Locks held by other servers -------------------------------------------------------------
print("== foreign and abandoned locks ==")
do
	local store = newStore()
	store.data[KEY] = { data = { gold = 7, purchases = {} }, lock = { jobId = "job-B", time = os.time(), token = "x" } }
	local core = newCore(store)
	local result = core.Load(1, always)
	check("a live lock from another server blocks the load", result == "Failed")
	check("...and was left in place", store.data[KEY].lock.token == "x")

	store.data[KEY].lock.time = os.time() - 16 * 60
	local result2, session2 = core.Load(1, always)
	check(
		"an abandoned (15 min) lock is taken over",
		result2 == "Loaded" and session2 ~= nil and session2.data.gold == 7
	)
	if session2 then
		core.Release(session2)
	end

	-- A same-server lock left by a failed release save (no live session here) is stale.
	store.data[KEY].lock = { jobId = "job-A", time = os.time(), token = "old" }
	local result3, session3 = core.Load(1, always)
	check("this server's leftover lock does not block a later load", result3 == "Loaded")
	if session3 then
		core.Release(session3)
	end
end

-- 7. Leaving while loading ------------------------------------------------------------------
print("== left while loading ==")
do
	local store = newStore()
	local core = newCore(store)
	local present = true
	local result = nil
	task.spawn(function()
		result = core.Load(1, function(): boolean
			return present
		end)
	end)
	present = false -- leaves while the UpdateAsync is in flight
	task.wait(0.3)
	check("the load reports Left", result == "Left")
	check("the lock it took was given back", store.data[KEY] ~= nil and store.data[KEY].lock == nil)
	check("nothing stays registered", not core.AnyBusy())
end

-- 8. Saved-purchase capture (P0-2) ----------------------------------------------------------
print("== purchases count as saved only after a successful save ==")
do
	local store = newStore()
	local core = newCore(store)
	local _, session = core.Load(1, always)
	table.insert(session.data.purchases, "receipt-1")
	check("a recorded id is not saved yet", session.saved["receipt-1"] ~= true)
	store.failNext = 3 -- every attempt fails
	check("the save fails", core.Save(session, false) == false)
	check("after a failed save the id is still not saved", session.saved["receipt-1"] ~= true)
	check("a successful save marks it saved", core.Save(session, false) and session.saved["receipt-1"] == true)
	core.Release(session)

	local _, reloaded = core.Load(1, always)
	check("ids read at load count as saved", reloaded ~= nil and reloaded.saved["receipt-1"] == true)
	if reloaded then
		core.Release(reloaded)
	end
end

-- 9. In-memory mode ---------------------------------------------------------------------------
print("== in-memory (Studio) mode ==")
do
	local core = newCore(nil)
	local result, session = core.Load(1, always)
	check("loads a mock profile", result == "Loaded" and session ~= nil and session.mock)
	if session then
		table.insert(session.data.purchases, "receipt-mock")
		check("mock saves succeed and capture purchases", core.Save(session, false) and session.saved["receipt-mock"])
		check("mock release succeeds", core.Release(session))
	end
	check("registry empty", not core.AnyBusy())
end

print("")
if failures > 0 then
	print(`{failures} check(s) FAILED`)
	process.exit(1)
end
print("All session checks passed.")
