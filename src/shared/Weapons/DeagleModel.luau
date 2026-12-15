--!strict
-- An original Deagle-style hand cannon, built from parts.
--
-- Gun space: the origin is where the hand grips it, the barrel points along
-- -Z (forward) and the slide is on top (+Y). All sizes are in studs at
-- scale 1 (about 1.3 studs long, a bit oversized like most Roblox guns).
--
-- Every part is welded to a root part. Parts marked `onSlide` are welded to
-- the slide instead, so moving the slide's weld ("SlideWeld") racks them all.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)

local DeagleModel = {}

type Spec = {
	name: string,
	size: Vector3,
	at: CFrame, -- position + rotation in gun space
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	onSlide: boolean?,
}

local function deg(x: number): number
	return math.rad(x)
end

local GRIP_TILT = CFrame.Angles(deg(-16), 0, 0) -- grip leans back
local ALONG_Z = CFrame.Angles(0, deg(90), 0) -- turns a cylinder's axis to Z

local SLIDE_AT = CFrame.new(0, 0.3, -0.34)

local SPECS: { Spec } = {
	-- Slide (upper part, moves when racked)
	{
		name = "Slide",
		size = Vector3.new(0.2, 0.24, 1.2),
		at = SLIDE_AT,
		color = Palette.GUNMETAL,
		material = Enum.Material.Metal,
	},
	{
		name = "TopRib",
		size = Vector3.new(0.08, 0.035, 1.12),
		at = CFrame.new(0, 0.435, -0.36),
		color = Palette.GRAPHITE,
		onSlide = true,
	},
	{
		name = "AccentStripe",
		size = Vector3.new(0.21, 0.03, 0.72),
		at = CFrame.new(0, 0.245, -0.5),
		color = Palette.RED,
		onSlide = true,
	},
	{
		name = "EjectionPort",
		size = Vector3.new(0.02, 0.08, 0.24),
		at = CFrame.new(0.093, 0.35, -0.12),
		color = Palette.BLACK,
		onSlide = true,
	},
	{
		name = "MuzzleCrown",
		size = Vector3.new(0.02, 0.17, 0.17),
		at = CFrame.new(0, 0.3, -0.945) * ALONG_Z,
		color = Palette.GRAPHITE,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		onSlide = true,
	},
	{
		name = "Bore",
		size = Vector3.new(0.025, 0.1, 0.1),
		at = CFrame.new(0, 0.3, -0.952) * ALONG_Z,
		color = Palette.BLACK,
		shape = Enum.PartType.Cylinder,
		onSlide = true,
	},
	{
		name = "FrontSight",
		size = Vector3.new(0.04, 0.07, 0.06),
		at = CFrame.new(0, 0.46, -0.86),
		color = Palette.RED,
		material = Enum.Material.Neon,
		onSlide = true,
	},
	{
		name = "RearSight",
		size = Vector3.new(0.17, 0.07, 0.05),
		at = CFrame.new(0, 0.455, 0.2),
		color = Palette.BLACK,
		onSlide = true,
	},

	-- Frame (lower part)
	{
		name = "Frame",
		size = Vector3.new(0.18, 0.13, 0.94),
		at = CFrame.new(0, 0.125, -0.42),
		color = Palette.GRAPHITE,
		material = Enum.Material.Metal,
	},
	{
		name = "Rail",
		size = Vector3.new(0.14, 0.04, 0.32),
		at = CFrame.new(0, 0.045, -0.7),
		color = Palette.BLACK,
	},
	{
		name = "GuardBottom",
		size = Vector3.new(0.06, 0.035, 0.36),
		at = CFrame.new(0, -0.115, -0.27),
		color = Palette.GRAPHITE,
	},
	{
		name = "GuardFront",
		size = Vector3.new(0.06, 0.18, 0.035),
		at = CFrame.new(0, -0.035, -0.45),
		color = Palette.GRAPHITE,
	},
	{
		name = "Trigger",
		size = Vector3.new(0.035, 0.12, 0.035),
		at = CFrame.new(0, -0.01, -0.22) * CFrame.Angles(deg(12), 0, 0),
		color = Palette.RED,
	},
	{
		name = "Hammer",
		size = Vector3.new(0.06, 0.1, 0.06),
		at = CFrame.new(0, 0.3, 0.29) * CFrame.Angles(deg(-25), 0, 0),
		color = Palette.GRAPHITE,
		material = Enum.Material.Metal,
	},
	{
		name = "Beavertail",
		size = Vector3.new(0.17, 0.04, 0.12),
		at = CFrame.new(0, 0.17, 0.2),
		color = Palette.GRAPHITE,
	},

	-- Grip
	{
		name = "Grip",
		size = Vector3.new(0.18, 0.62, 0.3),
		at = CFrame.new(0, -0.12, 0.07) * GRIP_TILT,
		color = Palette.GRAPHITE,
	},
	{
		name = "GripPanelR",
		size = Vector3.new(0.02, 0.5, 0.25),
		at = CFrame.new(0.095, -0.13, 0.075) * GRIP_TILT,
		color = Palette.BLACK,
		material = Enum.Material.Rubber,
	},
	{
		name = "GripPanelL",
		size = Vector3.new(0.02, 0.5, 0.25),
		at = CFrame.new(-0.095, -0.13, 0.075) * GRIP_TILT,
		color = Palette.BLACK,
		material = Enum.Material.Rubber,
	},
	{
		name = "MedallionR",
		size = Vector3.new(0.02, 0.08, 0.08),
		at = CFrame.new(0.108, -0.04, 0.05),
		color = Palette.RED,
		shape = Enum.PartType.Cylinder,
	},
	{
		name = "MedallionL",
		size = Vector3.new(0.02, 0.08, 0.08),
		at = CFrame.new(-0.108, -0.04, 0.05),
		color = Palette.RED,
		shape = Enum.PartType.Cylinder,
	},
	{
		name = "MagBase",
		size = Vector3.new(0.2, 0.05, 0.32),
		at = CFrame.new(0, -0.43, 0.165) * GRIP_TILT,
		color = Palette.BLACK,
	},
}

