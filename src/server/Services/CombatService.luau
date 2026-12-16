--!strict
-- Server side of shooting the Deagle. The server is the only judge.
--
-- The client says "I fired from here, in this direction" (FireDeagle) or
-- "reload" (ReloadDeagle). For every shot the server checks, itself:
--   * the Deagle is in the shooter's hand, they are alive and not frozen
--     (the 3-2-1 countdown sets the "Frozen" attribute on the character),
--   * the fire rate (Config.Weapon.FIRE_INTERVAL, small slack for lag),
--   * the ammo and that they are not reloading,
--   * the origin: close to the head as the server sees it, no wall between,
--   * the hit: its own raycast against the world, plus lag-compensated
--     body part boxes (HitboxService), never further than RANGE.
-- Only then does it apply damage by hit zone (head / body / legs), and
-- tell everyone where the shot went (DeagleShot), the shooter what it hit
-- (HitConfirm) and a killed player who killed them (KillCam).
--
-- Who may hurt whom is decided by MatchService (setTargetRule): only the
-- opponent in the same match, while the round is live. In the lobby the
-- gun still fires, but nobody gets hurt. The training bot shoots through
-- the same checks (CombatService.botFire).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local HitboxService = require(script.Parent.HitboxService)

local CombatService = {}

export type TargetRule = (shooter: Model) -> { Model }
export type KillHandler = (victim: Model, killer: Model, headshot: boolean) -> ()
-- May this shooter's hit on `zone` do damage? (Headshots-only mode.)
export type ZoneRule = (shooter: Model, zone: Types.HitZone) -> boolean
-- Damage of a hit (quick draw: any hit kills). Gets the normal damage.
export type DamageRule = (shooter: Model, zone: Types.HitZone, damage: number) -> number

local WEAPON_ID = "Deagle"
local WARN_EVERY = 2 -- seconds between rejection warnings per player

-- Weak keys: a destroyed character drops out by itself.
local lastShot: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastWarning: { [Player]: number } = {}
local targetRule: TargetRule = function(_shooter: Model)
	return {}
end
local killHandlers: { KillHandler } = {}
-- Called for every player shot that hit nobody: what the bullet hit in
-- the world (nil = nothing within RANGE). The aim range uses it.
export type ShotHandler = (player: Player, wall: RaycastResult?) -> ()
local shotHandlers: { ShotHandler } = {}
local zoneRule: ZoneRule = function(_shooter: Model, _zone: Types.HitZone)
	return true
end
local damageRule: DamageRule = function(_shooter: Model, _zone: Types.HitZone, damage: number)
	return damage
end

local DAMAGE: { [Types.HitZone]: number } = {
	Head = Config.Weapon.HEAD_DAMAGE,
	Body = Config.Weapon.BODY_DAMAGE,
	Legs = Config.Weapon.LEG_DAMAGE,
}

-- A shot the server refused. Logged (not every time) so cheats and bugs
-- show up in the Output window.
local function reject(player: Player?, why: string)
	if not player then
		return
	end
	local now = os.clock()
	if now - (lastWarning[player] or -math.huge) >= WARN_EVERY then
		lastWarning[player] = now
		Log.warn("CombatService", `rejected shot from {player.Name}: {why}`)
	end
end

local function aliveHumanoid(character: Model): Humanoid?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function deagleIn(character: Model): Tool?
	if not aliveHumanoid(character) then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID then
			return child
		end
	end
	return nil
end

function CombatService.reload(character: Model)
	local tool = deagleIn(character)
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

