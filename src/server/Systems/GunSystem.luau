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
local Net = require(script.Parent.Parent.Net)

local GunSystem = {}

local WEAPON_ID = "Deagle"
local lastShot: { [Player]: number } = {}

local fireEvent: RemoteEvent
local reloadEvent: RemoteEvent
local shotEvent: RemoteEvent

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

local function isFinite(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < math.huge
end

local function reload(player: Player)
	local _, tool = equippedDeagle(player)
	if not tool or tool:GetAttribute("Reloading") == true then
		return
	end
	if (tool:GetAttribute("Ammo") :: number? or 0) >= Config.Deagle.MAGAZINE then
		return
	end
	tool:SetAttribute("Reloading", true)
	task.delay(Config.Deagle.RELOAD_TIME, function()
		if tool.Parent then
			tool:SetAttribute("Ammo", Config.Deagle.MAGAZINE)
			tool:SetAttribute("Reloading", false)
		end
	end)
end

local function inDuel(player: Player): boolean
	return player:GetAttribute("InDuel") == true
end

local function fire(player: Player, direction: unknown)
	if typeof(direction) ~= "Vector3" or not isFinite(direction) then
		return
	end
	local magnitude = direction.Magnitude
	if magnitude < 0.9 or magnitude > 1.1 then
		return
	end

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
	if now - (lastShot[player] or 0) < Config.Deagle.FIRE_INTERVAL * 0.8 then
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
	local result = Workspace:Raycast(origin, direction.Unit * Config.Deagle.RANGE, params)

	local hitPosition = if result
		then result.Position
		else origin + direction.Unit * Config.Deagle.RANGE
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
				if headshot then Config.Deagle.HEAD_DAMAGE else Config.Deagle.BODY_DAMAGE
			)
			victim = target
		end
	end

	shotEvent:FireAllClients(player, hitPosition, hitNormal, victim, headshot)

	if ammo - 1 <= 0 then
		reload(player)
	end
end

function GunSystem.init()
	fireEvent = Net.event("FireDeagle")
	reloadEvent = Net.event("ReloadDeagle")
	shotEvent = Net.event("DeagleShot")
end

function GunSystem.start()
	fireEvent.OnServerEvent:Connect(fire)
	reloadEvent.OnServerEvent:Connect(function(player: Player)
		reload(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastShot[player] = nil
	end)
end

return GunSystem
