-- Loads the REAL game modules outside Roblox (via Lune) so every sim runs against the
-- same numbers the game ships. Shared by economy.luau and longhorizon.luau.
--
-- Run sims from the repository root: module paths are relative to it.
-- This file is tooling only: it is not under src/, so Rojo never syncs it.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Loader = {}

-- Minimal stand-in for Roblox's Random, backed by math.random.
local RandomShim = {}
RandomShim.__index = RandomShim
function RandomShim.new()
	return setmetatable({}, RandomShim)
end
function RandomShim:NextNumber(min: number?, max: number?): number
	local lo, hi = min or 0, max or 1
	return lo + math.random() * (hi - lo)
end
function RandomShim:NextInteger(min: number, max: number): number
	return math.random(min, max)
end
Loader.Random = RandomShim

-- Fake Instance tree so `require(script.Parent.X)` resolves against the filesystem.
local function makeNode(path: string, name: string, parent: any): any
	local node = { Name = name, Parent = parent, _path = path, _children = {} }
	setmetatable(node, {
		__index = function(self, key)
			return rawget(self, "_children")[key]
		end,
	})
	if fs.isDir(path) then
		for _, entry in fs.readDir(path) do
			local childName = string.gsub(entry, "%.luau$", "")
			node._children[childName] = makeNode(path .. "/" .. entry, childName, node)
		end
	end
	return node
end

local cache: { [any]: any } = {}
local function requireNode(node: any): any
	if cache[node] ~= nil then
		return cache[node]
	end
	local env = {
		script = node,
		require = requireNode,
		Random = RandomShim,
		Color3 = (roblox :: any).Color3,
		Enum = (roblox :: any).Enum,
		NumberRange = (roblox :: any).NumberRange, -- Config/Monetization (Gold Aura), Config/FinishFx
		Vector3 = (roblox :: any).Vector3, -- Config/FinishFx
		warn = print,
	}
	local chunk = luau.load(fs.readFile(node._path), { debugName = node.Name, environment = env })
	local result = chunk()
	cache[node] = result
	return result
end

-- ReplicatedStorage.Shared, e.g. `Loader.Shared.Config.Rods`.
Loader.Shared = makeNode("src/shared", "Shared", nil)
-- ServerScriptService.Server, for the few pure server modules (GameEvents).
Loader.Server = makeNode("src/server", "Server", nil)
Loader.Require = requireNode

return Loader
