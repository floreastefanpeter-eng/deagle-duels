--!strict
-- The farm duel map, in a bright cartoon style.
--
-- Size: 25 x 25 m inside the fence. Scale: 1 m = 3 studs, so a Roblox
-- character (about 5.2 studs) is about 1.75 m tall and doors, fences and
-- tables are sized for them. Buildings are cartoon-chunky but still fit a
-- person: doors are 2.2+ m tall.
--
-- Everything is smooth plastic in saturated colours (no realistic
-- textures). Things that move are tagged with an "Anim" attribute and
-- animated on each player's screen by FarmController: the windmill spins,
-- grass, crops, flowers and trees sway, chickens peck, animals look
-- around and clouds drift.
--
-- Layout, seen from above (north is -Z, at the top):
--
--   pine        Spawn A          windmill
--   BARN (red)    path     HOUSE (pink roof)
--   apple tree  pig   well  yard  tractor  cow   apple tree
--   coop+hens                                   shed
--   [ veg garden ]   path   [ veg garden ]
--   sign   bales   Spawn B   mailbox

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Build = require(script.Parent.Build)

local Farm = {}

local M = 3 -- studs per metre
local HALF = 12.5 -- fence line, metres from the centre
local SPAWN_Z = 10.5

local C = {
	GRASS = Color3.fromRGB(104, 196, 58),
	GRASS_LAWN = Color3.fromRGB(122, 210, 66),
	HILL_A = Color3.fromRGB(140, 214, 84),
	HILL_B = Color3.fromRGB(96, 180, 64),
	TUFT_A = Color3.fromRGB(78, 178, 44),
	TUFT_B = Color3.fromRGB(112, 206, 60),
	DIRT = Color3.fromRGB(226, 184, 124),
	PEBBLE = Color3.fromRGB(150, 150, 160),
	SOIL = Color3.fromRGB(122, 78, 48),
	SOIL_RIM = Color3.fromRGB(168, 112, 66),
	BARN_RED = Color3.fromRGB(222, 42, 42),
	WHITE = Color3.fromRGB(250, 250, 250),
	ROOF_BLUE = Color3.fromRGB(46, 104, 226),
	NAVY = Color3.fromRGB(34, 40, 72),
	FENCE = Color3.fromRGB(236, 128, 38),
	FENCE_CAP = Color3.fromRGB(252, 176, 86),
	CREAM = Color3.fromRGB(255, 228, 176),
	PLINTH = Color3.fromRGB(214, 172, 128),
	ROOF_PINK = Color3.fromRGB(242, 112, 152),
	DOOR_PINK = Color3.fromRGB(236, 72, 142),
	GLASS = Color3.fromRGB(150, 214, 255),
	WOOD = Color3.fromRGB(196, 124, 70),
	WOOD_LIGHT = Color3.fromRGB(236, 206, 156),
	TRUNK = Color3.fromRGB(146, 88, 50),
	LEAF_A = Color3.fromRGB(92, 196, 60),
	LEAF_B = Color3.fromRGB(128, 218, 72),
	PINE = Color3.fromRGB(58, 168, 84),
	APPLE = Color3.fromRGB(232, 32, 40),
	HAY = Color3.fromRGB(250, 208, 76),
	HAY_END = Color3.fromRGB(255, 232, 140),
	YELLOW = Color3.fromRGB(255, 206, 36),
	BLUE = Color3.fromRGB(42, 112, 232),
	GREEN_ROOF = Color3.fromRGB(64, 170, 92),
	ORANGE = Color3.fromRGB(255, 140, 26),
	STONE = Color3.fromRGB(170, 170, 182),
	WATER = Color3.fromRGB(80, 184, 246),
	BRICK = Color3.fromRGB(206, 70, 52),
	BLACK = Color3.fromRGB(30, 30, 34),
	PINK = Color3.fromRGB(255, 160, 186),
	CARROT = Color3.fromRGB(255, 128, 24),
	CABBAGE = Color3.fromRGB(176, 234, 120),
	CABBAGE_OUT = Color3.fromRGB(110, 196, 80),
	CORN = Color3.fromRGB(255, 216, 40),
	TOMATO = Color3.fromRGB(242, 48, 40),
	PUMPKIN = Color3.fromRGB(255, 136, 0),
	EGGPLANT = Color3.fromRGB(140, 60, 196),
	RADISH = Color3.fromRGB(244, 48, 132),
	SUN_PETAL = Color3.fromRGB(255, 210, 0),
	SUN_CENTRE = Color3.fromRGB(112, 62, 22),
	FLOWERS = {
		Color3.fromRGB(255, 92, 140),
		Color3.fromRGB(255, 214, 40),
		Color3.fromRGB(170, 110, 255),
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(255, 120, 40),
	},
}

---------------------------------------------------------------- helpers
-- All positions and sizes below are in METRES; these helpers convert.

local origin = CFrame.new(Config.Maps.Farm.ORIGIN)

local function at(x: number, y: number, z: number): CFrame
	return origin * CFrame.new(x * M, y * M, z * M)
end

local function off(cf: CFrame, x: number, y: number, z: number): CFrame
	return cf * CFrame.new(x * M, y * M, z * M)
end

local function rad(a: number): number
	return math.rad(a)
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size * M
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function ball(parent: Instance, name: string, d: number, cf: CFrame, color: Color3): Part
	local p = part(parent, name, Vector3.new(d, d, d), cf, color)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Cylinder along the frame's X axis.
