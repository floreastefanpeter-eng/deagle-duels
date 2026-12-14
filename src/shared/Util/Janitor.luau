--!strict
-- Collects things that must be cleaned up together (connections,
-- instances, functions) and cleans them all with one call. Every round,
-- match and character keeps one, so nothing is left connected afterwards.

export type Janitor = {
	add: <T>(self: Janitor, item: T) -> T,
	cleanup: (self: Janitor) -> (),
}

type Impl = Janitor & { items: { any } }

local Janitor = {}

local function add<T>(self: Impl, item: T): T
	table.insert(self.items, item)
	return item
end

local function cleanup(self: Impl)
	local items = self.items
	self.items = {}
	for i = #items, 1, -1 do
		local item: any = items[i]
		local kind = typeof(item)
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			item:Destroy()
		elseif kind == "function" then
			item()
		elseif kind == "table" then
			local nested: any = item.cleanup
			if typeof(nested) == "function" then
				(nested :: any)(item) -- another Janitor (or anything with :cleanup())
			end
		end
	end
end

function Janitor.new(): Janitor
	local impl = { items = {}, add = add, cleanup = cleanup }
	return (impl :: any) :: Janitor
end

return Janitor
