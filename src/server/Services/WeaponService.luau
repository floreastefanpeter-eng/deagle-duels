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
local DeagleModel = require(ReplicatedStorage.Shared.Weapons.DeagleModel)
local Skins = require(ReplicatedStorage.Shared.Skins)
local DataService = require(script.Parent.DataService)

local WeaponService = {}

local WEAPON_ID = "Deagle"
local APPEARANCE_TIMEOUT = 5

-- A fresh Deagle tool (also used for the training bot).
function WeaponService.makeTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = Config.Weapon.TOOL_NAME
	tool.ToolTip = Config.Weapon.TOOL_TIP
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.Grip = Config.Weapon.GRIP
	tool:SetAttribute("Weapon", WEAPON_ID)
	tool:SetAttribute("Ammo", Config.Weapon.MAGAZINE)
	tool:SetAttribute("Reloading", false)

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

local function gearPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Parent = parent
	return part
end

-- Belt round the hips plus a holster on the right hip. Everything is welded
-- to the hips only (never to the leg), so the leg stays free to animate.
-- Returns the parts of the holstered gun so they can be hidden while drawn.
local function buildHolster(character: Model): { BasePart }?
	local hip = character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")
	if not (hip and hip:IsA("BasePart")) then
		return nil
	end

	local gear = Instance.new("Model")
	gear.Name = "DeagleHolster"

	-- Belt: hugs the hips (R15 LowerTorso, or the bottom of the R6 torso).
	local beltY = if hip.Name == "Torso" then -hip.Size.Y / 2 + 0.12 else 0
	local side = hip.Size.X / 2 -- x of the right side of the hips
	local belt = gearPart(
		gear,
		"Belt",
		Vector3.new(hip.Size.X + 0.08, 0.2, hip.Size.Z + 0.08),
		Palette.BLACK,
		Enum.Material.Leather
	)
	weldTo(hip, belt, CFrame.new(0, beltY, 0))

	local buckle =
		gearPart(gear, "Buckle", Vector3.new(0.34, 0.16, 0.04), Palette.RED, Enum.Material.Metal)
	weldTo(hip, buckle, CFrame.new(0, beltY, -(hip.Size.Z / 2 + 0.06)))

	-- Holster hangs from the belt on the right side of the hips, muzzle down
	-- and grip pointing back. Rotating gun space -90 degrees about X turns
	-- the barrel down; a small tilt angles the muzzle slightly forward.
	local root = DeagleModel.makeRoot("HolsterRoot")
	root.Parent = gear
	weldTo(
		hip,
		root,
		CFrame.new(side + Config.Weapon.HOLSTER_OUT, beltY - 0.05, 0.1)
			* CFrame.Angles(math.rad(-90 + Config.Weapon.HOLSTER_TILT), 0, 0)
	)

	local strap =
		gearPart(gear, "Strap", Vector3.new(0.06, 0.4, 0.22), Palette.BLACK, Enum.Material.Leather)
	weldTo(hip, strap, CFrame.new(side + 0.05, beltY - 0.12, 0.05))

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
	local tool = WeaponService.makeTool()
	local holstered = buildHolster(character)

	local function refresh()
		if holstered then
			setVisible(holstered, tool.Parent ~= character)
		end
	end
	tool.AncestryChanged:Connect(refresh)
	tool.Parent = backpack
	refresh()
	WeaponService.applySkin(player)
end

-- Paints the player's gun (in hand or backpack) and holstered copy with
-- their equipped skin. Done on the server, so everyone sees it.
function WeaponService.applySkin(player: Player)
	local data = DataService.get(player)
	local id = if data then data.equippedSkin else "Default"
	for _, container in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		if not container then
			continue
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID then
				Skins.apply(child, id)
			end
		end
	end
	local character = player.Character
	local gear = character and character:FindFirstChild("DeagleHolster")
	local holstered = gear and gear:FindFirstChild("HolsteredDeagle")
	if holstered then
		Skins.apply(holstered, id)
	end
end

function WeaponService.start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	DataService.onLoaded(WeaponService.applySkin)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Log.info("WeaponService", "Deagle ready (key 1)")
end

return WeaponService
