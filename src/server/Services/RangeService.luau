--!strict
-- The aim range (AIM RANGE in the lobby). Numbers in Config.Range.
--
-- RangeRequest "Start": you get a free lane, are moved into its booth and
-- held still there (you can still turn and shoot). After the countdown,
-- targets pop up downrange for TIME seconds; some slide sideways. The
-- server owns everything: it places and moves the targets, and a hit only
-- counts if the server's own raycast of your shot (CombatService) hits one
-- of YOUR lane's targets. A red centre gives INNER points, the ring OUTER,
-- plus QUICK_BONUS for a fast hit. At the end your best score is saved,
-- you get a little XP, and after RESULT_TIME you go back to the lobby.
-- "Leave" ends it early (no XP then). Starting a match ends it too.
--
-- The player has the "InRange" attribute while in a session, so the lobby
-- menus hide.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.CombatService)
local DataService = require(script.Parent.DataService)
local LevelService = require(script.Parent.LevelService)
local MatchService = require(script.Parent.MatchService)
local SpawnService = require(script.Parent.SpawnService)
local Range = require(script.Parent.Parent.World.Range)

local RangeService = {}

type Target = {
	model: Model,
	inner: BasePart,
	outer: BasePart,
	base: CFrame, -- where it appeared
	bornAt: number, -- os.clock()
	speed: number, -- sideways studs per second (0 = still)
	minX: number,
	maxX: number,
}

type Session = {
	player: Player,
	lane: Range.Lane,
	phase: "Countdown" | "Live" | "Done",
	endsAt: number, -- server time
	score: number,
	hits: number,
	shots: number,
	best: number,
	targets: { Target },
	token: number,
}

local lanes: { Range.Lane } = {}
local laneUser: { [number]: Player } = {} -- lane index -> player
local sessions: { [Player]: Session } = {}
local rng = Random.new()

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function send(session: Session, points: number?, xp: number?)
	Remotes.RangeState.fire(session.player, {
		active = true,
		phase = session.phase,
		endsAt = session.endsAt,
		score = session.score,
		hits = session.hits,
		shots = session.shots,
		best = session.best,
		points = points,
		xp = xp,
	})
end

local function holdStill(player: Player, still: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid) then
		return
	end
	if still then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	else
		SpawnService.applyMovement(character, false)
	end
end

---------------------------------------------------------------- targets

local function removeTarget(session: Session, target: Target)
	local index = table.find(session.targets, target)
	if index then
		table.remove(session.targets, index)
	end
	target.model:Destroy()
end

local function spawnTarget(session: Session)
	local c = Config.Range
	local lane = session.lane
	local o = c.ORIGIN
	local x = lane.centreX + rng:NextNumber(-lane.halfWidth, lane.halfWidth)
	local z = o.Z - rng:NextNumber(c.NEAR, c.FAR)
	local y = o.Y + rng:NextNumber(3, 7)
	local base = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(90), 0) -- disc faces the booth

	local model = Instance.new("Model")
	model.Name = "Target"
	local outer = Instance.new("Part")
	outer.Name = "Outer"
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(0.4, 4, 4)
	outer.Color = Palette.WHITE
	outer.Material = Enum.Material.SmoothPlastic
	outer.Anchored = true
	outer.CanCollide = false
	outer.CFrame = base
	outer:SetAttribute("RangeOwner", session.player.UserId)
	outer.Parent = model
	local inner = Instance.new("Part")
	inner.Name = "Inner"
	inner.Shape = Enum.PartType.Cylinder
	inner.Size = Vector3.new(0.5, 1.6, 1.6)
	inner.Color = Palette.RED
	inner.Material = Enum.Material.Neon
	inner.Anchored = true
	inner.CanCollide = false
	inner.CFrame = base * CFrame.new(-0.06, 0, 0)
	inner:SetAttribute("RangeOwner", session.player.UserId)
	inner:SetAttribute("Inner", true)
	inner.Parent = model
	model.PrimaryPart = outer
	model.Parent = lane.folder

	local moving = rng:NextNumber() < c.MOVING_CHANCE
	table.insert(session.targets, {
		model = model,
		inner = inner,
		outer = outer,
		base = base,
		bornAt = os.clock(),
		speed = if moving then c.TARGET_SPEED * (if rng:NextNumber() < 0.5 then -1 else 1) else 0,
		minX = lane.centreX - lane.halfWidth,
		maxX = lane.centreX + lane.halfWidth,
	})
end

local function clearTargets(session: Session)
	for _, target in table.clone(session.targets) do
		removeTarget(session, target)
	end
end

---------------------------------------------------------------- sessions

local function stop(player: Player, sendBack: boolean)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	session.token += 1
	clearTargets(session)
	if laneUser[session.lane.index] == player then
		laneUser[session.lane.index] = nil
	end
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("InRange", nil)
	Remotes.RangeState.fire(player, {
		active = false,
		phase = "Done",
		endsAt = 0,
		score = 0,
		hits = 0,
		shots = 0,
		best = 0,
	})
	if sendBack then
		task.spawn(SpawnService.respawn, player, nil)
	else
		holdStill(player, false)
	end
