--!strict
-- ROOFTOP NIGHT: the flat roof of a city building at night. Concrete roof
-- with gravel, a brick parapet around the edge, air-con units with
-- spinning fans, a stairwell hut you can climb, and a neon-lit skyline all
-- around. Night, but bright enough to see players clearly.
--
-- One half (spawn at +Z):
--
--   centre:  big glass skylight (low cover) in the middle
--   left:    brick stairwell hut, 3 m tall, steel stairs up its side ->
--            height; countered by the other half's hut and the AC units
--   right:   two AC units (medium cover) and a water tank on legs
--   edges:   1 m parapet all around (low cover); billboard over the right
--            edge

local Kit = require(script.Parent.Kit)
local MapBuilder = require(script.Parent.MapBuilder)

local cf = Kit.cf

local HALF = 13

local C = {
	ROOF = Color3.fromRGB(104, 108, 120),
	GRAVEL = Color3.fromRGB(128, 128, 136),
	TAR = Color3.fromRGB(70, 72, 82),
	BRICK = Color3.fromRGB(150, 74, 62),
	CAP = Color3.fromRGB(196, 196, 204),
	STEEL = Color3.fromRGB(150, 156, 168),
	STEEL_DARK = Color3.fromRGB(80, 86, 98),
	AC = Color3.fromRGB(206, 210, 216),
	DOOR = Color3.fromRGB(60, 110, 150),
	TANK = Color3.fromRGB(160, 110, 72),
	TOWER = Color3.fromRGB(40, 44, 62),
	WINDOW_A = Color3.fromRGB(255, 214, 120),
	WINDOW_B = Color3.fromRGB(120, 220, 255),
	PINK = Color3.fromRGB(255, 80, 170),
	CYAN = Color3.fromRGB(60, 230, 255),
	LAMP = Color3.fromRGB(255, 220, 160),
	RED = Color3.fromRGB(255, 40, 40),
	GLASS = Color3.fromRGB(150, 200, 230),
}

-- Air-con unit: metal box with a grille and a fan that spins.
local function ac(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "AirCon")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	Kit.box(
		g,
		"Body",
		Vector3.new(2, 1.3, 1.4),
		base * CFrame.new(0, 0.75, 0),
		C.AC,
		Enum.Material.Metal
	)
	Kit.box(
		g,
		"Feet",
		Vector3.new(2.1, 0.1, 1.5),
		base * CFrame.new(0, 0.05, 0),
		C.STEEL_DARK,
		Enum.Material.Metal
	)
	for i = -3, 3 do
		Kit.decor(
			Kit.box(
				g,
				"Grille",
				Vector3.new(0.05, 0.9, 0.04),
				base * CFrame.new(i * 0.25, 0.75, 0.72),
				C.STEEL_DARK,
				Enum.Material.Metal
			)
		)
	end
	Kit.decor(
		Kit.cylUp(
			g,
			"FanRing",
			0.08,
			1,
			base * CFrame.new(0, 1.44, 0),
			C.STEEL_DARK,
			Enum.Material.Metal
		)
	)
	local fan = Kit.group(g, "Fan")
	local pivot = base * CFrame.new(0, 1.5, 0)
	for i = 0, 2 do
		Kit.decor(
			Kit.box(
				fan,
				"Blade",
				Vector3.new(0.85, 0.03, 0.18),
				pivot * CFrame.Angles(0, math.rad(i * 60), 0),
				C.STEEL,
				Enum.Material.Metal
			)
		)
	end
	-- Spin turns around the pivot's Z axis, so tip it to face up.
	Kit.anim(ctx, fan.parent :: Model, "Spin", pivot * CFrame.Angles(math.rad(90), 0, 0), 0, 6)
end

