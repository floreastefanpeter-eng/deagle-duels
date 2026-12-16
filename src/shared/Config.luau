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
		-- Damage per hit zone (players have 100 health).
		HEAD_DAMAGE = 100, -- 1 headshot always kills
		BODY_DAMAGE = 35, -- torso and arms: 3 shots
		LEG_DAMAGE = 25, -- legs and feet: 4 shots

		-- Server checks (anti-cheat), with some slack for network lag.
		-- A shot counts only if at least FIRE_INTERVAL * FIRE_RATE_TOLERANCE
		-- seconds passed since the last one that counted.
		FIRE_RATE_TOLERANCE = 0.85,
		-- The client says where it fired from (its camera). The server uses
		-- that point only if it is this close to the head as the server sees
		-- it and no wall is in between; otherwise it fires from the head.
		MAX_ORIGIN_OFFSET = 6, -- studs

		-- Look and feel only (no gameplay effect).
		-- Where the gun sits in the hand. If it looks off in Studio, nudge
		-- this (e.g. CFrame.new(0, 0.1, 0)) and save; Rojo updates it live.
		GRIP = CFrame.new(0, 0, 0),
		SLIDE_TRAVEL = 0.22, -- studs the slide moves back when racked
		HOLSTER_OUT = 0.17, -- studs out from the side of the hips
		HOLSTER_TILT = 8, -- degrees the holstered muzzle tilts forward
		AIM_YAW = 12, -- degrees the first-person arm swings to the centre
	}),

	-- Lag compensation: the server remembers where every character was
	-- over the last HISTORY seconds, and checks a shot against where the
	-- target was on the shooter's screen (their ping, plus the delay Roblox
	-- adds to smooth other players' movement), never more than MAX_REWIND
	-- seconds in the past. The shot hits if it hits either the rewound or
	-- the current position.
	Lag = table.freeze({
		HISTORY = 1,
		MAX_REWIND = 0.35,
		INTERPOLATION_DELAY = 0.1,
	}),

	-- What you see when you are killed.
	KillCam = table.freeze({
		TIME = 2, -- seconds the camera shows your killer
		END_DISTANCE = 7, -- studs from the killer where the camera stops
	}),

	-- Sound ids. These are sounds that ship with Roblox, used as
	-- placeholders; swap in any audio from the Creator Store (Toolbox >
	-- Audio) as "rbxassetid://<number>".
	Sounds = table.freeze({
		FIRE = table.freeze({ id = "rbxasset://sounds/Rocket shot.wav", volume = 0.7, speed = 1.9 }),
		EMPTY = table.freeze({ id = "rbxasset://sounds/switch.wav", volume = 0.6, speed = 1.4 }),
		RELOAD = table.freeze({ id = "rbxasset://sounds/clickfast.wav", volume = 0.8, speed = 0.8 }),
		HIT = table.freeze({ id = "rbxasset://sounds/hit.wav", volume = 0.8, speed = 1.3 }),
		HEADSHOT = table.freeze({
			id = "rbxasset://sounds/electronicpingshort.wav",
			volume = 1,
			speed = 1.25,
		}),
		KILL = table.freeze({ id = "rbxasset://sounds/snap.wav", volume = 1, speed = 0.7 }),
	}),

	-- Studio-only test switches. They do nothing in a live game.
	Debug = table.freeze({
		-- true: your client ignores its own fire-rate limit, so you can
		-- check that the server rejects shots that come too fast.
		SPAM_FIRE = false,
	}),

	-- 1v1 matches: rounds until someone has WIN_ROUNDS.
	Match = table.freeze({
		WIN_ROUNDS = 5, -- first to 5 round wins takes the match
		ROUND_TIME = 60, -- seconds; then the one with more health wins the round
		COUNTDOWN = 3, -- 3-2-1 before each round, players frozen
		ROUND_END_DELAY = 3, -- seconds between rounds (kill cam plays here)
		MATCH_END_DELAY = 6, -- seconds on the end screen before the lobby
		MAX_ARENAS = 10, -- most matches at the same time on one server
		-- One copy of every map is built when the server starts; more
		-- copies are built when needed (up to MAX_ARENAS in total).
	}),

	-- Coins and stats earned from matches (saved, see Data/DataService).
	Economy = table.freeze({
		COINS_WIN = 50,
		COINS_LOSS = 15,
		COINS_PER_KILL = 5, -- each round you win by a kill
		COINS_PER_HEADSHOT = 3, -- extra, on top of the kill
		-- When the opponent leaves or forfeits: you get the win, but only
		-- these coins (so leaving on purpose cannot farm coins).
		COINS_FORFEIT_WIN = 20,
		-- Matches against the training bot: coins are multiplied by this,
		-- and wins / losses / kills / MMR are not counted.
		BOT_COIN_MULTIPLIER = 0.2,
		START_MMR = 1000,
	}),

	-- Robux purchases (developer products). productId 0 = switched off.
	-- Create the products on the Creator Dashboard first, then put their
	-- ids here (see docs/robux-purchases.md). Skins can also have a
	-- productId in Shared/Skins.luau.
	Shop = table.freeze({
		COIN_PACKS = table.freeze({
			table.freeze({ productId = 0, coins = 500, name = "500 Coins" }),
			table.freeze({ productId = 0, coins = 1500, name = "1500 Coins" }),
		}),
		MAX_SAVED_RECEIPTS = 50, -- receipt ids kept to stop double grants
	}),

	-- Respawning outside matches (the server spawns everyone itself).
	Respawn = table.freeze({
		TIME = 3, -- seconds after dying in the lobby
	}),

	-- The training bot ("TRAIN VS BOT" in the lobby).
	Bot = table.freeze({
		NAME = "Training Bot",
		WALK_SPEED = 12,
		REACTION_TIME = 0.6, -- seconds it must see you before shooting
		FIRE_INTERVAL = 0.75, -- slower than the gun allows, on purpose
		AIM_SPREAD = 3.5, -- degrees of random aim error per shot
		HEAD_AIM_CHANCE = 0.2, -- how often it aims at the head (else the chest)
		STRAFE_WIDTH = 4, -- metres left/right it wanders around its spot
		THINK_INTERVAL = 0.1, -- seconds between decisions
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
		-- Every map players can play on: id (as in src/server/Maps) and the
		-- name shown in the map vote.
		LIST = table.freeze({
			table.freeze({ id = "Farm", name = "Sunny Farm" }),
			table.freeze({ id = "Warehouse", name = "Warehouse" }),
			table.freeze({ id = "Western", name = "Western Street" }),
			table.freeze({ id = "Rooftop", name = "Rooftop Night" }),
			table.freeze({ id = "Ranked", name = "Ranked Arena" }),
		}),
		VOTE_OPTIONS = 3, -- maps offered in each vote
		VOTE_TIME = 10, -- seconds to vote (ends early once everyone voted)

		-- Maps are built in the same place, far away from the lobby. Each
		-- running match gets its own copy of a map; copies sit
		-- ARENA_SPACING studs apart, starting at FIRST_ARENA.
		FIRST_ARENA = Vector3.new(3000, 0, 0),
		ARENA_SPACING = 600,
		-- Where Maps/Preview builds a map for decorating in Studio.
		PREVIEW_CENTRE = Vector3.new(0, 0, -3000),
	}),

	-- How many times per second each player may call each remote. A call
	-- over the limit is dropped by the server. `burst` = calls allowed in
	-- a quick burst before the per-second rate kicks in.
	-- Player settings (SETTINGS panel): min, max, step and default of each.
	Settings = table.freeze({
		SENSITIVITY = table.freeze({ min = 0.2, max = 3, step = 0.1, default = 1 }),
		FOV = table.freeze({ min = 60, max = 100, step = 5, default = 70 }),
		VOLUME = table.freeze({ min = 0, max = 1, step = 0.1, default = 1 }),
	}),

	-- Daily missions: COUNT of these each day (picked per player, new set at
	-- 00:00 UTC). event = what counts (MatchService reports it, never from
	-- bot matches): Match, Win, Kill, Headshot, RoundWin, RankedWin.
	-- Finishing one gives `reward` coins at once.
	Daily = table.freeze({
		COUNT = 3,
		MISSIONS = table.freeze({
			table.freeze({
				id = "Play3",
				text = "Play 3 matches",
				event = "Match",
				goal = 3,
				reward = 40,
			}),
			table.freeze({
				id = "Win2",
				text = "Win 2 matches",
				event = "Win",
				goal = 2,
				reward = 60,
			}),
			table.freeze({
				id = "Kills10",
				text = "Get 10 kills",
				event = "Kill",
				goal = 10,
				reward = 50,
			}),
			table.freeze({
				id = "Kills25",
				text = "Get 25 kills",
				event = "Kill",
				goal = 25,
				reward = 90,
			}),
			table.freeze({
				id = "Heads5",
				text = "Land 5 headshot kills",
				event = "Headshot",
				goal = 5,
				reward = 70,
			}),
			table.freeze({
				id = "Rounds12",
				text = "Win 12 rounds",
				event = "RoundWin",
				goal = 12,
				reward = 60,
			}),
			table.freeze({
				id = "Ranked1",
				text = "Win a ranked match",
				event = "RankedWin",
				goal = 1,
				reward = 80,
			}),
		}),
		-- Login streak: coins for day 1, 2, 3... of logging in every day
		-- (day 7 and on get the last value). Missing a day starts again.
		STREAK_REWARDS = table.freeze({ 25, 35, 50, 70, 90, 120, 200 }),
	}),

	-- Promo codes (type them in the DAILY panel). Not case sensitive. Each
	-- gives coins and / or a skin id from Shared/Skins, once per player.
	-- expiresAt = unix time (UTC) after which it stops working; nil = never.
	PromoCodes = table.freeze({
		DEAGLE = table.freeze({ coins = 250 }),
		DUELHALL = table.freeze({ coins = 100, skin = "Olive" }),
	}) :: { [string]: { coins: number?, skin: string?, expiresAt: number? } },
	PROMO_MAX_FAILS = 8, -- wrong codes before a player must wait
	PROMO_LOCK_TIME = 300, -- seconds they wait

	-- Match modes. Duel (1v1) is always on; one of ROTATION is the featured
	-- mode and changes every ROTATION_TIME seconds (same for every server).
	-- teams x teamSize players per match; winRounds = rounds to win it.
	Modes = table.freeze({
		LIST = table.freeze({
			Duel = table.freeze({
				name = "1V1 DUEL",
				teams = 2,
				teamSize = 1,
				winRounds = 5,
				headshotOnly = false,
				quickDraw = false,
			}),
			TwoVTwo = table.freeze({
				name = "2V2",
				teams = 2,
				teamSize = 2,
				winRounds = 5,
				headshotOnly = false,
				quickDraw = false,
			}),
			FFA = table.freeze({
				name = "FREE FOR ALL",
				teams = 4,
				teamSize = 1,
				winRounds = 3,
				headshotOnly = false,
				quickDraw = false,
			}),
			Headshot = table.freeze({
				name = "HEADSHOTS ONLY",
				teams = 2,
				teamSize = 1,
				winRounds = 5,
				headshotOnly = true,
				quickDraw = false,
			}),
			-- Western quick draw: both stand still with the gun holstered;
			-- after a random wait "DRAW!" appears and any hit kills. Drawing
			-- before DRAW! loses the round.
			QuickDraw = table.freeze({
				name = "QUICK DRAW",
				teams = 2,
				teamSize = 1,
				winRounds = 5,
				headshotOnly = false,
				quickDraw = true,
			}),
		}),
		ROTATION = table.freeze({ "TwoVTwo", "FFA", "Headshot", "QuickDraw" }),
		ROTATION_TIME = 3600,
		SPAWN_SPREAD = 7, -- studs between team mates at the same spawn
		-- Quick draw: random wait before DRAW! (seconds), then this long to
		-- shoot before the round is a draw.
		DRAW_WAIT_MIN = 1.5,
		DRAW_WAIT_MAX = 4.5,
		DRAW_TIME = 8,
		-- Kill streaks in one match (kills without dying): announced to
		-- everyone in the match at these counts.
		STREAKS = table.freeze({
			[3] = "IS ON FIRE",
			[5] = "IS UNSTOPPABLE",
			[7] = "IS LEGENDARY",
		}),
	}),

	-- The end of a match: the winner cheers and everyone's camera circles
	-- them while the end screen is up.
	Victory = table.freeze({
		-- Roblox's own R15 "cheer" animation (free to use in any game).
		ANIMATION = "rbxassetid://507770677",
		ORBIT_DISTANCE = 9,
		ORBIT_SPEED = 0.5, -- radians per second
	}),

	-- Ranked (Elo). MMR moves by K * (result - expected), where expected is
	-- the Elo chance of winning against that opponent.
	Ranked = table.freeze({
		MAP = "Ranked", -- ranked is only played on this map (no vote)
		K_FACTOR = 32,
		PLACEMENT_MATCHES = 5, -- first ranked matches of a season move more
		PLACEMENT_K_FACTOR = 48,
		MIN_CHANGE = 1, -- a win always gives at least this much
		-- Matchmaking: pair players whose MMR differs by at most RANGE,
		-- growing by RANGE_GROWTH per second waited, up to RANGE_MAX.
		RANGE = 150,
		RANGE_GROWTH = 20,
		RANGE_MAX = 600,
		-- Anti-boosting: after this many ranked matches against the same
		-- player within REPEAT_WINDOW seconds, MMR stops moving between them.
		REPEAT_LIMIT = 3,
		REPEAT_WINDOW = 3600,
		TIERS = table.freeze({
			table.freeze({ name = "Bronze", min = 0, color = Color3.fromRGB(196, 124, 72) }),
			table.freeze({ name = "Silver", min = 1100, color = Color3.fromRGB(190, 198, 210) }),
			table.freeze({ name = "Gold", min = 1250, color = Color3.fromRGB(255, 196, 40) }),
			table.freeze({ name = "Platinum", min = 1400, color = Color3.fromRGB(80, 220, 200) }),
			table.freeze({ name = "Diamond", min = 1550, color = Color3.fromRGB(90, 160, 255) }),
			table.freeze({ name = "Master", min = 1700, color = Color3.fromRGB(176, 90, 255) }),
			table.freeze({ name = "Champion", min = 1850, color = Color3.fromRGB(255, 70, 70) }),
		}),
		-- Seasons start by themselves on these dates (UTC). Add the next one
		-- before the last one ends. At a new season everyone's MMR moves
		-- SOFT_RESET of the way back to START_MMR, and players who played
		-- ranked get coins for the best tier they reached.
		SEASONS = table.freeze({
			table.freeze({ id = 1, name = "Season 1", startsAt = 1796083200 }), -- 1 Dec 2026
			table.freeze({ id = 2, name = "Season 2", startsAt = 1803859200 }), -- 1 Mar 2027
			table.freeze({ id = 3, name = "Season 3", startsAt = 1811808000 }), -- 1 Jun 2027
		}),
		SOFT_RESET = 0.5,
		-- Coins at the end of a season, by the best tier reached in it.
		SEASON_REWARDS = table.freeze({
			Bronze = 100,
			Silver = 200,
			Gold = 400,
			Platinum = 700,
			Diamond = 1000,
			Master = 1500,
			Champion = 2500,
		}) :: { [string]: number },
		LEADERBOARD_SIZE = 50,
		LEADERBOARD_REFRESH = 60, -- seconds between reads of the top list
		LEADERBOARD_FLUSH = 15, -- seconds between writes of changed MMRs
	}),

	-- Challenging someone in the server to a duel (CHALLENGE in the lobby)
	-- and rematches (REMATCH on the end screen).
	Challenge = table.freeze({
		INVITE_TIME = 20, -- seconds an invite stays open
		RESEND_COOLDOWN = 8, -- seconds before you can invite the same player again
		MAX_INCOMING = 5, -- open invites one player can have at once
		-- Friendly duels (from a challenge) give coins multiplied by this,
		-- and count no wins / losses / kills / daily missions, so two
		-- friends cannot farm stats against each other.
		COIN_MULTIPLIER = 0.5,
		MODE = "Duel", -- the mode a challenge plays (Config.Modes.LIST id)
		-- Seconds after a match ends during which everyone in it can vote
		-- for a rematch (same players, same teams, a new map vote). Ranked
		-- and bot matches have no rematch.
		REMATCH_WINDOW = 20,
	}),

	-- Account level (LEVEL panel, Shared/Levels). Level n -> n + 1 needs
	-- BASE_XP + STEP_XP * (n - 1) XP. XP per match: MATCH for playing it,
	-- WIN on top if you won, KILL / HEADSHOT for each. Nothing if you left.
	Levels = table.freeze({
		BASE_XP = 100,
		STEP_XP = 25,
		BEYOND_COINS = 100, -- each level past the end of the reward road
		XP = table.freeze({
			MATCH = 40,
			WIN = 60,
			KILL = 10,
			HEADSHOT = 5,
		}),
		BOT_MULTIPLIER = 0.25, -- vs the training bot
		FRIENDLY_MULTIPLIER = 0.5, -- challenges and their rematches
	}),

	-- Aim range (AIM RANGE in the lobby): LANES shooting lanes far from
	-- everything at ORIGIN. A session: COUNTDOWN, then TIME seconds of
	-- targets popping up (TARGETS_AT_ONCE at a time, each stays
	-- TARGET_LIFETIME seconds, some slide sideways at TARGET_SPEED).
	-- Points: INNER (red centre) or OUTER ring, + QUICK_BONUS if hit
	-- within QUICK_TIME of appearing. XP: score / SCORE_PER_XP, at most
	-- MAX_XP per session.
	Range = table.freeze({
		ORIGIN = Vector3.new(-1500, 0, 0),
		LANES = 4,
		LANE_WIDTH = 18,
		LENGTH = 90,
		COUNTDOWN = 3,
		TIME = 30,
		RESULT_TIME = 6, -- seconds on the result card before going back
		TARGETS_AT_ONCE = 2,
		TARGET_LIFETIME = 2.2,
		TARGET_SPEED = 4, -- studs per second, sliding targets
		MOVING_CHANCE = 0.4,
		NEAR = 28, -- studs from the booth, closest target
		FAR = 70, -- furthest target
		INNER = 100,
		OUTER = 50,
		QUICK_BONUS = 50,
		QUICK_TIME = 0.7,
		SCORE_PER_XP = 200,
		MAX_XP = 8,
	}),

	-- The kill feed in the top-right corner during a match.
	KillFeed = table.freeze({
		LINES = 4, -- most lines shown at once
		SHOW_TIME = 5, -- seconds a line stays
	}),

	RateLimits = table.freeze({
		FireDeagle = table.freeze({ rate = 5, burst = 3 }),
		ReloadDeagle = table.freeze({ rate = 2, burst = 2 }),
		MatchRequest = table.freeze({ rate = 1, burst = 3 }),
		MapVote = table.freeze({ rate = 2, burst = 3 }),
		ShopRequest = table.freeze({ rate = 2, burst = 4 }),
		RedeemCode = table.freeze({ rate = 0.5, burst = 3 }),
		SaveSettings = table.freeze({ rate = 1, burst = 3 }),
		ChallengeRequest = table.freeze({ rate = 2, burst = 5 }),
		SetTitle = table.freeze({ rate = 1, burst = 3 }),
		RangeRequest = table.freeze({ rate = 1, burst = 3 }),
		TutorialDone = table.freeze({ rate = 0.2, burst = 2 }),
	}),
})
