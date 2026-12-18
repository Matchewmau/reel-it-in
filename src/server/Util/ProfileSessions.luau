--!strict
-- Session-locked profile persistence: the DataStore lock and the per-UserId registry of
-- work in flight. DataService is the only user; this module is pure (every Roblox
-- dependency is injected through `Deps`), so tools/test/datasession.luau runs the real
-- code under Lune against a fake DataStore.
--
--   * The lock carries a per-session token (a GUID), not just the server's JobId. A save
--     writes only while the stored lock still carries its own token, so a save that is
--     still retrying after its session released (or after a newer session on this same
--     server took over) can never re-take the lock or overwrite newer data.
--   * `active` holds the live (or releasing) session per UserId on this server and `work`
--     counts its DataStore calls in flight. A new load for the same UserId (a rejoin to
--     this server) waits until both are clear, so it reads the old session's release save
--     instead of the last autosave. BindToClose waits on the same registry.
--   * A lock written by this server is treated as stale only when no session of that UserId
--     is live here (its release save failed); a lock from another server blocks the load
--     until it is older than `lockTimeout`.

export type Lock = { jobId: string, time: number, token: string? }
export type Envelope = { data: any?, lock: Lock? }

-- The subset of DataStore this module uses (a fake in tests).
export type StoreLike = {
	UpdateAsync: (self: any, key: string, transform: (any) -> any) -> any,
}

export type Deps = {
	store: StoreLike?, -- nil = in-memory profiles (Studio without saves)
	jobId: string,
	newToken: () -> string,
	now: () -> number, -- os.time: lock ages
	clock: () -> number, -- os.clock: waits and autosave timing
	wait: (seconds: number) -> (),
	warn: (message: string) -> (),
	defaultData: () -> any,
	-- Snapshot of whatever must be known to be on disk (DataService: the purchase ids),
	-- taken from the exact data a successful save wrote.
	capture: ((data: any) -> any)?,
	lockTimeout: number,
	loadAttempts: number,
	saveAttempts: number,
	loadRetryWait: (attempt: number, locked: boolean) -> number,
	saveRetryWait: (attempt: number) -> number,
	userWaitTimeout: number, -- max seconds a load waits for this UserId's previous session here
	userPollInterval: number,
}

export type Session = {
	userId: number,
	token: string,
	data: any,
	mock: boolean,
	released: boolean, -- a release (or abandon) started: no save may take the lock again
	lastSave: number, -- deps.clock() of the last save attempt
	saved: any?, -- deps.capture(data) as of the last successful save (or the load)
}

export type LoadResult = "Loaded" | "Left" | "Failed"

export type Core = {
	Load: (userId: number, isPresent: () -> boolean) -> (LoadResult, Session?),
	OpenMock: (userId: number) -> Session,
	Save: (session: Session, release: boolean) -> boolean,
	Release: (session: Session, beforeSave: (() -> ())?) -> boolean,
	Abandon: (session: Session) -> boolean,
	IsBusy: (userId: number) -> boolean,
	AnyBusy: () -> boolean,
	KeyFor: (userId: number) -> string,
}

local ProfileSessions = {}

function ProfileSessions.KeyFor(userId: number): string
	return "u_" .. userId
end

