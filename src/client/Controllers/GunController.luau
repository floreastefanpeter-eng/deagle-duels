--!strict
-- Shooting the Deagle on your side: crosshair, ammo counter, left click to
-- fire, R to reload, and the visual effects (muzzle flash, tracer, impact,
-- camera kick, hit marker) for your shots and everyone else's.
--
-- Your own shot is drawn instantly from your screen; the server then does
-- the real hit check (GunSystem) and tells everyone where it went.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local DeagleController = require(script.Parent.DeagleController)

local GunController = {}

local WEAPON_ID = "Deagle"
local LOCAL_PLAYER = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local TRACER_COLOR = Color3.fromRGB(255, 226, 170)

local held: Tool? = nil
local lastFire = 0
local cameraKick = 0 -- degrees the view is kicked up right now; decays
local appliedKick = 0 -- how much of that is already applied to the camera
local spread = 0 -- crosshair bloom, 0..1
local hitFlash = 0 -- hit marker, 0..1

local effectsFolder: Folder

---------------------------------------------------------------- effects

local function effectPart(name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cf
	part.Parent = effectsFolder
	return part
end

local function fadeAndRemove(part: BasePart, seconds: number)
	TweenService:Create(part, TweenInfo.new(seconds), { Transparency = 1 }):Play()
	task.delay(seconds, function()
		part:Destroy()
	end)
end

local function muzzleOf(character: Model?): Vector3?
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID then
			local bore = child:FindFirstChild("Bore")
			if bore and bore:IsA("BasePart") then
				return bore.Position
			end
		end
	end
	local head = character:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head.Position else nil
end

local function drawShot(from: Vector3, to: Vector3, normal: Vector3, hitSurface: boolean)
	-- Muzzle flash with a quick burst of light.
	local flash =
		effectPart("MuzzleFlash", Vector3.new(0.5, 0.5, 0.5), CFrame.new(from), TRACER_COLOR)
	flash.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = TRACER_COLOR
	light.Brightness = 4
	light.Range = 12
	light.Parent = flash
	fadeAndRemove(flash, 0.06)

	-- Tracer: a thin streak from the muzzle to the hit.
	local length = (to - from).Magnitude
	if length > 0.5 then
		local tracer = effectPart(
			"Tracer",
			Vector3.new(0.07, 0.07, length),
			CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2),
			TRACER_COLOR
		)
		tracer.Transparency = 0.2
		fadeAndRemove(tracer, 0.08)
	end

	-- Impact: a small spark and a dark mark on the surface.
	if hitSurface then
		local spark = effectPart("Spark", Vector3.new(0.4, 0.4, 0.4), CFrame.new(to), TRACER_COLOR)
		spark.Shape = Enum.PartType.Ball
		fadeAndRemove(spark, 0.12)
		if normal.Magnitude > 0.5 then
			local mark = effectPart(
				"BulletHole",
				Vector3.new(0.25, 0.25, 0.02),
				CFrame.lookAt(to + normal * 0.01, to + normal * 2),
				Palette.BLACK
			)
			mark.Material = Enum.Material.SmoothPlastic
			task.delay(4, function()
				fadeAndRemove(mark, 1)
			end)
		end
	end
end

---------------------------------------------------------------- HUD

type Hud = {
	gui: ScreenGui,
	bars: { Frame },
	dot: Frame,
	ammo: TextLabel,
	hint: TextLabel,
}

local function makeHud(): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "DeagleHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false

	local function bar(size: UDim2): Frame
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Size = size
		frame.BackgroundColor3 = Palette.WHITE
		frame.BorderSizePixel = 0
		local stroke = Instance.new("UIStroke")
		stroke.Color = Palette.BLACK
		stroke.Transparency = 0.4
		stroke.Parent = frame
		frame.Parent = gui
		return frame
	end

	-- Four short lines around a dot; they spread out when you fire.
	local bars = {
		bar(UDim2.fromOffset(2, 9)), -- top
		bar(UDim2.fromOffset(2, 9)), -- bottom
		bar(UDim2.fromOffset(9, 2)), -- left
		bar(UDim2.fromOffset(9, 2)), -- right
	}
	local dot = bar(UDim2.fromOffset(3, 3))
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.BackgroundColor3 = Palette.RED

	local ammo = Instance.new("TextLabel")
	ammo.AnchorPoint = Vector2.new(1, 1)
	ammo.Position = UDim2.new(1, -32, 1, -28)
	ammo.Size = UDim2.fromOffset(160, 44)
	ammo.BackgroundTransparency = 1
	ammo.FontFace = FONT
	ammo.TextSize = 36
	ammo.TextColor3 = Palette.WHITE
	ammo.TextXAlignment = Enum.TextXAlignment.Right
	ammo.TextStrokeTransparency = 0.6
	ammo.Parent = gui

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(1, 1)
	hint.Position = UDim2.new(1, -32, 1, -72)
	hint.Size = UDim2.fromOffset(200, 20)
	hint.BackgroundTransparency = 1
	hint.FontFace = FONT
	hint.TextSize = 16
	hint.TextColor3 = Palette.RED
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.TextStrokeTransparency = 0.6
	hint.Parent = gui

	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	return { gui = gui, bars = bars, dot = dot, ammo = ammo, hint = hint }
end

