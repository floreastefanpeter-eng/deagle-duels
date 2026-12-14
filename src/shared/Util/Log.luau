--!strict
-- Tiny logging helper so every message is tagged with the game name.

local Log = {}

function Log.info(source: string, message: string)
	print(`[DeagleDuels:{source}] {message}`)
end

function Log.warn(source: string, message: string)
	warn(`[DeagleDuels:{source}] {message}`)
end

return Log
