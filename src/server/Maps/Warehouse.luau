--!strict
-- WAREHOUSE: inside a brick warehouse with skylights. Cartoon-chunky, but
-- you can tell the materials apart: brick walls, concrete floor, planked
-- crates, painted metal containers and steel walkways.
--
-- One half, seen from above (spawn at the bottom, +Z):
--
--   centre:  tall crate stack in the middle
--   left:    steel mezzanine along the wall (2.4 m up, stairs at its
--            front), shelving underneath  -> height, countered by the
--            orange container and the crates in front of it
--   middle:  pallets (low cover) and crates (medium)
--   right:   orange container (tall) and a long lane along the right wall
--            with barrels (long sightline to the other side's mezzanine)
--   back:    big roller door behind the spawn

local Kit = require(script.Parent.Kit)
local MapBuilder = require(script.Parent.MapBuilder)

local cf = Kit.cf

local HALF = 13
local HEIGHT = 7

local C = {
	FLOOR = Color3.fromRGB(150, 148, 144),
	FLOOR_PATCH = Color3.fromRGB(136, 134, 130),
	PAINT = Color3.fromRGB(246, 196, 42),
	BRICK = Color3.fromRGB(168, 82, 62),
	PLINTH = Color3.fromRGB(110, 108, 106),
	TRIM = Color3.fromRGB(236, 230, 216),
	STEEL = Color3.fromRGB(78, 86, 98),
	STEEL_LIGHT = Color3.fromRGB(120, 128, 140),
	ORANGE = Color3.fromRGB(232, 120, 48),
	TEAL = Color3.fromRGB(46, 150, 150),
	DOOR = Color3.fromRGB(176, 182, 190),
	HAZARD = Color3.fromRGB(28, 28, 32),
	BOX = Color3.fromRGB(206, 160, 104),
	TAPE = Color3.fromRGB(232, 214, 170),
	RED = Color3.fromRGB(214, 52, 44),
	BLUE = Color3.fromRGB(52, 110, 200),
	LAMP = Color3.fromRGB(60, 66, 74),
	GLOW = Color3.fromRGB(255, 214, 150),
	PALLET = Color3.fromRGB(196, 150, 96),
}

-- Cardboard boxes on a wooden pallet: low cover (about 1 m).
local function pallet(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "Pallet")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	Kit.box(
		g,
		"Pallet",
		Vector3.new(1.6, 0.18, 1.2),
		base * CFrame.new(0, 0.09, 0),
		C.PALLET,
		Enum.Material.WoodPlanks
	)
	local boxes = {
		{ -0.4, -0.3, 0.75 },
		{ 0.4, -0.3, 0.7 },
		{ -0.4, 0.3, 0.8 },
		{ 0.4, 0.3, 0.75 },
	}
	for _, b in boxes do
		local h = b[3]
		Kit.box(
			g,
			"Box",
			Vector3.new(0.75, h, 0.55),
			base * CFrame.new(b[1], 0.18 + h / 2, b[2]),
			C.BOX,
			Enum.Material.Cardboard
		)
		Kit.decor(
			Kit.box(
				g,
				"Tape",
				Vector3.new(0.12, h + 0.01, 0.56),
				base * CFrame.new(b[1], 0.18 + h / 2, b[2]),
				C.TAPE,
				Enum.Material.SmoothPlastic
			)
		)
	end
end

-- Steel shelving with boxes (solid, tall).
local function shelf(ctx: Kit.Ctx, base: CFrame, length: number)
	local g = Kit.group(ctx, "Shelf")
	for _, x in { -length / 2, length / 2 } do
		for _, z in { -0.4, 0.4 } do
			Kit.box(
				g,
				"Upright",
				Vector3.new(0.1, 2.2, 0.1),
				base * CFrame.new(x, 1.1, z),
				C.BLUE,
				Enum.Material.Metal
			)
		end
	end
	local rng = Random.new(7)
	for _, y in { 0.15, 0.85, 1.55 } do
		Kit.box(
			g,
			"Board",
			Vector3.new(length, 0.06, 0.9),
			base * CFrame.new(0, y, 0),
			C.STEEL_LIGHT,
			Enum.Material.DiamondPlate
		)
		local x = -length / 2 + 0.4
		while x < length / 2 - 0.4 do
			local w = rng:NextNumber(0.45, 0.7)
			local h = rng:NextNumber(0.4, 0.6)
			Kit.decor(
				Kit.box(
					g,
					"Box",
					Vector3.new(w, h, 0.6),
					base * CFrame.new(x, y + 0.03 + h / 2, 0),
					C.BOX,
					Enum.Material.Cardboard
				)
			)
			x += w + 0.12
		end
	end
end

local function shared(ctx: Kit.Ctx)
	local g = Kit.group(ctx, "Floor")
	Kit.box(
		g,
		"Floor",
		Vector3.new(HALF * 2 + 2, 1, HALF * 2 + 2),
		cf(0, -0.5, 0),
		C.FLOOR,
		Enum.Material.Concrete
	)
	-- Worn patches so the floor is not one flat colour.
	local rng = Random.new(4)
	for _ = 1, 14 do
		local x, z = rng:NextNumber(-11, 11), rng:NextNumber(-11, 11)
		Kit.decor(
			Kit.box(
				g,
				"Patch",
				Vector3.new(rng:NextNumber(1.5, 3.5), 0.02, rng:NextNumber(1.5, 3.5)),
				cf(x, 0.01, z, rng:NextNumber(0, 90)),
				C.FLOOR_PATCH,
				Enum.Material.Concrete
			)
		)
	end
	-- Centre: two big crates stacked, tall cover in the middle.
	Kit.crateStack(ctx, cf(0, 0, 0, 20), 2, 1.5)
	Kit.decor(Kit.box(g, "CentreRing", Vector3.new(4.6, 0.02, 4.6), cf(0, 0.012, 0, 45), C.PAINT))
	Kit.decor(
		Kit.box(g, "CentreRingInner", Vector3.new(4.2, 0.025, 4.2), cf(0, 0.014, 0, 45), C.FLOOR)
	)
end

local function half(ctx: Kit.Ctx)
	-- Floor paint: a walkway line down each side and a box around the spawn.
	local paint = Kit.group(ctx, "Paint")
	for _, x in { -8.2, 8.2 } do
		Kit.decor(Kit.box(paint, "Line", Vector3.new(0.15, 0.02, 12.5), cf(x, 0.012, 6.5), C.PAINT))
	end
	for _, d in
		{
			{ 0, 9.2, 5, 0.15 },
			{ 0, 12.8, 5, 0.15 },
			{ -2.5, 11, 0.15, 3.6 },
			{ 2.5, 11, 0.15, 3.6 },
		}
	do
		Kit.decor(
			Kit.box(
				paint,
				"SpawnBox",
				Vector3.new(d[3], 0.02, d[4]),
				cf(d[1], 0.012, d[2]),
				C.PAINT
			)
		)
	end

	-- Walls: back wall (+Z) with a roller door, and both side walls.
	local walls = Kit.group(ctx, "Walls")
	local windows: { Kit.Opening } = {}
	for _, at in { -9, -4.5, 4.5, 9 } do
		table.insert(windows, { at = at, width = 2.2, bottom = 4.4, top = 6.2, glass = true })
	end
	local back = table.clone(windows)
	table.insert(back, { at = 0, width = 4.4, bottom = 0, top = 3.8 })
	Kit.wall(
		walls,
		cf(0, 0, HALF + 0.3, 180),
		HALF * 2 + 1.2,
		HEIGHT,
		0.6,
		back,
		C.BRICK,
		Enum.Material.Brick,
		C.TRIM
	)
	for _, x in { HALF + 0.3, -HALF - 0.3 } do
		Kit.wall(
			walls,
			cf(x, 0, HALF / 2, if x > 0 then -90 else 90),
			HALF,
			HEIGHT,
			0.6,
			{ { at = 0, width = 2.2, bottom = 4.4, top = 6.2, glass = true } },
			C.BRICK,
			Enum.Material.Brick,
			C.TRIM
		)
		Kit.box(
			walls,
			"Plinth",
			Vector3.new(0.7, 0.6, HALF),
			cf(x, 0.3, HALF / 2),
			C.PLINTH,
			Enum.Material.Concrete
		)
	end
	Kit.box(
		walls,
		"Plinth",
		Vector3.new(HALF * 2 + 1.2, 0.6, 0.7),
		cf(0, 0.3, HALF + 0.3),
		C.PLINTH,
		Enum.Material.Concrete
	)

	-- Roller door (closed) with hazard stripes.
	local door = Kit.group(ctx, "RollerDoor")
	Kit.box(
		door,
		"Door",
		Vector3.new(4.4, 3.8, 0.15),
		cf(0, 1.9, HALF + 0.1),
		C.DOOR,
		Enum.Material.Metal
	)
	for i = 0, 11 do
		Kit.decor(
			Kit.box(
				door,
				"Slat",
				Vector3.new(4.4, 0.05, 0.05),
				cf(0, 0.2 + i * 0.3, HALF),
				C.STEEL_LIGHT,
				Enum.Material.Metal
			)
		)
	end
	for i = -3, 3 do
		Kit.decor(
			Kit.box(
				door,
				"Hazard",
				Vector3.new(0.3, 0.6, 0.04),
				cf(i * 0.6, 0.3, HALF - 0.05) * CFrame.Angles(0, 0, math.rad(35)),
				if i % 2 == 0 then C.PAINT else C.HAZARD
			)
		)
	end
	local sign = Kit.box(
		door,
		"Sign",
		Vector3.new(4.4, 0.8, 0.1),
		cf(0, 4.5, HALF - 0.05),
		C.RED,
		Enum.Material.Metal
	)
	Kit.text(sign, Enum.NormalId.Front, "BAY 7", C.TRIM)

	-- Roof over this half: steel beams and two glass skylight strips.
	local roof = Kit.group(ctx, "Roof")
	for _, strip in { { -9.5, 7 }, { 0, 6 }, { 9.5, 7 } } do
		Kit.box(
			roof,
			"Roof",
			Vector3.new(strip[2], 0.4, HALF),
			cf(strip[1], HEIGHT + 0.2, HALF / 2),
			C.STEEL,
			Enum.Material.Metal
		)
	end
	for _, x in { -4.5, 4.5 } do
		local glass = Kit.box(
			roof,
			"Skylight",
			Vector3.new(3, 0.1, HALF),
			cf(x, HEIGHT + 0.2, HALF / 2),
			Color3.fromRGB(200, 226, 240),
			Enum.Material.Glass
		)
		glass.Transparency = 0.5
		glass.CastShadow = false
	end
	for _, z in { 2, 6.5, 11 } do
		Kit.decor(
			Kit.box(
				roof,
				"Beam",
				Vector3.new(HALF * 2, 0.5, 0.3),
				cf(0, HEIGHT - 0.25, z),
				C.STEEL,
				Enum.Material.Metal
			)
		)
	end

	-- Hanging lamps.
	for _, p in { { -6, 4 }, { 6, 4 }, { 0, 8.5 }, { -10.5, 10 }, { 10.5, 10 } } do
		Kit.lamp(ctx, cf(p[1], HEIGHT - 0.5, p[2]), 1.6, C.LAMP, C.GLOW, 22)
	end

	-- Mezzanine on the left: steel deck 2.4 m up, stairs at its front.
	local mezz = Kit.group(ctx, "Mezzanine")
	local top = 2.4
	Kit.box(
		mezz,
		"Deck",
		Vector3.new(4, 0.25, 9),
		cf(-11, top - 0.125, 8.5),
		C.STEEL_LIGHT,
		Enum.Material.DiamondPlate
	)
	for _, p in { { -9.2, 4.2 }, { -9.2, 8.5 }, { -9.2, 12.8 } } do
		Kit.box(
			mezz,
			"Column",
			Vector3.new(0.3, top, 0.3),
			cf(p[1], top / 2, p[2]),
			C.PAINT,
			Enum.Material.Metal
		)
	end
	-- Solid steel sheet along half the edge (cover up there), rail on the rest.
	Kit.box(
		mezz,
		"Sheet",
		Vector3.new(0.1, 1, 4),
		cf(-9.05, top + 0.5, 10.8),
		C.ORANGE,
		Enum.Material.Metal
	)
	Kit.railing(mezz, Vector3.new(-9.05, top, 4.2), Vector3.new(-9.05, top, 8.8), 1, C.PAINT)
	Kit.railing(mezz, Vector3.new(-12.9, top, 4.1), Vector3.new(-10.3, top, 4.1), 1, C.PAINT)
	Kit.stairs(mezz, cf(-9.7, 0, 1.1, 180), top, 1.1, C.STEEL_LIGHT, Enum.Material.DiamondPlate)
	shelf(ctx, cf(-11.3, 0, 8.5, 90), 6)

	-- Pipes along the right wall.
	local pipes = Kit.group(ctx, "Pipes")
	for i, y in { 5.2, 5.6 } do
		Kit.decor(
			Kit.cyl(
				pipes,
				"Pipe",
				HALF,
				0.22,
				cf(HALF - 0.15, y, HALF / 2, 90),
				if i == 1 then C.RED else C.BLUE,
				Enum.Material.Metal
			)
		)
	end
	local box = Kit.box(
		pipes,
		"Extinguisher",
		Vector3.new(0.4, 0.7, 0.25),
		cf(HALF - 0.15, 1.4, 2.5),
		C.RED,
		Enum.Material.Metal
	)
	Kit.decor(box)
end

return {
	id = "Warehouse",
	half = Vector2.new(HALF, HALF),
	spawnZ = 11,
	lighting = {
		clockTime = 13,
		brightness = 1.5,
		exposure = -0.15,
		ambient = Color3.fromRGB(96, 90, 82),
		outdoorAmbient = Color3.fromRGB(110, 104, 98),
		saturation = 0.08,
		contrast = 0.08,
		tint = Color3.fromRGB(255, 244, 228),
	},
	layout = {
		{ kind = "container", x = 7.5, z = 5, yaw = 90, color = C.ORANGE },
		{ kind = "pallet", x = -2.8, z = 3, yaw = 10 },
		{ kind = "pallet", x = 3.8, z = 9.4, yaw = 0 },
		{ kind = "crates", x = 2.6, z = 2.2, levels = 1, size = 1.3 },
		{ kind = "crates", x = -5.6, z = 6.4, levels = 2, size = 1.2 },
		{ kind = "crates", x = -2.2, z = 8.4, levels = 1, size = 1.1 },
		{ kind = "barrel", x = 11, z = 1.5, color = C.BLUE },
		{ kind = "barrel", x = 11.8, z = 2.3, color = C.RED },
		{ kind = "barrel", x = 10.6, z = 8.5, color = C.TEAL },
		{ kind = "barrel", x = -7.2, z = 9.6, color = C.RED },
	},
	pieces = { pallet = pallet },
	shared = shared,
	half_ = half,
} :: MapBuilder.MapDef
