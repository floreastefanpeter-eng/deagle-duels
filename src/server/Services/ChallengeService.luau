--!strict
-- Challenges and rematches.
--
-- Challenge: in the lobby you pick a player from the CHALLENGE list and
-- send them an invite (ChallengeRequest "Send"). They get it on screen
-- for Config.Challenge.INVITE_TIME seconds and can accept or decline. On
-- accept both play a friendly Duel (map vote, first to the mode's rounds)
-- through MatchService.startCustom: reduced coins, no stats or missions.
-- One open invite per sender (a new one replaces it), at most
-- MAX_INCOMING per receiver, and a cooldown before inviting the same
-- player again, so nobody can be spammed.
--
-- Rematch: after a match with at least two people (not ranked, not vs
-- the bot, nobody left), everyone in it can vote "Rematch" for
-- REMATCH_WINDOW seconds. When all of them voted and are free, the same
-- players start the same mode again, in the same teams. A rematch of a
-- friendly duel is friendly too.
--
-- Every player gets ChallengeState whenever their invites or rematch vote
-- change. The client only shows it; all checks are here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local DataService = require(script.Parent.DataService)
local MatchService = require(script.Parent.MatchService)

local ChallengeService = {}

type Invite = {
	from: Player,
	to: Player,
	expiresAt: number, -- server time
}

type Rematch = {
	modeId: string,
	players: { Player }, -- team order
	friendly: boolean,
	votes: { [Player]: boolean },
	endsAt: number, -- server time
}

local outgoing: { [Player]: Invite } = {} -- sender -> their open invite
local lastSent: { [Player]: { [Player]: number } } = {} -- sender -> to -> os.clock()
local rematchOf: { [Player]: Rematch } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string)
	Remotes.DuelNotice.fire(player, text)
end

local function incomingFor(player: Player): { Invite }
	local list = {}
	for _, invite in outgoing do
		if invite.to == player then
			table.insert(list, invite)
		end
	end
	table.sort(list, function(a: Invite, b: Invite)
		return a.expiresAt < b.expiresAt
	end)
	return list
end

local function opponentsText(rematch: Rematch, player: Player): string
	local names = {}
	for _, other in rematch.players do
		if other ~= player then
			table.insert(names, other.DisplayName)
		end
	end
	return table.concat(names, ", ")
end

local function send(player: Player)
	if player.Parent ~= Players then
		return
	end
	local incoming: { Types.ChallengeInvite } = {}
	for _, invite in incomingFor(player) do
		table.insert(incoming, {
			userId = invite.from.UserId,
			name = invite.from.DisplayName,
			expiresAt = invite.expiresAt,
		})
	end
	local mine = outgoing[player]
	local rematch = rematchOf[player]
	local votes = 0
	if rematch then
		for _ in rematch.votes do
			votes += 1
		end
	end
	Remotes.ChallengeState.fire(player, {
		incoming = incoming,
		outgoing = if mine
			then { userId = mine.to.UserId, name = mine.to.DisplayName, expiresAt = mine.expiresAt }
			else nil,
		rematch = if rematch
			then {
				opponent = opponentsText(rematch, player),
				votes = votes,
				needed = #rematch.players,
				voted = rematch.votes[player] == true,
				endsAt = rematch.endsAt,
			}
			else nil,
	})
end

---------------------------------------------------------------- invites

-- Removes the invite and tells both sides.
local function dropInvite(invite: Invite)
	if outgoing[invite.from] == invite then
		outgoing[invite.from] = nil
	end
	send(invite.from)
	send(invite.to)
end

-- Removes every invite to or from the player (they started a match or
-- left the game).
local function dropInvitesOf(player: Player)
	local mine = outgoing[player]
	if mine then
		dropInvite(mine)
	end
	for _, invite in incomingFor(player) do
		dropInvite(invite)
	end
end

local function playerById(userId: number?): Player?
	if userId == nil then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	return if player and player.Parent == Players then player else nil
end

local function ready(player: Player): boolean
	return not DataService.enabled() or DataService.isLoaded(player)
end

local function onSend(player: Player, target: Player)
	if target == player then
		return
	end
	if MatchService.isPlaying(player) then
		notify(player, "FINISH YOUR MATCH FIRST")
		return
	end
	if MatchService.isPlaying(target) then
		notify(player, `{target.DisplayName} IS IN A MATCH`)
		return
	end
	if not ready(player) then
		notify(player, "LOADING YOUR DATA · TRY AGAIN IN A MOMENT")
		return
	end
	local existing = outgoing[player]
	if existing and existing.to == target then
		return -- already invited
	end
	local sentTo = lastSent[player] or {}
	lastSent[player] = sentTo
	local last = sentTo[target]
	if last and os.clock() - last < Config.Challenge.RESEND_COOLDOWN then
		notify(player, "WAIT A MOMENT BEFORE INVITING AGAIN")
		return
	end
	-- They invited you too: that counts as accepting.
	local theirs = outgoing[target]
	if theirs and theirs.to == player then
		ChallengeService.accept(player, target)
		return
	end
	if #incomingFor(target) >= Config.Challenge.MAX_INCOMING then
		notify(player, `{target.DisplayName} HAS TOO MANY INVITES`)
		return
	end
	if existing then
		dropInvite(existing)
	end
	sentTo[target] = os.clock()
	local invite: Invite = {
		from = player,
		to = target,
		expiresAt = now() + Config.Challenge.INVITE_TIME,
	}
	outgoing[player] = invite
	send(player)
	send(target)