-- The leather holster, in the same gun space: it covers the barrel half of
-- the gun and leaves the grip and the back of the slide showing.
local HOLSTER_SPECS: { Spec } = {
	{
		name = "HolsterBody",
		size = Vector3.new(0.3, 0.46, 0.9),
		at = CFrame.new(0, 0.24, -0.52),
		color = Palette.BLACK,
		material = Enum.Material.Leather,
	},
	{
		name = "HolsterStitch",
		size = Vector3.new(0.31, 0.025, 0.86),
		at = CFrame.new(0, 0.07, -0.52),
		color = Palette.RED,
	},
	{
		name = "HolsterMouth",
		size = Vector3.new(0.32, 0.5, 0.06),
		at = CFrame.new(0, 0.24, -0.08),
		color = Palette.GRAPHITE,
		material = Enum.Material.Leather,
	},
}

export type Built = {
	parts: { BasePart },
	slide: BasePart?,
	slideWeld: Weld?,
}

local function makePart(spec: Spec, scale: number): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Size = spec.size * scale
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.Shape = spec.shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.CastShadow = true
	return part
end

local function scaled(cf: CFrame, scale: number): CFrame
	return CFrame.new(cf.Position * scale) * cf.Rotation
end

local function weld(part0: BasePart, part1: BasePart, c0: CFrame, name: string): Weld
	local w = Instance.new("Weld")
	w.Name = name
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.C1 = CFrame.identity
	w.Parent = part1
	return w
end

local function buildSpecs(specs: { Spec }, parent: Instance, root: BasePart, scale: number): Built
	local built: Built = { parts = {} }

	-- The slide goes first so the parts riding on it can weld to it.
	for _, spec in specs do
		if spec.name == "Slide" then
			local slide = makePart(spec, scale)
			slide.CFrame = root.CFrame * scaled(spec.at, scale)
			local slideWeld = weld(root, slide, scaled(spec.at, scale), "SlideWeld")
			slideWeld:SetAttribute("BaseC0", slideWeld.C0)
			slideWeld:SetAttribute("Travel", scale)
			slide.Parent = parent
			built.slide = slide
			built.slideWeld = slideWeld
			table.insert(built.parts, slide)
		end
	end

	for _, spec in specs do
		if spec.name == "Slide" then
			continue
		end
		local part = makePart(spec, scale)
		part.CFrame = root.CFrame * scaled(spec.at, scale)
		local slide = built.slide
		if spec.onSlide and slide then
			weld(slide, part, scaled(SLIDE_AT:Inverse() * spec.at, scale), "Weld")
		else
			weld(root, part, scaled(spec.at, scale), "Weld")
		end
		part.Parent = parent
		table.insert(built.parts, part)
	end

	return built
end

-- Builds the gun around `root` (whose CFrame is the grip point) into
-- `parent`. Use scale > 1 for display models.
function DeagleModel.build(parent: Instance, root: BasePart, scale: number?): Built
	return buildSpecs(SPECS, parent, root, scale or 1)
end

function DeagleModel.buildHolster(parent: Instance, root: BasePart): Built
	return buildSpecs(HOLSTER_SPECS, parent, root, 1)
end

-- An invisible, weightless part to build a gun or holster around.
function DeagleModel.makeRoot(name: string): Part
	local root = Instance.new("Part")
	root.Name = name
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Massless = true
	root.CastShadow = false
	return root
end

return DeagleModel
