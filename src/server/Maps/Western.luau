--!strict
-- WESTERN STREET: a dusty cartoon frontier street at golden hour. Wooden
-- false-front buildings in faded paint, plank porches, a covered wagon in
-- the middle of the street.
--
-- One half (spawn at the town gate, +Z end of the street):
--
--   centre:  covered wagon across the street (tall cover, blocks the
--            straight long shot from gate to gate)
--   right:   two-storey SALOON with a balcony 3 m up, outside stairs at
--            its front end -> height; the other half's saloon is on the
--            opposite side, so each balcony is covered by the other
--   left:    GENERAL STORE and SHERIFF with a raised porch
--   street:  water trough and hay (low), kegs and crates (medium)

local Kit = require(script.Parent.Kit)
local MapBuilder = require(script.Parent.MapBuilder)

local cf = Kit.cf

local HALF_X = 13
local HALF_Z = 13
local FRONT = 10 -- building fronts, metres from the street's centre line

local C = {
	SAND = Color3.fromRGB(222, 184, 128),
	STREET = Color3.fromRGB(196, 150, 100),
	RUT = Color3.fromRGB(176, 132, 88),
	MESA = Color3.fromRGB(206, 120, 76),
	MESA_TOP = Color3.fromRGB(226, 150, 96),
	SALOON = Color3.fromRGB(184, 84, 62),
	STORE = Color3.fromRGB(84, 146, 164),
	SHERIFF = Color3.fromRGB(214, 168, 74),
	TRIM = Color3.fromRGB(244, 232, 206),
	PLANK = Color3.fromRGB(170, 118, 72),
	PLANK_DARK = Color3.fromRGB(116, 76, 46),
	ROOF = Color3.fromRGB(110, 84, 70),
	DOOR = Color3.fromRGB(96, 60, 38),
	GLASS = Color3.fromRGB(64, 84, 110),
	CANVAS = Color3.fromRGB(242, 234, 214),
	WAGON = Color3.fromRGB(150, 70, 52),
	HAY = Color3.fromRGB(240, 200, 92),
	WATER = Color3.fromRGB(86, 160, 200),
	IRON = Color3.fromRGB(64, 60, 58),
	CACTUS = Color3.fromRGB(86, 156, 88),
	STAR = Color3.fromRGB(250, 206, 60),
}

---------------------------------------------------------------- pieces

local function trough(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "Trough")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	local L = piece.length or 2.2
	Kit.box(
		g,
		"Trough",
		Vector3.new(L, 0.75, 0.8),
		base * CFrame.new(0, 0.375, 0),
		C.PLANK,
		Enum.Material.WoodPlanks
	)
	Kit.decor(
		Kit.box(
			g,
			"Water",
			Vector3.new(L - 0.2, 0.05, 0.6),
			base * CFrame.new(0, 0.7, 0),
			C.WATER,
			Enum.Material.Glass
		)
	)
	for _, x in { -L / 2 + 0.1, L / 2 - 0.1 } do
		Kit.decor(
			Kit.box(
				g,
				"Band",
				Vector3.new(0.08, 0.77, 0.82),
				base * CFrame.new(x, 0.385, 0),
				C.IRON,
				Enum.Material.Metal
			)
		)
	end
end

local function hay(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "Hay")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	for i = 1, piece.levels or 1 do
		Kit.box(
			g,
			"Bale",
			Vector3.new(1.3, 0.7, 0.8),
			base * CFrame.new(0, 0.35 + (i - 1) * 0.7, 0) * CFrame.Angles(0, math.rad(i * 12), 0),
			C.HAY,
			Enum.Material.Fabric
		)
		Kit.decor(
			Kit.box(
				g,
				"Twine",
				Vector3.new(0.05, 0.72, 0.82),
				base * CFrame.new(0.3, 0.35 + (i - 1) * 0.7, 0),
				C.PLANK_DARK
			)
		)
	end
end

local function keg(ctx: Kit.Ctx, piece: Kit.Piece)
	local g = Kit.group(ctx, "Keg")
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	Kit.cylUp(g, "Keg", 1.1, 0.8, base * CFrame.new(0, 0.55, 0), C.PLANK, Enum.Material.WoodPlanks)
	for _, y in { 0.2, 0.9 } do
		Kit.decor(
			Kit.cylUp(
				g,
				"Hoop",
				0.06,
				0.84,
				base * CFrame.new(0, y, 0),
				C.IRON,
				Enum.Material.Metal
			)
		)
	end
end

