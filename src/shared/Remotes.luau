--!strict
-- Every RemoteEvent in the game, declared once, here.
--
-- Each remote has a direction, a payload type and (client -> server only)
-- a runtime check plus a per-player rate limit from Config.RateLimits.
-- The server creates the RemoteEvents (Remotes.init() in the server
-- bootstrap); clients wait for them. Game code never touches RemoteEvent
-- objects directly, only these typed wrappers:
--
--   client:  Remotes.FireDeagle.fire({ origin = ..., direction = ... })
--   server:  Remotes.FireDeagle.connect(function(player, request) ... end)
--   server:  Remotes.DeagleShot.fireAll(shot)
--   client:  Remotes.DeagleShot.connect(function(shot) ... end)
--
-- On the server a client call is dropped (and logged, at most every few
-- seconds per player) if it is over the rate limit or its payload fails
-- the check, so handlers only ever see well-formed data. Handlers must
-- still check game rules (is the gun equipped, is there ammo, ...).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)
local Validate = require(script.Parent.Util.Validate)
local RateLimiter = require(script.Parent.Util.RateLimiter)
local Log = require(script.Parent.Util.Log)

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"
local WARN_EVERY = 5 -- seconds between warnings about the same player

export type ClientToServer<T> = {
	name: string,
	-- Client only: send the payload to the server.
	fire: (payload: T) -> (),
	-- Server only: handle calls that passed the rate limit and the check.
	connect: (handler: (player: Player, payload: T) -> ()) -> RBXScriptConnection,
}

export type ServerToClient<T> = {
	name: string,
	-- Server only.
	fire: (player: Player, payload: T) -> (),
	fireAll: (payload: T) -> (),
	-- Client only.
	connect: (handler: (payload: T) -> ()) -> RBXScriptConnection,
}

type Limit = { read rate: number, read burst: number }

local names: { string } = {}
local limiters: { RateLimiter.RateLimiter } = {}
local lastWarning: { [Player]: number } = {}
local folder: Instance? = nil

local function getFolder(): Instance
	local found = folder
	if found then
		return found
	end
	if IS_SERVER then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if not existing then
			existing = Instance.new("Folder")
			existing.Name = FOLDER_NAME
			existing.Parent = ReplicatedStorage
		end
		folder = existing
		return existing :: Instance
	end
	local waited = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	folder = waited
	return waited
end

local function getEvent(name: string): RemoteEvent
	local parent = getFolder()
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	if IS_SERVER then
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = parent
		return event
	end
	return parent:WaitForChild(name) :: RemoteEvent
end

local function reject(player: Player, name: string, why: string)
	local now = os.clock()
	if now - (lastWarning[player] or -math.huge) >= WARN_EVERY then
		lastWarning[player] = now
		Log.warn("Remotes", `dropped {name} from {player.Name}: {why}`)
	end
end

local function clientToServer<T>(name: string, check: Validate.Check, limit: Limit): ClientToServer<T>
	table.insert(names, name)
	local limiter = RateLimiter.new(limit.rate, limit.burst)
	table.insert(limiters, limiter)

	return {
		name = name,
		fire = function(payload: T)
			assert(not IS_SERVER, `{name}.fire is client-only`)
			getEvent(name):FireServer(payload)
		end,
		connect = function(handler: (Player, T) -> ()): RBXScriptConnection
			assert(IS_SERVER, `{name}.connect is server-only`)
			return getEvent(name).OnServerEvent:Connect(function(player: Player, payload: unknown)
				if not limiter:allow(player) then
					reject(player, name, "rate limit")
					return
				end
				if not check(payload) then
					reject(player, name, "bad payload")
					return
				end
				handler(player, payload :: any)
			end)
		end,
	}
end

local function serverToClient<T>(name: string): ServerToClient<T>
	table.insert(names, name)
	return {
		name = name,
		fire = function(player: Player, payload: T)
			assert(IS_SERVER, `{name}.fire is server-only`)
			getEvent(name):FireClient(player, payload)
		end,
		fireAll = function(payload: T)
			assert(IS_SERVER, `{name}.fireAll is server-only`)
			getEvent(name):FireAllClients(payload)
		end,
		connect = function(handler: (T) -> ()): RBXScriptConnection
			assert(not IS_SERVER, `{name}.connect is client-only`)
			return getEvent(name).OnClientEvent:Connect(handler)
		end,
	}
end

