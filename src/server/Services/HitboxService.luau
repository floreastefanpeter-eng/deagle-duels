--!strict
-- Lag compensation for shots.
--
-- What a shooter sees on screen is a little in the past: their own ping,
-- plus the short delay Roblox adds to smooth other players' movement. So
-- the server remembers where every character stood over the last second
-- (Config.Lag.HISTORY) and tests a shot against both where the target is
-- now and where it was that long ago (capped at Config.Lag.MAX_REWIND).
--
-- Nothing is moved: the test is pure math against each body part's box
-- (Util/RayBox), using the part's offset from the root as it is now.
-- Walls are checked separately by CombatService with a normal raycast.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local HitZones = require(ReplicatedStorage.Shared.HitZones)
local RayBox = require(ReplicatedStorage.Shared.Util.RayBox)
local Types = require(ReplicatedStorage.Shared.Types)

local HitboxService = {}

type History = {
	character: Model,
	times: { number },
	cframes: { CFrame },
}

export type Hit = {
	player: Player,
	part: BasePart,
	zone: Types.HitZone,
	position: Vector3,
	distance: number,
}

local histories: { [Player]: History } = {}

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function record()
	local now = os.clock()
	local oldest = now - Config.Lag.HISTORY
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and rootOf(character)
		if not (character and root) then
			histories[player] = nil
			continue
		end
		local history = histories[player]
		if not history or history.character ~= character then
			history = { character = character, times = {}, cframes = {} }
			histories[player] = history
		end
		table.insert(history.times, now)
		table.insert(history.cframes, root.CFrame)
		-- Keep one sample older than the window so it can be interpolated.
		while #history.times > 2 and history.times[2] < oldest do
			table.remove(history.times, 1)
			table.remove(history.cframes, 1)
		end
	end
end

-- Where `player`'s root was at time `t` (os.clock), or nil if unknown.
local function rootAt(player: Player, t: number): CFrame?
	local history = histories[player]
	if not history or #history.times == 0 then
		return nil
	end
	local times = history.times
	local cframes = history.cframes
	if t <= times[1] then
		return cframes[1]
	end
	for i = #times, 1, -1 do
		if times[i] <= t then
			local nextTime = times[i + 1]
			if not nextTime then
				return cframes[i]
			end
			local alpha = (t - times[i]) / (nextTime - times[i])
			return cframes[i]:Lerp(cframes[i + 1], alpha)
		end
	end
	return cframes[#cframes]
end

-- How far back to look for shots from `shooter`, in seconds.
function HitboxService.rewindTime(shooter: Player): number
	-- GetNetworkPing is roughly the one-way trip; the other player's
	-- position also took a trip to reach the shooter, hence twice.
	local ping = shooter:GetNetworkPing()
	local rewind = ping * 2 + Config.Lag.INTERPOLATION_DELAY
	return math.clamp(rewind, 0, Config.Lag.MAX_REWIND)
end

-- Closest body part of any `targets` hit by the ray, now or `rewind`
-- seconds ago, within `maxDistance`. Walls are not considered here.
function HitboxService.cast(
	origin: Vector3,
	direction: Vector3,
	maxDistance: number,
	targets: { Player },
	rewind: number
): Hit?
	local best: Hit? = nil
	local bestDistance = maxDistance
	local past = os.clock() - rewind

	for _, target in targets do
		local character = target.Character
		local root = character and rootOf(character)
		if not (character and root) then
			continue
		end
		local rootNow = root.CFrame
		local rootThen = rootAt(target, past) or rootNow

		for _, part in character:GetChildren() do
			if not part:IsA("BasePart") then
				continue
			end
			local zone = HitZones.of(part)
			if not zone then
				continue
			end
			local offset = rootNow:ToObjectSpace(part.CFrame)
			for _, partCFrame in { part.CFrame, rootThen * offset } do
				local distance = RayBox.cast(origin, direction, bestDistance, partCFrame, part.Size)
				if distance and distance <= bestDistance then
					bestDistance = distance
					best = {
						player = target,
						part = part,
						zone = zone,
						position = origin + direction * distance,
						distance = distance,
					}
				end
			end
		end
	end
	return best
end

function HitboxService.start()
	RunService.Heartbeat:Connect(record)
	Players.PlayerRemoving:Connect(function(player)
		histories[player] = nil
	end)
end

return HitboxService
