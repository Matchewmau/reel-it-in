--!strict
-- One player-facing vocabulary (retention build plan F2; audit UX-11 / P2-2).
--
-- The audit counted four names for the rod vendor ("Rod Gacha Shrine", "Rod Shrine", "Shrine",
-- "SHOP"), three for the Index ("Fish Index", "Angler's Fish Index", "Basin Bestiary"), "fish"
-- next to "creatures", and a TRAVEL panel opened by a TELEPORT button. Every name a player reads
-- for a place, a shop or an action comes from here, so it can only drift in one file.
--
-- Rules:
--   * "fish", never "creature" (code keeps `creature` for the data type; players never see it);
--   * never "gacha": the rod vendor is the Rod Shrine, its random rod is a "rod pull";
--   * "Travel" for moving around the map, never "Teleport";
--   * one name per place: Shop (the dock tab holding the Rod Shrine and the Bait Crate), Bait Shop
--     (the counter, its special deal and its keeper), Robux Store (Robux only), Tidekeeper's
--     Exchange (Tide Pearls only), Fish Index;
--   * the Thermal water: "Ember Grotto" is the place, "Volcanic" its water type (code: Thermal).
--
-- Strings only. `tools/sim/economy.luau` section 7b checks that none of them uses a forbidden
-- word. Config files other groups own (Travel, Titles, IndexRewards, the Quests.Daily titles)
-- still carry a few old words; the handoff in research_notes/Build/groupB_first_session.md lists them.

local Glossary = {}

-- Places and shops (Title Case; call string.upper for dock tiles and buttons).
Glossary.Shop = "Shop" -- dock tab: the Rod Shrine + the Bait Crate
Glossary.RodShrine = "Rod Shrine" -- Gold rod pulls and fusion
Glossary.RodShrineKeeper = "Shrine Keeper" -- the NPC who runs the Rod Shrine
Glossary.BaitShop = "Bait Shop" -- the bait counter, its special deal and its keeper (Baits tab)
Glossary.BaitDeal = "Bait Shop Special" -- the rotating 20%-off deal (was "Merchant Special")
Glossary.BaitCrate = "Bait Crate"
Glossary.Appraiser = "Fish Appraiser"
Glossary.RobuxStore = "Robux Store"
Glossary.Exchange = "Tidekeeper's Exchange" -- the Tide Pearl shop
Glossary.FishIndex = "Fish Index"
Glossary.MyPond = "My Pond"
Glossary.EmberGrotto = "Ember Grotto" -- the place
Glossary.Volcanic = "Volcanic" -- the water type shown on pills (code biome "Thermal")
Glossary.Logbook = "Angler's Logbook" -- Group C's weekly board (F3)
Glossary.Expeditions = "Expeditions" -- Group C's quest chains (F5)

-- Things.
Glossary.Fish = "fish" -- singular and plural
Glossary.RodPull = "rod pull"
Glossary.WelcomePull = "welcome rod pull"

-- Actions (button text is upper-cased where it is drawn).
Glossary.Travel = "Travel"
Glossary.Invite = "Invite"

-- Words no player-facing string here may contain (lower case; economy.luau 7b).
Glossary.Forbidden = { "gacha", "creature", "teleport" }

-- Every string above, for the forbidden-word check.
function Glossary.All(): { string }
	local list: { string } = {}
	for _, value in Glossary :: any do
		if type(value) == "string" then
			table.insert(list, value)
		end
	end
	return list
end

return Glossary