local function cylX(
	parent: Instance,
	name: string,
	length: number,
	d: number,
	cf: CFrame,
	color: Color3
): Part
	local p = part(parent, name, Vector3.new(length, d, d), cf, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Upright cylinder (or a flat disc when height is small).
local function cylUp(
	parent: Instance,
	name: string,
	height: number,
	d: number,
	cf: CFrame,
	color: Color3
): Part
	return cylX(parent, name, height, d, cf * CFrame.Angles(0, 0, rad(90)), color)
end

-- Right-angled triangle in a wall: `cf` is its centre, the wall runs along
-- cf's X axis, and the tall side is at the +X end (or -X if tallAtMinus).
local function triangle(
	parent: Instance,
	width: number,
	height: number,
	thick: number,
	cf: CFrame,
	color: Color3,
	tallAtMinus: boolean
)
	local w = Instance.new("WedgePart")
	w.Name = "Gable"
	w.Anchored = true
	w.Size = Vector3.new(thick, height, width) * M
	w.CFrame = cf * CFrame.Angles(0, rad(if tallAtMinus then -90 else 90), 0)
	w.Color = color
	w.Material = Enum.Material.SmoothPlastic
	w.Parent = parent
end

-- A flat slab between two points of a profile drawn in frame's X/Y plane,
-- stretched `length` along frame's Z. Walk the profile left to right over
-- the top so the slab's thickness grows outwards.
local function slab(
	parent: Instance,
	name: string,
	frame: CFrame,
	a: Vector2,
	b: Vector2,
	length: number,
	thick: number,
	color: Color3
): Part
	local d = b - a
	local centre = (a + b) / 2
	local cf = off(frame, centre.X, centre.Y, 0)
		* CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
		* CFrame.new(0, thick * M / 2, 0)
	return part(parent, name, Vector3.new(d.Magnitude, thick, length), cf, color)
end

local function decor(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

local function decorAll(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			decor(d)
		end
	end
end

local function newModel(parent: Instance, name: string): Model
	local mdl = Instance.new("Model")
	mdl.Name = name
	mdl.Parent = parent
	return mdl
end

-- Tags a model for FarmController. base = the point it sways/spins around.
local function animate(mdl: Model, kind: string, base: CFrame, amp: number, speed: number)
	mdl:SetAttribute("Anim", kind)
	mdl:SetAttribute("AnimBase", base)
	mdl:SetAttribute("Amp", amp)
	mdl:SetAttribute("Speed", speed)
end

-- Places where random grass and flowers must not grow (x0, z0, x1, z1).
local keepOut: { { number } } = {}
local function reserve(x0: number, z0: number, x1: number, z1: number)
	table.insert(
		keepOut,
		{ math.min(x0, x1), math.min(z0, z1), math.max(x0, x1), math.max(z0, z1) }
	)
end
local function isFree(x: number, z: number): boolean
	for _, r in keepOut do
		if x > r[1] and x < r[3] and z > r[2] and z < r[4] then
			return false
		end
	end
	return true
end

---------------------------------------------------------------- ground

local function buildGround(map: Model)
	local ground = newModel(map, "Ground")
	part(ground, "Grass", Vector3.new(130, 1, 130), at(0, -0.5, 0), C.GRASS)
	part(ground, "Lawn", Vector3.new(25, 0.1, 25), at(0, -0.03, 0), C.GRASS_LAWN)

	-- Soft rolling hills all around, like a toy world.
	local rng = Random.new(3)
	for i = 0, 13 do
		local angle = i / 14 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local r = rng:NextNumber(48, 62)
		local d = rng:NextNumber(26, 44)
		local hill = ball(
			ground,
			"Hill",
			d,
			at(math.cos(angle) * r, -d * 0.32, math.sin(angle) * r),
			if i % 2 == 0 then C.HILL_A else C.HILL_B
		)
		hill.CastShadow = false
	end

	-- Dirt paths: spawn to spawn, plus branches to the barn and the house.
	local paths = newModel(map, "Paths")
	part(paths, "Path", Vector3.new(2, 0.1, 23), at(0, 0, 0), C.DIRT)
	part(paths, "Path", Vector3.new(6, 0.1, 1.6), at(-3.5, 0, -2.7), C.DIRT)
	part(paths, "Path", Vector3.new(5.4, 0.1, 1.4), at(3, 0, -3.4), C.DIRT)
	part(paths, "Path", Vector3.new(1.4, 0.1, 1.6), at(5.2, 0, -4.4), C.DIRT)
	cylUp(paths, "Yard", 0.1, 5.5, at(0, 0, 0.3), C.DIRT)
	for _, p in paths:GetChildren() do
		(p :: BasePart).CastShadow = false
	end
	reserve(-1.3, -12.5, 1.3, 12.5)
	reserve(-6.5, -3.6, 0, -1.8)
	reserve(0, -5.2, 6, -2.6)
	reserve(-2.9, -2.5, 2.9, 3.1)

	local pebbleRng = Random.new(11)
	for _ = 1, 18 do
		local x = pebbleRng:NextNumber(-0.8, 0.8)
		local z = pebbleRng:NextNumber(-11, 11)
		local pebble =
			ball(paths, "Pebble", pebbleRng:NextNumber(0.12, 0.22), at(x, -0.02, z), C.PEBBLE)
		decor(pebble)
	end
end

---------------------------------------------------------------- fences

local function fence(
	parent: Instance,
	from: Vector2,
	to: Vector2,
	height: number,
	gaps: { number }?
)
	-- gaps: distances along the fence (metres) where a 1.4 m opening goes.
	local delta = to - from
	local length = delta.Magnitude
	local dir = delta.Unit
	local spacing = 2.2
	local count = math.max(1, math.floor(length / spacing + 0.5))
	local function inGap(s: number): boolean
		for _, g in gaps or {} do
			if math.abs(s - g) < 0.75 then
				return true
			end
		end
		return false
	end
	for i = 0, count do
		local s = length * i / count
		if not inGap(s) then
			local p = from + dir * s
			part(parent, "Post", Vector3.new(0.3, height, 0.3), at(p.X, height / 2, p.Y), C.FENCE)
			part(
				parent,
				"PostCap",
				Vector3.new(0.38, 0.12, 0.38),
				at(p.X, height + 0.04, p.Y),
				C.FENCE_CAP
			)
		end
	end
	-- Rails, split around the gaps.
	local cuts = { 0 }
	for _, g in gaps or {} do
		table.insert(cuts, g - 0.7)
		table.insert(cuts, g + 0.7)
	end
	table.insert(cuts, length)
	table.sort(cuts)
	for i = 1, #cuts - 1, 2 do
		local s0, s1 = cuts[i], cuts[i + 1]
		if s1 - s0 > 0.1 then
			local a = from + dir * s0
			local b = from + dir * s1
			local mid = (a + b) / 2
			for _, h in { height * 0.38, height * 0.78 } do
				local rail =
					part(parent, "Rail", Vector3.new(0.12, 0.2, s1 - s0), CFrame.identity, C.FENCE)
				local centre = at(mid.X, h, mid.Y).Position
				rail.CFrame = CFrame.lookAt(centre, centre + Vector3.new(dir.X, 0, dir.Y))
			end
		end
	end
end

local function buildBoundary(map: Model)
	local f = newModel(map, "Fence")
	local h = HALF
	fence(f, Vector2.new(-h, -h), Vector2.new(h, -h), 1.1)
	fence(f, Vector2.new(h, -h), Vector2.new(h, h), 1.1)
	fence(f, Vector2.new(h, h), Vector2.new(-h, h), 1.1)
	fence(f, Vector2.new(-h, h), Vector2.new(-h, -h), 1.1)

	-- Invisible walls keep duelists in (bullets pass through them).
	for _, s in
		{
			{ 0, -h - 0.3, 2 * h + 1, 0.2 },
			{ 0, h + 0.3, 2 * h + 1, 0.2 },
			{ -h - 0.3, 0, 0.2, 2 * h + 1 },
			{ h + 0.3, 0, 0.2, 2 * h + 1 },
		}
	do
		local wall = part(f, "Boundary", Vector3.new(s[3], 20, s[4]), at(s[1], 10, s[2]), C.WHITE)
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
	end
end

---------------------------------------------------------------- barn

local function sunflower(parent: Instance, cf: CFrame, height: number)
	local flower = newModel(parent, "Sunflower")
	part(flower, "Stem", Vector3.new(0.07, height, 0.07), off(cf, 0, height / 2, 0), C.LEAF_A)
	for _, side in { -1, 1 } do
		part(
			flower,
			"Leaf",
			Vector3.new(0.3, 0.04, 0.14),
			off(cf, side * 0.15, height * 0.5, 0) * CFrame.Angles(0, 0, rad(side * 25)),
			C.LEAF_A
		)
	end
	local head = off(cf, 0, height, 0)
	cylX(flower, "Petals", 0.06, height * 0.42, head * CFrame.Angles(0, rad(90), 0), C.SUN_PETAL)
	cylX(
		flower,
		"Centre",
		0.08,
		height * 0.2,
		off(head, 0, 0, 0.02) * CFrame.Angles(0, rad(90), 0),
		C.SUN_CENTRE
	)
	decorAll(flower)
	animate(flower, "Sway", cf, 5, 1.6)
end

local function hayBale(parent: Instance, cf: CFrame)
	-- Round bale lying on its side: 1.2 m across, 1 m wide.
	local bale = newModel(parent, "RoundBale")
	local centre = off(cf, 0, 0.6, 0)
	cylX(bale, "Bale", 1, 1.2, centre, C.HAY)
	for _, side in { -1, 1 } do
		cylX(bale, "BaleEnd", 0.04, 0.9, off(centre, side * 0.5, 0, 0), C.HAY_END)
	end
end

local function squareBale(parent: Instance, cf: CFrame)
	part(parent, "HayBale", Vector3.new(1, 0.5, 0.6), off(cf, 0, 0.25, 0), C.HAY)
	part(parent, "Twine", Vector3.new(1.02, 0.52, 0.05), off(cf, 0, 0.25, 0), C.SOIL_RIM)
end

local function buildBarn(map: Model)
	local barn = newModel(map, "Barn")
	local W, D, wallH = 7, 6, 3.2
	local b = at(-6.5, 0, -6.5) -- front (doors) faces +Z, towards the yard
	reserve(-10.4, -10, -2.6, -3.1)

	part(barn, "Foundation", Vector3.new(W + 0.3, 0.2, D + 0.3), off(b, 0, 0.1, 0), C.WHITE)
	part(barn, "Floor", Vector3.new(W - 0.3, 0.05, D - 0.3), off(b, 0, 0.22, 0), C.WOOD_LIGHT)

	local style: Build.WallStyle =
		{ color = C.BARN_RED, material = Enum.Material.SmoothPlastic, trim = C.WHITE }
	local thick = 0.2
	local y0 = 0.2
	-- Front wall with a big doorway, back wall with a window, side windows.
	Build.wall(barn, off(b, 0, y0, D / 2 - thick / 2), W * M, wallH * M, thick * M, {
		{ at = 0, width = 2.6 * M, bottom = 0, top = 2.7 * M },
	}, style)
	Build.wall(
		barn,
		off(b, 0, y0, -D / 2 + thick / 2) * CFrame.Angles(0, rad(180), 0),
		W * M,
		wallH * M,
		thick * M,
		{
			{ at = 0, width = 1.2 * M, bottom = 1.5 * M, top = 2.5 * M, glass = true },
		},
		style
	)
	for _, s in { -1, 1 } do
		Build.wall(
			barn,
			off(b, s * (W / 2 - thick / 2), y0, 0) * CFrame.Angles(0, rad(90), 0),
			D * M,
			wallH * M,
			thick * M,
			{
				{ at = 0, width = 1.2 * M, bottom = 1.5 * M, top = 2.5 * M, glass = true },
			},
			style
		)
	end

	-- Gambrel (barn-shaped) ends: profile from the wall top up to the ridge.
	local top = y0 + wallH -- 3.4
	local knee = Vector2.new(2.75, top + 1.45)
	local ridge = top + 2.45
	for _, s in { 1, -1 } do
		local face = off(b, 0, 0, s * (D / 2 - thick / 2))
			* CFrame.Angles(0, if s > 0 then 0 else rad(180), 0)
		part(
			barn,
			"GableMid",
			Vector3.new(knee.X * 2, knee.Y - top, thick),
			off(face, 0, (top + knee.Y) / 2, 0),
			C.BARN_RED
		)
		triangle(
			barn,
			W / 2 - knee.X,
			knee.Y - top,
			thick,
			off(face, -(W / 2 + knee.X) / 2, (top + knee.Y) / 2, 0),
			C.BARN_RED,
			false
		)
		triangle(
			barn,
			W / 2 - knee.X,
			knee.Y - top,
			thick,
			off(face, (W / 2 + knee.X) / 2, (top + knee.Y) / 2, 0),
			C.BARN_RED,
			true
		)
		triangle(
			barn,
			knee.X,
			ridge - knee.Y,
			thick,
			off(face, -knee.X / 2, (knee.Y + ridge) / 2, 0),
			C.BARN_RED,
			false
		)
		triangle(
			barn,
			knee.X,
			ridge - knee.Y,
			thick,
			off(face, knee.X / 2, (knee.Y + ridge) / 2, 0),
			C.BARN_RED,
			true
		)
		-- Hay-loft window: white frame, dark inside.
		part(barn, "LoftFrame", Vector3.new(1.2, 1.1, 0.1), off(face, 0, top + 1.2, 0.12), C.WHITE)
		part(barn, "LoftHole", Vector3.new(0.8, 0.7, 0.1), off(face, 0, top + 1.2, 0.16), C.NAVY)
		-- White band across the face at the wall top.
		part(barn, "Band", Vector3.new(W + 0.1, 0.25, 0.1), off(face, 0, top, 0.12), C.WHITE)
	end

	-- Blue roof following the gambrel profile, with white trim on the ends.
	local profile = {
		Vector2.new(-W / 2 - 0.3, top - 0.25),
		Vector2.new(-knee.X, knee.Y),
		Vector2.new(0, ridge),
		Vector2.new(knee.X, knee.Y),
		Vector2.new(W / 2 + 0.3, top - 0.25),
	}
	for i = 1, #profile - 1 do
		slab(barn, "Roof", b, profile[i], profile[i + 1], D + 0.6, 0.25, C.ROOF_BLUE)
		for _, s in { -1, 1 } do
			slab(
				barn,
				"RoofTrim",
				off(b, 0, 0, s * (D / 2 + 0.32)),
				profile[i],
				profile[i + 1],
				0.12,
				0.3,
				C.WHITE
			)
		end
	end

	-- White corner posts.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(
				barn,
				"Corner",
				Vector3.new(0.25, wallH, 0.25),
				off(b, sx * W / 2, y0 + wallH / 2, sz * D / 2),
				C.WHITE
			)
		end
	end

	-- Big doors swung open to the sides, red with white X bracing.
	for _, s in { -1, 1 } do
		local leaf = off(b, s * 1.42, 0.2 + 1.35, D / 2 + 0.65)
		part(barn, "Door", Vector3.new(0.12, 2.7, 1.3), leaf, C.BARN_RED)
		local diag = math.sqrt(1.3 ^ 2 + 2.7 ^ 2) - 0.25
		local angle = math.atan2(1.3, 2.7)
		for _, a in { angle, -angle } do
			part(
				barn,
				"Brace",
				Vector3.new(0.16, diag, 0.14),
				leaf * CFrame.Angles(a, 0, 0),
				C.WHITE
			)
		end
		for _, y in { -1.28, 1.28 } do
			part(barn, "DoorFrame", Vector3.new(0.16, 0.14, 1.3), off(leaf, 0, y, 0), C.WHITE)
		end
		for _, z in { -0.6, 0.6 } do
			part(barn, "DoorFrame", Vector3.new(0.16, 2.7, 0.12), off(leaf, 0, 0, z), C.WHITE)
		end
	end

	-- Sunflower planters either side of the doors.
	for _, s in { -1, 1 } do
		local box = off(b, s * 2.6, 0, D / 2 + 0.45)
		part(barn, "Planter", Vector3.new(1.1, 0.45, 0.45), off(box, 0, 0.225, 0), C.WOOD)
		for i = -1, 1 do
			sunflower(barn, off(box, i * 0.33, 0.45, 0), 0.7)
		end
	end

	-- Inside: hay to hide behind.
	for i = 0, 2 do
		squareBale(barn, off(b, -2.2 + i * 1.05, 0.2, -2.2))
	end
	for i = 0, 1 do
		squareBale(barn, off(b, -1.7 + i * 1.05, 0.7, -2.2))
	end
	hayBale(barn, off(b, 2, 0.2, -1.5) * CFrame.Angles(0, rad(70), 0))
	squareBale(barn, off(b, 2.2, 0.2, 1.2) * CFrame.Angles(0, rad(90), 0))
end

---------------------------------------------------------------- house

local function buildHouse(map: Model)
	local house = newModel(map, "House")
	local W, D, wallH, rise = 6, 4.6, 2.8, 1.7
	local plinth = 0.3
	local b = at(6.5, 0, -7.2) -- front door faces +Z
	reserve(3.2, -9.8, 9.8, -4.3)

	part(house, "Plinth", Vector3.new(W + 0.3, plinth, D + 0.3), off(b, 0, plinth / 2, 0), C.PLINTH)
	part(
		house,
		"Floor",
		Vector3.new(W - 0.3, 0.04, D - 0.3),
		off(b, 0, plinth + 0.02, 0),
		C.WOOD_LIGHT
	)

	local style: Build.WallStyle =
		{ color = C.CREAM, material = Enum.Material.SmoothPlastic, trim = C.WHITE }
	local thick = 0.2
	local function window(x: number): Build.Opening
		return { at = x * M, width = 1.1 * M, bottom = 0.9 * M, top = 2 * M, glass = true }
	end
	local floor = off(b, 0, plinth, 0)
	Build.wall(house, off(floor, 0, 0, D / 2 - thick / 2), W * M, wallH * M, thick * M, {
		{ at = -1.3 * M, width = 1.1 * M, bottom = 0, top = 2.2 * M },
		window(1.4),
	}, style)
	Build.wall(
		house,
		off(floor, 0, 0, -D / 2 + thick / 2) * CFrame.Angles(0, rad(180), 0),
		W * M,
		wallH * M,
		thick * M,
		{
			window(-1.5),
			window(1.5),
		},
		style
	)
	for _, s in { -1, 1 } do
		local side = off(floor, s * (W / 2 - thick / 2), 0, 0) * CFrame.Angles(0, rad(90), 0)
		Build.wall(house, side, D * M, wallH * M, thick * M, { window(0) }, style)
		triangle(house, D / 2, rise, thick, off(side, -D / 4, wallH + rise / 2, 0), C.CREAM, false)
		triangle(house, D / 2, rise, thick, off(side, D / 4, wallH + rise / 2, 0), C.CREAM, true)
	end

	-- Pink roof, ridge along X. Profile drawn across the depth (Z).
	local roofFrame = floor * CFrame.Angles(0, rad(90), 0)
	local eave = wallH - 0.2
	local roofProfile = {
		Vector2.new(-D / 2 - 0.4, eave),
		Vector2.new(0, wallH + rise),
		Vector2.new(D / 2 + 0.4, eave),
	}
	for i = 1, 2 do
		slab(
			house,
			"Roof",
			roofFrame,
			roofProfile[i],
			roofProfile[i + 1],
			W + 0.6,
			0.22,
			C.ROOF_PINK
		)
		for _, s in { -1, 1 } do
			slab(
				house,
				"RoofTrim",
				off(roofFrame, 0, 0, s * (W / 2 + 0.31)),
				roofProfile[i],
				roofProfile[i + 1],
				0.1,
				0.26,
				C.WHITE
			)
		end
	end
	part(
		house,
		"Ridge",
		Vector3.new(W + 0.7, 0.18, 0.25),
		off(floor, 0, wallH + rise + 0.15, 0),
		C.WHITE
	)
	part(
		house,
		"Chimney",
		Vector3.new(0.5, 1.3, 0.5),
		off(floor, 1.9, wallH + rise - 0.1, -0.9),
		C.BRICK
	)
	part(
		house,
		"ChimneyCap",
		Vector3.new(0.6, 0.12, 0.6),
		off(floor, 1.9, wallH + rise + 0.56, -0.9),
		C.WHITE
	)

	-- Two little dormer windows on the front slope.
	for _, x in { -1.4, 1.4 } do
		local z = 1.05
		local y = wallH + rise * (1 - z / (D / 2 + 0.4)) + 0.15
		local dormer = off(floor, x, y, z)
		part(house, "Dormer", Vector3.new(0.8, 0.7, 0.7), dormer, C.WHITE)
		part(
			house,
			"DormerGlass",
			Vector3.new(0.45, 0.4, 0.05),
			off(dormer, 0, -0.02, 0.36),
			C.NAVY
		)
		part(
			house,
			"DormerRoof",
			Vector3.new(0.95, 0.14, 0.85),
			off(dormer, 0, 0.4, 0),
			C.ROOF_PINK
		)
	end

	-- Pink front door swung open, steps, flower box.
	part(
		house,
		"Door",
		Vector3.new(0.1, 2.15, 1.05),
		off(floor, -1.85 + 0.05, 1.08, D / 2 - 0.75),
		C.DOOR_PINK
	)
	part(house, "Step", Vector3.new(1.6, 0.15, 0.6), off(b, -1.3, 0.075, D / 2 + 0.4), C.PLINTH)
	part(
		house,
		"FlowerBox",
		Vector3.new(1.2, 0.2, 0.25),
		off(floor, 1.4, 0.8, D / 2 + 0.12),
		C.WOOD
	)
	for i = 0, 4 do
		local bloom = ball(
			house,
			"Bloom",
			0.16,
			off(floor, 1.0 + i * 0.2, 0.96, D / 2 + 0.12),
			C.FLOWERS[i % #C.FLOWERS + 1]
		)
		decor(bloom)
	end

	-- Inside: table, stools, bed, rug.
	cylUp(house, "Rug", 0.03, 1.8, off(floor, 0.8, 0.02, 0.2), C.APPLE)
	part(house, "Table", Vector3.new(1, 0.1, 0.7), off(floor, 0.8, 0.75, 0.2), C.WOOD)
	cylUp(house, "TableLeg", 0.7, 0.18, off(floor, 0.8, 0.35, 0.2), C.WOOD)
	for _, s in { -1, 1 } do
		cylUp(house, "Stool", 0.45, 0.4, off(floor, 0.8 + s * 0.8, 0.22, 0.2), C.BLUE)
	end
	part(house, "Bed", Vector3.new(1.1, 0.45, 2), off(floor, -2.1, 0.22, -1), C.WOOD)
	part(house, "Blanket", Vector3.new(1.12, 0.12, 1.3), off(floor, -2.1, 0.5, -0.7), C.PINK)
	part(house, "Pillow", Vector3.new(0.8, 0.15, 0.4), off(floor, -2.1, 0.52, -1.75), C.WHITE)
end

---------------------------------------------------------------- windmill

local function buildWindmill(map: Model)
	local mill = newModel(map, "Windmill")
	local x, z = 11, -11
	local height = 6
	reserve(x - 1, z - 1, x + 1, z + 1)

	local function beam(a: Vector3, bPos: Vector3, thick: number)
		local length = (bPos - a).Magnitude
		local p =
			part(mill, "Beam", Vector3.new(thick, thick, length), CFrame.identity, C.WOOD_LIGHT)
		local wa, wb = at(a.X, a.Y, a.Z).Position, at(bPos.X, bPos.Y, bPos.Z).Position
		p.CFrame = CFrame.lookAt((wa + wb) / 2, wb)
	end
	local function corner(level: number, sx: number, sz: number): Vector3
		local half = 0.8 - 0.6 * level / height
		return Vector3.new(x + sx * half, level, z + sz * half)
	end
	local corners = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }
	for _, c in corners do
		beam(corner(0, c[1], c[2]), corner(height, c[1], c[2]), 0.16)
	end
	for _, level in { 1.6, 3.4, 5 } do
		for i = 1, 4 do
			local a, bb = corners[i], corners[i % 4 + 1]
			beam(corner(level, a[1], a[2]), corner(level, bb[1], bb[2]), 0.1)
		end
	end
	part(mill, "Platform", Vector3.new(0.6, 0.1, 0.6), at(x, height, z), C.WOOD)

	-- Rotor faces the middle of the farm and spins (FarmController).
	local hubPos = at(x, height + 0.35, z).Position
	local hubFrame = CFrame.lookAt(hubPos, at(0, height + 0.35, 0).Position)
	part(
		mill,
		"Housing",
		Vector3.new(0.4, 0.4, 0.8),
		hubFrame * CFrame.new(0, 0, 0.3 * M),
		C.BARN_RED
	)
	part(
		mill,
		"TailArm",
		Vector3.new(0.06, 0.06, 1.2),
		hubFrame * CFrame.new(0, 0, 1.1 * M),
		C.WOOD_LIGHT
	)
	part(
		mill,
		"TailVane",
		Vector3.new(0.04, 0.7, 0.8),
		hubFrame * CFrame.new(0, 0, 1.8 * M),
		C.WHITE
	)

	local rotor = newModel(mill, "Rotor")
	local rotorFrame = hubFrame * CFrame.new(0, 0, -0.15 * M)
	cylX(rotor, "Hub", 0.2, 0.3, rotorFrame * CFrame.Angles(0, rad(90), 0), C.YELLOW)
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		local blade = rotorFrame * CFrame.Angles(0, 0, angle) * CFrame.new(0, 0.85 * M, 0)
		part(
			rotor,
			"Blade",
			Vector3.new(0.22, 1.2, 0.03),
			blade * CFrame.Angles(0, rad(20), 0),
			if i % 2 == 0 then C.WHITE else C.BARN_RED
		)
	end
	decorAll(rotor)
	animate(rotor, "Spin", rotorFrame, 0, 1.4)
end

---------------------------------------------------------------- coop, shed, well, tractor

local function chicken(parent: Instance, cf: CFrame)
	local hen = newModel(parent, "Chicken")
	ball(hen, "Body", 0.45, off(cf, 0, 0.36, 0), C.WHITE)
	ball(hen, "Head", 0.28, off(cf, 0, 0.62, -0.2), C.WHITE)
	part(hen, "Comb", Vector3.new(0.05, 0.12, 0.14), off(cf, 0, 0.79, -0.2), C.APPLE)
	part(hen, "Beak", Vector3.new(0.07, 0.06, 0.1), off(cf, 0, 0.61, -0.36), C.YELLOW)
	part(
		hen,
		"Tail",
		Vector3.new(0.08, 0.22, 0.14),
		off(cf, 0, 0.5, 0.22) * CFrame.Angles(rad(-25), 0, 0),
		C.WHITE
	)
	for _, s in { -1, 1 } do
		part(hen, "Leg", Vector3.new(0.04, 0.16, 0.04), off(cf, s * 0.08, 0.08, 0), C.ORANGE)
		part(hen, "Eye", Vector3.new(0.02, 0.04, 0.04), off(cf, s * 0.13, 0.66, -0.27), C.BLACK)
	end
	animate(hen, "Peck", cf, 35, 1.3)
end

local function buildCoopAndShed(map: Model)
	local coop = newModel(map, "ChickenCoop")
	local c = at(-10.4, 0, 1.5) * CFrame.Angles(0, rad(-90), 0) -- door faces +X
	reserve(-11.6, 0.5, -8, 2.5)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(
				coop,
				"Stilt",
				Vector3.new(0.14, 0.6, 0.14),
				off(c, sx * 0.85, 0.3, sz * 0.6),
				C.WOOD
			)
		end
	end
	part(coop, "House", Vector3.new(2, 1.3, 1.5), off(c, 0, 1.25, 0), C.YELLOW)
	part(
		coop,
		"Roof",
		Vector3.new(2.3, 0.14, 1.9),
		off(c, 0, 2.0, 0) * CFrame.Angles(rad(-12), 0, 0),
		C.BARN_RED
	)
	part(coop, "Hole", Vector3.new(0.5, 0.6, 0.05), off(c, 0, 1.1, -0.76), C.NAVY)
	local rampTop = off(c, 0, 0.62, -0.8).Position
	local rampBottom = off(c, 0, 0.02, -2).Position
	local ramp = part(
		coop,
		"Ramp",
		Vector3.new(0.6, 0.06, (rampTop - rampBottom).Magnitude / M),
		CFrame.identity,
		C.WOOD
	)
	ramp.CFrame = CFrame.lookAt((rampTop + rampBottom) / 2, rampTop)

	local hens = newModel(map, "Chickens")
	chicken(hens, at(-8.2, 0, 3.4) * CFrame.Angles(0, rad(40), 0))
	chicken(hens, at(-7.2, 0, 1.6) * CFrame.Angles(0, rad(-70), 0))
	chicken(hens, at(-9, 0, 0) * CFrame.Angles(0, rad(150), 0))
	decorAll(hens)

	local shed = newModel(map, "Shed")
	local s = at(10.4, 0, 3) * CFrame.Angles(0, rad(90), 0) -- door faces -X
	reserve(9.2, 1.8, 11.6, 4.2)
	part(shed, "Walls", Vector3.new(2, 2.1, 2), off(s, 0, 1.05, 0), C.ORANGE)
	part(
		shed,
		"Roof",
		Vector3.new(2.4, 0.15, 2.4),
		off(s, 0, 2.2, 0) * CFrame.Angles(rad(10), 0, 0),
		C.GREEN_ROOF
	)
	part(shed, "Door", Vector3.new(0.9, 1.7, 0.05), off(s, 0, 0.85, -1.01), C.NAVY)
	part(shed, "Trim", Vector3.new(2.04, 0.12, 2.04), off(s, 0, 2.05, 0), C.WHITE)
end

local function buildWell(map: Model)
	local well = newModel(map, "Well")
	local w = at(-3.4, 0, 1)
	reserve(-4.2, 0.2, -2.6, 1.8)
	cylUp(well, "Ring", 0.75, 1.3, off(w, 0, 0.375, 0), C.STONE)
	cylUp(well, "Water", 0.05, 1, off(w, 0, 0.72, 0), C.WATER)
	for _, s in { -1, 1 } do
		part(well, "Post", Vector3.new(0.12, 1.7, 0.12), off(w, s * 0.58, 0.85, 0), C.WOOD)
	end
	cylX(well, "Crank", 1.3, 0.08, off(w, 0, 1.4, 0), C.WOOD)
	local roofFrame = off(w, 0, 0, 0) * CFrame.Angles(0, rad(90), 0)
	slab(
		well,
		"WellRoof",
		roofFrame,
		Vector2.new(-0.75, 1.6),
		Vector2.new(0, 2.05),
		1.5,
		0.1,
		C.BARN_RED
	)
	slab(
		well,
		"WellRoof",
		roofFrame,
		Vector2.new(0, 2.05),
		Vector2.new(0.75, 1.6),
		1.5,
		0.1,
		C.BARN_RED
	)
	cylUp(well, "Bucket", 0.28, 0.26, off(w, 0.85, 0.14, 0.4), C.BLUE)
end

local function buildTractor(map: Model)
	local t = newModel(map, "Tractor")
	local cf = at(3.4, 0, 1.6) * CFrame.Angles(0, rad(200), 0)
	reserve(2, -0.2, 4.8, 3.6)
	part(t, "Body", Vector3.new(0.8, 0.45, 1.3), off(cf, 0, 0.6, 0), C.YELLOW)
	part(t, "Hood", Vector3.new(0.7, 0.35, 0.7), off(cf, 0, 0.95, -0.35), C.YELLOW)
	part(t, "Grille", Vector3.new(0.6, 0.3, 0.05), off(cf, 0, 0.9, -0.72), C.BLACK)
	part(t, "Seat", Vector3.new(0.5, 0.12, 0.45), off(cf, 0, 1.02, 0.3), C.BLACK)
	part(t, "SeatBack", Vector3.new(0.5, 0.4, 0.1), off(cf, 0, 1.25, 0.52), C.BLACK)
	part(
		t,
		"Column",
		Vector3.new(0.06, 0.45, 0.06),
		off(cf, 0, 1.25, -0.05) * CFrame.Angles(rad(-25), 0, 0),
		C.BLACK
	)
	cylX(
		t,
		"Wheel",
		0.05,
		0.35,
		off(cf, 0, 1.48, -0.15) * CFrame.Angles(rad(-25), 0, rad(90)),
		C.BLACK
	)
	for _, sx in { -1, 1 } do
		local rear = off(cf, sx * 0.52, 0.45, 0.35)
		cylX(t, "RearWheel", 0.28, 0.9, rear, C.BLACK)
		cylX(t, "Hub", 0.3, 0.4, rear, C.YELLOW)
		local front = off(cf, sx * 0.45, 0.28, -0.5)
		cylX(t, "FrontWheel", 0.2, 0.56, front, C.BLACK)
		cylX(t, "Hub", 0.22, 0.24, front, C.YELLOW)
	end
	-- Little trailer behind.
	part(t, "Trailer", Vector3.new(0.9, 0.35, 1), off(cf, 0, 0.55, 1.4), C.YELLOW)
	part(t, "Hitch", Vector3.new(0.08, 0.08, 0.5), off(cf, 0, 0.45, 0.75), C.BLACK)
	for _, sx in { -1, 1 } do
		cylX(t, "TrailerWheel", 0.16, 0.5, off(cf, sx * 0.5, 0.25, 1.4), C.BLACK)
	end
end

---------------------------------------------------------------- trees, bushes, rocks

local function appleTree(parent: Instance, cf: CFrame, rng: Random)
	local tree = newModel(parent, "AppleTree")
	part(
		tree,
		"Trunk",
		Vector3.new(0.35, 2.2, 0.35),
		off(cf, 0, 1.1, 0) * CFrame.Angles(0, 0, rad(4)),
		C.TRUNK
	)
	part(
		tree,
		"Branch",
		Vector3.new(0.18, 0.9, 0.18),
		off(cf, 0.3, 2, 0) * CFrame.Angles(0, 0, rad(-40)),
		C.TRUNK
	)
	local crown = newModel(tree, "Crown")
	local centre = off(cf, 0, 3, 0)
	for _, o in
		{
			{ 0, 0, 0, 2.2 },
			{ 0.8, -0.2, 0.3, 1.6 },
			{ -0.8, -0.1, -0.2, 1.7 },
			{ 0.1, 0.7, -0.3, 1.5 },
			{ -0.2, -0.3, 0.8, 1.4 },
		}
	do
		ball(
			crown,
			"Leaves",
			o[4],
			off(centre, o[1], o[2], o[3]),
			if o[4] > 1.6 then C.LEAF_A else C.LEAF_B
		)
	end
	for _ = 1, 9 do
		local dir = Vector3.new(
			rng:NextNumber(-1, 1),
			rng:NextNumber(-0.6, 0.8),
			rng:NextNumber(-1, 1)
		).Unit
		local apple = ball(crown, "Apple", 0.22, centre * CFrame.new(dir * 1.15 * M), C.APPLE)
		decor(apple)
	end
	animate(crown, "Sway", off(cf, 0, 2.2, 0), 1.5, 0.9)
end

local function roundTree(parent: Instance, cf: CFrame, scale: number)
	local tree = newModel(parent, "Tree")
	part(tree, "Trunk", Vector3.new(0.4, 2.4, 0.4) * scale, off(cf, 0, 1.2 * scale, 0), C.TRUNK)
	ball(tree, "Leaves", 2.4 * scale, off(cf, 0, 3 * scale, 0), C.LEAF_A)
	ball(tree, "Leaves", 1.7 * scale, off(cf, 0.7 * scale, 2.7 * scale, 0.3 * scale), C.LEAF_B)
end

local function pineTree(parent: Instance, cf: CFrame, scale: number)
	local tree = newModel(parent, "PineTree")
	part(tree, "Trunk", Vector3.new(0.35, 1, 0.35) * scale, off(cf, 0, 0.5 * scale, 0), C.TRUNK)
	for i, d in { 2.4, 1.9, 1.35, 0.8 } do
		cylUp(tree, "Tier", 0.75 * scale, d * scale, off(cf, 0, (0.6 + i * 0.7) * scale, 0), C.PINE)
	end
	ball(tree, "Top", 0.5 * scale, off(cf, 0, 3.6 * scale, 0), C.PINE)
end

local function bush(parent: Instance, cf: CFrame)
	local b = newModel(parent, "Bush")
	ball(b, "Leaves", 1, off(cf, 0, 0.35, 0), C.LEAF_A)
	ball(b, "Leaves", 0.8, off(cf, 0.45, 0.28, 0.15), C.LEAF_B)
	ball(b, "Leaves", 0.7, off(cf, -0.4, 0.25, -0.1), C.LEAF_B)
end

local function rock(parent: Instance, cf: CFrame, d: number)
	local r = ball(parent, "Rock", d, off(cf, 0, d * 0.15, 0), C.STONE)
	r.Material = Enum.Material.SmoothPlastic
end

local function buildNature(map: Model)
	local nature = newModel(map, "Nature")
	local rng = Random.new(21)

	appleTree(nature, at(-11.2, 0, -2.4), rng)
	appleTree(nature, at(11.3, 0, -2.2), rng)
	pineTree(nature, at(-11.3, 0, -11.3), 1)
	pineTree(nature, at(-11.4, 0, 11.4), 1.1)
	pineTree(nature, at(11.4, 0, 11.4), 0.9)
	reserve(-12.5, -3.6, -10, -1.2)
	reserve(10, -3.4, 12.5, -1)

	for _, spot in
		{ { 8.6, -3.6 }, { -11.6, 6 }, { 11.6, 8 }, { -5, -11.6 }, { 5.5, -11.6 }, { -11.6, -6.5 } }
	do
		bush(nature, at(spot[1], 0, spot[2]) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
		reserve(spot[1] - 0.8, spot[2] - 0.8, spot[1] + 0.8, spot[2] + 0.8)
	end
	for _, spot in
		{
			{ -3, -11.8, 0.6 },
			{ 3.5, 11.9, 0.5 },
			{ 12, 5.5, 0.7 },
			{ -7.5, -11.9, 0.5 },
			{ -12, 9.5, 0.55 },
		}
	do
		rock(nature, at(spot[1], 0, spot[2]), spot[3])
	end

	-- Trees on the hills outside the fence.
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
		local r = rng:NextNumber(16, 24)
		local cf = at(math.cos(angle) * r, 0, math.sin(angle) * r)
		if i % 3 == 0 then
			pineTree(nature, cf, rng:NextNumber(1.2, 1.6))
		else
			roundTree(nature, cf, rng:NextNumber(1, 1.4))
		end
	end
end

---------------------------------------------------------------- vegetable gardens

type Crop = (parent: Instance, cf: CFrame, rng: Random) -> ()

local function plant(parent: Instance, name: string, cf: CFrame, amp: number): Model
	local mdl = newModel(parent, name)
	animate(mdl, "Sway", cf, amp, 1.8)
	return mdl
end

local CROPS: { [string]: Crop } = {
	carrot = function(parent, cf)
		local p = plant(parent, "Carrot", cf, 6)
		part(p, "Root", Vector3.new(0.18, 0.28, 0.18), off(cf, 0, 0.08, 0), C.CARROT)
		for i = 0, 2 do
			part(
				p,
				"Leaf",
				Vector3.new(0.05, 0.4, 0.12),
				off(cf, 0, 0.4, 0) * CFrame.Angles(0, rad(i * 60), rad(12)),
				C.LEAF_A
			)
		end
	end,
	cabbage = function(parent, cf)
		local p = plant(parent, "Cabbage", cf, 2)
		ball(p, "Outer", 0.55, off(cf, 0, 0.2, 0), C.CABBAGE_OUT)
		ball(p, "Heart", 0.42, off(cf, 0, 0.32, 0), C.CABBAGE)
	end,
	corn = function(parent, cf, rng)
		local p = plant(parent, "Corn", cf, 4)
		local h = rng:NextNumber(1.5, 1.8)
		part(p, "Stalk", Vector3.new(0.09, h, 0.09), off(cf, 0, h / 2, 0), C.LEAF_A)
		for i, y in { 0.5, 0.9 } do
			local side = if i == 1 then 1 else -1
			part(
				p,
				"Leaf",
				Vector3.new(0.55, 0.04, 0.12),
				off(cf, side * 0.25, y, 0) * CFrame.Angles(0, 0, rad(side * 20)),
				C.LEAF_B
			)
		end
		part(
			p,
			"Cob",
			Vector3.new(0.15, 0.35, 0.15),
			off(cf, 0.1, h * 0.65, 0) * CFrame.Angles(0, 0, rad(-15)),
			C.CORN
		)
		part(
			p,
			"Husk",
			Vector3.new(0.12, 0.2, 0.06),
			off(cf, 0.14, h * 0.55, 0.05) * CFrame.Angles(0, 0, rad(-25)),
			C.LEAF_B
		)
		part(p, "Tassel", Vector3.new(0.1, 0.2, 0.1), off(cf, 0, h + 0.1, 0), C.CORN)
	end,
	tomato = function(parent, cf, rng)
		local p = plant(parent, "Tomato", cf, 3)
		ball(p, "Bush", 0.6, off(cf, 0, 0.45, 0), C.LEAF_A)
		for _ = 1, 4 do
			local dir = Vector3.new(
				rng:NextNumber(-1, 1),
				rng:NextNumber(-0.5, 0.6),
				rng:NextNumber(-1, 1)
			).Unit
			ball(p, "Tomato", 0.18, off(cf, 0, 0.45, 0) * CFrame.new(dir * 0.3 * M), C.TOMATO)
		end
	end,
	pumpkin = function(parent, cf)
		local p = newModel(parent, "Pumpkin")
		for _, x in { -0.1, 0, 0.1 } do
			ball(p, "Lobe", 0.42, off(cf, x, 0.18, 0), C.PUMPKIN)
		end
		part(p, "Stem", Vector3.new(0.05, 0.14, 0.05), off(cf, 0, 0.42, 0), C.LEAF_A)
		part(p, "Leaf", Vector3.new(0.35, 0.03, 0.25), off(cf, 0.25, 0.05, 0.2), C.LEAF_A)
	end,
	radish = function(parent, cf)
		local p = plant(parent, "Radish", cf, 5)
		ball(p, "Root", 0.3, off(cf, 0, 0.12, 0), C.RADISH)
		for i = 0, 1 do
			part(
				p,
				"Leaf",
				Vector3.new(0.06, 0.36, 0.16),
				off(cf, 0, 0.42, 0) * CFrame.Angles(0, rad(i * 90), rad(15)),
				C.LEAF_B
			)
		end
	end,
	eggplant = function(parent, cf)
		local p = plant(parent, "Eggplant", cf, 3)
		ball(p, "Bush", 0.45, off(cf, 0, 0.62, 0), C.LEAF_A)
		for _, x in { -0.13, 0.13 } do
			cylUp(p, "Fruit", 0.3, 0.17, off(cf, x, 0.38, 0.1), C.EGGPLANT)
			ball(p, "FruitTip", 0.17, off(cf, x, 0.23, 0.1), C.EGGPLANT)
		end
	end,
	sunflower = function(parent, cf, rng)
		sunflower(parent, cf, rng:NextNumber(1.3, 1.6))
	end,
}

local function bed(
	parent: Instance,
	centre: CFrame,
	w: number,
	d: number,
	crop: string,
	rng: Random
)
	local soil = 0.18
	part(parent, "Soil", Vector3.new(w, soil, d), off(centre, 0, soil / 2, 0), C.SOIL)
	for _, s in { -1, 1 } do
		part(
			parent,
			"Rim",
			Vector3.new(w + 0.2, soil + 0.06, 0.12),
			off(centre, 0, (soil + 0.06) / 2, s * (d / 2 + 0.04)),
			C.SOIL_RIM
		)
		part(
			parent,
			"Rim",
			Vector3.new(0.12, soil + 0.06, d),
			off(centre, s * (w / 2 + 0.04), (soil + 0.06) / 2, 0),
			C.SOIL_RIM
		)
	end
	local cols, rows = 4, 2
	for cx = 1, cols do
		for rz = 1, rows do
			local x = -w / 2 + (cx - 0.5) * w / cols
			local z = -d / 2 + (rz - 0.5) * d / rows
			local cf = off(centre, x, soil, z) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
			CROPS[crop](parent, cf, rng)
		end
	end
end

local function garden(
	map: Model,
	name: string,
	cx: number,
	cz: number,
	crops: { string },
	gateOnEast: boolean
)
	local g = newModel(map, name)
	local rng = Random.new(math.floor(cx * 10 + cz))
	local w, d = 6, 4.5
	reserve(cx - w / 2 - 0.2, cz - d / 2 - 0.2, cx + w / 2 + 0.2, cz + d / 2 + 0.2)
	local positions = { { -1.45, -1.05 }, { 1.45, -1.05 }, { -1.45, 1.05 }, { 1.45, 1.05 } }
	for i, p in positions do
		bed(g, at(cx + p[1], 0, cz + p[2]), 2.4, 1.6, crops[i], rng)
	end
	-- Low orange fence with a gate gap facing the central path.
	local x0, x1, z0, z1 = cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2
	fence(g, Vector2.new(x0, z0), Vector2.new(x1, z0), 0.7)
	fence(g, Vector2.new(x0, z1), Vector2.new(x1, z1), 0.7)
	fence(g, Vector2.new(x0, z0), Vector2.new(x0, z1), 0.7, if gateOnEast then nil else { d / 2 })
	fence(g, Vector2.new(x1, z0), Vector2.new(x1, z1), 0.7, if gateOnEast then { d / 2 } else nil)
	-- Crops never stop bullets or players.
	for _, mdl in g:GetChildren() do
		if mdl:IsA("Model") then
			decorAll(mdl)
		end
	end
end

---------------------------------------------------------------- grass & flowers

local function grassTuft(parent: Instance, x: number, z: number, rng: Random)
	local tuft = newModel(parent, "Tuft")
	local base = at(x, 0, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	local h = rng:NextNumber(0.25, 0.42) -- short grass
	for i = 0, 2 do
		local blade = part(
			tuft,
			"Blade",
			Vector3.new(0.05, h, 0.14),
			base
				* CFrame.Angles(0, rad(i * 60), 0)
				* CFrame.Angles(0, 0, rad((i - 1) * 18))
				* CFrame.new(0, h * M / 2, 0),
			if (i + math.floor(x * z)) % 2 == 0 then C.TUFT_A else C.TUFT_B
		)
		decor(blade)
		blade.CastShadow = false
	end
	animate(tuft, "Sway", base, 9, 2.2)
end

local function flower(parent: Instance, x: number, z: number, rng: Random)
	local f = newModel(parent, "Flower")
	local base = at(x, 0, z)
	local h = rng:NextNumber(0.25, 0.4)
	part(f, "Stem", Vector3.new(0.04, h, 0.04), off(base, 0, h / 2, 0), C.LEAF_A)
	ball(f, "Bloom", 0.16, off(base, 0, h, 0), C.FLOWERS[rng:NextInteger(1, #C.FLOWERS)])
	ball(f, "Middle", 0.07, off(base, 0, h + 0.05, 0), C.YELLOW)
	decorAll(f)
	animate(f, "Sway", base, 8, 2)
end

local function buildGrass(map: Model)
	local grass = newModel(map, "Grass")
	local rng = Random.new(5)
	local placed, tries = 0, 0
	while placed < 150 and tries < 2000 do
		tries += 1
		local x, z = rng:NextNumber(-12.2, 12.2), rng:NextNumber(-12.2, 12.2)
		if isFree(x, z) then
			grassTuft(grass, x, z, rng)
			placed += 1
		end
	end
	placed, tries = 0, 0
	while placed < 40 and tries < 2000 do
		tries += 1
		local x, z = rng:NextNumber(-12.2, 12.2), rng:NextNumber(-12.2, 12.2)
		if isFree(x, z) then
			flower(grass, x, z, rng)
			placed += 1
		end
	end
end

---------------------------------------------------------------- animals

local function cow(parent: Instance, cf: CFrame)
	local c = newModel(parent, "Cow")
	part(c, "Body", Vector3.new(0.75, 0.7, 1.3), off(cf, 0, 0.85, 0), C.WHITE)
	part(c, "Spot", Vector3.new(0.77, 0.35, 0.4), off(cf, 0, 0.95, 0.2), C.BLACK)
	part(c, "Spot", Vector3.new(0.4, 0.3, 0.3), off(cf, 0.2, 1.05, -0.35), C.BLACK)
	part(c, "Head", Vector3.new(0.45, 0.45, 0.45), off(cf, 0, 1.2, -0.8), C.WHITE)
	part(c, "Snout", Vector3.new(0.42, 0.22, 0.14), off(cf, 0, 1.08, -1.06), C.PINK)
	for _, s in { -1, 1 } do
		part(c, "Horn", Vector3.new(0.06, 0.16, 0.06), off(cf, s * 0.15, 1.48, -0.8), C.CREAM)
		part(c, "Ear", Vector3.new(0.18, 0.08, 0.1), off(cf, s * 0.3, 1.35, -0.78), C.WHITE)
		part(c, "Eye", Vector3.new(0.02, 0.07, 0.07), off(cf, s * 0.23, 1.28, -0.92), C.BLACK)
		for _, z in { -0.45, 0.45 } do
			part(c, "Leg", Vector3.new(0.16, 0.5, 0.16), off(cf, s * 0.22, 0.25, z), C.WHITE)
			part(c, "Hoof", Vector3.new(0.17, 0.08, 0.17), off(cf, s * 0.22, 0.04, z), C.BLACK)
		end
	end
	part(c, "Tail", Vector3.new(0.05, 0.5, 0.05), off(cf, 0, 0.8, 0.67), C.BLACK)
	animate(c, "Turn", cf, 18, 0.35)
end

local function pig(parent: Instance, cf: CFrame)
	local p = newModel(parent, "Pig")
	part(p, "Body", Vector3.new(0.6, 0.5, 0.9), off(cf, 0, 0.45, 0), C.PINK)
	part(p, "Head", Vector3.new(0.45, 0.42, 0.35), off(cf, 0, 0.55, -0.55), C.PINK)
	cylX(p, "Snout", 0.08, 0.22, off(cf, 0, 0.5, -0.75) * CFrame.Angles(0, rad(90), 0), C.DOOR_PINK)
	for _, s in { -1, 1 } do
		part(
			p,
			"Ear",
			Vector3.new(0.12, 0.12, 0.05),
			off(cf, s * 0.16, 0.8, -0.55) * CFrame.Angles(rad(-20), 0, 0),
			C.DOOR_PINK
		)
		part(p, "Eye", Vector3.new(0.02, 0.05, 0.05), off(cf, s * 0.17, 0.62, -0.73), C.BLACK)
		for _, z in { -0.28, 0.28 } do
			part(p, "Leg", Vector3.new(0.12, 0.22, 0.12), off(cf, s * 0.18, 0.11, z), C.PINK)
		end
	end
	part(
		p,
		"Tail",
		Vector3.new(0.05, 0.12, 0.05),
		off(cf, 0, 0.6, 0.47) * CFrame.Angles(rad(40), 0, 0),
		C.DOOR_PINK
	)
	animate(p, "Hop", cf, 0.35, 2.4)
end

local function buildAnimals(map: Model)
	local animals = newModel(map, "Animals")
	cow(animals, at(6.2, 0, -1.2) * CFrame.Angles(0, rad(-60), 0))
	pig(animals, at(-6.6, 0, -0.8) * CFrame.Angles(0, rad(120), 0))
	reserve(5, -2.4, 7.4, 0)
	reserve(-7.4, -1.6, -5.8, 0)
end

---------------------------------------------------------------- yard props

local function buildProps(map: Model)
	local props = newModel(map, "Props")
	-- Cover in the middle and near the spawns.
	hayBale(props, at(2.4, 0, -1.4) * CFrame.Angles(0, rad(20), 0))
	hayBale(props, at(-2.3, 0, -8.6) * CFrame.Angles(0, rad(80), 0))
	hayBale(props, at(2.3, 0, 8.6) * CFrame.Angles(0, rad(-30), 0))
	squareBale(props, at(-2.2, 0, 10.2))
	squareBale(props, at(-2.2, 0.5, 10.2) * CFrame.Angles(0, rad(10), 0))
	for _, spot in { { 2.1, -10.6 }, { 2.95, -10.6 } } do
		part(props, "Crate", Vector3.new(0.8, 0.8, 0.8), at(spot[1], 0.4, spot[2]), C.ORANGE)
		part(
			props,
			"CrateBand",
			Vector3.new(0.82, 0.12, 0.82),
			at(spot[1], 0.6, spot[2]),
			C.FENCE_CAP
		)
	end
	part(
		props,
		"Crate",
		Vector3.new(0.8, 0.8, 0.8),
		at(2.5, 1.2, -10.6) * CFrame.Angles(0, rad(15), 0),
		C.ORANGE
	)
	reserve(-3, -9.4, 3.5, -7.8)
	reserve(1.5, 7.8, 3.2, 9.4)
	reserve(-2.8, 9.6, -1.6, 10.8)
	reserve(1.6, -11.1, 3.4, -10.1)

	-- Blue mailbox by the south path (like the reference picture).
	local mb = at(1.6, 0, 11.6)
	part(props, "MailPost", Vector3.new(0.12, 1, 0.12), off(mb, 0, 0.5, 0), C.WHITE)
	cylX(props, "MailBox", 0.6, 0.38, off(mb, 0, 1.1, 0) * CFrame.Angles(0, rad(90), 0), C.BLUE)
	part(props, "MailFlag", Vector3.new(0.04, 0.3, 0.12), off(mb, 0.21, 1.25, 0.1), C.APPLE)

	-- Big wooden sign with a sunflower.
	local sign = at(-4.6, 0, 11.6)
	for _, s in { -1, 1 } do
		part(props, "SignPost", Vector3.new(0.18, 1, 0.18), off(sign, s * 0.65, 0.5, 0), C.FENCE)
	end
	part(props, "SignBoard", Vector3.new(1.7, 0.8, 0.12), off(sign, 0, 1.05, 0), C.FENCE)
	cylX(
		props,
		"SignPetals",
		0.05,
		0.6,
		off(sign, 0, 1.05, -0.08) * CFrame.Angles(0, rad(90), 0),
		C.SUN_PETAL
	)
	cylX(
		props,
		"SignCentre",
		0.06,
		0.28,
		off(sign, 0, 1.05, -0.1) * CFrame.Angles(0, rad(90), 0),
		C.SUN_CENTRE
	)
	reserve(-5.6, 11, -3.6, 12.2)
	reserve(1, 11, 2.2, 12.2)
end

---------------------------------------------------------------- sky

local function buildClouds(map: Model)
	local clouds = newModel(map, "Clouds")
	local rng = Random.new(8)
	for i = 1, 7 do
		local cloud = newModel(clouds, "Cloud")
		local base = at(rng:NextNumber(-40, 40), rng:NextNumber(20, 27), rng:NextNumber(-35, 35))
		for _ = 1, 5 do
			local d = rng:NextNumber(3, 6)
			ball(
				cloud,
				"Puff",
				d,
				off(base, rng:NextNumber(-3, 3), rng:NextNumber(-0.5, 1), rng:NextNumber(-1.5, 1.5)),
				C.WHITE
			)
		end
		decorAll(cloud)
		for _, p in cloud:GetChildren() do
			(p :: BasePart).CastShadow = false
		end
		animate(cloud, "Drift", base, 0, 2 + i * 0.25)
	end
end

---------------------------------------------------------------- spawns

local function buildSpawns(map: Model)
	for i, z in { -SPAWN_Z, SPAWN_Z } do
		local position = at(0, 0, z).Position
		local facing = CFrame.lookAt(position, at(0, 0, 0).Position)
		local marker = Build.carrier(
			map,
			"DuelSpawn" .. i,
			Vector3.new(4, 0.2, 4),
			facing * CFrame.new(0, 0.1, 0)
		)
		marker:SetAttribute("SpawnIndex", i)

		-- Signpost next to each spawn with a "Back to lobby" prompt.
		local post = part(
			map,
			"LobbySignPost",
			Vector3.new(0.15, 1.6, 0.15),
			facing * CFrame.new(1.8 * M, 0.8 * M, 0),
			C.FENCE
		)
		local board = part(
			map,
			"LobbySign",
			Vector3.new(1.1, 0.45, 0.08),
			facing * CFrame.new(1.8 * M, 1.45 * M, 0.1 * M),
			C.BARN_RED
		)
		Build.text(board, Enum.NormalId.Back, "LOBBY", { color = C.WHITE, tracking = 1 })
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LeavePrompt"
		prompt.ActionText = "Back to lobby"
		prompt.ObjectText = "Leave duel"
		prompt.HoldDuration = 1
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = post
	end
	reserve(-1.5, -12.5, 1.5, -9)
	reserve(-1.5, 9, 1.5, 12.5)
end

function Farm.build(parent: Instance): Model
	table.clear(keepOut)
	local map = Instance.new("Model")
	map.Name = "FarmMap"
	-- Small map: always send all of it to every player, so it never pops in
	-- and FarmController can animate everything.
	map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	buildGround(map)
	buildBoundary(map)
	buildSpawns(map)
	buildBarn(map)
	buildHouse(map)
	buildWindmill(map)
	buildCoopAndShed(map)
	buildWell(map)
	buildTractor(map)
	buildProps(map)
	buildAnimals(map)
	garden(map, "GardenWest", -6.2, 7, { "carrot", "cabbage", "corn", "tomato" }, true)
	garden(map, "GardenEast", 6.2, 7, { "pumpkin", "radish", "eggplant", "sunflower" }, false)
	buildNature(map)
	buildGrass(map)
	buildClouds(map)

	map.Parent = parent
	return map
end

return Farm