local function vent(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "Vent")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	Kit.cylUp(g, "Pipe", 1.1, 0.5, base * CFrame.new(0, 0.55, 0), C.STEEL, Enum.Material.Metal)
	Kit.decor(
		Kit.cylUp(
			g,
			"Cap",
			0.15,
			0.8,
			base * CFrame.new(0, 1.2, 0),
			C.STEEL_DARK,
			Enum.Material.Metal
		)
	)
	Kit.cyl(g, "Duct", 1.6, 0.4, base * CFrame.new(0.9, 0.25, 0), C.STEEL, Enum.Material.Metal)
end

local function shared(ctx: Kit.Ctx)
	local g = Kit.group(ctx, "Roof")
	Kit.box(
		g,
		"Roof",
		Vector3.new(HALF * 2 + 1, 1, HALF * 2 + 1),
		cf(0, -0.5, 0),
		C.ROOF,
		Enum.Material.Concrete
	)
	-- The building below, going down into the dark.
	Kit.decor(
		Kit.box(
			g,
			"Building",
			Vector3.new(HALF * 2 + 1, 40, HALF * 2 + 1),
			cf(0, -21, 0),
			C.BRICK,
			Enum.Material.Brick
		)
	)
	local rng = Random.new(9)
	for _ = 1, 10 do
		Kit.decor(
			Kit.box(
				g,
				"Gravel",
				Vector3.new(rng:NextNumber(2, 4), 0.03, rng:NextNumber(2, 4)),
				cf(rng:NextNumber(-10, 10), 0.015, rng:NextNumber(-10, 10), rng:NextNumber(0, 90)),
				C.GRAVEL,
				Enum.Material.Pebble
			)
		)
	end

	-- Big glass skylight in the middle: low cover.
	local sky = Kit.group(ctx, "Skylight")
	Kit.box(sky, "Curb", Vector3.new(3.4, 0.6, 2.4), cf(0, 0.3, 0), C.CAP, Enum.Material.Concrete)
	for _, s in { -1, 1 } do
		local pane = Kit.wedge(
			sky,
			"Glass",
			Vector3.new(3.2, 0.5, 1.1),
			cf(0, 0.85, s * 0.55, if s > 0 then 180 else 0),
			C.GLASS,
			Enum.Material.Glass
		)
		pane.Transparency = 0.35
	end
	local glow = Kit.neon(sky, "Glow", Vector3.new(3.1, 0.05, 2.1), cf(0, 0.62, 0), C.LAMP)
	glow.Transparency = 0.4
	Kit.light(glow, C.LAMP, 1.2, 14)

	-- Skyline: towers all around with lit windows and a few neon signs.
	local city = Kit.group(ctx, "Skyline")
	local crng = Random.new(31)
	for i = 0, 23 do
		local angle = i / 24 * math.pi * 2 + crng:NextNumber(-0.08, 0.08)
		local r = crng:NextNumber(32, 48)
		local w = crng:NextNumber(6, 11)
		local h = crng:NextNumber(-8, 22)
		local x, z = math.cos(angle) * r, math.sin(angle) * r
		local facing = math.deg(math.atan2(x, z))
		local base = cf(x, 0, z, facing)
		Kit.decor(
			Kit.box(
				city,
				"Tower",
				Vector3.new(w, h + 40, w),
				base * CFrame.new(0, (h - 40) / 2, 0),
				C.TOWER,
				Enum.Material.Concrete
			)
		)
		-- Window strips on the side facing the roof.
		for row = 0, math.floor((h + 30) / 3) do
			if crng:NextNumber() < 0.55 then
				local lit = Kit.neon(
					city,
					"Windows",
					Vector3.new(w * crng:NextNumber(0.3, 0.8), 0.5, 0.05),
					base
						* CFrame.new(
							crng:NextNumber(-w / 5, w / 5),
							h - 1.5 - row * 3,
							-w / 2 - 0.03
						),
					if crng:NextNumber() < 0.7 then C.WINDOW_A else C.WINDOW_B
				)
				lit.Transparency = crng:NextNumber(0, 0.4)
			end
		end
		if i % 6 == 2 then
			local sign = Kit.neon(
				city,
				"Neon",
				Vector3.new(w * 0.8, 1.6, 0.1),
				base * CFrame.new(0, h + 1.2, -w / 2),
				if i % 12 == 2 then C.PINK else C.CYAN
			)
			sign.Transparency = 0.1
		end
	end
