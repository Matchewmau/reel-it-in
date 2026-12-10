--!strict
-- Pooled Highlight manager staying safely under Roblox's 31-Highlight engine limit.
-- Prioritizes social flex and rare pond creatures over low-priority interact cues,
-- evicting the oldest lowest-priority highlight when the pool cap is reached.

local Workspace = game:GetService("Workspace")

export type Priority = "Flex" | "RarePond" | "Interact"

type Entry = {
	key: string,
	highlight: Highlight,
	adornee: Instance,
	priority: Priority,
	rank: number,
	order: number,
	ancestryConn: RBXScriptConnection,
}

local HighlightPool = {}

local MAX_HIGHLIGHTS = 18
local FOLDER_NAME = "HighlightPool"
local DEFAULT_FILL_TRANSPARENCY = 0.75
local DEFAULT_OUTLINE_TRANSPARENCY = 0.15

local active: { [string]: Entry } = {}
local inactive: { Highlight } = {}
local activeCount = 0
local nextOrder = 0

local function priorityRank(priority: Priority): number
	if priority == "Flex" then
		return 3
	elseif priority == "RarePond" then
		return 2
	end
	return 1
end

local function ensureFolder(): Folder
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = Workspace
	return created
end

local function createHighlight(): Highlight
	local h = Instance.new("Highlight")
	h.Name = "PooledHighlight"
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Enabled = false
	h.Adornee = nil
	h.Parent = ensureFolder()
	return h
end

local function recycleEntry(entry: Entry)
	entry.ancestryConn:Disconnect()
	active[entry.key] = nil
	activeCount -= 1

	local h = entry.highlight
	h.Enabled = false
	h.Adornee = nil
	if h.Parent ~= nil then
		table.insert(inactive, h)
	end
end

local function configureHighlight(
	h: Highlight,
	adornee: Instance,
	fillColor: Color3,
	outlineColor: Color3,
	fillTransparency: number?,
	outlineTransparency: number?
)
	h.Adornee = adornee
	h.FillColor = fillColor
	h.OutlineColor = outlineColor
	h.FillTransparency = if fillTransparency ~= nil then fillTransparency else DEFAULT_FILL_TRANSPARENCY
	h.OutlineTransparency = if outlineTransparency ~= nil then outlineTransparency else DEFAULT_OUTLINE_TRANSPARENCY
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Enabled = true
	if h.Parent == nil then
		h.Parent = ensureFolder()
	end
end

local function findEvictionVictim(incomingRank: number): Entry?
	local victim: Entry? = nil
	for _, entry in active do
		if entry.rank <= incomingRank then
			if not victim or entry.rank < victim.rank or (entry.rank == victim.rank and entry.order < victim.order) then
				victim = entry
			end
		end
	end
	return victim
end

function HighlightPool.Acquire(
	key: string,
	adornee: Instance,
	fillColor: Color3,
	outlineColor: Color3,
	fillTransparency: number?,
	outlineTransparency: number?,
	priority: Priority?
): Highlight?
	local prio: Priority = priority or "Interact"
	local rank = priorityRank(prio)

	local existing = active[key]
	if existing then
		if existing.adornee ~= adornee then
			existing.ancestryConn:Disconnect()
			existing.adornee = adornee
			existing.ancestryConn = adornee.AncestryChanged:Connect(function()
				if not adornee:IsDescendantOf(game) then
					HighlightPool.Release(key)
				end
			end)
		end
		nextOrder += 1
		existing.priority = prio
		existing.rank = rank
		existing.order = nextOrder
		configureHighlight(existing.highlight, adornee, fillColor, outlineColor, fillTransparency, outlineTransparency)
		return existing.highlight
	end

	if activeCount >= MAX_HIGHLIGHTS then
		local victim = findEvictionVictim(rank)
		if not victim then
			return nil
		end
		recycleEntry(victim)
	end

	local highlight = table.remove(inactive) or createHighlight()
	configureHighlight(highlight, adornee, fillColor, outlineColor, fillTransparency, outlineTransparency)

	nextOrder += 1
	local conn = adornee.AncestryChanged:Connect(function()
		if not adornee:IsDescendantOf(game) then
			HighlightPool.Release(key)
		end
	end)

	active[key] = {
		key = key,
		highlight = highlight,
		adornee = adornee,
		priority = prio,
		rank = rank,
		order = nextOrder,
		ancestryConn = conn,
	}
	activeCount += 1

	return highlight
end

function HighlightPool.Release(key: string)
	local entry = active[key]
	if not entry then
		return
	end
	recycleEntry(entry)
end

function HighlightPool.ClearAll()
	local keys: { string } = {}
	for key in active do
		table.insert(keys, key)
	end
	for _, key in keys do
		HighlightPool.Release(key)
	end
end

function HighlightPool.GetActiveCount(): number
	return activeCount
end

return HighlightPool
