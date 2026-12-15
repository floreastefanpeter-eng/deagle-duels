--!strict
-- The lobby: one long, modern hallway. White walls and ceiling, light grey
-- tiled floor, dark grey pillars and beams, black accents and a single red
-- accent colour used for the glowing lines.
--
-- Layout (seen from above): the hall runs along Z. Players spawn at the +Z
-- end in front of the title wall and look down the hall towards the closed
-- ARENA door at the -Z end. The Deagle stands on a pedestal in the middle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)
local DeagleModel = require(ReplicatedStorage.Shared.Weapons.DeagleModel)

local Lobby = {}

local L = Config.Lobby.LENGTH
local W = Config.Lobby.WIDTH
local H = Config.Lobby.HEIGHT
local BAY = Config.Lobby.BAY
local TILE = Config.Lobby.TILE
local HALF_L = L / 2
local HALF_W = W / 2
local BAYS = math.floor(L / BAY)

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function buildFloor(folder: Folder)
	-- A dark slab underneath shows through the gaps as tile seams.
	Build.block(
		folder,
		"FloorBase",
		Vector3.new(W + 4, 2, L + 4),
		at(0, -1.2, 0),
		Palette.GREY_DARK
	)

	local tiles = Instance.new("Folder")
	tiles.Name = "Tiles"
	tiles.Parent = folder
	local across = math.floor(W / TILE)
	local along = math.floor(L / TILE)
	for ix = 0, across - 1 do
		for iz = 0, along - 1 do
			local x = -HALF_W + (ix + 0.5) * TILE
			local z = -HALF_L + (iz + 0.5) * TILE
			local color = if (ix + iz) % 2 == 0 then Palette.GREY_TILE_A else Palette.GREY_TILE_B
			local tile = Build.block(
				tiles,
				"Tile",
				Vector3.new(TILE - 0.12, 0.4, TILE - 0.12),
				at(x, -0.2, z),
				color
			)
			tile.Reflectance = 0.06
		end
	end

	-- Black runner down the middle, edged with two red lines.
	local runnerLength = L - 40
	Build.block(folder, "Runner", Vector3.new(8, 0.06, runnerLength), at(0, 0.03, 0), Palette.BLACK)
	for _, side in { -1, 1 } do
		Build.neon(
			folder,
			"RunnerLine",
			Vector3.new(0.25, 0.07, runnerLength),
			at(side * 4.3, 0.035, 0),
			Palette.RED
		)
	end
end

