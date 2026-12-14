--!strict
-- Small helpers for building the world out of anchored parts.

local Build = {}

local TEXT_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local LIGHT_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

function Build.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- A glowing strip. Neon never casts shadows, and only needs to be touched
-- by players if it is part of the floor.
function Build.neon(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local part = Build.block(parent, name, size, cframe, color, Enum.Material.Neon)
	part.CastShadow = false
	return part
end

-- An invisible, non-colliding part that only exists to carry a sign.
function Build.carrier(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = Build.block(parent, name, size, cframe, Color3.new(1, 1, 1))
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

export type TextStyle = {
	color: Color3,
	heavy: boolean?,
	align: Enum.TextXAlignment?,
	tracking: number?, -- extra letter spacing, 0 = normal
}

-- Puts a line of text on one face of a part, sized to fill that face.
function Build.text(part: BasePart, face: Enum.NormalId, text: string, style: TextStyle): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.FontFace = if style.heavy == false then LIGHT_FONT else TEXT_FONT
	label.TextColor3 = style.color
	label.TextXAlignment = style.align or Enum.TextXAlignment.Center
	label.Text = if style.tracking and style.tracking > 0
		then string.gsub(text, "(.)", "%1" .. string.rep(" ", style.tracking)) :: string
		else text
	label.Parent = gui
	return label
end

function Build.surfaceLight(
	part: BasePart,
	face: Enum.NormalId,
	brightness: number,
	range: number,
	color: Color3
)
	local light = Instance.new("SurfaceLight")
	light.Face = face
	light.Brightness = brightness
	light.Range = range
	light.Angle = 120
	light.Color = color
	light.Shadows = false
	light.Parent = part
end

export type Opening = {
	at: number, -- centre of the opening along the wall
	width: number,
	bottom: number, -- height of the sill (0 for a door)
	top: number,
	glass: boolean?, -- fill it with a window pane
}

export type WallStyle = {
	color: Color3,
	material: Enum.Material,
	trim: Color3?, -- colour of the frame around openings
}

-- A straight wall with door/window holes cut in it. `base` is the centre of
-- the wall's bottom edge; the wall runs along base's X axis and is
-- `thickness` thick along its Z axis. Openings must not overlap.
function Build.wall(
	parent: Instance,
	base: CFrame,
	length: number,
	height: number,
	thickness: number,
	openings: { Opening },
	style: WallStyle
)
	local function piece(x0: number, x1: number, y0: number, y1: number)
		if x1 - x0 < 0.01 or y1 - y0 < 0.01 then
			return
		end
		Build.block(
			parent,
			"Wall",
			Vector3.new(x1 - x0, y1 - y0, thickness),
			base * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0),
			style.color,
			style.material
		)
	end

	local sorted = table.clone(openings)
	table.sort(sorted, function(a: Opening, b: Opening)
		return a.at < b.at
	end)

	local cursor = -length / 2
	for _, opening in sorted do
		local left = opening.at - opening.width / 2
		local right = opening.at + opening.width / 2
		piece(cursor, left, 0, height)
		piece(left, right, 0, opening.bottom)
		piece(left, right, opening.top, height)
		cursor = right

		local trim = style.trim
		if trim then
			local t = 0.25
			local depth = thickness + 0.1
			local midY = (opening.bottom + opening.top) / 2
			local tallness = opening.top - opening.bottom
			Build.block(
				parent,
				"Trim",
				Vector3.new(opening.width + 2 * t, t, depth),
				base * CFrame.new(opening.at, opening.top + t / 2, 0),
				trim
			)
			for _, x in { left - t / 2, right + t / 2 } do
				Build.block(
					parent,
					"Trim",
					Vector3.new(t, tallness, depth),
					base * CFrame.new(x, midY, 0),
					trim
				)
			end
			if opening.bottom > 0 then
				Build.block(
					parent,
					"Sill",
					Vector3.new(opening.width + 2 * t, t, depth + 0.3),
					base * CFrame.new(opening.at, opening.bottom - t / 2, 0),
					trim
				)
			end
		end
		if opening.glass then
			local pane = Build.block(
				parent,
				"Window",
				Vector3.new(opening.width, opening.top - opening.bottom, 0.1),
				base * CFrame.new(opening.at, (opening.bottom + opening.top) / 2, 0),
				Color3.fromRGB(170, 200, 215),
				Enum.Material.Glass
			)
			pane.Transparency = 0.55
			pane.CastShadow = false
		end
	end
	piece(cursor, length / 2, 0, height)
end

-- A triangular gable filling the space under a pitched roof. `base` is the
-- centre of the triangle's bottom edge, spanning `width` along its X axis.
function Build.gable(
	parent: Instance,
	base: CFrame,
	width: number,
	rise: number,
	thickness: number,
	color: Color3,
	material: Enum.Material
)
	for _, sideSign in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Gable"
		wedge.Anchored = true
		-- A wedge is tall at its +Z face and slopes down to its -Z face, so
		-- turn each half so the tall face meets in the middle.
		wedge.Size = Vector3.new(thickness, rise, width / 2)
		wedge.CFrame = base
			* CFrame.new(sideSign * width / 4, rise / 2, 0)
			* CFrame.Angles(0, math.rad(if sideSign < 0 then 90 else -90), 0)
		wedge.Color = color
		wedge.Material = material
		wedge.Parent = parent
	end
end

-- A pitched roof: two slabs meeting at a ridge along `base`'s X axis.
-- `base` is the centre of the roof at eave height; `span` is the width the
-- roof covers (without overhang).
function Build.roof(
	parent: Instance,
	base: CFrame,
	length: number,
	span: number,
	rise: number,
	overhang: number,
	color: Color3,
	material: Enum.Material
)
	local half = span / 2
	local slope = math.atan2(rise, half)
	local slabLength = math.sqrt(half * half + rise * rise) + overhang
	local thickness = 0.8
	for _, sideSign in { -1, 1 } do
		-- Start at the ridge, tilt down towards this side, then move half a
		-- slab outwards (and half a thickness up so it sits on the walls).
		local cf = base
			* CFrame.new(0, rise, 0)
			* CFrame.Angles(sideSign * slope, 0, 0)
			* CFrame.new(0, thickness / 2, sideSign * slabLength / 2)
		Build.block(parent, "Roof", Vector3.new(length, thickness, slabLength), cf, color, material)
	end
end

return Build
