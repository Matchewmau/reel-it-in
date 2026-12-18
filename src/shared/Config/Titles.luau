--!strict
-- Index titles: wearable status earned in the Fish Index and claimed there.
--
-- Two sources, one list: every Fish Index discovery milestone (Config/IndexRewards) names a
-- title, and so does every Mutation Index title rule (Config/MutationIndex). A title becomes
-- claimable when its rule is met; claiming it adds it to `profile.titles.owned` and wears it if
-- it outranks the one worn. One title is worn at a time (Fisch, Blox Fruits, WoW: research in
-- `reports/Fish Index titles and rewards.md`), shown over the player's head and before their
-- name in chat. Pure status: no title carries a stat, odds or Gold effect.
--
-- Effect ladder (`tier`, 1-7). Each step adds one kind of feedback, so a better title always
-- looks different, not just brighter (the rod-finish rule, `reports/Robux rod finish effects.md`):
--   1 Plain      solid colour text with an Ink outline
--   2 Banner     + a tinted plate behind the name
--   3 Gradient   + a still colour gradient across the name
--   4 Sweep      + the gradient drifts slowly (one pass per `Fx.SweepPeriod` s)
--   5 Glow       + the plate rim breathes (`Fx.GlowPeriod` s) and themed particles drift
--   6 Aura       + denser particles and a halo behind the plate
--   7 Prismatic  + a full-spectrum sweep and twinkling sparkles
-- Colours avoid saturated red (Coral is the alert colour) and the Gold-currency yellow; every
-- loop is <= 1 Hz and nothing flashes (WCAG 2.3.1 allows at most 3 flashes per second).
-- Title names are fixed developer strings, so they need no TextService filtering.
--
-- Granted titles (retention build, Group C, 2026-12-19). Three more sources are paid by a server
-- service instead of claimed in the Index, so they are never "claimable" (Progress says not
-- earned) and the ClaimTitle remote refuses them; once granted they are worn like any other:
--   Logbook     the season title on page 30 of an Angler's Logbook season (Config/Logbook themes;
--               it returns every #Logbook.Themes seasons)              LogbookService
--   Expedition  finishing a water's Expedition (Config/Expeditions)    ExpeditionService
--   Challenge   a Tide Reset completed under a Challenge Tide rule (Prestige.ChallengeTides)
--                                                                      PrestigeService
-- They grant through IndexService.GrantTitle (auto-wear if it is at least the worn tier).

local IndexRewards = require(script.Parent.IndexRewards)
local MutationIndex = require(script.Parent.MutationIndex)

-- Milestone / Mutation: claimed in the Fish Index. Logbook / Expedition / Challenge: granted by a
-- service (see the header); `id` is the theme, chain or rule group that pays it.
export type TitleSource = { kind: "Milestone" | "Mutation" | "Logbook" | "Expedition" | "Challenge", id: string }
export type Particle = "Droplets" | "Bubbles" | "Embers" | "Leaves" | "Motes" | "Sparkles"
export type TitleDef = {
	id: string,
	name: string,
	tier: number, -- effect ladder step, 1-7 (also the rank used for auto-equip)
	source: TitleSource,
	colors: { Color3 }, -- 2-3 gradient stops, left to right (tier 1-2 use the first)
	particle: Particle?, -- drawn from tier 5 up
	flavor: string, -- one line shown in the Index
	requirement: string?, -- how to earn a granted title (Logbook / Expedition / Challenge), one line
}

local Titles = {}

-- Effect tunables (client renderer: UI/TitleTag, Controllers/TitleController).
Titles.Fx = {
	SweepPeriod = 4, -- s per gradient pass (tier 4+)
	GlowPeriod = 2.5, -- s per rim breath (tier 5+)
	PrismaticPeriod = 6, -- s per spectrum pass (tier 7)
	-- Particles alive at once per tag, by tier (5, 6, 7). 2D frames inside the billboard, not
	-- world emitters: six tags in a full server stay at most 6 x 7 = 42 tiny frames.
	Particles = { [5] = 3, [6] = 5, [7] = 7 },
	ParticleLife = 1.8, -- s
	UpdateHz = 20, -- one shared animation loop for every tag
	MaxDistance = 70, -- studs: past this the overhead tag hides (and stops animating)
	-- Overhead tag placement above the head (studs) and design size (px, UIScale-adjusted).
	StudsOffset = 2.9,
	TagWidth = 240,
	TagHeight = 34,
}

