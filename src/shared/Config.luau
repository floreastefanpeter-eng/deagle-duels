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
		-- Holster on the right hip: how far out from the side of the hips
		-- (studs) and how many degrees the muzzle tilts forward.
		HOLSTER_OUT = 0.17,
		HOLSTER_TILT = 8,
	}),

	Farm = table.freeze({
		-- The farm is built in the same place, far from the lobby.
		ORIGIN = Vector3.new(3000, 0, 0),
	}),

	Duel = table.freeze({
		PLAYERS = 2,
		-- Seconds before the duelists still standing go back to the lobby.
		RETURN_DELAY = 4,
		-- In Studio with only you in the server, the door sends you to the
		-- farm alone so you can look around. Never happens in a live game.
		STUDIO_SOLO = true,
	}),
})