-- Raycast params that see only the world: no characters, no effects.
local function worldParams(extra: { Model }): RaycastParams
	local exclude: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	for _, model in extra do
		table.insert(exclude, model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

-- The point the shot starts from: the claimed point if believable,
-- otherwise the head as the server sees it.
local function shotOrigin(
	player: Player?,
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

-- One shot from `character` (a player's or the bot's). `player` is nil for
-- the bot. Every check happens here.
local function shoot(
	character: Model,
	player: Player?,
	claimedOrigin: Vector3,
	claimedDirection: Vector3,
	rewind: number
)
	local tool = deagleIn(character)
	if not tool then
		reject(player, "no Deagle in hand")
		return
	end
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	if character:GetAttribute("Frozen") == true then
		reject(player, "frozen (countdown)")
		return
	end

	-- Fire rate, reloading, ammo.
	local now = os.clock()
	local minGap = Config.Weapon.FIRE_INTERVAL * Config.Weapon.FIRE_RATE_TOLERANCE
	if now - (lastShot[character] or -math.huge) < minGap then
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
	lastShot[character] = now
	tool:SetAttribute("Ammo", ammo - 1)

	-- Where the bullet goes: the first wall, or the first body part before it.
	local targets = targetRule(character)
	local skip = table.clone(targets)
	table.insert(skip, character)
	local params = worldParams(skip)
	local direction = claimedDirection.Unit
	local origin = shotOrigin(player, head, claimedOrigin, params)
	local range = Config.Weapon.RANGE
	local wall = Workspace:Raycast(origin, direction * range, params)
	local wallDistance = if wall then wall.Distance else range
	local hit = HitboxService.cast(origin, direction, wallDistance, targets, rewind)

	local victim: Model? = nil
	local headshot = false
	local hitPosition = if wall then wall.Position else origin + direction * range
	local hitNormal = if wall then wall.Normal else Vector3.zero

	local humanoid = if hit then aliveHumanoid(hit.character) else nil
	if hit and humanoid and not zoneRule(character, hit.zone) then
		-- Hit a zone that does no damage in this mode: the bullet stops
		-- there, nothing else happens.
		hitPosition = hit.position
		hitNormal = Vector3.zero
	elseif hit and humanoid then
		local damage = damageRule(character, hit.zone, DAMAGE[hit.zone])
		humanoid:TakeDamage(damage)
		local killed = humanoid.Health <= 0
		victim = hit.character
		headshot = hit.zone == "Head"
		hitPosition = hit.position
		hitNormal = Vector3.zero

		if player then
			Remotes.HitConfirm.fire(player, {
				position = hit.position,
				damage = damage,
				zone = hit.zone,
				killed = killed,
			})
		end
		if killed then
			local victimPlayer = Players:GetPlayerFromCharacter(hit.character)
			if victimPlayer then
				local shooterHumanoid = character:FindFirstChildOfClass("Humanoid")
				Remotes.KillCam.fire(victimPlayer, {
					killer = character,
					killerName = if player then player.DisplayName else character.Name,
					headshot = headshot,
					killerHealth = if shooterHumanoid then math.ceil(shooterHumanoid.Health) else 0,
				})
			end
			for _, handler in killHandlers do
				task.spawn(handler, hit.character, character, headshot)
			end
		end
	end

	if player and not victim then
		for _, handler in shotHandlers do
			task.spawn(handler, player, wall)
		end
	end

	Remotes.DeagleShot.fireAll({
		shooter = character,
		origin = origin,
		hitPosition = hitPosition,
		hitNormal = hitNormal,
		victim = victim,
		headshot = headshot,
	})

	if ammo - 1 <= 0 then
		CombatService.reload(character)
	end
end

-- MatchService decides who each shooter may damage.
function CombatService.setTargetRule(rule: TargetRule)
	targetRule = rule
end

-- MatchService decides which hit zones do damage (all, or head only).
function CombatService.setZoneRule(rule: ZoneRule)
	zoneRule = rule
end

-- MatchService decides how much a hit does (quick draw: everything kills).
function CombatService.setDamageRule(rule: DamageRule)
	damageRule = rule
end

-- Called (on a new thread) whenever a shot kills someone.
function CombatService.onKill(handler: KillHandler)
	table.insert(killHandlers, handler)
end

-- Called (on a new thread) for every player shot that hurt nobody.
function CombatService.onPlayerShot(handler: ShotHandler)
	table.insert(shotHandlers, handler)
end

-- The training bot fires from its head. Same checks as players.
function CombatService.botFire(bot: Model, direction: Vector3)
	local head = bot:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		shoot(bot, nil, head.Position, direction, 0)
	end
end

function CombatService.start()
	Remotes.FireDeagle.connect(function(player: Player, request: Types.FireRequest)
		local character = player.Character
		if character then
			shoot(
				character,
				player,
				request.origin,
				request.direction,
				HitboxService.rewindTime(player)
			)
		end
	end)
	Remotes.ReloadDeagle.connect(function(player: Player)
		if player.Character then
			CombatService.reload(player.Character)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastWarning[player] = nil
	end)
end

return CombatService
