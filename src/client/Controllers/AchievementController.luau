--!strict
-- AWARDS panel: every achievement with its goal, progress and coins, the
-- unlocked ones in green. A toast in the top-left when one unlocks.
-- Display only (AchievementService unlocks them on the server).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)
local Sfx = require(script.Parent.Parent.Util.Sfx)

local AchievementController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)
local TOAST_TIME = 4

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

function AchievementController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function AchievementController.close()
	isOpen = false
	refreshUi()
end

-- Unlocked / total, for the AWARDS button.
function AchievementController.counts(): (number, number)
	local p = Profile.get()
	return if p then #p.achievements else 0, #Achievements.LIST
end

type Row = { frame: Frame, name: TextLabel, count: TextLabel, fill: Frame, reward: TextLabel }

local function makePanel(gui: ScreenGui)
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.42)
	panel.Size = UDim2.fromOffset(620, 470)
	panel.BackgroundColor3 = Palette.BLACK
	panel.BackgroundTransparency = 0.08
	corner(panel, 10)
	panel.Parent = gui

	local close = Instance.new("TextButton")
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
	close.Activated:Connect(AchievementController.close)

	local title = label(panel, "Title", 24, Palette.RED, HEAVY)
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.fromOffset(400, 28)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(24, 56)
	list.Size = UDim2.new(1, -48, 1, -72)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local rows: { [string]: Row } = {}
	for i, achievement in Achievements.LIST do
		local frame = Instance.new("Frame")
		frame.Name = achievement.id
		frame.LayoutOrder = i
		frame.Size = UDim2.new(1, -10, 0, 58)
		frame.BackgroundColor3 = Palette.GRAPHITE
		corner(frame, 8)
		frame.Parent = list
		local name = label(frame, "Name", 16, Palette.WHITE, HEAVY)
		name.Position = UDim2.fromOffset(14, 6)
		name.Size = UDim2.new(1, -160, 0, 20)
		name.Text = `{string.upper(achievement.name)}  ·  {achievement.text}`
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local reward = label(frame, "Reward", 15, GOLD, HEAVY)
		reward.AnchorPoint = Vector2.new(1, 0)
		reward.Position = UDim2.new(1, -14, 0, 6)
		reward.Size = UDim2.fromOffset(130, 20)
		reward.TextXAlignment = Enum.TextXAlignment.Right
		local bar = Instance.new("Frame")
		bar.Position = UDim2.fromOffset(14, 36)
		bar.Size = UDim2.new(1, -120, 0, 10)
		bar.BackgroundColor3 = Palette.GREY_DARK
		bar.BorderSizePixel = 0
		corner(bar, 5)
		bar.Parent = frame
		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = Palette.RED
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(0, 1)
		corner(fill, 5)
		fill.Parent = bar
		local count = label(frame, "Count", 13, Palette.GREY_PALE, HEAVY)
		count.AnchorPoint = Vector2.new(1, 0)
		count.Position = UDim2.new(1, -14, 0, 32)
		count.Size = UDim2.fromOffset(90, 18)
		count.TextXAlignment = Enum.TextXAlignment.Right
		rows[achievement.id] =
			{ frame = frame, name = name, count = count, fill = fill, reward = reward }
	end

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
			title.Text = "AWARDS ..."
			return
		end
		title.Text = `AWARDS · {#p.achievements}/{#Achievements.LIST}`
		local stats: Achievements.Stats = {
			kills = p.kills,
			headshots = p.headshots,
			wins = p.wins,
			matches = p.matches,
			rankedWins = p.rankedWins,
			flawlessWins = p.flawlessWins,
			streak = p.streak,
			rangeBest = p.rangeBest,
			xp = p.xp,
		}
		for _, achievement in Achievements.LIST do
			local row = rows[achievement.id]
			local done = table.find(p.achievements, achievement.id) ~= nil
			local value = math.min(Achievements.value(achievement, stats), achievement.goal)
			row.fill.Size = UDim2.fromScale(if done then 1 else value / achievement.goal, 1)
			row.fill.BackgroundColor3 = if done then GREEN else Palette.RED
			row.count.Text = if done then "DONE" else `{value}/{achievement.goal}`
			row.count.TextColor3 = if done then GREEN else Palette.GREY_PALE
			row.reward.Text = `+{achievement.coins} COINS`
			row.frame.BackgroundColor3 = if done
				then Color3.fromRGB(28, 52, 36)
				else Palette.GRAPHITE
		end
	end
end

local function makeToast(gui: ScreenGui): (Types.AchievementUnlocked) -> ()
	local holder = Instance.new("Frame")
	holder.Name = "Toasts"
	holder.Position = UDim2.fromOffset(24, 90)
	holder.Size = UDim2.fromOffset(340, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder
	local order = 0
	return function(info: Types.AchievementUnlocked)
		order += 1
		local toast = Instance.new("CanvasGroup")
		toast.LayoutOrder = order
		toast.Size = UDim2.fromOffset(340, 62)
		toast.BackgroundColor3 = Palette.BLACK
		toast.BackgroundTransparency = 0.1
		toast.GroupTransparency = 1
		corner(toast, 8)
		toast.Parent = holder
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = GOLD
		bar.BorderSizePixel = 0
		bar.Size = UDim2.new(0, 5, 1, 0)
		bar.Parent = toast
		local head = label(toast, "Head", 12, GOLD, HEAVY)
		head.Position = UDim2.fromOffset(18, 8)
		head.Size = UDim2.new(1, -30, 0, 14)
		head.Text = "ACHIEVEMENT UNLOCKED"
		local name = label(toast, "Name", 18, Palette.WHITE, HEAVY)
		name.Position = UDim2.fromOffset(18, 26)
		name.Size = UDim2.new(1, -30, 0, 24)
		name.Text = `{string.upper(info.name)}  +{info.coins} COINS`
		TweenService:Create(toast, TweenInfo.new(0.3), { GroupTransparency = 0 }):Play()
		Sfx.play(Config.Sounds.HEADSHOT)
		task.delay(TOAST_TIME, function()
			local fade = TweenService:Create(toast, TweenInfo.new(0.4), { GroupTransparency = 1 })
			fade.Completed:Connect(function()
				toast:Destroy()
			end)
			fade:Play()
		end)
	end
end

function AchievementController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AchievementUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false
	makePanel(gui)

	local toastGui = Instance.new("ScreenGui")
	toastGui.Name = "AchievementToasts"
	toastGui.ResetOnSpawn = false
	toastGui.IgnoreGuiInset = true
	toastGui.DisplayOrder = 7
	Remotes.AchievementUnlocked.connect(makeToast(toastGui))

	Profile.observe(function()
		refreshUi()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("InDuel"):Connect(function()
		refreshUi()
	end)
	Responsive.watch(gui)
	Responsive.watch(toastGui)
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	toastGui.Parent = playerGui
	refreshUi()
end

return AchievementController
