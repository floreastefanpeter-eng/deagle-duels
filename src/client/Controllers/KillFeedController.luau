--!strict
-- Kill feed: one line per elimination in your match, top-right under the
-- LEAVE MATCH button. Your side's names are gold, the other side's red;
-- headshots get a tag. Lines fade after Config.KillFeed.SHOW_TIME and the
-- feed clears when you go back to the lobby. Display only (KillFeed
-- remote from MatchService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local KillFeedController = {}

local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local GOLD = "#ffc428"
local RED = "#ff4a5a"
local FADE = TweenInfo.new(0.4)

local function escape(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function line(entry: Types.KillFeedEntry): string
	local killer = `<font color="{if entry.killerFriendly then GOLD else RED}">{escape(
		string.upper(entry.killer)
	)}</font>`
	local victim = `<font color="{if entry.victimFriendly then GOLD else RED}">{escape(
		string.upper(entry.victim)
	)}</font>`
	local how = if entry.headshot then `  <font color="#ffffff">[HEADSHOT]</font>  ` else "  >  "
	return killer .. how .. victim
end

function KillFeedController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "KillFeed"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 4

	local holder = Instance.new("Frame")
	holder.Name = "Lines"
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Position = UDim2.new(1, -24, 0, 66)
	holder.Size = UDim2.fromOffset(420, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder

	local order = 0
	Remotes.KillFeed.connect(function(entry: Types.KillFeedEntry)
		order += 1
		local label = Instance.new("TextLabel")
		label.Name = `Line{order}`
		label.LayoutOrder = order
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 28)
		label.BackgroundColor3 = Palette.BLACK
		label.BackgroundTransparency = 0.35
		label.FontFace = BOLD
		label.TextSize = 16
		label.TextColor3 = Palette.WHITE
		label.RichText = true
		label.Text = line(entry)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 10)
		padding.PaddingRight = UDim.new(0, 10)
		padding.Parent = label
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 5)
		c.Parent = label
		label.Parent = holder

		-- Only the newest LINES stay.
		local lines: { TextLabel } = {}
		for _, child in holder:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(lines, child)
			end
		end
		table.sort(lines, function(a: TextLabel, b: TextLabel)
			return a.LayoutOrder > b.LayoutOrder
		end)
		for i = Config.KillFeed.LINES + 1, #lines do
			lines[i]:Destroy()
		end

		task.delay(Config.KillFeed.SHOW_TIME, function()
			if label.Parent then
				local tween = TweenService:Create(label, FADE, {
					TextTransparency = 1,
					BackgroundTransparency = 1,
				})
				tween.Completed:Connect(function()
					label:Destroy()
				end)
				tween:Play()
			end
		end)
	end)

	Remotes.MatchState.connect(function(s: Types.MatchState)
		if s.phase == "None" then
			for _, child in holder:GetChildren() do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
		end
	end)

	Responsive.watch(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return KillFeedController
