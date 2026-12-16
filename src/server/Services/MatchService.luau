--!strict
-- Matches: matchmaking queues, rounds, score, modes and the training bot.
--
-- Lobby buttons send MatchRequest:
--   "Queue"  join the 1v1 Duel queue
--   "Mode"   join the queue of the featured mode (2v2, free for all or
--            headshots only; it rotates, see Shared/Modes)
--   "Ranked" join the ranked queue: paired by MMR (the allowed gap grows
--            the longer you wait), played on the Ranked map, no vote, and
--            the result moves both players' MMR (Elo, see settleRanked)
--   "Bot"    play a Duel against the training bot right away
--   "Leave"  leave the queue, or forfeit the match you are in
--
-- A match has teams (1 player each in Duel / FFA, 2 in 2v2). It starts
-- with a map vote (not for ranked), then takes a free copy of that map
-- (ArenaService), so many matches run at once. Each round every fighter
-- gets a fresh character at their team's spawn, frozen for the 3-2-1
-- countdown, then they fight for up to ROUND_TIME seconds. The last team
-- with someone alive wins the round; at the time limit the team with more
-- health left wins it, equal health is a draw. First to the mode's
-- winRounds wins the match. Someone who leaves loses; when only one team
-- is left it wins by forfeit.
--
-- Damage: CombatService asks us who a shooter may hurt (setTargetRule:
-- the other teams in the same match, only while the round is live) and
-- which hit zones count (setZoneRule: only the head in Headshots only).
--
-- Friendly duels (a challenge or its rematch, see ChallengeService) start
-- through MatchService.startCustom: reduced coins and no stats.
--
-- Clients get MatchState (their own point of view) on every change, and
-- QueueState while they wait, and KillFeed lines during the match.
-- Everything is decided here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Janitor = require(ReplicatedStorage.Shared.Util.Janitor)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ArenaService = require(script.Parent.ArenaService)
local CombatService = require(script.Parent.CombatService)
local DailyService = require(script.Parent.DailyService)
local DataService = require(script.Parent.DataService)
local LevelService = require(script.Parent.LevelService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local SeasonService = require(script.Parent.SeasonService)
local SpawnService = require(script.Parent.SpawnService)
local Bot = require(script.Parent.Parent.Match.Bot)

local MatchService = {}

type Fighter = {
	player: Player?, -- nil for the bot
	bot: Bot.Bot?,
	name: string,
	team: number,
	kills: number,
	headshots: number,
	deaths: number,
	streak: number, -- kills since this fighter last died (this match)
	alive: boolean, -- alive in the current round
	left: boolean, -- left the match (or the game)
	settled: boolean, -- result already saved
}

type Team = {
	fighters: { Fighter },
	name: string,
	score: number,
}

-- How a match ended: played out, someone left / forfeited, or cancelled
-- before it started (no stats or coins then).
type EndKind = "Normal" | "Forfeit" | "Cancelled"

type Match = {
	modeId: string,
	mode: Modes.Mode,
	arena: ArenaService.Arena?, -- nil while voting
	teams: { Team },
	vsBot: boolean,
	ranked: boolean,
	friendly: boolean, -- from a challenge (ChallengeService)
	phase: Types.MatchPhase,
	round: number,
	endsAt: number,
	token: number, -- bumps every phase change; stale timers check it
	drawAt: number?, -- quick draw: server time of DRAW! this round
	winner: number?, -- MatchOver: the winning team
	roundJanitor: Janitor.Janitor,
	lastKill: { [Model]: boolean }, -- victim -> killed by a headshot
	mapId: string,
	mapOptions: { string },
	votes: { [Player]: string },
	coins: { [Player]: number }, -- coins earned, filled when it ends
	xp: { [Player]: number }, -- account XP earned, filled when it ends
	mmrChange: { [Player]: number }, -- ranked, filled when it ends
	mmrAfter: { [Player]: number },
}

type RankedEntry = { player: Player, since: number }

local queues: { [string]: { Player } } = {} -- mode id -> waiting players
local rankedQueue: { RankedEntry } = {}
-- Ranked matches between the same two players: times they ended (for the
-- anti-boosting limit). Key: "<lower UserId>:<higher UserId>".
local rankedPairs: { [string]: { number } } = {}
local matchOf: { [Player]: Match } = {}
local matches: { Match } = {}
local statusLabel: TextLabel? = nil
local lastMap: { [Player]: string } = {}
local featuredId = Modes.featured()
local rng = Random.new()

-- What ChallengeService needs to offer a rematch.
export type EndedMatch = {
	modeId: string,
	players: { Player }, -- in team order (see startMatch)
	vsBot: boolean,
	ranked: boolean,
	friendly: boolean,
	anyoneLeft: boolean,
}
local endedListeners: { (EndedMatch) -> () } = {}
local startedListeners: { ({ Player }) -> () } = {}

---------------------------------------------------------------- helpers

-- MatchState for "not in a match" (back in the lobby).
local NO_MATCH: Types.MatchState = {
	phase = "None",
	round = 0,
	myScore = 0,
	theirScore = 0,
	winRounds = 0,
	opponent = "",
	vsBot = false,
	endsAt = 0,
	mapId = "",
	ranked = false,
	mode = "Duel",
	modeName = "",
}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string)
	Remotes.DuelNotice.fire(player, text)
end

local function characterOf(fighter: Fighter): Model?
	if fighter.player then
		return fighter.player.Character
	end
	return if fighter.bot then fighter.bot.model else nil
end

local function healthOf(fighter: Fighter): number
	local character = characterOf(fighter)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid then math.max(0, humanoid.Health) else 0
end

local function eachFighter(match: Match): { Fighter }
	local list = {}
	for _, team in match.teams do
		for _, fighter in team.fighters do
			table.insert(list, fighter)
		end
	end
	return list
end

local function fighterOf(match: Match, player: Player): Fighter?
	for _, fighter in eachFighter(match) do
		if fighter.player == player then
			return fighter
		end
	end
	return nil
