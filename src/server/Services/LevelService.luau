--!strict
-- Account level, XP, the reward road and titles (numbers in Shared/Levels
-- and Config.Levels).
--
--   LevelService.addXp(player, amount)  MatchService calls it after every
--       match. Every level reached gives its road reward right away (coins,
--       a skin, or a title; a skin you already own turns into its
--       duplicate refund in coins), and the player gets a LevelUp message.
--   SetTitle remote: show an unlocked title above your head ("" = none).
--
-- Everyone's head shows a small nameplate "LV 12 · SHARPSHOOTER" (hidden
-- from its owner, so it never gets in the way in first person).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Levels = require(ReplicatedStorage.Shared.Levels)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local DataService = require(script.Parent.DataService)
local Schema = require(script.Parent.Parent.Data.Schema)

local LevelService = {}

local PLATE_NAME = "LevelPlate"
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

-- The nameplate on the player's current character.
local function updatePlate(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local data = DataService.get(player)
	local level = if data then (Levels.levelOf(data.xp)) else 1
	local title = if data then Levels.title(data.title) else nil

	local plate = head:FindFirstChild(PLATE_NAME)
	if not (plate and plate:IsA("BillboardGui")) then
		local gui = Instance.new("BillboardGui")
		gui.Name = PLATE_NAME
		gui.Size = UDim2.fromOffset(220, 26)
		gui.StudsOffset = Vector3.new(0, 2.9, 0)
		gui.MaxDistance = 80
		gui.LightInfluence = 0
		gui.PlayerToHideFrom = player
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.FontFace = HEAVY
		label.TextScaled = true
		label.TextStrokeTransparency = 0.4
		label.Parent = gui
		gui.Parent = head
		plate = gui
	end
	local label = (plate :: Instance):FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		label.Text = if title then `LV {level} · {string.upper(title.name)}` else `LV {level}`
		label.TextColor3 = if title then title.color else Color3.new(1, 1, 1)
	end
end

-- Gives the road rewards of every level up to the player's level that has
-- not been given yet. Returns the reward lines per level reached.
type Reached = { { level: number, lines: { string } } }

local function grantRewards(data: Schema.PlayerData): Reached
	local level = Levels.levelOf(data.xp)
	local reached: Reached = {}
	while data.rewardedLevel < level do
		data.rewardedLevel += 1
		local at = data.rewardedLevel
		local reward = Levels.reward(at)
		local lines: { string } = {}
		local coins = reward.coins or 0
		local skinId = reward.skin
		local skin = if skinId then Skins.get(skinId) else nil
		if skin then
			if table.find(data.ownedSkins, skin.id) then
				local refund = Skins.DUPLICATE_REFUND[skin.rarity]
				coins += refund
				table.insert(lines, `{string.upper(skin.name)} (OWNED) +{refund} COINS`)
			else
				table.insert(data.ownedSkins, skin.id)
				table.insert(lines, `SKIN: {string.upper(skin.name)}`)
			end
		end
		local titleId = reward.title
		local title = if titleId then Levels.title(titleId) else nil
		if title then
			data.title = title.id -- show the new title right away
			table.insert(lines, `TITLE: {string.upper(title.name)}`)
		end
		if reward.coins then
			table.insert(lines, `+{reward.coins} COINS`)
		end
		data.coins += coins
		table.insert(reached, { level = at, lines = lines })
	end
	return reached
end

-- Adds XP (whole, >= 0), gives the rewards of any level reached, and
-- tells the player. False if their data is not loaded.
function LevelService.addXp(player: Player, amount: number): boolean
	amount = math.max(0, math.floor(amount))
	local reached: Reached = {}
	local ok = DataService.update(player, function(data)
		data.xp += amount
		reached = grantRewards(data)
	end)
	for _, entry in reached do
		Remotes.LevelUp.fire(player, { level = entry.level, rewards = entry.lines })
		Log.info("LevelService", `{player.Name} reached level {entry.level}`)
	end
	if #reached > 0 then
		DataService.saveSoon(player)
		updatePlate(player)
	end
	return ok
end

local function onSetTitle(player: Player, id: string)
	local data = DataService.get(player)
	if not data then
		return
	end
	if id ~= "" then
		local title = Levels.title(id)
		if not title or (Levels.levelOf(data.xp)) < title.level then
			return -- unknown or still locked
		end
	end
	DataService.update(player, function(live)
		live.title = id
	end)
	updatePlate(player)
end

function LevelService.start()
	Remotes.SetTitle.connect(onSetTitle)
	DataService.onLoaded(function(player)
		-- Rewards missed earlier (e.g. the road changed): give them now.
		local reached: Reached = {}
		DataService.update(player, function(data)
			reached = grantRewards(data)
		end)
		for _, entry in reached do
			Remotes.LevelUp.fire(player, { level = entry.level, rewards = entry.lines })
		end
		updatePlate(player)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 5)
			updatePlate(player)
		end)
		if player.Character then
			updatePlate(player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return LevelService