-- A wooden porch (raised deck + posts + awning) along a building front.
local function porch(ctx: Kit.Ctx, z0: number, z1: number, x: number, deep: number, roofY: number)
	local g = Kit.group(ctx, "Porch")
	local L = z1 - z0
	local zc = (z0 + z1) / 2
	local dir = if x > 0 then -1 else 1 -- towards the street
	local xc = x + dir * deep / 2
	Kit.box(
		g,
		"Deck",
		Vector3.new(deep, 0.35, L),
		cf(xc, 0.175, zc),
		C.PLANK,
		Enum.Material.WoodPlanks
	)
	Kit.box(
		g,
		"Awning",
		Vector3.new(deep + 0.3, 0.15, L + 0.2),
		cf(xc, roofY, zc),
		C.ROOF,
		Enum.Material.WoodPlanks
	)
	local posts = math.max(2, math.floor(L / 2.5) + 1)
	for i = 0, posts - 1 do
		local z = z0 + 0.2 + (L - 0.4) * i / (posts - 1)
		Kit.box(
			g,
			"Post",
			Vector3.new(0.2, roofY, 0.2),
			cf(x + dir * (deep - 0.15), roofY / 2, z),
			C.TRIM,
			Enum.Material.Wood
		)
	end
end

-- A false-front shop: front wall with door and windows, a taller painted
-- board on top with the name, and a closed body behind it.
local function building(
	ctx: Kit.Ctx,
	name: string,
	x: number,
	z0: number,
	z1: number,
	height: number,
	color: Color3,
	doors: { number }
)
	local g = Kit.group(ctx, name)
	local L = z1 - z0
	local zc = (z0 + z1) / 2
	local out = if x > 0 then 1 else -1 -- away from the street
	local yaw = if x > 0 then 90 else -90

	local openings: { Kit.Opening } = {}
	for _, d in doors do
		table.insert(openings, { at = d, width = 1.4, bottom = 0.35, top = 2.6 })
		for _, w in { -1.9, 1.9 } do
			if math.abs(d + w) < L / 2 - 0.8 then
				table.insert(
					openings,
					{ at = d + w, width = 1.2, bottom = 1.1, top = 2.3, glass = true }
				)
			end
		end
	end
	Kit.wall(
		g,
		cf(x, 0, zc, yaw),
		L,
		height,
		0.3,
		openings,
		color,
		Enum.Material.WoodPlanks,
		C.TRIM
	)

	-- Swing doors and dark interiors behind the openings.
	for _, d in doors do
		for _, s in { -1, 1 } do
			Kit.decor(
				Kit.box(
					g,
					"SwingDoor",
					Vector3.new(0.08, 1.1, 0.62),
					cf(x, 1.5, zc + d + s * 0.36),
					C.DOOR,
					Enum.Material.WoodPlanks
				)
			)
		end
	end
	Kit.box(
		g,
		"Body",
		Vector3.new(3, height - 0.2, L - 0.2),
		cf(x + out * 1.65, (height - 0.2) / 2, zc),
		C.PLANK_DARK,
		Enum.Material.WoodPlanks
	)
	Kit.box(
		g,
		"Roof",
		Vector3.new(3.4, 0.25, L),
		cf(x + out * 1.7, height - 0.1, zc),
		C.ROOF,
		Enum.Material.WoodPlanks
	)

	-- False front: the tall board with a stepped top and the name.
	Kit.box(
		g,
		"FalseFront",
		Vector3.new(0.3, 1.4, L),
		cf(x, height + 0.7, zc),
		color,
		Enum.Material.WoodPlanks
	)
	Kit.box(
		g,
		"FrontStep",
		Vector3.new(0.3, 0.6, L * 0.5),
		cf(x, height + 1.7, zc),
		color,
		Enum.Material.WoodPlanks
	)
	Kit.decor(
		Kit.box(
			g,
			"Cap",
			Vector3.new(0.4, 0.12, L * 0.5 + 0.1),
			cf(x, height + 2.05, zc),
			C.TRIM,
			Enum.Material.Wood
		)
	)
	Kit.decor(
		Kit.box(
			g,
			"Cornice",
			Vector3.new(0.45, 0.15, L + 0.1),
			cf(x, height + 1.45, zc),
			C.TRIM,
			Enum.Material.Wood
		)
	)
	local sign = Kit.box(
		g,
		"Sign",
		Vector3.new(0.1, 0.9, math.min(L - 1, 5)),
		cf(x - out * 0.2, height + 0.75, zc),
		C.TRIM,
		Enum.Material.Wood
	)
	Kit.decor(sign)
	Kit.text(
		sign,
		if x > 0 then Enum.NormalId.Left else Enum.NormalId.Right,
		string.upper(name),
		C.PLANK_DARK
	)
end

---------------------------------------------------------------- map

