--!strict
-- Duel queue and teleports.
--
-- Players press E at the ARENA door in the lobby to join (or leave) the
-- queue. When two are waiting, both are teleported to opposite ends of the
-- farm map. The duel ends when one of them dies, leaves the game, or walks
-- back to the lobby from the signpost at their spawn; whoever is still
-- standing is sent back to the lobby a few seconds later. Only one duel runs
-- at a time; the next pair waits in the queue.
--
-- Everything is decided here on the server. The client only gets short
-- notices to show on screen (Remotes.DuelNotice).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Farm = require(script.Parent.Parent.World.Farm)
local Net = require(script.Parent.Parent.Net)

local DuelSystem = {}

type Match = {
	players: { Player },
	connections: { RBXScriptConnection },
	ended: boolean,
}

local queue: { Player } = {}
local current: Match? = nil
local notice: RemoteEvent
local statusLabel: TextLabel? = nil
local farmSpawns: { CFrame } = {}

local function notify(player: Player, text: string)
	notice:FireClient(player, text)
end

local function updateStatus()
	local label = statusLabel
	if not label then
		return
	end
	if current then
		label.Text = `DUEL IN PROGRESS · {#queue} WAITING`
	elseif #queue > 0 then
		label.Text = `{#queue} / {Config.Duel.PLAYERS} WAITING · PRESS E`
	else
		label.Text = "PRESS E TO DUEL"
	end
end

local function lobbySpawn(): CFrame?
	local lobby = Workspace:FindFirstChild("Lobby")
	local spawn = lobby and lobby:FindFirstChild("LobbySpawn")
	if spawn and spawn:IsA("BasePart") then
		return spawn.CFrame * CFrame.new(0, 0.5, 0)
	end
	return nil
end

local function teleport(player: Player, cf: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root) then
		return
	end
	-- With streaming on, load the destination for this player first so they
	-- don't land before the ground exists on their screen.
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5)
	end)
	if player.Character == character then
		character:PivotTo(cf + Vector3.new(0, 3.5, 0))
	end
end

local function setSpeed(player: Player, speed: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end

local function sendToLobby(player: Player)
	local spawn = lobbySpawn()
	if spawn then
		teleport(player, spawn)
	end
	setSpeed(player, Config.Movement.LOBBY_WALK_SPEED)
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local tryStart: () -> ()

local function endMatch(match: Match, loser: Player?, reason: string)
	if match.ended then
		return
	end
	match.ended = true
	for _, connection in match.connections do
		connection:Disconnect()
	end
	if current == match then
		current = nil
	end

	for _, player in match.players do
		if player.Parent ~= Players then
			continue
		end
		player:SetAttribute("InDuel", nil)
		if player == loser then
			notify(player, reason)
		elseif loser then
			notify(player, "YOU WIN · back to the lobby soon")
		else
			notify(player, "DUEL OVER")
		end
		-- The dead respawn in the lobby by themselves; send the rest back.
		task.delay(Config.Duel.RETURN_DELAY, function()
			if
				player.Parent == Players
				and isAlive(player)
				and player:GetAttribute("InDuel") == nil
			then
				sendToLobby(player)
			end
		end)
	end
	Log.info("DuelSystem", `duel ended ({reason})`)
	updateStatus()
	tryStart()
end

local function startMatch(players: { Player })
	local match: Match = { players = players, connections = {}, ended = false }
	current = match

	for i, player in players do
		player:SetAttribute("InDuel", true)
		local spawn = farmSpawns[i] or farmSpawns[1]
		teleport(player, spawn)
		setSpeed(player, Config.Movement.DUEL_WALK_SPEED)
		notify(
			player,
			if #players == 1
				then "PRACTICE · look around the farm"
				else "DUEL! · find your opponent"
		)

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			table.insert(
				match.connections,
				humanoid.Died:Connect(function()
					endMatch(match, player, "YOU LOST")
				end)
			)
		end
		table.insert(
			match.connections,
			player.CharacterRemoving:Connect(function()
				endMatch(match, player, "YOU LEFT THE DUEL")
			end)
		)
	end
	Log.info("DuelSystem", `duel started with {#players} player(s)`)
	updateStatus()
end

tryStart = function()
	if current then
		return
	end
	-- Drop anyone who left or died while waiting.
	for i = #queue, 1, -1 do
		local player = queue[i]
		if player.Parent ~= Players or not isAlive(player) then
			table.remove(queue, i)
		end
	end

	local needed = Config.Duel.PLAYERS
	if Config.Duel.STUDIO_SOLO and RunService:IsStudio() and #Players:GetPlayers() == 1 then
		needed = 1
	end
	if #queue >= needed then
		local players = {}
		for _ = 1, needed do
			table.insert(players, table.remove(queue, 1) :: Player)
		end
		startMatch(players)
	end
	updateStatus()
end

local function toggleQueue(player: Player)
	if player:GetAttribute("InDuel") then
		return
	end
	local index = table.find(queue, player)
	if index then
		table.remove(queue, index)
		notify(player, "LEFT THE QUEUE")
	else
		table.insert(queue, player)
		notify(player, `IN QUEUE · {#queue} / {Config.Duel.PLAYERS} · press E again to leave`)
	end
	updateStatus()
	tryStart()
end

local function leaveDuel(player: Player)
	local match = current
	if match and table.find(match.players, player) then
		endMatch(match, player, "YOU LEFT THE DUEL")
		sendToLobby(player)
	end
end

function DuelSystem.init()
	notice = Net.event("DuelNotice")

	local farm = Farm.build(Workspace)
	for _, child in farm:GetChildren() do
		local index = child:GetAttribute("SpawnIndex")
		if child:IsA("BasePart") and typeof(index) == "number" then
			farmSpawns[index] = child.CFrame
		end
	end
	for _, prompt in farm:GetDescendants() do
		if prompt:IsA("ProximityPrompt") and prompt.Name == "LeavePrompt" then
			prompt.Triggered:Connect(leaveDuel)
		end
	end
	Log.info("DuelSystem", "farm map built")
end

function DuelSystem.start()
	-- The queue prompt sits at the bottom of the ARENA door.
	local lobby = Workspace:WaitForChild("Lobby")
	local door = lobby:FindFirstChild("ArenaDoor")
	if door and door:IsA("BasePart") then
		local spot = Instance.new("Attachment")
		spot.Name = "PromptSpot"
		spot.Position = Vector3.new(0, -door.Size.Y / 2 + 3, door.Size.Z / 2 + 0.5)
		spot.Parent = door
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Join / leave queue"
		prompt.ObjectText = "Duel"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = spot
		prompt.Triggered:Connect(toggleQueue)
	end

	local status = lobby:FindFirstChild("ArenaStatus")
	local gui = status and status:FindFirstChild("Sign")
	local label = gui and gui:FindFirstChildOfClass("TextLabel")
	statusLabel = label
	updateStatus()

	-- Everyone (re)spawns in the lobby: first person only, fast walking.
	local function onPlayer(player: Player)
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.WalkSpeed = Config.Movement.LOBBY_WALK_SPEED
			end
		end)
		if player.Character then
			setSpeed(player, Config.Movement.LOBBY_WALK_SPEED)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local index = table.find(queue, player)
		if index then
			table.remove(queue, index)
			updateStatus()
		end
	end)
end

return DuelSystem
