--!strict
-- Ranked seasons. The current season comes from Config.Ranked.SEASONS by
-- date (Shared/Ranks.season), so a new one starts by itself.
--
-- A player's saved ranked numbers belong to one season (data.season). When
-- they are from an older season (on join, or a live server crossing the
-- start date) the season is closed for them:
--   * if they played ranked in it: coins for the best tier they reached
--     (Config.Ranked.SEASON_REWARDS) and an entry in seasonHistory,
--   * soft reset: MMR moves SOFT_RESET of the way back to START_MMR,
--   * season wins / losses / matches / peak start again.
-- Runs at most once per player per season (it checks data.season first).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local SeasonService = {}

local CHECK_EVERY = 60
local MAX_HISTORY = 20

-- Closes an old season for this player if needed. Safe to call any time.
function SeasonService.check(player: Player)
	local season = Ranks.season()
	local data = DataService.get(player)
	if not data or data.season == season.id then
		return
	end
	local reward = 0
	local reachedName = ""
	DataService.update(player, function(live)
		if live.season == season.id then
			return
		end
		local start = Config.Economy.START_MMR
		if live.season ~= 0 and live.rankedMatches > 0 then
			local tier = Ranks.tierOf(live.peakMmr)
			reachedName = tier.name
			reward = Config.Ranked.SEASON_REWARDS[tier.name] or 0
			live.coins += reward
			table.insert(
				live.seasonHistory,
				{ season = live.season, mmr = live.mmr, tier = tier.name }
			)
			while #live.seasonHistory > MAX_HISTORY do
				table.remove(live.seasonHistory, 1)
			end
		end
		live.mmr = math.floor(start + (live.mmr - start) * (1 - Config.Ranked.SOFT_RESET) + 0.5)
		live.season = season.id
		live.rankedWins = 0
		live.rankedLosses = 0
		live.rankedMatches = 0
		live.peakMmr = live.mmr
	end)
	if reward > 0 then
		Remotes.DuelNotice.fire(
			player,
			`{string.upper(season.name)} STARTED · {reachedName} REWARD +{reward} COINS`
		)
		Log.info("SeasonService", `{player.Name}: season reward {reward} ({reachedName})`)
	end
	DataService.saveSoon(player)
end

function SeasonService.start()
	DataService.onLoaded(SeasonService.check)
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			for _, player in Players:GetPlayers() do
				SeasonService.check(player)
			end
		end
	end)
	local season, endsAt = Ranks.season()
	Log.info(
		"SeasonService",
		`{season.name}{if endsAt
			then ` ends {os.date("!%Y-%m-%d", endsAt)}`
			else " (no end date yet)"}`
	)
end

return SeasonService
