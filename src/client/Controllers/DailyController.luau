--!strict
-- The DAILY screen: today's 3 missions with progress, when they reset,
-- the login streak (and what tomorrow pays), and a box for promo codes.
-- Display only: progress, rewards and codes are all handled on the server
-- (DailyService); a code is sent with RedeemCode and the answer comes back
-- as CodeResult.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local DailyController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)

local isOpen = false
local refreshUi: () -> () = function() end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(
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
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	l.Parent = parent
	return l
end

function DailyController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function DailyController.close()
	isOpen = false
	refreshUi()
end

type Row = { frame: Frame, text: TextLabel, reward: TextLabel, fill: Frame, count: TextLabel }

local function makeUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DailyUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.45)
	panel.Size = UDim2.fromOffset(560, 470)
	panel.BackgroundColor3 = Palette.BLACK
	panel.BackgroundTransparency = 0.08
	corner(panel, 10)
	panel.Parent = gui

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(40, 36)
	close.BackgroundColor3 = Palette.GREY_DARK
	close.FontFace = HEAVY
	close.TextSize = 16
	close.TextColor3 = Palette.WHITE
	close.Text = "X"
	close.Modal = true
	corner(close, 6)
	close.Parent = panel
	close.Activated:Connect(DailyController.close)

	local title = label(panel, "Title", 24, Palette.RED, HEAVY)
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.fromOffset(300, 28)
	title.Text = "DAILY MISSIONS"
	local resets = label(panel, "Resets", 14, Palette.GREY_MID)
	resets.Position = UDim2.fromOffset(24, 46)
	resets.Size = UDim2.fromOffset(400, 18)

	local rows: { Row } = {}
	for i = 1, Config.Daily.COUNT do
		local frame = Instance.new("Frame")
		frame.Name = `Mission{i}`
		frame.Position = UDim2.fromOffset(24, 74 + (i - 1) * 74)
		frame.Size = UDim2.new(1, -48, 0, 64)
		frame.BackgroundColor3 = Palette.GRAPHITE
		corner(frame, 8)
		frame.Parent = panel
		local text = label(frame, "Text", 17, Palette.WHITE, HEAVY)
		text.Position = UDim2.fromOffset(14, 8)
		text.Size = UDim2.new(1, -150, 0, 22)
		local reward = label(frame, "Reward", 16, GOLD, HEAVY)
		reward.AnchorPoint = Vector2.new(1, 0)
		reward.Position = UDim2.new(1, -14, 0, 8)
		reward.Size = UDim2.fromOffset(130, 22)
		reward.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.Position = UDim2.fromOffset(14, 40)
		bar.Size = UDim2.new(1, -110, 0, 10)
		bar.BackgroundColor3 = Palette.GREY_DARK
		bar.BorderSizePixel = 0
		corner(bar, 5)
		bar.Parent = frame
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = Palette.RED
		fill.Size = UDim2.fromScale(0, 1)
		corner(fill, 5)
		fill.Parent = bar
		local count = label(frame, "Count", 14, Palette.GREY_PALE, HEAVY)
		count.AnchorPoint = Vector2.new(1, 0)
		count.Position = UDim2.new(1, -14, 0, 36)
		count.Size = UDim2.fromOffset(80, 18)
		count.TextXAlignment = Enum.TextXAlignment.Right
		table.insert(
			rows,
			{ frame = frame, text = text, reward = reward, fill = fill, count = count }
		)
	end

	local streakTop = 74 + Config.Daily.COUNT * 74 + 6
	local streak = label(panel, "Streak", 20, Palette.WHITE, HEAVY)
	streak.Position = UDim2.fromOffset(24, streakTop)
	streak.Size = UDim2.new(1, -48, 0, 24)
	local streakNext = label(panel, "StreakNext", 14, Palette.GREY_MID)
	streakNext.Position = UDim2.fromOffset(24, streakTop + 26)
	streakNext.Size = UDim2.new(1, -48, 0, 18)

	-- Promo code box.
	local codeTop = streakTop + 58
	local box = Instance.new("TextBox")
	box.Name = "Code"
	box.Position = UDim2.fromOffset(24, codeTop)
	box.Size = UDim2.new(1, -184, 0, 40)
	box.BackgroundColor3 = Palette.GRAPHITE
	box.FontFace = HEAVY
	box.TextSize = 18
	box.TextColor3 = Palette.WHITE
	box.PlaceholderText = "PROMO CODE"
	box.PlaceholderColor3 = Palette.GREY_MID
	box.Text = ""
	box.ClearTextOnFocus = false
	corner(box, 6)
	box.Parent = panel
	local redeem = Instance.new("TextButton")
	redeem.Name = "Redeem"
	redeem.AnchorPoint = Vector2.new(1, 0)
	redeem.Position = UDim2.new(1, -24, 0, codeTop)
	redeem.Size = UDim2.fromOffset(140, 40)
	redeem.BackgroundColor3 = Palette.RED
	redeem.FontFace = HEAVY
	redeem.TextSize = 17
	redeem.TextColor3 = Palette.WHITE
	redeem.Text = "REDEEM"
	redeem.Modal = true
	corner(redeem, 6)
	redeem.Parent = panel
	local codeResult = label(panel, "CodeResult", 14, Palette.WHITE)
	codeResult.Position = UDim2.fromOffset(24, codeTop + 46)
	codeResult.Size = UDim2.new(1, -48, 0, 18)
	local sentAt = -math.huge
	redeem.Activated:Connect(function()
		local text = box.Text
		if text == "" or #text > 24 or os.clock() - sentAt < 1.5 then
			return
		end
		sentAt = os.clock()
		Remotes.RedeemCode.fire(text)
		codeResult.Text = "Checking..."
		codeResult.TextColor3 = Palette.GREY_PALE
	end)
	Remotes.CodeResult.connect(function(result: Types.CodeResult)
		codeResult.Text = result.message
		codeResult.TextColor3 = if result.ok then GREEN else Palette.RED
		if result.ok then
			box.Text = ""
		end
	end)

	refreshUi = function()
		if LOCAL_PLAYER:GetAttribute("InDuel") == true then
			isOpen = false
		end
		gui.Enabled = isOpen
		if not isOpen then
			return
		end
		local p = Profile.get()
		if not p then
			resets.Text = "Loading..."
			return
		end
		local left = math.max(0, p.dailyResetsAt - os.time())
		resets.Text = `NEW MISSIONS IN {left // 3600}H {(left % 3600) // 60}M`
		for i, r in rows do
			local mission = p.daily[i]
			r.frame.Visible = mission ~= nil
			if mission then
				r.text.Text = string.upper(mission.text)
				r.reward.Text = if mission.done then "DONE" else `+{mission.reward} COINS`
				r.reward.TextColor3 = if mission.done then GREEN else GOLD
				r.fill.Size = UDim2.fromScale(math.clamp(mission.progress / mission.goal, 0, 1), 1)
				r.fill.BackgroundColor3 = if mission.done then GREEN else Palette.RED
				r.count.Text = `{mission.progress}/{mission.goal}`
			end
		end
		local rewards = Config.Daily.STREAK_REWARDS
		streak.Text = `LOGIN STREAK · DAY {p.streak}`
		local tomorrow = rewards[math.min(p.streak + 1, #rewards)]
		streakNext.Text =
			`Come back tomorrow for +{tomorrow} coins. Missing a day starts the streak again.`
	end

	Profile.observe(function()
		refreshUi()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("InDuel"):Connect(function()
		refreshUi()
	end)
	-- The reset countdown ticks while the panel is open.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if isOpen and elapsed >= 1 then
			elapsed = 0
			refreshUi()
		end
	end)
	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	refreshUi()
end

function DailyController.start()
	makeUi()
end

return DailyController
