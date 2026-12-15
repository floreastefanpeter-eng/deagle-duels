--!strict
-- Ranked tiers by MMR (Elo rating), and which season it is.
--
-- Tiers: Bronze, Silver, Gold, Platinum, Diamond, Master, Champion. The
-- MMR each one starts at is in Config.Ranked.TIERS. Seasons come from
-- Config.Ranked.SEASONS: the current season is the last one that has
-- already started, so a new season begins by itself on its date.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Ranks = {}

export type Tier = {
	read name: string,
	read min: number,
	read color: Color3,
}

export type Season = {
	read id: number,
	read name: string,
	read startsAt: number, -- unix time (UTC)
}

Ranks.TIERS = Config.Ranked.TIERS :: { Tier }

-- The tier for an MMR, and its index in TIERS (1 = Bronze).
function Ranks.tierOf(mmr: number): (Tier, number)
	local index = 1
	for i, tier in Ranks.TIERS do
		if mmr >= tier.min then
			index = i
		end
	end
	return Ranks.TIERS[index], index
end

-- The next tier up (nil at Champion).
function Ranks.nextTier(mmr: number): Tier?
	local _, index = Ranks.tierOf(mmr)
	return Ranks.TIERS[index + 1]
end

-- The season running at `time` (default: now), and when it ends (the next
-- season's start, or nil if none is planned yet).
function Ranks.season(time: number?): (Season, number?)
	local at = time or os.time()
	local seasons = Config.Ranked.SEASONS :: { Season }
	local current = seasons[1]
	local endsAt: number? = nil
	for i, season in seasons do
		if season.startsAt <= at then
			current = season
			local following = seasons[i + 1]
			endsAt = if following then following.startsAt else nil
		end
	end
	return current, endsAt
end

-- Elo: the chance (0..1) that a player rated `mine` beats one rated `theirs`.
function Ranks.expected(mine: number, theirs: number): number
	return 1 / (1 + 10 ^ ((theirs - mine) / 400))
end

return table.freeze(Ranks)
