--!strict
-- Makes a ScreenGui fit small screens (phones, small windows). The UI is
-- laid out for 1280 x 760; on a smaller screen every panel and button is
-- scaled down together (never below MIN_SCALE, never above 1).
--
-- A UIScale is put on each top-level element. Full-screen frames (size
-- 100% x 100%) are not scaled themselves (they would stop covering the
-- screen); their children are, the same way.

local Workspace = game:GetService("Workspace")

local Responsive = {}

local DESIGN = Vector2.new(1280, 760)
local MIN_SCALE = 0.55

local scales: { UIScale } = setmetatable({}, { __mode = "v" }) :: any
local current = 1

local function compute(): number
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else DESIGN
	return math.clamp(math.min(size.X / DESIGN.X, size.Y / DESIGN.Y), MIN_SCALE, 1)
end

local function isFullScreen(object: GuiObject): boolean
	local size = object.Size
	return size.X.Scale >= 0.99 and size.Y.Scale >= 0.99
end

local function attach(object: Instance)
	if not object:IsA("GuiObject") then
		return
	end
	if isFullScreen(object) then
		for _, child in object:GetChildren() do
			attach(child)
		end
		object.ChildAdded:Connect(attach)
		return
	end
	if object:FindFirstChildOfClass("UIScale") then
		return
	end
	local scale = Instance.new("UIScale")
	scale.Name = "Responsive"
	scale.Scale = current
	scale.Parent = object
	table.insert(scales, scale)
end

-- The current scale (1 on a big screen).
function Responsive.scale(): number
	return current
end

-- Scales everything in `gui` now and keeps it scaled.
function Responsive.watch(gui: ScreenGui)
	for _, child in gui:GetChildren() do
		attach(child)
	end
	gui.ChildAdded:Connect(attach)
end

local function update()
	current = compute()
	for _, scale in scales do
		if scale.Parent then
			scale.Scale = current
		end
	end
end

local watched: Camera? = nil
local function watchCamera()
	local camera = Workspace.CurrentCamera
	if camera and camera ~= watched then
		watched = camera
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	update()
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
watchCamera()

return Responsive
