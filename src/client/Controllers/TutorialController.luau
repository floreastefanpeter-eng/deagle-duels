--!strict
-- First-time tutorial: three short steps on a card for new players (saved
-- `tutorialDone` is false), in the lobby only:
--   1. draw the Deagle   2. shoot once   3. where to go next (aim range
--   or PLAY 1V1), with GOT IT.
-- SKIP ends it at any time. Finishing or skipping sends TutorialDone so it
-- never shows again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local TutorialController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)

local function touchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function steps(): { { title: string, body: string } }
	local touch = touchOnly()
	return {
		{
			title = "DRAW YOUR DEAGLE",
			body = if touch
				then "Tap the Deagle in the bar at the bottom of the screen."
				else "Press 1 (or click the Deagle in the bar at the bottom).",
		},
		{
			title = "SHOOT",
			body = if touch
				then "Tap FIRE to shoot and R to reload. Headshots kill in one hit!"
				else "Click to shoot, R to reload. Headshots kill in one hit!",
		},
		{
			title = "YOU ARE READY",
			body = "Warm up in the AIM RANGE, or press PLAY 1V1 to find an opponent. CHALLENGE lets you duel a friend.",
		},
	}
end

local function heldTool(): Tool?
	local character = LOCAL_PLAYER.Character
	return if character then character:FindFirstChildOfClass("Tool") else nil
end

function TutorialController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TutorialUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Enabled = false

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0, 0.5)
	card.Position = UDim2.new(0, 24, 0.42, 0)
	card.Size = UDim2.fromOffset(340, 150)
	card.BackgroundColor3 = Palette.BLACK
	card.BackgroundTransparency = 0.1
	card.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = card
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = GOLD
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(0, 5, 1, 0)
	bar.Parent = card

	local function label(name: string, size: number, color: Color3, font: Font): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.FontFace = font
		l.TextSize = size
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.TextWrapped = true
		l.Parent = card
		return l
	end
	local stepText = label("Step", 13, GOLD, HEAVY)
	stepText.Position = UDim2.fromOffset(20, 12)
	stepText.Size = UDim2.new(1, -40, 0, 16)
	local title = label("Title", 20, Palette.WHITE, HEAVY)
	title.Position = UDim2.fromOffset(20, 30)
	title.Size = UDim2.new(1, -40, 0, 24)
	local body = label("Body", 15, Palette.GREY_PALE, BOLD)
	body.Position = UDim2.fromOffset(20, 58)
	body.Size = UDim2.new(1, -40, 0, 48)

	local function button(name: string, text: string, color: Color3): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.BackgroundColor3 = color
		b.FontFace = HEAVY
		b.TextSize = 14
		b.TextColor3 = Palette.WHITE
		b.Text = text
		b.Size = UDim2.fromOffset(110, 30)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = b
		b.Parent = card
		return b
	end
	local skip = button("Skip", "SKIP", Palette.GREY_DARK)
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -14, 1, -12)
	local gotIt = button("GotIt", "GOT IT", Palette.RED)
	gotIt.AnchorPoint = Vector2.new(1, 1)
	gotIt.Position = UDim2.new(1, -134, 1, -12)
	gotIt.Modal = true

	local step = 1
	local finished = false
	local ammoSeen: number? = nil

	local function finish()
		if finished then
			return
		end
		finished = true
		gui.Enabled = false
		Remotes.TutorialDone.fire()
	end
	skip.Activated:Connect(finish)
	gotIt.Activated:Connect(finish)

	local function refresh()
		local p = Profile.get()
		local inLobby = LOCAL_PLAYER:GetAttribute("InDuel") ~= true
			and LOCAL_PLAYER:GetAttribute("InRange") ~= true
		gui.Enabled = not finished and p ~= nil and not p.tutorialDone and inLobby
		if not gui.Enabled then
			return
		end
		-- Advance the steps from what the player did.
		local tool = heldTool()
		if step == 1 and tool then
			step = 2
			ammoSeen = tool:GetAttribute("Ammo") :: number?
		elseif step == 2 and tool then
			local ammo = tool:GetAttribute("Ammo") :: number?
			if ammoSeen == nil then
				ammoSeen = ammo
			elseif ammo and ammo < ammoSeen then
				step = 3
			end
		end
		local list = steps()
		local current = list[step]
		stepText.Text = `TUTORIAL · STEP {step}/{#list}`
		title.Text = current.title
		body.Text = current.body
		gotIt.Visible = step == #list
		skip.Modal = step == #list
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.2 then
			elapsed = 0
			refresh()
		end
	end)

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
end

return TutorialController
