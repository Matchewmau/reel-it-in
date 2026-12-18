--!strict
-- Owner-only admin chat commands (AdminService). They work in live servers, so who counts
-- as an admin is decided only here, on the server, never by anything a client sends.
--
-- Type `/admin help` in chat. Commands act on your own save unless you add `@name`
-- (a player in the same server, by username or display name, prefix match).

local Admin = {}

-- Admins by UserId. Keep this list short. The live experience is group-owned (group
-- 425751972), so the developer's own account must be listed here: owning the place in
-- Studio does not make an account the group's owner.
Admin.UserIds = {
	4346809850, -- M0chiyaaaa (developer)
} :: { number }

-- The experience's owner is always an admin: the user who owns it, or for a group-owned
-- experience every member at or above GroupMinRank (255 = the group owner only).
-- Note: Studio can report CreatorType = User for a group-owned experience, so test the
-- group path on a live server (the server log says why an /admin was ignored).
Admin.IncludeOwner = true
Admin.GroupMinRank = 255

-- In Studio playtests every player is an admin, so test servers need no setup.
Admin.StudioEveryone = true

-- Chat alias. TextChatService sinks the message, so other players never see it.
Admin.Alias = "/admin"

-- One command per admin per this many seconds (a typo loop cannot spam DataStores or toasts).
Admin.CooldownSeconds = 0.5

-- DevService commands an admin may run on a live server. Left out on purpose: Receipt,
-- SetEntitlement and SetPolicy fake Robux purchases, passes and PolicyService answers;
-- they stay Studio-only through the DevCommand remote.
-- GrantBait caps: one grant, and the stack it can reach (the same 9999 the shops use).
Admin.MaxBaitGrant = 999
Admin.MaxBaitStack = 9999

Admin.LiveCommands = {
	GrantGold = true,
	GrantCreature = true,
	GrantBait = true,
	SetSlots = true,
	ClearPond = true,
	SetWeather = true,
	SetClock = true,
	SetTide = true,
	SetOffline = true,
} :: { [string]: boolean }

-- Retention build QA commands (Step 0, 2026-12-19; DevService runRetention). Live servers may
-- run these four: they touch one player's save (or start a Shoal, like SetWeather) and none is
-- Robux-related. SetWeekOffset stays Studio-only: it moves the Logbook week for the whole
-- server, out of step with every other server.
for _, command in { "StartShoal", "SetSecretPity", "CompleteGuide", "ResetPrompts" } do
	Admin.LiveCommands[command] = true
end
Admin.MaxZoneNameLength = 64 -- StartShoal: longer than any FishingZones part name
Admin.MaxSecretPityCasts = 100000 -- SetSecretPity: far above any pity threshold
Admin.MaxWeekOffset = 52 -- SetWeekOffset: a year either way
-- SetAway (welcome-back card QA, integration 2026-12-19): sets the ReturnAwaySeconds /
-- ReturnOfflineGold attributes TravelService writes on join. Studio only (not in LiveCommands):
-- the card would show an offline Gold figure the player was never paid.
Admin.MaxAwaySeconds = 30 * 86400 -- a month; the card only needs Onboarding.WelcomeBack.MinAwaySeconds (4 h)
Admin.MaxAwayGold = 1e12 -- the same ceiling as SetOffline

return Admin