local function updateHud(hud: Hud)
	local tool = held
	hud.gui.Enabled = tool ~= nil
	if not tool then
		return
	end

	local gap = 7 + spread * 12
	hud.bars[1].Position = UDim2.new(0.5, 0, 0.5, -gap - 4)
	hud.bars[2].Position = UDim2.new(0.5, 0, 0.5, gap + 4)
	hud.bars[3].Position = UDim2.new(0.5, -gap - 4, 0.5, 0)
	hud.bars[4].Position = UDim2.new(0.5, gap + 4, 0.5, 0)
	local color = Palette.WHITE:Lerp(Palette.RED, hitFlash)
	for _, frame in hud.bars do
		frame.BackgroundColor3 = color
	end

	local ammo = tool:GetAttribute("Ammo")
	local count = if typeof(ammo) == "number" then ammo else 0
	hud.ammo.Text = `{count} / {Config.Deagle.MAGAZINE}`
	if tool:GetAttribute("Reloading") == true then
		hud.hint.Text = "RELOADING"
	elseif count <= 2 then
		hud.hint.Text = "R  RELOAD"
	else
		hud.hint.Text = ""
	end
end

---------------------------------------------------------------- input

local fireEvent: RemoteEvent
local reloadEvent: RemoteEvent

local function tryFire()
	local tool = held
	local character = LOCAL_PLAYER.Character
	local camera = Workspace.CurrentCamera
	if not (tool and character and camera) then
		return
	end
	local now = os.clock()
	if now - lastFire < Config.Deagle.FIRE_INTERVAL or tool:GetAttribute("Reloading") == true then
		return
	end
	local ammo = tool:GetAttribute("Ammo")
	if typeof(ammo) ~= "number" or ammo <= 0 then
		reloadEvent:FireServer()
		return
	end
	lastFire = now

	local direction = camera.CFrame.LookVector
	fireEvent:FireServer(direction)

	-- Draw our own shot right away (the server's answer comes a moment later).
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, effectsFolder }
	local origin = camera.CFrame.Position
	local result = Workspace:Raycast(origin, direction * Config.Deagle.RANGE, params)
	local hit = if result then result.Position else origin + direction * Config.Deagle.RANGE
	drawShot(
		muzzleOf(character) or origin,
		hit,
		if result then result.Normal else Vector3.zero,
		result ~= nil
	)

	DeagleController.kick(character)
	cameraKick = 2.2
	spread = 1
end

local function setHeld(tool: Tool?)
	held = tool
	UserInputService.MouseIconEnabled = tool == nil
end

local function watchCharacter(character: Model)
	setHeld(nil)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID then
			setHeld(child)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if child == held then
			setHeld(nil)
		end
	end)
end

function GunController.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	fireEvent = remotes:WaitForChild("FireDeagle") :: RemoteEvent
	reloadEvent = remotes:WaitForChild("ReloadDeagle") :: RemoteEvent
	local shotEvent = remotes:WaitForChild("DeagleShot") :: RemoteEvent

	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "GunEffects"
	effectsFolder.Parent = Workspace

	local hud = makeHud()

	LOCAL_PLAYER.CharacterAdded:Connect(watchCharacter)
	if LOCAL_PLAYER.Character then
		watchCharacter(LOCAL_PLAYER.Character)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not held then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			tryFire()
		elseif input.KeyCode == Enum.KeyCode.R then
			reloadEvent:FireServer()
		end
	end)

	-- Everyone else's shots (ours were already drawn when we fired).
	shotEvent.OnClientEvent:Connect(
		function(
			shooter: unknown,
			hitPosition: unknown,
			hitNormal: unknown,
			victim: unknown,
			_headshot: unknown
		)
			if typeof(shooter) ~= "Instance" or not shooter:IsA("Player") then
				return
			end
			if shooter == LOCAL_PLAYER then
				if victim ~= nil then
					hitFlash = 1 -- hit marker: the crosshair flashes red
				end
				return
			end
			if typeof(hitPosition) ~= "Vector3" then
				return
			end
			local from = muzzleOf(shooter.Character)
			if from then
				local normal = if typeof(hitNormal) == "Vector3" then hitNormal else Vector3.zero
				drawShot(from, hitPosition, normal, normal.Magnitude > 0.5)
			end
			if shooter.Character then
				DeagleController.kick(shooter.Character)
			end
		end
	)

	-- Camera kick and HUD. The default camera keeps whatever rotation we
	-- give it, so apply only the change each frame: the view jumps up when
	-- you fire and comes back down to where you were aiming.
	RunService:BindToRenderStep(
		"DeagleKick",
		Enum.RenderPriority.Camera.Value + 2,
		function(dt: number)
			local camera = Workspace.CurrentCamera
			-- Free cursor while the gun is put away: first person normally locks
			-- the mouse in the middle. Holding right click still turns the view.
			if
				not held
				and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
			then
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end
			cameraKick *= math.exp(-dt * 12)
			if cameraKick < 0.01 then
				cameraKick = 0
			end
			local delta = cameraKick - appliedKick
			if camera and math.abs(delta) > 1e-4 then
				camera.CFrame *= CFrame.Angles(math.rad(delta), 0, 0)
				appliedKick = cameraKick
			end
			spread *= math.exp(-dt * 9)
			hitFlash = math.max(0, hitFlash - dt * 5)
			updateHud(hud)
		end
	)
end

return GunController
