--!strict
-- Data types shared by the server and the client, mostly the shapes of
-- what travels through remotes (see Remotes.luau).
--
-- Fighters are referred to by their character Model, because the training
-- bot is a character without a Player.

-- Where a bullet hit a character.
export type HitZone = "Head" | "Body" | "Legs"

-- Client -> server: "I fired from here, in this direction".
export type FireRequest = {
	origin: Vector3, -- the shooter's camera position
	direction: Vector3, -- unit vector
}

-- Server -> everyone: where a shot went, so every client can draw it.
export type ShotEvent = {
	shooter: Model, -- the shooter's character
	origin: Vector3,
	hitPosition: Vector3,
	hitNormal: Vector3, -- zero vector when the shot hit nothing or a fighter
	victim: Model?, -- set only when the shot did damage
	headshot: boolean,
}

-- Server -> the shooter: your shot hit (damage number, hit marker).
export type HitConfirm = {
	position: Vector3,
	damage: number,
	zone: HitZone,
	killed: boolean,
}

-- Server -> the victim: you were killed, show the kill cam.
export type KillInfo = {
	killer: Model, -- the killer's character
	killerName: string,
	headshot: boolean,
	killerHealth: number,
}

-- Client -> server, lobby and match buttons.
--   Queue: find a 1v1 opponent    Ranked: find a ranked opponent
--   Mode: queue for the featured mode (2v2 / free for all / headshots)
--   Bot: play the training bot
--   Leave: leave the queue, or forfeit the match you are in
export type MatchRequest = "Queue" | "Ranked" | "Mode" | "Bot" | "Leave"

-- Server -> one player: are they waiting for an opponent.
export type QueueState = {
	queued: boolean,
	waiting: number, -- players in the queue, them included
	ranked: boolean, -- waiting in the ranked queue
	mode: string, -- the mode id of the queue (Config.Modes.LIST)
}

export type MatchPhase = "None" | "Vote" | "Countdown" | "Live" | "RoundOver" | "MatchOver"
export type Outcome = "Win" | "Loss" | "Draw"

-- Server -> each player in a match, from their point of view, whenever
-- something changes. phase "None" = not in a match (back in the lobby).
export type MatchState = {
	phase: MatchPhase,
	round: number,
	myScore: number,
	theirScore: number,
	winRounds: number,
	opponent: string,
	vsBot: boolean,
	-- Server time (Workspace:GetServerTimeNow()) when the countdown or the
	-- round ends; 0 when there is no timer.
	endsAt: number,
	-- RoundOver / MatchOver only.
	outcome: Outcome?,
	reason: string?,
	-- The map being played (id from Config.Maps.LIST), "" while voting.
	mapId: string,
	-- Vote only: the map ids to pick from, votes per id, and your vote.
	mapOptions: { string }?,
	votes: { [string]: number }?,
	myVote: string?,
	-- MatchOver only: coins this match gave you.
	coinsEarned: number?,
	-- Ranked match; at MatchOver also your MMR change and new MMR.
	ranked: boolean,
	mmrChange: number?,
	mmr: number?,
	-- The mode (Config.Modes.LIST id and its display name), and your team
	-- mates' names in team modes.
	mode: string,
	modeName: string,
	teammates: string?,
	-- A friendly duel (from a challenge or its rematch): reduced coins,
	-- no stats.
	friendly: boolean?,
	-- MatchOver only: account XP this match gave you.
	xpEarned: number?,
	-- Quick draw, Live only: `steady` while waiting for DRAW! (drawing
	-- now loses the round), then `drawAt` = the server time DRAW! came.
	-- The wait is never sent ahead, so nobody can time it.
	steady: boolean?,
	drawAt: number?,
	-- MatchOver only: the winner's character (the camera circles it).
	spotlight: Model?,
}

-- Client -> server, challenges and rematches.
--   Send: invite player `userId` to a duel (replaces your open invite)
--   Cancel: take back your open invite
--   Accept / Decline: answer the invite from player `userId`
--   Rematch: vote for a rematch of the match you just played (no userId)
export type ChallengeAction = "Send" | "Cancel" | "Accept" | "Decline" | "Rematch"
export type ChallengeRequest = {
	action: ChallengeAction,
	userId: number?,
}

