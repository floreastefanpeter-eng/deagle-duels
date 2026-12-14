--!strict
-- The training bot: a plain R15 character with a Deagle that strafes around
-- its spawn and shoots at its target when it can see it.
--
-- It cheats in nothing: its shots go through CombatService like a player's
-- (fire rate, ammo, walls, damage by zone). To keep it beatable it reacts
-- slowly (REACTION_TIME), fires slower than the gun allows and misses on
-- purpose (AIM_SPREAD). All its numbers are in Config.Bot.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Janitor = require(ReplicatedStorage.Shared.Util.Janitor)
local CombatService = require(script.Parent.Parent.Services.CombatService)
local HitboxService = require(script.Parent.Parent.Services.HitboxService)
local SpawnService = require(script.Parent.Parent.Services.SpawnService)
local WeaponService = require(script.Parent.Parent.Services.WeaponService)

local Bot = {}

export type Bot = {
	model: Model,
	humanoid: Humanoid,
	-- Who to shoot at (a character), or nil to just stand there.
	target: Model?,
	-- false: in a match but not in a live round (speed rules).
	inMatch: boolean,
	destroy: (self: Bot) -> (),
}

local STUDS_PER_METRE = 3
local template: Model? = nil
local rng = Random.new()

local function getTemplate(): Model
	local existing = template
	if existing then
		return existing
	end
	local description = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(205, 170, 140)
	description.HeadColor = skin
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.TorsoColor = Palette.RED
	description.LeftLegColor = Palette.GREY_DARK
	description.RightLegColor = Palette.GREY_DARK
	local model =
		Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	model.Name = Config.Bot.NAME
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = Config.Bot.NAME
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.BreakJointsOnDeath = false
	template = model
	return model
end

local function part(model: Model, name: string): BasePart?
	local found = model:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function canSee(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, params) == nil
end

-- Spawns a bot at `at` (a spawn CFrame, ground level) inside `parent`.
function Bot.spawn(parent: Instance, at: CFrame): Bot
	local model = getTemplate():Clone()
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = part(model, "HumanoidRootPart") :: BasePart
	local janitor = Janitor.new()
	janitor:add(model)

	model:PivotTo(at + Vector3.new(0, 3.5, 0))
	model.Parent = parent
	root:SetNetworkOwner(nil) -- the server moves it, not a nearby player
	humanoid.AutoRotate = false
	CollectionService:AddTag(model, "Bot") -- clients animate its arms
	HitboxService.track(model)
	WeaponService.makeTool().Parent = model -- parenting a Tool equips it

	local bot: Bot = {
		model = model,
		humanoid = humanoid,
		target = nil,
		inMatch = true,
		destroy = function()
			janitor:cleanup()
		end,
	}
	SpawnService.applyMovement(model, true)
	janitor:add(model:GetAttributeChangedSignal("Frozen"):Connect(function()
		SpawnService.applyMovement(model, bot.inMatch)
	end))

	-- Brain: runs until the bot dies or is destroyed.
	local home = at.Position
	local seenFor = 0
	local lastShot = 0
	local nextMove = 0
	local strafe = STUDS_PER_METRE * Config.Bot.STRAFE_WIDTH
	local alive = true
	janitor:add(function()
		alive = false
	end)
	task.spawn(function()
		while alive and humanoid.Health > 0 and model.Parent do
			local dt = task.wait(Config.Bot.THINK_INTERVAL)
			local target = bot.target
			local head = part(model, "Head")
			local targetHead = target and part(target, "Head")
			local targetHumanoid = target and target:FindFirstChildOfClass("Humanoid")
			if
				not (target and head and targetHead and targetHumanoid)
				or targetHumanoid.Health <= 0
				or model:GetAttribute("Frozen") == true
			then
				seenFor = 0
				continue
			end

			-- Face the target (it turns its whole body, like a player would).
			local look = Vector3.new(targetHead.Position.X, root.Position.Y, targetHead.Position.Z)
			if (look - root.Position).Magnitude > 0.1 then
				root.CFrame = CFrame.lookAt(root.Position, look)
			end

			-- Wander left and right around its spawn spot.
			local now = os.clock()
			if now >= nextMove then
				nextMove = now + rng:NextNumber(1, 2)
				local side = root.CFrame.RightVector * rng:NextNumber(-strafe, strafe)
				local forward = root.CFrame.LookVector * rng:NextNumber(0, strafe * 0.5)
				humanoid:MoveTo(home + side + forward)
			end

			-- Shoot once it has seen you long enough.
			if canSee(head.Position, targetHead.Position, { model, target }) then
				seenFor += dt
			else
				seenFor = 0
			end
			if
				seenFor >= Config.Bot.REACTION_TIME
				and now - lastShot >= Config.Bot.FIRE_INTERVAL
			then
				lastShot = now
				local aimPart = if rng:NextNumber() < Config.Bot.HEAD_AIM_CHANCE
					then targetHead
					else part(target, "UpperTorso") or part(target, "Torso") or targetHead
				local spread = math.rad(Config.Bot.AIM_SPREAD)
				local aim = CFrame.lookAt(head.Position, aimPart.Position)
					* CFrame.Angles(
						rng:NextNumber(-spread, spread),
						rng:NextNumber(-spread, spread),
						0
					)
				CombatService.botFire(model, aim.LookVector)
			end
		end
	end)

	return bot
end

return Bot
