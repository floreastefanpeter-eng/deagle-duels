--!strict
-- The shop screen (SHOP button in the lobby). Only shows things and sends
-- ShopRequests: prices, owning, rolling a crate and equipping are all
-- checked and done by the server (ShopService), which answers with
-- ShopResult and a fresh ProfileData.
--
--   SKINS   every skin with a 3D preview, its rarity colour and a button:
--           BUY (coins), EQUIP, EQUIPPED, or CRATE ONLY.
--   CRATES  each crate with its price and the exact odds of every rarity
--           (the same numbers the server rolls with), OPEN button and a
--           short spinning reveal of what you got.
--   COINS   Robux coin packs; only shown when a real product id is set in
--           Config.Shop.COIN_PACKS.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local DeagleModel = require(ReplicatedStorage.Shared.Weapons.DeagleModel)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)

local ShopController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local GOLD = Color3.fromRGB(255, 196, 40)
local GREEN = Color3.fromRGB(60, 190, 100)
local REVEAL_TIME = 1.6

type Tab = "Skins" | "Crates" | "Coins"

type Card = {
	skin: Skins.Skin,
	action: TextButton,
}

local profile: Types.ProfileView? = nil
local isOpen = false
local tab: Tab = "Skins"
local busy = false -- a request is on its way (stops double clicks)
local cards: { Card } = {}
local refreshUi: () -> () = function() end

---------------------------------------------------------------- helpers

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

local function owns(id: string): boolean
	local p = profile
	return p ~= nil and table.find(p.ownedSkins, id) ~= nil
end

local function coins(): number
	local p = profile
	return if p then p.coins else 0
end

-- A 3D picture of the gun in a skin.
local function preview(parent: Instance, skinId: string): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(170, 170, 180)
	viewport.LightColor = Color3.fromRGB(255, 250, 240)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local gun = Instance.new("Model")
	gun.Name = "Gun"
	local root = DeagleModel.makeRoot("Root")
	root.Anchored = true
	root.CFrame = CFrame.identity
	root.Parent = gun
	DeagleModel.build(gun, root)
	for _, part in gun:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	Skins.apply(gun, skinId)
	gun.Parent = world
	local centre, size = gun:GetBoundingBox()
	local camera = Instance.new("Camera")
	local distance = math.max(size.X, size.Y, size.Z) * 1.35
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(
		centre.Position + Vector3.new(distance, distance * 0.15, distance * 0.35),
		centre.Position
	)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	return viewport
end

local function send(request: Types.ShopRequest)
	if busy then
		return
	end
	busy = true
	Remotes.ShopRequest.fire(request)
	-- Never stay stuck if an answer is lost (or dropped by the rate limit).
	task.delay(3, function()
		busy = false
	end)
end

---------------------------------------------------------------- UI

function ShopController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function ShopController.close()
	isOpen = false
	refreshUi()
end