function ProfileSessions.new(deps: Deps): Core
	local active: { [number]: Session } = {}
	local work: { [number]: number } = {}

	local function begin(userId: number)
		work[userId] = (work[userId] or 0) + 1
	end

	local function finish(userId: number)
		local left = (work[userId] or 1) - 1
		if left > 0 then
			work[userId] = left
		else
			work[userId] = nil
		end
	end

	local function isBusy(userId: number): boolean
		return active[userId] ~= nil or work[userId] ~= nil
	end

	local function capture(data: any): any?
		local fn = deps.capture
		return if fn then fn(data) else nil
	end

	local function open(userId: number, token: string, data: any, mock: boolean): Session
		local session: Session = {
			userId = userId,
			token = token,
			data = data,
			mock = mock,
			released = false,
			lastSave = deps.clock(),
			saved = capture(data), -- what was just read is what is on disk
		}
		active[userId] = session
		return session
	end

	local function lockBlocksLoad(lock: Lock?, userId: number): boolean
		if active[userId] ~= nil then
			return true -- a session of this UserId is still live here (waited out, then gave up)
		end
		if type(lock) ~= "table" then
			return false
		end
		if type(lock.time) ~= "number" or deps.now() - lock.time >= deps.lockTimeout then
			return false -- abandoned
		end
		-- Written by this server: no session of this UserId is live here any more, so it is
		-- left over from a release save that failed. Anything else is another server's.
		return lock.jobId ~= deps.jobId
	end

	-- Clears the lock if it still carries `token`; the stored data is left as it is.
	local function releaseLock(userId: number, token: string): boolean
		local store = deps.store
		if not store then
			return true
		end
		local key = ProfileSessions.KeyFor(userId)
		for attempt = 1, deps.saveAttempts do
			local ok, err = pcall(function()
				store:UpdateAsync(key, function(old: any): any
					if type(old) ~= "table" or type(old.lock) ~= "table" or old.lock.token ~= token then
						return nil -- not ours (or already free): cancel the write
					end
					old.lock = nil
					return old
				end)
			end)
			if ok then
				return true
			end
			deps.warn(`[DataService] Lock release attempt {attempt} failed for {userId}: {err}`)
			if attempt < deps.saveAttempts then
				deps.wait(deps.saveRetryWait(attempt))
			end
		end
		return false
	end

	local core = {} :: Core

	core.KeyFor = ProfileSessions.KeyFor

	function core.IsBusy(userId: number): boolean
		return isBusy(userId)
	end

	function core.AnyBusy(): boolean
		return next(active) ~= nil or next(work) ~= nil
	end

	function core.OpenMock(userId: number): Session
		return open(userId, deps.newToken(), deps.defaultData(), true)
	end

	function core.Load(userId: number, isPresent: () -> boolean): (LoadResult, Session?)
		-- A rejoin to this server: let the previous session of this UserId finish releasing
		-- (and any save of it still in flight) before reading, or the load would read the
		-- last autosave and the next autosave would roll the release's data back.
		local deadline = deps.clock() + deps.userWaitTimeout
		while isBusy(userId) and deps.clock() < deadline do
			if not isPresent() then
				return "Left", nil
			end
			deps.wait(deps.userPollInterval)
		end
		if not isPresent() then
			return "Left", nil
		end

		local token = deps.newToken()
		local store = deps.store
		if not store then
			return "Loaded", open(userId, token, deps.defaultData(), true)
		end

		local key = ProfileSessions.KeyFor(userId)
		begin(userId)
		for attempt = 1, deps.loadAttempts do
			local locked = false
			local loaded: any = nil
			local ok, err = pcall(function()
				store:UpdateAsync(key, function(old: any): any
					local envelope: Envelope = if type(old) == "table" then old else {}
					if lockBlocksLoad(envelope.lock, userId) then
						locked = true
						loaded = nil
						return nil -- cancel the write
					end
					locked = false
					envelope.lock = { jobId = deps.jobId, time = deps.now(), token = token }
					envelope.data = envelope.data or deps.defaultData()
					loaded = envelope.data
					return envelope
				end)
			end)

			if ok and loaded ~= nil then
				if not isPresent() then
					-- Left while loading: give the lock back; the data was not touched.
					releaseLock(userId, token)
					finish(userId)
					return "Left", nil
				end
				local session = open(userId, token, loaded, false)
				finish(userId)
				return "Loaded", session
			end
			if not ok then
				deps.warn(`[DataService] Load attempt {attempt} failed for {userId}: {err}`)
			end
			if not isPresent() then
				finish(userId)
				return "Left", nil
			end
			if attempt < deps.loadAttempts then
				-- A foreign lock usually means the previous server is still saving.
				deps.wait(deps.loadRetryWait(attempt, locked))
			end
		end
		finish(userId)
		return "Failed", nil
	end

	function core.Save(session: Session, release: boolean): boolean
		if session.released and not release then
			return false -- the release owns the last write
		end
		session.lastSave = deps.clock()
		local store = deps.store
		if session.mock or not store then
			session.saved = capture(session.data)
			return true
		end

		local key = ProfileSessions.KeyFor(session.userId)
		local saved = false
		begin(session.userId)
		for attempt = 1, deps.saveAttempts do
			-- Re-checked before every attempt: a retry never runs after the release began.
			if session.released and not release then
				break
			end
			local lost = false
			local captured: any = nil
			local ok, err = pcall(function()
				store:UpdateAsync(key, function(old: any): any
					local envelope: Envelope = if type(old) == "table" then old else {}
					local lock = envelope.lock
					-- Only while the stored lock is this session's own: a released lock (nil)
					-- or one taken by another session (here or elsewhere) is never re-taken.
					if type(lock) ~= "table" or lock.token ~= session.token then
						lost = true
						return nil
					end
					lost = false
					envelope.data = session.data
					captured = capture(session.data)
					envelope.lock = if release
						then nil
						else { jobId = deps.jobId, time = deps.now(), token = session.token }
					return envelope
				end)
			end)
			if ok and not lost then
				saved = true
				session.saved = captured
				break
			end
			if ok and lost then
				deps.warn(`[DataService] Session lock for {session.userId} is no longer this session's - save skipped.`)
				break
			end
			deps.warn(`[DataService] Save attempt {attempt} failed for {session.userId}: {err}`)
			if attempt < deps.saveAttempts then
				deps.wait(deps.saveRetryWait(attempt))
			end
		end
		finish(session.userId)
		return saved
	end

	-- `beforeSave` runs first (synchronously; it may change the data) and must not yield for long.
	function core.Release(session: Session, beforeSave: (() -> ())?): boolean
		if session.released then
			return false
		end
		session.released = true
		begin(session.userId) -- keep the UserId busy through the callbacks as well
		if beforeSave then
			local ok, err = pcall(function()
				beforeSave()
			end)
			if not ok then
				deps.warn(`[DataService] Release callbacks failed for {session.userId}: {err}`)
			end
		end
		local saved = core.Save(session, true)
		if active[session.userId] == session then
			active[session.userId] = nil
		end
		finish(session.userId)
		return saved
	end

	-- Gives the lock back WITHOUT writing the session's data (a profile that failed to
	-- reconcile must not overwrite what is on disk).
	function core.Abandon(session: Session): boolean
		if session.released then
			return false
		end
		session.released = true
		begin(session.userId)
		local ok = if session.mock then true else releaseLock(session.userId, session.token)
		if active[session.userId] == session then
			active[session.userId] = nil
		end
		finish(session.userId)
		return ok
	end

	return core
end

return ProfileSessions
