--!strict
-- Ray against box math, used by the server's lag compensation to test a
-- shot against where a body part used to be (without moving any parts).

local RayBox = {}

-- Distance along the ray (origin + direction * t, direction a unit
-- vector) where it first enters the box of size `size` at `cframe`, or
-- nil if it misses or the box is further than `maxDistance`.
function RayBox.cast(
	origin: Vector3,
	direction: Vector3,
	maxDistance: number,
	cframe: CFrame,
	size: Vector3
): number?
	-- Work in the box's own space, where it is axis aligned at the origin.
	local localOrigin = cframe:PointToObjectSpace(origin)
	local localDirection = cframe:VectorToObjectSpace(direction)
	local half = size / 2

	-- Slab test: clip the ray against each pair of faces in turn.
	local tMin = 0
	local tMax = maxDistance
	local function slab(o: number, d: number, h: number): boolean
		if math.abs(d) < 1e-8 then
			return o >= -h and o <= h
		end
		local t1 = (-h - o) / d
		local t2 = (h - o) / d
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		tMin = math.max(tMin, t1)
		tMax = math.min(tMax, t2)
		return tMin <= tMax
	end
	if
		not slab(localOrigin.X, localDirection.X, half.X)
		or not slab(localOrigin.Y, localDirection.Y, half.Y)
		or not slab(localOrigin.Z, localDirection.Z, half.Z)
	then
		return nil
	end
	return tMin
end

return RayBox
