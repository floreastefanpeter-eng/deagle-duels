--!strict
-- Draw and idle animation for the Deagle, built in code (no uploaded
-- animation assets needed).
--
-- When any character equips the Deagle, this client poses that character's
-- arms each frame: hand comes up from the hip holster, the gun is presented,
-- the left hand racks the slide, then it settles into a relaxed low-ready
-- idle with a gentle breathing sway. Every client runs this for every
-- character, so everyone sees everyone's draw.
--
-- How: Roblox runs character animations just before PreSimulation, so
-- writing Motor6D.Transform in PreSimulation overrides the arms only and the
-- legs keep their walk/run animation.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local DeagleController = {}

local WEAPON_ID = "Deagle"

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

type Key = { t: number, pose: Pose, overshoot: boolean? }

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
local IDLE: Pose = {
	rsPitch = 55,
	rsYaw = 10,
	reBend = 12,
	rwPitch = 4,
	lsPitch = 0,
	lsYaw = 0,
	leBend = 0,
	slide = 0,
}

local KEYS: { Key } = {
	{ t = 0, pose = HOLSTER },
	{ t = 0.14, pose = DRAW },
	{ t = 0.34, pose = PRESENT, overshoot = true },
	{ t = 0.48, pose = GRAB },
	{ t = 0.58, pose = PULL },
	{ t = 0.66, pose = GRAB },
	{ t = 1.0, pose = IDLE },
}
local DRAW_LENGTH = KEYS[#KEYS].t

type Rig = {
	rShoulder: Motor6D,
	rElbow: Motor6D?,
	rWrist: Motor6D?,
	lShoulder: Motor6D?,
	lElbow: Motor6D?,
}

type Active = {
	tool: Tool,
	startedAt: number,
	rig: Rig?,
	slideWeld: Weld?,
	slideBase: CFrame?,
	slideTravel: number,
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

local function poseAt(t: number): Pose
	if t >= DRAW_LENGTH then
		-- Idle: slow breathing sway on top of the low-ready pose.
		local s = t - DRAW_LENGTH
		local pose = table.clone(IDLE)
		pose.rsPitch += math.sin(s * 1.7) * 1.4
		pose.rsYaw += math.sin(s * 1.1) * 0.9
		pose.reBend += math.sin(s * 1.7 + 0.6) * 1.2
		return pose
	end
	for i = 2, #KEYS do
		local prev, key = KEYS[i - 1], KEYS[i]
		if t <= key.t then
			local a = (t - prev.t) / (key.t - prev.t)
			local k = if key.overshoot then backOut(a) else smooth(a)
			return lerpPose(prev.pose, key.pose, k)
		end
	end
	return IDLE
end

local function rotation(pitch: number, yaw: number): CFrame
	return CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
end

local function apply(state: Active, pose: Pose)
	local rig = state.rig
	if rig then
		rig.rShoulder.Transform = rotation(pose.rsPitch, pose.rsYaw)
		if rig.rElbow then
			rig.rElbow.Transform = rotation(pose.reBend, 0)
		end
		if rig.rWrist then
			rig.rWrist.Transform = rotation(pose.rwPitch, 0)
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
		weld.C0 = base
			* CFrame.new(0, 0, pose.slide * Config.Deagle.SLIDE_TRAVEL * state.slideTravel)
	end
end

local function stop(character: Model)
	local state = active[character]
	if not state then
		return
	end
	active[character] = nil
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
	local state: Active = {
		tool = tool,
		startedAt = os.clock(),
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
	active[character] = state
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
		active[character] = nil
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

function DeagleController.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			active[player.Character] = nil
		end
	end)

	RunService.PreSimulation:Connect(function()
		local now = os.clock()
		for character, state in active do
			if character.Parent == nil then
				active[character] = nil
				continue
			end
			apply(state, poseAt(now - state.startedAt))
		end
	end)
end

return DeagleController
