--!strict
-- Saves the player's settings (sensitivity, FOV, volume) with their data,
-- so they follow them to every server. The values only change their own
-- screen, but they are still clamped to Config.Settings here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Schema = require(script.Parent.Parent.Data.Schema)
local DataService = require(script.Parent.DataService)

local SettingsService = {}

function SettingsService.start()
	Remotes.SaveSettings.connect(function(player: Player, settings: Types.Settings)
		local ranges = Config.Settings
		DataService.update(player, function(data)
			data.settings = {
				sensitivity = Schema.clampSetting(settings.sensitivity, ranges.SENSITIVITY),
				fov = Schema.clampSetting(settings.fov, ranges.FOV),
				volume = Schema.clampSetting(settings.volume, ranges.VOLUME),
			}
		end)
	end)
end

return SettingsService
