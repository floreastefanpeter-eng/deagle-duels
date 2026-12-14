--!strict
-- Shows the short duel notices the server sends (queue, start, win/lose) as
-- a banner at the top of the screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Palette = require(ReplicatedStorage.Shared.Palette)

local DuelController = {}

local SHOW_TIME = 3
local FADE = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function makeBanner(): (CanvasGroup, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DuelNotice"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5

	local group = Instance.new("CanvasGroup")
	group.AnchorPoint = Vector2.new(0.5, 0)
	group.Position = UDim2.new(0.5, 0, 0, 72)
	group.Size = UDim2.fromOffset(460, 54)
	group.BackgroundColor3 = Palette.BLACK
	group.BackgroundTransparency = 0.15
	group.GroupTransparency = 1
	group.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = group

	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Palette.RED
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(0, 4, 1, 0)
	bar.Parent = group

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(20, 0)
	label.Size = UDim2.new(1, -36, 1, 0)
	label.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	label.TextColor3 = Palette.WHITE
	label.TextSize = 20
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = ""
	label.Parent = group

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	return group, label
end

function DuelController.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local notice = remotes:WaitForChild("DuelNotice") :: RemoteEvent
	local group, label = makeBanner()
	local shownAt = 0

	notice.OnClientEvent:Connect(function(text: unknown)
		if typeof(text) ~= "string" then
			return
		end
		label.Text = text
		TweenService:Create(group, FADE, { GroupTransparency = 0 }):Play()
		local stamp = os.clock()
		shownAt = stamp
		task.delay(SHOW_TIME, function()
			if shownAt == stamp then
				TweenService:Create(group, FADE, { GroupTransparency = 1 }):Play()
			end
		end)
	end)
end

return DuelController
