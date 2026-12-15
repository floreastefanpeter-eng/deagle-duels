--!strict
-- Deagle skins (cosmetic only: no skin changes damage, fire rate or
-- anything else) and the crates that give them.
--
-- A skin recolours parts of the gun by role:
--   slide   the top of the gun          frame   body, guard, hammer
--   grip    the grip panels             accent  stripe and grip medallions
-- `glow` = the accent glows (Neon). Prices are in coins; `price = nil`
-- means crate-only. `productId` is a Roblox developer product for buying
-- it with Robux; 0 = not on sale for Robux (see docs/robux-purchases.md).

local Skins = {}

export type Rarity = "Common" | "Rare" | "Epic" | "Legendary"

export type Look = {
	read color: Color3,
	read material: Enum.Material,
}

export type Skin = {
	read id: string,
	read name: string,
	read rarity: Rarity,
	read price: number?,
	read productId: number,
	read slide: Look,
	read frame: Look,
	read grip: Look,
	read accent: Look,
	read glow: boolean,
}

export type Crate = {
	read id: string,
	read name: string,
	read price: number,
	-- Chance of each rarity in percent (adds up to 100). A rarity is
	-- rolled first, then one skin of that rarity at random.
	read odds: { read [Rarity]: number },
}

Skins.RARITIES = table.freeze({ "Common", "Rare", "Epic", "Legendary" } :: { Rarity })

Skins.RARITY_COLOR = table.freeze({
	Common = Color3.fromRGB(190, 194, 200),
	Rare = Color3.fromRGB(70, 150, 255),
	Epic = Color3.fromRGB(176, 90, 255),
	Legendary = Color3.fromRGB(255, 176, 30),
} :: { [Rarity]: Color3 })

-- Coins back when a crate gives a skin you already own.
Skins.DUPLICATE_REFUND = table.freeze({
	Common = 50,
	Rare = 120,
	Epic = 300,
	Legendary = 800,
} :: { [Rarity]: number })

local M = Enum.Material

-- Robux developer products for skins: skin id -> product id. Empty = no
-- skin can be bought with Robux yet (see docs/robux-purchases.md).
local PRODUCT_IDS: { [string]: number } = {
	-- Gold = 123456789,
}

local function look(r: number, g: number, b: number, material: Enum.Material?): Look
	return table.freeze({ color = Color3.fromRGB(r, g, b), material = material or M.Metal })
end

local function skin(
	id: string,
	name: string,
	rarity: Rarity,
	price: number?,
	slide: Look,
	frame: Look,
	grip: Look,
	accent: Look,
	glow: boolean?
): Skin
	return table.freeze({
		id = id,
		name = name,
		rarity = rarity,
		price = price,
		productId = PRODUCT_IDS[id] or 0,
		slide = slide,
		frame = frame,
		grip = grip,
		accent = accent,
		glow = glow == true,
	})
end