local Remotes = {
	-- Client -> server: "I fired from here, in this direction" (camera).
	FireDeagle = clientToServer("FireDeagle", Validate.fireRequest, Config.RateLimits.FireDeagle) :: ClientToServer<Types.FireRequest>,
	-- Client -> server: "reload my Deagle". No payload.
	ReloadDeagle = clientToServer("ReloadDeagle", Validate.none, Config.RateLimits.ReloadDeagle) :: ClientToServer<nil>,

	-- Client -> server: lobby / match buttons (see Types.MatchRequest).
	MatchRequest = clientToServer(
		"MatchRequest",
		Validate.oneOf({ "Queue", "Ranked", "Mode", "Bot", "Leave" }),
		Config.RateLimits.MatchRequest
	) :: ClientToServer<Types.MatchRequest>,

	-- Client -> server: "I vote for this map" (a map id).
	MapVote = clientToServer("MapVote", Validate.stringMax(32), Config.RateLimits.MapVote) :: ClientToServer<string>,

	-- Client -> server: buy a skin, open a crate, equip a skin.
	ShopRequest = clientToServer(
		"ShopRequest",
		Validate.shopRequest,
		Config.RateLimits.ShopRequest
	) :: ClientToServer<Types.ShopRequest>,
	-- Server -> one client: the result of their shop request.
	ShopResult = serverToClient("ShopResult") :: ServerToClient<Types.ShopResult>,

	-- Client -> server: redeem a promo code (the typed text).
	RedeemCode = clientToServer("RedeemCode", Validate.stringMax(24), Config.RateLimits.RedeemCode) :: ClientToServer<string>,
	-- Server -> one client: what their code did.
	CodeResult = serverToClient("CodeResult") :: ServerToClient<Types.CodeResult>,

	-- Client -> server: save my settings (sensitivity, FOV, volume).
	SaveSettings = clientToServer(
		"SaveSettings",
		Validate.settings,
		Config.RateLimits.SaveSettings
	) :: ClientToServer<Types.Settings>,

	-- Client -> server: challenge someone, answer a challenge, rematch.
	ChallengeRequest = clientToServer(
		"ChallengeRequest",
		Validate.challengeRequest,
		Config.RateLimits.ChallengeRequest
	) :: ClientToServer<Types.ChallengeRequest>,
	-- Server -> one client: their open invites and rematch vote.
	ChallengeState = serverToClient("ChallengeState") :: ServerToClient<Types.ChallengeState>,
	-- Server -> the players of one match: someone was eliminated.
	KillFeed = serverToClient("KillFeed") :: ServerToClient<Types.KillFeedEntry>,

	-- Client -> server: show this title above my head ("" = none).
	SetTitle = clientToServer("SetTitle", Validate.stringMax(24), Config.RateLimits.SetTitle) :: ClientToServer<string>,
	-- Server -> one client: you levelled up (and what you got).
	LevelUp = serverToClient("LevelUp") :: ServerToClient<Types.LevelUp>,

	-- Client -> server: start / leave an aim range session.
	RangeRequest = clientToServer(
		"RangeRequest",
		Validate.oneOf({ "Start", "Leave" }),
		Config.RateLimits.RangeRequest
	) :: ClientToServer<Types.RangeRequest>,
	-- Server -> one client: their aim range session.
	RangeState = serverToClient("RangeState") :: ServerToClient<Types.RangeState>,
	-- Client -> server: I finished (or skipped) the first-time tutorial.
	TutorialDone = clientToServer("TutorialDone", Validate.none, Config.RateLimits.TutorialDone) :: ClientToServer<nil>,

	-- Server -> one client: an achievement unlocked.
	AchievementUnlocked = serverToClient("AchievementUnlocked") :: ServerToClient<Types.AchievementUnlocked>,

	-- Server -> one client: their saved stats (stats screen).
	ProfileData = serverToClient("ProfileData") :: ServerToClient<Types.ProfileView>,
	-- Server -> clients: the ranked top list (on join and every refresh).
	Leaderboard = serverToClient("Leaderboard") :: ServerToClient<Types.LeaderboardView>,
	-- Server -> one client: queue status for the lobby menu.
	QueueState = serverToClient("QueueState") :: ServerToClient<Types.QueueState>,
	-- Server -> one client: their match, from their point of view.
	MatchState = serverToClient("MatchState") :: ServerToClient<Types.MatchState>,
	-- Server -> clients: where a shot went, so everyone can draw it.
	DeagleShot = serverToClient("DeagleShot") :: ServerToClient<Types.ShotEvent>,
	-- Server -> the shooter: your shot hit (damage number, hit marker).
	HitConfirm = serverToClient("HitConfirm") :: ServerToClient<Types.HitConfirm>,
	-- Server -> the victim: who killed you (kill cam).
	KillCam = serverToClient("KillCam") :: ServerToClient<Types.KillInfo>,
	-- Server -> one client: a short line for the duel banner.
	DuelNotice = serverToClient("DuelNotice") :: ServerToClient<string>,
}

-- Server bootstrap calls this first: creates every RemoteEvent up front
-- and forgets rate-limit state when a player leaves.
function Remotes.init()
	assert(IS_SERVER, "Remotes.init is server-only")
	for _, name in names do
		getEvent(name)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastWarning[player] = nil
		for _, limiter in limiters do
			limiter:forget(player)
		end
	end)
end

return Remotes