local function makeUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(820, 540)
	panel.BackgroundColor3 = Palette.BLACK
	panel.BackgroundTransparency = 0.08
	corner(panel, 10)
	panel.Parent = gui
	local fit = Instance.new("UISizeConstraint")
	fit.MaxSize = Vector2.new(820, 540)
	fit.Parent = panel

	local title = label(panel, "Title", 26, Palette.RED, HEAVY)
	title.Position = UDim2.fromOffset(20, 14)
	title.Size = UDim2.fromOffset(200, 30)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "SHOP"
	local coinLabel = label(panel, "Coins", 20, GOLD, HEAVY)
	coinLabel.AnchorPoint = Vector2.new(1, 0)
	coinLabel.Position = UDim2.new(1, -70, 0, 16)
	coinLabel.Size = UDim2.fromOffset(240, 28)
	coinLabel.TextXAlignment = Enum.TextXAlignment.Right
	local close = button(panel, "Close", "X", Palette.GREY_DARK)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(40, 36)
	close.Activated:Connect(ShopController.close)

	-- Tabs.
	local tabs = Instance.new("Frame")
	tabs.Name = "Tabs"
	tabs.BackgroundTransparency = 1
	tabs.Position = UDim2.fromOffset(20, 56)
	tabs.Size = UDim2.new(1, -40, 0, 36)
	tabs.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabs
	local tabButtons: { [Tab]: TextButton } = {}
	for i, name in { "Skins", "Crates", "Coins" } :: { Tab } do
		local b = button(tabs, name, string.upper(name), Palette.GREY_DARK)
		b.Size = UDim2.fromOffset(130, 36)
		b.LayoutOrder = i
		b.Activated:Connect(function()
			tab = name
			refreshUi()
		end)
		tabButtons[name] = b
	end

	local message = label(panel, "Message", 16, Palette.WHITE)
	message.AnchorPoint = Vector2.new(0.5, 1)
	message.Position = UDim2.new(0.5, 0, 1, -10)
	message.Size = UDim2.new(1, -40, 0, 22)

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(20, 102)
	body.Size = UDim2.new(1, -40, 1, -140)
	body.Parent = panel

	-- SKINS tab: a scrolling grid of cards.
	local skinsPage = Instance.new("ScrollingFrame")
	skinsPage.Name = "Skins"
	skinsPage.BackgroundTransparency = 1
	skinsPage.BorderSizePixel = 0
	skinsPage.Size = UDim2.fromScale(1, 1)
	skinsPage.ScrollBarThickness = 6
	skinsPage.AutomaticCanvasSize = Enum.AutomaticSize.Y
	skinsPage.CanvasSize = UDim2.new()
	skinsPage.Parent = body
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(180, 196)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = skinsPage

	for i, skin in Skins.LIST do
		local card = Instance.new("Frame")
		card.Name = skin.id
		card.LayoutOrder = i
		card.BackgroundColor3 = Palette.GRAPHITE
		corner(card, 8)
		local stroke = Instance.new("UIStroke")
		stroke.Color = Skins.RARITY_COLOR[skin.rarity]
		stroke.Thickness = 2
		stroke.Parent = card
		local view = preview(card, skin.id)
		view.Position = UDim2.fromOffset(6, 6)
		view.Size = UDim2.new(1, -12, 0, 100)
		local name = label(card, "Name", 16, Palette.WHITE, HEAVY)
		name.Position = UDim2.fromOffset(0, 108)
		name.Size = UDim2.new(1, 0, 0, 20)
		name.Text = string.upper(skin.name)
		local rarity = label(card, "Rarity", 13, Skins.RARITY_COLOR[skin.rarity])
		rarity.Position = UDim2.fromOffset(0, 128)
		rarity.Size = UDim2.new(1, 0, 0, 16)
		rarity.Text = string.upper(skin.rarity)
		local action = button(card, "Action", "", Palette.GREY_DARK)
		action.AnchorPoint = Vector2.new(0.5, 1)
		action.Position = UDim2.new(0.5, 0, 1, -8)
		action.Size = UDim2.new(1, -16, 0, 34)
		action.Activated:Connect(function()
			if owns(skin.id) then
				send({ action = "Equip", id = skin.id })
			elseif skin.price then
				send({ action = "Buy", id = skin.id })
			end
		end)
		card.Parent = skinsPage
		table.insert(cards, { skin = skin, action = action })
	end

	-- CRATES tab.
	local cratesPage = Instance.new("Frame")
	cratesPage.Name = "Crates"
	cratesPage.BackgroundTransparency = 1
	cratesPage.Size = UDim2.fromScale(1, 1)
	cratesPage.Parent = body
	local crateRow = Instance.new("UIListLayout")
	crateRow.FillDirection = Enum.FillDirection.Horizontal
	crateRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
	crateRow.Padding = UDim.new(0, 16)
	crateRow.SortOrder = Enum.SortOrder.LayoutOrder
	crateRow.Parent = cratesPage
	for i, crate in Skins.CRATES do
		local card = Instance.new("Frame")
		card.Name = crate.id
		card.LayoutOrder = i
		card.Size = UDim2.fromOffset(250, 300)
		card.BackgroundColor3 = Palette.GRAPHITE
		corner(card, 8)
		local name = label(card, "Name", 20, Palette.WHITE, HEAVY)
		name.Position = UDim2.fromOffset(0, 14)
		name.Size = UDim2.new(1, 0, 0, 24)
		name.Text = string.upper(crate.name)
		local price = label(card, "Price", 18, GOLD, HEAVY)
		price.Position = UDim2.fromOffset(0, 42)
		price.Size = UDim2.new(1, 0, 0, 22)
		price.Text = `{crate.price} COINS`
		for r, rarity in Skins.RARITIES do
			local chance = crate.odds[rarity] or 0
			local line = label(card, rarity, 16, Skins.RARITY_COLOR[rarity])
			line.Position = UDim2.fromOffset(24, 76 + (r - 1) * 26)
			line.Size = UDim2.new(1, -48, 0, 22)
			line.TextXAlignment = Enum.TextXAlignment.Left
			line.Text = `{string.upper(rarity)}  ·  {#Skins.pool(rarity)} skins`
			local percent = label(line, "Percent", 16, Skins.RARITY_COLOR[rarity], HEAVY)
			percent.Size = UDim2.fromScale(1, 1)
			percent.TextXAlignment = Enum.TextXAlignment.Right
			percent.Text = `{chance}%`
		end
		local note = label(card, "Note", 12, Palette.GREY_MID)
		note.Position = UDim2.fromOffset(16, 186)
		note.Size = UDim2.new(1, -32, 0, 40)
		note.TextWrapped = true
		note.Text = "Duplicates give coins back."
		local openButton = button(card, "Open", "OPEN", Palette.RED)
		openButton.AnchorPoint = Vector2.new(0.5, 1)
		openButton.Position = UDim2.new(0.5, 0, 1, -14)
		openButton.Size = UDim2.new(1, -32, 0, 44)
		openButton.TextSize = 20
		openButton.Activated:Connect(function()
			send({ action = "Open", id = crate.id })
		end)
		card.Parent = cratesPage
	end

	-- COINS tab (Robux).
	local coinsPage = Instance.new("Frame")
	coinsPage.Name = "Coins"
	coinsPage.BackgroundTransparency = 1
	coinsPage.Size = UDim2.fromScale(1, 1)
	coinsPage.Parent = body
	local coinsLayout = Instance.new("UIListLayout")
	coinsLayout.Padding = UDim.new(0, 10)
	coinsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	coinsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	coinsLayout.Parent = coinsPage
	local anyPack = false
	for i, pack in Config.Shop.COIN_PACKS do
		if pack.productId == 0 then
			continue
		end
		anyPack = true
		local b = button(coinsPage, `Pack{i}`, `{string.upper(pack.name)}  ·  ROBUX`, GREEN)
		b.LayoutOrder = i
		b.Size = UDim2.fromOffset(360, 52)
		b.TextSize = 20
		b.Activated:Connect(function()
			MarketplaceService:PromptProductPurchase(LOCAL_PLAYER, pack.productId)
		end)
	end
	if not anyPack then
		local soon = label(coinsPage, "Soon", 18, Palette.GREY_MID)
		soon.Size = UDim2.new(1, 0, 0, 60)
		soon.TextWrapped = true
		soon.Text = "Coin packs for Robux are coming soon. Earn coins by playing matches!"
	end

	-- Crate reveal: names spin for a moment, then the prize.
	local reveal = Instance.new("Frame")
	reveal.Name = "Reveal"
	reveal.Size = UDim2.fromScale(1, 1)
	reveal.BackgroundColor3 = Palette.BLACK
	reveal.BackgroundTransparency = 0.15
	reveal.Visible = false
	reveal.ZIndex = 5
	corner(reveal, 10)
	reveal.Parent = panel
	local revealName = label(reveal, "Name", 40, Palette.WHITE, HEAVY)
	revealName.AnchorPoint = Vector2.new(0.5, 0.5)
	revealName.Position = UDim2.fromScale(0.5, 0.42)
	revealName.Size = UDim2.fromOffset(600, 50)
	revealName.ZIndex = 6
	local revealSub = label(reveal, "Sub", 20, Palette.GREY_PALE)
	revealSub.AnchorPoint = Vector2.new(0.5, 0.5)
	revealSub.Position = UDim2.fromScale(0.5, 0.54)
	revealSub.Size = UDim2.fromOffset(600, 26)
	revealSub.ZIndex = 6
	local revealOk = button(reveal, "Ok", "NICE!", Palette.RED)
	revealOk.AnchorPoint = Vector2.new(0.5, 0.5)
	revealOk.Position = UDim2.fromScale(0.5, 0.7)
	revealOk.Size = UDim2.fromOffset(180, 48)
	revealOk.ZIndex = 6
	revealOk.Visible = false
	revealOk.Activated:Connect(function()
		reveal.Visible = false
	end)

	local function showReveal(result: Types.ShopResult)
		local won = result.skinId and Skins.get(result.skinId)
		if not won then
			return
		end
		reveal.Visible = true
		revealOk.Visible = false
		revealSub.Text = ""
		local started = os.clock()
		local spinning: RBXScriptConnection
		spinning = RunService.RenderStepped:Connect(function()
			local t = os.clock() - started
			if t >= REVEAL_TIME or not reveal.Visible then
				spinning:Disconnect()
				revealName.Text = string.upper(won.name)
				revealName.TextColor3 = Skins.RARITY_COLOR[won.rarity]
				revealSub.Text = if result.refund
					then `{string.upper(won.rarity)} · DUPLICATE · +{result.refund} COINS`
					else `{string.upper(won.rarity)} · NEW SKIN!`
				revealOk.Visible = true
				revealName.TextSize = 30
				TweenService
					:Create(
						revealName,
						TweenInfo.new(0.25, Enum.EasingStyle.Back),
						{ TextSize = 40 }
					)
					:Play()
				return
			end
			-- Slows down as it goes, like a reel.
			local step = math.floor((t / REVEAL_TIME) ^ 0.5 * 30)
			local any = Skins.LIST[(step * 7) % #Skins.LIST + 1]
			revealName.Text = string.upper(any.name)
			revealName.TextColor3 = Skins.RARITY_COLOR[any.rarity]
		end)
	end

	refreshUi = function()
		local inMatch = LOCAL_PLAYER:GetAttribute("InDuel") == true
		if inMatch then
			isOpen = false
		end
		gui.Enabled = isOpen
		if not isOpen then
			return
		end
		coinLabel.Text = `{coins()} COINS`
		for name, b in tabButtons do
			b.BackgroundColor3 = if name == tab then Palette.RED else Palette.GREY_DARK
		end
		skinsPage.Visible = tab == "Skins"
		cratesPage.Visible = tab == "Crates"
		coinsPage.Visible = tab == "Coins"
		local p = profile
		for _, card in cards do
			local skin = card.skin
			local action = card.action
			if p and p.equippedSkin == skin.id then
				action.Text = "EQUIPPED"
				action.BackgroundColor3 = GREEN
				action.Active = false
			elseif owns(skin.id) then
				action.Text = "EQUIP"
				action.BackgroundColor3 = Palette.GREY_DARK
				action.Active = true
			elseif skin.price then
				action.Text = `BUY · {skin.price}`
				action.BackgroundColor3 = if coins() >= skin.price
					then Palette.RED
					else Palette.GREY_MID
				action.Active = true
			else
				action.Text = "CRATE ONLY"
				action.BackgroundColor3 = Palette.GRAPHITE
				action.Active = false
			end
		end
	end

	Remotes.ShopResult.connect(function(result: Types.ShopResult)
		busy = false
		message.Text = result.message
		message.TextColor3 = if result.ok then Palette.WHITE else Palette.RED
		if result.ok and tab == "Crates" then
			showReveal(result)
		end
	end)

	LOCAL_PLAYER:GetAttributeChangedSignal("InDuel"):Connect(function()
		refreshUi()
	end)

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	refreshUi()
end

function ShopController.start()
	makeUi()
	Profile.observe(function(view: Types.ProfileView)
		profile = view
		refreshUi()
	end)
end

return ShopController
