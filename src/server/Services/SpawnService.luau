--!strict
-- Spawning and movement speed for every player.
--
-- Roblox's automatic respawn is off (Players.CharacterAutoLoads = false),
-- so the server decides when and where characters appear: in the lobby
-- when you join, in the lobby Config.Respawn.TIME seconds after dying
-- outside a match, and wherever MatchService says during a match.
--
-- Walk speed follows three attributes: the player's "InDuel" (slower match
-- speed), the character's "Frozen" (cannot move or jump, 3-2-1) and
-- "Rooted" (cannot move but can shoot: quick draw).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SpawnService = {}

local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2

-- Sets walk speed and jumping from the character's state. The bot uses this
-- too (it has no Player, so `inMatch` is passed in).
function SpawnService.applyMovement(character: Model, inMatch: boolean)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local frozen = character:GetAttribute("Frozen") == true
		or character:GetAttribute("Rooted") == true
	humanoid.WalkSpeed = if frozen
		then 0
		elseif inMatch then Config.Movement.MATCH_WALK_SPEED
		else Config.Movement.LOBBY_WALK_SPEED
	humanoid.JumpPower = if frozen then 0 else DEFAULT_JUMP_POWER
	humanoid.JumpHeight = if frozen then 0 else DEFAULT_JUMP_HEIGHT
end

local function applyFor(player: Player)
	local character = player.Character
	if character then
		SpawnService.applyMovement(character, player:GetAttribute("InDuel") == true)
	end
end

-- Gives `player` a fresh character (full health, new gun) and puts it at
-- `at`, or at the lobby spawn when `at` is nil. Yields.
function SpawnService.respawn(player: Player, at: CFrame?)
	if player.Parent ~= Players then
		return
	end
	player:LoadCharacterAsync()
	local character = player.Character
	if at and character then
		character:PivotTo(at + Vector3.new(0, 3.5, 0))
	end
	applyFor(player)
end

function SpawnService.init()
	Players.CharacterAutoLoads = false
end

function SpawnService.start()
	local function onPlayer(player: Player)
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if not (humanoid and humanoid:IsA("Humanoid")) then
				return
			end
			applyFor(player)
			humanoid.Died:Once(function()
				-- In a match MatchService respawns you; elsewhere we do.
				if player:GetAttribute("InDuel") == true then
					return
				end
				task.wait(Config.Respawn.TIME)
				if player.Character == character and player:GetAttribute("InDuel") ~= true then
					SpawnService.respawn(player, nil)
				end
			end)
		end)
		if not player.Character then
			task.spawn(SpawnService.respawn, player, nil)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return SpawnService
