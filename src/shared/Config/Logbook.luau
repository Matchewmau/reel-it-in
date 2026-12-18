--!strict
-- F3 Angler's Logbook (retention build plan, Group C): a free weekly goal board and a 30-page
-- track over a 4-week season.
--
-- What the player sees. Each week (Saturday 14:00 UTC, the update beat: Seasons.Anchor) five
-- weekly goals appear. Completing a daily quest stamps 100, a weekly goal 300. Every 240 stamps
-- fills a page; pages pay income-scaled Gold and Common-Rare bait, three pages pay the season's
-- cosmetic pieces (bobber, line, pond trim), pages 10 / 20 / 30 add Amethyst Lures, and page 30
-- pays the season title. After page 30, bonus pages pay bait only.
--
-- Policy (plan section 3 and 1.4, ICO standard 13):
--   * free only: no premium track, no skips, nothing sold;
--   * no streaks: a missed day or week costs nothing already earned; stamps stay until the
--     season ends; unfinished weekly goals are simply replaced by next week's;
--   * season rewards return: themes cycle (`Themes`), so every season's title and pieces come
--     back every #Themes seasons (12 weeks); nothing is ever permanently unobtainable;
--   * the countdowns are a fixed published schedule (Seasons.Anchor) and never point at a
--     purchase.
--
-- Pacing (the plan's "~3 play days a week" target). On an active day a player finishes the three
-- dailies (300 stamps) and, say, one weekly (300): 600 a day. 30 pages x 240 = 7,200 stamps =
-- 12 active days = 3 a week over the 4 weeks. (Plan: 250 a page, 7,500, which needed 12.5 days and
-- left a 3-day-a-week player on page 28.8; 240 makes "3 days a week" exactly enough.) A 7-day
-- player finishes in ~2 weeks and keeps earning bonus-page bait. economy.luau 7c asserts the
-- 10-16 active-day band.
--
-- Pure module: no Player, no services. Shared by LogbookService, UI/LogbookPage, Group B's
-- GoalTracker (Logbook.NextGoal) and the sims.

local Types = require(script.Parent.Parent.Types)
local Rarities = require(script.Parent.Rarities)
local Seasons = require(script.Parent.Seasons)
local Baits = require(script.Parent.Baits)

type Rarity = Types.Rarity

local WEEK = 7 * 24 * 60 * 60

local Logbook = {}

-- Calendar -------------------------------------------------------------------------------------

Logbook.WeekSeconds = WEEK
Logbook.WeekAnchor = Seasons.Anchor -- Saturday 14:00 UTC, the update beat
Logbook.WeeksPerSeason = 4 -- 28 days: the Roblox D8-28 window (plan F3)
Logbook.SeasonSeconds = Logbook.WeeksPerSeason * WEEK

-- Stamps and pages -----------------------------------------------------------------------------

Logbook.WeeklyCount = 5
Logbook.StampsPerDaily = 100 -- every daily quest completed (QuestReward kind "Daily")
Logbook.StampsPerWeekly = 300
Logbook.Pages = 30
Logbook.StampsPerPage = 240 -- plan: 250 (see the header: 240 makes 3 days a week exactly enough)

-- Page Gold, like the dailies: max(flat, pond income x seconds), live Gold multiplier applied (an
-- activity source, as quests are). 30 s (plan: 45): the plan's 45 s plus the Expeditions moved the
-- guided sim's slot 8 from 2.26 h to 2.06 h (seed 3), a thin margin over the 2 h target; 30 pages x
-- 30 s = 15 min of income a season. economy.luau 7c bounds it (Logbook alone <= 5% of 28 short
-- sessions' pond income; Logbook + ladder + dailies <= 15% at the guided sim's session length).
Logbook.PageGold = { flat = 5_000, incomeSeconds = 30 } -- plan: 45

-- Page bait: a three-page cycle of Common x10 / Uncommon x5 / Rare x3, alternating River (odd
-- pages) and Abyss (even pages) bait so both waters are covered. Common-Rare only (plan rule).
Logbook.PageBait = {
	Freshwater = { Common = "Earthworm", Uncommon = "MayflyNymph", Rare = "GlowingFirefly" },
	Saltwater = { Common = "KrillPaste", Uncommon = "SandFlea", Rare = "SquidInkCapsule" },
}
Logbook.PageBaitAmount = { Common = 10, Uncommon = 5, Rare = 3 }

-- Chase bait on pages 10 / 20 / 30: 6 Amethyst Lures a season (~0.2 a play day), far under the
-- crate's ~7.8 an hour, so economy.luau's SUPPLY_CEILING is not at risk (checked in 7c).
Logbook.ChaseBaitPages = { [10] = "AmethystLure", [20] = "AmethystLure", [30] = "AmethystLure" }
Logbook.ChaseBaitAmount = 2

-- After page 30: every StampsPerPage more stamps pays bait only (no Gold, no cosmetics).
Logbook.BonusPageBait = { Freshwater = "GlowingFirefly", Saltwater = "SquidInkCapsule" }
Logbook.BonusPageAmount = 3

-- Which page pays which of the season's three pieces (and the title on the last page).
Logbook.CosmeticPages = { [8] = "Bobber", [16] = "Line", [24] = "PondTrim" }
Logbook.TitlePage = 30

-- Season themes (cycle forever: season n uses Themes[((n - 1) % #Themes) + 1]) --------------------

export type CosmeticKind = "Bobber" | "Line" | "PondTrim"
export type CosmeticDef = {
	id: string,
	kind: CosmeticKind,
	name: string,
	colors: { Color3 }, -- for the renderer (not built yet: handoff) and the page swatch
}
export type ThemeDef = {
	id: string,
	name: string, -- "Mistwater Log"
	titleId: string, -- Config/Titles (source kind "Logbook")
	cosmetics: { [string]: string }, -- CosmeticKind -> cosmetic id
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Logbook.Cosmetics = {
	{
		id = "MistBobber",
		kind = "Bobber",
		name = "Mistglass Bobber",
		colors = { rgb(200, 236, 240), rgb(120, 190, 210) },
	},
	{ id = "MistLine", kind = "Line", name = "Mist-Silk Line", colors = { rgb(214, 244, 248) } },
	{
		id = "MistTrim",
		kind = "PondTrim",
		name = "Reedmist Pond Trim",
		colors = { rgb(150, 200, 170), rgb(220, 240, 236) },
	},
	{ id = "SunBobber", kind = "Bobber", name = "Sunwake Bobber", colors = { rgb(255, 214, 140), rgb(240, 150, 80) } },
	{ id = "SunLine", kind = "Line", name = "Sunwake Line", colors = { rgb(255, 226, 170) } },
	{
		id = "SunTrim",
		kind = "PondTrim",
		name = "Driftwood Sun Trim",
		colors = { rgb(196, 150, 100), rgb(255, 214, 140) },
	},
	{
		id = "FrostBobber",
		kind = "Bobber",
		name = "Frostcurrent Bobber",
		colors = { rgb(180, 220, 255), rgb(110, 150, 230) },
	},
	{ id = "FrostLine", kind = "Line", name = "Frostcurrent Line", colors = { rgb(200, 230, 255) } },
	{
		id = "FrostTrim",
		kind = "PondTrim",
		name = "Rime Stone Trim",
		colors = { rgb(170, 190, 210), rgb(230, 244, 255) },
	},
} :: { CosmeticDef }

Logbook.Themes = {
	{
		id = "Mistwater",
		name = "Mistwater Log",
		titleId = "MistwaterChronicler",
		cosmetics = { Bobber = "MistBobber", Line = "MistLine", PondTrim = "MistTrim" },
	},
	{
		id = "Sunwake",
		name = "Sunwake Log",
		titleId = "SunwakeChronicler",
		cosmetics = { Bobber = "SunBobber", Line = "SunLine", PondTrim = "SunTrim" },
	},
	{
		id = "Frostcurrent",
		name = "Frostcurrent Log",
		titleId = "FrostcurrentChronicler",
		cosmetics = { Bobber = "FrostBobber", Line = "FrostLine", PondTrim = "FrostTrim" },
	},
} :: { ThemeDef }

local cosmeticById: { [string]: CosmeticDef } = {}
for _, def in Logbook.Cosmetics do
	assert(cosmeticById[def.id] == nil, `Logbook: duplicate cosmetic {def.id}`)
	cosmeticById[def.id] = def
end
for _, theme in Logbook.Themes do
	for kind, id in theme.cosmetics do
		local def = cosmeticById[id]
		assert(def ~= nil and def.kind == kind, `Logbook: theme {theme.id} {kind} is not a {kind}`)
	end
end

function Logbook.GetCosmetic(id: string): CosmeticDef?
	return cosmeticById[id]
end

-- Weekly goals ---------------------------------------------------------------------------------

-- Filters reuse Quests' shapes (biome, minRarity, mutated, minRatio) plus weather, night,
-- withFriend (a friend or party member in the server: Player attribute FriendBonusPct > 0; no
-- invite, no chat needed) and seasonal (the species is a rotating one, Config/Seasons).
export type WeeklyFilter = {
	biome: string?,
	minRarity: Rarity?,
	mutated: boolean?,
	minRatio: number?,
	weather: { string }?,
	night: boolean?,
	withFriend: boolean?,
	seasonal: boolean?,
}

export type WeeklyDef = {
	id: string,
	title: string,
	event: string, -- a GameEvents name
	goal: number,
	filter: WeeklyFilter?,
	requires: string?, -- a feature flag in Logbook.Enabled that must be on (e.g. "Shoals")
}

-- Features some goals need. Shoal Runs (F4, ShoalService fires ShoalCatch) shipped with the
-- retention build, so the Shoal goal is in the roll; set false to pull it (e.g. with
-- Shoals.Enabled = false). The sims never progress it (no shoals modelled): conservative.
Logbook.Enabled = {
	Shoals = true,
}

-- Sized for three play sessions a week (~240 landed catches at the guided sim's pace): each goal
-- is a share of that week, so three days clear most of them and a 7-day player clears them all.
-- (A first draft at a third of these sizes was 99% done in the guided sim: no effort at all.)
-- All of them count only validated server events.
Logbook.WeeklyPool = {
	{
		id = "WeeklyWeather",
		title = "Catch 10 fish in Rain or a Storm",
		event = "Catch",
		goal = 10,
		filter = { weather = { "Rain", "Storm" } },
	},
	{
		id = "WeeklyRare",
		title = "Catch 40 Rare or better",
		event = "Catch",
		goal = 40,
		filter = { minRarity = "Rare" },
	},
	{
		id = "WeeklyMutated",
		title = "Catch 8 mutated fish",
		event = "Catch",
		goal = 8,
		filter = { mutated = true },
	},
	{
		id = "WeeklySeasonal",
		title = "Catch this week's seasonal fish",
		event = "Catch",
		goal = 1,
		filter = { seasonal = true },
	},
	{
		id = "WeeklyFriend",
		title = "Land 10 fish while a friend or party member is here",
		event = "Catch",
		goal = 10,
		filter = { withFriend = true },
	},
	{
		id = "WeeklyHeavy",
		title = "Land 10 fish at 3x weight or more",
		event = "Catch",
		goal = 10,
		filter = { minRatio = 3 },
	},
	{
		id = "WeeklyNight",
		title = "Catch 50 fish at night",
		event = "Catch",
		goal = 50,
		filter = { night = true },
	},
	{
		id = "WeeklyRiver",
		title = "Catch 80 fish in the River",
		event = "Catch",
		goal = 80,
		filter = { biome = "Freshwater" },
	},
	{
		id = "WeeklyAbyss",
		title = "Catch 80 fish in the Abyss",
		event = "Catch",
		goal = 80,
		filter = { biome = "Saltwater" },
	},
	{
		id = "WeeklyPerfect",
		title = "Land 25 Perfect catches",
		event = "PerfectCatch",
		goal = 25,
	},
	{
		id = "WeeklyEpic",
		title = "Catch 5 Epic or better",
		event = "Catch",
		goal = 5,
		filter = { minRarity = "Epic" },
	},
	{
		id = "WeeklyShoal",
		title = "Help fill a Shoal",
		event = "ShoalCatch",
		goal = 5,
		requires = "Shoals",
	},
} :: { WeeklyDef }

-- Fixed seed for the weekly roll (any constant; changing it changes every published week).
Logbook.WeeklySeed = 7_331

local weeklyById: { [string]: WeeklyDef } = {}
for _, def in Logbook.WeeklyPool do
	assert(weeklyById[def.id] == nil, `Logbook: duplicate weekly goal {def.id}`)
	assert(def.goal >= 1, `Logbook: weekly goal {def.id} needs a goal`)
	weeklyById[def.id] = def
end

function Logbook.GetWeekly(id: string): WeeklyDef?
	return weeklyById[id]
end

local function enabled(def: WeeklyDef): boolean
	local flag = def.requires
	return flag == nil or (Logbook.Enabled :: { [string]: boolean })[flag] == true
end

-- The week's goals: WeeklyCount distinct goals from the enabled pool, drawn with a Random seeded
-- by the week number (as Baits.Merchant does per rotation), so every server shows the same board.
function Logbook.WeeklyGoals(week: number): { WeeklyDef }
	local pool: { WeeklyDef } = {}
	for _, def in Logbook.WeeklyPool do
		if enabled(def) then
			table.insert(pool, def)
		end
	end
	local rng = Random.new(week * 1_000_003 + Logbook.WeeklySeed)
	local picked: { WeeklyDef } = {}
	for _ = 1, math.min(Logbook.WeeklyCount, #pool) do
		table.insert(picked, table.remove(pool, rng:NextInteger(1, #pool)) :: WeeklyDef)
	end
	return picked
end

local function rarityOrder(value: any): number
	for _, rarity: Rarity in Rarities.Order do
		if rarity == value then
			return Rarities.Info[rarity].order
		end
	end
	return 0
end

export type GoalEnv = {
	weather: string,
	night: boolean,
	withFriend: boolean,
}

-- Does an event's context satisfy a weekly goal's filter? Context comes from the server's own
-- GameEvents (never a client); `env` is the server's weather, clock and the player's friend state.
function Logbook.Matches(def: WeeklyDef, context: { [string]: any }, env: GoalEnv): boolean
	local filter = def.filter
	if not filter then
		return true
	end
	if filter.biome and context.biome ~= filter.biome then
		return false
	end
	if filter.minRarity and rarityOrder(context.rarity) < Rarities.Get(filter.minRarity).order then
		return false
	end
	if filter.mutated and (context.mutation == nil or context.mutation == "Normal") then
		return false
	end
	if filter.minRatio and (type(context.ratio) ~= "number" or context.ratio < filter.minRatio) then
		return false
	end
	if filter.weather and not table.find(filter.weather, env.weather) then
		return false
	end
	if filter.night and not env.night then
		return false
	end
	if filter.withFriend and not env.withFriend then
		return false
	end
	if filter.seasonal and not (type(context.speciesId) == "string" and Seasons.IsRotating(context.speciesId)) then
		return false
	end
	return true
end

-- Calendar helpers -----------------------------------------------------------------------------

-- Week number at `now` (UTC epoch seconds; 1 = the week starting at the anchor).
function Logbook.WeekOf(now: number): number
	return (now - Logbook.WeekAnchor) // WEEK + 1
end

function Logbook.SeasonOfWeek(week: number): number
	return (week - 1) // Logbook.WeeksPerSeason + 1
end

-- When week `week` ends (UTC epoch seconds).
function Logbook.WeekEndsAt(week: number): number
	return Logbook.WeekAnchor + week * WEEK
end

function Logbook.SeasonEndsAt(season: number): number
	return Logbook.WeekAnchor + season * Logbook.SeasonSeconds
end

-- 1-4: the week's place in its season.
function Logbook.WeekInSeason(week: number): number
	return (week - 1) % Logbook.WeeksPerSeason + 1
end

function Logbook.ThemeOf(season: number): ThemeDef
	return Logbook.Themes[(math.max(1, season) - 1) % #Logbook.Themes + 1]
end

-- Pages ----------------------------------------------------------------------------------------

export type PageReward = {
	page: number,
	bonus: boolean, -- past the last page: bait only
	gold: { flat: number, incomeSeconds: number }?,
	bait: { id: string, amount: number }?,
	chaseBait: { id: string, amount: number }?,
	cosmeticId: string?,
	titleId: string?,
}

function Logbook.PagesFor(stamps: number): number
	return math.max(0, stamps) // Logbook.StampsPerPage
end

-- What page `page` of season `season` pays.
function Logbook.PageReward(page: number, season: number): PageReward
	local water = if page % 2 == 1 then "Freshwater" else "Saltwater"
	if page > Logbook.Pages then
		return {
			page = page,
			bonus = true,
			bait = { id = (Logbook.BonusPageBait :: { [string]: string })[water], amount = Logbook.BonusPageAmount },
		}
	end
	local tier = ({ "Common", "Uncommon", "Rare" })[(page - 1) % 3 + 1]
	local baitIds = (Logbook.PageBait :: { [string]: { [string]: string } })[water]
	local reward: PageReward = {
		page = page,
		bonus = false,
		gold = Logbook.PageGold,
		bait = { id = baitIds[tier], amount = (Logbook.PageBaitAmount :: { [string]: number })[tier] },
	}
	local chase = Logbook.ChaseBaitPages[page]
	if chase then
		reward.chaseBait = { id = chase, amount = Logbook.ChaseBaitAmount }
	end
	local theme = Logbook.ThemeOf(season)
	local kind = Logbook.CosmeticPages[page]
	if kind then
		reward.cosmeticId = theme.cosmetics[kind]
	end
	if page == Logbook.TitlePage then
		reward.titleId = theme.titleId
	end
	return reward
end

function Logbook.PageGoldAt(income: number): number
	return math.max(Logbook.PageGold.flat, math.floor(math.max(0, income) * Logbook.PageGold.incomeSeconds))
end

-- Every bait in the track resolves (checked at load).
for page = 1, Logbook.Pages + 2 do
	local reward = Logbook.PageReward(page, 1)
	for _, bait in { reward.bait, reward.chaseBait } do
		if bait then
			assert(Baits.Get(bait.id) ~= nil, `Logbook: page {page} bait {bait.id} is unknown`)
		end
	end
end

-- Next goal for the HUD (Group B's GoalTracker) ------------------------------------------------

-- The shape Group B's GoalTracker reads (title, detail?, progress 0..1), plus the raw counts.
export type NextGoalView = {
	kind: string, -- "Weekly" | "Page"
	title: string,
	detail: string, -- "3 / 10 · +300 stamps" / "120 / 240 stamps · page 7 of 30"
	progress: number, -- 0..1
	count: number,
	goal: number,
}

-- The unfinished weekly goal nearest to done; if none is left this week, the next page.
-- Reads only `snapshot.logbook` (Types.LogbookView, sent by LogbookService).
function Logbook.NextGoal(snapshot: { [string]: any }?): NextGoalView?
	local view = if type(snapshot) == "table" then snapshot.logbook else nil
	if type(view) ~= "table" then
		return nil
	end
	local best: NextGoalView? = nil
	local bestShare = -1
	if type(view.weekly) == "table" then
		for _, goal in view.weekly do
			if type(goal) == "table" and goal.done ~= true and type(goal.goal) == "number" and goal.goal > 0 then
				local progress = if type(goal.progress) == "number" then goal.progress else 0
				local share = progress / goal.goal
				if share > bestShare then
					bestShare = share
					local count = math.min(progress, goal.goal)
					best = {
						kind = "Weekly",
						title = tostring(goal.title),
						detail = `{count} / {goal.goal} · +{Logbook.StampsPerWeekly} stamps`,
						progress = count / goal.goal,
						count = count,
						goal = goal.goal,
					}
				end
			end
		end
	end
	if best then
		return best
	end
	local stamps = if type(view.stamps) == "number" then view.stamps else 0
	local page = Logbook.PagesFor(stamps) + 1
	local count = stamps % Logbook.StampsPerPage
	return {
		kind = "Page",
		title = if page > Logbook.Pages then "Fill a bonus Logbook page" else `Fill Logbook page {page}`,
		detail = if page > Logbook.Pages
			then `{count} / {Logbook.StampsPerPage} stamps · bonus page (bait)`
			else `{count} / {Logbook.StampsPerPage} stamps · page {page} of {Logbook.Pages}`,
		progress = count / Logbook.StampsPerPage,
		count = count,
		goal = Logbook.StampsPerPage,
	}
end

return Logbook
