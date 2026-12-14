--!strict
-- What you see when you get hurt or killed.
--
-- * Hurt: the screen edges flash red when your health drops.
-- * Killed: for Config.KillCam.TIME seconds the camera leaves your body and
--   glides toward whoever killed you, with their name, how much health they
--   had left and whether it was a headshot. Then the normal camera returns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Janitor = require(ReplicatedStorage.Shared.Util.Janitor)

local KillCamController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEADSHOT_COLOR = Color3.fromRGB(255, 196, 40)
local RENDER_NAME = "KillCam"

local active: Janitor.Janitor? = nil
local hurtFrame: Frame

local function stopKillCam()
	local janitor = active
	if janitor then
		active = nil
		janitor:cleanup()
	end
end

local function label(
	parent: Instance,
	text: string,
	size: number,
	color: Color3,
	y: number
): TextLabel
	local textLabel = Instance.new("TextLabel")
	textLabel.AnchorPoint = Vector2.new(0.5, 1)
	textLabel.Position = UDim2.new(0.5, 0, 1, y)
	textLabel.Size = UDim2.new(1, 0, 0, size + 6)
	textLabel.BackgroundTransparency = 1
	textLabel.FontFace = FONT
	textLabel.TextSize = size
	textLabel.TextColor3 = color
	textLabel.TextStrokeTransparency = 0.5
	textLabel.Text = text
	textLabel.Parent = parent
	return textLabel
end

local function startKillCam(info: Types.KillInfo)
	stopKillCam()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local janitor = Janitor.new()
	active = janitor

	-- Banner with black bars top and bottom.
	local gui = janitor:add(Instance.new("ScreenGui"))
	gui.Name = "KillCam"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	for _, top in { true, false } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1)
		bar.Size = UDim2.fromScale(1, 0.11)
		bar.BackgroundColor3 = Palette.BLACK
		bar.BorderSizePixel = 0
		bar.Parent = gui
	end
	label(gui, "ELIMINATED BY", 18, Palette.GREY_PALE, -96)
	label(gui, string.upper(info.killer.DisplayName), 40, Palette.RED, -50)
	label(
		gui,
		if info.headshot
			then `HEADSHOT  ·  {info.killerHealth} HP LEFT`
			else `{info.killerHealth} HP LEFT`,
		18,
		if info.headshot then HEADSHOT_COLOR else Palette.WHITE,
		-24
	)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	-- Glide from where we died toward the killer, always looking at them.
	local start = camera.CFrame.Position
	local elapsed = 0
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(
		RENDER_NAME,
		Enum.RenderPriority.Camera.Value + 5,
		function(dt: number)
			elapsed += dt
			local character = info.killer.Character
			local head = character and character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				local target = head.Position
				local away = start - target
				local finish = if away.Magnitude > 0.1
					then target + away.Unit * math.min(Config.KillCam.END_DISTANCE, away.Magnitude)
					else start
				local alpha = TweenService:GetValue(
					math.min(elapsed / Config.KillCam.TIME, 1),
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out
				)
				local position = start:Lerp(finish, alpha) + Vector3.new(0, alpha * 1.5, 0)
				camera.CFrame = CFrame.lookAt(position, target)
			end
			if elapsed >= Config.KillCam.TIME then
				stopKillCam()
			end
		end
	)
	janitor:add(function()
		RunService:UnbindFromRenderStep(RENDER_NAME)
		camera.CameraType = Enum.CameraType.Custom
		local current = LOCAL_PLAYER.Character
		local humanoid = current and current:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end)
end

local function watchHealth(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	local last = humanoid.Health
	-- Disconnected automatically when the character is destroyed.
	humanoid.HealthChanged:Connect(function(health: number)
		if health < last then
			hurtFrame.BackgroundTransparency = 0.55
			TweenService:Create(hurtFrame, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
				:Play()
		end
		last = health
	end)
end

function KillCamController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HurtFlash"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	hurtFrame = Instance.new("Frame")
	hurtFrame.Size = UDim2.fromScale(1, 1)
	hurtFrame.BackgroundColor3 = Palette.RED
	hurtFrame.BackgroundTransparency = 1
	hurtFrame.BorderSizePixel = 0
	local gradient = Instance.new("UIGradient")
	-- Clear in the middle, red at the edges.
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.9),
		NumberSequenceKeypoint.new(0.7, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	gradient.Parent = hurtFrame
	hurtFrame.Parent = gui
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")

	Remotes.KillCam.connect(startKillCam)
	LOCAL_PLAYER.CharacterAdded:Connect(function(character)
		stopKillCam() -- respawned early: give the camera back
		watchHealth(character)
	end)
	if LOCAL_PLAYER.Character then
		task.spawn(watchHealth, LOCAL_PLAYER.Character)
	end
end

return KillCamController
