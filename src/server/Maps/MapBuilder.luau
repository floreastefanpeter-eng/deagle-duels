--!strict
-- Builds one copy of a map from its definition (Maps/<Name>.luau).
--
-- A definition is mostly data:
--   lighting  how the sky and colours look while you are on this map
--             (applied on your screen by ArenaLightingController)
--   layout    list of cover pieces for ONE half (crates, barrels,
--             containers... see Kit.place); built twice, the second time
--             turned 180 degrees, so the map is fair for both spawns
--   pieces    map-specific piece kinds used in `layout`
--   shared    builds what sits once in the middle (ground, centre piece)
--   half      builds one half's buildings and decoration (also twice)
--
-- Extra decoration made by hand in Studio is copied in from
-- ServerStorage.MapDecor.<map id> (see docs/decorating-maps.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.Kit)

local MapBuilder = {}

export type Lighting = {
	clockTime: number,
	brightness: number,
	exposure: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	saturation: number,
	contrast: number,
	tint: Color3,
}

export type MapDef = {
	id: string,
	half: Vector2, -- half size of the play area in metres (X, Z)
	spawnZ: number, -- metres from the centre to each spawn
	lighting: Lighting,
	layout: { Kit.Piece }?,
	pieces: { [string]: (Kit.Ctx, Kit.Piece) -> () }?,
	shared: ((ctx: Kit.Ctx) -> ())?,
	half_: ((ctx: Kit.Ctx) -> ())?,
	-- A map that builds itself completely (the farm).
	custom: ((parent: Instance, centre: Vector3, name: string) -> Model)?,
}

local function setLighting(model: Model, lighting: Lighting)
	model:SetAttribute("ClockTime", lighting.clockTime)
	model:SetAttribute("Brightness", lighting.brightness)
	model:SetAttribute("Exposure", lighting.exposure)
	model:SetAttribute("Ambient", lighting.ambient)
	model:SetAttribute("OutdoorAmbient", lighting.outdoorAmbient)
	model:SetAttribute("Saturation", lighting.saturation)
	model:SetAttribute("Contrast", lighting.contrast)
	model:SetAttribute("Tint", lighting.tint)
end

-- Hand-made decoration from ServerStorage.MapDecor.<id>, built around
-- Config.Maps.PREVIEW_CENTRE, moved to this copy of the map.
local function copyDecor(def: MapDef, model: Model, centre: Vector3)
	local folder = ServerStorage:FindFirstChild("MapDecor")
	local source = folder and folder:FindFirstChild(def.id)
	if not source then
		return
	end
	local offset = centre - Config.Maps.PREVIEW_CENTRE
	local decor = Instance.new("Model")
	decor.Name = "HandDecor"
	for _, child in source:GetChildren() do
		local copy = child:Clone()
		if copy:IsA("PVInstance") then
			copy:PivotTo(copy:GetPivot() + offset)
		end
		copy.Parent = decor
	end
	decor.Parent = model
end

function MapBuilder.build(def: MapDef, parent: Instance, centre: Vector3, name: string): Model
	local model: Model
	local custom = def.custom
	if custom then
		model = custom(parent, centre, name)
	else
		model = Instance.new("Model")
		model.Name = name
		-- Small maps: send all of it to everyone so nothing pops in.
		model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		local ctx = Kit.new(model, centre)
		if def.shared then
			def.shared(ctx)
		end
		for _, side in { ctx, Kit.flipped(ctx) } do
			Kit.spawn(side, 0, def.spawnZ)
			for _, piece in def.layout or {} do
				Kit.place(side, piece, def.pieces)
			end
			if def.half_ then
				def.half_(side)
			end
		end
		Kit.boundary(ctx, def.half.X, def.half.Y, 14)
		model.Parent = parent
	end
	model:SetAttribute("Centre", centre)
	model:SetAttribute("MapId", def.id)
	setLighting(model, def.lighting)
	copyDecor(def, model, centre)
	return model
end

return MapBuilder
