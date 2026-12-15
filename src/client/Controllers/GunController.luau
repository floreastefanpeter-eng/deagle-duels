--!strict
-- Shooting the Deagle on your side: crosshair, ammo counter, left click to
-- fire, R to reload, and the feedback (muzzle flash, tracer, impact,
-- sounds, camera kick, hit marker, damage numbers, headshot burst) for your
-- shots and everyone else's.
--
-- Your own shot is drawn and heard instantly; the server then does the
-- real hit check (CombatService) and answers with HitConfirm when it did
-- damage, which shows the hit marker and the damage number.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ContextActionService = game:GetService("ContextActionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local DeagleController = require(script.Parent.DeagleController)
local Sfx = require(script.Parent.Parent.Util.Sfx)

local GunController = {}

local WEAPON_ID = "Deagle"
local LOCAL_PLAYER = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local TRACER_COLOR = Color3.fromRGB(255, 226, 170)
local HEADSHOT_COLOR = Color3.fromRGB(255, 196, 40)
-- Studio only: ignore our own fire-rate limit to test the server's.
local SPAM_FIRE = Config.Debug.SPAM_FIRE and RunService:IsStudio()

local held: Tool? = nil
local lastFire = 0
local cameraKick = 0 -- degrees the view is kicked up right now; decays
local appliedKick = 0 -- how much of that is already applied to the camera
local spread = 0 -- crosshair bloom, 0..1
local hitFlash = 0 -- hit marker, 0..1
local hitColor = Palette.WHITE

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

-- Headshot: a gold flash and a ring that grows out from the head.
local function headshotBurst(position: Vector3)
	local flash =
		effectPart("HeadshotFlash", Vector3.one * 1.2, CFrame.new(position), HEADSHOT_COLOR)
	flash.Shape = Enum.PartType.Ball
	TweenService:Create(flash, TweenInfo.new(0.25), { Size = Vector3.one * 3 }):Play()
	fadeAndRemove(flash, 0.25)

	local camera = Workspace.CurrentCamera
	local facing = if camera then camera.CFrame.Position else position + Vector3.zAxis
	local ring = effectPart(
		"HeadshotRing",
		Vector3.new(0.1, 1, 1),
		CFrame.lookAt(position, facing) * CFrame.Angles(0, math.rad(90), 0),
		HEADSHOT_COLOR
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.2
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.1, 5, 5),
	}):Play()
	fadeAndRemove(ring, 0.35)
end

-- A number that pops up where the bullet hit, rises and fades.
local function damageNumber(position: Vector3, damage: number, zone: Types.HitZone, killed: boolean)
	local anchor =
		effectPart("DamageNumber", Vector3.one * 0.1, CFrame.new(position), Palette.WHITE)
	anchor.Transparency = 1

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 60)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.5, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 0.65)
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextScaled = true
	label.Text = `-{damage}`
	label.TextColor3 = if zone == "Head"
		then HEADSHOT_COLOR
		elseif killed then Palette.RED
		else Palette.WHITE
	label.TextStrokeTransparency = 0.3
	label.Parent = gui

	local tag = Instance.new("TextLabel")
	tag.Position = UDim2.fromScale(0, 0.65)
	tag.Size = UDim2.fromScale(1, 0.35)
	tag.BackgroundTransparency = 1
	tag.FontFace = FONT
	tag.TextScaled = true
	tag.Text = if zone == "Head" then "HEADSHOT" elseif killed then "KILL" else ""
	tag.TextColor3 = label.TextColor3
	tag.TextStrokeTransparency = 0.3
	tag.Parent = gui

	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(tag, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.9, function()
		anchor:Destroy()
	end)
end

---------------------------------------------------------------- HUD

type Hud = {
	gui: ScreenGui,
	bars: { Frame },
	dot: Frame,
	marker: Frame,
	markerBars: { Frame },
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

	-- Hit marker: an X of four short diagonal lines, shown on a hit.
	local marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.fromOffset(44, 44)
	marker.BackgroundTransparency = 1
	marker.Parent = gui
	local markerBars = {}
	for _, corner in
		{ Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) }
	do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.new(0.5, corner.X * 12, 0.5, corner.Y * 12)
		line.Size = UDim2.fromOffset(3, 12)
		line.Rotation = if corner.X == corner.Y then -45 else 45
		line.BorderSizePixel = 0
		line.BackgroundTransparency = 1
		line.Parent = marker
		table.insert(markerBars, line)
	end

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
	return {
		gui = gui,
		bars = bars,
		dot = dot,
		marker = marker,
		markerBars = markerBars,
		ammo = ammo,
		hint = hint,
	}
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
	for _, frame in hud.bars do
		frame.BackgroundColor3 = Palette.WHITE
	end
	-- The X grows a little and fades out after a hit.
	local size = 44 + (1 - hitFlash) * 10
	hud.marker.Size = UDim2.fromOffset(size, size)
	for _, line in hud.markerBars do
		line.BackgroundColor3 = hitColor
		line.BackgroundTransparency = 1 - hitFlash
	end

	local ammo = tool:GetAttribute("Ammo")
	local count = if typeof(ammo) == "number" then ammo else 0
	hud.ammo.Text = `{count} / {Config.Weapon.MAGAZINE}`
	if tool:GetAttribute("Reloading") == true then
		hud.hint.Text = "RELOADING"
	elseif count <= 2 then
		hud.hint.Text = "R  RELOAD"
	else
		hud.hint.Text = ""
	end
