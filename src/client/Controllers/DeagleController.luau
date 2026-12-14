--!strict
-- Arm and slide animation for the Deagle, built in code (no uploaded
-- animation assets needed).
--
-- When any character equips the Deagle, this client poses that character's
-- arms each frame:
--   * draw: hand comes up from the hip holster, the left hand racks the
--     slide, then it settles;
--   * idle: your own character aims where your camera looks (first person);
--     other players hold a relaxed low-ready pose with a breathing sway;
--   * recoil: the arm kicks up and the slide blows back on every shot;
--   * reload: the gun tips in, the left hand swaps the magazine and racks.
-- Every client runs this for every character, so everyone sees everyone.
--
-- How: Roblox runs character animations just before PreSimulation, so
-- writing Motor6D.Transform in PreSimulation overrides the arms only and the
-- legs keep their walk/run animation.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local DeagleController = {}

local WEAPON_ID = "Deagle"
local LOCAL_PLAYER = Players.LocalPlayer
local ARM_PARTS =
	{ "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand" }

type Pose = {
	rsPitch: number, -- right shoulder, raise forward (degrees)
	rsYaw: number, -- right shoulder; positive swings it left, to the centre
	reBend: number, -- right elbow
	rwPitch: number, -- right wrist
	lsPitch: number,
	lsYaw: number, -- left shoulder; negative swings it right, towards the gun
	leBend: number,
	slide: number, -- 0 = forward, 1 = fully racked back
}

-- pose = nil means "the idle pose", whatever that is for this character.
type Key = { t: number, pose: Pose?, overshoot: boolean? }

local HOLSTER: Pose = {
	rsPitch = -6,
	rsYaw = 0,
	reBend = 10,
	rwPitch = 0,
	lsPitch = 0,
	lsYaw = 0,
	leBend = 0,
	slide = 0,
}
local DRAW: Pose = {
	rsPitch = 30,
	rsYaw = 6,
	reBend = 55,
	rwPitch = -25,
	lsPitch = 10,
	lsYaw = -10,
	leBend = 20,
	slide = 0,
}
local PRESENT: Pose = {
	rsPitch = 86,
	rsYaw = 14,
	reBend = 6,
	rwPitch = 0,
	lsPitch = 45,
	lsYaw = -25,
	leBend = 50,
	slide = 0,
}
local GRAB: Pose = {
	rsPitch = 78,
	rsYaw = 22,
	reBend = 20,
	rwPitch = 4,
	lsPitch = 78,
	lsYaw = -50,
	leBend = 40,
	slide = 0,
}
local PULL: Pose = {
	rsPitch = 78,
	rsYaw = 22,
	reBend = 20,
	rwPitch = 4,
	lsPitch = 64,
	lsYaw = -38,
	leBend = 72,
	slide = 1,
}
local LOW_READY: Pose = {
	rsPitch = 55,
	rsYaw = 10,
	reBend = 12,
	rwPitch = 4,
	lsPitch = 0,
	lsYaw = 0,
	leBend = 0,
	slide = 0,
}
-- Reload: gun tipped in towards the chest, left hand down at the grip.
local MAG_OUT: Pose = {
	rsPitch = 45,
	rsYaw = 30,
	reBend = 55,
	rwPitch = -20,
	lsPitch = 30,
	lsYaw = -35,
	leBend = 65,
	slide = 1,
}
local MAG_IN: Pose = {
	rsPitch = 48,
	rsYaw = 30,
	reBend = 55,
	rwPitch = -15,
	lsPitch = 40,
	lsYaw = -45,
	leBend = 50,
	slide = 1,
}

local DRAW_CLIP: { Key } = {
	{ t = 0, pose = HOLSTER },
	{ t = 0.14, pose = DRAW },
	{ t = 0.34, pose = PRESENT, overshoot = true },
	{ t = 0.48, pose = GRAB },
	{ t = 0.58, pose = PULL },
	{ t = 0.66, pose = GRAB },
	{ t = 1.0, pose = nil },
}

local function reloadClip(length: number): { Key }
	local k = length / 1.6
	return {
		{ t = 0, pose = nil },
		{ t = 0.25 * k, pose = MAG_OUT },
		{ t = 0.75 * k, pose = MAG_OUT },
		{ t = 0.95 * k, pose = MAG_IN },
		{ t = 1.15 * k, pose = GRAB },
		{ t = 1.25 * k, pose = PULL },
		{ t = 1.33 * k, pose = GRAB },
		{ t = 1.6 * k, pose = nil },
	}
