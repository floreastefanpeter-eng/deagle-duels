--!strict
-- The first duel map: a small farm. It is built far away from the lobby in
-- the same place, and duelists are teleported here.
--
-- Scale: 1 metre = 3 studs, so a default Roblox character (about 5.2 studs)
-- is about 1.75 m tall. Everything here uses real-world sizes in metres
-- converted with `m()`: a 2.1 m door, a 2.7 m ceiling, 1.2 m fences, a
-- 12 x 18 m barn, a 2 m tall corn field, and so on.
--
-- Layout, seen from above (map is about 40 x 40 m, inside a fence):
--
--          north (-Z)          Spawn A
--     silo  BARN          yard         HOUSE  garden
--     corn field      tractor  well       wheat field
--          south (+Z)          Spawn B

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Farm = {}

local function m(metres: number): number
	return metres * 3
end

local HALF = m(20) -- fence line, from the centre
local SPAWN_DISTANCE = m(17)

local C = {
	BARN_RED = Color3.fromRGB(142, 36, 32),
	TRIM = Color3.fromRGB(236, 236, 232),
	WOOD = Color3.fromRGB(124, 88, 58),
	WOOD_DARK = Color3.fromRGB(84, 60, 42),
	HAY = Color3.fromRGB(214, 182, 104),
	STONE = Color3.fromRGB(132, 132, 128),
	CONCRETE = Color3.fromRGB(165, 165, 160),
	CORN = Color3.fromRGB(96, 138, 62),
	CORN_TOP = Color3.fromRGB(206, 180, 98),
	WHEAT = Color3.fromRGB(222, 190, 112),
	CABBAGE = Color3.fromRGB(122, 170, 92),
	TRUNK = Color3.fromRGB(92, 70, 52),
	LEAVES_A = Color3.fromRGB(78, 120, 60),
	LEAVES_B = Color3.fromRGB(96, 138, 70),
	SOIL = Color3.fromRGB(98, 74, 54),
	TYRE = Color3.fromRGB(28, 28, 30),
}

local origin = CFrame.new(Config.Farm.ORIGIN)

local function at(x: number, y: number, z: number): CFrame
	return origin * CFrame.new(x, y, z)
end

local function terrainBlock(cf: CFrame, size: Vector3, material: Enum.Material)
	Workspace.Terrain:FillBlock(cf, size, material)
end

