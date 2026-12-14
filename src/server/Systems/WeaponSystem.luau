--!strict
-- Gives every player a Deagle and a holster.
--
-- The Deagle is a normal Roblox Tool in the Backpack, so it shows in slot 1
-- of the bottom bar and key 1 equips it (Roblox's own hotbar does this).
-- While it is NOT equipped, a second copy of the gun sits in a leather
-- holster on the character's right hip; equipping hides that copy, so it
-- looks like the gun was drawn from the holster. Everyone sees this because
-- it is done on the server. The draw and idle animation runs on each client
-- (see DeagleController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local DeagleModel = require(script.Parent.Parent.Weapons.DeagleModel)

local WeaponSystem = {}

local WEAPON_ID = "Deagle"
local APPEARANCE_TIMEOUT = 5

local function makeTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = Config.Deagle.TOOL_NAME
	tool.ToolTip = Config.Deagle.TOOL_TIP
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = Config.Deagle.GRIP
	tool:SetAttribute("Weapon", WEAPON_ID)

	local handle = DeagleModel.makeRoot("Handle")
	handle.Parent = tool
	DeagleModel.build(tool, handle)
	return tool
end

local function setVisible(parts: { BasePart }, visible: boolean)
	for _, part in parts do
		part.Transparency = if visible then 0 else 1
	end
end

local function weldTo(part0: BasePart, part1: BasePart, c0: CFrame)
	local weld = Instance.new("Weld")
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = c0
	weld.Parent = part1
end

-- Belt round the hips plus a thigh holster on the right leg. Returns the
-- parts of the holstered gun so they can be hidden while it is drawn.
local function buildHolster(character: Model): { BasePart }?
	local hip = character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")
	local leg = character:FindFirstChild("RightUpperLeg") or character:FindFirstChild("Right Leg")
	if not (hip and hip:IsA("BasePart") and leg and leg:IsA("BasePart")) then
		return nil
	end

	local gear = Instance.new("Model")
	gear.Name = "DeagleHolster"

	-- Belt: hugs the hips (R15 LowerTorso, or the bottom of the R6 torso).
	local beltY = if hip.Name == "Torso" then -hip.Size.Y / 2 + 0.12 else 0
	local belt = Instance.new("Part")
	belt.Name = "Belt"
	belt.Size = Vector3.new(hip.Size.X + 0.08, 0.2, hip.Size.Z + 0.08)
	belt.Color = Palette.BLACK
	belt.Material = Enum.Material.Leather
	belt.CanCollide = false
	belt.CanQuery = false
	belt.CanTouch = false
	belt.Massless = true
	belt.Parent = gear
	weldTo(hip, belt, CFrame.new(0, beltY, 0))

	local buckle = belt:Clone()
	buckle.Name = "Buckle"
	buckle.Size = Vector3.new(0.34, 0.16, 0.04)
	buckle.Color = Palette.RED
	buckle.Material = Enum.Material.Metal
	buckle.Parent = gear
	weldTo(hip, buckle, CFrame.new(0, beltY, -(hip.Size.Z / 2 + 0.06)))

	-- Holster on the outside of the right thigh, muzzle down, grip pointing
	-- back. Rotating gun space -90 degrees about X turns the barrel down.
	local root = DeagleModel.makeRoot("HolsterRoot")
	root.Parent = gear
	local legTop = leg.Size.Y / 2
	weldTo(
		leg,
		root,
		CFrame.new(leg.Size.X / 2 + 0.17, legTop - 0.1, 0.05)
			* CFrame.Angles(math.rad(-90), 0, math.rad(4))
	)

	local strap = belt:Clone()
	strap.Name = "Strap"
	strap.Size = Vector3.new(0.05, 0.45, 0.2)
	strap.Parent = gear
	weldTo(leg, strap, CFrame.new(leg.Size.X / 2 + 0.03, legTop - 0.05, 0.05))

	DeagleModel.buildHolster(gear, root)
	local gun = Instance.new("Model")
	gun.Name = "HolsteredDeagle"
	gun.Parent = gear
	local built = DeagleModel.build(gun, root)

	gear.Parent = character
	return built.parts
end

local function onCharacter(player: Player, character: Model)
	-- Body part sizes change when the avatar finishes loading, so wait for
	-- that before measuring the hips (but never forever).
	local waited = 0
	while not player:HasAppearanceLoaded() and waited < APPEARANCE_TIMEOUT do
		waited += task.wait(0.1)
	end
	if character.Parent == nil or player.Character ~= character then
		return
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local tool = makeTool()
	local holstered = buildHolster(character)

	local function refresh()
		if holstered then
			setVisible(holstered, tool.Parent ~= character)
		end
	end
	tool.AncestryChanged:Connect(refresh)
	tool.Parent = backpack
	refresh()
end

function WeaponSystem.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Log.info("WeaponSystem", "Deagle ready (key 1)")
end

return WeaponSystem
