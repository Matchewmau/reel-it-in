--!strict
-- Client bootstrap. Controllers own all presentation; the server owns all state.

local Controllers = script.Controllers
local ClientState = require(script.ClientState)
local ClientSettings = require(script.ClientSettings)
local Lod = require(script.Visual.Lod)

local AudioController = require(Controllers.AudioController)
local CameraController = require(Controllers.CameraController)
local HUDController = require(Controllers.HUDController)
local ReelController = require(Controllers.ReelController)
local PondVisualController = require(Controllers.PondVisualController)
local FishingVisualController = require(Controllers.FishingVisualController)
local CastPoseController = require(Controllers.CastPoseController)
local HoldVisualController = require(Controllers.HoldVisualController)
local SidebarController = require(Controllers.SidebarController)
local WaypointController = require(Controllers.WaypointController)
local AmbientController = require(Controllers.AmbientController)
local WeatherVisualController = require(Controllers.WeatherVisualController)
local GrottoController = require(Controllers.GrottoController)
local WaterfallVisualController = require(Controllers.WaterfallVisualController)
local HubNpcController = require(Controllers.HubNpcController)
local GachaRevealController = require(Controllers.GachaRevealController)
local LeaderboardController = require(Controllers.LeaderboardController)
local SocialController = require(Controllers.SocialController)
local ShoalController = require(Controllers.ShoalController)
local LiveEventController = require(Controllers.LiveEventController)
local TitleController = require(Controllers.TitleController)

local ordered: { { Init: () -> (), Start: () -> () } } = {
	AudioController,
	CameraController,
	HUDController,
	ReelController,
	PondVisualController,
	FishingVisualController,
	CastPoseController,
	HoldVisualController,
	SidebarController,
	WaypointController,
	AmbientController,
	WeatherVisualController,
	GrottoController,
	WaterfallVisualController,
	HubNpcController,
	GachaRevealController,
	LeaderboardController,
	SocialController,
	ShoalController,
	LiveEventController,
	TitleController,
}

for _, controller in ordered do
	controller.Init()
end
for _, controller in ordered do
	controller.Start()
end

-- Wire interactive Hub NPCs to the Guide modal & vendor panels.
-- Captain Reed and Wren open Learn the Ropes on the player's current step.
HubNpcController.OnGuideRequested(function()
	HUDController.OpenGuide()
end)
HubNpcController.OnOpenPanelRequested(function(tab: string)
	HUDController.OpenTab(tab)
end)
-- Deckhand Wren (own pond) runs the current guide step's one-tap action.
HubNpcController.OnPondGuideRequested(function(action)
	if action then
		HUDController.RunAction(action)
	else
		HUDController.OpenGuide()
	end
end)

-- Guide / goal buttons in the sidebar, and the leaderboards panel (its This Server tab is the
-- Server Best Catches board, which left the quest list).
SidebarController.SetHandlers({
	runAction = HUDController.RunAction,
	openLeaderboard = LeaderboardController.Toggle,
	openStore = function()
		HUDController.OpenTab("Store")
	end,
})
-- The HUD's Daily-claim + "?" guide row lives in the sidebar column, above the pinned card.
SidebarController.MountUtility(HUDController.GetUtilityRow())
-- One pop-up at a time: the Quests pop-up and the leaderboards close each other and HUD panels.
SidebarController.OnOpen(function()
	HUDController.ClosePanel()
	LeaderboardController.Close()
end)
LeaderboardController.OnOpen(function()
	HUDController.ClosePanel()
	SidebarController.Close()
end)
HUDController.OnPanelOpen(function()
	SidebarController.Close()
	LeaderboardController.Close()
end)

-- Wire live player settings to visual/world controllers.
ClientSettings.OnChanged(function(settings)
	WaypointController.SetEnabled(settings.waypointBeam)
	WaterfallVisualController.SetLowVfx(settings.lowVfx or Lod.LowVfx())
	HubNpcController.SetReducedMotion(ClientSettings.ReducesMotion(settings))
end)
-- Low-end devices (phones, low saved graphics quality) get Low VFX by default
-- (Config/Performance LowEnd.ImpliesLowVfx); Lod also fires when the setting flips.
Lod.OnChanged(function()
	WaterfallVisualController.SetLowVfx(Lod.LowVfx())
end)
WaterfallVisualController.SetLowVfx(Lod.LowVfx())

-- Start listening for server state only once every controller has subscribed.
ClientState.Start()