local function shared(ctx: Kit.Ctx)
	local g = Kit.group(ctx, "Ground")
	Kit.box(g, "Sand", Vector3.new(120, 1, 120), cf(0, -0.5, 0), C.SAND, Enum.Material.Sand)
	Kit.decor(
		Kit.box(
			g,
			"Street",
			Vector3.new(17, 0.04, 34),
			cf(0, 0.01, 0),
			C.STREET,
			Enum.Material.Ground
		)
	)
	for _, x in { -1.6, 1.6 } do
		Kit.decor(
			Kit.box(
				g,
				"Rut",
				Vector3.new(0.5, 0.05, 34),
				cf(x, 0.02, 0),
				C.RUT,
				Enum.Material.Ground
			)
		)
	end

	-- Mesas on the horizon (just scenery).
	local rng = Random.new(12)
	for i = 0, 9 do
		local angle = i / 10 * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local r = rng:NextNumber(45, 60)
		local w = rng:NextNumber(10, 18)
		local h = rng:NextNumber(5, 11)
		local base = cf(math.cos(angle) * r, h / 2, math.sin(angle) * r, rng:NextNumber(0, 90))
		Kit.decor(
			Kit.box(g, "Mesa", Vector3.new(w, h, w * 0.7), base, C.MESA, Enum.Material.Sandstone)
		)
		Kit.decor(
			Kit.box(
				g,
				"MesaTop",
				Vector3.new(w + 0.6, 0.6, w * 0.7 + 0.6),
				base * CFrame.new(0, h / 2, 0),
				C.MESA_TOP,
				Enum.Material.Sandstone
			)
		)
	end

	-- Covered wagon across the middle of the street.
	local w = Kit.group(ctx, "Wagon")
	local base = cf(0, 0, 0, 8)
	Kit.box(
		w,
		"Bed",
		Vector3.new(3.6, 0.9, 1.6),
		base * CFrame.new(0, 1.05, 0),
		C.WAGON,
		Enum.Material.WoodPlanks
	)
	Kit.cyl(w, "Canopy", 3.2, 1.6, base * CFrame.new(-0.1, 1.5, 0), C.CANVAS, Enum.Material.Fabric)
	for _, x in { -1.2, -0.1, 1.0 } do
		Kit.decor(
			Kit.cyl(
				w,
				"Hoop",
				0.08,
				1.66,
				base * CFrame.new(x, 1.5, 0),
				C.PLANK_DARK,
				Enum.Material.Wood
			)
		)
	end
	for _, x in { -1.2, 1.2 } do
		for _, z in { -0.9, 0.9 } do
			local wheel = Kit.cyl(
				w,
				"Wheel",
				0.12,
				1.15,
				base * CFrame.new(x, 0.58, z) * CFrame.Angles(0, math.rad(90), 0),
				C.PLANK_DARK,
				Enum.Material.Wood
			)
			Kit.decor(wheel)
			Kit.decor(
				Kit.cyl(
					w,
					"Hub",
					0.16,
					0.25,
					base * CFrame.new(x, 0.58, z) * CFrame.Angles(0, math.rad(90), 0),
					C.IRON,
					Enum.Material.Metal
				)
			)
		end
	end
	Kit.decor(
		Kit.box(
			w,
			"Tongue",
			Vector3.new(1.6, 0.1, 0.12),
			base * CFrame.new(2.5, 0.5, 0),
			C.PLANK_DARK,
			Enum.Material.Wood
		)
	)
end

