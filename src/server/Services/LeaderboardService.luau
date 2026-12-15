--!strict
-- Global ranked leaderboard: one OrderedDataStore per season
-- ("RankedMMR_S<id>"), key = UserId, value = MMR.
--
-- Writes are batched: a finished ranked match only marks the new MMR, and
-- every LEADERBOARD_FLUSH seconds the changed ones are written (also when
-- the server closes). Every LEADERBOARD_REFRESH seconds the top
-- LEADERBOARD_SIZE are read and sent to every client. Only players who
-- finished their placement matches are listed. Clients never write here.
-- Every DataStore call is wrapped in pcall: if the store is down (or API
-- access is off in Studio) the list just stays as it was.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local LeaderboardService = {}

type Pending = { mmr: number, season: number }

local pending: { [number]: Pending } = {}
local names: { [number]: string } = {}
local stores: { [number]: OrderedDataStore } = {}
local view: Types.LeaderboardView? = nil
local warned = false

local function storeFor(season: number): OrderedDataStore?
	local existing = stores[season]
	if existing then
		return existing
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(`RankedMMR_S{season}`)
	end)
	if not ok then
		if not warned then
			warned = true
			Log.warn("LeaderboardService", `no DataStore access: {result}`)
		end
		return nil
	end
	stores[season] = result
	return result
end

local function nameOf(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	if player then
		names[userId] = player.DisplayName
		return player.DisplayName
	end
	local cached = names[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and typeof(name) == "string" then name else `Player {userId}`
	names[userId] = result
	return result
end

-- Marks a player's new MMR for the leaderboard of the current season.
function LeaderboardService.submit(userId: number, mmr: number)
	pending[userId] = { mmr = math.floor(mmr), season = Ranks.season().id }
end

local function flush()
	local batch = pending
	pending = {}
	for userId, entry in batch do
		local store = storeFor(entry.season)
		if not store then
			return
		end
		local ok, err = pcall(function()
			store:SetAsync(tostring(userId), entry.mmr)
		end)
		if not ok then
			Log.warn("LeaderboardService", `could not save MMR for {userId}: {err}`)
			-- Keep it for the next flush unless a newer value came in.
			if pending[userId] == nil then
				pending[userId] = entry
			end
		end
	end
end

local function refresh()
	local season, endsAt = Ranks.season()
	local store = storeFor(season.id)
	if not store then
		return
	end
	local ok, result = pcall(function()
		local pages = store:GetSortedAsync(false, Config.Ranked.LEADERBOARD_SIZE)
		return pages:GetCurrentPage()
	end)
	if not ok then
		Log.warn("LeaderboardService", `could not read the leaderboard: {result}`)
		return
	end
	local entries: { Types.LeaderboardEntry } = {}
	for i, item in result :: { { key: string, value: number } } do
		local userId = tonumber(item.key)
		if userId then
			table.insert(
				entries,
				{ rank = i, userId = userId, name = nameOf(userId), mmr = item.value }
			)
		end
	end
	local fresh: Types.LeaderboardView = {
		season = season.id,
		seasonName = season.name,
		endsAt = endsAt,
		entries = entries,
	}
	view = fresh
	Remotes.Leaderboard.fireAll(fresh)
end

function LeaderboardService.start()
	Players.PlayerAdded:Connect(function(player)
		local current = view
		if current then
			Remotes.Leaderboard.fire(player, current)
		end
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(Config.Ranked.LEADERBOARD_REFRESH)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Ranked.LEADERBOARD_FLUSH)
			flush()
		end
	end)
	game:BindToClose(flush)
end

return LeaderboardService
