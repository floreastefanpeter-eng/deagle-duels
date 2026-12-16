--!strict
-- Match modes (values in Config.Modes) and which one is featured now.
-- The featured mode depends only on the time, so every server and every
-- client agree on it without talking to each other.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Modes = {}

export type Mode = {
	read name: string,
	read teams: number,
	read teamSize: number,
	read winRounds: number,
	read headshotOnly: boolean,
	read quickDraw: boolean,
}

local LIST = Config.Modes.LIST :: { [string]: Mode }

function Modes.get(id: string): Mode?
	return LIST[id]
end

-- Players needed to start a match of this mode.
function Modes.players(mode: Mode): number
	return mode.teams * mode.teamSize
end

-- The featured mode id at unix time `time` (default: now, server time),
-- and the unix time it changes.
function Modes.featured(time: number?): (string, number)
	local at = time or Workspace:GetServerTimeNow()
	local period = Config.Modes.ROTATION_TIME
	local slot = math.floor(at / period)
	local rotation = Config.Modes.ROTATION
	return rotation[slot % #rotation + 1], (slot + 1) * period
end

return table.freeze(Modes)
