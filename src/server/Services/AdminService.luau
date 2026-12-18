--!strict
-- Owner-only admin chat commands that also work in live servers.
--
-- Type `/admin help` in chat. The command is a TextChatCommand created here on the
-- server: TextChatService sinks the message (other players never see it) and fires
-- Triggered on the server, where the sender is checked against Config/Admin. A client
-- cannot make itself an admin: nothing it sends is trusted beyond the chat text.
--
-- Every command runs through DevService.Run(target, command, options, live = true), so
-- the live list is Admin.LiveCommands and live Gold grants are not counted as earned.
-- Each use is printed to the server log ("[Admin] ...", Developer Console > Server) and
-- Gold grants fire the AdminGrant event (Economy dashboard SKU "AdminGrant"). A player
-- whose save an admin changes gets a toast saying so.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Admin = require(Shared.Config.Admin)
local Creatures = require(Shared.Config.Creatures)
local Baits = require(Shared.Config.Baits)
local Mutations = require(Shared.Config.Mutations)
local Format = require(Shared.Util.Format)
local Biomes = require(Shared.Config.Biomes) -- retention QA: secretpity <biome>

local DevService = require(script.Parent.DevService)

local AdminService = {}

type Built = { command: string, options: { [string]: any }, describe: string }

local HELP = "Admin: gold <amount> | fish <species> [weight x] [mutation[+mutation]] [slot] | bait <id> [amount] | slots <n> | clearpond"
	.. " | weather <Clear/Rain/Storm> [seconds] | clock <hour> | tide <level> [pearls] | offline <gold>."
	.. " Add @name to target another player. Amounts take k / m / b / t."

local SUFFIX: { [string]: number } = { k = 1e3, m = 1e6, b = 1e9, t = 1e12 }
local WEATHER = { "Clear", "Rain", "Storm" }

-- Retention build QA (Step 0, 2026-12-19): sent as a second help line.
local HELP_RETENTION = "QA: shoal <zone> | secretpity <biome> <casts> | completeguide | resetprompts"
	.. " | weekoffset <weeks> | away <time: 5h, 90m, 3600> [gold] (last two Studio only)."

local admins: { [Player]: boolean } = {}
local lastCommandAt: { [Player]: number } = {}

local function notify(player: Player, text: string, kind: string)
	Net.Event("Notify"):FireClient(player, text, kind)
end

