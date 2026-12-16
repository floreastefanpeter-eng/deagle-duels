--!strict
-- Achievements (Shared/Achievements). After every change to a player's
-- saved data this checks every achievement they do not have yet; one that
-- reached its goal is unlocked, pays its coins, tells the player
-- (AchievementUnlocked) and, if it has a badgeId, awards that Roblox
-- badge. On join, badges of achievements unlocked earlier are awarded
-- again if missing (e.g. the badge was created later).
-- There is no remote that unlocks anything: all from server-side data.

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local Schema = require(script.Parent.Parent.Data.Schema)

local AchievementService = {}

local checking: { [Player]: boolean } = {}

local function statsOf(data: Schema.PlayerData): Achievements.Stats
	return {
		kills = data.kills,
		headshots = data.headshots,
		wins = data.wins,
		matches = data.matches,
		rankedWins = data.rankedWins,
		flawlessWins = data.flawlessWins,
		streak = data.streak,
		rangeBest = data.rangeBest,
		xp = data.xp,
	}
end

local function award(player: Player, badgeId: number)
	if badgeId == 0 then
		return
	end
	task.spawn(function()
		local ok, hasIt =
			pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, badgeId)
		if ok and hasIt then
			return
		end
		local awarded, err =
			pcall(BadgeService.AwardBadgeAsync, BadgeService, player.UserId, badgeId)
		if not awarded then
			Log.warn("AchievementService", `badge {badgeId} for {player.Name} failed: {err}`)
		end
	end)
end

local function check(player: Player)
	if checking[player] or player.Parent ~= Players then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local stats = statsOf(data)
	local fresh: { Achievements.Achievement } = {}
	for _, achievement in Achievements.LIST do
		if
			not table.find(data.achievements, achievement.id)
			and Achievements.value(achievement, stats) >= achievement.goal
		then
			table.insert(fresh, achievement)
		end
	end
	if #fresh == 0 then
		return
	end
	checking[player] = true
	DataService.update(player, function(live)
		for _, achievement in fresh do
			if not table.find(live.achievements, achievement.id) then
				table.insert(live.achievements, achievement.id)
				live.coins += achievement.coins
			end
		end
	end)
	checking[player] = nil
	for _, achievement in fresh do
		Remotes.AchievementUnlocked.fire(player, {
			id = achievement.id,
			name = achievement.name,
			coins = achievement.coins,
		})
		award(player, achievement.badgeId)
		Log.info("AchievementService", `{player.Name} unlocked {achievement.id}`)
	end
	DataService.saveSoon(player)
end

function AchievementService.start()
	DataService.onUpdated(check)
	DataService.onLoaded(function(player)
		local data = DataService.get(player)
		if data then
			for _, id in data.achievements do
				local achievement = Achievements.get(id)
				if achievement then
					award(player, achievement.badgeId)
				end
			end
		end
		check(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		checking[player] = nil
	end)
end

return AchievementService
