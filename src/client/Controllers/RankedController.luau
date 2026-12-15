--!strict
-- The RANKS screen (RANKS button in the lobby): your tier, MMR and the
-- progress to the next tier, placement matches left, this season's
-- results and end date, and the global top list (Leaderboard remote).
-- Display only: MMR and the list are decided and saved by the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local RankedController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local ROW_HEIGHT = 26

local isOpen = false
local board: Types.LeaderboardView? = nil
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

function RankedController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function RankedController.close()
	isOpen = false
	refreshUi()
end

local function daysLeft(endsAt: number?): string
	if not endsAt then
		return ""
	end
	local seconds = endsAt - os.time()
	if seconds <= 0 then
		return " · ENDING"
	end
	local days = math.floor(seconds / 86400)
	return if days >= 1
		then ` · {days} DAYS LEFT`
		else ` · {math.ceil(seconds / 3600)} HOURS LEFT`
end

local function makeUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RankedUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.47)
	panel.Size = UDim2.fromOffset(760, 500)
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
	close.Activated:Connect(RankedController.close)

	-- Left: you.
	local season = label(panel, "Season", 16, Palette.GREY_PALE)
	season.Position = UDim2.fromOffset(24, 18)
	season.Size = UDim2.fromOffset(320, 20)
	local tier = label(panel, "Tier", 44, Palette.WHITE, HEAVY)
	tier.Position = UDim2.fromOffset(24, 46)
	tier.Size = UDim2.fromOffset(320, 50)
	local mmr = label(panel, "Mmr", 22, Palette.WHITE, HEAVY)
	mmr.Position = UDim2.fromOffset(24, 100)
	mmr.Size = UDim2.fromOffset(320, 26)
	local bar = Instance.new("Frame")
	bar.Name = "Progress"
	bar.Position = UDim2.fromOffset(24, 136)
	bar.Size = UDim2.fromOffset(300, 12)
	bar.BackgroundColor3 = Palette.GREY_DARK
	bar.BorderSizePixel = 0
	corner(bar, 6)
	bar.Parent = panel
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	corner(fill, 6)
	fill.Parent = bar
	local nextLabel = label(panel, "Next", 14, Palette.GREY_MID)
	nextLabel.Position = UDim2.fromOffset(24, 154)
	nextLabel.Size = UDim2.fromOffset(320, 18)
	local details = label(panel, "Details", 17, Palette.WHITE)
	details.Position = UDim2.fromOffset(24, 190)
	details.Size = UDim2.fromOffset(320, 160)
	details.TextYAlignment = Enum.TextYAlignment.Top
	details.LineHeight = 1.3
	details.TextWrapped = true
	local tiers = label(panel, "Tiers", 13, Palette.GREY_MID)
	tiers.Position = UDim2.fromOffset(24, 360)
	tiers.Size = UDim2.fromOffset(320, 120)
	tiers.TextYAlignment = Enum.TextYAlignment.Top
	tiers.TextWrapped = true
	tiers.RichText = true
	local tierLines: { string } = {}
	for _, t in Ranks.TIERS do
		local hex = t.color:ToHex()
		local reward = Config.Ranked.SEASON_REWARDS[t.name] or 0
		table.insert(
			tierLines,
			`<font color="#{hex}">{string.upper(t.name)}</font> {t.min}+  ·  season reward {reward}`
		)
	end
	tiers.Text = table.concat(tierLines, "\n")

	-- Right: top list.
	local topTitle = label(panel, "TopTitle", 20, Palette.RED, HEAVY)
	topTitle.Position = UDim2.fromOffset(370, 18)
	topTitle.Size = UDim2.fromOffset(300, 24)
	topTitle.Text = "TOP PLAYERS"
	local list = Instance.new("ScrollingFrame")
	list.Name = "Top"
	list.Position = UDim2.fromOffset(370, 52)
	list.Size = UDim2.new(1, -394, 1, -76)
	list.BackgroundColor3 = Palette.GRAPHITE
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	corner(list, 8)
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local empty = label(list, "Empty", 15, Palette.GREY_MID)
	empty.Size = UDim2.new(1, 0, 0, 60)
	empty.TextXAlignment = Enum.TextXAlignment.Center
	empty.TextWrapped = true
	empty.Text =
		`No ranked players yet. Finish {Config.Ranked.PLACEMENT_MATCHES} ranked matches to appear here.`

	local rows: { Frame } = {}
	local function drawBoard()
		for _, r in rows do
			r:Destroy()
		end
		table.clear(rows)
		local view = board
		local entries = if view then view.entries else {}
		empty.Visible = #entries == 0
		for _, entry in entries do
			local r = Instance.new("Frame")
			r.Name = `Row{entry.rank}`
			r.LayoutOrder = entry.rank
			r.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
			r.BackgroundTransparency = if entry.userId == LOCAL_PLAYER.UserId then 0.6 else 1
			r.BackgroundColor3 = Palette.RED
			r.BorderSizePixel = 0
			local t = Ranks.tierOf(entry.mmr)
			local place = label(r, "Place", 15, Palette.GREY_PALE, HEAVY)
			place.Position = UDim2.fromOffset(10, 0)
			place.Size = UDim2.fromOffset(36, ROW_HEIGHT)
			place.Text = `#{entry.rank}`
			local name = label(r, "Name", 15, Palette.WHITE)
			name.Position = UDim2.fromOffset(50, 0)
			name.Size = UDim2.new(1, -170, 0, ROW_HEIGHT)
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.Text = entry.name
			local value = label(r, "Mmr", 15, t.color, HEAVY)
			value.AnchorPoint = Vector2.new(1, 0)
			value.Position = UDim2.new(1, -12, 0, 0)
			value.Size = UDim2.fromOffset(120, ROW_HEIGHT)
			value.TextXAlignment = Enum.TextXAlignment.Right
			value.Text = `{entry.mmr} · {string.upper(t.name)}`
			r.Parent = list
			table.insert(rows, r)
		end
	end

	refreshUi = function()
		if LOCAL_PLAYER:GetAttribute("InDuel") == true then
			isOpen = false
		end
		gui.Enabled = isOpen
		if not isOpen then
			return
		end
		local current, endsAt = Ranks.season()
		local view = board
		if view and view.season == current.id then
			endsAt = view.endsAt
		end
		season.Text = `{string.upper(current.name)}{daysLeft(endsAt)}`
		local p = Profile.get()
		if not p then
			tier.Text = "..."
			mmr.Text = ""
			details.Text = "Loading..."
			return
		end
		local t, index = Ranks.tierOf(p.mmr)
		tier.Text = string.upper(t.name)
		tier.TextColor3 = t.color
		mmr.Text = `{p.mmr} MMR`
		local nextTier = Ranks.TIERS[index + 1]
		fill.BackgroundColor3 = t.color
		if nextTier then
			local span = nextTier.min - t.min
			fill.Size = UDim2.fromScale(math.clamp((p.mmr - t.min) / span, 0, 1), 1)
			nextLabel.Text = `{nextTier.min - p.mmr} MMR TO {string.upper(nextTier.name)}`
		else
			fill.Size = UDim2.fromScale(1, 1)
			nextLabel.Text = "HIGHEST TIER"
		end
		local placementsLeft = math.max(0, Config.Ranked.PLACEMENT_MATCHES - p.rankedMatches)
		local lines = {
			`THIS SEASON  {p.rankedWins} W  ·  {p.rankedLosses} L`,
			`BEST  {string.upper((Ranks.tierOf(p.peakMmr)).name)} {p.peakMmr}`,
		}
		if placementsLeft > 0 then
			table.insert(
				lines,
				`{placementsLeft} PLACEMENT MATCH{if placementsLeft == 1 then "" else "ES"} LEFT`
			)
		end
		table.insert(lines, "Ranked is played on Ranked Arena, no map vote.")
		details.Text = table.concat(lines, "\n")
	end

	Remotes.Leaderboard.connect(function(view: Types.LeaderboardView)
		board = view
		drawBoard()
		refreshUi()
	end)
	Profile.observe(function()
		refreshUi()
	end)
	LOCAL_PLAYER:GetAttributeChangedSignal("InDuel"):Connect(function()
		refreshUi()
	end)
	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	drawBoard()
	refreshUi()
end

function RankedController.start()
	makeUi()
end

return RankedController
