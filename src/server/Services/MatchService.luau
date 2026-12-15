--!strict
-- 1v1 matches: matchmaking queue, rounds, score, and the training bot.
--
-- Lobby buttons send MatchRequest:
--   "Queue"  join the 1v1 queue; two waiting players are paired at once
--   "Ranked" join the ranked queue: paired by MMR (the allowed gap grows
--            the longer you wait), played on the Ranked map, no vote, and
--            the result moves both players' MMR (Elo, see settleRanked)
--   "Bot"    play the training bot right away
--   "Leave"  leave the queue, or forfeit the match you are in
--
-- A match starts with a map vote (Config.Maps.VOTE_OPTIONS maps, not the
-- ones these players just played; most votes wins, ties and no votes are
-- random). Then it takes a free copy of that map (ArenaService), so many
-- matches can run at once. Each round: both fighters get a fresh character at opposite spawns, frozen for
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
local DataService = require(script.Parent.DataService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local SeasonService = require(script.Parent.SeasonService)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Bot = require(script.Parent.Parent.Match.Bot)

local MatchService = {}

type Side = {
	player: Player?, -- nil for the bot
	bot: Bot.Bot?,
	name: string,
	score: number,
	kills: number,
	headshots: number,
}

-- How a match ended: played out, someone left / forfeited, or cancelled
-- before it started (no stats or coins then).
type EndKind = "Normal" | "Forfeit" | "Cancelled"

type Match = {
	arena: ArenaService.Arena?, -- nil while voting
	sides: { Side },
	vsBot: boolean,
	phase: Types.MatchPhase,
	round: number,
	endsAt: number,
	token: number, -- bumps every phase change; stale timers check it
	roundJanitor: Janitor.Janitor,
	lastKill: { victim: Model, headshot: boolean }?,
	mapId: string,
	mapOptions: { string },
	votes: { [Player]: string },
	coins: { [Player]: number }, -- coins earned, filled when it ends
	ranked: boolean,
	mmrChange: { [Player]: number }, -- ranked, filled when it ends
	mmrAfter: { [Player]: number },
}

type RankedEntry = { player: Player, since: number }

local queue: { Player } = {}
local rankedQueue: { RankedEntry } = {}
-- Ranked matches between the same two players: times they ended (for the
-- anti-boosting limit). Key: "<lower UserId>:<higher UserId>".
local rankedPairs: { [string]: { number } } = {}
local matchOf: { [Player]: Match } = {}
local matches: { Match } = {}
local statusLabel: TextLabel? = nil
local lastMap: { [Player]: string } = {}
local rng = Random.new()

---------------------------------------------------------------- helpers

-- MatchState for "not in a match" (back in the lobby).
local NO_MATCH: Types.MatchState = {
	phase = "None",
	round = 0,
	myScore = 0,
	theirScore = 0,
	winRounds = Config.Match.WIN_ROUNDS,
	opponent = "",
	vsBot = false,
	endsAt = 0,
	mapId = "",
	ranked = false,
}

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
		local busy = ArenaService.busyCount()
		label.Text = `{busy} PLAYING · {#queue + #rankedQueue} IN QUEUE`
	end
end

local function sendQueueState()
	for _, player in queue do
		Remotes.QueueState.fire(player, { queued = true, waiting = #queue, ranked = false })
	end
	for _, entry in rankedQueue do
		Remotes.QueueState.fire(
			entry.player,
			{ queued = true, waiting = #rankedQueue, ranked = true }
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

local function stateFor(
	match: Match,
	index: number,
	outcome: Types.Outcome?,
	reason: string?
): Types.MatchState
	local me = match.sides[index]
	local them = match.sides[other(index)]
	local voting = match.phase == "Vote"
	local counts: { [string]: number } = {}
	for _, id in match.votes do
		counts[id] = (counts[id] or 0) + 1
	end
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
		mapId = match.mapId,
		mapOptions = if voting then match.mapOptions else nil,
		votes = if voting then counts else nil,
		myVote = if voting and me.player then match.votes[me.player] else nil,
		coinsEarned = if match.phase == "MatchOver" and me.player
			then match.coins[me.player]
			else nil,
		ranked = match.ranked,
		mmrChange = if match.phase == "MatchOver" and me.player
			then match.mmrChange[me.player]
			else nil,
		mmr = if match.phase == "MatchOver" and me.player then match.mmrAfter[me.player] else nil,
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
	local ranked = rankedIndex(player)
	if index then
		table.remove(queue, index)
	end
	if ranked then
		table.remove(rankedQueue, ranked)
	end
	if index or ranked then
		Remotes.QueueState.fire(player, { queued = false, waiting = 0, ranked = false })
		sendQueueState()
	end
end

---------------------------------------------------------------- flow

local startRound: (match: Match) -> ()

-- Saves the result: wins / losses / kills / coins (Config.Economy).
-- Against the bot only reduced coins count. Stats never change for a
-- cancelled match.
local function settle(match: Match, winner: number?, kind: EndKind)
	if kind == "Cancelled" then
		return
	end
	local economy = Config.Economy
	for index, side in match.sides do
		local player = side.player
		if not player then
			continue
		end
		local won = winner == index
		local coins: number
		if kind == "Forfeit" then
			coins = if won then economy.COINS_FORFEIT_WIN else 0
		else
			coins = if won then economy.COINS_WIN else economy.COINS_LOSS
		end
		coins += side.kills * economy.COINS_PER_KILL + side.headshots * economy.COINS_PER_HEADSHOT
		if match.vsBot then
			coins = math.floor(coins * economy.BOT_COIN_MULTIPLIER)
		end
		match.coins[player] = coins
		local opponent = match.sides[other(index)]
		DataService.update(player, function(data)
			data.coins += coins
			if not match.vsBot then
				data.matches += 1
				data.kills += side.kills
				data.headshots += side.headshots
				data.deaths += opponent.kills
				if won then
					data.wins += 1
				elseif winner ~= nil then
					data.losses += 1
				end
			end
		end)
		DataService.saveSoon(player)
	end
end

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
	local a, b = match.sides[1].player, match.sides[2].player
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
	end
	if not counts then
		for _, player in { a, b } do
			notify(player, "SAME OPPONENT TOO OFTEN · NO MMR CHANGE")
		end
	end
end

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
	settleRanked(match, winner, kind)
	settle(match, winner, kind)
	match.phase = "MatchOver"
	match.token += 1
	match.endsAt = 0
	match.roundJanitor:cleanup()
	local arena = match.arena
	if arena then
		setFrozen(match, true)
		for _, side in match.sides do
			local character = characterOf(side)
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:UnequipTools() -- frees the mouse for the end screen
			end
		end
	end
	broadcast(match, winner, winReason, loseReason)
	Log.info(
		"MatchService",
		`match on {match.mapId} over: {match.sides[1].score}-{match.sides[2].score}`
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
				Remotes.MatchState.fire(player, NO_MATCH)
				-- Ended during the vote: they never left the lobby.
				if arena then
					task.spawn(SpawnService.respawn, player, nil)
				end
			end
			if side.bot then
				side.bot:destroy()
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
		match.sides[winner].score += 1
	end

	if winner and match.sides[winner].score >= Config.Match.WIN_ROUNDS then
		broadcast(match, winner, winReason, loseReason)
		local token = match.token
		task.delay(Config.Match.ROUND_END_DELAY, function()
			if match.token == token then
				endMatch(match, winner, winReason, loseReason, "Normal")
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
	local arena = match.arena :: ArenaService.Arena
	local at = arena.spawns[index]
	local character: Model? = nil
	if side.player then
		SpawnService.respawn(side.player, at)
		character = side.player.Character
	else
		if side.bot then
			side.bot:destroy()
		end
		local bot = Bot.spawn(arena.model, at)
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

-- Map ids offered in the vote: random, skipping the maps these players
-- just played when there are enough others.
local function pickOptions(players: { Player }): { string }
	local fresh: { string } = {}
	local played: { string } = {}
	for _, entry in Config.Maps.LIST do
		local recent = false
		for _, player in players do
			if lastMap[player] == entry.id then
				recent = true
			end
		end
		table.insert(if recent then played else fresh, entry.id)
	end
	local function shuffle(list: { string })
		for i = #list, 2, -1 do
			local j = rng:NextInteger(1, i)
			list[i], list[j] = list[j], list[i]
		end
	end
	shuffle(fresh)
	shuffle(played)
	local options = {}
	for _, list in { fresh, played } do
		for _, id in list do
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
		for _, side in match.sides do
			if side.player then
				notify(side.player, "ALL ARENAS BUSY · TRY AGAIN SOON")
			end
		end
		endMatch(match, nil, "NO FREE ARENA", "NO FREE ARENA", "Cancelled")
		return
	end
	match.arena = arena
	match.mapId = arena.mapId
	for _, side in match.sides do
		local player = side.player
		if player then
			lastMap[player] = arena.mapId
			player:SetAttribute("InDuel", true)
		end
	end
	Log.info(
		"MatchService",
		`match on {arena.mapId} (slot {arena.slot}): {match.sides[1].name} vs {match.sides[2].name}`
	)
	updateStatus()
	task.spawn(startRound, match)
end

local function startMatch(players: { Player }, vsBot: boolean, ranked: boolean?): boolean
	local isRanked = ranked == true
	if isRanked then
		if not ArenaService.hasRoomFor(Config.Ranked.MAP) then
			return false
		end
	elseif not ArenaService.hasRoom() then
		return false
	end
	local sides: { Side } = {}
	for _, player in players do
		table.insert(
			sides,
			{ player = player, name = player.DisplayName, score = 0, kills = 0, headshots = 0 }
		)
	end
	if vsBot then
		table.insert(sides, { name = Config.Bot.NAME, score = 0, kills = 0, headshots = 0 })
	end
	local match: Match = {
		arena = nil,
		sides = sides,
		vsBot = vsBot,
		phase = "Vote",
		round = 0,
		endsAt = now() + Config.Maps.VOTE_TIME,
		token = 0,
		roundJanitor = Janitor.new(),
		lastKill = nil,
		mapId = "",
		mapOptions = if isRanked then { Config.Ranked.MAP } else pickOptions(players),
		votes = {},
		coins = {},
		ranked = isRanked,
		mmrChange = {},
		mmrAfter = {},
	}
	table.insert(matches, match)
	for _, player in players do
		matchOf[player] = match
	end
	if isRanked then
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
	for _, side in match.sides do
		if side.player and not match.votes[side.player] then
			return
		end
	end
	finishVote(match)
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
			Remotes.QueueState.fire(player, { queued = false, waiting = 0, ranked = false })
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
			if not startMatch({ first.player, best.player }, false, true) then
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
			Remotes.QueueState.fire(entry.player, { queued = false, waiting = 0, ranked = false })
		else
			table.insert(remaining, entry)
		end
	end
	rankedQueue = remaining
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
		if left then "LEFT" else "YOU LEFT THE MATCH",
		if match.phase == "Vote" then "Cancelled" else "Forfeit"
	)
	if not left then
		-- The leaver goes back now instead of waiting on the end screen.
		Remotes.MatchState.fire(player, NO_MATCH)
		if match.arena then
			task.spawn(SpawnService.respawn, player, nil)
		end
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
	if DataService.enabled() and not DataService.isLoaded(player) then
		notify(player, "LOADING YOUR DATA · TRY AGAIN IN A MOMENT")
		return
	end
	if request == "Queue" then
		if not table.find(queue, player) then
			removeFromQueue(player)
			table.insert(queue, player)
			tryPair()
		end
	elseif request == "Ranked" then
		if not DataService.isLoaded(player) then
			notify(player, "RANKED NEEDS SAVED DATA · RUN WALLY INSTALL")
			return
		end
		if not rankedIndex(player) then
			removeFromQueue(player)
			table.insert(rankedQueue, { player = player, since = os.clock() })
			sendQueueState()
			tryPairRanked()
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
	CombatService.onKill(function(victim: Model, killer: Model, headshot: boolean)
		for _, match in matches do
			if match.phase ~= "Live" then
				continue
			end
			for _, side in match.sides do
				if characterOf(side) == victim then
					match.lastKill = { victim = victim, headshot = headshot }
				elseif characterOf(side) == killer then
					side.kills += 1
					if headshot then
						side.headshots += 1
					end
				end
			end
		end
	end)
	Remotes.MatchRequest.connect(onRequest)
	Remotes.MapVote.connect(onVote)
	-- The allowed MMR gap grows while people wait, so keep trying.
	task.spawn(function()
		while true do
			task.wait(1)
			tryPairRanked()
		end
	end)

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
		end
		local ranked = rankedIndex(player)
		if ranked then
			table.remove(rankedQueue, ranked)
		end
		if index or ranked then
			sendQueueState()
		end
		matchOf[player] = nil
		lastMap[player] = nil
	end)
end

return MatchService