end

local function half(ctx: Kit.Ctx)
	-- Parapet: brick wall 1 m high with a concrete cap, along this half.
	local wall = Kit.group(ctx, "Parapet")
	Kit.box(
		wall,
		"Back",
		Vector3.new(HALF * 2 + 1, 1, 0.5),
		cf(0, 0.5, HALF + 0.25),
		C.BRICK,
		Enum.Material.Brick
	)
	Kit.box(
		wall,
		"BackCap",
		Vector3.new(HALF * 2 + 1.2, 0.12, 0.7),
		cf(0, 1.06, HALF + 0.25),
		C.CAP,
		Enum.Material.Concrete
	)
	for _, x in { HALF + 0.25, -HALF - 0.25 } do
		Kit.box(
			wall,
			"Side",
			Vector3.new(0.5, 1, HALF),
			cf(x, 0.5, HALF / 2),
			C.BRICK,
			Enum.Material.Brick
		)
		Kit.box(
			wall,
			"SideCap",
			Vector3.new(0.7, 0.12, HALF),
			cf(x, 1.06, HALF / 2),
			C.CAP,
			Enum.Material.Concrete
		)
	end

	-- Stairwell hut with a door; stairs up its side to the top.
	local hut = Kit.group(ctx, "Stairwell")
	local H = 3
	Kit.box(hut, "Hut", Vector3.new(3.6, H, 3), cf(-8, H / 2, 7.5), C.BRICK, Enum.Material.Brick)
	Kit.box(
		hut,
		"Top",
		Vector3.new(3.8, 0.2, 3.2),
		cf(-8, H + 0.1, 7.5),
		C.CAP,
		Enum.Material.Concrete
	)
	Kit.box(
		hut,
		"Rim",
		Vector3.new(3.8, 0.5, 0.15),
		cf(-8, H + 0.45, 9.05),
		C.CAP,
		Enum.Material.Concrete
	)
	Kit.box(
		hut,
		"Rim",
		Vector3.new(0.15, 0.5, 3.2),
		cf(-9.85, H + 0.45, 7.5),
		C.CAP,
		Enum.Material.Concrete
	)
	Kit.decor(
		Kit.box(
			hut,
			"Door",
			Vector3.new(1.2, 2.2, 0.06),
			cf(-8, 1.1, 5.98),
			C.DOOR,
			Enum.Material.Metal
		)
	)
	local doorLamp =
		Kit.neon(hut, "DoorLamp", Vector3.new(0.5, 0.18, 0.18), cf(-8, 2.5, 5.92), C.LAMP)
	Kit.light(doorLamp, C.LAMP, 1.5, 12)
	Kit.stairs(hut, cf(-5.65, 0, 4.4, 180), H + 0.2, 1, C.STEEL, Enum.Material.DiamondPlate)
	Kit.railing(hut, Vector3.new(-5.1, 0, 4.4), Vector3.new(-5.1, H + 0.2, 9), 1, C.STEEL_DARK)

	-- Water tank on steel legs (bullets pass between the legs).
	local tank = Kit.group(ctx, "WaterTank")
	for _, p in { { 9.4, 9.4 }, { 11.2, 9.4 }, { 9.4, 11.2 }, { 11.2, 11.2 } } do
		Kit.box(
			tank,
			"Leg",
			Vector3.new(0.2, 2.6, 0.2),
			cf(p[1], 1.3, p[2]),
			C.STEEL_DARK,
			Enum.Material.Metal
		)
	end
	Kit.cylUp(tank, "Tank", 2.2, 2.4, cf(10.3, 3.7, 10.3), C.TANK, Enum.Material.WoodPlanks)
	Kit.decor(
		Kit.box(
			tank,
			"Roof",
			Vector3.new(1.8, 0.6, 1.8),
			cf(10.3, 5.1, 10.3, 45),
			C.STEEL_DARK,
			Enum.Material.Metal
		)
	)
	for _, y in { 3, 4.4 } do
		Kit.decor(
			Kit.cylUp(
				tank,
				"Hoop",
				0.08,
				2.46,
				cf(10.3, y, 10.3),
				C.STEEL_DARK,
				Enum.Material.Metal
			)
		)
	end

	-- Billboard over the right edge, lit from below.
	local board = Kit.group(ctx, "Billboard")
	for _, z in { 3, 8 } do
		Kit.box(
			board,
			"Post",
			Vector3.new(0.25, 4.5, 0.25),
			cf(HALF + 0.9, 2.25, z),
			C.STEEL_DARK,
			Enum.Material.Metal
		)
	end
	local panel = Kit.box(
		board,
		"Panel",
		Vector3.new(0.2, 2.2, 6.4),
		cf(HALF + 0.9, 4.4, 5.5),
		C.TOWER,
		Enum.Material.Metal
	)
	Kit.decor(panel)
	Kit.text(
		panel,
		Enum.NormalId.Left,
		if ctx.side == 1 then "DEAGLE COLA" else "NIGHT DUELS",
		if ctx.side == 1 then C.PINK else C.CYAN
	)
	local strip = Kit.neon(
		board,
		"Strip",
		Vector3.new(0.1, 0.1, 6.4),
		cf(HALF + 0.75, 3.25, 5.5),
		if ctx.side == 1 then C.PINK else C.CYAN
	)
	Kit.light(strip, if ctx.side == 1 then C.PINK else C.CYAN, 1.2, 16)

	-- Antenna with a red light at the back corner.
	local mast = Kit.group(ctx, "Antenna")
	Kit.decor(Kit.cylUp(mast, "Mast", 6, 0.15, cf(-12, 3, 12), C.STEEL, Enum.Material.Metal))
	local beacon = Kit.neon(mast, "Beacon", Vector3.new(0.3, 0.3, 0.3), cf(-12, 6.1, 12), C.RED)
	beacon.Shape = Enum.PartType.Ball

	-- Roof lamps on short posts so the roof reads clearly at night.
	for _, p in { { 4, 12.4 }, { -3, 12.4 }, { 12.4, 1 }, { -12.4, 2.5 } } do
		local lamp = Kit.group(ctx, "RoofLamp")
		Kit.decor(
			Kit.box(
				lamp,
				"Post",
				Vector3.new(0.12, 2.2, 0.12),
				cf(p[1], 2.1, p[2]),
				C.STEEL_DARK,
				Enum.Material.Metal
			)
		)
		local bulb =
			Kit.neon(lamp, "Bulb", Vector3.new(0.4, 0.25, 0.4), cf(p[1], 3.3, p[2]), C.LAMP)
		Kit.light(bulb, C.LAMP, 2, 20)
	end
end

return {
	id = "Rooftop",
	half = Vector2.new(HALF, HALF),
	spawnZ = 11,
	lighting = {
		clockTime = 0.5,
		brightness = 0.8,
		exposure = 0.15,
		ambient = Color3.fromRGB(78, 86, 118),
		outdoorAmbient = Color3.fromRGB(92, 100, 136),
		saturation = 0.12,
		contrast = 0.1,
		tint = Color3.fromRGB(228, 234, 255),
	},
	layout = {
		{ kind = "ac", x = 4.5, z = 5.5, yaw = 0 },
		{ kind = "ac", x = 7.6, z = 1.8, yaw = 90 },
		{ kind = "vent", x = -3.4, z = 2.2, yaw = 30 },
		{ kind = "vent", x = 1.5, z = 9.2, yaw = 160 },
		{ kind = "crates", x = -4.2, z = 10.2, levels = 1, size = 1 },
		{ kind = "barrel", x = -11.6, z = 4.6, color = Color3.fromRGB(58, 120, 190) },
	},
	pieces = { ac = ac, vent = vent },
	shared = shared,
	half_ = half,
} :: MapBuilder.MapDef
