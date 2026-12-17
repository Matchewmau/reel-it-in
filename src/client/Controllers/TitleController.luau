--!strict
-- Draws every player's worn Index title (Config/Titles) from their `EquippedTitle` attribute,
-- which only the server sets (IndexService): a UI/TitleTag over the head, sized in studs so it
-- shrinks with distance like the held-fish card, and a coloured "[Title]" before their name in
-- chat (TextChatService.OnIncomingMessage, which must not yield).
--
-- Budget (`reports/Fish Index titles and rewards.md`): one tag per player (6 at most), hidden
-- past Titles.Fx.MaxDistance, animation paused when hidden or off-screen; the tag hides while
-- the player carries a fish (the held card is the flex moment and sits in the same spot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: typeof(ReplicatedStorage.Shared)
local Titles = require(Shared.Config.Titles)

local TitleTag = require(script.Parent.Parent.UI.TitleTag)
local Lod = require(script.Parent.Parent.Visual.Lod)

local Fx = Titles.Fx
local ATTRIBUTE = "EquippedTitle"
-- Studs per design pixel of the tag (Titles.Fx.TagWidth x TagHeight px -> about 6 x 0.85 studs).
local STUDS_PER_PX = 0.025
local CHECK_INTERVAL = 0.25 -- s between distance / visibility checks

type Entry = { billboard: BillboardGui, tag: Frame?, titleId: string?, connections: { RBXScriptConnection } }

local TitleController = {}

local entries: { [Player]: Entry } = {}

-- The player's Head while their character is streamed in (Lod.InWorld), else nil.
local function head(player: Player): BasePart?
	local character = player.Character
	if not character or not Lod.InWorld(character) then
		return nil
	end
	local part = character:FindFirstChild("Head")
	return if part and part:IsA("BasePart") and Lod.InWorld(part) then part else nil
end

local function refresh(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	local raw = player:GetAttribute(ATTRIBUTE)
	local titleId = if type(raw) == "string" and Titles.Get(raw) then raw else nil
	if titleId ~= entry.titleId then
		if entry.tag then
			entry.tag:Destroy()
			entry.tag = nil
		end
		entry.titleId = titleId
		if titleId then
			local tag = TitleTag.Create(titleId, 1)
			if tag then
				tag.Parent = entry.billboard
				entry.tag = tag
			end
		end
	end
	local adornee = head(player)
	entry.billboard.Adornee = adornee :: any
	entry.billboard.Enabled = titleId ~= nil and adornee ~= nil and player:GetAttribute("HeldUid") == nil
end

local function track(player: Player)
	if entries[player] then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TitleTag"
	billboard.Size = UDim2.fromScale(Fx.TagWidth * STUDS_PER_PX, Fx.TagHeight * STUDS_PER_PX)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, Fx.StudsOffset, 0)
	billboard.MaxDistance = Fx.MaxDistance
	billboard.LightInfluence = 0
	billboard.ResetOnSpawn = false
	billboard.Enabled = false
	-- In PlayerGui, not the character, so a respawn never destroys it (Adornee follows).
	billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local entry: Entry = { billboard = billboard, tag = nil, titleId = nil, connections = {} }
	entries[player] = entry
	table.insert(
		entry.connections,
		player:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
			refresh(player)
		end)
	)
	table.insert(
		entry.connections,
		player:GetAttributeChangedSignal("HeldUid"):Connect(function()
			refresh(player)
		end)
	)
	table.insert(
		entry.connections,
		player.CharacterAdded:Connect(function(character: Model)
			character:WaitForChild("Head", 10)
			refresh(player)
		end)
	)
	refresh(player)
end

local function untrack(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	entry.billboard:Destroy()
	entries[player] = nil
end

-- Pauses tags that are hidden, far away or off-screen (MaxDistance hides the gui; this stops the
-- animation work too).
local function cull()
	local camera = Workspace.CurrentCamera
	for player, entry in entries do
		local tag = entry.tag
		if tag then
			local part: Instance? = entry.billboard.Adornee
			local active = false
			if entry.billboard.Enabled and part and part:IsA("BasePart") then
				local position = part.Position
				active = Lod.CameraDistance(position) <= Fx.MaxDistance
					and (camera == nil or Lod.InView(camera, position, 4))
			end
			TitleTag.SetActive(tag, active)
		end
		-- Re-adorn whenever the Head the tag should sit on changed: it streamed out or back in,
		-- arrived after CharacterAdded's wait timed out, or was replaced.
		if entry.billboard.Adornee ~= head(player) then
			refresh(player)
		end
	end
end

-- Coloured "[Title]" before a speaker's name in the chat window and bubbles. Fixed developer
-- strings only, so no filtering is needed; nothing here may yield.
local function onIncomingMessage(message: TextChatMessage): TextChatMessageProperties?
	local source = message.TextSource
	if not source then
		return nil
	end
	local speaker = Players:GetPlayerByUserId(source.UserId)
	local raw = if speaker then speaker:GetAttribute(ATTRIBUTE) else nil
	local def = if type(raw) == "string" then Titles.Get(raw) else nil
	if not def then
		return nil
	end
	local properties = Instance.new("TextChatMessageProperties")
	properties.PrefixText = `<font color="{TitleTag.Hex(def.id)}">[{def.name}]</font> {message.PrefixText}`
	return properties
end

function TitleController.Init() end

function TitleController.Start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(untrack)
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		TextChatService.OnIncomingMessage = onIncomingMessage
	end
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			cull()
		end
	end)
end

return TitleController
