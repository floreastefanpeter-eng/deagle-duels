--!strict
-- 1v1 matches: matchmaking queue, rounds, score, and the training bot.
--
-- Lobby buttons send MatchRequest:
--   "Queue"  join the 1v1 queue; two waiting players are paired at once
--   "Bot"    play the training bot right away
--   "Leave"  leave the queue, or forfeit the match you are in
--
-- A match takes a free arena (ArenaService), so many can run at once. Each
-- round: both fighters get a fresh character at opposite spawns, frozen for
-- the 3-2-1 countdown, then fight for up to ROUND_TIME seconds. A kill wins
-- the round; at the time limit the one with more health wins it, equal
-- health is a draw (nobody scores). First to WIN_ROUNDS wins the match.
-- Leaving the game or forfeiting gives the match to the other side.
--
-- Damage: CombatService asks us (setTargetRule) who a shooter may hurt:
-- only the opponent in the same match, only while the round is live.
--
-- Clients get MatchState (their own point of view) on every change, and
-- QueueState while they wait. Everything is decided here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Janitor = require(ReplicatedStorage.Shared.Util.Janitor)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ArenaService = require(script.Parent.ArenaService)
local CombatService = require(script.Parent.CombatService)
local SpawnService = require(script.Parent.SpawnService)
local Bot = require(script.Parent.Parent.Match.Bot)

local MatchService = {}

type Side = {
	player: Player?, -- nil for the bot
	bot: Bot.Bot?,
	name: string,
	score: number,
}

type Match = {
	arena: ArenaService.Arena,
	sides: { Side },
	vsBot: boolean,
	phase: Types.MatchPhase,
	round: number,
	endsAt: number,
	token: number, -- bumps every phase change; stale timers check it
	roundJanitor: Janitor.Janitor,
	lastKill: { victim: Model, headshot: boolean }?,
}

local queue: { Player } = {}
local matchOf: { [Player]: Match } = {}
local matches: { Match } = {}
local statusLabel: TextLabel? = nil

---------------------------------------------------------------- helpers

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string)
	Remotes.DuelNotice.fire(player, text)
end

local function characterOf(side: Side): Model?
	if side.player then
		return side.player.Character
	end
	return if side.bot then side.bot.model else nil
end

local function healthOf(side: Side): number
	local character = characterOf(side)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.Health else 0
end

local function other(index: number): number
	return if index == 1 then 2 else 1
end

local function updateStatus()
	local label = statusLabel
	if label then
		local busy = ArenaService.counts()
		label.Text = `{busy} PLAYING · {#queue} IN QUEUE`
	end
end