end

local function players(match: Match): { Player }
	local list = {}
	for _, fighter in eachFighter(match) do
		if fighter.player then
			table.insert(list, fighter.player)
		end
	end
	return list
end

local function queueCount(): number
	local count = #rankedQueue
	for _, queue in queues do
		count += #queue
	end
	return count
end

local function updateStatus()
	local label = statusLabel
	if label then
		label.Text = `{ArenaService.busyCount()} PLAYING · {queueCount()} IN QUEUE`
	end
end

local function sendQueueState()
	for modeId, queue in queues do
		for _, player in queue do
			Remotes.QueueState.fire(
				player,
				{ queued = true, waiting = #queue, ranked = false, mode = modeId }
			)
		end
	end
	for _, entry in rankedQueue do
		Remotes.QueueState.fire(
			entry.player,
			{ queued = true, waiting = #rankedQueue, ranked = true, mode = "Duel" }
		)
	end
	updateStatus()
end

local function rankedIndex(player: Player): number?
	for i, entry in rankedQueue do
		if entry.player == player then
			return i
		end
	end
	return nil
end

-- Takes the player out of every queue (true if they were in one).
local function dropFromQueues(player: Player): boolean
	local found = false
	for _, queue in queues do
		local index = table.find(queue, player)
		if index then
			table.remove(queue, index)
			found = true
		end
	end
	local ranked = rankedIndex(player)
	if ranked then
		table.remove(rankedQueue, ranked)
		found = true
	end
	return found
end

local function removeFromQueue(player: Player)
	if dropFromQueues(player) then
		Remotes.QueueState.fire(
			player,
			{ queued = false, waiting = 0, ranked = false, mode = "Duel" }
		)
		sendQueueState()
	end
end

-- The other teams' best score and how to name them, from `team`'s side.
local function rivals(match: Match, team: number): (number, string)
	local best = 0
	local names = {}
	for index, other in match.teams do
		if index ~= team then
			best = math.max(best, other.score)
			table.insert(names, other.name)
		end
	end
	if #names == 1 then
		return best, names[1]
	end
	return best, `{#names} RIVALS`
end

-- The winner's character (first one alive / present) for the end camera.
local function spotlightOf(match: Match): Model?
	local team = match.winner and match.teams[match.winner]
	if not team then
		return nil
	end
	for _, fighter in team.fighters do
		if not fighter.left then
			local character = characterOf(fighter)
			if character then
				return character
			end
		end
	end
	return nil
end

-- The winner cheers (Config.Victory) with a burst of confetti.
local function celebrate(match: Match)
	local team = match.winner and match.teams[match.winner]
	if not team then
		return
	end
	for _, fighter in team.fighters do
		local character = characterOf(fighter)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and humanoid.Health > 0) then
			continue
		end
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local animation = Instance.new("Animation")
			animation.AnimationId = Config.Victory.ANIMATION
			local ok, track = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok and track then
				track.Looped = true
				track:Play()
			end
		end
		local confetti = Instance.new("ParticleEmitter")
		confetti.Name = "Confetti"
		confetti.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 196, 40)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(226, 30, 48)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 240, 242)),
		})
		confetti.Size = NumberSequence.new(0.25)
		confetti.Lifetime = NumberRange.new(1.5, 2.5)
		confetti.Speed = NumberRange.new(12, 18)
		confetti.SpreadAngle = Vector2.new(40, 40)
		confetti.Acceleration = Vector3.new(0, -20, 0)
		confetti.Rotation = NumberRange.new(0, 360)
		confetti.RotSpeed = NumberRange.new(-200, 200)
		confetti.EmissionDirection = Enum.NormalId.Top
		confetti.Rate = 0
		confetti.Parent = root
		confetti:Emit(80)
	end
end

local function stateFor(
	match: Match,
	fighter: Fighter,
	outcome: Types.Outcome?,
	reason: string?
): Types.MatchState
	local me = match.teams[fighter.team]
	local theirScore, opponent = rivals(match, fighter.team)
	local voting = match.phase == "Vote"
	local over = match.phase == "MatchOver"
	local player = fighter.player
	local counts: { [string]: number } = {}
	for _, id in match.votes do
		counts[id] = (counts[id] or 0) + 1
	end
	local mates = {}
	for _, other in me.fighters do
		if other ~= fighter then
			table.insert(mates, other.name)
		end
	end
	return {
		phase = match.phase,
		round = match.round,
		myScore = me.score,
		theirScore = theirScore,
		winRounds = match.mode.winRounds,
		opponent = opponent,
		vsBot = match.vsBot,
		endsAt = match.endsAt,
		outcome = outcome,
		reason = reason,
		mapId = match.mapId,
		mapOptions = if voting then match.mapOptions else nil,
		votes = if voting then counts else nil,
		myVote = if voting and player then match.votes[player] else nil,
		coinsEarned = if over and player then match.coins[player] else nil,
		xpEarned = if over and player then match.xp[player] else nil,
		steady = if match.phase == "Live"
				and match.drawAt
				and now() < match.drawAt
			then true
			else nil,
		drawAt = if match.phase == "Live"
				and match.drawAt
				and now() >= match.drawAt
			then match.drawAt
			else nil,
		spotlight = if over then spotlightOf(match) else nil,
		ranked = match.ranked,
		mmrChange = if over and player then match.mmrChange[player] else nil,
		mmr = if over and player then match.mmrAfter[player] else nil,
		mode = match.modeId,
		modeName = match.mode.name,
		teammates = if #mates > 0 then table.concat(mates, " & ") else nil,
		friendly = if match.friendly then true else nil,
	}
end

