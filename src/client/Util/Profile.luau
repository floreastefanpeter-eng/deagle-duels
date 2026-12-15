--!strict
-- The player's saved data as the server last sent it (ProfileData), kept
-- in one place so every controller sees the same copy. (A RemoteEvent
-- fired before anyone listens is only delivered to the first listener,
-- so controllers must not each connect to ProfileData themselves.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local Profile = {}

local current: Types.ProfileView? = nil
local changed = Instance.new("BindableEvent")

Remotes.ProfileData.connect(function(view: Types.ProfileView)
	current = view
	changed:Fire()
end)

function Profile.get(): Types.ProfileView?
	return current
end

-- Calls `callback` now (if data is here) and on every change.
function Profile.observe(callback: (Types.ProfileView) -> ()): RBXScriptConnection
	local view = current
	if view then
		task.spawn(callback, view)
	end
	return changed.Event:Connect(function()
		local latest = current
		if latest then
			callback(latest)
		end
	end)
end

return Profile
