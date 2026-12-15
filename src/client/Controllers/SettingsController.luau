--!strict
-- The SETTINGS screen: look sensitivity, field of view and sound volume,
-- with - / + buttons (easy on phones too). Changes apply at once and are
-- sent to the server (SaveSettings) a moment after the last click, so they
-- are saved with the player's data and follow them to every server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local Profile = require(script.Parent.Parent.Util.Profile)
local Responsive = require(script.Parent.Parent.Util.Responsive)
local Sfx = require(script.Parent.Parent.Util.Sfx)

local SettingsController = {}

local LOCAL_PLAYER = Players.LocalPlayer
local BOLD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local HEAVY = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local SAVE_DELAY = 1.5

type Range = { read min: number, read max: number, read step: number, read default: number }
type Key = "sensitivity" | "fov" | "volume"

local settings: Types.Settings = {
	sensitivity = Config.Settings.SENSITIVITY.default,
	fov = Config.Settings.FOV.default,
	volume = Config.Settings.VOLUME.default,
}
local loaded = false -- got the saved settings from the server
local isOpen = false
local saveToken = 0
local refreshUi: () -> () = function() end

local function apply()
	UserInputService.MouseDeltaSensitivity = settings.sensitivity
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = settings.fov
	end
	Sfx.setVolume(settings.volume)
end

local function scheduleSave()
	saveToken += 1
	local token = saveToken
	task.delay(SAVE_DELAY, function()
		if token == saveToken then
			Remotes.SaveSettings.fire(table.clone(settings))
		end
	end)
end

function SettingsController.toggle()
	isOpen = not isOpen
	refreshUi()
end

function SettingsController.close()
	isOpen = false
	refreshUi()
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function smallButton(parent: Instance, name: string, text: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.fromOffset(52, 44)
	b.BackgroundColor3 = Palette.GREY_DARK
	b.FontFace = HEAVY
	b.TextSize = 24
	b.TextColor3 = Palette.WHITE
	b.Text = text
	b.Modal = true
	corner(b, 6)
	b.Parent = parent
	return b
end

local function makeUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SettingsUi"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 6
	gui.Enabled = false

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.45)
	panel.Size = UDim2.fromOffset(500, 330)
	panel.BackgroundColor3 = Palette.BLACK
	panel.BackgroundTransparency = 0.08
	corner(panel, 10)
	panel.Parent = gui

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(24, 16)
	title.Size = UDim2.fromOffset(300, 28)
	title.FontFace = HEAVY
	title.TextSize = 24
	title.TextColor3 = Palette.RED
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "SETTINGS"
	title.Parent = panel

	local close = smallButton(panel, "Close", "X")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -14, 0, 12)
	close.Size = UDim2.fromOffset(40, 36)
	close.TextSize = 16
	close.Activated:Connect(SettingsController.close)

	local rows: { { key: Key, range: Range, value: TextLabel, format: (number) -> string } } = {}
	local function addRow(
		index: number,
		key: Key,
		name: string,
		range: Range,
		format: (number) -> string
	)
		local top = 64 + (index - 1) * 70
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(24, top)
		label.Size = UDim2.fromOffset(200, 44)
		label.FontFace = BOLD
		label.TextSize = 18
		label.TextColor3 = Palette.WHITE
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = name
		label.Parent = panel
		local minus = smallButton(panel, `{key}Minus`, "-")
		minus.Position = UDim2.fromOffset(230, top)
		local value = Instance.new("TextLabel")
		value.BackgroundTransparency = 1
		value.Position = UDim2.fromOffset(290, top)
		value.Size = UDim2.fromOffset(120, 44)
		value.FontFace = HEAVY
		value.TextSize = 20
		value.TextColor3 = Palette.WHITE
		value.Parent = panel
		local plus = smallButton(panel, `{key}Plus`, "+")
		plus.Position = UDim2.fromOffset(418, top)
		local function change(direction: number)
			local current = (settings :: any)[key] :: number
			local nextValue = math.clamp(current + direction * range.step, range.min, range.max);
			(settings :: any)[key] = math.floor(nextValue * 100 + 0.5) / 100
			apply()
			refreshUi()
			scheduleSave()
		end
		minus.Activated:Connect(function()
			change(-1)
		end)
		plus.Activated:Connect(function()
			change(1)
		end)
		table.insert(rows, { key = key, range = range, value = value, format = format })
	end
	addRow(1, "sensitivity", "LOOK SENSITIVITY", Config.Settings.SENSITIVITY, function(v)
		return string.format("%.1fx", v)
	end)
	addRow(2, "fov", "FIELD OF VIEW", Config.Settings.FOV, function(v)
		return `{math.floor(v + 0.5)}°`
	end)
	addRow(3, "volume", "SOUND VOLUME", Config.Settings.VOLUME, function(v)
		return `{math.floor(v * 100 + 0.5)}%`
	end)

	local reset = Instance.new("TextButton")
	reset.Name = "Reset"
	reset.AnchorPoint = Vector2.new(0.5, 1)
	reset.Position = UDim2.new(0.5, 0, 1, -18)
	reset.Size = UDim2.fromOffset(200, 40)
	reset.BackgroundColor3 = Palette.GREY_DARK
	reset.FontFace = HEAVY
	reset.TextSize = 16
	reset.TextColor3 = Palette.WHITE
	reset.Text = "RESET TO DEFAULT"
	reset.Modal = true
	corner(reset, 6)
	reset.Parent = panel
	reset.Activated:Connect(function()
		settings = {
			sensitivity = Config.Settings.SENSITIVITY.default,
			fov = Config.Settings.FOV.default,
			volume = Config.Settings.VOLUME.default,
		}
		apply()
		refreshUi()
		scheduleSave()
	end)

	refreshUi = function()
		gui.Enabled = isOpen
		for _, row in rows do
			row.value.Text = row.format((settings :: any)[row.key])
		end
	end

	Responsive.watch(gui)
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	refreshUi()
end

function SettingsController.start()
	makeUi()
	-- Saved settings arrive with the profile (first time only: after that
	-- the local values are newer than what the server echoes back).
	Profile.observe(function(view: Types.ProfileView)
		if loaded then
			return
		end
		loaded = true
		settings = table.clone(view.settings)
		apply()
		refreshUi()
	end)
	-- A new camera (respawn) starts with the default field of view.
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(apply)
	LOCAL_PLAYER.CharacterAdded:Connect(function()
		task.defer(apply)
	end)
	apply()
end

return SettingsController
