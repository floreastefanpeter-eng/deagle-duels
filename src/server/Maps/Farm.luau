--!strict
-- The cartoon farm (built by World/Farm.luau) as one of the arena maps.

local Farm = require(script.Parent.Parent.World.Farm)
local MapBuilder = require(script.Parent.MapBuilder)

return {
	id = "Farm",
	half = Vector2.new(12.5, 12.5),
	spawnZ = 10.5,
	lighting = {
		clockTime = 14,
		brightness = 1.8,
		exposure = -0.12,
		ambient = Color3.fromRGB(96, 96, 104),
		outdoorAmbient = Color3.fromRGB(136, 136, 146),
		saturation = 0.15,
		contrast = 0.05,
		tint = Color3.fromRGB(255, 252, 244),
	},
	custom = Farm.build,
} :: MapBuilder.MapDef