end

---------------------------------------------------------------- input

local function tryFire()
	local tool = held
	local character = LOCAL_PLAYER.Character
	local camera = Workspace.CurrentCamera
	if not (tool and character and camera) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:GetAttribute("Frozen") == true then
		return
	end
	local now = os.clock()
	local coolingDown = now - lastFire < Config.Weapon.FIRE_INTERVAL and not SPAM_FIRE
	if coolingDown or tool:GetAttribute("Reloading") == true then
		return
	end
	local ammo = tool:GetAttribute("Ammo")
	if typeof(ammo) ~= "number" or ammo <= 0 then
		Sfx.play(Config.Sounds.EMPTY)
		Remotes.ReloadDeagle.fire(nil)
		return
	end
	lastFire = now

	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector
	Remotes.FireDeagle.fire({ origin = origin, direction = direction })
	Sfx.play(Config.Sounds.FIRE)

	-- Draw our own shot right away (the server's answer comes a moment later).
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, effectsFolder }
	local result = Workspace:Raycast(origin, direction * Config.Weapon.RANGE, params)
	local hit = if result then result.Position else origin + direction * Config.Weapon.RANGE
	-- No bullet hole on people: the server decides hits, and marks on a
	-- moving body would float in the air.
	local model = result and result.Instance:FindFirstAncestorOfClass("Model")
	local onCharacter = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
	drawShot(
		muzzleOf(character) or origin,
		hit,
		if result then result.Normal else Vector3.zero,
		result ~= nil and not onCharacter
	)

	DeagleController.kick(character)
	cameraKick = 2.2
	spread = 1
end

local reloadSound: RBXScriptConnection? = nil

-- Phones and tablets: on-screen FIRE and RELOAD buttons while the gun is
-- out (a tap on the screen itself only turns the camera).
local FIRE_ACTION = "DeagleFire"
local RELOAD_ACTION = "DeagleReload"

local function setTouchButtons(on: boolean)
	if not UserInputService.TouchEnabled then
		return
	end
	if not on then
		ContextActionService:UnbindAction(FIRE_ACTION)
		ContextActionService:UnbindAction(RELOAD_ACTION)
		return
	end
	ContextActionService:BindAction(FIRE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			tryFire()
		end
		return Enum.ContextActionResult.Sink
	end, true)
	ContextActionService:SetTitle(FIRE_ACTION, "FIRE")
	ContextActionService:SetPosition(FIRE_ACTION, UDim2.new(1, -150, 1, -190))
	ContextActionService:BindAction(RELOAD_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			Remotes.ReloadDeagle.fire(nil)
		end
		return Enum.ContextActionResult.Sink
	end, true)
	ContextActionService:SetTitle(RELOAD_ACTION, "R")
	ContextActionService:SetPosition(RELOAD_ACTION, UDim2.new(1, -230, 1, -120))
	local fireButton = ContextActionService:GetButton(FIRE_ACTION)
	if fireButton then
		fireButton.Size = UDim2.fromOffset(96, 96)
	end
end

local function setHeld(tool: Tool?)
	held = tool
	setTouchButtons(tool ~= nil)
	UserInputService.MouseIconEnabled = tool == nil
	if reloadSound then
		reloadSound:Disconnect()
		reloadSound = nil
	end
	if tool then
		reloadSound = tool:GetAttributeChangedSignal("Reloading"):Connect(function()
			if tool:GetAttribute("Reloading") == true then
				Sfx.play(Config.Sounds.RELOAD)
			end
		end)
	end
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
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			tryFire()
		elseif input.KeyCode == Enum.KeyCode.R then
			Remotes.ReloadDeagle.fire(nil)
		end
	end)

	-- Our shot did damage: hit marker, sound, damage number.
	Remotes.HitConfirm.connect(function(hit: Types.HitConfirm)
		hitFlash = 1
		if hit.zone == "Head" then
			hitColor = HEADSHOT_COLOR
			Sfx.play(Config.Sounds.HEADSHOT)
			headshotBurst(hit.position)
		else
			hitColor = if hit.killed then Palette.RED else Palette.WHITE
			Sfx.play(Config.Sounds.HIT)
		end
		if hit.killed then
			Sfx.play(Config.Sounds.KILL)
		end
		damageNumber(hit.position, hit.damage, hit.zone, hit.killed)
	end)

	-- Everyone else's shots (ours were already drawn when we fired).
	Remotes.DeagleShot.connect(function(shot: Types.ShotEvent)
		local shooter = shot.shooter
		if shooter == LOCAL_PLAYER.Character then
			return
		end
		local from = muzzleOf(shooter) or shot.origin
		drawShot(from, shot.hitPosition, shot.hitNormal, shot.hitNormal.Magnitude > 0.5)
		Sfx.playAt(Config.Sounds.FIRE, from)
		if shot.headshot then
			headshotBurst(shot.hitPosition)
		end
		DeagleController.kick(shooter)
	end)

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