local function sendQueueState()
	for _, player in queue do
		Remotes.QueueState.fire(player, { queued = true, waiting = #queue })
	end
	updateStatus()
end

local function stateFor(
	match: Match,
	index: number,
	outcome: Types.Outcome?,
	reason: string?
): Types.MatchState
	local me = match.sides[index]
	local them = match.sides[other(index)]
	return {
		phase = match.phase,
		round = match.round,
		myScore = me.score,
		theirScore = them.score,
		winRounds = Config.Match.WIN_ROUNDS,
		opponent = them.name,
		vsBot = match.vsBot,
		endsAt = match.endsAt,
		outcome = outcome,
		reason = reason,
	}
end

-- Sends everyone in the match their view. `winner` (side index, or nil for
-- a draw) and the reasons are only used for RoundOver / MatchOver.
local function broadcast(match: Match, winner: number?, winReason: string?, loseReason: string?)
	local finished = match.phase == "RoundOver" or match.phase == "MatchOver"
	for index, side in match.sides do
		local player = side.player
		if not (player and matchOf[player] == match and player.Parent == Players) then
			continue
		end
		local outcome: Types.Outcome? = nil
		local reason: string? = nil
		if finished then
			if winner == nil then
				outcome, reason = "Draw", winReason
			elseif winner == index then
				outcome, reason = "Win", winReason
			else
				outcome, reason = "Loss", loseReason
			end
		end
		Remotes.MatchState.fire(player, stateFor(match, index, outcome, reason))
	end
end

local function setFrozen(match: Match, frozen: boolean)
	for _, side in match.sides do
		local character = characterOf(side)
		if character then
			character:SetAttribute("Frozen", frozen)
			SpawnService.applyMovement(character, true)
		end
	end
end

local function removeFromQueue(player: Player)
	local index = table.find(queue, player)
	if index then
		table.remove(queue, index)
		Remotes.QueueState.fire(player, { queued = false, waiting = #queue })
		sendQueueState()
	end
end

---------------------------------------------------------------- flow

local startRound: (match: Match) -> ()

local function endMatch(match: Match, winner: number?, winReason: string, loseReason: string)
	local phase: Types.MatchPhase = match.phase
	if phase == "MatchOver" then
		return
	end
	match.phase = "MatchOver"
	match.token += 1
	match.endsAt = 0
	match.roundJanitor:cleanup()
	setFrozen(match, true)
	for _, side in match.sides do
		local character = characterOf(side)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:UnequipTools() -- frees the mouse for the end screen
		end
	end
	broadcast(match, winner, winReason, loseReason)
	Log.info(
		"MatchService",
		`match in arena {match.arena.id} over: {match.sides[1].score}-{match.sides[2].score}`
	)

	-- Players are no longer in this match (they may queue again right away).
	for _, side in match.sides do
		local player = side.player
		if player and matchOf[player] == match then
			matchOf[player] = nil
			player:SetAttribute("InDuel", nil)
		end
	end

	task.delay(Config.Match.MATCH_END_DELAY, function()
		for _, side in match.sides do
			local player = side.player
			-- Back to the lobby, unless they already started another match.
			if player and player.Parent == Players and matchOf[player] == nil then
				Remotes.MatchState.fire(player, {
					phase = "None",
					round = 0,
					myScore = 0,
					theirScore = 0,
					winRounds = Config.Match.WIN_ROUNDS,
					opponent = "",
					vsBot = false,
					endsAt = 0,
				})
				task.spawn(SpawnService.respawn, player, nil)
			end
			if side.bot then
				side.bot:destroy()
			end
		end
		local index = table.find(matches, match)
		if index then
			table.remove(matches, index)
		end
		ArenaService.release(match.arena)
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
		match.sides[winner].score += 1
	end

	if winner and match.sides[winner].score >= Config.Match.WIN_ROUNDS then
		broadcast(match, winner, winReason, loseReason)
		local token = match.token
		task.delay(Config.Match.ROUND_END_DELAY, function()
			if match.token == token then
				endMatch(match, winner, winReason, loseReason)
			end
		end)
		return
	end

	broadcast(match, winner, winReason, loseReason)
	local token = match.token
	task.delay(Config.Match.ROUND_END_DELAY, function()
		if match.token == token then
			startRound(match)
		end
	end)
end

local function onDeath(match: Match, loser: number)
	local winner = other(loser)
	local kill = match.lastKill
	local loserCharacter = characterOf(match.sides[loser])
	local headshot = kill ~= nil and kill.victim == loserCharacter and kill.headshot
	local suffix = if headshot then " · HEADSHOT" else ""
	roundOver(
		match,
		winner,
		`YOU ELIMINATED {match.sides[loser].name}{suffix}`,
		`ELIMINATED BY {match.sides[winner].name}{suffix}`
	)
end

local function onTimeUp(match: Match)
	local first, second = healthOf(match.sides[1]), healthOf(match.sides[2])
	if math.abs(first - second) < 0.5 then
		roundOver(match, nil, "TIME UP · SAME HEALTH · DRAW", "TIME UP · SAME HEALTH · DRAW")
	else
		roundOver(
			match,
			if first > second then 1 else 2,
			"TIME UP · MORE HEALTH",
			"TIME UP · LESS HEALTH"
		)
	end
end

-- Puts one side's fighter at its spawn: a fresh character, frozen.
local function spawnSide(match: Match, index: number)
	local side = match.sides[index]
	local at = match.arena.spawns[index]
	local character: Model? = nil
	if side.player then
		SpawnService.respawn(side.player, at)
		character = side.player.Character
	else
		if side.bot then
			side.bot:destroy()
		end
		local bot = Bot.spawn(match.arena.model, at)
		side.bot = bot
		character = bot.model
	end
	if not character then
		return
	end
	character:SetAttribute("Frozen", true)
	SpawnService.applyMovement(character, true)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		match.roundJanitor:add(humanoid.Died:Connect(function()
			onDeath(match, index)
		end))
	end
end

startRound = function(match: Match)
	match.round += 1
	match.phase = "Countdown"
	match.token += 1
	match.lastKill = nil
	local token = match.token

	-- Both sides at once (respawning yields).
	local pending = #match.sides
	for index in match.sides do
		task.spawn(function()
			spawnSide(match, index)
			pending -= 1
		end)
	end
	while pending > 0 and match.token == token do
		task.wait()
	end
	if match.token ~= token then
		return -- someone left while spawning
	end
	-- Each one aims at the other (only the bot uses this).
	for index, side in match.sides do
		if side.bot then
			side.bot.target = characterOf(match.sides[other(index)])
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
		match.endsAt = now() + Config.Match.ROUND_TIME
		setFrozen(match, false)
		broadcast(match, nil, nil, nil)
		task.delay(Config.Match.ROUND_TIME, function()
			if match.token == liveToken then
				onTimeUp(match)
			end
		end)
	end)
end

local function startMatch(players: { Player }, vsBot: boolean): boolean
	local arena = ArenaService.acquire()
	if not arena then
		return false
	end
	local sides: { Side } = {}
	for _, player in players do
		table.insert(sides, { player = player, name = player.DisplayName, score = 0 })
	end
	if vsBot then
		table.insert(sides, { name = Config.Bot.NAME, score = 0 })
	end
	local match: Match = {
		arena = arena,
		sides = sides,
		vsBot = vsBot,
		phase = "Countdown",
		round = 0,
		endsAt = 0,
		token = 0,
		roundJanitor = Janitor.new(),
		lastKill = nil,
	}
	table.insert(matches, match)
	for _, player in players do
		matchOf[player] = match
		player:SetAttribute("InDuel", true)
	end
	Log.info(
		"MatchService",
		`match started in arena {arena.id}: {sides[1].name} vs {sides[2].name}`
	)
	updateStatus()
	task.spawn(startRound, match)
	return true
end

local function tryPair()
	while #queue >= 2 do
		local first, second = queue[1], queue[2]
		if not startMatch({ first, second }, false) then
			for _, player in { first, second } do
				notify(player, "ALL ARENAS BUSY · STILL SEARCHING")
			end
			break
		end
		table.remove(queue, 1)
		table.remove(queue, 1)
		for _, player in { first, second } do
			Remotes.QueueState.fire(player, { queued = false, waiting = #queue })
		end
	end
	sendQueueState()
end

-- Forfeit: the other side wins the match.
local function forfeit(player: Player, left: boolean)
	local match = matchOf[player]
	if not match then
		return
	end
	local index = 1
	for i, side in match.sides do
		if side.player == player then
			index = i
		end
	end
	local name = match.sides[index].name
	if match.phase == "MatchOver" then
		return
	end
	endMatch(
		match,
		other(index),
		`{name} LEFT · VICTORY`,
		if left then "LEFT" else "YOU LEFT THE MATCH"
	)
	if not left then
		-- The leaver goes back now instead of waiting on the end screen.
		Remotes.MatchState.fire(player, {
			phase = "None",
			round = 0,
			myScore = 0,
			theirScore = 0,
			winRounds = Config.Match.WIN_ROUNDS,
			opponent = "",
			vsBot = false,
			endsAt = 0,
		})
		task.spawn(SpawnService.respawn, player, nil)
	end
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
	if request == "Queue" then
		if not table.find(queue, player) then
			table.insert(queue, player)
			tryPair()
		end
	elseif request == "Bot" then
		removeFromQueue(player)
		if not startMatch({ player }, true) then
			notify(player, "ALL ARENAS BUSY · TRY AGAIN SOON")
		end
	end
end

---------------------------------------------------------------- damage rule

-- Who `shooter` may damage right now: the other side of its match, only
-- while the round is live.
local function targetsFor(shooter: Model): { Model }
	for _, match in matches do
		if match.phase ~= "Live" then
			continue
		end
		for index, side in match.sides do
			if characterOf(side) == shooter then
				local target = characterOf(match.sides[other(index)])
				return if target then { target } else {}
			end
		end
	end
	return {}
end

function MatchService.start()
	CombatService.setTargetRule(targetsFor)
	CombatService.onKill(function(victim: Model, _killer: Model, headshot: boolean)
		for _, match in matches do
			for _, side in match.sides do
				if characterOf(side) == victim then
					match.lastKill = { victim = victim, headshot = headshot }
				end
			end
		end
	end)
	Remotes.MatchRequest.connect(onRequest)

	-- The old ARENA door label now shows how busy the arenas are.
	local lobby = Workspace:WaitForChild("Lobby")
	local status = lobby:FindFirstChild("ArenaStatus")
	local gui = status and status:FindFirstChild("Sign")
	statusLabel = gui and gui:FindFirstChildOfClass("TextLabel")
	updateStatus()

	Players.PlayerRemoving:Connect(function(player)
		forfeit(player, true)
		local index = table.find(queue, player)
		if index then
			table.remove(queue, index)
			sendQueueState()
		end
		matchOf[player] = nil
	end)
end

return MatchService
