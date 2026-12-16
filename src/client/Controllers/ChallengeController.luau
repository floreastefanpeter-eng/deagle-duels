--!strict
-- Challenges and rematches on your side (the server decides everything,
-- see ChallengeService):
--
--   CHALLENGE panel  every other player in the server, with a CHALLENGE
--                    button (or CANCEL for your open invite, ACCEPT when
--                    they invited you, IN MATCH when they are playing).
--   Invite card      on the right when someone challenges you: ACCEPT /
--                    DECLINE and the seconds left.
--   Rematch card     at the top in the lobby while a rematch vote is open
--                    (the end screen has its own REMATCH button, which
--                    MatchController draws from ChallengeController.rematch()).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Modes = require(ReplicatedStorage.Shared.Modes)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local ChallengeController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)
local ROW_HEIGHT = 52

local state: Types.ChallengeState = { incoming = {} }
local phase: Types.MatchPhase = "None"
local isOpen = false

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

local function button(parent: Instance, name: string, text: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.FontFace = HEAVY
	b.TextSize = 16
	b.TextColor3 = Palette.WHITE
	b.Text = text
	b.Modal = true -- frees the mouse even with the gun out
	corner(b, 6)
	b.Parent = parent
	return b
end

local function secondsLeft(at: number): number
	return math.max(0, math.ceil(at - Workspace:GetServerTimeNow()))
end

local function incomingFrom(userId: number): Types.ChallengeInvite?
	for _, invite in state.incoming do
		if invite.userId == userId then
			return invite
		end
	end
	return nil
end

---------------------------------------------------------------- API

function ChallengeController.toggle()
	isOpen = not isOpen
end

function ChallengeController.close()
	isOpen = false
end

-- Open invites to you (for the badge on the CHALLENGE button).
function ChallengeController.incomingCount(): number
	return #state.incoming
end

-- The open rematch vote, if any (for the end screen).
function ChallengeController.rematch(): typeof(state.rematch)
	return state.rematch
end

function ChallengeController.voteRematch()
	Remotes.ChallengeRequest.fire({ action = "Rematch" })
end

---------------------------------------------------------------- UI

type Row = { frame: Frame, name: TextLabel, status: TextLabel, action: TextButton, userId: number }

function ChallengeController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ChallengeUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6

	-- The player list.
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.42)
	panel.Size = UDim2.fromOffset(520, 440)
	panel.BackgroundColor3 = Palette.BLACK
	panel.BackgroundTransparency = 0.08
	panel.Visible = false
	corner(panel, 10)
	panel.Parent = gui

	local close = button(panel, "Close", "X", Palette.GREY_DARK)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(40, 36)
	close.Activated:Connect(ChallengeController.close)

	local title = label(panel, "Title", 24, Palette.RED, HEAVY)
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.fromOffset(360, 28)
	title.Text = "CHALLENGE A PLAYER"
	local mode = Modes.get(Config.Challenge.MODE)
	local rounds = if mode then mode.winRounds else 0
	local subtitle = label(panel, "Subtitle", 14, Palette.GREY_MID)
	subtitle.Position = UDim2.fromOffset(24, 46)
	subtitle.Size = UDim2.new(1, -48, 0, 18)
	subtitle.Text =
		`Friendly 1v1, first to {rounds}. Half coins, does not count for stats or missions.`

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(24, 76)
	list.Size = UDim2.new(1, -48, 1, -92)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.Name
	layout.Parent = list
	local empty = label(list, "~Empty", 16, Palette.GREY_PALE)
	empty.Size = UDim2.new(1, 0, 0, 40)
	empty.Text = "Nobody else is here yet. Invite a friend to the server!"

	local rows: { [Player]: Row } = {}
	local function addRow(player: Player)
		if player == LOCAL_PLAYER or rows[player] then
			return
		end
		local frame = Instance.new("Frame")
		frame.Name = string.lower(player.DisplayName)
		frame.Size = UDim2.new(1, -10, 0, ROW_HEIGHT)
		frame.BackgroundColor3 = Palette.GRAPHITE
		corner(frame, 8)
		frame.Parent = list
		local name = label(frame, "Name", 18, Palette.WHITE, HEAVY)
		name.Position = UDim2.fromOffset(14, 6)
		name.Size = UDim2.new(1, -180, 0, 22)
		name.Text = string.upper(player.DisplayName)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local status = label(frame, "Status", 13, Palette.GREY_MID)
		status.Position = UDim2.fromOffset(14, 28)
		status.Size = UDim2.new(1, -180, 0, 16)
		status.Text = `@{player.Name}`
		local action = button(frame, "Action", "CHALLENGE", Palette.RED)
		action.AnchorPoint = Vector2.new(1, 0.5)
		action.Position = UDim2.new(1, -10, 0.5, 0)
		action.Size = UDim2.fromOffset(150, 38)
		local userId = player.UserId
		action.Activated:Connect(function()
			local out = state.outgoing
			if out and out.userId == userId then
				Remotes.ChallengeRequest.fire({ action = "Cancel" })
			elseif incomingFrom(userId) then
				Remotes.ChallengeRequest.fire({ action = "Accept", userId = userId })
			else
				Remotes.ChallengeRequest.fire({ action = "Send", userId = userId })
			end
		end)
		rows[player] =
			{ frame = frame, name = name, status = status, action = action, userId = userId }
	end
	for _, player in Players:GetPlayers() do
		addRow(player)
	end
	Players.PlayerAdded:Connect(addRow)
	Players.PlayerRemoving:Connect(function(player)
		local row = rows[player]
		if row then
			row.frame:Destroy()
			rows[player] = nil
		end
	end)

	-- Incoming invite card (right side).
	local invite = Instance.new("Frame")
	invite.Name = "Invite"
	invite.AnchorPoint = Vector2.new(1, 0.5)
	invite.Position = UDim2.new(1, -24, 0.42, 0)
	invite.Size = UDim2.fromOffset(330, 132)
	invite.BackgroundColor3 = Palette.BLACK
	invite.BackgroundTransparency = 0.08
	invite.Visible = false
	corner(invite, 10)
	invite.Parent = gui
	local inviteBar = Instance.new("Frame")
	inviteBar.BackgroundColor3 = GOLD
	inviteBar.BorderSizePixel = 0
	inviteBar.Size = UDim2.new(0, 5, 1, 0)
	inviteBar.Parent = invite
	local inviteTitle = label(invite, "Title", 18, GOLD, HEAVY)
	inviteTitle.Position = UDim2.fromOffset(20, 12)
	inviteTitle.Size = UDim2.new(1, -36, 0, 22)
	inviteTitle.TextTruncate = Enum.TextTruncate.AtEnd
	local inviteSub = label(invite, "Sub", 14, Palette.GREY_PALE)
	inviteSub.Position = UDim2.fromOffset(20, 38)
	inviteSub.Size = UDim2.new(1, -36, 0, 18)
	local accept = button(invite, "Accept", "ACCEPT", GREEN)
	accept.Position = UDim2.fromOffset(20, 72)
	accept.Size = UDim2.fromOffset(140, 42)
	local decline = button(invite, "Decline", "DECLINE", Palette.GREY_DARK)
	decline.Position = UDim2.fromOffset(170, 72)
	decline.Size = UDim2.fromOffset(140, 42)
	accept.Activated:Connect(function()
		local first = state.incoming[1]
		if first then
			Remotes.ChallengeRequest.fire({ action = "Accept", userId = first.userId })
		end
	end)
	decline.Activated:Connect(function()
		local first = state.incoming[1]
		if first then
			Remotes.ChallengeRequest.fire({ action = "Decline", userId = first.userId })
		end
	end)

	-- Rematch card in the lobby (top centre).
	local rematchCard = Instance.new("Frame")
	rematchCard.Name = "Rematch"
	rematchCard.AnchorPoint = Vector2.new(0.5, 0)
	rematchCard.Position = UDim2.new(0.5, 0, 0, 136)
	rematchCard.Size = UDim2.fromOffset(520, 56)
	rematchCard.BackgroundColor3 = Palette.BLACK
	rematchCard.BackgroundTransparency = 0.15
	rematchCard.Visible = false
	corner(rematchCard, 8)
	rematchCard.Parent = gui
	local rematchText = label(rematchCard, "Text", 16, Palette.WHITE, HEAVY)
	rematchText.Position = UDim2.fromOffset(18, 0)
	rematchText.Size = UDim2.new(1, -190, 1, 0)
	rematchText.TextTruncate = Enum.TextTruncate.AtEnd
	local rematchButton = button(rematchCard, "Vote", "REMATCH", Palette.RED)
	rematchButton.AnchorPoint = Vector2.new(1, 0.5)
	rematchButton.Position = UDim2.new(1, -10, 0.5, 0)
	rematchButton.Size = UDim2.fromOffset(160, 40)
	rematchButton.Activated:Connect(ChallengeController.voteRematch)

	local function refresh()
		local inLobby = phase == "None"
		if not inLobby then
			isOpen = false
		end
		panel.Visible = isOpen

		-- Player rows.
		local count = 0
		for player, row in rows do
			count += 1
			local out = state.outgoing
			local busy = player:GetAttribute("InDuel") == true
			if out and out.userId == row.userId then
				row.status.Text = `INVITE SENT · {secondsLeft(out.expiresAt)}s`
				row.status.TextColor3 = GOLD
				row.action.Text = "CANCEL"
				row.action.BackgroundColor3 = Palette.GREY_DARK
				row.action.Active = true
			elseif incomingFrom(row.userId) then
				row.status.Text = "CHALLENGED YOU"
				row.status.TextColor3 = GREEN
				row.action.Text = "ACCEPT"
				row.action.BackgroundColor3 = GREEN
				row.action.Active = true
			elseif busy then
				row.status.Text = "IN A MATCH"
				row.status.TextColor3 = Palette.GREY_MID
				row.action.Text = "BUSY"
				row.action.BackgroundColor3 = Palette.GREY_DARK
				row.action.Active = false
			else
				row.status.Text = `@{player.Name}`
				row.status.TextColor3 = Palette.GREY_MID
				row.action.Text = "CHALLENGE"
				row.action.BackgroundColor3 = Palette.RED
				row.action.Active = true
			end
		end
		empty.Visible = count == 0

		-- Invite card.
		local first = state.incoming[1]
		invite.Visible = first ~= nil and (inLobby or phase == "MatchOver")
		if first then
			local more = #state.incoming - 1
			inviteTitle.Text = `{string.upper(first.name)} CHALLENGES YOU`
			inviteSub.Text = `Friendly 1v1 · {secondsLeft(first.expiresAt)}s`
				.. (if more > 0 then ` · +{more} more` else "")
		end

		-- Rematch card (the end screen shows its own button).
		local rematch = state.rematch
		rematchCard.Visible = rematch ~= nil and inLobby
		if rematch then
			rematchText.Text =
				`REMATCH VS {string.upper(rematch.opponent)} · {rematch.votes}/{rematch.needed} · {secondsLeft(
					rematch.endsAt
				)}s`
			rematchButton.Text = if rematch.voted then "WAITING..." else "REMATCH"
			rematchButton.BackgroundColor3 = if rematch.voted
				then Palette.GREY_DARK
				else Palette.RED
		end
	end

	Remotes.ChallengeState.connect(function(s: Types.ChallengeState)
		state = s
		refresh()
	end)
	Remotes.MatchState.connect(function(s: Types.MatchState)
		phase = s.phase
		refresh()
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			refresh()
		end
	end)

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
end

return ChallengeController