end

local function finish(session: Session)
	session.phase = "Done"
	session.token += 1
	clearTargets(session)
	local c = Config.Range
	local xp = math.min(c.MAX_XP, session.score // c.SCORE_PER_XP)
	local player = session.player
	DataService.update(player, function(data)
		data.rangeBest = math.max(data.rangeBest, session.score)
	end)
	if xp > 0 then
		LevelService.addXp(player, xp)
	end
	session.endsAt = now() + c.RESULT_TIME
	send(session, nil, xp)
	Log.info(
		"RangeService",
		`{player.Name} scored {session.score} ({session.hits}/{session.shots})`
	)
	local token = session.token
	task.delay(c.RESULT_TIME, function()
		if sessions[player] == session and session.token == token then
			stop(player, true)
		end
	end)
end

local function start(player: Player)
	if sessions[player] or MatchService.isPlaying(player) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and humanoid.Health > 0) then
		return
	end
	local lane: Range.Lane? = nil
	for _, candidate in lanes do
		if not laneUser[candidate.index] then
			lane = candidate
			break
		end
	end
	if not lane then
		Remotes.DuelNotice.fire(player, "AIM RANGE FULL · TRY AGAIN SOON")
		return
	end
	laneUser[lane.index] = player
	local data = DataService.get(player)
	local c = Config.Range
	local session: Session = {
		player = player,
		lane = lane,
		phase = "Countdown",
		endsAt = now() + c.COUNTDOWN,
		score = 0,
		hits = 0,
		shots = 0,
		best = if data then data.rangeBest else 0,
		targets = {},
		token = 0,
	}
	sessions[player] = session
	player:SetAttribute("InRange", true)
	character:PivotTo(lane.stand + Vector3.new(0, 3, 0))
	holdStill(player, true)
	-- Dying or a new character ends the session.
	humanoid.Died:Once(function()
		if sessions[player] == session then
			stop(player, false)
		end
	end)
	send(session)

	local token = session.token
	task.delay(c.COUNTDOWN, function()
		if sessions[player] ~= session or session.token ~= token then
			return
		end
		session.phase = "Live"
		session.endsAt = now() + c.TIME
		for _ = 1, c.TARGETS_AT_ONCE do
			spawnTarget(session)
		end
		send(session)
		task.delay(c.TIME, function()
			if sessions[player] == session and session.token == token then
				finish(session)
			end
		end)
	end)
end

-- A shot by a player that hurt nobody: did it hit one of their targets?
local function onShot(player: Player, wall: RaycastResult?)
	local session = sessions[player]
	if not (session and session.phase == "Live") then
		return
	end
	session.shots += 1
	local part = wall and wall.Instance
	if not (part and part:GetAttribute("RangeOwner") == player.UserId) then
		send(session)
		return
	end
	for _, target in session.targets do
		if target.inner == part or target.outer == part then
			local c = Config.Range
			local points = if part == target.inner then c.INNER else c.OUTER
			if os.clock() - target.bornAt <= c.QUICK_TIME then
				points += c.QUICK_BONUS
			end
			session.score += points
			session.hits += 1
			removeTarget(session, target)
			spawnTarget(session)
			send(session, points)
			return
		end
	end
	send(session)
end

-- Moves sliding targets and replaces the ones that timed out.
local function step(dt: number)
	local clock = os.clock()
	for _, session in sessions do
		if session.phase ~= "Live" then
			continue
		end
		for _, target in table.clone(session.targets) do
			if clock - target.bornAt >= Config.Range.TARGET_LIFETIME then
				removeTarget(session, target)
				spawnTarget(session)
			elseif target.speed ~= 0 then
				local cf = target.outer.CFrame
				local x = cf.Position.X + target.speed * dt
				if x < target.minX or x > target.maxX then
					target.speed = -target.speed
					x = math.clamp(x, target.minX, target.maxX)
				end
				local moved = cf.Rotation + Vector3.new(x, cf.Position.Y, cf.Position.Z)
				target.outer.CFrame = moved
				target.inner.CFrame = moved * CFrame.new(-0.06, 0, 0)
			end
		end
	end
end

local function onRequest(player: Player, request: Types.RangeRequest)
	if request == "Start" then
		local session = sessions[player]
		if session and session.phase == "Done" then
			stop(player, false) -- AGAIN from the result card
		end
		start(player)
	elseif sessions[player] then
		stop(player, true)
	end
end

function RangeService.init()
	lanes = Range.build(Workspace)
end

function RangeService.start()
	Remotes.RangeRequest.connect(onRequest)
	CombatService.onPlayerShot(onShot)
	MatchService.onStarted(function(list: { Player })
		for _, player in list do
			stop(player, false) -- the match moves them anyway
		end
	end)
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		stop(player, false)
	end)
	Log.info("RangeService", `{#lanes} range lanes ready`)
end

return RangeService