local function cylinderUp(
	parent: Instance,
	name: string,
	diameter: number,
	height: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	-- Cylinders run along X, so stand them up.
	local part = Build.block(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		cf * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material
	)
	part.Shape = Enum.PartType.Cylinder
	return part
end

local function ball(
	parent: Instance,
	name: string,
	diameter: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part =
		Build.block(parent, name, Vector3.new(diameter, diameter, diameter), cf, color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

-- Crops: you can walk through them and bullets fly through them.
local function noCollide(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
end

---------------------------------------------------------------- ground

local function buildGround(folder: Folder)
	-- Grass for the whole area (wider than the fence so the horizon is green).
	terrainBlock(at(0, -6, 0), Vector3.new(m(100), 12, m(100)), Enum.Material.Grass)
	-- Bare earth: the farmyard, the paths and the fields.
	terrainBlock(at(0, -1, -m(3)), Vector3.new(m(12), 2, m(10)), Enum.Material.Ground) -- yard
	terrainBlock(at(m(8), -1, -m(4)), Vector3.new(m(6), 2, m(2)), Enum.Material.Ground) -- path to house
	terrainBlock(at(-m(4), -1, -m(9)), Vector3.new(m(4), 2, m(3)), Enum.Material.Ground) -- path to barn
	terrainBlock(at(0, -1, -m(14)), Vector3.new(m(3), 2, m(6)), Enum.Material.Ground) -- path to spawn A
	terrainBlock(at(0, -1, m(11)), Vector3.new(m(3), 2, m(12)), Enum.Material.Ground) -- path to spawn B
	terrainBlock(at(m(10), -1, m(9)), Vector3.new(m(12), 2, m(9)), Enum.Material.Ground) -- wheat field
	terrainBlock(at(-m(10), -1, m(9)), Vector3.new(m(12), 2, m(9)), Enum.Material.Ground) -- corn field
	terrainBlock(at(m(17), -1, -m(2)), Vector3.new(m(5), 2, m(5)), Enum.Material.Ground) -- vegetable garden
	terrainBlock(at(-m(2), -1, -m(6)), Vector3.new(m(3), 2, m(2)), Enum.Material.Mud) -- by the trough
end

---------------------------------------------------------------- fences

local function fenceLine(parent: Instance, from: Vector3, to: Vector3)
	local delta = to - from
	local length = delta.Magnitude
	local direction = delta.Unit
	local posts = math.max(1, math.floor(length / m(2.5)))
	for i = 0, posts do
		local p = from + direction * (length * i / posts)
		Build.block(
			parent,
			"FencePost",
			Vector3.new(0.6, m(1.3), 0.6),
			at(p.X, m(0.65), p.Z),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
	end
	local mid = (from + to) / 2
	for _, h in { m(0.5), m(1.05) } do
		local rail = Build.block(
			parent,
			"FenceRail",
			Vector3.new(0.3, 0.45, length),
			at(mid.X, h, mid.Z),
			C.WOOD,
			Enum.Material.Wood
		)
		rail.CFrame =
			CFrame.lookAt(rail.Position, rail.Position + (origin:VectorToWorldSpace(direction)))
	end
end

local function buildBoundary(folder: Folder)
	local fences = Instance.new("Folder")
	fences.Name = "Fence"
	fences.Parent = folder
	local h = HALF
	fenceLine(fences, Vector3.new(-h, 0, -h), Vector3.new(h, 0, -h))
	fenceLine(fences, Vector3.new(h, 0, -h), Vector3.new(h, 0, h))
	fenceLine(fences, Vector3.new(h, 0, h), Vector3.new(-h, 0, h))
	fenceLine(fences, Vector3.new(-h, 0, h), Vector3.new(-h, 0, -h))

	-- Invisible walls just outside the fence keep duelists on the map.
	for _, spec in
		{
			{ Vector3.new(0, 0, -h - 1), Vector3.new(2 * h + 4, 60, 1) },
			{ Vector3.new(0, 0, h + 1), Vector3.new(2 * h + 4, 60, 1) },
			{ Vector3.new(-h - 1, 0, 0), Vector3.new(1, 60, 2 * h + 4) },
			{ Vector3.new(h + 1, 0, 0), Vector3.new(1, 60, 2 * h + 4) },
		}
	do
		local wall = Build.block(
			fences,
			"Boundary",
			spec[2],
			at(spec[1].X, 30, spec[1].Z),
			Color3.new(1, 1, 1)
		)
		wall.Transparency = 1
		wall.CastShadow = false
		wall.CanQuery = false -- invisible: bullets must not stop on it
	end
end

---------------------------------------------------------------- barn

local function hayBale(parent: Instance, cf: CFrame)
	-- Small square bale: 0.9 x 0.45 x 0.35 m.
	Build.block(
		parent,
		"HayBale",
		Vector3.new(m(0.9), m(0.45), m(0.35) * 1.4),
		cf,
		C.HAY,
		Enum.Material.Grass
	)
end

local function roundBale(parent: Instance, cf: CFrame)
	-- Round bale: 1.5 m across, 1.2 m wide, lying on its side.
	local part = Build.block(
		parent,
		"RoundBale",
		Vector3.new(m(1.2), m(1.5), m(1.5)),
		cf * CFrame.new(0, m(0.75), 0),
		C.HAY,
		Enum.Material.Grass
	)
	part.Shape = Enum.PartType.Cylinder
end

local function buildBarn(folder: Folder)
	local barn = Instance.new("Model")
	barn.Name = "Barn"

	-- 14 m long (X) x 10 m wide (Z), walls 4.5 m, roof ridge at 7 m.
	local length, width, wallH, rise = m(14), m(10), m(4.5), m(2.5)
	local base = at(-m(10), 0, -m(9))
	local thick = 1

	Build.block(
		barn,
		"Foundation",
		Vector3.new(length + 1, 1, width + 1),
		base * CFrame.new(0, -0.3, 0),
		C.CONCRETE,
		Enum.Material.Concrete
	)
	Build.block(
		barn,
		"Floor",
		Vector3.new(length - 1, 0.3, width - 1),
		base * CFrame.new(0, 0.3, 0),
		C.WOOD,
		Enum.Material.WoodPlanks
	)

	local wallStyle: Build.WallStyle =
		{ color = C.BARN_RED, material = Enum.Material.WoodPlanks, trim = C.TRIM }
	local windows: { Build.Opening } = {
		{ at = -m(4.2), width = m(1.2), bottom = m(2), top = m(3.2), glass = true },
		{ at = 0, width = m(1.2), bottom = m(2), top = m(3.2), glass = true },
		{ at = m(4.2), width = m(1.2), bottom = m(2), top = m(3.2), glass = true },
	}
	-- Long walls (along X).
	for _, sideSign in { -1, 1 } do
		Build.wall(
			barn,
			base * CFrame.new(0, 0, sideSign * (width / 2 - thick / 2)),
			length,
			wallH,
			thick,
			windows,
			wallStyle
		)
	end
	-- Gable ends (along Z) with big 4 x 4 m doorways at both ends, open so
	-- players can run straight through.
	local doorway: { Build.Opening } = { { at = 0, width = m(4), bottom = 0, top = m(4) } }
	for _, sideSign in { -1, 1 } do
		local endWall = base
			* CFrame.new(sideSign * (length / 2 - thick / 2), 0, 0)
			* CFrame.Angles(0, math.rad(90), 0)
		Build.wall(barn, endWall, width, wallH, thick, doorway, wallStyle)
		Build.gable(
			barn,
			endWall * CFrame.new(0, wallH, 0),
			width,
			rise,
			thick,
			C.BARN_RED,
			Enum.Material.WoodPlanks
		)
		-- Hay door up in the gable (endWall's +Z points out along world +X).
		Build.block(
			barn,
			"HayDoor",
			Vector3.new(m(1.6), m(1.4), 0.3),
			endWall * CFrame.new(0, wallH + m(0.9), sideSign * 0.6),
			C.TRIM
		)

		-- Two sliding doors pushed open to the sides, with white X bracing.
		for _, doorSide in { -1, 1 } do
			local doorCf = base
				* CFrame.new(sideSign * (length / 2 + 0.35), m(2), doorSide * m(3))
				* CFrame.Angles(0, math.rad(90), 0)
			Build.block(
				barn,
				"SlidingDoor",
				Vector3.new(m(2), m(4), 0.4),
				doorCf,
				C.BARN_RED,
				Enum.Material.WoodPlanks
			)
			local diagonal = math.sqrt(m(2) ^ 2 + m(4) ^ 2)
			local angle = math.atan2(m(2), m(4))
			for _, a in { angle, -angle } do
				Build.block(
					barn,
					"Brace",
					Vector3.new(0.35, diagonal - 0.6, 0.5),
					doorCf * CFrame.Angles(0, 0, a),
					C.TRIM
				)
			end
			Build.block(
				barn,
				"Rail",
				Vector3.new(m(2), 0.35, 0.5),
				doorCf * CFrame.new(0, m(2) - 0.2, 0),
				C.TRIM
			)
			Build.block(
				barn,
				"Rail",
				Vector3.new(m(2), 0.35, 0.5),
				doorCf * CFrame.new(0, -m(2) + 0.2, 0),
				C.TRIM
			)
		end
	end
	-- White corner posts.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.block(
				barn,
				"Corner",
				Vector3.new(1.2, wallH, 1.2),
				base * CFrame.new(sx * length / 2, wallH / 2, sz * width / 2),
				C.TRIM
			)
		end
	end

	Build.roof(
		barn,
		base * CFrame.new(0, wallH, 0),
		length + 2,
		width,
		rise,
		1.5,
		Palette.GRAPHITE,
		Enum.Material.Metal
	)

	-- Inside: horse stalls along the north wall, cross beams, hay.
	local stallDepth = m(3)
	local stallZ = -width / 2 + thick + stallDepth / 2
	for i = 0, 3 do
		local x = -length / 2 + thick + i * m(3.4)
		Build.block(
			barn,
			"StallWall",
			Vector3.new(0.4, m(1.4), stallDepth),
			base * CFrame.new(x, m(0.7), stallZ),
			C.WOOD,
			Enum.Material.WoodPlanks
		)
		if i < 3 then
			-- Stall front: a low gate with a gap to walk in.
			Build.block(
				barn,
				"StallGate",
				Vector3.new(m(1.8), m(1.2), 0.3),
				base * CFrame.new(x + m(1.3), m(0.6), stallZ + stallDepth / 2),
				C.WOOD_DARK,
				Enum.Material.WoodPlanks
			)
			hayBale(barn, base * CFrame.new(x + m(1.6), m(0.23) + 0.3, stallZ - m(0.6)))
		end
	end
	for i = -2, 2 do
		Build.block(
			barn,
			"Beam",
			Vector3.new(0.8, 0.8, width - 1),
			base * CFrame.new(i * m(3), wallH - 0.4, 0),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
	end
	-- A stack of bales on the south side: good cover.
	for row = 0, 2 do
		for col = 0, 3 - row do
			hayBale(
				barn,
				base
					* CFrame.new(
						m(2) + col * m(0.95) + row * m(0.45),
						0.3 + m(0.23) + row * m(0.45),
						width / 2 - thick - m(1)
					)
			)
		end
	end

	barn.Parent = folder

	-- Grain silo beside the barn: 3 m across, 10 m tall.
	local silo = Instance.new("Model")
	silo.Name = "Silo"
	local siloBase = at(-m(16), 0, -m(17))
	cylinderUp(
		silo,
		"SiloBody",
		m(3),
		m(10),
		siloBase * CFrame.new(0, m(5), 0),
		C.CONCRETE,
		Enum.Material.Metal
	)
	cylinderUp(
		silo,
		"SiloBand",
		m(3) + 0.2,
		m(0.4),
		siloBase * CFrame.new(0, m(8.8), 0),
		C.BARN_RED,
		Enum.Material.Metal
	)
	cylinderUp(
		silo,
		"SiloBand",
		m(3) + 0.2,
		m(0.4),
		siloBase * CFrame.new(0, m(2.5), 0),
		C.BARN_RED,
		Enum.Material.Metal
	)
	ball(
		silo,
		"SiloDome",
		m(3),
		siloBase * CFrame.new(0, m(10), 0),
		Palette.GREY_MID,
		Enum.Material.Metal
	)
	silo.Parent = folder
end

---------------------------------------------------------------- house

local function buildHouse(folder: Folder)
	local house = Instance.new("Model")
	house.Name = "House"

	-- 9 m wide (X) x 7 m deep (Z), 2.7 m walls on a 0.4 m stone plinth,
	-- front door facing south (+Z) towards the yard.
	local width, depth, wallH, rise = m(9), m(7), m(2.7), m(2)
	local plinth = m(0.4)
	local base = at(m(11), 0, -m(10))
	local floorCf = base * CFrame.new(0, plinth, 0)
	local thick = 0.8

	Build.block(
		house,
		"Plinth",
		Vector3.new(width + 0.6, plinth, depth + 0.6),
		base * CFrame.new(0, plinth / 2, 0),
		C.STONE,
		Enum.Material.Slate
	)
	Build.block(
		house,
		"Floor",
		Vector3.new(width - 1, 0.2, depth - 1),
		floorCf * CFrame.new(0, 0.1, 0),
		C.WOOD,
		Enum.Material.WoodPlanks
	)

	local style: Build.WallStyle =
		{ color = Palette.WHITE, material = Enum.Material.Plaster, trim = Palette.GREY_DARK }
	local window = function(x: number): Build.Opening
		return { at = x, width = m(1.2), bottom = m(0.9), top = m(2.1), glass = true }
	end
	local door: Build.Opening = { at = -m(2), width = m(1), bottom = 0, top = m(2.1) }

	-- Front (south) wall: door + window. Back wall: two windows.
	Build.wall(
		house,
		floorCf * CFrame.new(0, 0, depth / 2 - thick / 2),
		width,
		wallH,
		thick,
		{ door, window(m(2)) },
		style
	)
	Build.wall(
		house,
		floorCf * CFrame.new(0, 0, -depth / 2 + thick / 2),
		width,
		wallH,
		thick,
		{ window(-m(2.2)), window(m(2.2)) },
		style
	)
	for _, sideSign in { -1, 1 } do
		local sideWall = floorCf
			* CFrame.new(sideSign * (width / 2 - thick / 2), 0, 0)
			* CFrame.Angles(0, math.rad(90), 0)
		Build.wall(house, sideWall, depth, wallH, thick, { window(0) }, style)
		Build.gable(
			house,
			sideWall * CFrame.new(0, wallH, 0),
			depth,
			rise,
			thick,
			Palette.WHITE,
			Enum.Material.Plaster
		)
	end

	-- Roof ridge runs along X; dark clay tiles with a 0.5 m overhang.
	local roofBase = floorCf * CFrame.new(0, wallH, 0)
	Build.roof(
		house,
		roofBase,
		width + m(1),
		depth,
		rise,
		m(0.5),
		Palette.GRAPHITE,
		Enum.Material.ClayRoofTiles
	)
	Build.block(
		house,
		"Chimney",
		Vector3.new(m(0.6), m(2.2), m(0.6)),
		floorCf * CFrame.new(m(2.8), wallH + m(1.6), -m(1.4)),
		Palette.GREY_MID,
		Enum.Material.Brick
	)

	-- Red front door, swung open into the room.
	Build.block(
		house,
		"Door",
		Vector3.new(0.25, m(2.05), m(1)),
		floorCf * CFrame.new(-m(2) - m(0.5) + 0.2, m(1.03), depth / 2 - thick - m(0.5)),
		Palette.RED,
		Enum.Material.WoodPlanks
	)

	-- Porch: 3 m wide deck with two steps down to the ground.
	Build.block(
		house,
		"Porch",
		Vector3.new(m(3), plinth, m(1.5)),
		base * CFrame.new(-m(2), plinth / 2, depth / 2 + m(0.75)),
		C.WOOD,
		Enum.Material.WoodPlanks
	)
	Build.block(
		house,
		"Step",
		Vector3.new(m(1.6), plinth / 2, m(0.4)),
		base * CFrame.new(-m(2), plinth / 4, depth / 2 + m(1.7)),
		C.WOOD,
		Enum.Material.WoodPlanks
	)

	-- Furniture at real sizes: table 0.75 m high, chairs 0.45 m seats, bed.
	local tableCf = floorCf * CFrame.new(m(1.5), 0, m(0.5))
	Build.block(
		house,
		"TableTop",
		Vector3.new(m(1.4), 0.3, m(0.8)),
		tableCf * CFrame.new(0, m(0.75), 0),
		C.WOOD,
		Enum.Material.Wood
	)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.block(
				house,
				"TableLeg",
				Vector3.new(0.3, m(0.75), 0.3),
				tableCf * CFrame.new(sx * m(0.6), m(0.375), sz * m(0.32)),
				C.WOOD_DARK,
				Enum.Material.Wood
			)
		end
		Build.block(
			house,
			"Chair",
			Vector3.new(m(0.45), m(0.45), m(0.45)),
			tableCf * CFrame.new(sx * m(1.1), m(0.225), 0),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
		Build.block(
			house,
			"ChairBack",
			Vector3.new(0.3, m(0.5), m(0.45)),
			tableCf * CFrame.new(sx * m(1.3), m(0.7), 0),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
	end
	local bedCf = floorCf * CFrame.new(-m(3), 0, -m(2))
	Build.block(
		house,
		"BedFrame",
		Vector3.new(m(1.4), m(0.4), m(2)),
		bedCf * CFrame.new(0, m(0.2), 0),
		C.WOOD_DARK,
		Enum.Material.Wood
	)
	Build.block(
		house,
		"Mattress",
		Vector3.new(m(1.3), m(0.2), m(1.9)),
		bedCf * CFrame.new(0, m(0.5), 0),
		Palette.OFF_WHITE,
		Enum.Material.Fabric
	)
	Build.block(
		house,
		"Blanket",
		Vector3.new(m(1.32), m(0.1), m(1.2)),
		bedCf * CFrame.new(0, m(0.62), m(0.35)),
		Palette.RED_DARK,
		Enum.Material.Fabric
	)

	house.Parent = folder

	-- Vegetable garden next to the house: soil ridges with cabbages.
	local garden = Instance.new("Model")
	garden.Name = "Garden"
	local gardenBase = at(m(17), 0, -m(2))
	for row = -2, 2 do
		local z = row * m(0.9)
		Build.block(
			garden,
			"Ridge",
			Vector3.new(m(4), m(0.25), m(0.5)),
			gardenBase * CFrame.new(0, m(0.1), z),
			C.SOIL,
			Enum.Material.Ground
		)
		for i = -2, 2 do
			ball(
				garden,
				"Cabbage",
				m(0.35),
				gardenBase * CFrame.new(i * m(0.7), m(0.35), z),
				C.CABBAGE,
				Enum.Material.Grass
			)
		end
	end
	garden.Parent = folder
end

---------------------------------------------------------------- fields

local function buildFields(folder: Folder)
	local rng = Random.new(7)

	-- Wheat: 11 x 8 m, waist-high (0.9 m). Players and bullets pass through.
	local wheat = Instance.new("Model")
	wheat.Name = "WheatField"
	local wheatBase = at(m(10), 0, m(9))
	for row = 0, 10 do
		local z = -m(3.75) + row * m(0.75)
		local part = Build.block(
			wheat,
			"WheatRow",
			Vector3.new(m(11), m(0.9), m(0.5)),
			wheatBase * CFrame.new(0, m(0.45), z),
			C.WHEAT,
			Enum.Material.Grass
		)
		noCollide(part)
	end
	wheat.Parent = folder

	-- Corn: 11 x 7.5 m, 2 m tall stalks in rows. Hides you, but players and
	-- bullets pass through.
	local corn = Instance.new("Model")
	corn.Name = "CornField"
	local cornBase = at(-m(10), 0, m(9))
	for row = 0, 9 do
		local z = -m(3.4) + row * m(0.75)
		for i = 0, 13 do
			local x = -m(5.2) + i * m(0.8) + rng:NextNumber(-0.4, 0.4)
			local height = m(rng:NextNumber(1.8, 2.3))
			local stalk = Build.block(
				corn,
				"Stalk",
				Vector3.new(0.35, height, 0.35),
				cornBase * CFrame.new(x, height / 2, z),
				C.CORN,
				Enum.Material.Grass
			)
			noCollide(stalk)
			local leaf = Build.block(
				corn,
				"Leaf",
				Vector3.new(m(0.8), 0.1, 0.5),
				cornBase
					* CFrame.new(x, height * 0.6, z)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.rad(-15)),
				C.CORN,
				Enum.Material.Grass
			)
			noCollide(leaf)
			local top = Build.block(
				corn,
				"Tassel",
				Vector3.new(0.5, 0.8, 0.5),
				cornBase * CFrame.new(x, height + 0.3, z),
				C.CORN_TOP,
				Enum.Material.Grass
			)
			noCollide(top)
		end
	end
	corn.Parent = folder
end

---------------------------------------------------------------- yard props

local function buildTractor(parent: Instance, cf: CFrame)
	-- Small farm tractor, about 3.5 m long, 1.8 m wide, 2.6 m to the cab roof.
	local tractor = Instance.new("Model")
	tractor.Name = "Tractor"
	Build.block(
		tractor,
		"Body",
		Vector3.new(m(1), m(0.9), m(2.6)),
		cf * CFrame.new(0, m(1.1), -m(0.4)),
		Palette.RED_DARK,
		Enum.Material.Metal
	)
	Build.block(
		tractor,
		"Hood",
		Vector3.new(m(0.9), m(0.5), m(1.5)),
		cf * CFrame.new(0, m(1.75), -m(1)),
		Palette.RED_DARK,
		Enum.Material.Metal
	)
	Build.block(
		tractor,
		"Grille",
		Vector3.new(m(0.8), m(0.7), 0.2),
		cf * CFrame.new(0, m(1.3), -m(1.72)),
		Palette.GRAPHITE,
		Enum.Material.DiamondPlate
	)
	cylinderUp(
		tractor,
		"Exhaust",
		0.4,
		m(1),
		cf * CFrame.new(m(0.3), m(2.4), -m(1.2)),
		Palette.BLACK,
		Enum.Material.Metal
	)
	-- Rear wheels 1.6 m, front wheels 0.9 m.
	for _, sx in { -1, 1 } do
		local rear = Build.block(
			tractor,
			"RearWheel",
			Vector3.new(m(0.45), m(1.6), m(1.6)),
			cf * CFrame.new(sx * m(0.75), m(0.8), m(0.6)),
			C.TYRE,
			Enum.Material.Rubber
		)
		rear.Shape = Enum.PartType.Cylinder
		local front = Build.block(
			tractor,
			"FrontWheel",
			Vector3.new(m(0.3), m(0.9), m(0.9)),
			cf * CFrame.new(sx * m(0.6), m(0.45), -m(1.4)),
			C.TYRE,
			Enum.Material.Rubber
		)
		front.Shape = Enum.PartType.Cylinder
		Build.block(
			tractor,
			"Fender",
			Vector3.new(m(0.5), 0.3, m(1.4)),
			cf * CFrame.new(sx * m(0.75), m(1.68), m(0.6)),
			Palette.RED_DARK,
			Enum.Material.Metal
		)
	end
	Build.block(
		tractor,
		"Seat",
		Vector3.new(m(0.5), 0.4, m(0.5)),
		cf * CFrame.new(0, m(1.7), m(0.5)),
		Palette.BLACK,
		Enum.Material.Leather
	)
	-- Cab frame: four posts and a roof.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.block(
				tractor,
				"CabPost",
				Vector3.new(0.3, m(1.1), 0.3),
				cf * CFrame.new(sx * m(0.5), m(2.1), m(0.4) + sz * m(0.5)),
				Palette.GRAPHITE,
				Enum.Material.Metal
			)
		end
	end
	Build.block(
		tractor,
		"CabRoof",
		Vector3.new(m(1.2), 0.4, m(1.3)),
		cf * CFrame.new(0, m(2.65), m(0.4)),
		Palette.WHITE,
		Enum.Material.Metal
	)
	tractor.Parent = parent
end

local function buildWell(parent: Instance, cf: CFrame)
	local well = Instance.new("Model")
	well.Name = "Well"
	cylinderUp(
		well,
		"WellRing",
		m(1.4),
		m(0.8),
		cf * CFrame.new(0, m(0.4), 0),
		C.STONE,
		Enum.Material.Cobblestone
	)
	cylinderUp(
		well,
		"Water",
		m(1.1),
		0.2,
		cf * CFrame.new(0, m(0.6), 0),
		Color3.fromRGB(40, 60, 70),
		Enum.Material.Glass
	)
	for _, sx in { -1, 1 } do
		Build.block(
			well,
			"WellPost",
			Vector3.new(0.5, m(2), 0.5),
			cf * CFrame.new(sx * m(0.7), m(1), 0),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
	end
	Build.roof(
		well,
		cf * CFrame.new(0, m(2), 0),
		m(1.4),
		m(1.6),
		m(0.5),
		0.5,
		C.WOOD,
		Enum.Material.WoodPlanks
	)
	well.Parent = parent
end

local function tree(parent: Instance, cf: CFrame, rng: Random)
	local height = m(rng:NextNumber(4, 7))
	local model = Instance.new("Model")
	model.Name = "Tree"
	cylinderUp(
		model,
		"Trunk",
		m(0.45),
		height,
		cf * CFrame.new(0, height / 2, 0),
		C.TRUNK,
		Enum.Material.Wood
	)
	local crown = m(rng:NextNumber(3, 4.5))
	ball(
		model,
		"Leaves",
		crown,
		cf * CFrame.new(0, height + crown * 0.15, 0),
		C.LEAVES_A,
		Enum.Material.Grass
	)
	ball(
		model,
		"Leaves",
		crown * 0.75,
		cf * CFrame.new(crown * 0.3, height - crown * 0.1, crown * 0.2),
		C.LEAVES_B,
		Enum.Material.Grass
	)
	model.Parent = parent
end

local function buildProps(folder: Folder)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = folder

	buildTractor(props, at(m(2.5), 0, m(1)) * CFrame.Angles(0, math.rad(35), 0))
	buildWell(props, at(m(4), 0, -m(9)))

	-- Water trough by the barn door.
	Build.block(
		props,
		"Trough",
		Vector3.new(m(2), m(0.6), m(0.7)),
		at(-m(1.5), m(0.3), -m(6)),
		C.WOOD_DARK,
		Enum.Material.WoodPlanks
	)
	local water = Build.block(
		props,
		"TroughWater",
		Vector3.new(m(1.8), 0.2, m(0.5)),
		at(-m(1.5), m(0.55), -m(6)),
		Color3.fromRGB(60, 90, 100),
		Enum.Material.Glass
	)
	water.Transparency = 0.3

	-- Round bales and crates scattered around: cover between the spawns.
	for _, spot in
		{
			{ -m(3), m(3), 20 },
			{ m(3), m(4), 80 },
			{ -m(6), -m(1), 0 },
			{ m(6), -m(1), 50 },
			{ -m(3), -m(14), 90 },
			{ m(4), -m(15), 10 },
			{ m(4), m(15), 30 },
			{ -m(4), m(15), 75 },
			{ m(17), m(4), 0 },
			{ -m(17.5), m(3), 45 },
		}
	do
		roundBale(props, at(spot[1], 0, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0))
	end
	for _, spot in { { -m(0.5), -m(3) }, { m(0.4), -m(3) }, { -m(0.05), -m(3.9) } } do
		Build.block(
			props,
			"Crate",
			Vector3.new(m(0.8), m(0.8), m(0.8)),
			at(spot[1], m(0.4), spot[2]),
			C.WOOD,
			Enum.Material.WoodPlanks
		)
	end
	Build.block(
		props,
		"Crate",
		Vector3.new(m(0.8), m(0.8), m(0.8)),
		at(-m(0.05), m(1.2), -m(3)) * CFrame.Angles(0, 0.3, 0),
		C.WOOD,
		Enum.Material.WoodPlanks
	)

	-- Trees: a few inside for cover, many outside the fence as a backdrop.
	local rng = Random.new(42)
	for _, spot in
		{
			{ m(18), -m(18) },
			{ -m(18.5), m(0.5) },
			{ m(18), m(17) },
			{ -m(18), m(18) },
		}
	do
		tree(props, at(spot[1], 0, spot[2]), rng)
	end
	for i = 0, 27 do
		local angle = i / 28 * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local radius = HALF + m(rng:NextNumber(4, 12))
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		tree(props, at(x, 0, z), rng)
	end
end

---------------------------------------------------------------- spawns

local function buildSpawns(folder: Folder)
	for i, z in { -SPAWN_DISTANCE, SPAWN_DISTANCE } do
		local position = (at(0, 0, z)).Position
		local facing = CFrame.lookAt(position, (at(0, 0, 0)).Position)
		local marker = Build.carrier(
			folder,
			"DuelSpawn" .. i,
			Vector3.new(4, 0.2, 4),
			facing * CFrame.new(0, 0.1, 0)
		)
		marker:SetAttribute("SpawnIndex", i)

		-- A signpost next to each spawn with a "Back to lobby" prompt.
		local post = Build.block(
			folder,
			"LobbySignPost",
			Vector3.new(0.4, m(1.6), 0.4),
			facing * CFrame.new(m(2), m(0.8), 0),
			C.WOOD_DARK,
			Enum.Material.Wood
		)
		local sign = Build.block(
			folder,
			"LobbySign",
			Vector3.new(m(1.2), m(0.5), 0.2),
			facing * CFrame.new(m(2), m(1.5), 0.3),
			Palette.BLACK
		)
		-- Back face: the side the player standing on the spawn looks at.
		Build.text(sign, Enum.NormalId.Back, "LOBBY", { color = Palette.WHITE, tracking = 1 })
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LeavePrompt"
		prompt.ActionText = "Back to lobby"
		prompt.ObjectText = "Leave duel"
		prompt.HoldDuration = 1
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = post
	end
end

function Farm.build(parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = "FarmMap"
	buildGround(folder)
	buildBoundary(folder)
	buildBarn(folder)
	buildHouse(folder)
	buildFields(folder)
	buildProps(folder)
	buildSpawns(folder)
	folder.Parent = parent
	return folder
end

return Farm
