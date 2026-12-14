--!strict
-- RANKED ARENA: a clean competition arena in a small stadium. Smooth
-- concrete cover blocks with team-colour stripes (red half / blue half),
-- a raised platform in the middle, stands and floodlights all around.
-- Made to be read at a glance: light floor, solid shapes, nothing noisy.
--
-- One half (spawn at +Z):
--
--   centre:  platform 1 m high with ramps toward each spawn and two low
--            walls on top -> height, open to both sides
--   middle:  tall pillar, medium wall and low walls at different angles
--   sides:   long lanes along the walls with a corner block and low walls
--   spawn:   medium wall in front of the spawn pad

local Kit = require(script.Parent.Kit)
local MapBuilder = require(script.Parent.MapBuilder)

local cf = Kit.cf

local HALF = 13
local WALL_H = 4

local C = {
	FLOOR = Color3.fromRGB(206, 208, 214),
	LINE = Color3.fromRGB(176, 178, 186),
	BLOCK = Color3.fromRGB(236, 236, 240),
	BLOCK_DARK = Color3.fromRGB(150, 152, 160),
	WALL = Color3.fromRGB(226, 226, 232),
	STAND = Color3.fromRGB(70, 74, 86),
	SEAT_A = Color3.fromRGB(200, 60, 70),
	SEAT_B = Color3.fromRGB(60, 110, 200),
	STEEL = Color3.fromRGB(60, 64, 74),
	LIGHT = Color3.fromRGB(255, 250, 236),
	GOLD = Color3.fromRGB(250, 200, 60),
}

local TEAM = { Color3.fromRGB(226, 52, 64), Color3.fromRGB(52, 120, 230) }

local function team(ctx: Kit.Ctx): Color3
	return TEAM[ctx.side]
end

-- A concrete block with a team stripe near the top.
local function block(ctx: Kit.Ctx, name: string, size: Vector3, base: CFrame)
	local g = Kit.group(ctx, name)
	Kit.box(g, name, size, base * CFrame.new(0, size.Y / 2, 0), C.BLOCK, Enum.Material.Concrete)
	Kit.decor(
		Kit.box(
			g,
			"Cap",
			Vector3.new(size.X + 0.06, 0.12, size.Z + 0.06),
			base * CFrame.new(0, size.Y - 0.06, 0),
			C.BLOCK_DARK,
			Enum.Material.Concrete
		)
	)
	local stripe = Kit.box(
		g,
		"Stripe",
		Vector3.new(size.X + 0.04, 0.14, size.Z + 0.04),
		base * CFrame.new(0, size.Y - 0.32, 0),
		team(ctx),
		Enum.Material.SmoothPlastic
	)
	Kit.decor(stripe)
	Kit.decor(
		Kit.box(
			g,
			"Base",
			Vector3.new(size.X + 0.08, 0.15, size.Z + 0.08),
			base * CFrame.new(0, 0.075, 0),
			C.BLOCK_DARK,
			Enum.Material.Concrete
		)
	)
end

local function pillar(ctx: Kit.Ctx, piece: Kit.Piece)
	block(ctx, "Pillar", Vector3.new(1.3, 3, 1.3), cf(piece.x, 0, piece.z, piece.yaw))
end

local function midWall(ctx: Kit.Ctx, piece: Kit.Piece)
	block(
		ctx,
		"MidWall",
		Vector3.new(piece.length or 3, 1.6, 0.6),
		cf(piece.x, 0, piece.z, piece.yaw)
	)
end

local function lowWall(ctx: Kit.Ctx, piece: Kit.Piece)
	block(
		ctx,
		"LowWall",
		Vector3.new(piece.length or 2.4, 1, 0.6),
		cf(piece.x, 0, piece.z, piece.yaw)
	)
end

-- L-shaped tall corner block.
local function corner(ctx: Kit.Ctx, piece: Kit.Piece)
	local base = cf(piece.x, 0, piece.z, piece.yaw)
	block(ctx, "Corner", Vector3.new(2.6, 2.6, 0.7), base)
	block(ctx, "Corner", Vector3.new(0.7, 2.6, 1.9), base * CFrame.new(-0.95, 0, 1.3))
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
	for i = -6, 6 do
		Kit.decor(
			Kit.box(g, "LineX", Vector3.new(0.04, 0.01, HALF * 2), cf(i * 2, 0.005, 0), C.LINE)
		)
		Kit.decor(
			Kit.box(g, "LineZ", Vector3.new(HALF * 2, 0.01, 0.04), cf(0, 0.005, i * 2), C.LINE)
		)
	end
	Kit.box(g, "Outside", Vector3.new(90, 1, 90), cf(0, -0.6, 0), C.STAND, Enum.Material.Concrete)

	-- Centre platform with ramps toward both spawns and low walls on top.
	local p = Kit.group(ctx, "Platform")
	Kit.box(p, "Platform", Vector3.new(5, 1, 5), cf(0, 0.5, 0), C.BLOCK, Enum.Material.Concrete)
	Kit.decor(
		Kit.box(
			p,
			"Edge",
			Vector3.new(5.08, 0.1, 5.08),
			cf(0, 0.95, 0),
			C.GOLD,
			Enum.Material.SmoothPlastic
		)
	)
	-- Each half's ramp and wall in its own team colour.
	for _, side in { p, Kit.flipped(p) } do
		Kit.wedge(
			side,
			"Ramp",
			Vector3.new(2, 1, 2.6),
			cf(0, 0.5, 3.8, 180),
			C.BLOCK,
			Enum.Material.Concrete
		)
		block(side, "PlatformWall", Vector3.new(0.5, 0.9, 2.6), cf(2.2, 1, 0.8))
	end
	local emblem =
		Kit.cylUp(p, "Emblem", 0.02, 2.2, cf(0, 1.01, 0), C.GOLD, Enum.Material.SmoothPlastic)
	Kit.decor(emblem)
