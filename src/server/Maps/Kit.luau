--!strict
-- Building kit for the arena maps.
--
-- Every size and position is in METRES in the map's own space: the centre
-- of the map at ground level is (0, 0, 0), spawn 1 is at +Z, spawn 2 at -Z.
-- 1 m = 3 studs, so a Roblox character is about 1.75 m tall.
--
-- Maps are point-symmetric: a map describes ONE half (side 1) and the
-- builder builds it a second time turned 180 degrees around the centre
-- (Kit.flipped), so both players get exactly the same map.
--
-- Style: chunky cartoon shapes and bright-but-not-loud colours, with real
-- Roblox materials (brick, planks, metal, concrete...) so you can tell
-- what things are made of. Not realistic.
--
-- Parts that are only decoration (Kit.decor) do not block players or
-- bullets; everything else is solid cover.

local Build = require(script.Parent.Parent.World.Build)

local Kit = {}

local M = 3 -- studs per metre
Kit.M = M

export type Ctx = {
	model: Model, -- the whole map
	parent: Instance, -- where new parts go
	origin: CFrame, -- world CFrame of this half's (0, 0, 0)
	side: number, -- 1 or 2 (which half is being built)
}

export type Piece = {
	kind: string,
	x: number,
	z: number,
	y: number?,
	yaw: number?, -- degrees
	color: Color3?,
	size: number?,
	levels: number?,
	length: number?,
}

local WOOD = Color3.fromRGB(198, 140, 86)
local WOOD_DARK = Color3.fromRGB(120, 78, 46)
local METAL_DARK = Color3.fromRGB(70, 74, 84)

---------------------------------------------------------------- frames

function Kit.new(model: Model, centre: Vector3): Ctx
	return { model = model, parent = model, origin = CFrame.new(centre), side = 1 }
end

-- The same map turned 180 degrees: build the other half with this.
function Kit.flipped(ctx: Ctx): Ctx
	return {
		model = ctx.model,
		parent = ctx.parent,
		origin = ctx.origin * CFrame.Angles(0, math.pi, 0),
		side = if ctx.side == 1 then 2 else 1,
	}
end

-- New parts go into a sub-model called `name`.
function Kit.group(ctx: Ctx, name: string): Ctx
	local group = Instance.new("Model")
	group.Name = name
	group.Parent = ctx.parent
	return { model = ctx.model, parent = group, origin = ctx.origin, side = ctx.side }
end

