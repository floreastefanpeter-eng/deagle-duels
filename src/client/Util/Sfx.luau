--!strict
-- Plays one-shot sounds from Config.Sounds, either flat (your own gun, hit
-- markers) or in the world at a position (other players' shots).

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

export type SoundSpec = { read id: string, read volume: number, read speed: number }

local Sfx = {}

local master = 1 -- the player's volume setting (0..1)

-- Volume setting for every sound played from now on.
function Sfx.setVolume(volume: number)
	master = math.clamp(volume, 0, 1)
end

local function make(spec: SoundSpec): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = spec.id
	sound.Volume = spec.volume * master
	sound.PlaybackSpeed = spec.speed
	return sound
end

-- Flat sound, same volume wherever you look.
function Sfx.play(spec: SoundSpec)
	local sound = make(spec)
	sound.Parent = SoundService
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	-- In case the sound never loads (bad id), clean up anyway.
	task.delay(5, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- Sound coming from a point in the world (quieter further away).
function Sfx.playAt(spec: SoundSpec, position: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Parent = Workspace.Terrain
	attachment.WorldPosition = position
	local sound = make(spec)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 250
	sound.Parent = attachment
	sound:Play()
	task.delay(5, function()
		attachment:Destroy()
	end)
end

return Sfx
