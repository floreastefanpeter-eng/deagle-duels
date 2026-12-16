--!strict
-- Your account level on screen:
--   LEVEL panel   XP bar, the reward road (what each level gives, what
--                 you already got) and the titles (pick the one shown
--                 above your head; locked ones say the level they need).
--   Level up      a big "LEVEL UP" card with the rewards, one per level.
-- Display only: XP and rewards are given by the server (LevelService);
-- picking a title sends SetTitle and the server checks it is unlocked.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Levels = require(ReplicatedStorage.Shared.Levels)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)
local Sfx = require(script.Parent.Parent.Util.Sfx)

local LevelController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)
local CARD = Vector2.new(116, 130)
local POPUP_TIME = 3.5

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

local function rewardText(reward: Levels.Reward): string
	local parts = {}
	local skinId = reward.skin
	local skin = if skinId then Skins.get(skinId) else nil
	if skin then
		table.insert(parts, `SKIN\n{string.upper(skin.name)}`)
	end
	local titleId = reward.title
	local title = if titleId then Levels.title(titleId) else nil
	if title then
		table.insert(parts, `TITLE\n{string.upper(title.name)}`)
	end
	if reward.coins then
		table.insert(parts, `{reward.coins}\nCOINS`)
	end
	return table.concat(parts, "\n")
end

function LevelController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function LevelController.close()
	isOpen = false
	refreshUi()
end

-- Your current level (1 until your data arrives).
function LevelController.level(): number
	local p = Profile.get()
	return if p then (Levels.levelOf(p.xp)) else 1
end

type Card = { frame: Frame, top: TextLabel, body: TextLabel, stroke: UIStroke }
type TitleButton = { button: TextButton, title: Levels.Title? }

local function makePanel(gui: ScreenGui)
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.42)
	panel.Size = UDim2.fromOffset(760, 470)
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
	close.Activated:Connect(LevelController.close)

	local title = label(panel, "Title", 26, Palette.RED, HEAVY)
	title.Position = UDim2.fromOffset(24, 14)
	title.Size = UDim2.fromOffset(400, 30)
	local xpText = label(panel, "Xp", 15, Palette.GREY_PALE, HEAVY)
	xpText.Position = UDim2.fromOffset(24, 46)
	xpText.Size = UDim2.fromOffset(500, 18)
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(24, 70)
	bar.Size = UDim2.new(1, -48, 0, 12)
	bar.BackgroundColor3 = Palette.GREY_DARK
	bar.BorderSizePixel = 0
	corner(bar, 6)
	bar.Parent = panel
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = GOLD
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	corner(fill, 6)
	fill.Parent = bar

	local roadTitle = label(panel, "RoadTitle", 16, Palette.WHITE, HEAVY)
	roadTitle.Position = UDim2.fromOffset(24, 96)
	roadTitle.Size = UDim2.fromOffset(400, 20)
	roadTitle.Text = "REWARD ROAD"
	local road = Instance.new("ScrollingFrame")
	road.Name = "Road"
	road.Position = UDim2.fromOffset(24, 122)
	road.Size = UDim2.new(1, -48, 0, CARD.Y + 14)
	road.BackgroundTransparency = 1
	road.BorderSizePixel = 0
	road.ScrollBarThickness = 6
	road.ScrollingDirection = Enum.ScrollingDirection.X
	road.CanvasSize = UDim2.new()
	road.AutomaticCanvasSize = Enum.AutomaticSize.X
	road.Parent = panel
	local roadLayout = Instance.new("UIListLayout")
	roadLayout.FillDirection = Enum.FillDirection.Horizontal
	roadLayout.Padding = UDim.new(0, 8)
	roadLayout.SortOrder = Enum.SortOrder.LayoutOrder
	roadLayout.Parent = road
	local cards: { Card } = {}
	for level = 1, Levels.MAX_ROAD do
		local frame = Instance.new("Frame")
		frame.Name = `Level{level}`
		frame.LayoutOrder = level
		frame.Size = UDim2.fromOffset(CARD.X, CARD.Y)
		frame.BackgroundColor3 = Palette.GRAPHITE
		corner(frame, 8)
		frame.Parent = road
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
		local top = label(frame, "Top", 15, Palette.WHITE, HEAVY)
		top.Position = UDim2.fromOffset(0, 8)
		top.Size = UDim2.new(1, 0, 0, 18)
		top.TextXAlignment = Enum.TextXAlignment.Center
		top.Text = `LV {level}`
		local body = label(frame, "Body", 13, Palette.GREY_PALE, HEAVY)
		body.Position = UDim2.fromOffset(6, 32)
		body.Size = UDim2.new(1, -12, 1, -40)
		body.TextXAlignment = Enum.TextXAlignment.Center
		body.TextWrapped = true
		body.Text = rewardText(Levels.reward(level))
		table.insert(cards, { frame = frame, top = top, body = body, stroke = stroke })
	end

	local titlesTitle = label(panel, "TitlesTitle", 16, Palette.WHITE, HEAVY)
	titlesTitle.Position = UDim2.fromOffset(24, 284)
	titlesTitle.Size = UDim2.fromOffset(500, 20)
	titlesTitle.Text = "TITLE ABOVE YOUR HEAD"
	local grid = Instance.new("Frame")
	grid.Name = "Titles"
	grid.Position = UDim2.fromOffset(24, 310)
	grid.Size = UDim2.new(1, -48, 0, 140)
	grid.BackgroundTransparency = 1
	grid.Parent = panel
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(170, 40)
	gridLayout.CellPadding = UDim2.fromOffset(10, 10)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	local titleButtons: { TitleButton } = {}
	local options: { Levels.Title? } = {}
	for _, t in Levels.TITLES do
		table.insert(options, t)
	end
	table.insert(options, false :: any) -- "NONE"
	for i, option in options do
		local t: Levels.Title? = if option then option else nil
		local b = Instance.new("TextButton")
		b.Name = if t then t.id else "None"
		b.LayoutOrder = i
		b.BackgroundColor3 = Palette.GRAPHITE
		b.FontFace = HEAVY
		b.TextSize = 15
		b.Modal = true
		corner(b, 6)
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Mine"
		stroke.Thickness = 3
		stroke.Color = GOLD
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = b
		b.Parent = grid
		b.Activated:Connect(function()
			if t == nil then
				Remotes.SetTitle.fire("")
			elseif LevelController.level() >= t.level then
				Remotes.SetTitle.fire(t.id)
			end
		end)
		table.insert(titleButtons, { button = b, title = t })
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
			title.Text = "LEVEL ..."
			return
		end
		local level, into, needed = Levels.levelOf(p.xp)
		title.Text = `LEVEL {level}`
		xpText.Text = `{into} / {needed} XP TO LEVEL {level + 1} · TOTAL {p.xp} XP`
		fill.Size = UDim2.fromScale(math.clamp(into / needed, 0, 1), 1)
		for i, card in cards do
			local got = i <= level
			card.frame.BackgroundColor3 = if got
				then Color3.fromRGB(28, 52, 36)
				else Palette.GRAPHITE
			card.top.TextColor3 = if got then GREEN else Palette.WHITE
			card.stroke.Color = if i == level + 1 then GOLD else Palette.GREY_DARK
			card.stroke.Thickness = if i == level + 1 then 3 else 1
		end
		for _, entry in titleButtons do
			local t = entry.title
			local b = entry.button
			local unlocked = t == nil or level >= t.level
			local mine = (t == nil and p.title == "") or (t ~= nil and p.title == t.id)
			b.Text = if t == nil
				then "NONE"
				elseif unlocked then string.upper(t.name)
				else `LV {t.level} · LOCKED`
			b.TextColor3 = if t and unlocked then t.color else Palette.GREY_MID
			local stroke = b:FindFirstChild("Mine")
			if stroke and stroke:IsA("UIStroke") then
				stroke.Enabled = mine
			end
		end
	end