end

-- `player` accepts the invite `from` sent them.
function ChallengeService.accept(player: Player, from: Player)
	local invite = outgoing[from]
	if not (invite and invite.to == player and invite.expiresAt > now()) then
		send(player)
		return
	end
	if MatchService.isPlaying(player) or MatchService.isPlaying(from) then
		notify(player, "ONE OF YOU IS IN A MATCH")
		dropInvite(invite)
		return
	end
	if not (ready(player) and ready(from)) then
		notify(player, "LOADING DATA · TRY AGAIN IN A MOMENT")
		return
	end
	dropInvite(invite)
	if MatchService.startCustom(Config.Challenge.MODE, { from, player }, true) then
		Log.info("ChallengeService", `{from.Name} vs {player.Name} (challenge)`)
	else
		notify(player, "ALL ARENAS BUSY · TRY AGAIN SOON")
		notify(from, "ALL ARENAS BUSY · TRY AGAIN SOON")
	end
end

---------------------------------------------------------------- rematch

local function clearRematch(rematch: Rematch)
	for _, player in rematch.players do
		if rematchOf[player] == rematch then
			rematchOf[player] = nil
			send(player)
		end
	end
end

local function onMatchEnded(info: MatchService.EndedMatch)
	if info.vsBot or info.ranked or info.anyoneLeft or #info.players < 2 then
		return
	end
	local rematch: Rematch = {
		modeId = info.modeId,
		players = info.players,
		friendly = info.friendly,
		votes = {},
		endsAt = now() + Config.Challenge.REMATCH_WINDOW,
	}
	for _, player in info.players do
		local old = rematchOf[player]
		if old then
			clearRematch(old)
		end
	end
	for _, player in info.players do
		rematchOf[player] = rematch
		send(player)
	end
end

local function onRematch(player: Player)
	local rematch = rematchOf[player]
	if not rematch or rematch.endsAt <= now() then
		return
	end
	if MatchService.isPlaying(player) then
		return
	end
	rematch.votes[player] = true
	for _, other in rematch.players do
		if other ~= player and not rematch.votes[other] then
			notify(other, `{player.DisplayName} WANTS A REMATCH`)
		end
	end
	for _, other in rematch.players do
		if not rematch.votes[other] then
			for _, each in rematch.players do
				send(each)
			end
			return -- still waiting for someone
		end
	end
	-- Everyone voted.
	clearRematch(rematch)
	for _, other in rematch.players do
		if other.Parent ~= Players or MatchService.isPlaying(other) then
			for _, each in rematch.players do
				notify(each, "REMATCH CANCELLED · SOMEONE IS BUSY")
			end
			return
		end
	end
	if not MatchService.startCustom(rematch.modeId, rematch.players, rematch.friendly) then
		for _, each in rematch.players do
			notify(each, "ALL ARENAS BUSY · TRY AGAIN SOON")
		end
	end
end

---------------------------------------------------------------- setup

local function onRequest(player: Player, request: Types.ChallengeRequest)
	local action = request.action
	if action == "Rematch" then
		onRematch(player)
		return
	elseif action == "Cancel" then
		local mine = outgoing[player]
		if mine then
			dropInvite(mine)
		end
		return
	end
	local target = playerById(request.userId)
	if not target then
		send(player)
		return
	end
	if action == "Send" then
		onSend(player, target)
	elseif action == "Accept" then
		ChallengeService.accept(player, target)
	elseif action == "Decline" then
		local invite = outgoing[target]
		if invite and invite.to == player then
			dropInvite(invite)
			notify(target, `{player.DisplayName} DECLINED YOUR CHALLENGE`)
		end
	end
end

function ChallengeService.start()
	Remotes.ChallengeRequest.connect(onRequest)
	MatchService.onEnded(onMatchEnded)
	MatchService.onStarted(function(list: { Player })
		for _, player in list do
			dropInvitesOf(player)
			local rematch = rematchOf[player]
			if rematch then
				clearRematch(rematch)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		dropInvitesOf(player)
		local rematch = rematchOf[player]
		if rematch then
			clearRematch(rematch)
			for _, other in rematch.players do
				if other ~= player then
					notify(other, `{player.DisplayName} LEFT · NO REMATCH`)
				end
			end
		end
		lastSent[player] = nil
		for _, sentTo in lastSent do
			sentTo[player] = nil
		end
	end)

	-- Expire old invites and rematch votes.
	task.spawn(function()
		while true do
			task.wait(1)
			local time = now()
			for _, invite in outgoing do
				if invite.expiresAt <= time then
					dropInvite(invite)
					notify(invite.from, `{invite.to.DisplayName} DID NOT ANSWER`)
				end
			end
			for _, rematch in rematchOf do
				if rematch.endsAt <= time then
					clearRematch(rematch)
				end
			end
		end
	end)
end

return ChallengeService