Skins.LIST = table.freeze({
	-- Common
	skin(
		"Default",
		"Classic",
		"Common",
		0,
		look(52, 56, 64),
		look(36, 38, 44),
		look(24, 24, 28, M.SmoothPlastic),
		look(226, 30, 48, M.SmoothPlastic)
	),
	skin(
		"Desert",
		"Desert Sand",
		"Common",
		150,
		look(212, 182, 132),
		look(186, 154, 108),
		look(120, 92, 60, M.SmoothPlastic),
		look(90, 70, 46, M.SmoothPlastic)
	),
	skin(
		"Olive",
		"Olive Drab",
		"Common",
		150,
		look(112, 120, 74),
		look(84, 90, 56),
		look(52, 50, 38, M.SmoothPlastic),
		look(196, 180, 120, M.SmoothPlastic)
	),
	skin(
		"Arctic",
		"Arctic",
		"Common",
		150,
		look(236, 240, 244),
		look(204, 210, 218),
		look(70, 74, 82, M.SmoothPlastic),
		look(80, 170, 255, M.SmoothPlastic)
	),
	skin(
		"Midnight",
		"Midnight",
		"Common",
		150,
		look(34, 44, 84),
		look(24, 30, 58),
		look(18, 18, 24, M.SmoothPlastic),
		look(150, 170, 255, M.SmoothPlastic)
	),
	-- Rare
	skin(
		"Carbon",
		"Carbon",
		"Rare",
		400,
		look(30, 30, 34, M.DiamondPlate),
		look(22, 22, 26),
		look(40, 40, 46, M.Fabric),
		look(255, 255, 255, M.SmoothPlastic)
	),
	skin(
		"Copper",
		"Copper",
		"Rare",
		400,
		look(184, 110, 70),
		look(120, 70, 46),
		look(60, 34, 24, M.Wood),
		look(240, 190, 120, M.Metal)
	),
	skin(
		"Ocean",
		"Deep Ocean",
		"Rare",
		400,
		look(30, 140, 160),
		look(20, 90, 110),
		look(14, 40, 52, M.SmoothPlastic),
		look(130, 240, 255, M.SmoothPlastic)
	),
	skin(
		"Tiger",
		"Tiger",
		"Rare",
		400,
		look(240, 130, 30),
		look(30, 26, 24),
		look(30, 26, 24, M.Fabric),
		look(255, 210, 80, M.SmoothPlastic)
	),
	-- Epic
	skin(
		"Gold",
		"Gold Rush",
		"Epic",
		900,
		look(240, 196, 70),
		look(210, 160, 50),
		look(60, 40, 20, M.Wood),
		look(255, 240, 180, M.Metal)
	),
	skin(
		"Toxic",
		"Toxic",
		"Epic",
		900,
		look(40, 44, 40),
		look(30, 34, 30),
		look(20, 24, 20, M.SmoothPlastic),
		look(120, 255, 60, M.Neon),
		true
	),
	skin(
		"Royal",
		"Royal",
		"Epic",
		900,
		look(96, 40, 150),
		look(60, 24, 100),
		look(240, 200, 80, M.Metal),
		look(255, 220, 100, M.Metal)
	),
	skin(
		"Frost",
		"Frostbite",
		"Epic",
		900,
		look(180, 220, 255, M.Ice),
		look(120, 170, 220),
		look(230, 245, 255, M.Ice),
		look(120, 220, 255, M.Neon),
		true
	),
	-- Legendary (crates only)
	skin(
		"Inferno",
		"Inferno",
		"Legendary",
		nil,
		look(24, 20, 20),
		look(60, 16, 12),
		look(30, 24, 22, M.Slate),
		look(255, 90, 20, M.Neon),
		true
	),
	skin(
		"Galaxy",
		"Galaxy",
		"Legendary",
		nil,
		look(40, 20, 90, M.Foil),
		look(20, 12, 50),
		look(10, 8, 24, M.SmoothPlastic),
		look(255, 120, 230, M.Neon),
		true
	),
	skin(
		"Diamond",
		"Diamond",
		"Legendary",
		nil,
		look(220, 245, 255, M.Glass),
		look(170, 210, 235, M.Glass),
		look(250, 250, 255, M.Marble),
		look(255, 255, 255, M.Neon),
		true
	),
	skin(
		"Dragon",
		"Jade Dragon",
		"Legendary",
		nil,
		look(30, 150, 90, M.Marble),
		look(20, 90, 56),
		look(220, 180, 60, M.Metal),
		look(80, 255, 160, M.Neon),
		true
	),
} :: { Skin })

Skins.CRATES = table.freeze({
	table.freeze({
		id = "Standard",
		name = "Standard Crate",
		price = 250,
		odds = table.freeze({ Common = 60, Rare = 27, Epic = 10, Legendary = 3 }),
	}),
	table.freeze({
		id = "Elite",
		name = "Elite Crate",
		price = 700,
		odds = table.freeze({ Common = 0, Rare = 55, Epic = 33, Legendary = 12 }),
	}),
} :: { Crate })

local byId: { [string]: Skin } = {}
for _, s in Skins.LIST do
	byId[s.id] = s
end

function Skins.get(id: string): Skin?
	return byId[id]
end

function Skins.crate(id: string): Crate?
	for _, crate in Skins.CRATES do
		if crate.id == id then
			return crate
		end
	end
	return nil
end

-- Skins a crate can give for one rarity (the free Default never drops).
function Skins.pool(rarity: Rarity): { Skin }
	local pool = {}
	for _, s in Skins.LIST do
		if s.rarity == rarity and s.id ~= "Default" then
			table.insert(pool, s)
		end
	end
	return pool
end

local ROLE: { [string]: "slide" | "frame" | "grip" | "accent" } = {
	Slide = "slide",
	Frame = "frame",
	Rail = "frame",
	GuardBottom = "frame",
	GuardFront = "frame",
	Beavertail = "frame",
	Hammer = "frame",
	Grip = "frame",
	GripPanelR = "grip",
	GripPanelL = "grip",
	AccentStripe = "accent",
	MedallionR = "accent",
	MedallionL = "accent",
}

-- Paints every gun part under `root` (a Tool, a gun model...) with `id`.
-- Holster leather is left alone. Unknown ids fall back to Default.
function Skins.apply(root: Instance, id: string)
	local s = byId[id] or byId.Default
	for _, part in root:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local role = ROLE[part.Name]
		if not role then
			continue
		end
		local l: Look = (s :: any)[role]
		part.Color = l.color
		part.Material = l.material
		if role == "accent" and s.glow then
			part.Material = Enum.Material.Neon
		end
	end
end

return table.freeze(Skins)
