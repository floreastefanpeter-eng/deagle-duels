--!strict
-- Tunable values. NOTE: replicated to clients, so nothing secret goes here,
-- and the server never trusts a value a client reports back.

return table.freeze({
	-- Placeholder name shown on the lobby wall. Change it whenever you like.
	GAME_NAME = "DUEL HALL",

	Lobby = table.freeze({
		LENGTH = 128, -- studs, along Z (spawn end at +Z, arena door at -Z)
		WIDTH = 32,
		HEIGHT = 24,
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

		-- Shooting. The server checks every shot against these numbers.
		MAGAZINE = 7,
		FIRE_INTERVAL = 0.3, -- seconds between shots (semi-automatic)
		RELOAD_TIME = 1.6,
		RANGE = 300, -- studs
		BODY_DAMAGE = 35, -- 3 body shots
		HEAD_DAMAGE = 100, -- 1 headshot
		-- In first person the gun is held where you look; this swings the
		-- arm a little towards the middle of the screen (degrees).
		AIM_YAW = 12,
	}),

	Farm = table.freeze({
		-- The farm is built in the same place, far from the lobby.
		ORIGIN = Vector3.new(3000, 0, 0),
	}),

	Movement = table.freeze({
		LOBBY_WALK_SPEED = 32, -- fast in the lobby, to get places quickly
		DUEL_WALK_SPEED = 16, -- Roblox default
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