end

local function half(ctx: Kit.Ctx)
	local colour = team(ctx)

	-- Arena walls with a team-colour light strip.
	local walls = Kit.group(ctx, "Walls")
	Kit.box(
		walls,
		"Back",
		Vector3.new(HALF * 2 + 1.2, WALL_H, 0.6),
		cf(0, WALL_H / 2, HALF + 0.3),
		C.WALL,
		Enum.Material.Concrete
	)
	Kit.neon(
		walls,
		"Strip",
		Vector3.new(HALF * 2 + 1.2, 0.15, 0.05),
		cf(0, 1.2, HALF - 0.02),
		colour
	)
	for _, x in { HALF + 0.3, -HALF - 0.3 } do
		Kit.box(
			walls,
			"Side",
			Vector3.new(0.6, WALL_H, HALF),
			cf(x, WALL_H / 2, HALF / 2),
			C.WALL,
			Enum.Material.Concrete
		)
		Kit.neon(
			walls,
			"Strip",
			Vector3.new(0.05, 0.15, HALF),
			cf(x - math.sign(x) * 0.32, 1.2, HALF / 2),
			colour
		)
	end
	local banner = Kit.box(
		walls,
		"Banner",
		Vector3.new(8, 1.3, 0.1),
		cf(0, 2.8, HALF - 0.05),
		colour,
		Enum.Material.Fabric
	)
	Kit.decor(banner)
	Kit.text(banner, Enum.NormalId.Front, "RANKED", C.LIGHT)

	-- Spawn pad.
	local pad =
		Kit.cylUp(ctx, "SpawnPad", 0.04, 2.6, cf(0, 0.02, 11), colour, Enum.Material.SmoothPlastic)
	Kit.decor(pad)

	-- Stands behind the walls (scenery), stepping up and away.
	local stands = Kit.group(ctx, "Stands")
	for row = 0, 5 do
		local y = WALL_H + row * 0.6
		local d = HALF + 1.2 + row * 0.9
		Kit.decor(
			Kit.box(
				stands,
				"Step",
				Vector3.new(HALF * 2 + 4 + row * 2, 0.6, 0.9),
				cf(0, y - 0.3, d),
				C.STAND,
				Enum.Material.Concrete
			)
		)
		Kit.decor(
			Kit.box(
				stands,
				"Seats",
				Vector3.new(HALF * 2 + 3 + row * 2, 0.35, 0.4),
				cf(0, y + 0.17, d + 0.1),
				if row % 2 == 0 then C.SEAT_A else C.SEAT_B,
				Enum.Material.Plastic
			)
		)
		for _, x in { -1, 1 } do
			Kit.decor(
				Kit.box(
					stands,
					"SideStep",
					Vector3.new(0.9, 0.6, HALF + 2),
					cf(x * d, y - 0.3, HALF / 2 - 1),
					C.STAND,
					Enum.Material.Concrete
				)
			)
		end
	end

	-- Floodlight tower in the back corner.
	local tower = Kit.group(ctx, "Floodlight")
	Kit.decor(
		Kit.box(
			tower,
			"Mast",
			Vector3.new(0.4, 12, 0.4),
			cf(14.5, 6, 14.5),
			C.STEEL,
			Enum.Material.Metal
		)
	)
	local panel = Kit.neon(
		tower,
		"Lights",
		Vector3.new(2.6, 1.6, 0.2),
		cf(14.5, 12.4, 14.5, 45) * CFrame.Angles(math.rad(-25), 0, 0),
		C.LIGHT
	)
	Kit.light(panel, C.LIGHT, 1.2, 40)
end

return {
	id = "Ranked",
	half = Vector2.new(HALF, HALF),
	spawnZ = 11,
	lighting = {
		clockTime = 15,
		brightness = 1.5,
		exposure = -0.15,
		ambient = Color3.fromRGB(100, 100, 108),
		outdoorAmbient = Color3.fromRGB(128, 128, 138),
		saturation = 0.05,
		contrast = 0.1,
		tint = Color3.fromRGB(250, 250, 255),
	},
	layout = {
		{ kind = "midWall", x = 0, z = 8.4, length = 3.2 },
		{ kind = "pillar", x = 5, z = 4.6 },
		{ kind = "midWall", x = -3.8, z = 5.6, yaw = 15 },
		{ kind = "lowWall", x = 3.6, z = 8.6, yaw = -25 },
		{ kind = "corner", x = 9.4, z = 2.2 },
		{ kind = "lowWall", x = -9.2, z = 1.6, yaw = 90 },
		{ kind = "midWall", x = -9.8, z = 9.4, yaw = 90, length = 2.6 },
		{ kind = "lowWall", x = 10.8, z = 8.8, length = 2 },
	},
	pieces = { pillar = pillar, midWall = midWall, lowWall = lowWall, corner = corner },
	shared = shared,
	half_ = half,
} :: MapBuilder.MapDef