Titles.TierNames = { "Plain", "Banner", "Gradient", "Sweep", "Glow", "Aura", "Prismatic" }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Lowest to highest within each source; the list order is also the Index display order.
Titles.List = {
	{
		id = "BuddingNaturalist",
		name = "Budding Naturalist",
		tier = 1,
		source = { kind = "Milestone", id = "Discover3" },
		colors = { rgb(196, 238, 222) },
		flavor = "Every great collection starts with three.",
	},
	{
		id = "BasinExplorer",
		name = "Basin Explorer",
		tier = 2,
		source = { kind = "Milestone", id = "Discover6" },
		colors = { rgb(120, 214, 226) },
		flavor = "Knows the river from the Abyss.",
	},
	{
		id = "VariantSpotter",
		name = "Variant Spotter",
		tier = 2,
		source = { kind = "Mutation", id = "VariantSpotter" },
		colors = { rgb(170, 200, 255) },
		flavor = "Can tell an Albino from a pale one.",
	},
	{
		id = "MasterIchthyologist",
		name = "Master Ichthyologist",
		tier = 3,
		source = { kind = "Milestone", id = "DiscoverHalf" },
		colors = { rgb(110, 230, 210), rgb(90, 160, 255) },
		flavor = "Half the Basin, catalogued.",
	},
	{
		id = "MutationHunter",
		name = "Mutation Hunter",
		tier = 3,
		source = { kind = "Mutation", id = "MutationHunter" },
		colors = { rgb(130, 240, 150), rgb(80, 220, 240) },
		flavor = "Follows the storms for strange fish.",
	},
	{
		id = "RiverSovereign",
		name = "River Sovereign",
		tier = 4,
		source = { kind = "Milestone", id = "FreshwaterMaster" },
		colors = { rgb(90, 220, 140), rgb(70, 200, 210), rgb(160, 245, 190) },
		particle = "Droplets",
		flavor = "Every Freshwater species bows to you.",
	},
	{
		id = "AbyssDiver",
		name = "Abyss Diver",
		tier = 4,
		source = { kind = "Milestone", id = "SaltwaterMaster" },
		colors = { rgb(60, 120, 255), rgb(70, 220, 255), rgb(40, 80, 200) },
		particle = "Bubbles",
		flavor = "Came back from the bottom of the Abyss.",
	},
	{
		id = "BasinCartographer",
		name = "Basin Cartographer",
		tier = 4,
		source = { kind = "Milestone", id = "DiscoverMost" },
		colors = { rgb(236, 214, 170), rgb(200, 160, 110), rgb(246, 232, 200) },
		flavor = "Has mapped nearly every ripple.",
	},
	{
		id = "PrismaticAngler",
		name = "Prismatic Angler",
		tier = 5,
		source = { kind = "Mutation", id = "PrismaticAngler" },
		colors = { rgb(255, 170, 230), rgb(190, 170, 255), rgb(140, 230, 255) },
		particle = "Sparkles",
		flavor = "A full set of variants on one species.",
	},
	{
		id = "TitanTamer",
		name = "Titan Tamer",
		tier = 5,
		source = { kind = "Mutation", id = "TitanTamer" },
		colors = { rgb(190, 190, 200), rgb(205, 150, 95), rgb(150, 150, 165) },
		particle = "Motes",
		flavor = "Lands the fish that break other lines.",
	},
	{
		id = "GrottoKeeper",
		name = "Grotto Keeper",
		tier = 5,
		source = { kind = "Milestone", id = "ThermalMaster" },
		colors = { rgb(255, 150, 60), rgb(255, 205, 110), rgb(240, 120, 50) },
		particle = "Embers",
		flavor = "The vents of the Ember Grotto hold no secrets.",
	},
	{
		id = "BasinNaturalist",
		name = "Basin Naturalist",
		tier = 5,
		source = { kind = "Mutation", id = "BasinNaturalist" },
		colors = { rgb(120, 220, 110), rgb(230, 230, 140), rgb(90, 190, 120) },
		particle = "Leaves",
		flavor = "Silver on every species in the Basin.",
	},
	{
		id = "VoidCurator",
		name = "Void Curator",
		tier = 6,
		source = { kind = "Mutation", id = "VoidCurator" },
		colors = { rgb(176, 120, 240), rgb(90, 50, 150), rgb(210, 170, 255) },
		particle = "Motes",
		flavor = "Keeper of a gallery of perfect specimens.",
	},
	{
		-- Both starting-water Secrets (IndexRewards "SecretKeeper", 2026-12-18). Tier 6, one below
		-- the two completion capstones: it takes luck more than effort. Spectral aquamarine and
		-- white, the Secret tier's own colours (Rarities), never the Mythic rainbow.
		id = "SecretKeeper",
		name = "Secret Keeper",
		tier = 6,
		source = { kind = "Milestone", id = "SecretKeeper" },
		colors = { rgb(30, 236, 190), rgb(236, 255, 250), rgb(20, 150, 130) },
		particle = "Motes",
		flavor = "Has seen what most anglers only hear about.",
	},
	{
		id = "BestiaryMaster",
		name = "Bestiary Master",
		tier = 7,
		source = { kind = "Milestone", id = "CompleteAll" },
		colors = { rgb(140, 240, 255), rgb(255, 240, 200), rgb(200, 160, 255) },
		particle = "Sparkles",
		flavor = "Completed the Basin Bestiary. Every fish, every water.",
	},
	{
		id = "LivingLegend",
		name = "Living Legend",
		tier = 7,
		source = { kind = "Mutation", id = "LivingLegend" },
		colors = { rgb(255, 220, 160), rgb(255, 170, 230), rgb(150, 220, 255) },
		particle = "Sparkles",
		flavor = "Gold on every species. There is nothing left to prove.",
	},
	-- Retention build (2026-12-19, Group C). Granted, never claimed (see the header).
	-- Expedition titles: tier 4 (Sweep), the plan's tier, level with the water Masters: a chain is
	-- ~10 h of play in one water, comparable to finishing that water's Bestiary.
	{
		id = "RiverPathfinder",
		name = "River Pathfinder",
		tier = 4,
		source = { kind = "Expedition", id = "River" },
		colors = { rgb(120, 220, 170), rgb(90, 190, 230), rgb(190, 245, 210) },
		flavor = "Walked every bend of the River, rain and dark included.",
		requirement = "Finish the River Expedition (five steps in the River).",
	},
	{
		id = "AbyssExpeditioner",
		name = "Abyss Expeditioner",
		tier = 4,
		source = { kind = "Expedition", id = "Abyss" },
		colors = { rgb(90, 130, 255), rgb(100, 210, 255), rgb(60, 90, 210) },
		flavor = "Charted the Abyss from the rail to the dark.",
		requirement = "Finish the Abyss Expedition (five steps in the Abyss).",
	},
	{
		id = "GrottoDelver",
		name = "Grotto Delver",
		tier = 4,
		source = { kind = "Expedition", id = "Grotto" },
		colors = { rgb(255, 170, 110), rgb(250, 210, 160), rgb(230, 140, 90) },
		flavor = "Knows every vent pool in the Ember Grotto by its glow.",
		requirement = "Finish the Grotto Expedition (opens at Tide 1).",
	},
	-- Logbook season titles: tier 4, page 30 of a season (~12 play days). One per theme; each
	-- theme returns every three seasons, so none is ever gone for good.
	{
		id = "MistwaterChronicler",
		name = "Mistwater Chronicler",
		tier = 4,
		source = { kind = "Logbook", id = "Mistwater" },
		colors = { rgb(200, 236, 240), rgb(140, 200, 220), rgb(230, 248, 250) },
		flavor = "Filled every page of a Mistwater Log.",
		requirement = "Fill page 30 of the Angler's Logbook in a Mistwater season (returns every 3 seasons).",
	},
	{
		id = "SunwakeChronicler",
		name = "Sunwake Chronicler",
		tier = 4,
		source = { kind = "Logbook", id = "Sunwake" },
		colors = { rgb(250, 205, 165), rgb(240, 225, 190), rgb(245, 180, 150) },
		flavor = "Filled every page of a Sunwake Log.",
		requirement = "Fill page 30 of the Angler's Logbook in a Sunwake season (returns every 3 seasons).",
	},
	{
		id = "FrostcurrentChronicler",
		name = "Frostcurrent Chronicler",
		tier = 4,
		source = { kind = "Logbook", id = "Frostcurrent" },
		colors = { rgb(180, 220, 255), rgb(225, 240, 255), rgb(140, 170, 235) },
		flavor = "Filled every page of a Frostcurrent Log.",
		requirement = "Fill page 30 of the Angler's Logbook in a Frostcurrent season (returns every 3 seasons).",
	},
	-- Challenge Tide titles: tier 5 (Glow + particles), the plan's 4-5: a whole run (slot 8 and a
	-- reset) under a rule from Tide 3, 1.3-3x a normal run (tools/sim/prestige.luau).
	{
		id = "BareHookLegend",
		name = "Bare Hook Legend",
		tier = 5,
		source = { kind = "Challenge", id = "BareHook" },
		colors = { rgb(200, 210, 220), rgb(132, 222, 236), rgb(170, 180, 200) },
		particle = "Droplets",
		flavor = "Filled a whole pond without a single bait.",
		requirement = "Complete a Tide Reset under the Bare Hook Challenge Tide (from Tide 3).",
	},
	{
		id = "DriftwoodPurist",
		name = "Driftwood Purist",
		tier = 5,
		source = { kind = "Challenge", id = "StarterRod" },
		colors = { rgb(196, 160, 120), rgb(150, 210, 160), rgb(170, 130, 95) },
		particle = "Leaves",
		flavor = "Needed nothing but the old Driftwood Rod.",
		requirement = "Complete a Tide Reset under the Starter Rod Challenge Tide (from Tide 3).",
	},
	{
		id = "SingleWaterSage",
		name = "Single-Water Sage",
		tier = 5,
		source = { kind = "Challenge", id = "OneWater" },
		colors = { rgb(120, 200, 255), rgb(170, 150, 255), rgb(100, 230, 220) },
		particle = "Bubbles",
		flavor = "Built a whole run from one water.",
		requirement = "Complete a Tide Reset under the One Water Challenge Tide (from Tide 3).",
	},
} :: { TitleDef }