-- Sends everyone in the match their view. `winner` (team index, or nil for
-- a draw) and the reasons are only used for RoundOver / MatchOver.
local function broadcast(match: Match, winner: number?, winReason: string?, loseReason: string?)
	local finished = match.phase == "RoundOver" or match.phase == "MatchOver"
	for _, fighter in eachFighter(match) do
		local player = fighter.player
		if not (player and matchOf[player] == match and player.Parent == Players) then
			continue
		end
		local outcome: Types.Outcome? = nil
		local reason: string? = nil
		if finished then
			if winner == nil then
				outcome, reason = "Draw", winReason
			elseif winner == fighter.team then
				outcome, reason = "Win", winReason
			else
				outcome, reason = "Loss", loseReason
			end
		end
		Remotes.MatchState.fire(player, stateFor(match, fighter, outcome, reason))
	end
end

local function setFrozen(match: Match, frozen: boolean)
	for _, fighter in eachFighter(match) do
		local character = characterOf(fighter)
		if character then
			character:SetAttribute("Frozen", frozen)
			SpawnService.applyMovement(character, true)
		end
	end
end

-- Teams that still have someone in the match (bots count).
local function presentTeams(match: Match): { number }
	local list = {}
	for index, team in match.teams do
		for _, fighter in team.fighters do
			if not fighter.left then
				table.insert(list, index)
				break
			end
		end
	end
	return list
end

-- Teams with someone alive this round.
local function aliveTeams(match: Match): { number }
	local list = {}
	for index, team in match.teams do
		for _, fighter in team.fighters do
			if fighter.alive and not fighter.left then
				table.insert(list, index)
				break
			end
		end
	end
	return list
end

---------------------------------------------------------------- results

local function pairKey(a: Player, b: Player): string
	local low, high = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	return `{low}:{high}`
end

-- Anti-boosting: true if this result may still move MMR (fewer than
-- REPEAT_LIMIT ranked matches between them in REPEAT_WINDOW). Records it.
local function countPair(a: Player, b: Player): boolean
	local key = pairKey(a, b)
	local cutoff = os.clock() - Config.Ranked.REPEAT_WINDOW
	local recent: { number } = {}
	for _, at in rankedPairs[key] or {} do
		if at >= cutoff then
			table.insert(recent, at)
		end
	end
	local counts = #recent < Config.Ranked.REPEAT_LIMIT
	table.insert(recent, os.clock())
	rankedPairs[key] = recent
	return counts
end

-- Ranked result (Elo): change = K * (score - expected), score 1 for the
-- winner and 0 for the loser, expected from both MMRs. The first
-- PLACEMENT_MATCHES of a season use the bigger PLACEMENT_K_FACTOR. A
-- forfeit counts as a loss for the one who left.
local function settleRanked(match: Match, winner: number?, kind: EndKind)
	if not match.ranked or kind == "Cancelled" or winner == nil then
		return
	end
	local a, b = match.teams[1].fighters[1].player, match.teams[2].fighters[1].player
	if not (a and b) then
		return
	end
	SeasonService.check(a)
	SeasonService.check(b)
	local dataA, dataB = DataService.get(a), DataService.get(b)
	if not (dataA and dataB) then
		return
	end
	local counts = countPair(a, b)
	local ranked = Config.Ranked
	for index, player in { a, b } do
		local mine = if index == 1 then dataA else dataB
		local theirs = if index == 1 then dataB else dataA
		local won = winner == index
		local change = 0
		if counts then
			local k = if mine.rankedMatches < ranked.PLACEMENT_MATCHES
				then ranked.PLACEMENT_K_FACTOR
				else ranked.K_FACTOR
			local expected = Ranks.expected(mine.mmr, theirs.mmr)
			change = math.floor(k * ((if won then 1 else 0) - expected) + 0.5)
			if won then
				change = math.max(change, ranked.MIN_CHANGE)
			end
			change = math.max(change, -mine.mmr) -- never below 0
		end
		local after = mine.mmr
		local placed = false
		DataService.update(player, function(data)
			data.mmr += change
			data.rankedMatches += 1
			if won then
				data.rankedWins += 1
			else
				data.rankedLosses += 1
			end
			data.peakMmr = math.max(data.peakMmr, data.mmr)
			after = data.mmr
			placed = data.rankedMatches >= ranked.PLACEMENT_MATCHES
		end)
		match.mmrChange[player] = change
		match.mmrAfter[player] = after
		if placed then
			LeaderboardService.submit(player.UserId, after)
		end
		if won then
			DailyService.record(player, "RankedWin", 1)
		end
	end
	if not counts then
		for _, player in { a, b } do
			notify(player, "SAME OPPONENT TOO OFTEN · NO MMR CHANGE")
		end
	end
end

-- Saves one player's result: stats, coins (Config.Economy) and daily
-- mission progress. Against the bot and in friendly duels only reduced
-- coins count, and no stats or missions.
local function settleFighter(match: Match, fighter: Fighter, winner: number?, kind: EndKind)
	local player = fighter.player
	if not player or fighter.settled then
		return
	end
	fighter.settled = true
	local economy = Config.Economy
	local won = winner == fighter.team
	local coins: number
	if fighter.left then
		coins = 0 -- left: no coins, only the loss
	elseif kind == "Forfeit" then
		coins = if won then economy.COINS_FORFEIT_WIN else 0
	else
		coins = if won then economy.COINS_WIN else economy.COINS_LOSS
	end
	if not fighter.left then
		coins += fighter.kills * economy.COINS_PER_KILL + fighter.headshots * economy.COINS_PER_HEADSHOT
	end
	if match.vsBot then
		coins = math.floor(coins * economy.BOT_COIN_MULTIPLIER)
	elseif match.friendly then
		coins = math.floor(coins * Config.Challenge.COIN_MULTIPLIER)
	end
	local counts = not (match.vsBot or match.friendly)
	local theirScore = rivals(match, fighter.team)
	local flawless = theirScore == 0
	match.coins[player] = coins
	DataService.update(player, function(data)
		data.coins += coins
		if counts then
			data.matches += 1
			data.kills += fighter.kills
			data.headshots += fighter.headshots
			data.deaths += fighter.deaths
			if won and kind == "Normal" and flawless then
				data.flawlessWins += 1
			end
			if won then
				data.wins += 1
			else
				data.losses += 1
			end
		end
	end)
	-- Account XP (Config.Levels).
	local levels = Config.Levels
	local xp = 0
	if not fighter.left then
		xp = levels.XP.MATCH
			-- A win by forfeit gives no WIN XP (no farming with a leaver).
			+ (if won and kind == "Normal" then levels.XP.WIN else 0)
			+ fighter.kills * levels.XP.KILL
			+ fighter.headshots * levels.XP.HEADSHOT
		if match.vsBot then
			xp *= levels.BOT_MULTIPLIER
		elseif match.friendly then
			xp *= levels.FRIENDLY_MULTIPLIER
		end
		xp = math.floor(xp)
	end
	match.xp[player] = xp
	if xp > 0 then
		LevelService.addXp(player, xp)
	end
	if counts and not fighter.left then
		DailyService.record(player, "Match", 1)
		DailyService.record(player, "Kill", fighter.kills)
		DailyService.record(player, "Headshot", fighter.headshots)
		DailyService.record(player, "RoundWin", match.teams[fighter.team].score)
		if won then
			DailyService.record(player, "Win", 1)
		end
	end
	DataService.saveSoon(player)
