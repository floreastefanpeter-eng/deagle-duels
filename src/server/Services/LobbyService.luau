--!strict
-- Builds the lobby hallway when the server starts, removes the template's
-- Baseplate and default spawn, and adds the post-processing look.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Lobby = require(script.Parent.Parent.World.Lobby)
local Log = require(game:GetService("ReplicatedStorage").Shared.Util.Log)

local LobbyService = {}

local function clearTemplate()
	-- Only the two things the Studio "Baseplate" template adds.
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate:Destroy()
	end
	local spawn = Workspace:FindFirstChild("SpawnLocation")
	if spawn and spawn:IsA("SpawnLocation") then
		spawn:Destroy()
	end
end

local function addEffects()
	local bloom = Lighting:FindFirstChild("LobbyBloom") :: BloomEffect?
	if not bloom then
		local effect = Instance.new("BloomEffect")
		effect.Name = "LobbyBloom"
		effect.Intensity = 0.7
		effect.Size = 28
		effect.Threshold = 1.4
		effect.Parent = Lighting
	end
	if not Lighting:FindFirstChild("LobbyGrade") then
		local grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "LobbyGrade"
		grade.Contrast = 0.08
		grade.Saturation = -0.05
		grade.Parent = Lighting
	end
	-- Haze would wash out the long hall; keep any template atmosphere clear.
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Density = 0
		atmosphere.Haze = 0
	end
end

function LobbyService.init()
	clearTemplate()
	addEffects()
	Lobby.build(Workspace)
	Log.info("LobbyService", "lobby built")
end

return LobbyService
