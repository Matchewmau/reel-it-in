--!strict
-- Client bootstrap. Controllers own all presentation; the server owns all state.

local Controllers = script.Controllers
local ClientState = require(script.ClientState)
local ClientSettings = require(script.ClientSettings)

local AudioController = require(Controllers.AudioController)
local CameraController = require(Controllers.CameraController)
local HUDController = require(Controllers.HUDController)
local ReelController = require(Controllers.ReelController)
local PondVisualController = require(Controllers.PondVisualController)
local FishingVisualController = require(Controllers.FishingVisualController)
local HoldVisualController = require(Controllers.HoldVisualController)
local SidebarController = require(Controllers.SidebarController)
local WaypointController = require(Controllers.WaypointController)
local AmbientController = require(Controllers.AmbientController)
local WeatherVisualController = require(Controllers.WeatherVisualController)
local WaterfallVisualController = require(Controllers.WaterfallVisualController)
local HubNpcController = require(Controllers.HubNpcController)
local GachaRevealController = require(Controllers.GachaRevealController)

local ordered: { { Init: () -> (), Start: () -> () } } = {
	AudioController,
	CameraController,
	HUDController,
	ReelController,
	PondVisualController,
	FishingVisualController,
	HoldVisualController,
	SidebarController,
	WaypointController,
	AmbientController,
	WeatherVisualController,
	WaterfallVisualController,
	HubNpcController,
	GachaRevealController,
}

for _, controller in ordered do
	controller.Init()
end
for _, controller in ordered do
	controller.Start()
end

-- Wire interactive Hub NPCs to the Guide modal & vendor panels.
HubNpcController.OnGuideRequested(function()
	HUDController.OpenGuide(1)
end)
HubNpcController.OnOpenPanelRequested(function(tab: string)
	HUDController.OpenTab(tab)
end)

-- Wire live player settings to visual/world controllers.
ClientSettings.OnChanged(function(settings)
	WaypointController.SetEnabled(settings.waypointBeam)
	WaterfallVisualController.SetLowVfx(settings.lowVfx)
	HubNpcController.SetReducedMotion(settings.reducedMotion)
end)

-- Start listening for server state only once every controller has subscribed.
ClientState.Start()
