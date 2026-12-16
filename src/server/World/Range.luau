--!strict
-- The aim range: an open-air shooting range far from the lobby and the
-- arenas (Config.Range.ORIGIN). LANES lanes side by side, each with a
-- booth (where the player stands, looking towards -Z), a wooden counter,
-- tall dividers so lanes do not see into each other much, sand berms and
-- a timber back wall. Targets are made by RangeService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Range = {}

export type Lane = {
	index: number,
	stand: CFrame, -- where the player stands, facing downrange
	centreX: number,
	halfWidth: number, -- usable half width for targets
	folder: Folder, -- targets of this lane go here
}

local SAND = Color3.fromRGB(214, 190, 140)
local WOOD = Color3.fromRGB(150, 104, 62)
local WOOD_DARK = Color3.fromRGB(104, 70, 42)
local GRASS = Color3.fromRGB(110, 170, 80)

function Range.build(parent: Instance): { Lane }
	local c = Config.Range
	local o = c.ORIGIN
	local width = c.LANES * c.LANE_WIDTH
	local folder = Instance.new("Folder")
	folder.Name = "AimRange"
	folder.Parent = parent

	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(o + Vector3.new(x, y, z))
	end

	-- Ground: grass around, sand on the lanes, a concrete booth strip.
	Build.block(
		folder,
		"Grass",
		Vector3.new(width + 60, 2, c.LENGTH + 60),
		at(0, -1, -c.LENGTH / 2),
		GRASS,
		Enum.Material.Grass
	)
	Build.block(
		folder,
		"Sand",
		Vector3.new(width, 0.2, c.LENGTH),
		at(0, 0.1, -c.LENGTH / 2 - 4),
		SAND,
		Enum.Material.Sand
	)
	Build.block(
		folder,
		"Booths",
		Vector3.new(width + 4, 0.4, 12),
		at(0, 0.2, 2),
		Palette.GREY_TILE_B,
		Enum.Material.Concrete
	)
	-- Roof over the booths.
	Build.block(
		folder,
		"Roof",
		Vector3.new(width + 6, 0.8, 14),
		at(0, 12, 2),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		Build.block(
			folder,
			"SideWall",
			Vector3.new(1, 14, c.LENGTH + 16),
			at(side * (width / 2 + 1), 7, -c.LENGTH / 2 + 4),
			WOOD,
			Enum.Material.WoodPlanks
		)
	end
	-- Back of the booths.
	Build.block(
		folder,
		"BoothBack",
		Vector3.new(width + 4, 12, 1),
		at(0, 6, 8.5),
		WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	-- Back wall and berm far downrange.
	Build.block(
		folder,
		"BackWall",
		Vector3.new(width + 4, 22, 2),
		at(0, 11, -c.LENGTH - 8),
		WOOD,
		Enum.Material.WoodPlanks
	)
	Build.block(
		folder,
		"Berm",
		Vector3.new(width, 6, 8),
		at(0, 3, -c.LENGTH - 3),
		SAND,
		Enum.Material.Sand
	)

	local sign = Build.block(folder, "Sign", Vector3.new(30, 4, 0.4), at(0, 15, -2), Palette.BLACK)
	Build.text(
		sign,
		Enum.NormalId.Back,
		"AIM RANGE",
		{ color = Palette.WHITE, heavy = true, tracking = 4 }
	)

	local lanes: { Lane } = {}
	for i = 1, c.LANES do
		local x = (i - (c.LANES + 1) / 2) * c.LANE_WIDTH
		-- Counter in front of the player.
		Build.block(
			folder,
			"Counter",
			Vector3.new(c.LANE_WIDTH - 4, 3.6, 1.6),
			at(x, 1.8, -3),
			WOOD,
			Enum.Material.WoodPlanks
		)
		local number =
			Build.block(folder, "LaneNumber", Vector3.new(3, 2, 0.3), at(x, 10, -4.8), Palette.RED)
		Build.text(number, Enum.NormalId.Back, tostring(i), { color = Palette.WHITE, heavy = true })
		-- Distance posts on the lane.
		for _, distance in { 25, 50, 75 } do
			Build.block(
				folder,
				"Marker",
				Vector3.new(c.LANE_WIDTH - 2, 0.06, 0.6),
				at(x, 0.23, -distance),
				Palette.WHITE
			)
		end
		-- Divider to the right (not after the last lane).
		if i < c.LANES then
			Build.block(
				folder,
				"Divider",
				Vector3.new(0.6, 9, c.LENGTH),
				at(x + c.LANE_WIDTH / 2, 4.5, -c.LENGTH / 2 - 4),
				WOOD_DARK,
				Enum.Material.WoodPlanks
			)
		end
		local lane = Instance.new("Folder")
		lane.Name = `Lane{i}`
		lane.Parent = folder
		local standPos = o + Vector3.new(x, 0.4, 2)
		table.insert(lanes, {
			index = i,
			stand = CFrame.lookAt(standPos, standPos + Vector3.new(0, 0, -1)),
			centreX = o.X + x,
			halfWidth = c.LANE_WIDTH / 2 - 3,
			folder = lane,
		})
	end
	return lanes
end

return Range