end
local RELOAD_CLIP = reloadClip(Config.Weapon.RELOAD_TIME)

type Rig = {
	rShoulder: Motor6D,
	rElbow: Motor6D?,
	rWrist: Motor6D?,
	lShoulder: Motor6D?,
	lElbow: Motor6D?,
}

type Active = {
	tool: Tool,
	clip: { Key },
	clipStart: number,
	recoilAt: number,
	rig: Rig?,
	slideWeld: Weld?,
	slideBase: CFrame?,
	slideTravel: number,
	reloadConnection: RBXScriptConnection?,
}

local active: { [Model]: Active } = {}

local function motor(character: Model, partName: string, jointName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local joint = part and part:FindFirstChild(jointName)
	if joint and joint:IsA("Motor6D") then
		return joint
	end
	return nil
end

-- Only R15 rigs are posed; R6 characters still get the slide animation.
local function findRig(character: Model): Rig?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return nil
	end
	local rShoulder = motor(character, "RightUpperArm", "RightShoulder")
	if not rShoulder then
		return nil
	end
	return {
		rShoulder = rShoulder,
		rElbow = motor(character, "RightLowerArm", "RightElbow"),
		rWrist = motor(character, "RightHand", "RightWrist"),
		lShoulder = motor(character, "LeftUpperArm", "LeftShoulder"),
		lElbow = motor(character, "LeftLowerArm", "LeftElbow"),
	}
end

local function smooth(a: number): number
	return a * a * (3 - 2 * a)
end

local function backOut(a: number): number
	local c = 1.6
	local b = a - 1
	return 1 + (c + 1) * b * b * b + c * b * b
end

local function lerpPose(a: Pose, b: Pose, k: number): Pose
	local function mix(x: number, y: number): number
		return x + (y - x) * k
	end
	return {
		rsPitch = mix(a.rsPitch, b.rsPitch),
		rsYaw = mix(a.rsYaw, b.rsYaw),
		reBend = mix(a.reBend, b.reBend),
		rwPitch = mix(a.rwPitch, b.rwPitch),
		lsPitch = mix(a.lsPitch, b.lsPitch),
		lsYaw = mix(a.lsYaw, b.lsYaw),
		leBend = mix(a.leBend, b.leBend),
		slide = mix(a.slide, b.slide),
	}
end

-- Your own character: the gun points straight where the camera looks.
local function aimPose(): Pose
	local camera = Workspace.CurrentCamera
	local pitch = if camera
		then math.deg(math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1)))
		else 0
	return {
		rsPitch = 90 + pitch,
		rsYaw = Config.Weapon.AIM_YAW,
		reBend = 0,
		rwPitch = 0,
		lsPitch = 0,
		lsYaw = 0,
		leBend = 0,
		slide = 0,
	}
end

local function idlePose(isLocal: boolean, now: number): Pose
	if isLocal then
		return aimPose()
	end
	local pose = table.clone(LOW_READY)
	pose.rsPitch += math.sin(now * 1.7) * 1.4
	pose.rsYaw += math.sin(now * 1.1) * 0.9
	pose.reBend += math.sin(now * 1.7 + 0.6) * 1.2
	return pose
end