-- "1.5m" -> 1500000, "2e6" -> 2000000, "250" -> 250. nil when it is not a finite number
-- (Luau's tonumber accepts "nan", "inf" and "1e999").
local function parseNumber(token: string?): number?
	if not token then
		return nil
	end
	local lower = string.lower(token)
	local direct = tonumber(lower)
	if direct then
		return if direct == direct and math.abs(direct) ~= math.huge then direct else nil
	end
	local body, suffix = string.match(lower, "^([%d%.]+)([kmbt])$")
	if body and suffix then
		local value = tonumber(body)
		if value then
			return value * SUFFIX[suffix]
		end
	end
	return nil
end

-- Case-insensitive match against a list of ids; spaces and dashes in the input are ignored.
local function matchId(token: string?, ids: { string }): string?
	if not token then
		return nil
	end
	local wanted = string.lower((string.gsub(token, "[%s%-_]", "")))
	for _, id in ids do
		if string.lower(id) == wanted then
			return id
		end
	end
	return nil
end

local speciesIds: { string } = {}
for _, species in Creatures.List do
	table.insert(speciesIds, species.id)
end
local baitIds: { string } = {}
for _, baitId in Baits.DisplayOrder do
	table.insert(baitIds, baitId)
end
local mutationIds: { string } = {}
for id in Mutations.Defs do
	table.insert(mutationIds, id)
end
local biomeIds: { string } = {}
for _, biome in Biomes.Order do
	table.insert(biomeIds, biome)
end

-- A player in this server by username or display name: exact first, then a unique prefix.
local function findPlayer(query: string): (Player?, string?)
	local wanted = string.lower(query)
	local matches: { Player } = {}
	for _, other in Players:GetPlayers() do
		local name, display = string.lower(other.Name), string.lower(other.DisplayName)
		if name == wanted or display == wanted then
			return other, nil
		end
		if string.sub(name, 1, #wanted) == wanted or string.sub(display, 1, #wanted) == wanted then
			table.insert(matches, other)
		end
	end
	if #matches == 1 then
		return matches[1], nil
	elseif #matches > 1 then
		return nil, `More than one player matches "@{query}".`
	end
	return nil, `No player "@{query}" in this server.`
end

-- Retention build QA subcommands (Step 0); build() falls through to this.
local function buildRetention(sub: string, args: { string }): (Built?, string?)
	if sub == "shoal" then
		local zone = args[1]
		if not zone then
			return nil, "Usage: shoal <zone>, e.g. shoal Abyss"
		end
		return {
			command = "StartShoal",
			options = { zone = zone },
			describe = `Shoal at {zone} (whole server)`,
		},
			nil
	elseif sub == "secretpity" then
		local biome = matchId(args[1], biomeIds)
		local casts = parseNumber(args[2])
		if not biome or not casts then
			return nil, `Usage: secretpity <{table.concat(biomeIds, "/")}> <casts>`
		end
		return {
			command = "SetSecretPity",
			options = { biome = biome, casts = casts },
			describe = `{biome} Secret pity at {casts} casts`,
		},
			nil
	elseif sub == "completeguide" then
		return { command = "CompleteGuide", options = {}, describe = "guide completed (no rewards)" }, nil
	elseif sub == "resetprompts" then
		return { command = "ResetPrompts", options = {}, describe = "social prompts reset" }, nil
	elseif sub == "weekoffset" then
		local weeks = parseNumber(args[1])
		if not weeks then
			return nil, "Usage: weekoffset <weeks>"
		end
		return {
			command = "SetWeekOffset",
			options = { weeks = weeks },
			describe = `Logbook week offset {weeks} (whole server)`,
		},
			nil
	elseif sub == "away" then
		-- "5h", "90m", "45s", "2d" or plain seconds; the welcome-back card needs 4 h or more.
		local amount, unit = string.match(string.lower(args[1] or ""), "^([%d%.]+)([smhd]?)$")
		local value = if amount then tonumber(amount) else nil
		if not value then
			return nil, "Usage: away <time: 5h, 90m, 3600> [gold]"
		end
		local unitSeconds = if unit == "d" then 86400 elseif unit == "h" then 3600 elseif unit == "m" then 60 else 1
		local seconds = math.floor(value * unitSeconds)
		local gold = parseNumber(args[2])
		if args[2] and not gold then
			return nil, "Usage: away <time: 5h, 90m, 3600> [gold]"
		end
		return {
			command = "SetAway",
			options = { seconds = seconds, gold = gold },
			describe = if gold
				then `away {seconds} s with {Format.Number(gold)} offline Gold (card only)`
				else `away {seconds} s (card only)`,
		},
			nil
	end
	return nil, `Unknown admin command "{sub}". Type {Admin.Alias} help`
end

-- Chat words after the subcommand -> a DevService command, or an error to show.
local function build(sub: string, args: { string }): (Built?, string?)
	if sub == "gold" then
		local amount = parseNumber(args[1])
		if not amount then
			return nil, "Usage: gold <amount>, e.g. gold 1m"
		end
		return { command = "GrantGold", options = { amount = amount }, describe = `+{Format.Number(amount)} Gold` }, nil
	elseif sub == "fish" then
		local speciesId = matchId(args[1], speciesIds)
		if not speciesId then
			return nil,
				"Usage: fish <species> [weight x] [mutation[+mutation...]] [slot], e.g. fish AbyssalAngler 8 Golden+VoidTouched 1"
		end
		local ratio = parseNumber(args[2]) or 1
		-- Stacked mutations (2026-12-18): "Golden+VoidTouched"; DevService validates the list again.
		local mutations: { string } = {}
		if args[3] then
			for token in string.gmatch(args[3], "[^%+]+") do
				local found = matchId(token, mutationIds)
				if not found then
					return nil, `Unknown mutation "{token}". Try: {table.concat(mutationIds, ", ")} (join with +)`
				end
				table.insert(mutations, found)
			end
		end
		local slot = parseNumber(args[4])
		local species = Creatures.Get(speciesId)
		local label = if species then species.name else speciesId
		local mutationText = if #mutations > 0 then table.concat(mutations, "+") else "Normal"
		return {
			command = "GrantCreature",
			options = { speciesId = speciesId, ratio = ratio, mutations = mutations, slot = slot },
			describe = `{label} ({ratio}x, {mutationText})` .. (if slot then ` in slot {slot}` else ""),
		},
			nil
	elseif sub == "bait" then
		local baitId = matchId(args[1], baitIds)
		if not baitId then
			return nil, `Usage: bait <id> [amount]. Baits: {table.concat(baitIds, ", ")}`
		end
		local amount = parseNumber(args[2]) or 5
		local def = Baits.Get(baitId)
		return {
			command = "GrantBait",
			options = { baitId = baitId, amount = amount },
			describe = `{amount} x {if def then def.name else baitId}`,
		},
			nil
	elseif sub == "slots" then
		local slots = parseNumber(args[1])
		if not slots then
			return nil, "Usage: slots <n>"
		end
		return { command = "SetSlots", options = { slots = slots }, describe = `{slots} Gold slots` }, nil
	elseif sub == "clearpond" then
		return { command = "ClearPond", options = {}, describe = "pond cleared" }, nil
	elseif sub == "weather" then
		local weather = matchId(args[1], WEATHER)
		if not weather then
			return nil, "Usage: weather <Clear/Rain/Storm> [seconds]"
		end
		local seconds = parseNumber(args[2]) or 300
		return {
			command = "SetWeather",
			options = { weather = weather, duration = seconds },
			describe = `{weather} for {seconds} s (whole server)`,
		},
			nil
	elseif sub == "clock" then
		local hours = parseNumber(args[1])
		if not hours then
			return nil, "Usage: clock <hour 0-24>"
		end
		return { command = "SetClock", options = { hours = hours }, describe = `clock {hours}:00 (whole server)` }, nil
	elseif sub == "tide" then
		local level = parseNumber(args[1])
		if not level then
			return nil, "Usage: tide <level> [pearls]"
		end
		local pearls = parseNumber(args[2])
		return {
			command = "SetTide",
			options = { level = level, pearls = pearls },
			describe = `Tide {level}` .. (if pearls then `, {pearls} Pearls` else ""),
		},
			nil
	elseif sub == "offline" then
		local gold = parseNumber(args[1])
		if not gold then
			return nil, "Usage: offline <gold>"
		end
		return {
			command = "SetOffline",
			options = { gold = gold },
			describe = `offline payout of {Format.Number(gold)} Gold`,
		},
			nil
	end
	return buildRetention(sub, args)
end

local function onCommand(source: TextSource, text: string)
	local player = Players:GetPlayerByUserId(source.UserId)
	if not player then
		return
	end
	local now = os.clock()
	if not admins[player] then
		-- Not an admin: the message is sunk and the player sees nothing. The server log says
		-- why (rate-limited like commands), so a misconfigured owner is easy to spot.
		if now - (lastCommandAt[player] or 0) >= Admin.CooldownSeconds then
			lastCommandAt[player] = now
			print(
				`[Admin] ignored {Admin.Alias} from {player.Name} ({player.UserId}): not an admin`
					.. ` (experience owner: {tostring(game.CreatorType)} {game.CreatorId}; add the UserId to Config/Admin)`
			)
		end
		return
	end
	if now - (lastCommandAt[player] or 0) < Admin.CooldownSeconds then
		notify(player, "Slow down!", "bad")
		return
	end
	lastCommandAt[player] = now

	local words: { string } = {}
	local targetQuery: string? = nil
	for word in string.gmatch(text, "%S+") do
		if string.sub(word, 1, 1) == "@" and #word > 1 then
			targetQuery = string.sub(word, 2)
		else
			table.insert(words, word)
		end
	end
	-- words[1] is the alias itself.
	local sub = string.lower(words[2] or "help")
	if sub == "help" then
		notify(player, HELP, "info")
		notify(player, HELP_RETENTION, "info")
		return
	end

	local target = player
	if targetQuery then
		local found, err = findPlayer(targetQuery)
		if not found then
			notify(player, err or "No such player.", "bad")
			return
		end
		target = found
	end

	local built, usage = build(sub, { words[3], words[4], words[5], words[6] })
	if not built then
		notify(player, usage or HELP, "bad")
		return
	end

	local result = DevService.Run(target, built.command, built.options, true, player.UserId)
	local who = if target == player then "you" else target.Name
	print(
		`[Admin] {player.Name} ({player.UserId}) -> {target.Name} ({target.UserId}): {text} -> {if result.ok
			then "ok"
			else tostring(result.error)}`
	)
	if result.ok then
		notify(player, `Admin: {built.describe} for {who}.`, "good")
		if target ~= player then
			notify(target, `An admin changed your game: {built.describe}.`, "info")
		end
	else
		notify(player, `Admin: {tostring(result.error)}`, "bad")
	end
end

-- Server-side only. Yields for a group-owned experience (role lookup), so it runs per player
-- in its own thread; until it answers the player is not an admin.
local function isAdmin(player: Player): boolean
	if Admin.StudioEveryone and RunService:IsStudio() then
		return true
	end
	if table.find(Admin.UserIds, player.UserId) then
		return true
	end
	if not Admin.IncludeOwner or game.CreatorId == 0 then
		return false
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, roles = pcall(function()
		return GroupService:GetRolesInGroupAsync(player.UserId, game.CreatorId)
	end)
	if not ok or type(roles) ~= "table" or not roles.IsMember then
		return false
	end
	for _, role in roles.Roles or {} do
		if type(role) == "table" and type(role.Rank) == "number" and role.Rank >= Admin.GroupMinRank then
			return true
		end
	end
	return false
end

local function onPlayerAdded(player: Player)
	task.spawn(function()
		local allowed = isAdmin(player)
		if player.Parent then
			if allowed then
				admins[player] = true
				print(`[Admin] {player.Name} ({player.UserId}) is an admin on this server`)
			end
		end
	end)
end

function AdminService.Init() end

function AdminService.Start()
	if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
		warn("[Admin] Admin chat commands need TextChatService (Workspace chat version); they are off.")
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "ReelItInAdmin"
	command.PrimaryAlias = Admin.Alias
	-- Non-admins should not see it suggested while typing; older engines lack the property.
	pcall(function()
		(command :: any).AutocompleteVisible = false
	end)
	command.Parent = TextChatService:FindFirstChild("TextChatCommands") or TextChatService
	command.Triggered:Connect(onCommand)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		admins[player] = nil
		lastCommandAt[player] = nil
	end)
end

return AdminService
