--!strict
-- Lobby touches that only need to look right, not be shared exactly:
-- the Deagle in the display case slowly spins and floats.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LobbyController = {}

local SPIN_SPEED = 0.6 -- radians per second
local BOB_HEIGHT = 0.15
local BOB_SPEED = 1.4

function LobbyController.start()
	local lobby = Workspace:WaitForChild("Lobby", 30)
	local display = lobby and lobby:WaitForChild("DeagleDisplay", 30)
	local gun = display and display:WaitForChild("Gun", 30)
	if not (gun and gun:IsA("Model")) then
		return
	end

	local base = gun:GetPivot()
	local started = os.clock()
	RunService.PreRender:Connect(function()
		if gun.Parent == nil then
			return
		end
		local t = os.clock() - started
		gun:PivotTo(
			base
				* CFrame.new(0, math.sin(t * BOB_SPEED) * BOB_HEIGHT, 0)
				* CFrame.Angles(0, t * SPIN_SPEED, 0)
		)
	end)
end

return LobbyController