local function sample(clip: { Key }, t: number, idle: Pose): Pose
	if t >= clip[#clip].t then
		return idle
	end
	for i = 2, #clip do
		local prev, key = clip[i - 1], clip[i]
		if t <= key.t then
			local a = (t - prev.t) / (key.t - prev.t)
			local k = if key.overshoot then backOut(a) else smooth(a)
			return lerpPose(prev.pose or idle, key.pose or idle, k)
		end
	end
	return idle
end

local function rotation(pitch: number, yaw: number): CFrame
	return CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
end

local function apply(state: Active, pose: Pose, now: number)
	-- Recoil: the arm kicks up and settles; the slide blows back and returns.
	local since = now - state.recoilAt
	local kick = math.exp(-since * 14)
	local blowback = if since < 0.04
		then since / 0.04
		elseif since < 0.12 then 1 - (since - 0.04) / 0.08
		else 0

	local rig = state.rig
	if rig then
		rig.rShoulder.Transform = rotation(pose.rsPitch + 12 * kick, pose.rsYaw)
		if rig.rElbow then
			rig.rElbow.Transform = rotation(pose.reBend + 6 * kick, 0)
		end
		if rig.rWrist then
			rig.rWrist.Transform = rotation(pose.rwPitch + 8 * kick, 0)
		end
		if rig.lShoulder then
			rig.lShoulder.Transform = rotation(pose.lsPitch, pose.lsYaw)
		end
		if rig.lElbow then
			rig.lElbow.Transform = rotation(pose.leBend, 0)
		end
	end

	local weld, base = state.slideWeld, state.slideBase
	if weld and base then
		local slide = math.max(pose.slide, blowback)
		weld.C0 = base * CFrame.new(0, 0, slide * Config.Weapon.SLIDE_TRAVEL * state.slideTravel)
	end
end

local function stop(character: Model)
	local state = active[character]
	if not state then
		return
	end
	active[character] = nil
	if state.reloadConnection then
		state.reloadConnection:Disconnect()
	end
	if state.slideWeld and state.slideBase then
		state.slideWeld.C0 = state.slideBase
	end
	-- Hand the arms back to the normal animations.
	local rig = state.rig
	if rig then
		for _, joint in { rig.rShoulder, rig.rElbow, rig.rWrist, rig.lShoulder, rig.lElbow } do
			if joint then
				joint.Transform = CFrame.identity
			end
		end
	end
end

local function start(character: Model, tool: Tool)
	stop(character)
	local state: Active = {
		tool = tool,
		clip = DRAW_CLIP,
		clipStart = os.clock(),
		recoilAt = -math.huge,
		rig = findRig(character),
		slideTravel = 1,
	}
	local slide = tool:FindFirstChild("Slide")
	local weld = slide and slide:FindFirstChild("SlideWeld")
	if weld and weld:IsA("Weld") then
		local base = weld:GetAttribute("BaseC0")
		state.slideWeld = weld
		state.slideBase = if typeof(base) == "CFrame" then base else weld.C0
		local travel = weld:GetAttribute("Travel")
		state.slideTravel = if typeof(travel) == "number" then travel else 1
	end
	-- The server flips "Reloading" on the tool; everyone plays the reload.
	state.reloadConnection = tool:GetAttributeChangedSignal("Reloading"):Connect(function()
		if tool:GetAttribute("Reloading") == true then
			state.clip = RELOAD_CLIP
			state.clipStart = os.clock()
		end
	end)
	active[character] = state
end

-- Called by GunController when a character fires.
function DeagleController.kick(character: Model)
	local state = active[character]
	if state then
		state.recoilAt = os.clock()
	end
end

local function isDeagle(child: Instance): boolean
	return child:IsA("Tool") and child:GetAttribute("Weapon") == WEAPON_ID
end

local function watchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if isDeagle(child) then
			start(character, child :: Tool)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		local state = active[character]
		if state and state.tool == child then
			stop(character)
		end
	end)
	character.Destroying:Connect(function()
		stop(character)
	end)
	for _, child in character:GetChildren() do
		if isDeagle(child) then
			start(character, child :: Tool)
		end
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

-- The training bot (tagged "Bot" by the server) arrives holding its gun.
local function watchBot(model: Instance)
	if not model:IsA("Model") then
		return
	end
	watchCharacter(model)
	for _, child in model:GetChildren() do
		if isDeagle(child) then
			start(model, child :: Tool)
		end
	end
end

function DeagleController.start()
	CollectionService:GetInstanceAddedSignal("Bot"):Connect(watchBot)
	for _, model in CollectionService:GetTagged("Bot") do
		watchBot(model)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			stop(player.Character)
		end
	end)

	RunService.PreSimulation:Connect(function()
		local now = os.clock()
		local mine = LOCAL_PLAYER.Character
		for character, state in active do
			if character.Parent == nil then
				stop(character)
				continue
			end
			local idle = idlePose(character == mine, now)
			apply(state, sample(state.clip, now - state.clipStart, idle), now)
		end
	end)

	-- First person hides your whole body. While you hold the Deagle, show
	-- your arms again (after the camera has hidden them) so you see your
	-- hands holding the gun.
	RunService:BindToRenderStep("DeagleArms", Enum.RenderPriority.Camera.Value + 1, function()
		local character = LOCAL_PLAYER.Character
		if not (character and active[character]) then
			return
		end
		for _, name in ARM_PARTS do
			local part = character:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				part.LocalTransparencyModifier = 0
			end
		end
		for _, part in active[character].tool:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 0
			end
		end
	end)
end

return DeagleController
