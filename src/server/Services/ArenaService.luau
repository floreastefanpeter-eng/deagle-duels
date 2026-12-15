--!strict
-- A pool of arenas, so several matches can run at the same time.
--
-- An arena is one copy of one map (Workspace.Arenas.<Map>_<n>), built at
-- its own slot: Config.Maps.FIRST_ARENA + slot * ARENA_SPACING along Z.
-- One copy of every map is built when the server starts; a second copy of
-- a map is built the first time two matches want it at once, up to
-- Config.Match.MAX_ARENAS copies in total, and then reused. MatchService
-- takes a free one (acquire) and gives it back when the match ends
-- (release).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local MapBuilder = require(script.Parent.Parent.Maps.MapBuilder)
local Registry = require(script.Parent.Parent.Maps.Registry)

local ArenaService = {}

export type Arena = {
	slot: number,
	mapId: string,
	model: Model,
	spawns: { CFrame }, -- [1] and [2], facing each other
	busy: boolean,
}

local arenas: { Arena } = {}
local folder: Folder

local function build(mapId: string): Arena
	local def = Registry[mapId]
	assert(def, `unknown map {mapId}`)
	local slot = #arenas
	local centre = Config.Maps.FIRST_ARENA + Vector3.new(0, 0, slot * Config.Maps.ARENA_SPACING)
	local count = 1
	for _, arena in arenas do
		if arena.mapId == mapId then
			count += 1
		end
	end
	local model = MapBuilder.build(def, folder, centre, `{mapId}_{count}`)
	local spawns: { CFrame } = {}
	for _, d in model:GetDescendants() do
		local index = d:GetAttribute("SpawnIndex")
		if d:IsA("BasePart") and typeof(index) == "number" then
			spawns[index] = d.CFrame
		end
	end
	assert(spawns[1] and spawns[2], `map {mapId} needs SpawnIndex 1 and 2`)
	local arena: Arena =
		{ slot = slot, mapId = mapId, model = model, spawns = spawns, busy = false }
	table.insert(arenas, arena)
	return arena
end

-- True if a match could get an arena right now (any map).
function ArenaService.hasRoom(): boolean
	if #arenas < Config.Match.MAX_ARENAS then
		return true
	end
	for _, arena in arenas do
		if not arena.busy then
			return true
		end
	end
	return false
end

-- True if a copy of exactly `mapId` is free or can be built.
function ArenaService.hasRoomFor(mapId: string): boolean
	for _, arena in arenas do
		if arena.mapId == mapId and not arena.busy then
			return true
		end
	end
	return #arenas < Config.Match.MAX_ARENAS and Registry[mapId] ~= nil
end

-- A free copy of `mapId`, marked busy; builds one if needed and allowed.
-- Falls back to any free arena (another map) when the limit is reached,
-- unless `exact` (ranked must be on its own map).
function ArenaService.acquire(mapId: string, exact: boolean?): Arena?
	for _, arena in arenas do
		if arena.mapId == mapId and not arena.busy then
			arena.busy = true
			return arena
		end
	end
	if #arenas < Config.Match.MAX_ARENAS and Registry[mapId] then
		local arena = build(mapId)
		Log.info("ArenaService", `built another {mapId} (slot {arena.slot})`)
		arena.busy = true
		return arena
	end
	if exact then
		return nil
	end
	for _, arena in arenas do
		if not arena.busy then
			arena.busy = true
			return arena
		end
	end
	return nil
end

function ArenaService.release(arena: Arena)
	arena.busy = false
end

function ArenaService.busyCount(): number
	local busy = 0
	for _, arena in arenas do
		if arena.busy then
			busy += 1
		end
	end
	return busy
end

function ArenaService.init()
	folder = Instance.new("Folder")
	folder.Name = "Arenas"
	folder.Parent = Workspace
	for _, entry in Config.Maps.LIST do
		local ok, err = pcall(build, entry.id)
		if not ok then
			Log.warn("ArenaService", `could not build {entry.id}: {err}`)
		end
	end
	Log.info("ArenaService", `{#arenas} arena(s) ready`)
end

return ArenaService
