--!strict
-- At the end of a match the camera leaves first person and slowly circles
-- the winner (MatchState.spotlight) while they cheer, until you go back to
-- the lobby or the next match starts. Looks only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local VictoryCamController = {}

local BIND_NAME = "VictoryCam"
local LOCAL_PLAYER = Players.LocalPlayer

local active = false

local function stop()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(BIND_NAME)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = LOCAL_PLAYER.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function start(target: Model)
	stop()
	active = true
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local angle = 0
	local victory = Config.Victory
	local parts: { BasePart } = {}
	for _, item in target:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(parts, item)
		end
	end
	RunService:BindToRenderStep(
		BIND_NAME,
		Enum.RenderPriority.Camera.Value + 4,
		function(dt: number)
			local root = target:FindFirstChild("HumanoidRootPart")
			if not (root and root:IsA("BasePart") and target.Parent) then
				stop()
				return
			end
			angle += dt * victory.ORBIT_SPEED
			local focus = root.Position + Vector3.new(0, 1.5, 0)
			local offset = Vector3.new(math.sin(angle), 0.35, math.cos(angle))
				* victory.ORBIT_DISTANCE
			camera.CFrame = CFrame.lookAt(focus + offset, focus)
			-- First person hides your own body; show it while you are the star.
			if target == LOCAL_PLAYER.Character then
				for _, part in parts do
					part.LocalTransparencyModifier = 0
				end
			end
		end
	)
end

function VictoryCamController.start()
	Remotes.MatchState.connect(function(s: Types.MatchState)
		local target = s.spotlight
		if s.phase == "MatchOver" and target then
			start(target)
		elseif s.phase ~= "MatchOver" then
			stop()
		end
	end)
	LOCAL_PLAYER.CharacterAdded:Connect(function()
		stop()
	end)
end

return VictoryCamController
