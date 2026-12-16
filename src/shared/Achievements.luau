--!strict
-- Achievements: goals on your saved numbers (kills, wins, level...). Each
-- one unlocks once, gives `coins`, and, if `badgeId` is set, the Roblox
-- badge with that id (create the badges first: docs/badges.md). 0 = no
-- badge yet. Shared so the AWARDS panel can show progress; only the server
-- (AchievementService) unlocks them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Levels = require(ReplicatedStorage.Shared.Levels)

local Achievements = {}

-- The numbers achievements can look at (from saved data).
export type Stats = {
	kills: number,
	headshots: number,
	wins: number,
	matches: number,
	rankedWins: number,
	flawlessWins: number,
	streak: number, -- login streak, days
	rangeBest: number,
	xp: number,
}

export type Achievement = {
	read id: string,
	read name: string,
	read text: string,
	read stat: string, -- a Stats key, or "level"
	read goal: number,
	read coins: number,
	read badgeId: number,
}

local function a(
	id: string,
	name: string,
	text: string,
	stat: string,
	goal: number,
	coins: number,
	badgeId: number?
): Achievement
	return table.freeze({
		id = id,
		name = name,
		text = text,
		stat = stat,
		goal = goal,
		coins = coins,
		badgeId = badgeId or 0,
	})
end

Achievements.LIST = table.freeze({
	a("FirstBlood", "First Blood", "Get your first kill", "kills", 1, 50),
	a("Gunslinger", "Gunslinger", "Get 100 kills", "kills", 100, 300),
	a("Hitman", "Hitman", "Get 1000 kills", "kills", 1000, 1500),
	a("Headhunter", "Headhunter", "Land 50 headshot kills", "headshots", 50, 300),
	a("FirstWin", "First Win", "Win a match", "wins", 1, 50),
	a("Champion", "Champion", "Win 50 matches", "wins", 50, 500),
	a("Veteran", "Veteran", "Play 100 matches", "matches", 100, 400),
	a("Flawless", "Flawless", "Win a match without losing a round", "flawlessWins", 1, 200),
	a("Contender", "Contender", "Win 10 ranked matches", "rankedWins", 10, 300),
	a("Dedicated", "Dedicated", "Log in 7 days in a row", "streak", 7, 300),
	a("Marksman", "Marksman", "Score 3000 in the aim range", "rangeBest", 3000, 200),
	a("Level10", "Rising Star", "Reach level 10", "level", 10, 200),
	a("Level30", "Living Legend", "Reach level 30", "level", 30, 1000),
} :: { Achievement })

-- Current value of an achievement's stat.
function Achievements.value(achievement: Achievement, stats: Stats): number
	if achievement.stat == "level" then
		return (Levels.levelOf(stats.xp))
	end
	local value = (stats :: any)[achievement.stat]
	return if typeof(value) == "number" then value else 0
end

function Achievements.get(id: string): Achievement?
	for _, achievement in Achievements.LIST do
		if achievement.id == id then
			return achievement
		end
	end
	return nil
end

return Achievements
