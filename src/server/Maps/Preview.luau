--!strict
-- For decorating maps by hand in Studio (see docs/decorating-maps.md).
--
-- In EDIT mode (not Play), paste this into the Command Bar:
--
--   require(game.ServerScriptService.Server.Maps.Preview).show("Warehouse")
--
-- It builds the map at Config.Maps.PREVIEW_CENTRE in Workspace.MapPreview.
-- Put your own models in ServerStorage.MapDecor.Warehouse (positioned on
-- the preview), then remove the preview with .hide(). In the game, every
-- copy of the map gets your models, moved to where that copy is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapBuilder = require(script.Parent.MapBuilder)
local Registry = require(script.Parent.Registry)

local Preview = {}

function Preview.hide()
	local old = Workspace:FindFirstChild("MapPreview")
	if old then
		old:Destroy()
	end
end

function Preview.show(id: string)
	local def = Registry[id]
	assert(def, `no map called "{id}"; try one of: Farm, Warehouse, Western, Rooftop, Ranked`)
	Preview.hide()
	local folder = Instance.new("Folder")
	folder.Name = "MapPreview"
	folder.Parent = Workspace
	-- Without the hand-made decor, so you do not get it twice.
	local model = MapBuilder.build(def, folder, Config.Maps.PREVIEW_CENTRE, id)
	local copied = model:FindFirstChild("HandDecor")
	if copied then
		copied:Destroy()
	end

	-- Make sure the decor folder exists, ready to fill.
	local decor = ServerStorage:FindFirstChild("MapDecor")
	if not decor then
		decor = Instance.new("Folder")
		decor.Name = "MapDecor"
		decor.Parent = ServerStorage
	end
	if not (decor :: Instance):FindFirstChild(id) then
		local mapFolder = Instance.new("Folder")
		mapFolder.Name = id
		mapFolder.Parent = decor
	end
	print(`[DeagleDuels] preview of {id} built at {Config.Maps.PREVIEW_CENTRE}`)
end

return Preview