end

local function settle(match: Match, winner: number?, kind: EndKind)
	if kind == "Cancelled" then
		return
	end
	settleRanked(match, winner, kind)
	for _, fighter in eachFighter(match) do
		settleFighter(match, fighter, winner, kind)
	end
end

---------------------------------------------------------------- flow

local startRound: (match: Match) -> ()

local function endMatch(
	match: Match,
	winner: number?,
	winReason: string,
	loseReason: string,
	kind: EndKind
)
	local phase: Types.MatchPhase = match.phase
	if phase == "MatchOver" then
		return
	end
	settle(match, winner, kind)
	match.phase = "MatchOver"
	match.winner = winner
	match.token += 1
	match.endsAt = 0
	match.roundJanitor:cleanup()
	local arena = match.arena
	if arena then
		setFrozen(match, true)
		for _, fighter in eachFighter(match) do
			local character = characterOf(fighter)
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:UnequipTools() -- frees the mouse for the end screen
			end
			if character then
				character:SetAttribute("Rooted", nil)
			end
		end
		celebrate(match)
	end
	broadcast(match, winner, winReason, loseReason)
	Log.info("MatchService", `{match.modeId} match on {match.mapId} over`)

	if kind ~= "Cancelled" then
		-- Players in team order: first of each team, then second of each...
		local ordered: { Player } = {}
		local anyoneLeft = false
		for slot = 1, match.mode.teamSize do
			for _, team in match.teams do
				local fighter = team.fighters[slot]
				if fighter and fighter.player then
					table.insert(ordered, fighter.player)
				end
				if fighter and fighter.left then
					anyoneLeft = true
				end
			end
		end
		local info: EndedMatch = {
			modeId = match.modeId,
			players = ordered,
			vsBot = match.vsBot,
			ranked = match.ranked,
			friendly = match.friendly,
			anyoneLeft = anyoneLeft,
		}
		for _, listener in endedListeners do
			task.spawn(listener, info)
		end
	end

	-- Players are no longer in this match (they may queue again right away).
	for _, player in players(match) do
		if matchOf[player] == match then
			matchOf[player] = nil
			player:SetAttribute("InDuel", nil)
		end
	end

	task.delay(Config.Match.MATCH_END_DELAY, function()
		for _, fighter in eachFighter(match) do
			local player = fighter.player
			-- Back to the lobby, unless they already started another match.
			if
				player
				and player.Parent == Players
				and matchOf[player] == nil
				and not fighter.left
			then
				Remotes.MatchState.fire(player, NO_MATCH)
				-- Ended during the vote: they never left the lobby.
				if arena then
					task.spawn(SpawnService.respawn, player, nil)
				end
			end
			if fighter.bot then
				fighter.bot:destroy()
			end
		end
		local index = table.find(matches, match)
		if index then
			table.remove(matches, index)
		end
		if arena then
			ArenaService.release(arena)
		end
		updateStatus()
	end)
end

local function roundOver(match: Match, winner: number?, winReason: string, loseReason: string)
	local phase: Types.MatchPhase = match.phase
	if phase ~= "Live" and phase ~= "Countdown" then
		return
	end
	match.phase = "RoundOver"
	match.token += 1
	match.endsAt = 0
	match.roundJanitor:cleanup()
	if winner then
		match.teams[winner].score += 1
	end

	local token = match.token
	broadcast(match, winner, winReason, loseReason)
	if winner and match.teams[winner].score >= match.mode.winRounds then
		task.delay(Config.Match.ROUND_END_DELAY, function()
			if match.token == token then
				endMatch(match, winner, winReason, loseReason, "Normal")
			end
		end)
		return
	end
	task.delay(Config.Match.ROUND_END_DELAY, function()
		if match.token == token then
			startRound(match)
		end
	end)
end

-- One fighter is out of the round (died, or left the match).
local function onOut(match: Match, fighter: Fighter)
	if not fighter.alive then
		return
	end
	fighter.alive = false
	local phase: Types.MatchPhase = match.phase
	if phase ~= "Live" and phase ~= "Countdown" then
		return
	end
	local alive = aliveTeams(match)
	if #alive > 1 then
		return
	end
	local winner = alive[1]
	if not winner then
		roundOver(match, nil, "EVERYONE DOWN · DRAW", "EVERYONE DOWN · DRAW")
		return
	end
	local winnerTeam = match.teams[winner]
	if #match.teams == 2 and match.mode.teamSize == 1 then
		-- Duel: name the two fighters, mark a headshot finish.
		local loserFighter = match.teams[if winner == 1 then 2 else 1].fighters[1]
		local character = characterOf(loserFighter)
		local headshot = character ~= nil and match.lastKill[character] == true
		local suffix = if headshot then " · HEADSHOT" else ""
		roundOver(
			match,
			winner,
			`YOU ELIMINATED {loserFighter.name}{suffix}`,
			`ELIMINATED BY {winnerTeam.name}{suffix}`
		)
	elseif #match.teams == 2 then
		roundOver(match, winner, "ENEMY TEAM ELIMINATED", "YOUR TEAM WAS ELIMINATED")
	else
		roundOver(match, winner, "LAST ONE STANDING", `{winnerTeam.name} IS THE LAST ONE STANDING`)
	end
