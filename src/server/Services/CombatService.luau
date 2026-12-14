--!strict
-- Server side of shooting the Deagle. The server is the only judge.
--
-- The client says "I fired from here, in this direction" (FireDeagle) or
-- "reload" (ReloadDeagle). For every shot the server checks, itself:
--   * the Deagle is in the shooter's hand and they are alive,
--   * the fire rate (Config.Weapon.FIRE_INTERVAL, small slack for lag),
--   * the ammo and that they are not reloading,
--   * the origin: close to the head as the server sees it, no wall between,
--   * the hit: its own raycast against the world, plus lag-compensated
--     body part boxes (HitboxService), never further than RANGE.
-- Only then does it apply damage by hit zone (head / body / legs), and
-- tell everyone where the shot went (DeagleShot), the shooter what it hit
-- (HitConfirm) and a killed player who killed them (KillCam).
--
-- Damage only counts between two players in a duel. In the lobby the gun
-- still fires, but nobody gets hurt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local HitboxService = require(script.Parent.HitboxService)

local CombatService = {}

local WEAPON_ID = "Deagle"
local WARN_EVERY = 2 -- seconds between rejection warnings per player

local lastShot: { [Player]: number } = {}
local lastWarning: { [Player]: number } = {}

local DAMAGE: { [Types.HitZone]: number } = {
	Head = Config.Weapon.HEAD_DAMAGE,
	Body = Config.Weapon.BODY_DAMAGE,
	Legs = Config.Weapon.LEG_DAMAGE,
}

-- A shot the server refused. Logged (not every time) so cheats and bugs
-- show up in the Output window.
local function reject(player: Player, why: string)
	local now = os.clock()
	if now - (lastWarning[player] or -math.huge) >= WARN_EVERY then
		lastWarning[player] = now
		Log.warn("CombatService", `rejected shot from {player.Name}: {why}`)
	end
end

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

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- Players this shooter may hurt right now.
-- TODO(Phase 2): only the opponent in the same match.
local function targetsFor(shooter: Player): { Player }
	local targets = {}
	if not inDuel(shooter) then
		return targets
	end
	for _, other in Players:GetPlayers() do
		if other ~= shooter and inDuel(other) and isAlive(other) then
			table.insert(targets, other)
		end
	end
	return targets
end

-- Raycast params that see only the world: no characters, no effects.
local function worldParams(): RaycastParams
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

-- The point the shot starts from: the client's camera if that is believable,
-- otherwise the head as the server sees it.
local function shotOrigin(
	player: Player,
	head: BasePart,
	claimed: Vector3,
	params: RaycastParams
): Vector3
	local offset = claimed - head.Position
	if offset.Magnitude > Config.Weapon.MAX_ORIGIN_OFFSET then
		reject(player, `origin {math.floor(offset.Magnitude)} studs from head (using head)`)
		return head.Position
	end
	if offset.Magnitude > 0.05 and Workspace:Raycast(head.Position, offset, params) then
		reject(player, "origin behind a wall (using head)")
		return head.Position
	end
	return claimed
end

local function fire(player: Player, request: Types.FireRequest)
	local character, tool = equippedDeagle(player)
	if not (character and tool) then
		reject(player, "no Deagle in hand")
		return
	end
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end

	-- Fire rate, reloading, ammo.
	local now = os.clock()
	local minGap = Config.Weapon.FIRE_INTERVAL * Config.Weapon.FIRE_RATE_TOLERANCE
	if now - (lastShot[player] or -math.huge) < minGap then
		reject(player, "firing too fast")
		return
	end
	if tool:GetAttribute("Reloading") == true then
		reject(player, "reloading")
		return
	end
	local ammo = tool:GetAttribute("Ammo") :: number? or 0
	if ammo <= 0 then
		reject(player, "no ammo")
		return
	end
	lastShot[player] = now
	tool:SetAttribute("Ammo", ammo - 1)

	-- Where the bullet goes: the first wall, or the first body part before it.
	local params = worldParams()
	local direction = request.direction.Unit
	local origin = shotOrigin(player, head, request.origin, params)
	local range = Config.Weapon.RANGE
	local wall = Workspace:Raycast(origin, direction * range, params)
	local wallDistance = if wall then wall.Distance else range

	local hit = HitboxService.cast(
		origin,
		direction,
		wallDistance,
		targetsFor(player),
		HitboxService.rewindTime(player)
	)

	local victim: Player? = nil
	local headshot = false
	local hitPosition = if wall then wall.Position else origin + direction * range
	local hitNormal = if wall then wall.Normal else Vector3.zero

	if hit then
		local humanoid = hit.player.Character
			and hit.player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			local damage = DAMAGE[hit.zone]
			humanoid:TakeDamage(damage)
			local killed = humanoid.Health <= 0
			victim = hit.player
			headshot = hit.zone == "Head"
			hitPosition = hit.position
			hitNormal = Vector3.zero

			Remotes.HitConfirm.fire(player, {
				victim = hit.player,
				position = hit.position,
				damage = damage,
				zone = hit.zone,
				killed = killed,
			})
			if killed then
				local shooterHumanoid = character:FindFirstChildOfClass("Humanoid")
				Remotes.KillCam.fire(hit.player, {
					killer = player,
					headshot = headshot,
					killerHealth = if shooterHumanoid then math.ceil(shooterHumanoid.Health) else 0,
				})
				Log.info(
					"CombatService",
					`{player.Name} killed {hit.player.Name}{if headshot then " (headshot)" else ""}`
				)
			end
		end
	end

	Remotes.DeagleShot.fireAll({
		shooter = player,
		origin = origin,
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
		lastWarning[player] = nil
	end)
end

return CombatService