-- A local frame in metres, turned `yaw` degrees around Y.
function Kit.cf(x: number, y: number, z: number, yaw: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- Local metres -> world studs.
function Kit.world(ctx: Ctx, cf: CFrame): CFrame
	return ctx.origin * (CFrame.new(cf.Position * M) * cf.Rotation)
end

---------------------------------------------------------------- primitives

function Kit.box(
	ctx: Ctx,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	return Build.block(ctx.parent, name, size * M, Kit.world(ctx, cf), color, material)
end

-- Roblox WedgePart: the slope faces the front (-Z) and up, so it is low at
-- -Z and tall at +Z.
function Kit.wedge(
	ctx: Ctx,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size * M
	w.CFrame = Kit.world(ctx, cf)
	w.Color = color
	w.Material = material or Enum.Material.SmoothPlastic
	w.Parent = ctx.parent
	return w
end

-- Cylinder lying along the frame's X axis.
function Kit.cyl(
	ctx: Ctx,
	name: string,
	length: number,
	d: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Kit.box(ctx, name, Vector3.new(length, d, d), cf, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Standing cylinder; `cf` is its centre.
function Kit.cylUp(
	ctx: Ctx,
	name: string,
	height: number,
	d: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	return Kit.cyl(ctx, name, height, d, cf * CFrame.Angles(0, 0, math.rad(90)), color, material)
end

function Kit.ball(
	ctx: Ctx,
	name: string,
	d: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Kit.box(ctx, name, Vector3.new(d, d, d), cf, color, material)
	p.Shape = Enum.PartType.Ball
	return p
end

function Kit.neon(ctx: Ctx, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Kit.box(ctx, name, size, cf, color, Enum.Material.Neon)
	p.CastShadow = false
	Kit.decor(p)
	return p
end

-- Decoration only: players walk through it and bullets fly through it.
function Kit.decor<T>(p: T): T
	local part = p :: any
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return p
end

function Kit.decorAll(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			Kit.decor(d)
		end
	end
end

-- Solid for players but invisible (ramps under stairs, map edges).
function Kit.invisible(ctx: Ctx, name: string, size: Vector3, cf: CFrame): Part
	local p = Kit.box(ctx, name, size, cf, Color3.new(1, 1, 1))
	p.Transparency = 1
	p.CastShadow = false
	p.CanQuery = false
	return p
end

function Kit.light(part: BasePart, color: Color3, brightness: number, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = part
	return light
end

function Kit.text(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	Build.text(part, face, text, { color = color, tracking = 1 })
end

-- Tags a model for the client animation (FarmController): Sway, Spin, ...
-- `pivot` is the local point it moves around.
function Kit.anim(ctx: Ctx, model: Model, kind: string, pivot: CFrame, amp: number, speed: number)
	model:SetAttribute("Anim", kind)
	model:SetAttribute("AnimBase", Kit.world(ctx, pivot))
	model:SetAttribute("Amp", amp)
	model:SetAttribute("Speed", speed)
end

export type Opening = {
	at: number, -- centre along the wall, metres from the wall's middle
	width: number,
	bottom: number,
	top: number,
	glass: boolean?,
}

-- A wall with door/window holes (see Build.wall), in metres. `cf` is the
-- centre of the wall's bottom edge; the wall runs along cf's X axis.
function Kit.wall(
	ctx: Ctx,
	cf: CFrame,
	length: number,
	height: number,
	thickness: number,
	openings: { Opening },
	color: Color3,
	material: Enum.Material,
	trim: Color3?
)
	local studs = {}
	for _, o in openings do
		table.insert(studs, {
			at = o.at * M,
			width = o.width * M,
			bottom = o.bottom * M,
			top = o.top * M,
			glass = o.glass,
		})
	end
	Build.wall(ctx.parent, Kit.world(ctx, cf), length * M, height * M, thickness * M, studs, {
		color = color,
		material = material,
		trim = trim,
	})
end

---------------------------------------------------------------- map frame

-- Spawn marker for this half (SpawnIndex = side), facing the centre.
function Kit.spawn(ctx: Ctx, x: number, z: number)
	local marker = Kit.box(
		ctx,
		`Spawn{ctx.side}`,
		Vector3.new(1.2, 0.05, 1.2),
		Kit.cf(x, 0.03, z),
		Color3.new(1, 1, 1)
	)
	marker.CFrame = CFrame.lookAt(marker.Position, Kit.world(ctx, CFrame.new(0, 0.03, 0)).Position)
	marker.Transparency = 1
	Kit.decor(marker)
	marker:SetAttribute("SpawnIndex", ctx.side)
end

-- Invisible walls around the play area so nobody falls off or wanders out.
-- Call once (not per half).
function Kit.boundary(ctx: Ctx, halfX: number, halfZ: number, height: number)
	local t = 1
	local sizes = {
		Vector3.new(halfX * 2 + 2 * t, height, t),
		Vector3.new(halfX * 2 + 2 * t, height, t),
		Vector3.new(t, height, halfZ * 2),
		Vector3.new(t, height, halfZ * 2),
	}
	local frames = {
		Kit.cf(0, height / 2, halfZ + t / 2),
		Kit.cf(0, height / 2, -halfZ - t / 2),
		Kit.cf(halfX + t / 2, height / 2, 0),
		Kit.cf(-halfX - t / 2, height / 2, 0),
	}
	for i, size in sizes do
		Kit.invisible(ctx, "Boundary", size, frames[i])
	end
end

---------------------------------------------------------------- pieces

-- Wooden crate with darker bands; size in metres (cube).
function Kit.crate(ctx: Ctx, cf: CFrame, size: number, color: Color3?): Model
	local g = Kit.group(ctx, "Crate")
	local s = size
	Kit.box(
		g,
		"Crate",
		Vector3.new(s, s, s),
		cf * CFrame.new(0, s / 2, 0),
		color or WOOD,
		Enum.Material.WoodPlanks
	)
	for _, y in { 0.06, s - 0.06 } do
		Kit.decor(
			Kit.box(
				g,
				"Band",
				Vector3.new(s + 0.04, 0.12, s + 0.04),
				cf * CFrame.new(0, y, 0),
				WOOD_DARK,
				Enum.Material.Wood
			)
		)
	end
	-- A diagonal brace on two faces.
	for _, z in { -1, 1 } do
		Kit.decor(
			Kit.box(
				g,
				"Brace",
				Vector3.new(s * 1.2, 0.1, 0.03),
				cf * CFrame.new(0, s / 2, z * (s / 2 + 0.015)) * CFrame.Angles(0, 0, math.rad(42)),
				WOOD_DARK,
				Enum.Material.Wood
			)
		)
	end
	return g.parent :: Model
end

-- Crates stacked `levels` high, each a little turned.
function Kit.crateStack(ctx: Ctx, cf: CFrame, levels: number, size: number)
	local y = 0
	for i = 1, levels do
		local s = size * (1 - (i - 1) * 0.12)
		Kit.crate(ctx, cf * CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad((i - 1) * 9), 0), s)
		y += s
	end
end

-- Metal barrel with rims.
function Kit.barrel(ctx: Ctx, cf: CFrame, color: Color3)
	local g = Kit.group(ctx, "Barrel")
	local h, d = 1.15, 0.8
	Kit.cylUp(g, "Barrel", h, d, cf * CFrame.new(0, h / 2, 0), color, Enum.Material.Metal)
	for _, y in { 0.2, h - 0.2 } do
		Kit.decor(
			Kit.cylUp(
				g,
				"Rim",
				0.06,
				d + 0.05,
				cf * CFrame.new(0, y, 0),
				METAL_DARK,
				Enum.Material.Metal
			)
		)
	end
	Kit.decor(
		Kit.cylUp(
			g,
			"Lid",
			0.03,
			d - 0.1,
			cf * CFrame.new(0, h + 0.01, 0),
			METAL_DARK,
			Enum.Material.DiamondPlate
		)
	)
end

-- Shipping container (6 x 2.6 x 2.4 m), ribbed sides, doors at +X.
function Kit.container(ctx: Ctx, cf: CFrame, color: Color3)
	local g = Kit.group(ctx, "Container")
	local L, H, W = 6, 2.6, 2.4
	Kit.box(
		g,
		"Body",
		Vector3.new(L, H, W),
		cf * CFrame.new(0, H / 2, 0),
		color,
		Enum.Material.Metal
	)
	local rib = color:Lerp(Color3.new(0, 0, 0), 0.18)
	for i = -5, 5 do
		for _, z in { -1, 1 } do
			Kit.decor(
				Kit.box(
					g,
					"Rib",
					Vector3.new(0.12, H - 0.3, 0.06),
					cf * CFrame.new(i * 0.5, H / 2, z * (W / 2 + 0.03)),
					rib,
					Enum.Material.Metal
				)
			)
		end
	end
	-- Corner posts and the door bars.
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			Kit.decor(
				Kit.box(
					g,
					"Corner",
					Vector3.new(0.18, H + 0.04, 0.18),
					cf * CFrame.new(x * (L / 2 - 0.05), H / 2, z * (W / 2 - 0.05)),
					rib,
					Enum.Material.Metal
				)
			)
		end
	end
	for _, z in { -0.6, -0.2, 0.2, 0.6 } do
		Kit.decor(
			Kit.box(
				g,
				"DoorBar",
				Vector3.new(0.06, H - 0.4, 0.06),
				cf * CFrame.new(L / 2 + 0.03, H / 2, z),
				METAL_DARK,
				Enum.Material.Metal
			)
		)
	end
end

-- Steps from `cf` (bottom of the first step) going up along local -Z.
-- The steps are visual; an invisible ramp underneath makes walking smooth.
function Kit.stairs(
	ctx: Ctx,
	cf: CFrame,
	rise: number,
	width: number,
	color: Color3,
	material: Enum.Material
)
	local g = Kit.group(ctx, "Stairs")
	local stepRise, stepRun = 0.3, 0.35
	local count = math.ceil(rise / stepRise)
	local h = rise / count
	for i = 1, count do
		local step = Kit.box(
			g,
			"Step",
			Vector3.new(width, h * i, stepRun),
			cf * CFrame.new(0, h * i / 2, -(i - 0.5) * stepRun),
			color,
			material
		)
		step.CanCollide = false
	end
	local run = count * stepRun
	-- Turned around so it is tall at the top of the stairs (-Z).
	local ramp = Kit.wedge(
		g,
		"Ramp",
		Vector3.new(width, rise, run),
		cf * CFrame.new(0, rise / 2, -run / 2) * CFrame.Angles(0, math.pi, 0),
		color
	)
	ramp.Transparency = 1
	ramp.CanQuery = false
	ramp.CastShadow = false
end

-- A simple railing from a to b (local metres, at height y).
function Kit.railing(ctx: Ctx, a: Vector3, b: Vector3, height: number, color: Color3)
	local g = Kit.group(ctx, "Railing")
	local d = b - a
	local length = d.Magnitude
	local base = CFrame.lookAt(a, b) * CFrame.new(0, 0, -length / 2)
	Kit.box(
		g,
		"Rail",
		Vector3.new(0.08, 0.08, length),
		base * CFrame.new(0, height, 0),
		color,
		Enum.Material.Metal
	)
	Kit.decor(
		Kit.box(
			g,
			"MidRail",
			Vector3.new(0.05, 0.05, length),
			base * CFrame.new(0, height / 2, 0),
			color,
			Enum.Material.Metal
		)
	)
	local posts = math.max(1, math.floor(length / 1.5))
	for i = 0, posts do
		local z = -length / 2 + length * i / posts
		Kit.box(
			g,
			"Post",
			Vector3.new(0.08, height, 0.08),
			base * CFrame.new(0, height / 2, z),
			color,
			Enum.Material.Metal
		)
	end
end

-- Hanging lamp: cord, shade and a glowing bulb with light.
function Kit.lamp(ctx: Ctx, cf: CFrame, drop: number, color: Color3, glow: Color3, range: number)
	local g = Kit.group(ctx, "Lamp")
	Kit.decor(
		Kit.box(
			g,
			"Cord",
			Vector3.new(0.04, drop, 0.04),
			cf * CFrame.new(0, -drop / 2, 0),
			METAL_DARK
		)
	)
	Kit.decor(
		Kit.cylUp(
			g,
			"Shade",
			0.25,
			0.7,
			cf * CFrame.new(0, -drop - 0.1, 0),
			color,
			Enum.Material.Metal
		)
	)
	local bulb = Kit.neon(
		g,
		"Bulb",
		Vector3.new(0.25, 0.25, 0.25),
		cf * CFrame.new(0, -drop - 0.28, 0),
		glow
	)
	bulb.Shape = Enum.PartType.Ball
	Kit.light(bulb, glow, 1.6, range)
end

-- Places one data-driven piece (see Piece). Unknown kinds are an error so
-- typos show up in the Output window.
function Kit.place(ctx: Ctx, piece: Piece, custom: { [string]: (Ctx, Piece) -> () }?)
	local cf = Kit.cf(piece.x, piece.y or 0, piece.z, piece.yaw)
	local own = custom and custom[piece.kind]
	if own then
		own(ctx, piece)
	elseif piece.kind == "crate" then
		Kit.crate(ctx, cf, piece.size or 1.1, piece.color)
	elseif piece.kind == "crates" then
		Kit.crateStack(ctx, cf, piece.levels or 2, piece.size or 1.1)
	elseif piece.kind == "barrel" then
		Kit.barrel(ctx, cf, piece.color or Color3.fromRGB(214, 64, 52))
	elseif piece.kind == "container" then
		Kit.container(ctx, cf, piece.color or Color3.fromRGB(232, 120, 48))
	else
		error(`unknown map piece kind "{piece.kind}"`)
	end
end

return Kit