end

local function onTimeUp(match: Match)
	-- Health left per team (alive fighters only).
	local best: number? = nil
	local bestHealth = -1
	local tie = false
	for index, team in match.teams do
		local health = 0
		for _, fighter in team.fighters do
			if fighter.alive and not fighter.left then
				health += healthOf(fighter)
			end
		end
		if health > bestHealth + 0.5 then
			best, bestHealth, tie = index, health, false
		elseif math.abs(health - bestHealth) <= 0.5 then
			tie = true
		end
	end
	if tie or not best then
		roundOver(match, nil, "TIME UP · SAME HEALTH · DRAW", "TIME UP · SAME HEALTH · DRAW")
	else
		roundOver(match, best, "TIME UP · MORE HEALTH", "TIME UP · LESS HEALTH")
	end
end

-- Free standing room with a floor at `cf` (for team mates spread out
-- around a spawn marker).
local function standable(cf: CFrame, ignore: { Instance }): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	for _, part in
		Workspace:GetPartBoundsInBox(cf * CFrame.new(0, 3, 0), Vector3.new(2.5, 4.5, 2.5), params)
	do
		if part.CanCollide then
			return false
		end
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = ignore
	return Workspace:Raycast(cf.Position + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), rayParams)
		~= nil
end

-- Where each fighter starts: their team's spawn marker (teams 3 and 4 of
-- a free for all share the two markers), spread sideways when several
-- start at the same marker. Falls back to the marker itself if the spot
-- beside it is blocked.
local function spawnPoints(match: Match): { [Fighter]: CFrame }
	local arena = match.arena :: ArenaService.Arena
	local groups: { { Fighter } } = { {}, {} }
	for index, team in match.teams do
		local base = (index - 1) % 2 + 1
		for _, fighter in team.fighters do
			if not fighter.left then
				table.insert(groups[base], fighter)
			end
		end
	end
	local ignore: { Instance } = {}
	for _, fighter in eachFighter(match) do
		local character = characterOf(fighter)
		if character then
			table.insert(ignore, character)
		end
	end
	local points: { [Fighter]: CFrame } = {}
	for base, group in groups do
		local marker = arena.spawns[base]
		for i, fighter in group do
			local offset = (i - (#group + 1) / 2) * Config.Modes.SPAWN_SPREAD
			local spot = marker * CFrame.new(offset, 0, 0)
			points[fighter] = if offset == 0 or standable(spot, ignore) then spot else marker
		end
	end
	return points
end

-- Puts one fighter at its spawn: a fresh character, frozen.
local function spawnFighter(match: Match, fighter: Fighter, at: CFrame)
	local arena = match.arena :: ArenaService.Arena
	local character: Model? = nil
	if fighter.player then
		SpawnService.respawn(fighter.player, at)
		character = fighter.player.Character
	else
		if fighter.bot then
			fighter.bot:destroy()
		end
		local bot = Bot.spawn(arena.model, at)
		fighter.bot = bot
		character = bot.model
	end
	if not character then
		return
	end
	fighter.alive = true
	character:SetAttribute("Frozen", true)
	SpawnService.applyMovement(character, true)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		match.roundJanitor:add(humanoid.Died:Connect(function()
			if match.phase == "Live" then
				fighter.deaths += 1
			end
			fighter.streak = 0
			onOut(match, fighter)
		end))
	end
end

-- Quick draw: everyone stays rooted (can turn and shoot, not move), and
-- whoever draws the gun before DRAW! loses the round at once.
local function startQuickDraw(match: Match, token: number)
	for _, fighter in eachFighter(match) do
		local character = characterOf(fighter)
		if not character then
			continue
		end
		character:SetAttribute("Rooted", true)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:UnequipTools()
		end
		match.roundJanitor:add(character.ChildAdded:Connect(function(child)
			local drawAt = match.drawAt
			if
				not child:IsA("Tool")
				or match.token ~= token
				or match.phase ~= "Live"
				or drawAt == nil
				or now() >= drawAt
			then
				return
			end
			-- Too early: the other team takes the round.
			local other = if fighter.team == 1 then 2 else 1
			roundOver(match, other, `{fighter.name} DREW TOO EARLY`, "YOU DREW TOO EARLY")
		end))
	end
end

startRound = function(match: Match)
	match.round += 1
	match.phase = "Countdown"
	match.token += 1
	table.clear(match.lastKill)
	local token = match.token

	-- Everyone at once (respawning yields).
	local points = spawnPoints(match)
	local pending = 0
	for fighter, at in points do
		pending += 1
		task.spawn(function()
			spawnFighter(match, fighter, at)
			pending -= 1
		end)
	end
	while pending > 0 and match.token == token do
		task.wait()
	end
	if match.token ~= token then
		return -- someone left while spawning
	end
	-- The bot aims at its (only) opponent.
	for _, fighter in eachFighter(match) do
		if fighter.bot then
			for index, team in match.teams do
				if index ~= fighter.team then
					fighter.bot.target = characterOf(team.fighters[1])
				end
			end
		end
	end

	match.endsAt = now() + Config.Match.COUNTDOWN
	broadcast(match, nil, nil, nil)
	task.delay(Config.Match.COUNTDOWN, function()
		if match.token ~= token then
			return
		end
		match.phase = "Live"
		match.token += 1
		local liveToken = match.token
		local roundTime = Config.Match.ROUND_TIME
		match.drawAt = nil
		if match.mode.quickDraw then
			local modes = Config.Modes
			local wait = rng:NextNumber(modes.DRAW_WAIT_MIN, modes.DRAW_WAIT_MAX)
			match.drawAt = now() + wait
			roundTime = wait + modes.DRAW_TIME
			startQuickDraw(match, liveToken)
			task.delay(wait, function()
				if match.token == liveToken then
					broadcast(match, nil, nil, nil) -- DRAW!
				end
			end)
		end
		match.endsAt = now() + roundTime
		setFrozen(match, false)
		broadcast(match, nil, nil, nil)
		task.delay(roundTime, function()
			if match.token == liveToken then
				onTimeUp(match)
			end
		end)
	end)
end

-- Map ids offered in the vote: random, skipping the maps these players
-- just played when there are enough others.
local function pickOptions(list: { Player }): { string }
	local fresh: { string } = {}
	local played: { string } = {}
	for _, entry in Config.Maps.LIST do
		local recent = false
		for _, player in list do
			if lastMap[player] == entry.id then
				recent = true
			end
		end
		table.insert(if recent then played else fresh, entry.id)
	end
	local function shuffle(items: { string })
		for i = #items, 2, -1 do
			local j = rng:NextInteger(1, i)
			items[i], items[j] = items[j], items[i]
		end
	end
	shuffle(fresh)
	shuffle(played)
	local options = {}
	for _, items in { fresh, played } do
		for _, id in items do
			if #options < Config.Maps.VOTE_OPTIONS then
				table.insert(options, id)
			end
		end
	end
	return options
end

local function finishVote(match: Match)
	if match.phase ~= "Vote" then
		return
	end
	-- Most votes wins; ties and no votes are decided at random.
	local counts: { [string]: number } = {}
	for _, id in match.votes do
		counts[id] = (counts[id] or 0) + 1
	end
	local best: { string } = {}
	local top = 0
	for _, id in match.mapOptions do
		local n = counts[id] or 0
		if n > top then
			best, top = { id }, n
		elseif n == top then
			table.insert(best, id)
		end
	end
	local chosen = best[rng:NextInteger(1, #best)]
	local arena = ArenaService.acquire(chosen, match.ranked)
	if not arena then
		for _, player in players(match) do
			notify(player, "ALL ARENAS BUSY · TRY AGAIN SOON")
		end
		endMatch(match, nil, "NO FREE ARENA", "NO FREE ARENA", "Cancelled")
		return
	end
	match.arena = arena
	match.mapId = arena.mapId
	for _, player in players(match) do
		lastMap[player] = arena.mapId
		player:SetAttribute("InDuel", true)
	end
	Log.info("MatchService", `{match.modeId} match on {arena.mapId} (slot {arena.slot})`)
	updateStatus()
	task.spawn(startRound, match)
end

type StartOptions = { vsBot: boolean?, ranked: boolean?, friendly: boolean? }

-- Starts a match of `modeId` with these players (already in team order:
-- player i goes to team ((i - 1) % teams) + 1).
local function startMatch(modeId: string, list: { Player }, options: StartOptions?): boolean
	local mode = Modes.get(modeId)
	if not mode then
		return false
	end
	local vsBot = options ~= nil and options.vsBot == true
	local ranked = options ~= nil and options.ranked == true
	local friendly = options ~= nil and options.friendly == true
	if ranked then
		if not ArenaService.hasRoomFor(Config.Ranked.MAP) then
			return false
		end
	elseif not ArenaService.hasRoom() then
		return false
	end

	local teams: { Team } = {}
	for _ = 1, mode.teams do
		local team: Team = { fighters = {}, name = "", score = 0 }
		table.insert(teams, team)
	end
	local function add(player: Player?, name: string, index: number)
		local team = teams[index]
		table.insert(team.fighters, {
			player = player,
			bot = nil,
			name = name,
			team = index,
			kills = 0,
			headshots = 0,
			deaths = 0,
			streak = 0,
			alive = false,
			left = false,
			settled = false,
		})
	end
	for i, player in list do
		add(player, player.DisplayName, (i - 1) % mode.teams + 1)
	end
	if vsBot then
		add(nil, Config.Bot.NAME, 2)
	end
	for _, team in teams do
		local names = {}
		for _, fighter in team.fighters do
			table.insert(names, fighter.name)
		end
		team.name = table.concat(names, " & ")
	end

	local match: Match = {
		modeId = modeId,
		mode = mode,
		arena = nil,
		teams = teams,
		vsBot = vsBot,
		ranked = ranked,
		friendly = friendly,
		phase = "Vote",
		round = 0,
		endsAt = now() + Config.Maps.VOTE_TIME,
		token = 0,
		roundJanitor = Janitor.new(),
		lastKill = {},
		mapId = "",
		mapOptions = if ranked then { Config.Ranked.MAP } else pickOptions(list),
		votes = {},
		coins = {},
		xp = {},
		mmrChange = {},
		mmrAfter = {},
	}
	table.insert(matches, match)
	for _, player in list do
		matchOf[player] = match
	end
	for _, listener in startedListeners do
		task.spawn(listener, list)
	end
	if ranked then
		-- No vote in ranked: straight to the Ranked map.
		finishVote(match)
		return true
	end
	broadcast(match, nil, nil, nil)
	task.delay(Config.Maps.VOTE_TIME, finishVote, match)
	return true
end

-- A vote from a player: only for a map offered in their own match's vote.
local function onVote(player: Player, mapId: string)
	local match = matchOf[player]
	if not (match and match.phase == "Vote" and table.find(match.mapOptions, mapId)) then
		return
	end
	match.votes[player] = mapId
	broadcast(match, nil, nil, nil)
	-- Everyone voted: no need to wait for the timer.
	for _, voter in players(match) do
		if not match.votes[voter] then
			return
		end
	end
	finishVote(match)
end

-- Starts matches from a mode's queue while it has enough players.
local function tryPair(modeId: string)
	local queue = queues[modeId]
	local mode = Modes.get(modeId)
	if not (queue and mode) then
		return
	end
	local needed = Modes.players(mode)
	while #queue >= needed do
		local picked = {}
		for i = 1, needed do
			picked[i] = queue[i]
		end
		-- Random teams.
		for i = #picked, 2, -1 do
			local j = rng:NextInteger(1, i)
			picked[i], picked[j] = picked[j], picked[i]
		end
		if not startMatch(modeId, picked) then
			for _, player in picked do
				notify(player, "ALL ARENAS BUSY · STILL SEARCHING")
			end
			break
		end
		for _ = 1, needed do
			table.remove(queue, 1)
		end
		for _, player in picked do
			Remotes.QueueState.fire(
				player,
				{ queued = false, waiting = 0, ranked = false, mode = modeId }
			)
		end
	end
	sendQueueState()
end

-- The MMR gap allowed for someone who has waited `waited` seconds.
local function rangeFor(waited: number): number
	local r = Config.Ranked
	return math.min(r.RANGE + waited * r.RANGE_GROWTH, r.RANGE_MAX)
end

-- Pairs ranked players: for each one (longest waiting first) the closest
-- MMR whose gap both of them accept.
local function tryPairRanked()
	if #rankedQueue < 2 then
		return
	end
	local clock = os.clock()
	local mmrOf: { [Player]: number } = {}
	for _, entry in rankedQueue do
		local data = DataService.get(entry.player)
		mmrOf[entry.player] = if data then data.mmr else Config.Economy.START_MMR
	end
	local paired: { [Player]: boolean } = {}
	local changed = false
	for i, first in rankedQueue do
		if paired[first.player] then
			continue
		end
		local best: RankedEntry? = nil
		local bestGap = math.huge
		for j, second in rankedQueue do
			if j == i or paired[second.player] then
				continue
			end
			local gap = math.abs(mmrOf[first.player] - mmrOf[second.player])
			local allowed = math.min(rangeFor(clock - first.since), rangeFor(clock - second.since))
			if gap <= allowed and gap < bestGap then
				best, bestGap = second, gap
			end
		end
		if best then
			if not startMatch("Duel", { first.player, best.player }, { ranked = true }) then
				for _, entry in rankedQueue do
					notify(entry.player, "RANKED ARENAS BUSY · STILL SEARCHING")
				end
				break
			end
			paired[first.player] = true
			paired[best.player] = true
			changed = true
		end
	end
	if not changed then
		return
	end
	local remaining: { RankedEntry } = {}
	for _, entry in rankedQueue do
		if paired[entry.player] then
			Remotes.QueueState.fire(
				entry.player,
				{ queued = false, waiting = 0, ranked = false, mode = "Duel" }
			)
		else
			table.insert(remaining, entry)
		end
	end
	rankedQueue = remaining
	sendQueueState()
end

-- The featured mode changed: its old queue closes.
local function checkRotation()
	local current = Modes.featured()
	if current == featuredId then
		return
	end
	local old = featuredId
	featuredId = current
	local queue = queues[old]
	if queue and old ~= "Duel" then
		queues[old] = nil
		for _, player in queue do
			notify(player, "MODE ROTATED · QUEUE AGAIN")
			Remotes.QueueState.fire(
				player,
				{ queued = false, waiting = 0, ranked = false, mode = old }
			)
		end
		sendQueueState()
	end
	Log.info("MatchService", `featured mode is now {current}`)
end

-- A player leaves their match (button, or leaving the game).
local function forfeit(player: Player, left: boolean)
	local match = matchOf[player]
	if not match or match.phase == "MatchOver" then
		return
	end
	local fighter = fighterOf(match, player)
	if not fighter then
		return
	end
	fighter.left = true
	local present = presentTeams(match)
	if match.phase == "Vote" then
		endMatch(match, nil, `{fighter.name} LEFT`, `{fighter.name} LEFT`, "Cancelled")
	elseif #present <= 1 then
		endMatch(
			match,
			present[1],
			`{fighter.name} LEFT · VICTORY`,
			if left then "LEFT" else "YOU LEFT THE MATCH",
			"Forfeit"
		)
	else
		-- The match goes on without them: they lose now.
		settleFighter(match, fighter, nil, "Forfeit")
		matchOf[player] = nil
		player:SetAttribute("InDuel", nil)
		for _, other in players(match) do
			if other ~= player then
				notify(other, `{fighter.name} LEFT THE MATCH`)
			end
		end
		onOut(match, fighter)
		broadcast(match, nil, nil, nil)
	end
	if not left then
		-- The leaver goes back now instead of waiting on the end screen.
		Remotes.MatchState.fire(player, NO_MATCH)
		if match.arena then
			task.spawn(SpawnService.respawn, player, nil)
		end
	end
end

local function joinQueue(player: Player, modeId: string)
	local queue = queues[modeId]
	if queue and table.find(queue, player) then
		return
	end
	dropFromQueues(player)
	if not queue then
		queue = {}
		queues[modeId] = queue
	end
	table.insert(queue :: { Player }, player)
	sendQueueState()
	tryPair(modeId)
end

local function onRequest(player: Player, request: Types.MatchRequest)
	if request == "Leave" then
		if matchOf[player] then
			forfeit(player, false)
		else
			removeFromQueue(player)
		end
		return
	end
	if matchOf[player] then
		return -- already playing
	end
	if DataService.enabled() and not DataService.isLoaded(player) then
		notify(player, "LOADING YOUR DATA · TRY AGAIN IN A MOMENT")
		return
	end
	if request == "Queue" then
		joinQueue(player, "Duel")
	elseif request == "Mode" then
		checkRotation()
		joinQueue(player, featuredId)
	elseif request == "Ranked" then
		if not DataService.isLoaded(player) then
			notify(player, "RANKED NEEDS SAVED DATA · RUN WALLY INSTALL")
			return
		end
		if not rankedIndex(player) then
			dropFromQueues(player)
			table.insert(rankedQueue, { player = player, since = os.clock() })
			sendQueueState()
			tryPairRanked()
		end
	elseif request == "Bot" then
		removeFromQueue(player)
		if not startMatch("Duel", { player }, { vsBot = true }) then
			notify(player, "ALL ARENAS BUSY · TRY AGAIN SOON")
		end
	end
end

---------------------------------------------------------------- damage rules

-- The live match and fighter a character belongs to.
local function find(character: Model): (Match?, Fighter?)
	for _, match in matches do
		if match.phase ~= "Live" then
			continue
		end
		for _, fighter in eachFighter(match) do
			if characterOf(fighter) == character then
				return match, fighter
			end
		end
	end
	return nil, nil
end

-- Who `shooter` may damage right now: alive fighters of the other teams in
-- its match, only while the round is live.
local function targetsFor(shooter: Model): { Model }
	local match, me = find(shooter)
	if not (match and me) then
		return {}
	end
	local targets = {}
	for _, fighter in eachFighter(match) do
		if fighter.team ~= me.team and fighter.alive and not fighter.left then
			local character = characterOf(fighter)
			if character then
				table.insert(targets, character)
			end
		end
	end
	return targets
end

local function zoneAllowed(shooter: Model, zone: Types.HitZone): boolean
	local match = find(shooter)
	return not (match and match.mode.headshotOnly and zone ~= "Head")
end

---------------------------------------------------------------- API

-- True while the player is in a match (voting, playing or on the end
-- screen before it is settled).
function MatchService.isPlaying(player: Player): boolean
	return matchOf[player] ~= nil
end

-- Starts a match of `modeId` with exactly these players, in team order
-- (player i goes to team ((i - 1) % teams) + 1), taking them out of any
-- queue. For challenges and rematches. False if someone is already in a
-- match, the player count is wrong, or no arena is free.
function MatchService.startCustom(modeId: string, list: { Player }, friendly: boolean): boolean
	local mode = Modes.get(modeId)
	if not mode or #list ~= Modes.players(mode) then
		return false
	end
	for _, player in list do
		if matchOf[player] or player.Parent ~= Players then
			return false
		end
	end
	if not ArenaService.hasRoom() then
		return false
	end
	local queued: { Player } = {}
	for _, player in list do
		if dropFromQueues(player) then
			table.insert(queued, player)
		end
	end
	local started = startMatch(modeId, list, { friendly = friendly })
	for _, player in queued do
		Remotes.QueueState.fire(
			player,
			{ queued = false, waiting = 0, ranked = false, mode = "Duel" }
		)
	end
	if #queued > 0 then
		sendQueueState()
	end
	return started
end

-- Called (in a new thread) after every match that was played (not the
-- cancelled ones).
function MatchService.onEnded(listener: (EndedMatch) -> ())
	table.insert(endedListeners, listener)
end

-- Called (in a new thread) with the players of every match that starts.
function MatchService.onStarted(listener: ({ Player }) -> ())
	table.insert(startedListeners, listener)
end

function MatchService.start()
	CombatService.setTargetRule(targetsFor)
	CombatService.setZoneRule(zoneAllowed)
	CombatService.setDamageRule(
		function(shooter: Model, _zone: Types.HitZone, damage: number): number
			local match = find(shooter)
			return if match and match.mode.quickDraw then 1000 else damage
		end
	)
	CombatService.onKill(function(victim: Model, killer: Model, headshot: boolean)
		local match, victimFighter = find(victim)
		if not (match and victimFighter) then
			return
		end
		match.lastKill[victim] = headshot
		local _, killerFighter = find(killer)
		if killerFighter and killerFighter.team ~= victimFighter.team then
			killerFighter.kills += 1
			if headshot then
				killerFighter.headshots += 1
			end
			killerFighter.streak += 1
			local call = Config.Modes.STREAKS[killerFighter.streak]
			if call then
				for _, other in players(match) do
					if matchOf[other] == match then
						notify(
							other,
							`{string.upper(killerFighter.name)} {call} · {killerFighter.streak} KILL STREAK`
						)
					end
				end
			end
		end
		local killerName = if killerFighter then killerFighter.name else "?"
		for _, fighter in eachFighter(match) do
			local player = fighter.player
			if player and matchOf[player] == match then
				Remotes.KillFeed.fire(player, {
					killer = killerName,
					victim = victimFighter.name,
					headshot = headshot,
					killerFriendly = killerFighter ~= nil and killerFighter.team == fighter.team,
					victimFriendly = victimFighter.team == fighter.team,
				})
			end
		end
	end)
	Remotes.MatchRequest.connect(onRequest)
	Remotes.MapVote.connect(onVote)
	-- The allowed MMR gap grows while people wait, and the featured mode
	-- rotates, so check every second.
	task.spawn(function()
		local ticks = 0
		while true do
			task.wait(1)
			checkRotation()
			tryPairRanked()
			ticks += 1
			if ticks % 60 == 0 then
				-- Forget anti-boosting records older than the window.
				local cutoff = os.clock() - Config.Ranked.REPEAT_WINDOW
				for key, times in rankedPairs do
					if (times[#times] or 0) < cutoff then
						rankedPairs[key] = nil
					end
				end
			end
		end
	end)

	-- The old ARENA door label shows how busy the arenas are.
	local lobby = Workspace:WaitForChild("Lobby")
	local status = lobby:FindFirstChild("ArenaStatus")
	local gui = status and status:FindFirstChild("Sign")
	statusLabel = gui and gui:FindFirstChildOfClass("TextLabel")
	updateStatus()

	Players.PlayerRemoving:Connect(function(player)
		forfeit(player, true)
		if dropFromQueues(player) then
			sendQueueState()
		end
		matchOf[player] = nil
		lastMap[player] = nil
	end)
	Log.info("MatchService", `featured mode: {featuredId}`)
end

return MatchService
