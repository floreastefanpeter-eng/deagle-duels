--!strict
-- The aim range on your side: timer, score, hits / shots, the countdown,
-- a "+points" pop for every hit, and the result card (AGAIN / LOBBY).
-- Everything is decided by the server (RangeService); this only shows
-- RangeState and sends RangeRequest.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local RangeController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)

local function text(
	parent: Instance,
	name: string,
	size: number,
	color: Color3,
	font: Font?
): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.FontFace = font or BOLD
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.6
	l.Text = ""
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, label: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.FontFace = HEAVY
	b.TextSize = 18
	b.TextColor3 = Palette.WHITE
	b.Text = label
	b.Modal = true
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = b
	b.Parent = parent
	return b
end

-- Starts a session (the AIM RANGE button in the lobby).
function RangeController.startSession()
	Remotes.RangeRequest.fire("Start")
end

function RangeController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RangeUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Enabled = false

	local title = text(gui, "Title", 16, Palette.GREY_PALE, HEAVY)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 14)
	title.Size = UDim2.fromOffset(500, 20)
	local score = text(gui, "Score", 40, Palette.WHITE, HEAVY)
	score.AnchorPoint = Vector2.new(0.5, 0)
	score.Position = UDim2.new(0.5, 0, 0, 36)
	score.Size = UDim2.fromOffset(500, 44)
	local detail = text(gui, "Detail", 16, Palette.GREY_PALE)
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.new(0.5, 0, 0, 82)
	detail.Size = UDim2.fromOffset(600, 20)
	local hint = text(gui, "Hint", 18, GOLD, HEAVY)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -110)
	hint.Size = UDim2.fromOffset(600, 24)

	local centre = text(gui, "Centre", 96, Palette.WHITE, HEAVY)
	centre.AnchorPoint = Vector2.new(0.5, 0.5)
	centre.Position = UDim2.fromScale(0.5, 0.36)
	centre.Size = UDim2.fromOffset(600, 100)

	local leave = button(gui, "Leave", "LEAVE RANGE", Palette.GREY_DARK)
	leave.AnchorPoint = Vector2.new(1, 0)
	leave.Position = UDim2.new(1, -24, 0, 16)
	leave.Size = UDim2.fromOffset(170, 38)
	leave.TextSize = 15
	leave.Modal = false -- keep the mouse locked for aiming
	leave.Activated:Connect(function()
		Remotes.RangeRequest.fire("Leave")
	end)

	-- Result card.
	local result = Instance.new("Frame")
	result.Name = "Result"
	result.AnchorPoint = Vector2.new(0.5, 0.5)
	result.Position = UDim2.fromScale(0.5, 0.45)
	result.Size = UDim2.fromOffset(460, 250)
	result.BackgroundColor3 = Palette.BLACK
	result.BackgroundTransparency = 0.1
	result.Visible = false
	result.Parent = gui
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 10)
	rc.Parent = result
	local resultTitle = text(result, "Title", 34, GOLD, HEAVY)
	resultTitle.Position = UDim2.fromOffset(0, 18)
	resultTitle.Size = UDim2.new(1, 0, 0, 40)
	local resultScore = text(result, "Score", 22, Palette.WHITE, HEAVY)
	resultScore.Position = UDim2.fromOffset(0, 66)
	resultScore.Size = UDim2.new(1, 0, 0, 28)
	local resultDetail = text(result, "Detail", 16, Palette.GREY_PALE)
	resultDetail.Position = UDim2.fromOffset(20, 100)
	resultDetail.Size = UDim2.new(1, -40, 0, 50)
	resultDetail.TextWrapped = true
	local again = button(result, "Again", "AGAIN", Palette.RED)
	again.AnchorPoint = Vector2.new(0.5, 1)
	again.Position = UDim2.new(0.5, -95, 1, -20)
	again.Size = UDim2.fromOffset(170, 46)
	again.Activated:Connect(function()
		Remotes.RangeRequest.fire("Start")
	end)
	local lobby = button(result, "Lobby", "LOBBY", Palette.GREY_DARK)
	lobby.AnchorPoint = Vector2.new(0.5, 1)
	lobby.Position = UDim2.new(0.5, 95, 1, -20)
	lobby.Size = UDim2.fromOffset(170, 46)
	lobby.Activated:Connect(function()
		Remotes.RangeRequest.fire("Leave")
	end)

	local state: Types.RangeState? = nil

	local function pop(points: number)
		local label = text(gui, "Points", 30, GOLD, HEAVY)
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.44)
		label.Size = UDim2.fromOffset(200, 36)
		label.Text = `+{points}`
		label.TextColor3 = if points >= Config.Range.INNER then GOLD else Palette.WHITE
		local tween = TweenService:Create(label, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {
			Position = UDim2.fromScale(0.5, 0.38),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		tween.Completed:Connect(function()
			label:Destroy()
		end)
		tween:Play()
	end

	local function refresh()
		local s = state
		gui.Enabled = s ~= nil and s.active
		if not (s and s.active) then
			return
		end
		local left = math.max(0, s.endsAt - Workspace:GetServerTimeNow())
		local accuracy = if s.shots > 0 then math.floor(s.hits / s.shots * 100 + 0.5) else 0
		title.Text = if s.phase == "Live" then `AIM RANGE · {math.ceil(left)}s` else "AIM RANGE"
		score.Text = tostring(s.score)
		detail.Text = `HITS {s.hits}/{s.shots} · {accuracy}% · BEST {s.best}`
		result.Visible = s.phase == "Done"
		leave.Visible = s.phase ~= "Done"

		local character = LOCAL_PLAYER.Character
		local holding = character ~= nil and character:FindFirstChildOfClass("Tool") ~= nil
		hint.Text = if s.phase ~= "Done" and not holding then "PRESS 1 TO DRAW YOUR DEAGLE" else ""

		if s.phase == "Countdown" then
			local n = math.max(1, math.ceil(left))
			centre.Text = tostring(n)
			centre.TextColor3 = Palette.WHITE
		elseif s.phase == "Live" then
			centre.Text = if Config.Range.TIME - left < 0.8 then "GO!" else ""
			centre.TextColor3 = GREEN
		else
			centre.Text = ""
			local newBest = s.score > s.best
			resultTitle.Text = if newBest then "NEW BEST!" else "TIME!"
			resultScore.Text = `SCORE {s.score}`
			local xp = s.xp or 0
			resultDetail.Text = `{s.hits} hits from {s.shots} shots ({accuracy}%). Best before: {s.best}.`
				.. (if xp > 0 then `  +{xp} XP` else "")
		end
	end

	Remotes.RangeState.connect(function(s: Types.RangeState)
		state = s
		local points = s.points
		if points then
			pop(points)
		end
		refresh()
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.05 then
			elapsed = 0
			refresh()
		end
	end)

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
end

return RangeController
