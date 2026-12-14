--!strict
-- Gives each map its own look on your screen: time of day, brightness and
-- colour grading come from the attributes the server puts on the map
-- (Maps/MapBuilder.luau, "lighting" in each map file). In the lobby the
-- normal lighting comes back.
--
-- Lighting changed by a client is seen only by that client, which is what
-- we want: players on different maps each see their own sky.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArenaLightingController = {}

local NEAR = 280 -- studs from a map's centre to count as "on" it

type Look = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: Color3,
	outdoorAmbient: Color3,
}

local function current(): Look
	return {
		clockTime = Lighting.ClockTime,
		brightness = Lighting.Brightness,
		exposure = Lighting.ExposureCompensation,
		ambient = Lighting.Ambient,
		outdoorAmbient = Lighting.OutdoorAmbient,
	}
end

local function apply(look: Look)
	Lighting.ClockTime = look.clockTime
	Lighting.Brightness = look.brightness
	Lighting.ExposureCompensation = look.exposure
	Lighting.Ambient = look.ambient
	Lighting.OutdoorAmbient = look.outdoorAmbient
end

local function number(map: Instance, name: string, default: number): number
	local value = map:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function colour(map: Instance, name: string, default: Color3): Color3
	local value = map:GetAttribute(name)
	return if typeof(value) == "Color3" then value else default
end

function ArenaLightingController.start()
	local lobbyLook = current()
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "ArenaGrade"
	grade.Enabled = false
	grade.Parent = Lighting
	local arenas = Workspace:WaitForChild("Arenas")
	local active: Instance? = nil

	RunService.PreRender:Connect(function()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local found: Instance? = nil
		if root and root:IsA("BasePart") then
			for _, map in arenas:GetChildren() do
				local centre = map:GetAttribute("Centre")
				if typeof(centre) == "Vector3" and (root.Position - centre).Magnitude < NEAR then
					found = map
					break
				end
			end
		end
		if found == active then
			return
		end
		active = found
		local lobbyGrade = Lighting:FindFirstChild("LobbyGrade")
		if lobbyGrade and lobbyGrade:IsA("ColorCorrectionEffect") then
			lobbyGrade.Enabled = found == nil
		end
		if not found then
			grade.Enabled = false
			apply(lobbyLook)
			return
		end
		apply({
			clockTime = number(found, "ClockTime", lobbyLook.clockTime),
			brightness = number(found, "Brightness", lobbyLook.brightness),
			exposure = number(found, "Exposure", 0),
			ambient = colour(found, "Ambient", lobbyLook.ambient),
			outdoorAmbient = colour(found, "OutdoorAmbient", lobbyLook.outdoorAmbient),
		})
		grade.Saturation = number(found, "Saturation", 0)
		grade.Contrast = number(found, "Contrast", 0)
		grade.TintColor = colour(found, "Tint", Color3.new(1, 1, 1))
		grade.Enabled = true
	end)
end

return ArenaLightingController
