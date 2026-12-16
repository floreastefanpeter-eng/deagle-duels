--!strict
-- Account level: XP from matches fills levels, and every level up to
-- MAX_ROAD gives the reward on the road below (coins, a skin or a title).
-- Past MAX_ROAD every level still gives Config.Levels.BEYOND_COINS.
--
-- Shared so the client can draw the XP bar and the reward road; the server
-- (LevelService) is the only one that gives XP and rewards.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Levels = {}

export type Reward = {
	read coins: number?,
	read skin: string?, -- Shared/Skins id (coins instead if already owned)
	read title: string?, -- id in Levels.TITLES
}

export type Title = {
	read id: string,
	read name: string,
	read level: number, -- unlocked at this level
	read color: Color3,
}

Levels.MAX_ROAD = 30

-- Titles shown above your head (pick one in the LEVEL panel).
Levels.TITLES = table.freeze({
	table.freeze({
		id = "Rookie",
		name = "Rookie",
		level = 1,
		color = Color3.fromRGB(200, 204, 210),
	}),
	table.freeze({
		id = "Gunslinger",
		name = "Gunslinger",
		level = 3,
		color = Color3.fromRGB(230, 170, 90),
	}),
	table.freeze({
		id = "Sharpshooter",
		name = "Sharpshooter",
		level = 8,
		color = Color3.fromRGB(90, 170, 255),
	}),
	table.freeze({
		id = "Deadeye",
		name = "Deadeye",
		level = 12,
		color = Color3.fromRGB(80, 220, 140),
	}),
	table.freeze({
		id = "Duelist",
		name = "Duelist",
		level = 18,
		color = Color3.fromRGB(180, 100, 255),
	}),
	table.freeze({
		id = "Outlaw",
		name = "Outlaw",
		level = 24,
		color = Color3.fromRGB(255, 80, 90),
	}),
	table.freeze({
		id = "Legend",
		name = "Legend",
		level = 30,
		color = Color3.fromRGB(255, 196, 40),
	}),
} :: { Title })

-- Skins on the road (the rest of the levels give coins).
local ROAD_SKINS: { [number]: string } = {
	[5] = "Desert",
	[10] = "Tiger",
	[15] = "Royal",
	[20] = "Frost",
	[25] = "Galaxy",
	[30] = "Dragon",
}

local road: { Reward } = {}
for level = 1, Levels.MAX_ROAD do
	local title: string? = nil
	for _, t in Levels.TITLES do
		if t.level == level then
			title = t.id
		end
	end
	local skin = ROAD_SKINS[level]
	local coins = if skin or level == 1 then nil else 50 + level * 5
	road[level] = table.freeze({ coins = coins, skin = skin, title = title })
end
-- ROAD[n] = what reaching level n gives.
Levels.ROAD = table.freeze(road)

-- XP needed to go from `level` to `level + 1`.
function Levels.xpToNext(level: number): number
	local c = Config.Levels
	return c.BASE_XP + c.STEP_XP * (math.min(level, Levels.MAX_ROAD) - 1)
end

-- Level for a total XP, plus XP into that level and XP the level needs.
function Levels.levelOf(xp: number): (number, number, number)
	local level = 1
	local left = math.max(0, xp)
	while left >= Levels.xpToNext(level) do
		left -= Levels.xpToNext(level)
		level += 1
	end
	return level, left, Levels.xpToNext(level)
end

-- What reaching `level` gives (past the road: coins only).
function Levels.reward(level: number): Reward
	return Levels.ROAD[level] or { coins = Config.Levels.BEYOND_COINS }
end

function Levels.title(id: string): Title?
	for _, t in Levels.TITLES do
		if t.id == id then
			return t
		end
	end
	return nil
end

return Levels