local function buildWalls(folder: Folder)
	for _, side in { -1, 1 } do
		local face = if side < 0 then Enum.NormalId.Right else Enum.NormalId.Left -- the face looking into the hall
		local inner = side * HALF_W -- x of the wall's inside surface

		Build.block(
			folder,
			"Wall",
			Vector3.new(2, H, L),
			at(side * (HALF_W + 1), H / 2, 0),
			Palette.WHITE
		)
		Build.block(
			folder,
			"Baseboard",
			Vector3.new(0.4, 1, L),
			at(inner - side * 0.2, 0.5, 0),
			Palette.BLACK
		)
		Build.neon(
			folder,
			"FloorGlow",
			Vector3.new(0.3, 0.05, L),
			at(inner - side * 0.6, 0.02, 0),
			Palette.RED
		)

		-- Dark pillars every BAY studs, each with a thin red light strip.
		for i = 0, BAYS do
			local z = -HALF_L + i * BAY
			Build.block(
				folder,
				"Pillar",
				Vector3.new(1.2, H, 2),
				at(inner - side * 0.6, H / 2, z),
				Palette.GREY_DARK
			)
			if i > 0 and i < BAYS then
				Build.neon(
					folder,
					"PillarStrip",
					Vector3.new(0.1, 12, 0.35),
					at(inner - side * 1.25, 11, z),
					Palette.RED
				)
			end
		end

		-- The bays between pillars follow a 3-step rhythm:
		-- black panel with a big number, pale grey panel, plain wall + bench.
		for b = 0, BAYS - 1 do
			local zc = -HALF_L + (b + 0.5) * BAY
			local kind = b % 3
			if kind == 0 then
				local panel = Build.block(
					folder,
					"Panel",
					Vector3.new(0.3, H - 12, BAY - 5),
					at(inner - side * 0.15, 12, zc),
					Palette.GRAPHITE
				)
				local number = Build.carrier(
					folder,
					"SectorNumber",
					Vector3.new(0.05, 4, 6),
					at(inner - side * 0.35, 15.5, zc)
				)
				Build.text(
					number,
					face,
					string.format("%02d", b // 3 + 1),
					{ color = Palette.WHITE }
				)
				Build.neon(
					folder,
					"PanelLine",
					Vector3.new(0.1, 0.25, 6),
					at(inner - side * 0.32, 12.6, zc),
					Palette.RED
				)
				local caption = Build.carrier(
					folder,
					"SectorCaption",
					Vector3.new(0.05, 0.9, 6),
					at(inner - side * 0.35, 11.5, zc)
				)
				Build.text(
					caption,
					face,
					"SECTOR",
					{ color = Palette.GREY_MID, heavy = false, tracking = 1 }
				)
				panel.Reflectance = 0.04
			elseif kind == 1 then
				Build.block(
					folder,
					"Panel",
					Vector3.new(0.3, H - 12, BAY - 5),
					at(inner - side * 0.15, 12, zc),
					Palette.GREY_PALE
				)
			else
				local x = inner - side * 1.6
				Build.block(
					folder,
					"BenchBase",
					Vector3.new(2.2, 1.3, 8),
					at(x, 0.65, zc),
					Palette.BLACK
				)
				Build.block(
					folder,
					"BenchTop",
					Vector3.new(2.4, 0.3, 8.4),
					at(x, 1.45, zc),
					Palette.OFF_WHITE
				)
			end
		end
	end
end

local function buildCeiling(folder: Folder)
	Build.block(folder, "Ceiling", Vector3.new(W + 4, 2, L + 4), at(0, H + 1, 0), Palette.OFF_WHITE)
	Build.neon(folder, "CeilingRedLine", Vector3.new(0.3, 0.1, L), at(0, H - 0.05, 0), Palette.RED)

	for i = 0, BAYS do
		local z = -HALF_L + i * BAY
		Build.block(folder, "Beam", Vector3.new(W, 1.5, 1.5), at(0, H - 0.75, z), Palette.GREY_DARK)
	end

	-- Two long light slots, split per bay so the light is spread evenly.
	for b = 0, BAYS - 1 do
		local zc = -HALF_L + (b + 0.5) * BAY
		for _, x in { -8, 8 } do
			local strip = Build.neon(
				folder,
				"LightSlot",
				Vector3.new(1.2, 0.2, BAY - 2.5),
				at(x, H - 0.1, zc),
				Palette.LIGHT_WARM
			)
			Build.surfaceLight(strip, Enum.NormalId.Bottom, 1.4, 22, Palette.LIGHT_WARM)
		end
	end
end

local function buildSpawnEnd(folder: Folder)
	local wallZ = HALF_L
	Build.block(
		folder,
		"TitleWall",
		Vector3.new(W + 4, H, 2),
		at(0, H / 2, wallZ + 1),
		Palette.BLACK
	)

	local title =
		Build.carrier(folder, "Title", Vector3.new(W - 10, 6, 0.1), at(0, 16, wallZ - 0.1))
	Build.text(
		title,
		Enum.NormalId.Front,
		Config.GAME_NAME,
		{ color = Palette.WHITE, tracking = 1 }
	)
	Build.neon(
		folder,
		"TitleBar",
		Vector3.new(14, 0.35, 0.1),
		at(0, 12.4, wallZ - 0.1),
		Palette.RED
	)
	local subtitle =
		Build.carrier(folder, "Subtitle", Vector3.new(18, 1.3, 0.1), at(0, 10.8, wallZ - 0.1))
	Build.text(
		subtitle,
		Enum.NormalId.Front,
		"PRESS 1 TO DRAW",
		{ color = Palette.GREY_MID, heavy = false, tracking = 1 }
	)
	for _, side in { -1, 1 } do
		Build.neon(
			folder,
			"TitleFrame",
			Vector3.new(0.3, 16, 0.1),
			at(side * (HALF_W - 3), 13, wallZ - 0.1),
			Palette.RED
		)
	end

	-- Spawn point: an invisible pad framed by a red square on the floor.
	local spawnZ = wallZ - 14
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = at(0, -0.4, spawnZ) -- facing -Z, down the hall
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.Neutral = true
	spawn.Duration = 0 -- no force field in the lobby
	spawn.Parent = folder
	for _, side in { -1, 1 } do
		Build.neon(
			folder,
			"SpawnMark",
			Vector3.new(7, 0.08, 0.25),
			at(0, 0.04, spawnZ + side * 3.5),
			Palette.RED
		)
		Build.neon(
			folder,
			"SpawnMark",
			Vector3.new(0.25, 0.08, 7),
			at(side * 3.5, 0.04, spawnZ),
			Palette.RED
		)
	end
end

local function buildArenaEnd(folder: Folder)
	local wallZ = -HALF_L
	Build.block(
		folder,
		"ArenaWall",
		Vector3.new(W + 4, H, 2),
		at(0, H / 2, wallZ - 1),
		Palette.GRAPHITE
	)
	Build.block(
		folder,
		"DoorSurround",
		Vector3.new(18, 22, 1),
		at(0, 11, wallZ + 0.5),
		Palette.BLACK
	)
	local door = Build.block(
		folder,
		"ArenaDoor",
		Vector3.new(14, 18, 0.4),
		at(0, 9, wallZ + 1.2),
		Palette.GREY_DARK
	)
	door.Material = Enum.Material.Metal
	Build.block(
		folder,
		"DoorSeam",
		Vector3.new(0.1, 18, 0.05),
		at(0, 9, wallZ + 1.42),
		Palette.BLACK
	)

	-- Red outline around the door.
	Build.neon(
		folder,
		"DoorGlowTop",
		Vector3.new(14.6, 0.3, 0.3),
		at(0, 18.15, wallZ + 1.3),
		Palette.RED
	)
	for _, side in { -1, 1 } do
		local post = Build.neon(
			folder,
			"DoorGlowSide",
			Vector3.new(0.3, 18.3, 0.3),
			at(side * 7.15, 9.15, wallZ + 1.3),
			Palette.RED
		)
		local light = Instance.new("PointLight")
		light.Color = Palette.RED
		light.Brightness = 1.5
		light.Range = 16
		light.Parent = post
	end

	local label =
		Build.carrier(folder, "ArenaLabel", Vector3.new(10, 2.6, 0.1), at(0, 12.5, wallZ + 1.5))
	Build.text(label, Enum.NormalId.Back, "ARENA", { color = Palette.WHITE, tracking = 1 })
	-- MatchService rewrites this line to show the duel queue.
	local status =
		Build.carrier(folder, "ArenaStatus", Vector3.new(11, 0.9, 0.1), at(0, 10.6, wallZ + 1.5))
	Build.text(
		status,
		Enum.NormalId.Back,
		"PRESS E TO DUEL",
		{ color = Palette.RED, heavy = false }
	)
end

-- The centrepiece: a Deagle floating in a glass case on a pedestal. The
-- client spins it (LobbyController), so it is tagged with a "Spin" attribute.
local function buildDisplay(folder: Folder)
	local display = Instance.new("Model")
	display.Name = "DeagleDisplay"
	display.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	Build.block(display, "PedestalBase", Vector3.new(6, 0.5, 6), at(0, 0.25, 0), Palette.BLACK)
	Build.block(display, "PedestalColumn", Vector3.new(4, 3.5, 4), at(0, 2.25, 0), Palette.WHITE)
	Build.neon(display, "PedestalBand", Vector3.new(4.1, 0.25, 4.1), at(0, 3.35, 0), Palette.RED)
	Build.block(display, "PedestalTop", Vector3.new(4.4, 0.3, 4.4), at(0, 4.15, 0), Palette.BLACK)

	local glass = Build.block(
		display,
		"Glass",
		Vector3.new(4, 4.6, 4),
		at(0, 6.6, 0),
		Palette.WHITE,
		Enum.Material.Glass
	)
	glass.Transparency = 0.75
	glass.CastShadow = false

	for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
		local z = if face == Enum.NormalId.Back then 2.01 else -2.01
		local plaque = Build.carrier(display, "Plaque", Vector3.new(3, 0.7, 0.05), at(0, 2.6, z))
		Build.text(plaque, face, "DEAGLE", { color = Palette.BLACK, tracking = 1 })
		local caliber =
			Build.carrier(display, "Caliber", Vector3.new(3, 0.35, 0.05), at(0, 1.95, z))
		Build.text(caliber, face, ".50 HAND CANNON", { color = Palette.GREY_MID, heavy = false })
	end

	local gun = Instance.new("Model")
	gun.Name = "Gun"
	local root = DeagleModel.makeRoot("GunRoot")
	root.Anchored = true
	-- Shift the grip back so the middle of the gun sits at the spin centre.
	local scale = 2.6
	local centre = at(0, 6.3, 0)
	root.CFrame = centre
		* CFrame.Angles(0, math.rad(90), 0)
		* CFrame.new(0, -0.15 * scale, 0.34 * scale)
	root.Parent = gun
	DeagleModel.build(gun, root, scale)
	gun.WorldPivot = centre
	gun:SetAttribute("Spin", true)
	gun.Parent = display

	local spot = Build.carrier(display, "Spot", Vector3.new(1, 0.2, 1), at(0, H - 1.6, 0))
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 28
	light.Brightness = 5
	light.Range = 30
	light.Color = Palette.LIGHT_WARM
	light.Shadows = true
	light.Parent = spot

	display.Parent = folder
end

function Lobby.build(parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Lobby"
	buildFloor(folder)
	buildWalls(folder)
	buildCeiling(folder)
	buildSpawnEnd(folder)
	buildArenaEnd(folder)
	buildDisplay(folder)
	folder.Parent = parent
	return folder
end

return Lobby
