--!strict
-- Tunable values. NOTE: replicated to clients, so nothing secret goes here,
-- and the server never trusts a value a client reports back.

return table.freeze({
	-- Placeholder name shown on the lobby wall. Change it whenever you like.
	GAME_NAME = "DUEL HALL",

	Lobby = table.freeze({
		LENGTH = 224, -- studs, along Z (spawn end at +Z, arena door at -Z)
		WIDTH = 40,
		HEIGHT = 28,
		BAY = 16, -- distance between the dark wall pillars
		TILE = 8, -- floor tile size
	}),

	Deagle = table.freeze({
		TOOL_NAME = "Deagle",
		TOOL_TIP = ".50 hand cannon",
		-- Where the gun sits in the hand. If it looks off in Studio, nudge
		-- this (e.g. CFrame.new(0, 0.1, 0)) and save; Rojo updates it live.
		GRIP = CFrame.new(0, 0, 0),
		-- How far the slide moves back when it is racked, in studs.
		SLIDE_TRAVEL = 0.22,
	}),
})
