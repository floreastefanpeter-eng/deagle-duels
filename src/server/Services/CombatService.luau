--!strict
-- Server side of shooting the Deagle.
--
-- The client only says "I fired in this direction" (FireDeagle) or "reload"
-- (ReloadDeagle). The server checks everything itself: the gun is in the
-- shooter's hand, they are alive, the fire rate, the ammo, and the
-- direction. It then casts the ray from the shooter's own head, applies the
-- damage and tells every client where the shot went (DeagleShot) so they
-- can draw the tracer.
--
-- Damage only counts between two players in the same duel. In the lobby
-- the gun still fires, but nobody gets hurt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CombatService = {}

local WEAPON_ID = "Deagle"
local lastShot: { [Player]: number } = {}

local function equippedDeagle(player: Player): (Model?, Tool?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID then
			return character, child
		end
	end
	return nil, nil
end

local function reload(player: Player)
	local _, tool = equippedDeagle(player)
	if not tool or tool:GetAttribute("Reloading") == true then
		return
	end
	if (tool:GetAttribute("Ammo") :: number? or 0) >= Config.Weapon.MAGAZINE then
		return
	end
	tool:SetAttribute("Reloading", true)
	task.delay(Config.Weapon.RELOAD_TIME, function()
		if tool.Parent then
			tool:SetAttribute("Ammo", Config.Weapon.MAGAZINE)
			tool:SetAttribute("Reloading", false)
		end
	end)
end

local function inDuel(player: Player): boolean
	return player:GetAttribute("InDuel") == true
end

-- `direction` already passed Remotes' check (finite, about 1 stud long).
local function fire(player: Player, direction: Vector3)
	local character, tool = equippedDeagle(player)
	if not (character and tool) then
		return
	end
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end

	-- Fire rate (a little slack for network jitter) and ammo.
	local now = os.clock()
	if now - (lastShot[player] or 0) < Config.Weapon.FIRE_INTERVAL * 0.8 then
		return
	end
	if tool:GetAttribute("Reloading") == true then
		return
	end
	local ammo = tool:GetAttribute("Ammo") :: number? or 0
	if ammo <= 0 then
		return
	end
	lastShot[player] = now
	tool:SetAttribute("Ammo", ammo - 1)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local origin = head.Position
	local result = Workspace:Raycast(origin, direction.Unit * Config.Weapon.RANGE, params)

	local hitPosition = if result
		then result.Position
		else origin + direction.Unit * Config.Weapon.RANGE
	local hitNormal = if result then result.Normal else Vector3.zero
	local victim: Player? = nil
	local headshot = false

	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		local target = model and Players:GetPlayerFromCharacter(model)
		if humanoid and target and humanoid.Health > 0 and inDuel(player) and inDuel(target) then
			headshot = result.Instance.Name == "Head"
			humanoid:TakeDamage(
				if headshot then Config.Weapon.HEAD_DAMAGE else Config.Weapon.BODY_DAMAGE
			)
			victim = target
		end
	end

	Remotes.DeagleShot.fireAll({
		shooter = player,
		hitPosition = hitPosition,
		hitNormal = hitNormal,
		victim = victim,
		headshot = headshot,
	})

	if ammo - 1 <= 0 then
		reload(player)
	end
end

function CombatService.start()
	Remotes.FireDeagle.connect(fire)
	Remotes.ReloadDeagle.connect(function(player: Player)
		reload(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastShot[player] = nil
	end)
end

return CombatService
