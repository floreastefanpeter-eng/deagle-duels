--!strict
-- Match screens on your side. Nothing here decides anything: the buttons
-- send a MatchRequest and the server answers with QueueState / MatchState.
--
--   Lobby:     PLAY 1V1 and TRAIN VS BOT buttons; SEARCHING + CANCEL while
--              you wait for an opponent.
--   In match:  score and round at the top, round timer, 3-2-1 countdown,
--              round result, your health bar, LEAVE MATCH (click twice).
--   Vote:      three map cards with live vote counts and a timer.
--   End:       VICTORY / DEFEAT, final score, coins earned, PLAY AGAIN,
--              REMATCH (when the server offers one) and LOBBY.
--   Challenge: CHALLENGE button opens the player list (ChallengeController).
--   Stats:     STATS button in the lobby shows your saved stats.
--   Shop:      SHOP button opens the shop (ShopController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local ShopController = require(script.Parent.ShopController)
local RankedController = require(script.Parent.RankedController)
local Ranks = require(ReplicatedStorage.Shared.Ranks)
local Modes = require(ReplicatedStorage.Shared.Modes)
local DailyController = require(script.Parent.DailyController)
local ChallengeController = require(script.Parent.ChallengeController)
local LevelController = require(script.Parent.LevelController)
local AchievementController = require(script.Parent.AchievementController)
local Levels = require(ReplicatedStorage.Shared.Levels)
local SettingsController = require(script.Parent.SettingsController)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local MatchController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local LEAVE_CONFIRM_TIME = 3

local state: Types.MatchState? = nil
local queueState: Types.QueueState = { queued = false, waiting = 0, ranked = false, mode = "Duel" }
local lastWasBot = false
local lastWasRanked = false
local lastMode = "Duel"
local profile: Types.ProfileView? = nil
local statsOpen = false
local endHidden = false

---------------------------------------------------------------- building blocks

local function text(
	parent: Instance,
	name: string,
	size: number,
	color: Color3,
	font: Font?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = font or BOLD
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.6
	label.Text = ""
	label.Parent = parent
	return label
end

local function button(parent: Instance, name: string, label: string, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.FontFace = HEAVY
	b.TextSize = 20
	b.TextColor3 = Palette.WHITE
	b.Text = label
	b.Size = UDim2.fromOffset(220, 52)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = b
	b.Parent = parent
	return b
end

local function row(parent: Instance, name: string, position: UDim2, anchor: Vector2): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = anchor
	frame.Position = position
	frame.Size = UDim2.fromOffset(0, 52)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	frame.Parent = parent
	return frame
end

---------------------------------------------------------------- UI

type Ui = {
	gui: ScreenGui,
	lobby: Frame,
	menu: Frame,
	modeButton: TextButton,
	dailyButton: TextButton,
	challengeButton: TextButton,
	levelButton: TextButton,
	rematch: TextButton,
	play: TextButton,
	bot: TextButton,
	searching: Frame,
	searchingText: TextLabel,
	hud: Frame,
	score: TextLabel,
	round: TextLabel,
	timer: TextLabel,
	centre: TextLabel,
	centreSub: TextLabel,
	health: Frame,
	healthFill: Frame,
	healthText: TextLabel,
	leave: TextButton,
	finish: Frame,
	finishTitle: TextLabel,
	finishScore: TextLabel,
	finishReason: TextLabel,
	finishCoins: TextLabel,
	stats: Frame,
	statsText: TextLabel,
	vote: Frame,
	voteTitle: TextLabel,
	voteCards: { TextButton },
}

local function makeUi(): Ui
	local gui = Instance.new("ScreenGui")
	gui.Name = "MatchUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 4

	-- Lobby buttons, bottom centre above the hotbar.
	local lobby = row(gui, "Lobby", UDim2.new(0.5, 0, 1, -96), Vector2.new(0.5, 1))
	local play = button(lobby, "Play", "PLAY 1V1", Palette.RED)
	play.Size = UDim2.fromOffset(170, 52)
	play.LayoutOrder = 1
	-- The featured (rotating) mode, with the time until it changes.
	local modeButton = button(lobby, "Mode", "", Palette.RED)
	modeButton.Size = UDim2.fromOffset(210, 52)
	modeButton.TextSize = 17
	modeButton.LayoutOrder = 2
	modeButton.Activated:Connect(function()
		Remotes.MatchRequest.fire("Mode")
	end)
	local rankedButton = button(lobby, "Ranked", "RANKED", Palette.RED_DARK)
	rankedButton.Size = UDim2.fromOffset(150, 52)
	rankedButton.LayoutOrder = 3
	local bot = button(lobby, "Bot", "TRAIN VS BOT", Palette.GREY_DARK)
	bot.Size = UDim2.fromOffset(180, 52)
	bot.LayoutOrder = 4
	local range = button(lobby, "Range", "AIM RANGE", Palette.GREY_DARK)
	range.Size = UDim2.fromOffset(160, 52)
	range.LayoutOrder = 5
	range.Activated:Connect(function()
		Remotes.RangeRequest.fire("Start")
	end)

	-- Smaller buttons in a row above: screens you open.
	local menu = row(gui, "Menu", UDim2.new(0.5, 0, 1, -160), Vector2.new(0.5, 1))
	menu.Size = UDim2.fromOffset(0, 44)
	local function closeOthers(keep: string)
		if keep ~= "Stats" then
			statsOpen = false
		end
		if keep ~= "Shop" then
			ShopController.close()
		end
		if keep ~= "Ranks" then
			RankedController.close()
		end
		if keep ~= "Daily" then
			DailyController.close()
		end
		if keep ~= "Settings" then
			SettingsController.close()
		end
		if keep ~= "Challenge" then
			ChallengeController.close()
		end
		if keep ~= "Level" then
			LevelController.close()
		end
		if keep ~= "Awards" then
			AchievementController.close()
		end
	end
	local awardsButton = button(menu, "Awards", "AWARDS", Palette.GREY_DARK)
	awardsButton.Size = UDim2.fromOffset(120, 44)
	awardsButton.LayoutOrder = 6
	awardsButton.Activated:Connect(function()
		closeOthers("Awards")
		AchievementController.toggle()
	end)
	local levelButton = button(menu, "Level", "LV 1", GOLD)
	levelButton.Size = UDim2.fromOffset(110, 44)
	levelButton.TextColor3 = Palette.BLACK
	levelButton.LayoutOrder = -1
	levelButton.Activated:Connect(function()
		closeOthers("Level")
		LevelController.toggle()
	end)
	local challengeButton = button(menu, "Challenge", "CHALLENGE", Palette.RED_DARK)
	challengeButton.Size = UDim2.fromOffset(160, 44)
	challengeButton.LayoutOrder = 0
	challengeButton.Activated:Connect(function()
		closeOthers("Challenge")
		ChallengeController.toggle()
	end)
	local statsButton = button(menu, "Stats", "STATS", Palette.GREY_DARK)
	statsButton.Size = UDim2.fromOffset(120, 44)
	statsButton.LayoutOrder = 1
	local shopButton = button(menu, "Shop", "SHOP", GOLD)
	shopButton.Size = UDim2.fromOffset(120, 44)
	shopButton.TextColor3 = Palette.BLACK
	shopButton.LayoutOrder = 2
	shopButton.Activated:Connect(function()
		closeOthers("Shop")
		ShopController.toggle()
	end)
	local ranksButton = button(menu, "Ranks", "RANKS", Palette.GREY_DARK)
	ranksButton.Size = UDim2.fromOffset(120, 44)
	ranksButton.LayoutOrder = 3
	ranksButton.Activated:Connect(function()
		closeOthers("Ranks")
		RankedController.toggle()
	end)
	local dailyButton = button(menu, "Daily", "DAILY", Palette.GREY_DARK)
	dailyButton.Size = UDim2.fromOffset(120, 44)
	dailyButton.LayoutOrder = 4
	dailyButton.Activated:Connect(function()
		closeOthers("Daily")
		DailyController.toggle()
	end)
	local settingsButton = button(menu, "Settings", "SETTINGS", Palette.GREY_DARK)
	settingsButton.Size = UDim2.fromOffset(130, 44)
	settingsButton.LayoutOrder = 5
	settingsButton.Activated:Connect(function()
		closeOthers("Settings")
		SettingsController.toggle()
	end)
	rankedButton.Activated:Connect(function()
		Remotes.MatchRequest.fire("Ranked")
	end)

	-- Stats panel (above the lobby buttons).
	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.AnchorPoint = Vector2.new(0.5, 1)
	stats.Position = UDim2.new(0.5, 0, 1, -216)
	stats.Size = UDim2.fromOffset(420, 230)
	stats.BackgroundColor3 = Palette.BLACK
	stats.BackgroundTransparency = 0.2
	stats.Visible = false
	stats.Parent = gui
	local statsCorner = Instance.new("UICorner")
	statsCorner.CornerRadius = UDim.new(0, 8)
	statsCorner.Parent = stats
	local statsTitle = text(stats, "Title", 22, Palette.RED, HEAVY)
	statsTitle.Position = UDim2.fromOffset(20, 12)
	statsTitle.Size = UDim2.new(1, -40, 0, 26)
	statsTitle.TextXAlignment = Enum.TextXAlignment.Left
	statsTitle.Text = "YOUR STATS"
	local statsText = text(stats, "Body", 18, Palette.WHITE)
	statsText.Position = UDim2.fromOffset(20, 48)
	statsText.Size = UDim2.new(1, -40, 1, -60)
	statsText.TextXAlignment = Enum.TextXAlignment.Left
	statsText.TextYAlignment = Enum.TextYAlignment.Top
	statsText.LineHeight = 1.25
	statsButton.Activated:Connect(function()
		local open = not statsOpen
		closeOthers("Stats")
		statsOpen = open
	end)

	local searching = row(gui, "Searching", UDim2.new(0.5, 0, 1, -96), Vector2.new(0.5, 1))
	local searchingText = text(searching, "Text", 20, Palette.WHITE)
	searchingText.Size = UDim2.fromOffset(360, 52)
	searchingText.LayoutOrder = 1
	local cancel = button(searching, "Cancel", "CANCEL", Palette.GREY_DARK)
	cancel.Size = UDim2.fromOffset(140, 52)
	cancel.LayoutOrder = 2
	searching.Visible = false

	-- Match HUD.
	local hud = Instance.new("Frame")
	hud.Name = "Hud"
	hud.Size = UDim2.fromScale(1, 1)
	hud.BackgroundTransparency = 1
	hud.Visible = false
	hud.Parent = gui

	local score = text(hud, "Score", 30, Palette.WHITE, HEAVY)
	score.AnchorPoint = Vector2.new(0.5, 0)
	score.Position = UDim2.fromOffset(0, 16) + UDim2.fromScale(0.5, 0)
	score.Size = UDim2.fromOffset(900, 36)
	local round = text(hud, "Round", 14, Palette.GREY_PALE)
	round.AnchorPoint = Vector2.new(0.5, 0)
	round.Position = UDim2.new(0.5, 0, 0, 54)
	round.Size = UDim2.fromOffset(640, 18)
	local timer = text(hud, "Timer", 22, Palette.WHITE, HEAVY)
	timer.AnchorPoint = Vector2.new(0.5, 0)
	timer.Position = UDim2.new(0.5, 0, 0, 74)
	timer.Size = UDim2.fromOffset(200, 26)

	local centre = text(hud, "Centre", 96, Palette.WHITE, HEAVY)
	centre.AnchorPoint = Vector2.new(0.5, 0.5)
	centre.Position = UDim2.fromScale(0.5, 0.36)
	centre.Size = UDim2.fromOffset(800, 100)
	local centreSub = text(hud, "CentreSub", 22, Palette.WHITE)
	centreSub.AnchorPoint = Vector2.new(0.5, 0.5)
	centreSub.Position = UDim2.new(0.5, 0, 0.36, 70)
	centreSub.Size = UDim2.fromOffset(800, 28)

	local health = Instance.new("Frame")
	health.Name = "Health"
	health.AnchorPoint = Vector2.new(0, 1)
	health.Position = UDim2.new(0, 32, 1, -32)
	health.Size = UDim2.fromOffset(260, 18)
	health.BackgroundColor3 = Palette.BLACK
	health.BackgroundTransparency = 0.3
	health.BorderSizePixel = 0
	health.Parent = hud
	local healthFill = Instance.new("Frame")
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.BackgroundColor3 = Palette.WHITE
	healthFill.BorderSizePixel = 0
	healthFill.Parent = health
	local healthText = text(health, "Text", 16, Palette.WHITE)
	healthText.AnchorPoint = Vector2.new(0, 1)
	healthText.Position = UDim2.fromOffset(0, -4)
	healthText.Size = UDim2.fromOffset(200, 20)
	healthText.TextXAlignment = Enum.TextXAlignment.Left

	local leave = button(hud, "Leave", "LEAVE MATCH", Palette.GREY_DARK)
	leave.AnchorPoint = Vector2.new(1, 0)
	leave.Position = UDim2.new(1, -24, 0, 16)
	leave.Size = UDim2.fromOffset(190, 38)
	leave.TextSize = 15

	-- End screen.
	local finish = Instance.new("Frame")
	finish.Name = "Finish"
	finish.Size = UDim2.fromScale(1, 1)
	finish.BackgroundColor3 = Palette.BLACK
	finish.BackgroundTransparency = 0.35
	finish.Visible = false
	finish.Parent = gui
	local finishTitle = text(finish, "Title", 110, Palette.WHITE, HEAVY)
	finishTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	finishTitle.Position = UDim2.fromScale(0.5, 0.32)
	finishTitle.Size = UDim2.fromOffset(900, 120)
	local finishScore = text(finish, "Score", 40, Palette.WHITE, HEAVY)
	finishScore.AnchorPoint = Vector2.new(0.5, 0.5)
	finishScore.Position = UDim2.fromScale(0.5, 0.45)
	finishScore.Size = UDim2.fromOffset(900, 48)
	local finishReason = text(finish, "Reason", 20, Palette.GREY_PALE)
	finishReason.AnchorPoint = Vector2.new(0.5, 0.5)
	finishReason.Position = UDim2.fromScale(0.5, 0.52)
	finishReason.Size = UDim2.fromOffset(900, 26)
	local finishCoins = text(finish, "Coins", 26, GOLD, HEAVY)
	finishCoins.AnchorPoint = Vector2.new(0.5, 0.5)
	finishCoins.Position = UDim2.fromScale(0.5, 0.57)
	finishCoins.Size = UDim2.fromOffset(900, 30)
	local actions = row(finish, "Actions", UDim2.fromScale(0.5, 0.64), Vector2.new(0.5, 0.5))
	local again = button(actions, "Again", "PLAY AGAIN", Palette.RED)
	again.LayoutOrder = 1
	local rematch = button(actions, "Rematch", "REMATCH", GOLD)
	rematch.TextColor3 = Palette.BLACK
	rematch.LayoutOrder = 2
	rematch.Visible = false
	rematch.Activated:Connect(ChallengeController.voteRematch)
	local toLobby = button(actions, "Lobby", "LOBBY", Palette.GREY_DARK)
	toLobby.LayoutOrder = 3

	-- Map vote: title + three cards.
	local vote = Instance.new("Frame")
	vote.Name = "Vote"
	vote.Size = UDim2.fromScale(1, 1)
	vote.BackgroundColor3 = Palette.BLACK
	vote.BackgroundTransparency = 0.45
	vote.Visible = false
	vote.Parent = gui
	local voteTitle = text(vote, "Title", 34, Palette.WHITE, HEAVY)
	voteTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	voteTitle.Position = UDim2.fromScale(0.5, 0.3)
	voteTitle.Size = UDim2.fromOffset(900, 40)
	local cards = row(vote, "Cards", UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	cards.Size = UDim2.fromOffset(0, 150)
	local voteCards = {}
	for i = 1, Config.Maps.VOTE_OPTIONS do
		local card = button(cards, `Card{i}`, "", Palette.GREY_DARK)
		card.Size = UDim2.fromOffset(240, 150)
		card.LayoutOrder = i
		card.Modal = true -- frees the mouse even with the gun out
		card.TextSize = 24
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Mine"
		stroke.Thickness = 4
		stroke.Color = GOLD
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Enabled = false
		stroke.Parent = card
		card.Activated:Connect(function()
			local s = state
			local options = s and s.mapOptions
			local id = options and options[i]
			if id then
				Remotes.MapVote.fire(id)
			end
		end)
		table.insert(voteCards, card)
	end

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	play.Activated:Connect(function()
		Remotes.MatchRequest.fire("Queue")
	end)
	bot.Activated:Connect(function()
		Remotes.MatchRequest.fire("Bot")
	end)
	cancel.Activated:Connect(function()
		Remotes.MatchRequest.fire("Leave")
	end)
	local confirmUntil = 0
	leave.Activated:Connect(function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			Remotes.MatchRequest.fire("Leave")
		else
			confirmUntil = os.clock() + LEAVE_CONFIRM_TIME
		end
	end)
	RunService.RenderStepped:Connect(function()
		local confirming = os.clock() < confirmUntil
		leave.Text = if confirming then "CLICK AGAIN TO LEAVE" else "LEAVE MATCH"
		leave.BackgroundColor3 = if confirming then Palette.RED else Palette.GREY_DARK
	end)
	again.Activated:Connect(function()
		endHidden = true
		Remotes.MatchRequest.fire(
			if lastWasBot
				then "Bot"
				elseif lastWasRanked then "Ranked"
				elseif lastMode ~= "Duel" then "Mode"
				else "Queue"
		)
	end)
	toLobby.Activated:Connect(function()
		endHidden = true
	end)

	return {
		gui = gui,
		lobby = lobby,
		menu = menu,
		modeButton = modeButton,
		dailyButton = dailyButton,
		challengeButton = challengeButton,
		levelButton = levelButton,
		rematch = rematch,
		play = play,
		bot = bot,
		searching = searching,
		searchingText = searchingText,
		hud = hud,
		score = score,
		round = round,
		timer = timer,
		centre = centre,
		centreSub = centreSub,
		health = health,
		healthFill = healthFill,
		healthText = healthText,
		leave = leave,
		finish = finish,
		finishTitle = finishTitle,
		finishScore = finishScore,
		finishReason = finishReason,
		finishCoins = finishCoins,
		stats = stats,
		statsText = statsText,
		vote = vote,
		voteTitle = voteTitle,
		voteCards = voteCards,
	}
end

local function mapName(id: string): string
	for _, entry in Config.Maps.LIST do
		if entry.id == id then
			return entry.name
		end
	end
	return id
end

---------------------------------------------------------------- updates

local function outcomeColor(outcome: Types.Outcome?): Color3
	if outcome == "Win" then
		return GOLD
	elseif outcome == "Loss" then
		return Palette.RED
	end
	return Palette.WHITE
end

local function pop(label: TextLabel)
	label.TextTransparency = 0
	label.Size = UDim2.fromOffset(800, 140)
	TweenService:Create(label, TweenInfo.new(0.25, Enum.EasingStyle.Back), {
		Size = UDim2.fromOffset(800, 100),
	}):Play()
end

local lastCountdown = -1
local fightShownAt = -math.huge

local function refresh(ui: Ui)
	local s = state
	local inMatch = s ~= nil and s.phase ~= "None"
	local inRange = LOCAL_PLAYER:GetAttribute("InRange") == true

	ui.lobby.Visible = not inMatch and not queueState.queued and not inRange
	ui.menu.Visible = not inMatch and not inRange
	local featured, changesAt = Modes.featured()
	local featuredMode = Modes.get(featured)
	local minutes = math.max(1, math.ceil((changesAt - Workspace:GetServerTimeNow()) / 60))
	ui.modeButton.Text =
		`PLAY {if featuredMode then featuredMode.name else featured}\n{minutes} MIN LEFT`
	local p0 = profile
	local unfinished = 0
	if p0 then
		for _, mission in p0.daily do
			if not mission.done then
				unfinished += 1
			end
		end
	end
	ui.dailyButton.Text = if unfinished > 0 then `DAILY · {unfinished}` else "DAILY"
	ui.levelButton.Text = if p0 then `LV {(Levels.levelOf(p0.xp))}` else "LV 1"
	local invites = ChallengeController.incomingCount()
	ui.challengeButton.Text = if invites > 0 then `CHALLENGE · {invites}` else "CHALLENGE"
	local rematch = ChallengeController.rematch()
	ui.rematch.Visible = rematch ~= nil
	if rematch then
		ui.rematch.Text = if rematch.voted
			then `WAITING {rematch.votes}/{rematch.needed}`
			else `REMATCH {rematch.votes}/{rematch.needed}`
	end
	ui.stats.Visible = statsOpen and not inMatch
	local p = profile
	if p then
		local ratio = if p.deaths > 0 then p.kills / p.deaths else p.kills
		local headshotRate = if p.kills > 0
			then math.floor(p.headshots / p.kills * 100 + 0.5)
			else 0
		ui.statsText.Text = table.concat({
			`WINS  {p.wins}     LOSSES  {p.losses}     MATCHES  {p.matches}`,
			`KILLS  {p.kills}     DEATHS  {p.deaths}     K/D  {string.format("%.2f", ratio)}`,
			`HEADSHOTS  {p.headshots}  ({headshotRate}%)`,
			`COINS  {p.coins}`,
			`RANK  {string.upper((Ranks.tierOf(p.mmr)).name)} · {p.mmr} MMR`,
		}, "\n")
	else
		ui.statsText.Text = "Loading..."
	end
	ui.searching.Visible = not inMatch and queueState.queued
	local queuedMode = Modes.get(queueState.mode)
	local needed = if queuedMode then Modes.players(queuedMode) else 2
	ui.searchingText.Text = if queueState.ranked
		then `SEARCHING RANKED · {queueState.waiting} IN QUEUE`
		elseif
			queueState.mode ~= "Duel" and queuedMode
		then `{queuedMode.name} · {queueState.waiting}/{needed} PLAYERS`
		else `SEARCHING FOR OPPONENT · {queueState.waiting} IN QUEUE`
	ui.hud.Visible = inMatch and s ~= nil and s.phase ~= "MatchOver" and s.phase ~= "Vote"
	ui.vote.Visible = s ~= nil and s.phase == "Vote"
	ui.finish.Visible = inMatch and s ~= nil and s.phase == "MatchOver" and not endHidden
	if not (s and inMatch) then
		return
	end

	if s.phase == "Vote" then
		local left = math.max(0, math.ceil(s.endsAt - Workspace:GetServerTimeNow()))
		ui.voteTitle.Text = `VOTE FOR THE MAP · VS {string.upper(s.opponent)} · {left}`
		local options = s.mapOptions or {}
		local votes = s.votes or {}
		for i, card in ui.voteCards do
			local id = options[i]
			card.Visible = id ~= nil
			if id then
				local n = votes[id] or 0
				card.Text = `{string.upper(mapName(id))}\n{n} VOTE{if n == 1 then "" else "S"}`
				local mine = s.myVote == id
				card.BackgroundColor3 = if mine then Palette.RED else Palette.GREY_DARK
				local stroke = card:FindFirstChild("Mine")
				if stroke and stroke:IsA("UIStroke") then
					stroke.Enabled = mine
				end
			end
		end
		return
	end

	local mine = if s.teammates then `YOU & {string.upper(s.teammates)}` else "YOU"
	ui.score.Text = `{mine}  {s.myScore} : {s.theirScore}  {string.upper(s.opponent)}`
	local modeTag = if s.ranked
		then "RANKED"
		elseif s.friendly then `FRIENDLY {s.modeName}`
		else s.modeName
	ui.round.Text =
		`{modeTag} · {string.upper(mapName(s.mapId))} · ROUND {s.round} · FIRST TO {s.winRounds}`

	local remaining = math.max(0, s.endsAt - Workspace:GetServerTimeNow())
	if s.phase == "Live" then
		local seconds = math.ceil(remaining)
		ui.timer.Text = string.format("%d:%02d", seconds // 60, seconds % 60)
		ui.timer.TextColor3 = if seconds <= 10 then Palette.RED else Palette.WHITE
	else
		ui.timer.Text = ""
	end

	-- Big text in the middle: 3-2-1, FIGHT!, round result.
	if s.phase == "Countdown" then
		local n = math.max(1, math.ceil(remaining))
		ui.centre.Text = tostring(n)
		ui.centre.TextColor3 = Palette.WHITE
		ui.centreSub.Text = if s.round == 1 then `VS {string.upper(s.opponent)}` else ""
		if n ~= lastCountdown then
			lastCountdown = n
			pop(ui.centre)
		end
	elseif s.phase == "Live" and s.steady then
		-- Quick draw: wait for it...
		lastCountdown = -1
		ui.centre.Text = "STEADY..."
		ui.centre.TextColor3 = Palette.WHITE
		ui.centreSub.Text = "KEEP YOUR GUN HOLSTERED · DRAWING EARLY LOSES THE ROUND"
	elseif s.phase == "Live" and s.drawAt then
		local since = Workspace:GetServerTimeNow() - s.drawAt
		ui.centre.Text = if since < 1.2 then "DRAW!" else ""
		ui.centre.TextColor3 = Palette.RED
		ui.centreSub.Text = if since < 1.2 then "PRESS 1 AND SHOOT · ANY HIT KILLS" else ""
	elseif s.phase == "Live" then
		lastCountdown = -1
		local since = os.clock() - fightShownAt
		ui.centre.Text = if since < 0.8 then "FIGHT!" else ""
		ui.centre.TextColor3 = Palette.RED
		ui.centreSub.Text = ""
	elseif s.phase == "RoundOver" then
		ui.centre.Text = if s.outcome == "Win"
			then "ROUND WON"
			elseif s.outcome == "Loss" then "ROUND LOST"
			else "DRAW"
		ui.centre.TextColor3 = outcomeColor(s.outcome)
		ui.centreSub.Text = s.reason or ""
	end

	-- Health bar.
	local character = LOCAL_PLAYER.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health = if humanoid then math.max(0, humanoid.Health) else 0
	local max = if humanoid then humanoid.MaxHealth else 100
	ui.healthFill.Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1)
	ui.healthFill.BackgroundColor3 = if health <= max * 0.35 then Palette.RED else Palette.WHITE
	ui.healthText.Text = `{math.ceil(health)} HP`
end

local function showFinish(ui: Ui, s: Types.MatchState)
	ui.finishTitle.Text = if s.outcome == "Win" then "VICTORY" else "DEFEAT"
	ui.finishTitle.TextColor3 = outcomeColor(s.outcome)
	ui.finishScore.Text = `{s.myScore} : {s.theirScore}  VS  {string.upper(s.opponent)}`
	ui.finishReason.Text = s.reason or ""
	local coins = s.coinsEarned
	local parts: { string } = {}
	if coins and coins > 0 then
		table.insert(parts, `+{coins} COINS`)
	end
	local xp = s.xpEarned
	if xp and xp > 0 then
		table.insert(parts, `+{xp} XP`)
	end
	local change, mmr = s.mmrChange, s.mmr
	if s.ranked and change and mmr then
		local sign = if change >= 0 then "+" else ""
		table.insert(parts, `{sign}{change} MMR · {string.upper((Ranks.tierOf(mmr)).name)} {mmr}`)
	end
	ui.finishCoins.Text = table.concat(parts, "    ")
end

function MatchController.start()
	local ui = makeUi()

	Profile.observe(function(view: Types.ProfileView)
		profile = view
	end)
	Remotes.QueueState.connect(function(q: Types.QueueState)
		queueState = q
	end)
	Remotes.MatchState.connect(function(s: Types.MatchState)
		local previous = state
		state = s
		if s.phase ~= "None" then
			lastWasBot = s.vsBot
			lastWasRanked = s.ranked
			lastMode = s.mode
		end
		if s.phase == "Live" and (previous == nil or previous.phase ~= "Live") then
			fightShownAt = os.clock()
			pop(ui.centre)
		elseif
			s.phase == "RoundOver"
			or (
				s.phase == "Live"
				and s.drawAt ~= nil
				and previous ~= nil
				and previous.steady == true
			)
		then
			pop(ui.centre)
		elseif s.phase == "MatchOver" then
			endHidden = false
			showFinish(ui, s)
		elseif s.phase == "Vote" then
			queueState = { queued = false, waiting = 0, ranked = false, mode = "Duel" }
		end
	end)

	-- 20 times a second is plenty for timers and text (saves work on
	-- phones compared to every frame).
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since >= 0.05 then
			since = 0
			refresh(ui)
		end
	end)
end

return MatchController