end

-- The LEVEL UP card, top centre; several level-ups play one after another.
local function makePopup(gui: ScreenGui): (Types.LevelUp) -> ()
	local card = Instance.new("CanvasGroup")
	card.Name = "LevelUp"
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.new(0.5, 0, 0, 140)
	card.Size = UDim2.fromOffset(440, 150)
	card.BackgroundColor3 = Palette.BLACK
	card.BackgroundTransparency = 0.1
	card.GroupTransparency = 1
	card.Visible = false
	corner(card, 10)
	card.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 3
	stroke.Parent = card
	local head = label(card, "Head", 16, GOLD, HEAVY)
	head.Position = UDim2.fromOffset(0, 12)
	head.Size = UDim2.new(1, 0, 0, 20)
	head.TextXAlignment = Enum.TextXAlignment.Center
	head.Text = "LEVEL UP!"
	local big = label(card, "Level", 44, Palette.WHITE, HEAVY)
	big.Position = UDim2.fromOffset(0, 34)
	big.Size = UDim2.new(1, 0, 0, 50)
	big.TextXAlignment = Enum.TextXAlignment.Center
	local rewards = label(card, "Rewards", 16, Palette.GREY_PALE, HEAVY)
	rewards.Position = UDim2.fromOffset(12, 90)
	rewards.Size = UDim2.new(1, -24, 0, 50)
	rewards.TextXAlignment = Enum.TextXAlignment.Center
	rewards.TextWrapped = true

	local queue: { Types.LevelUp } = {}
	local playing = false
	local function playNext()
		local entry = table.remove(queue, 1)
		if not entry then
			playing = false
			return
		end
		playing = true
		big.Text = `LEVEL {entry.level}`
		rewards.Text = table.concat(entry.rewards, " · ")
		card.Visible = true
		card.Size = UDim2.fromOffset(500, 170)
		TweenService:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Back), {
			GroupTransparency = 0,
			Size = UDim2.fromOffset(440, 150),
		}):Play()
		Sfx.play(Config.Sounds.HEADSHOT)
		task.delay(POPUP_TIME, function()
			local fade = TweenService:Create(card, TweenInfo.new(0.3), { GroupTransparency = 1 })
			fade.Completed:Connect(function()
				card.Visible = false
				playNext()
			end)
			fade:Play()
		end)
	end
	return function(entry: Types.LevelUp)
		table.insert(queue, entry)
		if not playing then
			playNext()
		end
	end
end

function LevelController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LevelUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false
	makePanel(gui)

	local popupGui = Instance.new("ScreenGui")
	popupGui.Name = "LevelUpUi"
	popupGui.ResetOnSpawn = false
	popupGui.IgnoreGuiInset = true
	popupGui.DisplayOrder = 7
	local show = makePopup(popupGui)
	Remotes.LevelUp.connect(show)

	Profile.observe(function()
		refreshUi()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("InDuel"):Connect(function()
		refreshUi()
	end)
	Responsive.watch(gui)
	Responsive.watch(popupGui)
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	popupGui.Parent = playerGui
	refreshUi()
end

return LevelController
