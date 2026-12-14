--!strict
-- A pool of arenas, so several matches can run at the same time.
--
-- Each arena is a full copy of the map, built ARENA_SPACING studs after the
-- previous one (Workspace.Arenas.Arena1, Arena2, ...). ARENAS_AT_START are
-- built when the server starts; more are built the first time they are
-- needed, up to MAX_ARENAS, and then reused. MatchService takes a free one
-- (acquire) and gives it back when the match ends (release).
--
-- Phase 3 adds more maps; for now every arena is the cartoon farm.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Farm = require(script.Parent.Parent.World.Farm)

local ArenaService = {}

export type Arena = {
	id: number,
	model: Model,
	spawns: { CFrame }, -- [1] and [2], facing each other
	busy: boolean,
}

local arenas: { Arena } = {}
local folder: Folder

local function build(id: number): Arena
	local centre = Config.Maps.Farm.ORIGIN + Vector3.new(0, 0, (id - 1) * Config.Maps.ARENA_SPACING)
	local model = Farm.build(folder, centre, `Arena{id}`)
	local spawns: { CFrame } = {}
	for _, child in model:GetChildren() do
		local index = child:GetAttribute("SpawnIndex")
		if child:IsA("BasePart") and typeof(index) == "number" then
			spawns[index] = child.CFrame
		end
	end
	assert(spawns[1] and spawns[2], "arena map needs SpawnIndex 1 and 2")
	local arena: Arena = { id = id, model = model, spawns = spawns, busy = false }
	arenas[id] = arena
	return arena
end

-- A free arena, marked busy, or nil if all MAX_ARENAS are in use.
function ArenaService.acquire(): Arena?
	for _, arena in arenas do
		if not arena.busy then
			arena.busy = true
			return arena
		end
	end
	if #arenas >= Config.Match.MAX_ARENAS then
		return nil
	end
	local arena = build(#arenas + 1)
	Log.info("ArenaService", `built arena {arena.id}`)
	arena.busy = true
	return arena
end

function ArenaService.release(arena: Arena)
	arena.busy = false
end

function ArenaService.counts(): (number, number)
	local busy = 0
	for _, arena in arenas do
		if arena.busy then
			busy += 1
		end
	end
	return busy, #arenas
end

function ArenaService.init()
	folder = Instance.new("Folder")
	folder.Name = "Arenas"
	folder.Parent = Workspace
	for id = 1, Config.Match.ARENAS_AT_START do
		build(id)
	end
	Log.info("ArenaService", `{#arenas} arena(s) ready`)
end

return ArenaService
