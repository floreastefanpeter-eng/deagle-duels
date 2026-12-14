--!strict
-- Every arena map by id. The ids and display names players see are in
-- Config.Maps.LIST; this connects each id to its builder.

local MapBuilder = require(script.Parent.MapBuilder)

local Registry: { [string]: MapBuilder.MapDef } = {
	Farm = require(script.Parent.Farm),
	Warehouse = require(script.Parent.Warehouse),
	Western = require(script.Parent.Western),
	Rooftop = require(script.Parent.Rooftop),
	Ranked = require(script.Parent.RankedArena),
}

return table.freeze(Registry)