-- An open invite: who it is from / to and when it runs out (server time).
export type ChallengeInvite = {
	userId: number,
	name: string,
	expiresAt: number,
}

-- Server -> one player, whenever any of it changes.
export type ChallengeState = {
	incoming: { ChallengeInvite }, -- invites to you, oldest first
	outgoing: ChallengeInvite?, -- your open invite
	-- The rematch you can vote for (nil when there is none).
	rematch: {
		opponent: string,
		votes: number,
		needed: number,
		voted: boolean, -- you already voted
		endsAt: number, -- server time
	}?,
}

-- Server -> each player in a match: someone was eliminated.
export type KillFeedEntry = {
	killer: string,
	victim: string,
	headshot: boolean,
	-- From your side: is the killer / victim you or a team mate.
	killerFriendly: boolean,
	victimFriendly: boolean,
}

-- What the stats screen shows (server -> the player, on join and change).
export type ProfileView = {
	wins: number,
	losses: number,
	kills: number,
	deaths: number,
	headshots: number,
	matches: number,
	coins: number,
	mmr: number,
	ownedSkins: { string },
	equippedSkin: string,
	-- Ranked, this season.
	season: number,
	rankedWins: number,
	rankedLosses: number,
	rankedMatches: number,
	peakMmr: number,
	-- Daily missions (reset every day at 00:00 UTC) and the login streak.
	daily: { DailyMission },
	dailyResetsAt: number, -- unix time
	streak: number, -- days in a row
	settings: Settings,
	-- Account level (Shared/Levels turns xp into a level).
	xp: number,
	title: string,
	rangeBest: number,
	tutorialDone: boolean,
	achievements: { string }, -- unlocked ids
	flawlessWins: number,
}

-- Server -> the player: an achievement just unlocked.
export type AchievementUnlocked = {
	id: string,
	name: string,
	coins: number,
}

-- Client -> server: start an aim range session, or leave it.
export type RangeRequest = "Start" | "Leave"

-- Server -> the player in the aim range, on every change.
export type RangeState = {
	active: boolean, -- false = not in the range (back in the lobby)
	phase: "Countdown" | "Live" | "Done",
	endsAt: number, -- server time the countdown / session ends
	score: number,
	hits: number,
	shots: number,
	best: number, -- best score before this session
	points: number?, -- points of the hit that caused this update
	xp: number?, -- Done: XP this session gave
}

-- Server -> the player: they reached `level`; `rewards` describes what
-- they got (one line each, e.g. "+120 COINS", "SKIN: TIGER").
export type LevelUp = {
	level: number,
	rewards: { string },
}

export type DailyMission = {
	id: string,
	text: string,
	progress: number,
	goal: number,
	reward: number,
	done: boolean,
}

-- The player's settings (saved with their data).
export type Settings = {
	sensitivity: number, -- mouse / touch look speed multiplier
	fov: number, -- camera field of view, degrees
	volume: number, -- game sounds, 0..1
}

-- Server -> the player: what a promo code did.
export type CodeResult = {
	ok: boolean,
	message: string,
}

-- Server -> clients: the global ranked top list for this season.
export type LeaderboardEntry = {
	rank: number,
	userId: number,
	name: string,
	mmr: number,
}

export type LeaderboardView = {
	season: number,
	seasonName: string,
	endsAt: number?, -- unix time the season ends, if the next one is planned
	entries: { LeaderboardEntry },
}

-- Client -> server: shop actions.
--   Buy: buy skin `id` with coins     Open: open crate `id`
--   Equip: equip owned skin `id`
export type ShopRequest = {
	action: "Buy" | "Open" | "Equip",
	id: string,
}

-- Server -> the player: what a shop action did.
export type ShopResult = {
	ok: boolean,
	message: string,
	skinId: string?, -- the skin bought / won
	refund: number?, -- coins back for a duplicate from a crate
}

return {}
