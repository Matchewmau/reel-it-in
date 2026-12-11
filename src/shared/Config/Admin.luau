--!strict
-- Owner-only admin chat commands (AdminService). They work in live servers, so who counts
-- as an admin is decided only here, on the server, never by anything a client sends.
--
-- Type `/admin help` in chat. Commands act on your own save unless you add `@name`
-- (a player in the same server, by username or display name, prefix match).

local Admin = {}

-- Extra admins by UserId (for example a co-developer). Keep this list short.
Admin.UserIds = {} :: { number }

-- The experience's owner is always an admin: the user who owns it, or for a group-owned
-- experience every member at or above GroupMinRank (255 = the group owner only).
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
Admin.LiveCommands = {
	GrantGold = true,
	GrantCreature = true,
	SetSlots = true,
	ClearPond = true,
	SetWeather = true,
	SetClock = true,
	SetTide = true,
	SetOffline = true,
} :: { [string]: boolean }

return Admin
