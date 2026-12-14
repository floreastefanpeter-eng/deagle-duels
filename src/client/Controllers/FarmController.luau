--!strict
-- Brings the cartoon farm to life on this player's screen. The server tags
-- models with an "Anim" attribute (see World/Farm.luau); this moves them
-- every frame while you are near the farm:
--   Sway  grass, crops, flowers, tree tops   gentle rocking
--   Spin  windmill rotor                    turns around its axle
--   Peck  chickens                          quick pecks, slow head turns
--   Turn  cow                               looks left and right
--   Hop   pig                               happy little hops
--   Drift clouds                            float slowly across the sky
-- It also brightens the colours while you are on the farm.
--
-- Everything is moved in one Workspace:BulkMoveTo call per frame, which is
-- the cheapest way to move many anchored parts.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local FarmController = {}

local NEAR_DISTANCE = 450 -- studs from the farm centre
local CLOUD_RANGE = 360 -- studs a cloud travels before wrapping round

type Item = {
	kind: string,
	base: CFrame,
	amp: number,
	speed: number,
	phase: number,
	first: number, -- index of this item's first part in the shared lists
	offsets: { CFrame },
}

local items: { Item } = {}
local parts: { BasePart } = {}
local targets: { CFrame } = {}
local known: { [Instance]: boolean } = {}

local function ownerOf(part: BasePart): Instance?
	local node = part.Parent
	while node do
		if node:GetAttribute("Anim") ~= nil then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function register(model: Instance)
	if known[model] or not model:IsA("Model") then
		return
	end
	local kind = model:GetAttribute("Anim")
	local base = model:GetAttribute("AnimBase")
	if typeof(kind) ~= "string" or typeof(base) ~= "CFrame" then
		return
	end
	known[model] = true
	local amp = model:GetAttribute("Amp")
	local speed = model:GetAttribute("Speed")
	local item: Item = {
		kind = kind,
		base = base,
		amp = if typeof(amp) == "number" then amp else 0,
		speed = if typeof(speed) == "number" then speed else 1,
		phase = base.Position.X * 0.37 + base.Position.Z * 0.61,
		first = #parts + 1,
		offsets = {},
	}
	local inverse = base:Inverse()
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and ownerOf(d) == model then
			table.insert(parts, d)
			table.insert(targets, d.CFrame)
			table.insert(item.offsets, inverse * d.CFrame)
		end
	end
	table.insert(items, item)
end

local function pose(item: Item, t: number): CFrame
	local base, amp, w, phase = item.base, item.amp, item.speed, item.phase
	if item.kind == "Sway" then
		return base
			* CFrame.Angles(
				math.rad(amp) * math.sin(t * w + phase),
				0,
				math.rad(amp) * 0.7 * math.sin(t * w * 0.8 + phase * 1.3)
			)
	elseif item.kind == "Spin" then
		return base * CFrame.Angles(0, 0, t * w)
	elseif item.kind == "Peck" then
		local peck = math.max(0, math.sin((t * w + phase) * math.pi)) ^ 8
		local look = math.sin(t * 0.6 + phase) * 0.5
		return base * CFrame.Angles(0, look, 0) * CFrame.Angles(-math.rad(amp) * peck, 0, 0)
	elseif item.kind == "Turn" then
		return base * CFrame.Angles(0, math.rad(amp) * math.sin(t * w + phase), 0)
	elseif item.kind == "Hop" then
		return base * CFrame.new(0, amp * math.abs(math.sin(t * w + phase)), 0)
	elseif item.kind == "Drift" then
		local x = ((t * w * 3 + phase * 40) % CLOUD_RANGE) - CLOUD_RANGE / 2
		return base * CFrame.new(x, 0, 0)
	end
	return base
end

local function makeGrade(): ColorCorrectionEffect
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "FarmGrade"
	grade.Saturation = 0.22
	grade.Contrast = 0.06
	grade.Brightness = 0.02
	grade.Enabled = false
	grade.Parent = Lighting
	return grade
end

function FarmController.start()
	local farmCentre = Config.Maps.Farm.ORIGIN
	local grade = makeGrade()

	task.spawn(function()
		local map = Workspace:WaitForChild("FarmMap", 60)
		if not map then
			return
		end
		for _, d in map:GetDescendants() do
			register(d)
		end
		-- Anything that streams in later.
		map.DescendantAdded:Connect(function(d)
			if d:IsA("Model") then
				task.defer(register, d)
			end
		end)
	end)

	RunService.PreRender:Connect(function()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local near = root ~= nil
			and root:IsA("BasePart")
			and (root.Position - farmCentre).Magnitude < NEAR_DISTANCE
		grade.Enabled = near
		local lobbyGrade = Lighting:FindFirstChild("LobbyGrade")
		if lobbyGrade and lobbyGrade:IsA("ColorCorrectionEffect") then
			lobbyGrade.Enabled = not near
		end
		if not near or #parts == 0 then
			return
		end

		local t = os.clock()
		for _, item in items do
			local cf = pose(item, t)
			local index = item.first
			for _, offset in item.offsets do
				targets[index] = cf * offset
				index += 1
			end
		end
		Workspace:BulkMoveTo(parts, targets, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return FarmController
