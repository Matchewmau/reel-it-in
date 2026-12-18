--!strict
-- Server bootstrap. All logic lives in the service modules; this script only
-- creates remotes and runs the two-phase startup (Init everything, then Start
-- everything) so services can reference each other safely.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

Net.SetupServer()

local Services = script.Services

-- Order matters for Start(): DataService fires profile-loaded callbacks that the
-- other services register during Init().
local ordered: { { Init: () -> (), Start: () -> () } } = {
	require(Services.LiveConfigService),
	require(Services.SocialBonusService),
	require(Services.WeatherService),
	require(Services.PondService),
	require(Services.IndexService),
	require(Services.ShoalService), -- F4 Shoal Runs (retention build; FishingService bite-delay hook)
	require(Services.ExpeditionService), -- F5 Expeditions (retention build; FishingService Secret pity hook)
	require(Services.FishingService),
	require(Services.PrestigeService), -- Phase 3.1 Tide Reset
	require(Services.GachaService),
	require(Services.MonetizationService), -- after Pond/Gacha: owns ProcessReceipt and passes
	require(Services.TravelService),
	require(Services.QuestService),
	require(Services.LogbookService), -- F3 Angler's Logbook (retention build; stamps from QuestReward)
	require(Services.DailyRewardService),
	require(Services.BestCatchService),
	require(Services.LeaderboardService),
	require(Services.ShowcaseService),
	require(Services.CoopService),
	require(Services.ReferralService),
	require(Services.NotificationService),
	require(Services.AnalyticsBridgeService),
	require(Services.DevService),
	require(Services.AdminService), -- owner-only /admin chat commands (live too), built on DevService.Run
	require(Services.DataService),
}

for _, service in ordered do
	service.Init()
end
for _, service in ordered do
	service.Start()
end

print("[ReelItIn] Server ready")