local byId: { [string]: TitleDef } = {}
local bySource: { [string]: TitleDef } = {}
local mutationTitles: { [string]: MutationIndex.TitleDef } = {}
for _, def in MutationIndex.Titles do
	mutationTitles[def.id] = def
end

for _, def in Titles.List do
	assert(byId[def.id] == nil, `Duplicate title id "{def.id}"`)
	assert(def.tier >= 1 and def.tier <= #Titles.TierNames, `Title "{def.id}" has an invalid tier`)
	assert(#def.colors >= 1 and #def.colors <= 3, `Title "{def.id}" needs 1-3 colours`)
	if def.source.kind == "Milestone" then
		assert(IndexRewards.Get(def.source.id) ~= nil, `Title "{def.id}": unknown milestone "{def.source.id}"`)
	elseif def.source.kind == "Mutation" then
		assert(mutationTitles[def.source.id] ~= nil, `Title "{def.id}": unknown Mutation Index title`)
	else
		-- Granted titles: their configs (Logbook, Expeditions, Prestige) name them, and
		-- tools/sim/economy.luau 7c / 7e / 7f checks both directions. Titles can't require those
		-- configs (Prestige is required by half the game), so only the text is checked here.
		assert(type(def.requirement) == "string" and def.requirement ~= "", `Title "{def.id}" needs a requirement`)
	end
	local key = def.source.kind .. ":" .. def.source.id
	assert(bySource[key] == nil, `Two titles share the source {key}`)
	byId[def.id] = def
	bySource[key] = def
end
-- Every milestone and every Mutation Index title names exactly one title.
for _, milestone in IndexRewards.Milestones do
	assert(bySource["Milestone:" .. milestone.id] ~= nil, `Milestone "{milestone.id}" has no title`)
end
for _, rule in MutationIndex.Titles do
	assert(bySource["Mutation:" .. rule.id] ~= nil, `Mutation Index title "{rule.id}" has no title`)
end

function Titles.Get(id: string): TitleDef?
	return byId[id]
end

-- Is this title paid by a service (Logbook / Expedition / Challenge) rather than claimed?
function Titles.IsGranted(def: TitleDef): boolean
	return def.source.kind ~= "Milestone" and def.source.kind ~= "Mutation"
end

-- The title a milestone grants (every milestone has one).
function Titles.ForMilestone(milestoneId: string): TitleDef?
	return bySource["Milestone:" .. milestoneId]
end

-- How to earn it, in one line ("Discover 12 unique species across the Basin.").
function Titles.Requirement(def: TitleDef): string
	if def.requirement then
		return def.requirement
	end
	if def.source.kind == "Milestone" then
		local milestone = IndexRewards.Get(def.source.id)
		return if milestone then milestone.description else ""
	end
	local rule = mutationTitles[def.source.id]
	return if rule then `Mutation Index: {rule.description}.` else ""
end

-- (progress, goal, earned) from the player's discovered species and Mutation Index summary.
-- `earned` = claimable in the Fish Index; always false for a granted title (see the header).
function Titles.Progress(
	def: TitleDef,
	discovered: { [string]: boolean },
	summary: MutationIndex.GridSummary
): (number, number, boolean)
	if def.source.kind == "Milestone" then
		local milestone = IndexRewards.Get(def.source.id)
		if not milestone then
			return 0, 1, false
		end
		return IndexRewards.GetProgress(milestone, discovered)
	elseif def.source.kind ~= "Mutation" then
		-- Granted titles are never claimable here: their service pays them.
		return 0, 1, false
	end
	local rule = mutationTitles[def.source.id]
	if not rule then
		return 0, 1, false
	end
	local progress = MutationIndex.TitleProgress(rule, summary)
	return progress, rule.goal, progress >= rule.goal
end

return Titles
