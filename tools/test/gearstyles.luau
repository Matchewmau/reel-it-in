-- Gear style test: the pond trim layout (Config/GearStyles TrimLayout: part budget, stays on the
-- bank at every pond tier, never rises to the walkable lid), every trim style's look, and the
-- server side of wearing a style (the REAL LogbookService EquipStyle handler + DataService under
-- the harness): ownership, kind checks, bad input, the replicated Player attributes, a save that
-- names a style the player no longer owns.
--
--   lune run tools/test/gearstyles.luau      (from the repository root)
--
-- Tooling only: not under src/, so Rojo never syncs it.

local Harness = require("./harness")
local check, section = Harness.check, Harness.section

local h = Harness.new({ timeScale = 0.02 })
for _, name in { "PondService", "WeatherService", "LiveConfigService", "IndexService", "DevService" } do
	h.Stub(`src/server/Services/{name}.luau`, {
		GetIncome = function(): number
			return 0
		end,
		ScaleGold = function(gold: number): number
			return gold
		end,
		GrantTitle = function() end,
		GetWeather = function(): string
			return "Clear"
		end,
		IsNight = function(): boolean
			return false
		end,
		GetWeekOffset = function(): number
			return 0
		end,
	})
end

local GearStyles = h.Require("src/shared/Config/GearStyles.luau")
local PondConfig = h.Require("src/shared/Config/PondConfig.luau")
local DataService = h.Require("src/server/Services/DataService.luau")
local LogbookService = h.Require("src/server/Services/LogbookService.luau")

-- BuildGreybox (GreyboxVersion 6) facts the trim must respect: the hole is dug to POND_HALF
-- (38 studs from the centre), the bank top is 0.6 under the walkable lid (y = 0).
local HOLE_HALF = 38
local LID_ABOVE_BANK = 0.6
local EPS = 1e-4 -- Vector3 is float32

-- 1. Layout ---------------------------------------------------------------------------------------
section("trim layout at every pond tier")
local cfg = GearStyles.Trim
local maxTotal = PondConfig.MaxGoldSlots + 4 -- both pond passes (+2 each)
local tiersChecked = 0
local worstExtent, worstRise = 0, 0
for slots = PondConfig.FreeSlots, maxTotal do
	local footprint = PondConfig.GrowthTier(slots)
	for _, lowVfx in { false, true } do
		local pieces = GearStyles.TrimLayout(footprint, lowVfx)
		local names: { [string]: boolean } = {}
		local ok = true
		for _, p in pieces do
			if names[p.name] then
				ok = false
			end
			names[p.name] = true
			local reachX = math.abs(p.offset.X) + p.size.X / 2
			local reachZ = math.abs(p.offset.Z) + p.size.Z / 2
			worstExtent = math.max(worstExtent, reachX, reachZ)
			local top = p.offset.Y + p.size.Y / 2
			local bottom = p.offset.Y - p.size.Y / 2
			worstRise = math.max(worstRise, top)
			if bottom < -EPS then
				ok = false -- nothing sinks into the bank (z-fighting with its top face)
			end
			-- Every piece lies outside the water's edge (the band starts at footprint / 2).
			local inner = math.max(math.abs(p.offset.X) - p.size.X / 2, math.abs(p.offset.Z) - p.size.Z / 2)
			if inner < footprint / 2 - EPS then
				ok = false
			end
		end
		local want = if lowVfx then 8 else cfg.MaxParts
		if #pieces ~= want or not ok then
			check(`{slots} slots ({footprint} studs, lowVfx {lowVfx}): {#pieces} pieces, shape ok`, false)
		end
		tiersChecked += 1
	end
end
check(`{tiersChecked} tier x LowVfx layouts: unique names, outside the water, never below the bank`, true)
check(
	`full look = MaxParts ({cfg.MaxParts}); Low VFX = 8 (band + caps)`,
	#GearStyles.TrimLayout(70, false) == cfg.MaxParts and #GearStyles.TrimLayout(70, true) == 8
)
check(`never past the dug hole: reach {worstExtent} <= {HOLE_HALF}`, worstExtent <= HOLE_HALF + EPS)
check(
	`never up to the lid: rise {worstRise} < {LID_ABOVE_BANK}`,
	worstRise < LID_ABOVE_BANK and worstRise <= cfg.MaxRise
)
local function roles(lowVfx: boolean): { [string]: number }
	local count: { [string]: number } = {}
	for _, p in GearStyles.TrimLayout(46, lowVfx) do
		count[p.role] = (count[p.role] or 0) + 1
	end
	return count
end
local full, low = roles(false), roles(true)
check(
	"full: 4 bands, 4 inlays, 4 caps, 4 studs",
	full.Band == 4 and full.Inlay == 4 and full.Cap == 4 and full.Stud == 4
)
check("Low VFX: no inlay, no studs", low.Inlay == nil and low.Stud == nil and low.Band == 4 and low.Cap == 4)
do
	-- The four bands close the ring with no gap and no overlap at the corners.
	local pieces = GearStyles.TrimLayout(50, false)
	local byName: { [string]: any } = {}
	for _, p in pieces do
		byName[p.name] = p
	end
	local n, e = byName.BandN, byName.BandE
	local nInner = math.abs(n.offset.Z) - n.size.Z / 2
	local eEnd = e.size.Z / 2
	check("east band ends where the north band begins (no gap, no overlap)", math.abs(eEnd - nInner) < EPS)
	check("north band spans the whole outer edge", math.abs(n.size.X / 2 - (e.offset.X + e.size.X / 2)) < EPS)