local function half(ctx: Kit.Ctx)
	-- East: two-storey saloon with a balcony.
	building(ctx, "Saloon", FRONT, 3, 13, 6.2, C.SALOON, { 0 })
	porch(ctx, 3, 13, FRONT, 2.4, 2.9)
	local balcony = Kit.group(ctx, "Balcony")
	Kit.box(
		balcony,
		"Floor",
		Vector3.new(2.6, 0.2, 9.6),
		cf(FRONT - 1.3, 3.1, 8),
		C.PLANK,
		Enum.Material.WoodPlanks
	)
	-- Half-height plank wall at the far end (cover), rail on the rest.
	Kit.box(
		balcony,
		"Parapet",
		Vector3.new(0.12, 1, 3.6),
		cf(FRONT - 2.55, 3.7, 10.9),
		C.SALOON,
		Enum.Material.WoodPlanks
	)
	Kit.railing(
		balcony,
		Vector3.new(FRONT - 2.55, 3.2, 3.6),
		Vector3.new(FRONT - 2.55, 3.2, 9.1),
		1,
		C.TRIM
	)
	Kit.stairs(balcony, cf(FRONT - 1.1, 0, -0.3, 180), 3.2, 1.1, C.PLANK, Enum.Material.WoodPlanks)
	local hanging = Kit.group(ctx, "SaloonSign")
	local signBoard = Kit.box(
		hanging,
		"Board",
		Vector3.new(0.1, 0.7, 1.8),
		cf(FRONT - 2.4, 2.3, 4.2),
		C.TRIM,
		Enum.Material.WoodPlanks
	)
	Kit.decor(signBoard)
	Kit.text(signBoard, Enum.NormalId.Left, "DRINKS", C.SALOON)
	Kit.anim(ctx, hanging.parent :: Model, "Sway", cf(FRONT - 2.4, 2.7, 4.2), 4, 1.4)

	-- West: general store and the sheriff's office.
	building(ctx, "General Store", -FRONT, 1.2, 7.6, 4.2, C.STORE, { 0 })
	building(ctx, "Sheriff", -FRONT, 8, 13, 4.2, C.SHERIFF, { 0.4 })
	porch(ctx, 1.2, 13, -FRONT, 1.6, 2.8)
	local star = Kit.box(
		ctx,
		"Star",
		Vector3.new(0.1, 0.8, 0.8),
		cf(-FRONT + 0.2, 3.3, 10.9) * CFrame.Angles(math.rad(45), 0, 0),
		C.STAR,
		Enum.Material.Metal
	)
	Kit.decor(star)
	-- Hitching rail in front of the store.
	local rail = Kit.group(ctx, "HitchingRail")
	for _, z in { 2.4, 5.4 } do
		Kit.decor(
			Kit.box(
				rail,
				"Post",
				Vector3.new(0.15, 1, 0.15),
				cf(-7.8, 0.5, z),
				C.PLANK_DARK,
				Enum.Material.Wood
			)
		)
	end
	Kit.decor(
		Kit.box(
			rail,
			"Rail",
			Vector3.new(0.1, 0.1, 3.4),
			cf(-7.8, 0.95, 3.9),
			C.PLANK,
			Enum.Material.Wood
		)
	)

	-- Town gate behind the spawn.
	local gate = Kit.group(ctx, "Gate")
	for _, x in { -5, 5 } do
		Kit.box(
			gate,
			"Post",
			Vector3.new(0.4, 4.6, 0.4),
			cf(x, 2.3, 12.6),
			C.PLANK_DARK,
			Enum.Material.Wood
		)
	end
	Kit.decor(
		Kit.box(
			gate,
			"Beam",
			Vector3.new(10.8, 0.35, 0.35),
			cf(0, 4.4, 12.6),
			C.PLANK_DARK,
			Enum.Material.Wood
		)
	)
	local gateSign = Kit.box(
		gate,
		"Sign",
		Vector3.new(5, 0.9, 0.12),
		cf(0, 3.7, 12.6),
		C.TRIM,
		Enum.Material.WoodPlanks
	)
	Kit.decor(gateSign)
	Kit.text(gateSign, Enum.NormalId.Front, "DEAGLE GULCH", C.SALOON)

	-- Cacti outside the town (scenery).
	for _, p in { { -8, 16 }, { 7, 17.5 }, { 15.5, 6 }, { -16, 3 } } do
		local c = Kit.group(ctx, "Cactus")
		Kit.decor(
			Kit.cylUp(c, "Trunk", 2.6, 0.55, cf(p[1], 1.3, p[2]), C.CACTUS, Enum.Material.Grass)
		)
		Kit.decor(
			Kit.cylUp(c, "Arm", 0.9, 0.35, cf(p[1] + 0.5, 1.6, p[2]), C.CACTUS, Enum.Material.Grass)
		)
		Kit.decor(
			Kit.cyl(
				c,
				"Elbow",
				0.6,
				0.35,
				cf(p[1] + 0.3, 1.15, p[2]),
				C.CACTUS,
				Enum.Material.Grass
			)
		)
	end
end

return {
	id = "Western",
	half = Vector2.new(HALF_X, HALF_Z),
	spawnZ = 11,
	lighting = {
		clockTime = 16.9,
		brightness = 1.7,
		exposure = -0.15,
		ambient = Color3.fromRGB(110, 94, 80),
		outdoorAmbient = Color3.fromRGB(150, 128, 108),
		saturation = 0.1,
		contrast = 0.08,
		tint = Color3.fromRGB(255, 236, 212),
	},
	layout = {
		{ kind = "trough", x = -4, z = 5.5, length = 2.2 },
		{ kind = "hay", x = -6.3, z = 1.6, yaw = 20, levels = 2 },
		{ kind = "hay", x = 2.6, z = 9.4, yaw = -10, levels = 1 },
		{ kind = "keg", x = 4.6, z = 6.8 },
		{ kind = "keg", x = 5.3, z = 7.5 },
		{ kind = "crates", x = 5.8, z = 2.6, levels = 2, size = 1.1 },
		{ kind = "crate", x = -2.6, z = 8.8, size = 1 },
	},
	pieces = { trough = trough, hay = hay, keg = keg },
	shared = shared,
	half_ = half,
} :: MapBuilder.MapDef
