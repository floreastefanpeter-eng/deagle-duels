--!strict
-- Saved player data (stats, coins, skins, MMR), on top of ProfileStore.
--
-- ProfileStore does the hard, risky parts:
--   * session locking: a player's data is open on one server at a time, so
--     two servers can never overwrite each other (if another server still
--     has it, this one waits for it to save and let go),
--   * retries with backoff when Roblox's DataStores are busy or failing,
--   * autosave every few minutes, and saving everything on BindToClose
--     when the server shuts down.
-- On top of that we keep a schema version with upgrade steps (Schema),
-- repair broken values on load, and save right after every match.
--
-- If the data cannot be loaded the player is kicked with a message (never
-- playing with empty data that would later overwrite the real one).
-- Every change goes through DataService.update so the leaderboard values
-- and the stats screen stay in step. Clients can never write here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Schema = require(script.Parent.Parent.Data.Schema)

local DataService = {}

-- Installed by `wally install` into ServerScriptService.ServerPackages.
local packages = ServerScriptService:FindFirstChild("ServerPackages")
local packageModule = packages and packages:FindFirstChild("ProfileStore")
local ProfileStore: any = if packageModule and packageModule:IsA("ModuleScript")
	then (require :: any)(packageModule)
	else nil

local store: any = nil
local profiles: { [Player]: any } = {}
local loadedCallbacks: { (Player) -> () } = {}
local updatedCallbacks: { (Player) -> () } = {}

local function key(player: Player): string
	return `Player_{player.UserId}`
end

local missionById: { [string]: any } = {}
for _, mission in Config.Daily.MISSIONS do
	missionById[mission.id] = mission
end

local function viewOf(data: Schema.PlayerData): Types.ProfileView
	local daily: { Types.DailyMission } = {}
	for _, entry in data.daily do
		local mission = missionById[entry.id]
		if mission then
			table.insert(daily, {
				id = entry.id,
				text = mission.text,
				progress = math.min(entry.progress, mission.goal),
				goal = mission.goal,
				reward = mission.reward,
				done = entry.done,
			})
		end
	end
	return {
		wins = data.wins,
		losses = data.losses,
		kills = data.kills,
		deaths = data.deaths,
		headshots = data.headshots,
		matches = data.matches,
		coins = data.coins,
		mmr = data.mmr,
		ownedSkins = table.clone(data.ownedSkins),
		equippedSkin = data.equippedSkin,
		season = data.season,
		rankedWins = data.rankedWins,
		rankedLosses = data.rankedLosses,
		rankedMatches = data.rankedMatches,
		peakMmr = data.peakMmr,
		daily = daily,
		dailyResetsAt = (data.dailyDay + 1) * 86400,
		streak = data.streak,
		settings = table.clone(data.settings),
		xp = data.xp,
		title = data.title,
		rangeBest = data.rangeBest,
		tutorialDone = data.tutorialDone,
		achievements = table.clone(data.achievements),
		flawlessWins = data.flawlessWins,
	}
end

-- Player list columns (Coins, Wins). Only the server writes them.
local function setLeaderstats(player: Player, data: Schema.PlayerData)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	for _, entry in { { "Wins", data.wins }, { "Coins", data.coins } } do
		local name, value = entry[1] :: string, entry[2] :: number
		local holder = (stats :: Instance):FindFirstChild(name)
		if not holder then
			holder = Instance.new("IntValue")
			holder.Name = name
			holder.Parent = stats
		end
		(holder :: IntValue).Value = value
	end
end

local function publish(player: Player, data: Schema.PlayerData)
	setLeaderstats(player, data)
	Remotes.ProfileData.fire(player, viewOf(data))
end

local function load(player: Player)
	local profile = store:StartSessionAsync(key(player), {
		-- Stop waiting (for another server to let go) if they leave.
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		if player.Parent == Players then
			Log.warn("DataService", `could not load data for {player.Name}`)
			player:Kick("Your saved data could not be loaded. Please rejoin in a moment.")
		end
		return
	end
	profile:AddUserId(player.UserId) -- lets Roblox data-deletion requests find it
	profile:Reconcile() -- fills in fields added to the template since
	profile.Data = Schema.upgrade(profile.Data)

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if player.Parent == Players then
			-- Another server took the data (rare): never keep playing on a
			-- copy that can no longer be saved.
			player:Kick("Your data was opened on another server. Please rejoin.")
		end
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	profiles[player] = profile
	publish(player, profile.Data)
	for _, callback in loadedCallbacks do
		task.spawn(callback, player)
	end
end

-- False when ProfileStore is not installed (nothing is saved then).
function DataService.enabled(): boolean
	return store ~= nil
end

-- True once the player's saved data is loaded (matches need it).
function DataService.isLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

-- A copy of the player's data, for reading only.
function DataService.get(player: Player): Schema.PlayerData?
	local profile = profiles[player]
	return if profile then table.clone(profile.Data) else nil
end

-- Changes the player's data. `change` gets the live table; the result is
-- saved with the next save and shown to the player.
function DataService.update(player: Player, change: (data: Schema.PlayerData) -> ()): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	change(profile.Data)
	publish(player, profile.Data)
	for _, callback in updatedCallbacks do
		task.defer(callback, player)
	end
	return true
end

-- Called (deferred) after every DataService.update of a player.
function DataService.onUpdated(callback: (Player) -> ())
	table.insert(updatedCallbacks, callback)
end

-- Ask ProfileStore to save soon (after a match), not only on autosave.
function DataService.saveSoon(player: Player)
	local profile = profiles[player]
	if profile and profile:IsActive() then
		profile:Save()
	end
end

function DataService.onLoaded(callback: (Player) -> ())
	table.insert(loadedCallbacks, callback)
end

function DataService.init()
	if not ProfileStore then
		Log.warn(
			"DataService",
			"ProfileStore is missing: run `wally install` in the project folder. Data will NOT be saved."
		)
		return
	end
	store = ProfileStore.New(Schema.STORE_NAME, Schema.Template)
end

function DataService.start()
	if not store then
		return
	end
	Players.PlayerAdded:Connect(function(player)
		load(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		-- Deferred, so other PlayerRemoving handlers (a forfeit counted as a
		-- loss) still write to the data before it is saved and released.
		task.defer(function()
			local profile = profiles[player]
			profiles[player] = nil
			if profile then
				profile:EndSession()
			end
		end)
	end)
	Log.info("DataService", `saving to DataStore "{Schema.STORE_NAME}"`)
end

return DataService
