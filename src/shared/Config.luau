--!strict
-- Every tunable value of the game lives here, grouped by system.
--
-- NOTE: this module is replicated to clients, so nothing secret goes here,
-- and the server never trusts a value a client reports back: it always
-- checks against its own copy of these numbers.

return table.freeze({
	-- Placeholder name shown on the lobby wall. Change it whenever you like.
	GAME_NAME = "DUEL HALL",

	-- Weapon balance and feel (the Deagle).
	Weapon = table.freeze({
		TOOL_NAME = "Deagle",
		TOOL_TIP = ".50 hand cannon",

		MAGAZINE = 7,
		FIRE_INTERVAL = 0.3, -- seconds between shots (semi-automatic)
		RELOAD_TIME = 1.6,
		RANGE = 300, -- studs
		BODY_DAMAGE = 35, -- 3 body shots
		HEAD_DAMAGE = 100, -- 1 headshot

		-- Look and feel only (no gameplay effect).
		-- Where the gun sits in the hand. If it looks off in Studio, nudge
		-- this (e.g. CFrame.new(0, 0.1, 0)) and save; Rojo updates it live.
		GRIP = CFrame.new(0, 0, 0),
		SLIDE_TRAVEL = 0.22, -- studs the slide moves back when racked
		HOLSTER_OUT = 0.17, -- studs out from the side of the hips
		HOLSTER_TILT = 8, -- degrees the holstered muzzle tilts forward
		AIM_YAW = 12, -- degrees the first-person arm swings to the centre
	}),

	-- Matches between players.
	Match = table.freeze({
		PLAYERS = 2,
		-- Seconds before the players still standing go back to the lobby.
		RETURN_DELAY = 4,
		-- In Studio with only you in the server, the arena door sends you
		-- to the map alone so you can look around. Never in a live game.
		STUDIO_SOLO = true,
	}),

	Movement = table.freeze({
		LOBBY_WALK_SPEED = 32, -- fast in the lobby, to get places quickly
		MATCH_WALK_SPEED = 16, -- Roblox default
	}),

	Lobby = table.freeze({
		LENGTH = 128, -- studs, along Z (spawn end at +Z, arena door at -Z)
		WIDTH = 32,
		HEIGHT = 24,
		BAY = 16, -- distance between the dark wall pillars
		TILE = 8, -- floor tile size
	}),

	Maps = table.freeze({
		-- Maps are built in the same place, far away from the lobby.
		Farm = table.freeze({
			ORIGIN = Vector3.new(3000, 0, 0),
		}),
	}),

	-- How many times per second each player may call each remote. A call
	-- over the limit is dropped by the server. `burst` = calls allowed in
	-- a quick burst before the per-second rate kicks in.
	RateLimits = table.freeze({
		FireDeagle = table.freeze({ rate = 5, burst = 3 }),
		ReloadDeagle = table.freeze({ rate = 2, burst = 2 }),
	}),
})
