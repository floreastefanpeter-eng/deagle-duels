--!strict
-- Skin shop, crates and Robux purchases. Everything is decided here, on
-- the server; the client only asks ("buy Gold", "open Standard crate",
-- "equip Tiger") and shows the answer.
--
--   Buy    skin must exist, be sold for coins, not owned yet, and the
--          player must have the coins. Coins are taken and the skin added
--          in one DataService.update, so it is never half done.
--   Open   crate must exist and the player must have the coins. The roll
--          happens here with a server Random: first a rarity by the crate's
--          odds (the same numbers the shop shows), then one skin of that
--          rarity. A duplicate pays back Skins.DUPLICATE_REFUND coins.
--   Equip  only a skin the player owns. The gun is repainted on the
--          server, so every player sees it.
--
-- Robux (developer products): MarketplaceService.ProcessReceipt grants coin
-- packs (Config.Shop.COIN_PACKS) and skins with a productId. Each receipt
-- id is saved in the player's data, so a receipt that Roblox sends again
-- (it retries until we say PurchaseGranted) is never paid twice. All
-- product ids are 0 until real products exist: see docs/robux-purchases.md.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local DataService = require(script.Parent.DataService)
local WeaponService = require(script.Parent.WeaponService)

local ShopService = {}

local random = Random.new()

local function reply(player: Player, result: Types.ShopResult)
	Remotes.ShopResult.fire(player, result)
end

local function fail(player: Player, message: string)
	reply(player, { ok = false, message = message })
end

local function buy(player: Player, id: string)
	local skin = Skins.get(id)
	local price = skin and skin.price
	if not skin or not price or price <= 0 then
		fail(player, "This skin is not sold for coins.")
		return
	end
	local result: Types.ShopResult = { ok = false, message = "Not enough coins." }
	DataService.update(player, function(data)
		if table.find(data.ownedSkins, id) then
			result = { ok = false, message = "You already own this skin." }
			return
		end
		if data.coins < price then
			return
		end
		data.coins -= price
		table.insert(data.ownedSkins, id)
		result = { ok = true, message = `Bought {skin.name}!`, skinId = id }
	end)
	if result.ok then
		DataService.saveSoon(player)
		Log.info("ShopService", `{player.Name} bought {id} for {price}`)
	end
	reply(player, result)
end

local function rollRarity(crate: Skins.Crate): Skins.Rarity
	local total = 0
	for _, rarity in Skins.RARITIES do
		total += crate.odds[rarity] or 0
	end
	local roll = random:NextNumber(0, total)
	for _, rarity in Skins.RARITIES do
		local chance = crate.odds[rarity] or 0
		if roll < chance then
			return rarity
		end
		roll -= chance
	end
	-- Only reached by rounding on the very top edge: the last rarity
	-- with a chance.
	for i = #Skins.RARITIES, 1, -1 do
		local rarity = Skins.RARITIES[i]
		if (crate.odds[rarity] or 0) > 0 then
			return rarity
		end
	end
	return "Common"
end

local function open(player: Player, id: string)
	local crate = Skins.crate(id)
	if not crate then
		fail(player, "Unknown crate.")
		return
	end
	local rarity = rollRarity(crate)
	local pool = Skins.pool(rarity)
	if #pool == 0 then
		fail(player, "This crate is empty right now.")
		return
	end
	local won = pool[random:NextInteger(1, #pool)]

	local result: Types.ShopResult = { ok = false, message = "Not enough coins." }
	DataService.update(player, function(data)
		if data.coins < crate.price then
			return
		end
		data.coins -= crate.price
		if table.find(data.ownedSkins, won.id) then
			local refund = Skins.DUPLICATE_REFUND[won.rarity]
			data.coins += refund
			result = {
				ok = true,
				message = `{won.name} (duplicate) · +{refund} coins`,
				skinId = won.id,
				refund = refund,
			}
		else
			table.insert(data.ownedSkins, won.id)
			result = { ok = true, message = `You got {won.name}!`, skinId = won.id }
		end
	end)
	if result.ok then
		DataService.saveSoon(player)
		Log.info("ShopService", `{player.Name} opened {crate.id}: {won.id} ({won.rarity})`)
	end
	reply(player, result)
end

local function equip(player: Player, id: string)
	local ok = false
	DataService.update(player, function(data)
		if table.find(data.ownedSkins, id) and data.equippedSkin ~= id then
			data.equippedSkin = id
			ok = true
		end
	end)
	if not ok then
		fail(player, "You do not own this skin.")
		return
	end
	WeaponService.applySkin(player)
	local skin = Skins.get(id)
	reply(player, { ok = true, message = `Equipped {if skin then skin.name else id}`, skinId = id })
end

---------------------------------------------------------------- Robux

type Grant = (data: any) -> ()

-- What a developer product gives, or nil for an unknown product.
local function grantFor(productId: number): Grant?
	if productId == 0 then
		return nil
	end
	for _, pack in Config.Shop.COIN_PACKS do
		if pack.productId == productId then
			return function(data)
				data.coins += pack.coins
			end
		end
	end
	for _, skin in Skins.LIST do
		if skin.productId == productId then
			return function(data)
				if table.find(data.ownedSkins, skin.id) then
					-- Already owned (bought twice in a race): pay coins back.
					data.coins += Skins.DUPLICATE_REFUND[skin.rarity]
				else
					table.insert(data.ownedSkins, skin.id)
				end
			end
		end
	end
	return nil
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local grant = grantFor(receipt.ProductId)
	if not grant then
		Log.warn("ShopService", `receipt for unknown product {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	-- Not here or data not loaded: Roblox retries later (also on their
	-- next join), nothing is lost.
	if not player or not DataService.isLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	local granted = DataService.update(player, function(data)
		if table.find(data.purchaseIds, purchaseId) then
			return -- already granted earlier
		end
		grant(data)
		table.insert(data.purchaseIds, purchaseId)
		while #data.purchaseIds > Config.Shop.MAX_SAVED_RECEIPTS do
			table.remove(data.purchaseIds, 1)
		end
	end)
	if not granted then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataService.saveSoon(player)
	Log.info("ShopService", `{player.Name} receipt {purchaseId} for product {receipt.ProductId}`)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

---------------------------------------------------------------- setup

function ShopService.start()
	Remotes.ShopRequest.connect(function(player: Player, request: Types.ShopRequest)
		if not DataService.isLoaded(player) then
			fail(
				player,
				if DataService.enabled()
					then "Your data is still loading."
					else "Saving is off (run wally install)."
			)
			return
		end
		if request.action == "Buy" then
			buy(player, request.id)
		elseif request.action == "Open" then
			open(player, request.id)
		else
			equip(player, request.id)
		end
	end)
	-- Only one script in the game may set ProcessReceipt: this one.
	MarketplaceService.ProcessReceipt = processReceipt
	Log.info("ShopService", `{#Skins.LIST} skins, {#Skins.CRATES} crates`)
end

return ShopService
