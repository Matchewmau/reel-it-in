-- Presence gate test (Config/Onboarding IsPresent / WaitForPresence; retention plan F2): the REAL
-- module under the harness with a fake Player.Presence. Lune's Enum has no PlayerPresence, so the
-- test hands the module an Enum whose PlayerPresence has a `Connected` item and one other state
-- (the gate only ever compares with Connected). What a real pre-roll ad does is checked on the
-- published place (steps in research_notes/Build/headless_tests.md).
--
--   lune run tools/test/presence.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local roblox = require("@lune/roblox")
local Harness = require("./harness")
local check, section = Harness.check, Harness.section

local h = Harness.new({ timeScale = 0.02 })
local realEnum = (roblox :: any).Enum
local CONNECTED = newproxy() -- stand-ins for EnumItems
local LOADING = newproxy()
h.env.Enum = setmetatable({ PlayerPresence = { Connected = CONNECTED, Loading = LOADING } }, {
	__index = function(_, key: string): any
		return realEnum[key]
	end,
})

local Onboarding = h.Require("src/shared/Config/Onboarding.luau")
local cfg = Onboarding.Presence
-- Scheduler slack: each scaled wait overshoots by a little real time, which the time scale turns
-- into game time (about 0.02 game s per poll here).
local SLACK = 1.5

section("IsPresent")
local p = h.newPlayer(6001)
h.addPlayer(p)
check("no Presence property (Studio, older engine): present (fails open)", Onboarding.IsPresent(p) == true)
p.Presence = LOADING
check("Presence = a pre-roll / loading state: not present", Onboarding.IsPresent(p) == false)
p.Presence = CONNECTED
check("Presence = Connected: present", Onboarding.IsPresent(p) == true)
local throwing = setmetatable({}, {
	__index = function(_, key: string): any
		if key == "Presence" then
			error("Presence is not a valid member of Player")
		end
		return nil
	end,
})
check("reading Presence throws: present (fails open)", Onboarding.IsPresent(throwing :: any) == true)

section("WaitForPresence")
local function timed(fn: () -> boolean): (boolean, number)
	local start = h.os.clock()
	local result = fn()
	return result, h.os.clock() - start
end

do
	local q = h.newPlayer(6002)
	h.addPlayer(q)
	q.Presence = CONNECTED
	local result, took = timed(function(): boolean
		return Onboarding.WaitForPresence(q)
	end)
	check(`already present: true at once ({took} s)`, result == true and took < cfg.PollSeconds)
end

do
	local q = h.newPlayer(6003)
	h.addPlayer(q)
	q.Presence = LOADING
	h.task.delay(15, function()
		q.Presence = CONNECTED -- a 15 s pre-roll ad ends
	end)
	local result, took = timed(function(): boolean
		return Onboarding.WaitForPresence(q)
	end)
	check(
		`ad ends after 15 s: true on the next poll ({string.format("%.2f", took)} s)`,
		result == true and took >= 15 and took <= 15 + cfg.PollSeconds + SLACK
	)
end

do
	local q = h.newPlayer(6004)
	h.addPlayer(q)
	q.Presence = LOADING
	local result, took = timed(function(): boolean
		return Onboarding.WaitForPresence(q, 6)
	end)
	check(
		`never present: false at the timeout ({string.format("%.2f", took)} s of 6)`,
		result == false and took >= 6 and took < 6 + cfg.PollSeconds + SLACK
	)
	check(
		`the default timeout is {cfg.WaitTimeoutSeconds} s (a server thread never waits forever)`,
		cfg.WaitTimeoutSeconds > 0 and cfg.WaitTimeoutSeconds < math.huge
	)
end

do
	local q = h.newPlayer(6005)
	h.addPlayer(q)
	q.Presence = LOADING
	h.task.delay(4, function()
		h.removePlayer(q)
	end)
	local result, took = timed(function(): boolean
		return Onboarding.WaitForPresence(q, math.huge)
	end)
	check(
		`leaves during the ad (no timeout): false right after ({string.format("%.2f", took)} s)`,
		result == false and took < 4 + cfg.PollSeconds + SLACK
	)
end

do
	local q = h.newPlayer(6006)
	q.Presence = CONNECTED -- never parented: already gone
	check("present but no longer in the game: false", Onboarding.WaitForPresence(q) == false)
	local r = h.newPlayer(6007) -- no Presence property, gone
	check("fail-open player who already left: false", Onboarding.WaitForPresence(r) == false)
end

Harness.finish("presence")