end

-- 2. Looks ------------------------------------------------------------------------------------------
section("every pond trim style has a look and two colours")
local trims = 0
for _, def in GearStyles.List do
	if def.kind == "PondTrim" then
		trims += 1
		local look = GearStyles.TrimLook(def.id)
		check(
			`{def.id}: own look ({tostring(look.material)}), {#def.colors} colour(s)`,
			look.material ~= nil and #def.colors >= 1 and (look.material ~= cfg.DefaultMaterial or def.id == "MistTrim")
		)
	end
end
check("six trims (3 Logbook, 3 Challenge)", trims == 6)
check("an unknown id falls back to the default look", GearStyles.TrimLook("Nope").material == cfg.DefaultMaterial)

-- 3. Reading the attribute (what every client does) --------------------------------------------------
section("FromAttribute: only a known style of the right kind")
do
	local p = h.newPlayer(5000)
	p:SetAttribute("PondTrimStyle", "SunTrim")
	check("known trim", GearStyles.FromAttribute(p, "PondTrim") ~= nil)
	p:SetAttribute("PondTrimStyle", "BobberSunrise")
	local wrongKind = nil
	for _, def in GearStyles.List do
		if def.kind == "Bobber" then
			wrongKind = def.id
			break
		end
	end
	p:SetAttribute("PondTrimStyle", wrongKind)
	check(
		`a bobber id ({tostring(wrongKind)}) on the trim attribute -> default look`,
		GearStyles.FromAttribute(p, "PondTrim") == nil
	)
	p:SetAttribute("PondTrimStyle", "Nope")
	check("unknown id -> default look", GearStyles.FromAttribute(p, "PondTrim") == nil)
	p:SetAttribute("PondTrimStyle", nil)
	check("nil -> default look", GearStyles.FromAttribute(p, "PondTrim") == nil)
end

-- 4. EquipStyle on the server -----------------------------------------------------------------------
section("EquipStyle (real LogbookService)")
DataService.Init()
LogbookService.Init()
DataService.Start()
LogbookService.Start()

local function waitLoaded(player: any)
	local waited = 0
	while player:GetAttribute("DataLoaded") ~= true and waited < 60 do
		h.wait(0.25)
		waited += 0.25
	end
end

local function equip(player: any, kind: any, id: any): any
	h.wait(cfg and GearStyles.EquipRateSeconds + 0.05)
	return h.invoke(player, "EquipStyle", kind, id)
end

local player = h.newPlayer(5001)
h.addPlayer(player)
waitLoaded(player)
local profile = DataService.Get(player)
check("loaded", profile ~= nil)
check("no trim attribute by default", player:GetAttribute("PondTrimStyle") == nil)
local r = equip(player, "PondTrim", "SunTrim")
check(
	`unowned Logbook trim refused ({tostring(r.error)})`,
	r.ok == false and player:GetAttribute("PondTrimStyle") == nil
)
profile.logbook.cosmetics = { SunTrim = true }
r = equip(player, "PondTrim", "SunTrim")
check("owned trim worn", r.ok == true and r.equipped == "SunTrim")
check("replicated as PondTrimStyle", player:GetAttribute("PondTrimStyle") == "SunTrim")
r = equip(player, "Bobber", "SunTrim")
check("a trim on the bobber slot is refused", r.ok == false and player:GetAttribute("BobberStyle") == nil)
r = equip(player, "Hat", "SunTrim")
check("unknown kind refused", r.ok == false)
r = equip(player, "PondTrim", 42)
check("non-string id refused", r.ok == false)
r = equip(player, "PondTrim", string.rep("x", 65))
check("over-long id refused", r.ok == false)
r = equip(player, "PondTrim", "BareHookTrim")
check("Challenge trim without its title refused", r.ok == false and player:GetAttribute("PondTrimStyle") == "SunTrim")
local bare = GearStyles.Get("BareHookTrim")
profile.titles.owned[bare.titleId] = true
r = equip(player, "PondTrim", "BareHookTrim")
check("Challenge trim with its title worn", r.ok == true and player:GetAttribute("PondTrimStyle") == "BareHookTrim")
r = h.invoke(player, "EquipStyle", "PondTrim", "SunTrim")
check("a second request inside the rate limit is refused", r.ok == false and r.error == "Slow down!")
r = equip(player, "PondTrim", "")
check('"" takes it off', r.ok == true and player:GetAttribute("PondTrimStyle") == nil)
r = equip(player, "PondTrim", "SunTrim")
check("worn again", player:GetAttribute("PondTrimStyle") == "SunTrim")
h.removePlayer(player)
h.wait(10)

section("a saved style the player no longer owns is dropped on load")
do
	local envelope = h.stores["PlayerData_v1"].data["u_5001"]
	check("saved as worn", envelope.data.logbook.equipped.PondTrim == "SunTrim")
	envelope.data.logbook.cosmetics = {}
	envelope.data.logbook.equipped.Bobber = "SunTrim" -- wrong kind in a hand-edited save
	local again = h.newPlayer(5001)
	h.addPlayer(again)
	waitLoaded(again)
	h.wait(1)
	local prof = DataService.Get(again)
	check("not replicated", again:GetAttribute("PondTrimStyle") == nil and again:GetAttribute("BobberStyle") == nil)
	check("removed from the profile", prof.logbook.equipped.PondTrim == nil and prof.logbook.equipped.Bobber == nil)
end

Harness.finish("gearstyles")
