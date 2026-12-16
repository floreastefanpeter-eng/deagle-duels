--!strict
-- Runtime checks for values that arrive from clients. Luau types are only
-- checked while writing code; an exploiter can send anything at all, so the
-- server runs one of these on every remote payload before using it.

export type Check = (value: unknown) -> boolean

local Validate = {}

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- No payload expected (the call itself is the message).
function Validate.none(value: unknown): boolean
	return value == nil
end

function Validate.finiteVector3(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return finite(value.X) and finite(value.Y) and finite(value.Z)
end

-- A direction: finite and roughly one stud long.
function Validate.unitVector3(value: unknown): boolean
	if not Validate.finiteVector3(value) then
		return false
	end
	local magnitude = (value :: Vector3).Magnitude
	return magnitude > 0.9 and magnitude < 1.1
end

-- FireDeagle payload: a table with exactly `origin` (finite Vector3) and
-- `direction` (unit Vector3), nothing else.
function Validate.fireRequest(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local count = 0
	for key in value :: { [unknown]: unknown } do
		if key ~= "origin" and key ~= "direction" then
			return false
		end
		count += 1
	end
	if count ~= 2 then
		return false
	end
	local request = value :: { [string]: unknown }
	return Validate.finiteVector3(request.origin) and Validate.unitVector3(request.direction)
end

-- ShopRequest payload: exactly `action` (one of the actions) and `id`
-- (a short string).
function Validate.shopRequest(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local count = 0
	for key in value :: { [unknown]: unknown } do
		if key ~= "action" and key ~= "id" then
			return false
		end
		count += 1
	end
	local request = value :: { [string]: unknown }
	local action = request.action
	local id = request.id
	return count == 2
		and (action == "Buy" or action == "Open" or action == "Equip")
		and typeof(id) == "string"
		and #id <= 32
end

-- Settings payload: exactly sensitivity, fov and volume, finite numbers
-- (the server still clamps them to Config.Settings).
function Validate.settings(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local count = 0
	for key, field in value :: { [unknown]: unknown } do
		if key ~= "sensitivity" and key ~= "fov" and key ~= "volume" then
			return false
		end
		if typeof(field) ~= "number" or field ~= field or math.abs(field) == math.huge then
			return false
		end
		count += 1
	end
	return count == 3
end

-- ChallengeRequest payload: `action` (one of the actions) and, for every
-- action but Cancel and Rematch, `userId` (a positive whole number).
function Validate.challengeRequest(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	for key in value :: { [unknown]: unknown } do
		if key ~= "action" and key ~= "userId" then
			return false
		end
	end
	local request = value :: { [string]: unknown }
	local action = request.action
	local userId = request.userId
	if action == "Cancel" or action == "Rematch" then
		return userId == nil
	end
	if action ~= "Send" and action ~= "Accept" and action ~= "Decline" then
		return false
	end
	return typeof(userId) == "number"
		and userId == userId
		and userId >= 1
		and userId < 2 ^ 53
		and userId == math.floor(userId)
end

-- One of a fixed list of strings.
function Validate.oneOf(options: { string }): Check
	local allowed: { [string]: boolean } = {}
	for _, option in options do
		allowed[option] = true
	end
	return function(value: unknown): boolean
		return typeof(value) == "string" and allowed[value] == true
	end
end

function Validate.boolean(value: unknown): boolean
	return typeof(value) == "boolean"
end

function Validate.stringMax(maxLength: number): Check
	return function(value: unknown): boolean
		return typeof(value) == "string" and #value <= maxLength
	end
end

return Validate
