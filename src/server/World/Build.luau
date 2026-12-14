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

return Build
